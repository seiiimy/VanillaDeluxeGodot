// Ordinary vertical motion between takeoff and the next contact. Use the
// game's own power tables and SlotPlayer methods on a host-width projection.
#include "preview.h"
#include "fixed12.h"
#include "main/slot_input.h"
#include "ov010/slot_player.h"
#include "ov011/slot_player_facing_power_acceleration.h"

namespace {
struct SlotPlayerState {
    u16 mPressedBits, mDownBits;
    u8 mOwnerSlot, mPower;
    BOOL IsJumpMaskPressed();
    BOOL IsJumpMaskDown();
    BOOL IsJumpKeyPressed();
    BOOL IsJumpKeyDown();
};
struct SlotPlayer : SlotPlayerState {
    u32 mActionFlags, mStatusFlags, mContactFlags, mSurfaceFlags;
    u8 mSpeedTableIndex, mJumpStage;
    s32 mMoveSpeed, mVerticalAcceleration, mVerticalTarget;
    struct { s32 y; } mVelocity;
    const s32 *mVerticalAccelerationTable, *mVerticalTargetTable;
    const PowerRecord *mPowerRecord;
    void RefreshSpeedTables(u8);
    s32 ComputeJumpSpeed();
    void RefreshJumpVelocityY();
    void UpdateGravityByRiseBands();
    void UpdateGravityByFallBand();
    void UpdateGravityBySlowFall();
    void UpdateGravityInAir();
    void AdvanceVerticalVelocity();
};

#include "jump.inc"

int advance_jump(unsigned seat, VDJump *state, bool takeoff, int limit) {
    VDSlotInput input;
    if (!state || state->power >= 7 || state->stage > 2 || state->speed_table > 1 ||
        state->speed_x < -limit || state->speed_x > limit ||
        state->speed_y < -limit || state->speed_y > limit ||
        !vd_frame_input(seat, &input)) return 0;
    SlotPlayer p = {};
    p.mOwnerSlot = seat;
    p.mPressedBits = input.pressed;
    p.mDownBits = input.down;
    p.mPower = state->power;
    p.mPowerRecord = powers[p.mPower];
    p.mMoveSpeed = state->speed_x;
    p.mVelocity.y = state->speed_y;
    p.mJumpStage = state->stage;
    p.RefreshSpeedTables(state->speed_table);
    if (takeoff) {
        if (!p.IsJumpKeyPressed()) return 0;
        p.RefreshJumpVelocityY();
    } else if (p.mPower == SLOT_PLAYER_STATE_POWER_GIANT) {
        p.mActionFlags |= PLAYER_FLAG_GIANT_IN_AIR;
    }
    p.UpdateGravityInAir();
    p.mVerticalTarget = p.mPower == SLOT_PLAYER_STATE_POWER_TINY ? -0x2800 : p.mVerticalTargetTable[0];
    p.AdvanceVerticalVelocity();
    state->speed_y = p.mVelocity.y;
    state->y += p.mVelocity.y;
    return 1;
}
}

int vd_jump_step(unsigned seat, VDJump *state, int takeoff) {
    return advance_jump(seat, state, takeoff != 0, 0x8000);
}

namespace {
constexpr int pixel = 4096, cell = 16*pixel, halfCell = 8*pixel;
constexpr int halfWidth = 4*pixel, height = 12*pixel;

// Same 19 floor profiles as ov000/tile_contact.cpp. Store the starting
// depth in pixels and the grade in quarter pixels per horizontal pixel.
// The two steep shapes per direction each occupy only half a column.
bool slope_floor(int x, int low, int high, int &floor) {
    if (x < 0 || high < 0 || low > high) return false;
    static constexpr int left[] = {16,0,16,8,0,8,16,32,-16,0,0,16,12,8,4,0,4,8,12};
    static constexpr int grade[] = {-4,4,-2,-2,2,2,-8,-8,8,8,0,-1,-1,-1,-1,1,1,1,1};
    int first = low > 0 ? (low-1)/cell : 0;
    for (int row=first; row<=high/cell; ++row) {
        int tile = vd_course_map_cell(x/cell,row);
        uint32_t flags;
        if (tile < 0 || !vd_course_tile_flags(tile,nullptr,&flags) || !(flags & 0x200000u)) continue;
        unsigned shape = flags & 255;
        if (shape >= 19) continue;
        int depth = left[shape]*pixel + ((grade[shape]*(x%cell)+2)>>2);
        if (depth < 0 || depth > cell) continue;
        int surface = row*cell+depth;
        if (surface < low || surface > high) continue;
        floor = surface;
        return true;
    }
    return false;
}

// The course map is positive down. A top-only tile never stops a rider
// passing up through the floor or moving sideways along its surface.
bool blocks(int x, int down, bool landing) {
    if (x < 0 || down < 0) return false;
    int tile = vd_course_map_cell(x/cell,down/cell);
    uint32_t value;
    if (tile < 0 || !vd_course_tile_flags(tile,nullptr,&value) || value == 0x100007) return false;
    if (value & 0x08000000u) {
        unsigned quadrant = ((x/halfCell)&1) + 2*((down/halfCell)&1);
        return (value & (1u<<quadrant)) != 0;
    }
    if ((value & 0x00990000u) != 0) return true;
    return landing && (value & 0x80000000u) && !(value & 0x200000u) && down%cell < halfCell;
}

int steer(int speed, const VDSlotInput &pad, unsigned slot, bool grounded) {
    const auto &table = slot == 1 ? luigi : mario;
    const auto &row = *powers[0];
    int direction = gSignByHorizontalBits[(pad.down >> 4) & 3];
    bool run = (pad.down & pad.run_mask) != 0;
    int target = direction*(run ? row.mRunSpeed : row.mNoRunSpeed);
    int magnitude = speed < 0 ? -speed : speed;
    int change;
    if (grounded && magnitude > row.mRunSpeed) change = 4*table.mBrakeAcceleration;
    else if (!direction) change = grounded ? table.mDefaultAcceleration : 0;
    else if (direction*speed < 0) change = grounded ? table.mBrakeAcceleration : table.mInAirBrakeAcceleration;
    else if (magnitude < 0x800) change = 0x120;
    else if (magnitude < row.mNoRunSpeed) change = run ? table.mRunKeyAcceleration : table.mDefaultAcceleration;
    else if (magnitude < row.mTargetSpeedNoRunKey) change = table.mBelowThresholdAcceleration;
    else change = table.mAboveThresholdAcceleration;
    if (speed < target) return speed+change > target ? target : speed+change;
    return speed-change < target ? target : speed-change;
}
}

