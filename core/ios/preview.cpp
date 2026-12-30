#include "preview.h"
#include "party.h"
#include "../platform/platform.h"
#include "thread_scheduler_2.h"
#include "dma_copy_fill_wait_5.h"
#include "../coop/newer_cart_pose.h"

namespace {
constexpr int Unit = newer::Unit;
MobilePreview *current;
// The mounted course and preview are exclusive. Only keep simulation
// state here, never the mounted card, scanlines or host input pointers.
constexpr unsigned Window = 32;
struct SavedRide {
    MobilePreview::Ride ride;
    newer::Cart rail;
    PartySnapshot input;
};
SavedRide history[Window];
// A course has two stakes. A new contact can only write the next slot,
// so rewinding before the second contact keeps the first retry intact.
// A fresh Ride starts with no access to either snapshot.
SavedRide checkpoints[2];

uint32_t word(const uint8_t *p) {
    return uint32_t(p[0]) | uint32_t(p[1])<<8 | uint32_t(p[2])<<16 | uint32_t(p[3])<<24;
}

// Only the 1.19 cart banks use these A3I5 layouts. The base game uses
// these two course object numbers for unrelated actors.
const uint8_t *cart_bank(const uint8_t *data, uint32_t size, uint32_t id) {
    const bool enemy = id == 2693;
    const bool stake = id >= 2672 && id <= 2680;
    if (size < 512) return nullptr;
    uint32_t fat = word(data+0x48), bytes = word(data+0x4c);
    if (fat > size || bytes > size-fat || bytes < (id+1)*8) return nullptr;
    uint32_t at = word(data+fat+8*id), end = word(data+fat+8*id+4);
    if (at > end || end > size || end-at != (stake ? 0xc40 : enemy ? 0x4558 : 0x6640)) return nullptr;
    auto p = data+at;
    if (stake) {
        if (word(p) != 0x30585442 || word(p+0x14) != 0x30584554 ||
            word(p+0x28) != 0x12c || word(p+0x4c) != 0xb2c ||
            word(p+0x70) != 0x05900000 || word(p+0x78) != 0x04a00080 ||
            word(p+0x80) != 0x04a000c0 || word(p+0x88) != 0x04a00100 ||
            word(p+0xf0) || word(p+0xf4) != 8 || word(p+0xf8) != 16 || word(p+0xfc) != 24) return nullptr;
        return p;
    }
    if (enemy) {
        if (word(p) != 0x30585442 || word(p+0x14) != 0x30584554 ||
            word(p+0x28) != 0xc4 || word(p+0x4c) != 0x44c4 ||
            word(p+0x68) != 0x06400000 || word(p+0x70) != 0x05200800 ||
            word(p+0xb0) != 0 || word(p+0xb4) != 8) return nullptr;
        return p;
    }
    if (word(p) != 0x30585442 || word(p+0x14) != 0x30584554 ||
        word(p+0x28) != 0x12c || word(p+0x4c) != 0x652c ||
        word(p+0x70) != 0x05c00000 || word(p+0x78) != 0x05c00400 || word(p+0x88) != 0x05200c00 ||
        word(p+0xf0) != 0 || word(p+0xf4) != 8 || word(p+0xfc) != 24) return nullptr;
    return p;
}

int clamp(int value, int low, int high) {
    if (high < low) return low;
    return value < low ? low : value > high ? high : value;
}

// Sample the retained ROM directly. No host pointer crosses the Godot
// boundary, and requesting an image twice does not step simulation.
void sprite(uint8_t *rgba, const uint8_t *tex, const uint8_t *palette,
            int cx, int cy, int co, int si, int w, int h, int tw, int th, bool flip = false, int span = 0) {
    int radius = (w+h)/2+1;
    for (int y=clamp(cy-radius,0,192); y<cy+radius && y<192; ++y)
        for (int x=clamp(cx-radius,0,256); x<cx+radius && x<256; ++x) {
            int dx = 2*(x-cx)+1, dy = 2*(y-cy)+1;
            int u = dx*co - dy*si + w*Unit;
            int v = dx*si + dy*co + h*Unit;
            if (u<0 || v<0 || u>=2*w*Unit || v>=2*h*Unit) continue;
            int column = clamp(u*(span ? span : tw)/(2*w*Unit),0,tw-1);
            unsigned sample = tex[(v*th/(2*h*Unit))*tw + (flip ? tw-1-column : column)];
            unsigned alpha = sample >> 5;
            if (!alpha) continue;
            auto color = palette + (sample & 31)*2;
            unsigned rgb = color[0] | (unsigned(color[1])<<8);
            auto pixel = rgba+4*(y*256+x);
            for (unsigned channel=0;channel<3;++channel) {
                unsigned c = (rgb>>(5*channel)) & 31;
                pixel[channel] = uint8_t((((c<<3)|(c>>2))*alpha + pixel[channel]*(7-alpha)+3)/7);
            }
            pixel[3] = 255;
        }
}
}

