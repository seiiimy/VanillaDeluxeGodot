// One step of the game inside the core process: hand the input over, run it, publish the result.
//
// THIS IS THE HAND-OVER CALL of the core side. host_step() runs when the display asks for a step (link_step in
// link_client.cpp is the other end). Whoever changes when or how often the game steps, or runs previews and goes back,
// does it here. Nothing else calls hw_step().
#include <stdlib.h>
#include <string.h>
#include "../../coop/group.h"
#include "../../achievements/achievements.h"
#include "../../platform/platform.h"
#include "../link_os.h"
#include "host.h"
#include "../../platform/host_sound.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

extern "C" int deluxe_quiet;
extern "C" int toad_quiet;
extern "C" int cheats_on;
static uint32_t steps;

// Which screen has the action: the one with the main engine. With 3D on both screens (Trampoline Time, Bounce and Trounce) the game
// gives it to the other screen in every step, and the display would swap its large and its small picture 60 times per second. So a
// change counts when it has stayed for three steps, and while it goes to and fro it is the upper one, as in the other minigames.
int host_top_is_main(void) {
    static uint32_t seen = ~0u;
    static int shown = 1;
    seen = seen << 1 | (hw_top_is_main != 0);
    if (__builtin_popcount((seen ^ seen >> 1) & 0x3ff) > 3) shown = 1;
    else if ((seen & 7) == 7) shown = 1;
    else if ((seen & 7) == 0) shown = 0;
    return shown;
}

void host_sound(uint32_t muted) {
    snd_muted = muted & 1;
    deluxe_quiet = muted >> 1 & 1;
    cheats_on = muted >> 2 & 15;
    toad_quiet = muted >> 6 & 1;
    sound_levels(10 - (int) (muted >> 8 & 255), 10 - (int) (muted >> 16 & 255));
}

int host_boot(const uint8_t *rom, uint32_t rom_size, const LinkCommand *c) {
    host_sound(c->muted);
    if (host_link->save_size && hw_save_set(host_link->save, host_link->save_size) != 0) return 100;
    return hw_boot(rom, rom_size);
}

static LinkFrame *next_slot(uint32_t *slot) {
    uint32_t s = steps ? (host_link->newest + 1) % LINK_SLOTS : 0;
    if (s == host_link->reading) s = (s + 1) % LINK_SLOTS;  // 3 slots: one is newest, one may be read, one is free
    *slot = s;
    return &host_link->frame[s];
}

static void publish_sound(void) {
    int n = snd_ready();
    static int16_t part[1024][2];
    while (n > 0) {
        const int now = n < 1024 ? n : 1024;
        snd_mix(part[0], now);
        n -= now;
        for (int i = 0; i < now; i++) {
            const uint32_t at = host_link->audio_written;
            if (at - host_link->audio_taken >= LINK_AUDIO) return;  // nobody listens: let it go
            memcpy(host_link->audio[at % LINK_AUDIO], part[i], 4);
            host_link->audio_written = at + 1;
        }
    }
}

void host_messages(void) {
    static char *open;     // did not fit yet
    for (;;) {
        if (!open) {
            const char *text = ra_message();
            if (!text) return;
            open = _strdup(text);
            if (!open) return;
        }
        const uint32_t size = (uint32_t) strlen(open), at = host_link->cheevo_written;
        const bool never = size + 4 > LINK_CHEEVO_TEXT;
        if (!never && LINK_CHEEVO_TEXT - (at - host_link->cheevo_taken) < size + 4) return;
        for (uint32_t i = 0; !never && i < size + 4; i++) host_link->cheevo_text[(at + i) % LINK_CHEEVO_TEXT] = i < 4 ? (uint8_t) (size >> i * 8) : (uint8_t) open[i - 4];
        if (!never) InterlockedExchange((volatile LONG *) &host_link->cheevo_written, (LONG) (at + size + 4));
        memset(open, 0, size);   // it can have a password in it
        free(open);
        open = nullptr;
    }
}

static void publish(LinkFrame *f, const LinkCommand *c) {
    f->input_number = c->input.number;
    f->time_input = c->input.time;
    f->top_is_main = host_top_is_main();
    f->have = c->want;
    if (c->want & LINK_PICTURES)
        for (int s = 0; s < 2; s++) memcpy(f->picture[s], hw_screen[s == 0 ? !hw_top_is_main : hw_top_is_main != 0], sizeof f->picture[s]);
    const char *state = hw_state_json();
    strncpy(f->state, state ? state : "{}", sizeof f->state - 1);
    uint32_t size = 0;
    f->adventure_writes = 0;
    const uint8_t *save = hw_save_get(&size);
    if (save && size == LINK_SAVE && !group_running() && f->save_writes != (uint32_t) hw_save_writes + 1) {
        memcpy(f->save, save, LINK_SAVE);
        f->save_writes = (uint32_t) hw_save_writes + 1;  // 0 = this slot has no save data yet
    }
    host_lists_pack(f, c->want);
}

int host_step(const LinkCommand *c) {
    int count = c->arg[0] < 1 ? 1 : c->arg[0];
    host_sound(c->muted);
    while (count--) {
        uint32_t slot;
        LinkFrame *f = next_slot(&slot);
        f->number = 0;
        f->time_begin = link_now();
        // Pictures cost half of the time. In Deluxe nobody looks at them.
        hw_no_draw = !(c->want & LINK_PICTURES);
        host_lists_want(c);
        host_play(&c->input);
        ra_step(hw_frame);
        publish_sound();
        publish(f, c);
        f->time_end = link_now();
        f->number = ++steps;
        host_link->newest = slot;
    }
    return 0;
}
