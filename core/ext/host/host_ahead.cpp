// The game on its own clock inside the core process (LINK_RUN): steps, previews and corrections by core/platform/ahead.h.
// The display only picks up finished pictures (link_show.h). It never asks for a step and never waits for one.
//
// This thread sleeps until the next step is due or until the controller thread of the display writes a changed input into
// LinkMemory.input and sets the request event. Then it corrects the previews and publishes the new picture.
#include <string.h>
#include "../../coop/coop.h"
#include "../../coop/group.h"
#include "../../platform/ahead.h"
#include "../../platform/platform.h"
#include "../../platform/state.h"
#include "../link_os.h"
#include "gfx2d.h"
#include "gfx3d.h"
#include "wide.h"
#include "host.h"
#include "../../platform/host_sound.h"
#include "../../net/net_api.h"
#include "../../net/visit_net.h"
#include "../../achievements/achievements.h"
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

static bool running, held, plays;  // plays: held, and the music goes on
static int64_t plays_at;
static LinkCommand wish;           // what the display wants to see, from the last LINK_RUN
static uint32_t input_taken;
static uint32_t published;         // counts up with every finished picture
static uint32_t shown_step;        // of the run that is going on
static int64_t run_began;
static HANDLE timer;

extern "C" bool host_ahead_running(void) { return running; }

// ---------------------------------------------------------------- pictures
static LinkFrame *free_slot(uint32_t *slot) {
    // The newest ones stay: the display may need the picture of this moment and the one prepared after it. The oldest is
    // reused, but never the one the display is reading.
    for (;;) {
        const uint32_t reading = host_link->reading;
        uint32_t best = LINK_SLOTS;
        for (uint32_t s = 0; s < LINK_SLOTS; s++)
            if (s != reading && (best == LINK_SLOTS || (int32_t) (host_link->frame[s].number - host_link->frame[best].number) < 0)) best = s;
        LinkFrame *f = &host_link->frame[best];
        const uint32_t number = f->number;
        InterlockedExchange((volatile LONG *) &f->number, 0);
        if (InterlockedCompareExchange((volatile LONG *) &host_link->reading, 0, 0) != (LONG) best) {
            *slot = best;
            return f;
        }
        InterlockedExchange((volatile LONG *) &f->number, (LONG) number);  // it began to read this one just now: old, but still whole
    }
}

static void before(uint32_t step, int shown) {
    (void) step;
    run_began = link_now();
    hw_no_draw = !(shown && (wish.want & LINK_PICTURES));
    host_lists_want(&wish);
    // Lists compare a picture with the one before it, and that needs the step before. Earlier ones need nothing.
    wide_shown = shown;
    wide_skip_pass = ahead_to_go() > 2;
    hw_hidden = ahead_to_go() > 2;
}

extern "C" void host_partner_after(uint32_t step, uint32_t want);  // host_partner.cpp
static void after(uint32_t step, int shown) {
    host_partner_after(step, wish.want);
    visit_net_after(step);
    if (!shown) return;
    shown_step = step;
    uint32_t slot;
    LinkFrame *f = free_slot(&slot);
    f->time_begin = run_began;
    f->top_is_main = host_top_is_main();
    f->have = wish.want;
    if (wish.want & LINK_PICTURES)
        for (int s = 0; s < 2; s++) memcpy(f->picture[s], hw_screen[s == 0 ? !hw_top_is_main : hw_top_is_main != 0], sizeof f->picture[s]);
    const char *state = hw_state_json();
    strncpy(f->state, state ? state : "{}", sizeof f->state - 1);
    host_lists_pack(f, wish.want);
    if (wish.want & LINK_PICTURES)
        for (int p = 1; p < (net_playing() ? net_own_seats() : coop_players); p++) {     // minigames: the screens of the other players on this PC
            const uint32_t *screens = group_picture(net_playing() ? net_own_place() + p : p);
            const char name[] = {'c', 'o', 'n', 's', 'o', 'l', 'e', (char) ('1' + p), 0};
            void *to = screens ? host_array(f, name, LINK_U8, 2 * 192 * 256 * 4) : nullptr;
            if (to) memcpy(to, screens, 2 * 192 * 256 * 4);
        }
    f->time_end = link_now();
    host_link->writing = slot;   // finish() gives it its times and its number
}

// Online: whose buttons come from here, which object they move, and how far everybody's real buttons are known.
static bool together(void) { return net_playing() || visit_net_remote(); }     // somebody at another PC plays, too
static void online(LinkFrame *f) {
    f->own_player = f->own_players = f->own_id = 0;
    if (!together()) return;
    const bool open = !net_playing();       // an open game (core/net/visit_net.h) or one of a fixed group
    const int own = open ? visit_net_seat() : net_own_place();
    f->own_players = ((1u << (open ? visit_net_seats() : net_own_seats())) - 1) << own;
    sound_show_own(f->own_players);
    f->own_player = (uint32_t) own + 1;
    for (int p = 0; p < 4; p++) f->confirmed[p] = open ? visit_net_confirmed(p) : net_confirmed(p);
    unsigned size;
    const void *character = state_scene() == 3 ? state_player_memory(own, &size) : nullptr;
    static StateObject list[512];
    for (int i = 0, n = character ? state_objects(list, 512) : 0; i < n; i++)
        if (list[i].address == character) f->own_id = (uint32_t) list[i].id;
}