// Input latches before the SDK wakes. Apply the rail movement and camera
// here, before scanline composition, rather than stepping a second frame.
static void preview_entry(void *) {
    OS_InitThread();
    for (;;) {
        OS_Halt();
        if (current && current->ride.pending) current->cart_tick();
    }
}

bool MobilePreview::open(const uint8_t *data, uint32_t size, int flat, int entry, int seats, bool scenery) {
    if (active || hw_rom || flat < 0 || flat >= 180 || entry < -1 || entry >= 128 ||
        seats < 1 || seats > 4) return false;
    if (!vd_rom_mount(data, size)) {
        if (hw_rom) vd_rom_unmount();
        return false;
    }
    bool loaded = entry == -1 ? vd_course_open(flat, seats, &start)
                              : vd_course_open_entry(flat, seats, entry, &start);
    if (loaded) {
        pages = vd_course_build_map(42);
        layers = scenery ? vd_course_load_scenery() : 0;
        active = pages && layers >= 0 && vd_frame_start(preview_entry);
    }
    if (!active) vd_rom_unmount();
    else {
        current = this;
        sceneryEnabled = scenery;
        bind_area(data,size);
    }
    return active;
}

void MobilePreview::bind_area(const uint8_t *data, uint32_t size) {
    cartArt = cart_bank(data,size,2692);
    enemyArt = cart_bank(data,size,2693);
    parkedCount = 0;
    // Resolve the static rail placements once per course, not once
    // per walker and tick. Only spent object IDs need to rewind.
    if (cartArt) for (unsigned i=0; i<start.records[6] && parkedCount<16; ++i) {
        VDCourseObject entry;
        auto &p = parked[parkedCount];
        if (!vd_course_object(i,&entry) || !mobile_cart_candidate(entry,p.rail)) continue;
        p.object = i;
        p.settings = entry.parameter;
        ++parkedCount;
    }
    bool country = start.world == 8 && start.course > 5 && start.course != 14 && start.course != 15;
    stakeArt = cart_bank(data,size,2671+start.world+unsigned(country));
    ride = {};
    rewindable = 0;
}

bool MobilePreview::follow(unsigned index) {
    if (!active || current != this || ride.pending) return false;
    // A held direction that triggered a door must not also take its
    // return door on arrival. Each pad rearms its own directions.
    unsigned held[4]{};
    for (unsigned i=0; i<start.players; ++i) {
        VDSlotInput pad{};
        if (vd_frame_input(i,&pad)) held[i] = pad.down & 0xf0;
    }
    VDCourseStart next{};
    if (!vd_course_follow(index,&next)) return false;
    start = next;
    pages = vd_course_build_map(42);
    layers = sceneryEnabled ? vd_course_load_scenery() : 0;
    if (!pages || layers < 0) {
        close();
        return false;
    }
    bind_area(hw_rom,hw_rom_size);
    if (!start_walk()) return false;
    for (unsigned i=0; i<start.players; ++i) ride.arrivalHeld[i] = held[i];
    return true;
}

bool MobilePreview::draw(uint32_t left, uint32_t top) {
    if (!active || !vd_course_draw_map(left, top) || !vd_frame_step(0, -1, -1, nullptr)) return false;
    ride = {};
    rewindable = 0;
    return true;
}

