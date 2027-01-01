// See net_host.h
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdlib.h>
#include <string.h>
#include "coop.h"
#include "deluxe.h"
#include "group.h"
#include "platform.h"
#include "net_ahead.h"
#include "net_api.h"
#include "net_host.h"
#include "host_save.h"
#include "visit_net.h"

static void run(const uint32_t pad[4], const int touch_x[4], const int touch_y[4]) {
    CoopPad p[COOP_MAX_PLAYERS];
    for (int i = 0; i < COOP_MAX_PLAYERS; i++) p[i] = {(uint16_t) pad[i], (int16_t) touch_x[i], (int16_t) touch_y[i]};
    coop_step(p);
}

// Text after "KEY":" in the host's settings, which are JSON made by our own menu. Values hold no quotes and no backslashes.
static bool text_of(const char *settings, const char *key, char *out, size_t size) {
    const char *at = strstr(settings, key);
    if (!at) return false;
    at += strlen(key);
    size_t n = strcspn(at, "\"\\");
    if (at[n] != '"' || n >= size) return false;
    memcpy(out, at, n);
    out[n] = 0;
    return true;
}

// Every PC starts the same game: a fixed clock, the settings of the host, and an empty save memory, for the campaign with
// the host's file in it. Mario vs. Luigi: only the view differs. The campaign for 2 to 4 shares one view, unless two play and the
// host wants a camera for each.
static int prepare(const char *settings) {
    if (!hw_rom) return 1;
    static uint8_t blank[0x2000];
    memset(blank, 0xff, sizeof blank);
    const uint8_t *rom = hw_rom;
    const uint32_t size = hw_rom_size;
    if (strstr(settings, "\"mode\":\"minigames\"")) {   // every PC runs the console of every player
        CoopSession all = {COOP_MINIGAMES, net_players(), net_own_place(), 0, 1, 0, {}, {}};
        const char *luck = strstr(settings, "\"luck\":");
        if (luck) all.seed = strtoul(luck + 7, nullptr, 10);
        net::net_ahead_versus(true);
        // Several players on this PC: their consoles draw, too
        int drawn = 0;
        for (int s = 1; s < net_own_seats(); s++) drawn |= 1 << (net_own_place() + s);
        return group_start(&all, drawn) ? 7 : 0;
    }
    group_end();
    hw_shutdown();
    const bool campaign = strstr(settings, "\"mode\":\"coop\"") != nullptr;
    static char file[SAVE_TEXT];
    const bool goes_on = campaign && text_of(settings, "\"file\":\"", file, sizeof file) && file[0];
    if (goes_on && save_put_file(blank, 0, file)) return 4;
    hw_fixed_clock = 1;
    if (hw_save_set(blank, sizeof blank)) return 2;
    if (hw_boot(rom, size)) return 3;
    CoopSession s = {COOP_VERSUS, 2, net_host_own_character(), COOP_START_VERSUS, 1, 0, {}};
    if (campaign) {
        CoopSession together = {COOP_CAMPAIGN, net_players(), 0, COOP_START_MAP, 1, 0, {}, {}};
        together.rules.deluxe = strstr(settings, "\"deluxe\":true") != nullptr;
        if (strstr(settings, "\"own_camera\":true") && (together.players == 2 || net_one_each())) {  // with two at one PC all see one picture
            together.rules.camera = COOP_CAMERA_OWN;
            together.view = net_own_place();
        }
        // Who everybody is, when somebody chose in the room: for each player how many figures further than usual (CoopRules.who)
        int who[net::MAX_PLAYERS][3];
        if (net::who_of_room(settings, who))
            for (int p = 0, seat = 0; p < net::MAX_PLAYERS; p++)
                for (int i = 0; i < 3 && who[p][i] >= 0 && seat < COOP_MAX_PLAYERS; i++, seat++) together.rules.who |= ((who[p][i] - seat) & 3) << (seat * 2);
        net::net_ahead_versus(false);
        if (core_start(0, 0, goes_on ? CORE_START_CONTINUE : CORE_START_NEW)) return 6;
        return coop_start(&together) ? 5 : 0;
    }
    net::net_ahead_versus(true);
    return coop_start(&s) ? 5 : 0;
}

// A room of friends becomes an open game (visit_net.h): the PC that keeps it starts the campaign with its own file, alone and open. The others join
// it at once, from the description that every open game has.
static int prepare_open(const char *settings) {
    if (!hw_rom) return 1;
    static uint8_t blank[0x2000];
    static char file[SAVE_TEXT];
    memset(blank, 0xff, sizeof blank);
    const uint8_t *rom = hw_rom;
    const uint32_t size = hw_rom_size;
    group_end();
    hw_shutdown();
    const bool goes_on = text_of(settings, "\"file\":\"", file, sizeof file) && file[0];
    if (goes_on && save_put_file(blank, 0, file)) return 4;
    hw_fixed_clock = 1;
    if (hw_save_set(blank, sizeof blank)) return 2;
    if (hw_boot(rom, size)) return 3;
    net::net_ahead_versus(false);
    if (core_start(0, 0, goes_on ? CORE_START_CONTINUE : CORE_START_NEW)) return 6;
    deluxe_reset(strstr(settings, "\"deluxe\":true") != nullptr);
    return 0;
}

extern "C" {
void net_host_open(char (*status)[NET_STATUS_SIZE], volatile uint32_t *number, void *event) {
    net_prepare = prepare;
    net_run = run;
    visit_net_prepare = prepare_open;
    net_publish(status, number, event);
}
int net_host_command(const char *line) { return net_command(line); }
void net_host_close(void) {
    visit_net_close();
    net_command("leave");
    net_command("close");
    group_end();
}
int net_host_own_character(void) { return net_own_place(); }
}