static void finish(void) {
    LinkFrame *f = &host_link->frame[host_link->writing];
    const AheadPicture *p = ahead_picture(shown_step);
    if (!p) return;
    memcpy(&f->ahead, p, sizeof *p);
    f->time_input = p->input_time;
    f->input_number = input_taken;
    f->final_step = ahead_final_step();
    online(f);
    f->past_number = host_link->past_written;
    // The UI extracts confirmed campaign records on both peers. Never persist
    // the temporary chip as a player's own file, including on disconnect.
    f->adventure_writes = group_running() ? 0 : ahead_visit_data(f->adventure);
    f->save_writes = group_running() || (visit_net_on() && !visit_net_keeps_file()) ||
        (net_playing() && !coop_campaign()) ? 0 : ahead_save_data(f->save);
    MemoryBarrier();
    InterlockedExchange((volatile LONG *) &f->number, (LONG) ++published);
    host_link->newest = host_link->writing;
}

// Several players on this PC: the campaign together, or one console each for the minigames.
static bool several(void) { return coop_campaign() || group_running(); }

// One step with the buttons of everybody on this PC.
static void play_all(const AheadInput *in) {
    visit_input(in->pad);
    if (!several()) {
        hw_step(in->pad[0] & 0x1ffffff, in->touch_x, in->touch_y);
        return;
    }
    if (coop_campaign()) start_options(in->pad[0]);
    CoopPad p[COOP_MAX_PLAYERS];
    p[0] = {(uint16_t) (in->pad[0] & 0x7fff), in->touch_x, in->touch_y};
    for (int i = 1; i < COOP_MAX_PLAYERS; i++) p[i] = {(uint16_t) (in->pad[i] & 0x7fff), in->more[i - 1].x, in->more[i - 1].y};
    coop_step(p);
}
static void run_together(uint32_t, const AheadInput *in) { play_all(in); }
static void finished(uint32_t step) {
    if (!several()) ra_step(step);
    host_state_step(step);
}
extern "C" void host_play(const LinkInput *i) {
    const AheadInput in = {{i->pad[0], i->pad[1], i->pad[2], i->pad[3]}, i->pen[0][0], i->pen[0][1],
                           {{i->pen[1][0], i->pen[1][1]}, {i->pen[2][0], i->pen[2][1]}, {i->pen[3][0], i->pen[3][1]}}};
    play_all(&in);
}

static void push_sound(void) {
    static int16_t part[1024][2];
    for (int n; (n = ahead_take_sound(part[0], 1024)) > 0;)
        for (int i = 0; i < n; i++) {
            const uint32_t at = host_link->audio_written;
            if (at - host_link->audio_taken >= LINK_AUDIO) break;  // nobody listens: let it go
            memcpy(host_link->audio[at % LINK_AUDIO], part[i], 4);
            host_link->audio_written = at + 1;
        }
}

static void take_inputs(void) {
    const uint32_t written = host_link->input_written;
    MemoryBarrier();
    if (written - input_taken > LINK_INPUTS / 2) input_taken = written - LINK_INPUTS / 2;
    for (; input_taken != written; input_taken++) {
        const LinkInput in = host_link->input[input_taken % LINK_INPUTS];
        if (net_playing() && net_own_seats() > 1) net_inputs(in.pad, in.pen);
        else if (net_playing()) net_input((in.pad[0] | in.pad[1] | in.pad[2] | in.pad[3]) & 0x7fff,  // one player on this PC, with any controller
                                          in.pen[0][0], in.pen[0][1]);
        else if (visit_net_on()) {
            const int seat = visit_net_seat(), many = visit_net_seats();
            for (int i = 0; i < many && visit_net_listens(); i++) {
                uint32_t pad = in.pad[i];
                if (many == 1) for (int k = 1; k < 4; k++) pad |= in.pad[k] & 0x7fff;       // one player on this PC, with any controller
                const uint32_t own = seat + i != 0 ? 0x7fff : visit_on ? 0x3fffff : 0x1ffffff;      // open: what lies above belongs to visit.h
                visit_net_held(i, pad & own);
                ahead_stamp((uint32_t) (seat + i), (pad & own) | visit_net_bits(i), in.pen[i][0], in.pen[i][1], in.time);
            }
        } else {
            for (uint32_t p = 0; p < 4; p++) ahead_stamp(p, in.pad[p] & (p == 0 ? 0x1ffffff : 0x7fff), in.pen[p][0], in.pen[p][1], in.time);
        }
    }
}