// The course supplies the initial feet. Later calls can supply live
// x, y and vertical speed triples for players eligible to board.
// Only commit a new ride after resolving the rail and checking contact.
bool MobilePreview::board_cart(const int32_t *feet, unsigned length, unsigned eligible) {
    if (!active || !cartArt || ride.live || ride.walking || ride.pending || !eligible ||
        eligible >= (1u << start.players) || (length && (!feet || length != 3*start.players))) return false;
    return find_cart(length ? feet : nullptr,eligible);
}

bool MobilePreview::spent(uint32_t index) const {
    for (unsigned n=0; n<ride.usedCount; ++n) if (ride.used[n] == index) return true;
    return false;
}

bool MobilePreview::find_cart(const int32_t *feet, unsigned eligible) {
    for (unsigned n=0; n<parkedCount; ++n) {
        const auto &entry = parked[n];
        if (spent(entry.object)) continue;
        const auto &candidate = entry.rail;
        for (unsigned i=0; i<start.players; ++i) {
            if (!(eligible & (1u << i))) continue;
            int x = feet ? feet[i*3] : start.x[i];
            int y = feet ? feet[i*3+1] : start.y[i];
            int vy = feet ? feet[i*3+2] : 0;
            if (!newer::cart_boardable(candidate,entry.settings,x,y,vy)) continue;
            if (!start_cart(entry.object)) break;
            ride.occupied = eligible;
            ride.panX = x - candidate.x;
            ride.panY = y - candidate.y;
            return true;
        }
    }
    return false;
}

bool MobilePreview::start_cart(uint32_t object) {
    VDCourseObject entry;
    Ride next;
    if (!active || ride.pending || !cartArt || !vd_course_object(object,&entry)) return false;
    if (!next.encounter.load(start.records[6]) || (next.encounter.count && !enemyArt)) return false;
    if (next.encounter.stakeCount && !stakeArt) return false;
    newer::Cart previous;
    mobile_cart_save(previous);
    if (!vd_course_cart_begin(object,&next.pose)) return false;
    if (!mobile_cart_view(next.view,entry.rectangle)) {
        // The replacement has no usable room. Leave the old ride and its
        // correction window intact, including the last rendered picture.
        mobile_cart_restore(previous);
        return false;
    }
    next.used[next.usedCount++] = object;
    next.object = object;
    next.settings = entry.parameter;
    next.room = next.view.room;
    next.live = true;
    next.panX = 24*Unit;
    next.panY = 12*Unit;
    ride = next;
    rewindable = 0;
    return true;
}

bool MobilePreview::retry_checkpoint() {
    if (!active || this != current || ride.pending || ride.live || ride.walking ||
        !ride.checkpoint || ride.checkpoint > 2) return false;
    const auto &flag = checkpoints[ride.checkpoint-1];
    if (flag.ride.frames > ride.frames || flag.ride.checkpoint != ride.checkpoint) return false;
    mobile_cart_restore(flag.rail);
    party_restore(flag.input);
    ride = flag.ride;
    ride.rendered = false;
    rewindable = 0;
    return true;
}

bool MobilePreview::rewind_cart(unsigned frames) {
    if (!active || this != current || ride.pending || !frames ||
        frames > rewindable || frames > ride.frames) return false;
    const auto &saved = history[(ride.frames - frames) % Window];
    // Explicit starts reset rewindable. Natural boarding keeps the same
    // timeline even though it changes the current course object.
    if (saved.ride.frames != ride.frames - frames) return false;
    mobile_cart_restore(saved.rail);
    party_restore(saved.input);
    ride = saved.ride;
    ride.rendered = false;
    rewindable -= frames;
    return true;
}

bool MobilePreview::step_cart(const int32_t *buttons, unsigned count, unsigned layouts, unsigned occupied,
                              const int32_t *pens) {
    if (!ride.live || !occupied || (occupied & ride.fallen)) return false;
    return step_party(buttons,count,layouts,occupied,pens);
}

bool MobilePreview::start_walk() {
    if (!active || ride.pending || ride.walking || ride.live || !start.players || start.players > 4) return false;
    Ride next{};
    next.room = next.view.room = start.rectangle;
    next.view.left = start.left;
    next.view.right = start.right;
    next.view.top = start.top;
    next.view.bottom = start.bottom;
    next.view.direction = 1;
    next.walking = (1u<<start.players)-1;
    for (unsigned i=0; i<start.players; ++i) {
        next.walkers[i].x = start.x[i];
        next.walkers[i].jump.y = start.y[i];
        next.walkers[i].check_support();
    }
    next.left = clamp(clamp(start.x[0]/Unit-128,start.left,start.right-256),0,8191);
    next.top = clamp(clamp(-start.y[0]/Unit-96,start.top,start.bottom-192),0,4095);
    ride = next;
    rewindable = 0;
    return true;
}