bool MobilePreview::clear_for_return(int x, int y) const {
    const auto &v = ride.view;
    if (x < (v.left+4)*pixel || x > (v.right-4)*pixel ||
        -y < (v.top+12)*pixel || -y >= v.bottom*pixel) return false;
    // Check each occupied half-tile row at both edges of the small body.
    for (int side=-halfWidth; side<halfWidth; side+=2*halfWidth-1)
        for (int up=1; up<=height; up+=height/2-1)
            if (blocks(x+side,-y-up,false)) return false;
    return true;
}

void MobilePreview::Walker::check_support() {
    int down = -jump.y;
    int surface;
    grounded = slope_floor(x,down,down,surface) ||
               (down%halfCell == 0 && (blocks(x-halfWidth,down,true) || blocks(x+halfWidth-1,down,true)));
}

bool MobilePreview::Walker::advance(unsigned slot) {
    VDSlotInput pad{};
    if (!vd_frame_input(slot,&pad)) return false;
    bool takeoff = grounded && (pad.pressed & pad.jump_mask);
    jump.speed_x = steer(jump.speed_x,pad,slot,grounded);
    int oldY = jump.y;
    // Cart impulses can exceed the ordinary jump API's eight-pixel cap.
    // A fresh takeoff still uses the normal speed-indexed jump table.
    if (takeoff && (jump.speed_x < -8*pixel || jump.speed_x > 8*pixel)) {
        int saved = jump.speed_x;
        jump.speed_x = saved < 0 ? -8*pixel : 8*pixel;
        bool ok = advance_jump(slot,&jump,true,8*pixel);
        jump.speed_x = saved;
        if (!ok) return false;
    } else if (!advance_jump(slot,&jump,takeoff,32*pixel)) return false;
    int down = -oldY;
    int travel = jump.speed_x;
    bool tracking = grounded && !takeoff;
    int support;
    bool onSlope = tracking && slope_floor(x,down,down,support);
    // Sweep every half tile so a fast exit cannot skip an occupied quadrant.
    while (travel) {
        int dx = travel > halfCell ? halfCell : travel < -halfCell ? -halfCell : travel;
        int edge = x+dx+(dx > 0 ? halfWidth-1 : -halfWidth);
        int next = down;
        int reach = 2*(dx < 0 ? -dx : dx);
        bool ramp = tracking && slope_floor(x+dx,down-reach,down+reach,next);
        if (!ramp && onSlope) {
            // Check both ends of the current profile before testing the
            // wall. Otherwise the last uphill step hits the flat ledge.
            int crest = down/cell*cell;
            int foot = crest+cell;
            if (down-crest <= reach && blocks(x+dx,crest,true)) next = crest;
            else if (foot-down <= reach && blocks(x+dx,foot,true)) next = foot;
        }
        // At the crest the leading foot can already touch the adjoining
        // flat tile while the body's center is still below its surface.
        int wall = next;
        if (ramp && next < down && next%cell <= 2*halfWidth)
            wall = next/cell*cell;
        if (blocks(edge,wall-1,false) || blocks(edge,wall-height/2,false) ||
            blocks(edge,wall-height,false) ||
            (next < down && blocks(x+dx+(dx>0 ? -halfWidth : halfWidth-1),next-height,false))) {
            x = dx > 0 ? (edge/halfCell)*halfCell-halfWidth : (edge/halfCell+1)*halfCell+halfWidth;
            jump.speed_x = 0;
            break;
        }
        x += dx;
        down = next;
        onSlope = ramp;
        if (!ramp && !(down%halfCell == 0 && (blocks(x-halfWidth,down,true) ||
            blocks(x+halfWidth-1,down,true)))) tracking = false;
        travel -= dx;
    }
    if (tracking && (onSlope || down != -oldY)) {
        jump.y = -down;
        jump.speed_y = 0;
        grounded = true;
        return true;
    }
    if (down != -oldY) jump.y -= down+oldY;
    grounded = false;
    travel = -down-jump.y;
    while (travel) {
        int dy = travel > halfCell ? halfCell : travel < -halfCell ? -halfCell : travel;
        int edge = down+dy-(dy < 0 ? height : 0);
        int face = dy > 0 ? edge/halfCell*halfCell : (edge/halfCell+1)*halfCell;
        bool crossed = dy > 0 ? down <= face : down-height >= face;
        int floor;
        bool ramp = dy > 0 && slope_floor(x,down,edge,floor);
        bool flat = crossed && (blocks(x-halfWidth,edge,dy>0) || blocks(x+halfWidth-1,edge,dy>0));
        if (flat || ramp) {
            if (ramp && (!flat || floor < face)) face = floor;
            grounded = dy > 0;
            jump.y = -face-(grounded ? 0 : height);
            jump.speed_y = 0;
            break;
        }
        down += dy;
        travel -= dy;
    }
    return true;
}