// ---------------------------------------------------------------- commands
// arg[0]: 0 = back to steps on request, 1 = run, 2 = hold (the time does not count), 3 = hold, but the music goes on. arg[1]: AheadConfig.show
extern "C" int host_ahead_command(const LinkCommand *c) {
    wish = *c;
    host_sound(c->muted);
    const int64_t now = link_now();
    if (c->arg[0] == 0) {
        host_ahead_stop();  // closes the saves, too: with open ones hw_step() may not reset the console by itself
        return 0;
    }
    if (!running) {
        AheadConfig a = {};
        a.rate = link_clock_rate();
        a.steps_per_second = 60;
        a.show = c->arg[1];
        a.local = several() ? (1u << coop_players) - 1 : 1;
        a.run = run_together;
        a.before = before;
        a.after = after;
        a.final = finished;
        input_taken = host_link->input_written ? host_link->input_written - 1 : 0;  // what is held now
        // An online game starts the scheduler itself as soon as everybody is ready, see core/net/net_ahead.cpp.
        visit_net_config(&a);
        if (net_playing()) net_show(before, after);
        else if (!visit_net_starts_itself() && ahead_start(&a, now) != 0) return -1;
        published = host_link->frame[host_link->newest].number;
        // Quick to wake up: a press should not wait for a time slice of something else. It works less than 2 of 16 ms.
        SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
        if (!timer) timer = CreateWaitableTimerExW(nullptr, nullptr, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
        running = true;
    }
    if (together()) {        // stays as it is: a common game cannot stand still for one player, and show is the same for all
        if (held) ahead_pause(0, now);
        held = plays = false;
        visit_net_stands(0);
        return 0;
    }
    ahead_set_show(c->arg[1]);
    if (c->arg[0] == 3 && !plays) plays_at = held ? now : ahead_next_time();
    held = c->arg[0] >= 2, plays = c->arg[0] == 3;
    ahead_pause(held, now);
    visit_net_stands(held);
    return 0;
}

// Works until the display has a new command. Returns false when the display is gone.
extern "C" bool host_ahead_run(uint32_t request, void *event, void *display) {
    while (host_link->request != request) {
        take_inputs();
        const int did = net_playing() ? net_work() : visit_net_on() ? visit_net_work(link_now()) : ahead_work(link_now());
        host_messages();
        if (held) ra_idle();
        if (did & AHEAD_NEW_PICTURE) finish();
        if (did & AHEAD_NEW_SOUND) push_sound();
        if (did) continue;
        if (held) {
            DWORD count = 2, ms = 50;
            if (plays) {
                const int64_t rate = link_clock_rate();
                if (link_now() - plays_at > rate / 5) plays_at = link_now();  // this PC stood still
                for (; link_now() >= plays_at; plays_at += rate / 60)
                    if (ahead_music() & AHEAD_NEW_SOUND) push_sound();
                LARGE_INTEGER due;
                due.QuadPart = -((plays_at - link_now()) * 10000000 / rate) - 1;
                if (timer && due.QuadPart < 0 && SetWaitableTimer(timer, &due, 0, nullptr, nullptr, FALSE)) count = 3;
                ms = 20;
            }
            HANDLE list[3] = {event, display, timer};
            InterlockedExchange((volatile LONG *) &host_link->core_sleeps, 1);
            const DWORD w = host_link->request == request ? (DWORD) WAIT_OBJECT_0 : WaitForMultipleObjects(count, list, FALSE, ms);
            host_link->core_sleeps = 0;
            if (w == WAIT_OBJECT_0 + 1) return false;
            continue;
        }
        // Nothing to do. The controller thread sets the event for a press, the display for a command.
        InterlockedExchange((volatile LONG *) &host_link->core_sleeps, 1);
        if (host_link->request == request || host_link->input_written != input_taken) {
            host_link->core_sleeps = 0;
            continue;
        }
        const int64_t rate = link_clock_rate();
        int64_t left = ahead_next_time() - link_now();
        // Online the network thread sets the event for every step and every packet that changes something.
        if (together() && left < rate / 1000) left = rate / 1000;
        if (visit_net_starts_itself() && !visit_net_listens()) left = rate / 500;       // it waits for the record of the others
        HANDLE list[3] = {event, display, timer};
        DWORD ms = left <= 0 ? 0 : (DWORD) (left * 1000 / rate) + 1, count = 2;
        if (timer && left > 0) {
            LARGE_INTEGER due;
            due.QuadPart = -(left * 10000000 / rate) - 1;
            if (SetWaitableTimer(timer, &due, 0, nullptr, nullptr, FALSE)) count = 3, ms += 5;
        }
        const DWORD w = WaitForMultipleObjects(count, list, FALSE, ms > 50 ? 50 : ms);
        host_link->core_sleeps = 0;
        if (w == WAIT_OBJECT_0 + 1) return false;
    }
    return true;
}

extern "C" void host_ahead_stop(void) {
    if (running) ahead_stop();
    state_close();
    wide_shown = 1, wide_skip_pass = 0;
    running = false;
}