bool MobilePreview::board_walkers() {
    if (!ride.walking || !cartArt || ride.usedCount >= 16) return false;
    int32_t feet[12]{};
    for (unsigned i=0; i<start.players; ++i) {
        const Walker &p = ride.walkers[i];
        feet[3*i] = p.x;
        feet[3*i+1] = p.jump.y;
        feet[3*i+2] = p.jump.speed_y;
    }
    return find_cart(feet,ride.walking);
}

bool MobilePreview::step_walk(const int32_t *buttons, unsigned count, unsigned layouts, const int32_t *pens) {
    if (!ride.walking || ride.live) return false;
    return step_party(buttons,count,layouts,0,pens);
}

bool MobilePreview::step_party(const int32_t *buttons, unsigned count, unsigned layouts, unsigned occupied,
                               const int32_t *pens) {
    if (!active || ride.pending || !buttons || count != start.players ||
        count > 4 || occupied >= (1u<<count) || layouts > 15) return false;
    VDPad pads[4]{};
    for (unsigned i=0; i<count; ++i) {
        // The full input call carries RunnerSource's mic level in bits
        // 12..14. Keep the button-only interface strict and touch-free.
        if (unsigned(buttons[i]) > (pens ? 0x7fffu : 0xfffu)) return false;
        const int x = pens ? pens[2*i] : -1, y = pens ? pens[2*i+1] : -1;
        if ((x != -1 || y != -1) && (unsigned(x) >= 256 || unsigned(y) >= 192)) return false;
        pads[i] = {uint16_t(buttons[i]),int16_t(x),int16_t(y)};
    }
    unsigned oldWindow = rewindable;
    SavedRide before{};
    party_save(before.input);
    before.ride = ride;
    mobile_cart_save(before.rail);
    if (ride.walking && board_walkers()) {
        // This transition belongs to the current input, so an unsuccessful
        // step or later correction must be able to restore the walk.
        rewindable = oldWindow;
        ride.frames = before.ride.frames;
        ride.fallen = before.ride.fallen;
        for (unsigned i=0; i<start.players; ++i) {
            ride.bubbles[i] = before.ride.bubbles[i];
            ride.protection[i] = before.ride.protection[i];
        }
        ride.checkpoint = before.ride.checkpoint;
        for (unsigned i=0; i<before.ride.usedCount; ++i)
            ride.used[ride.usedCount++] = before.ride.used[i];
        if (before.ride.usedCount) {
            ride.encounter = before.ride.encounter;
            if (!(ride.settings & (1u<<22))) ride.encounter.armor.damaged = false;
            ride.encounter.armor.blinking = 0;
        }
    } else {
        ride.occupied = occupied;
    }
    ride.pending = true;
    ride.rendered = false;
    bool stepped = vd_frame_step_party(pads,count,layouts,nullptr);
    ride.pending = false;
    if (!stepped || !ride.rendered) {
        mobile_cart_restore(before.rail);
        party_restore(before.input);
        ride = before.ride;
        ride.rendered = false;
        return false;
    }
    for (unsigned i=0; i<count; ++i)
        ride.arrivalHeld[i] = before.ride.arrivalHeld[i] & unsigned(buttons[i]);
    // Commit after a successful input tick. Never save a wreck or a fall
    // that happened on the same tick as the flag.
    if (ride.live && ride.occupied && ride.checkpoint < 2 &&
        (ride.encounter.activated & ~before.ride.encounter.activated)) {
        auto &flag = checkpoints[ride.checkpoint++];
        flag.ride = ride;
        mobile_cart_save(flag.rail);
        party_save(flag.input);
    }
    history[before.ride.frames % Window] = before;
    if (rewindable < Window) ++rewindable;
    return true;
}