// Resolve an ordinary small walker's directional contact. The host
// confirms the transition after all slots have completed this input tick.
int MobilePreview::requested_link(unsigned slot) const {
    if (!active || slot >= start.players || !ride.rendered || ride.pending ||
        !(ride.walking & (1u<<slot))) return -1;
    VDSlotInput pad{};
    if (!vd_frame_input(slot,&pad)) return -1;
    pad.down &= ~ride.arrivalHeld[slot];
    const auto &p = ride.walkers[slot];
    const int x = p.x/pixel, y = -p.jump.y/pixel;
    auto flags = [](int px, int py) -> uint32_t {
        if (px < 0 || py < 0) return 0;
        int tile = vd_course_map_cell(px/16,py/16);
        uint32_t value = 0;
        return tile >= 0 && vd_course_tile_flags(tile,nullptr,&value) ? value : 0;
    };
    auto at = [&](int px, int py) -> int {
        constexpr unsigned skip[4] = {4,2,0,0};
        for (unsigned i=0; i<start.records[5]; ++i) {
            VDCourseLink e{};
            if (!vd_course_link(i,&e) || e.rectangle != ride.room ||
                (e.flags & (0x80|skip[slot]))) continue;
            int w = 32, h = 16;
            if (e.kind == 14 || (e.kind >= 16 && e.kind <= 19)) w = 16;
            if (e.kind == 15) w = 48;
            if (e.kind == 5 || e.kind == 6) { w = 16; h = 32; }
            if (px >= int(e.x) && px < int(e.x)+w &&
                py >= int(e.y) && py < int(e.y)+h) return int(i);
        }
        return -1;
    };
    // Match the two halves of normal pipes. Tiny-only mouths require a
    // different body and cannot be traversed by the preview's small form.
    if ((pad.down & 0xc0) == 0x40 && p.grounded) {
        uint32_t door = flags(x,y-1);
        if (door >= 0x01000000 && door <= 0x01000005 && door != 0x01000002) {
            constexpr int offset[] = {16,0,8,24,8,-8};
            return at((x&~15)+offset[door&255],y-1);
        }
    }
    bool down = (pad.down & 0xc0) == 0x80;
    if ((down && p.grounded) || ((pad.down & 0xc0) == 0x40 && !p.grounded)) {
        int row = down ? y : y-13;
        uint32_t mouth = flags(x-4,row) & ~0xe0u;
        uint32_t left = down ? 0x01010000u : 0x01010002u;
        if (mouth == left || mouth == left+1) {
            int center = ((x-4)&~15)+(mouth == left ? 16 : 0);
            if (x+4 < center+16) return at(center,down ? y : row&~15);
        }
    }
    unsigned horizontal = pad.down & 0x30;
    if (p.grounded && (horizontal == 0x10 || horizontal == 0x20)) {
        bool left = horizontal == 0x20;
        int column = x+(left ? -6 : 5);
        uint32_t pair = left ? 0x0101000bu : 0x01010009u;
        uint32_t lower = flags(column,y-1)&~0xe0u, upper = flags(column,y-12)&~0xe0u;
        if (lower == pair && (upper == pair || upper == pair-1)) return at(column&~15,y-1);
    }
    return -1;
}