// Follow the desktop return action in coop_player.cpp. Input and position
// live in the same rewind timeline as the walkers, even during a ride.
void MobilePreview::return_tick(int leader, bool riding) {
    auto &r = ride;
    if (!r.fallen || leader < 0) return;
    int x, y, direction;
    if (riding) {
        seat_position(leader,x,y);
        direction = r.view.direction;
    } else {
        const auto &p = r.walkers[leader];
        x = p.x;
        y = p.jump.y;
        direction = p.jump.speed_x ? (p.jump.speed_x < 0 ? -1 : 1) : r.view.direction;
    }
    auto approach = [](int value, int target) {
        int delta = target-value;
        int step = int((int64_t(delta)*0x180+2048)>>12);
        if (delta >= -0x100 && delta <= 0x100) return target;
        if (delta > 0) return value+clamp(step,0x100,5*Unit > delta ? delta : 5*Unit);
        return value+clamp(step,delta < -5*Unit ? -5*Unit : delta,-0x100);
    };
    for (unsigned i=0; i<start.players; ++i) if (r.fallen & (1u<<i)) {
        auto &b = r.bubbles[i];
        if (!b.ticks) {
            b.x = x;
            b.y = (32-r.top)*Unit;
            b.ticks = 1;
            continue;
        }
        unsigned frame = b.ticks++;
        unsigned turn = frame <= 330 ? 0 : (frame-330)/60%3+1;
        int dx = turn == 3 ? 0 : (turn == 1 ? 20 : -20)*direction*Unit;
        int dy = turn == 3 ? 0 : 48*Unit + 4*FX_SinIdx((u16)(frame*0x300));
        b.x = approach(b.x,x+dx);
        b.y = approach(b.y,y+dy);
        VDSlotInput pad{};
        if (riding || frame < 60 || !vd_frame_input(i,&pad) ||
            (frame < 300 && !(pad.pressed & 0xc03)) || !clear_for_return(b.x,b.y)) continue;
        auto &p = r.walkers[i];
        p = {};
        p.x = b.x;
        p.jump.y = b.y;
        p.check_support();
        r.protection[i] = 120;
        r.walking |= 1u<<i;
        r.fallen &= ~(1u<<i);
        b = {};
    }
}

void MobilePreview::walk_tick() {
    auto &r = ride;
    int leader = -1;
    for (unsigned i=0; i<start.players; ++i) if (r.walking & (1u<<i)) {
        auto &p = r.walkers[i];
        if (!p.advance(i)) return;
        int x = clamp(p.x,(r.view.left+4)*Unit,(r.view.right-4)*Unit);
        if (x != p.x) p.jump.speed_x = 0;
        p.x = x;
        if (-p.jump.y > (r.view.bottom+48)*Unit) {
            r.fallen |= 1u<<i;
            r.walking &= ~(1u<<i);
            continue;
        }
        if (leader < 0 || (p.x-r.walkers[leader].x)*r.view.direction > 0) leader = int(i);
    }
    if (leader >= 0) {
        const auto &p = r.walkers[leader];
        int x = p.x/Unit, y = -p.jump.y/Unit;
        r.left = clamp(clamp(r.left,x-176,x-80),r.view.left,r.view.right-256);
        r.top = clamp(clamp(r.top,y-144,y-64),r.view.top,r.view.bottom-192);
        r.left = clamp(r.left,0,8191);
        r.top = clamp(r.top,0,4095);
    }
    return_tick(leader,false);
    ++r.frames;
    r.rendered = vd_course_draw_map(r.left,r.top);
}

void MobilePreview::cart_tick() {
    auto &r = ride;
    r.pending = false;
    for (auto &remaining : r.protection) if (remaining) --remaining;
    if (r.walking) {
        walk_tick();
        return;
    }
    auto &v = r.view;
    if (!vd_course_cart_step(r.occupied,&r.pose) || !mobile_cart_view(v,r.room)) {
        r.live = false;
        return;
    }
    ++r.frames;
    r.duck &= r.occupied;
    for (unsigned i=0; i<start.players; ++i) if (r.occupied & (1u<<i)) {
        VDSlotInput input{};
        if (!vd_frame_input(i,&input) || !(input.down & 0x80)) r.duck &= ~(1u<<i);
        else if (!v.airborne) r.duck |= 1u<<i;
    }
    r.co = FX_CosIdx((u16)v.rotation);
    r.si = FX_SinIdx((u16)v.rotation);
    newer::advance_cart_camera(v.rotation, v.direction, v.pan, r.panX, r.panY);
    int x = r.pose.x/Unit + clamp(r.panX/Unit,-64,112) - 128;
    int y = -r.pose.y/Unit - clamp(r.panY/Unit,-40,64) - 96;
    r.left = clamp(clamp(x,v.left,v.right-256),0,8191);
    r.top = clamp(clamp(y,v.top,v.bottom-192),0,4095);
    if (r.fallen) {
        for (unsigned i=0; i<start.players; ++i) if (r.occupied & (1u<<i)) {
            return_tick(int(i),true);
            break;
        }
    }
    // Release before checkpoint and enemy contact. Preserve the outgoing
    // velocity and seats for the course to resume control on the next tick.
    r.exitZone = mobile_cart_exit(r.settings);
    if (r.exitZone) {
        r.released = r.occupied;
        r.occupied = r.duck = 0;
        r.live = false;
        if (!v.airborne) r.pose.vy = 4*Unit;
        r.pose.owner_mask = 0;
        r.walking = r.released;
        for (unsigned i=0; i<start.players; ++i) if (r.walking & (1u<<i)) {
            auto &p = r.walkers[i];
            p = {};
            seat_position(i,p.x,p.jump.y);
            p.jump.speed_x = r.pose.vx;
            p.jump.speed_y = r.pose.vy;
        }
        r.rendered = vd_course_draw_map(r.left,r.top);
        return;
    }
    // The preview currently boards small riders. Use the native small
    // player bounds (4 x 6 half extents, centre six pixels above the feet).
    for (unsigned n=0; n<r.encounter.stakeCount; ++n) {
        auto &f = r.encounter.stakes[n];
        if (f.shake) f.shake -= 20;
        if (f.owner || f.room != r.room) continue;
        int co = FX_CosIdx((u16)f.angle), si = FX_SinIdx((u16)f.angle);
        int cx = f.x+8*co-36*si, cy = f.y+8*si+36*co;
        bool tilted = (f.angle & 0x3fff) != 0;
        int w = ((tilted ? 16 : si ? 25 : 3)+4)*Unit;
        int h = ((tilted ? 24 : si ? 3 : 25)+6)*Unit;
        for (unsigned i=0; i<start.players; ++i) if (r.occupied & (1u<<i)) {
            int sx, sy;
            seat_position(i,sx,sy);
            int dx = cx-sx, dy = cy-sy-6*Unit;
            if (dx < -w || dx > w || dy < -h || dy > h) continue;
            f.owner = i+1;
            f.shake = 720;
            r.encounter.activated |= 1u<<n;
            break;
        }
    }
    r.encounter.step(r.left, r.top, r.pose);
    if (r.encounter.wrecked) {
        r.live = false;
        r.occupied = r.duck = 0;
    }
    r.rendered = vd_course_draw_map(r.left,r.top);
    if (!r.rendered || (v.airborne && r.pose.vy < 0 && -r.pose.y/Unit > v.bottom+48)) r.live = false;
}

void MobilePreview::seat_position(int seat, int &x, int &y) const {
    int offset = newer::seat_offset(ride.occupied | ride.released,seat)*ride.view.direction;
    x = ride.pose.x + 24*Unit + offset*ride.co - 23*ride.si/2;
    y = ride.pose.y + 12*Unit + offset*ride.si + 23*ride.co/2;
}

void MobilePreview::overlay_cart(uint8_t *rgba) const {
    if (!active || !rgba || !ride.rendered) return;
    auto &r = ride;
    // The preview uses a software surface. Match the small-player radius
    // and nine-tick growth of hd_float_bubbles without a second scene.
    for (unsigned i=0; i<start.players && (r.live || r.walking); ++i) {
        const auto &b = r.bubbles[i];
        if (!b.ticks) continue;
        int cx = b.x/Unit-r.left, cy = -b.y/Unit-r.top-6;
        int radius = b.ticks >= 9 ? 15 : int(b.ticks*15+4)/9;
        int rr = radius*radius;
        for (int y=clamp(cy-radius,0,192); y<=cy+radius && y<192; ++y)
            for (int x=clamp(cx-radius,0,256); x<=cx+radius && x<256; ++x) {
                int dx = x-cx, dy = y-cy, d = dx*dx+dy*dy;
                if (d > rr) continue;
                int edge = d*255/rr;
                int rim = edge*edge/255*edge/255;
                int u = dx+radius*5/9, v = dy+radius*3/5;
                bool spot = (u*u+v*v)*32 <= rr;
                int alpha = spot ? 242 : 33+rim*4/5;
                int color[3] = {56+rim*143/255,153+rim*92/255,250+rim*5/255};
                auto *out = rgba+4*(y*256+x);
                for (int c=0; c<3; ++c)
                    out[c] = uint8_t(((spot ? 255 : color[c])*alpha+out[c]*(255-alpha)+127)/255);
                out[3] = 255;
            }
    }
    if (!cartArt) return;
    for (unsigned i=0; i<r.encounter.stakeCount; ++i) {
        const auto &f = r.encounter.stakes[i];
        if (f.room != r.room) continue;
        int angle = f.angle + FX_CosIdx((u16)(f.shake*65536/360))*f.shake*3/Unit;
        int co = FX_CosIdx((u16)angle), si = FX_SinIdx((u16)angle);
        // The stake samples 48 columns with the 16-column texture clamped.
        sprite(rgba,stakeArt+0x140,stakeArt+0xb40,
               (f.x+27*co-32*si)/Unit-r.left,-(f.y+27*si+32*co)/Unit-r.top,
               co,si,54,64,16,64,false,48);
        unsigned flag = !f.owner ? 3 : f.owner == 2 ? 2 : 1;
        sprite(rgba,stakeArt+0x540+(flag-1)*0x200,stakeArt+0xb40+flag*0x40,
               (f.x+26*co-99*si/2)/Unit-r.left,-(f.y+26*si+99*co/2)/Unit-r.top,
               co,si,34,19,32,16);
    }
    auto draw = [&](const uint8_t *bank, int px, int py, int rotation, int wheel,
                    bool enemy, bool flip, bool empty = false) {
        int x = px/Unit + 24 - r.left;
        int y = -(py + (enemy ? 0x1141d : 12*Unit))/Unit - r.top;
        int co = FX_CosIdx((u16)rotation), si = FX_SinIdx((u16)rotation);
        sprite(rgba,bank+(enemy ? 0xd8 : empty ? 0x140 : 0x2140),bank+(enemy ? 0x44d8 : empty ? 0x6540 : 0x6580),
               x,y,co,si,48,enemy ? 29 : 24,128,enemy ? 128 : 64,flip);
        int wc = FX_CosIdx((u16)(rotation+wheel)), ws = FX_SinIdx((u16)(rotation+wheel));
        for (int k=-1;k<=1;k+=2) {
            int wx = x+(k*10*co+13*si)/Unit;
            int wy = y-(k*10*si-13*co)/Unit;
            sprite(rgba,bank+(enemy ? 0x40d8 : 0x6140),bank+(enemy ? 0x4518 : 0x6600),
                   wx,wy,wc,ws,13,13,32,32);
        }
    };
    for (unsigned i=0; i<r.encounter.count; ++i) {
        const auto &e = r.encounter.enemies[i];
        if (r.live && (e.phase == newer::EnemyCart::Moving || e.phase == newer::EnemyCart::Defeated))
            draw(enemyArt,e.car.x,e.car.y,e.car.rotation,e.car.wheel,true,e.car.direction<0);
    }
    for (unsigned i=0; i<parkedCount; ++i) {
        const auto &p = parked[i];
        if (!spent(p.object))
            draw(cartArt,p.rail.x,p.rail.y,p.rail.rotation,p.rail.wheel,false,false,true);
    }
    unsigned blink = r.encounter.armor.blinking;
    if (r.live && (!blink || blink%5))
        draw(cartArt,r.pose.x,r.pose.y,r.view.rotation,r.view.wheel,false,false);
}

void MobilePreview::close() {
    if (!active) return;
    vd_frame_stop();
    current = nullptr;
    ride = {};
    rewindable = 0;
    cartArt = enemyArt = stakeArt = nullptr;
    vd_rom_unmount();
    active = false;
}
