// Plays the game with scripted buttons for several players, without a window.
//
// coop_test ROM [options]
//   --mode versus|campaign|off   --players N   --view K   --start title|versus|map   --seed HEX
//   --p FILE           buttons of the next player (first --p = player 1 ...). Lines: "[@KIND[#N]] FROM TO BUTTONS"
//                      FROM and TO count steps, both included, from power-on, or with @KIND from the last start of that scene
//                      (3 level, 5 rules, 6 opponent, 9 map, 13 intro card, 10 result), #N = only its N-th start.
//                      BUTTONS: RIGHT+B or TOUCH:x,y. "#" starts a comment
//   --bot MASK          players that run to the right by themselves in levels (1 = player 1, 3 = both)
//   --grab SEED         both players pick each other up and throw all the time. Counts it, and players inside walls
//   --no-carry         rule: nobody can be picked up
//   --mash SEED        all players press random buttons in levels. --spin: also R
//   --own-camera, --contact 0|1|2, --separate, --alone     rules of the campaign, see coop.h
//   --ice N              player 1 freezes the first enemy, runs into the ice with Y held, keeps it for N steps and lets go. 0: touches it without Y.
//                        Prints where the ice is. Player 2 waits. For 1-1
//   --who N              who they are, CoopRules.who: two bits for each player, how many figures further than usual
//   --steps N          stops after N steps (default 600)
//   --shots EVERY PREFIX, --shot STEP FILE     pictures, upper screen first
//   --main-shots   write only the gameplay framebuffer for explicit --shot frames
//   --camera W FILE    where the picture W DS pixels wide stands after every step
//   --lives STEP N     so many lives from this step on (several times)
//   --put X Y FROM TO  holds the first player at this place of the level (DS pixels) during these steps of the level
//   --put-who N        ... this player instead of the first one
//   --put-speed N      pixels a step on the way there
//   --hash-log FILE    the parts of coop_hash() after every step, for comparing two cores or two runs
//   --log EVERY        prints the players
//   --objects STEP     prints the running objects after that step
//   --numbers STEP     prints the numbers of the players that the comparison looks at
//   --verbose          prints scene changes
//   --level W L A      every level start loads this one
//   --save FILE        save memory at the start (never written)
//   --story            start file 1 as in a room, assert the first confirmed story, print clears
//   --personal         start file 1 without a room, print personal course and path flags
//   --story-out FILE   write the resulting test-only chip for the UI integration tests
//   --search-from N    try ordinary controller masks after a prefix (headless story only)
//   --trials FILE      after --steps, compare finite button sequences from the same rollback point
//   --trial-pipe SEC   accept up to 128 batches on stdin from compare_routes.py, then exit
//   --sprint           accept a safe forward run before trying all nine inputs
//   --chase            try waiting and braking before obstacles in scrolling rooms
//   --platforms        plan through landings and enemy bounces, then replan mid-jump
//   --pad-out FILE     write one input mask per player per frame
//   --no-draw          skips drawing
//   --continue          begins on the map of file 1, as the program and the online game do
//   --goal PREFIX      pictures of every end of a level, and who took the flag or beat the boss
//   --watch            fails when a player is held still for ever, nobody plays any more or the clock of the level stands
//   --turn STEP        the room is turned over then, as by the switch in the last castle (--level 7 9 0). May be given more than once
//   --hold STEP        player 2 is held still from this step on, for ever: the game must let him go
//   --power N          both wear this when the level starts
//   --tour E0,E1,...   goes through all areas of the level by the game's own way through doors, and to the first two again. En is an
//                      entrance of area n. Prints the least free memory of every area
//   --stay N           --tour: so many steps in every area (260)
//   --from STEP        goes back only from this step on
//   --at STEP          with --twice: also compares after each of the 40 steps from here on
//   --twice            plays everything a second time and compares the complete memory byte by byte
//   --rollback N       after every step beyond 60: goes back N steps and plays them again; the state must be the same
// At the end: one line with coop_hash and the hash of the complete memory.
#define WIN32_LEAN_AND_MEAN
#include <algorithm>
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <vector>
#include "coop.h"
#include "story_progress.h"
#include "../../deluxe/deluxe.h"
#include "platform.h"
#include "state.h"
#include "wide.h"
#include "../../achievements/ds_map.h"
#include "ds_heap.h"

struct Input { int kind, nth, from, to; unsigned pad; int x, y; };
extern "C" uint8_t hw_main_arena[];
extern "C" const uint8_t *coop_bot_slot(void);
static std::vector<Input> sInput[COOP_MAX_PLAYERS];

static unsigned sGrabSeed;
static bool read_input(const char *path, std::vector<Input> &out) {
    static const struct { const char *name; unsigned bit; } kNames[] = {
        {"A", PADB_A}, {"B", PADB_B}, {"SELECT", PADB_SELECT}, {"START", PADB_START}, {"RIGHT", PADB_RIGHT},
        {"LEFT", PADB_LEFT}, {"UP", PADB_UP}, {"DOWN", PADB_DOWN}, {"R", PADB_R}, {"L", PADB_L}, {"X", PADB_X}, {"Y", PADB_Y}};
    FILE *f = fopen(path, "r");
    if (!f) return false;
    char line[256];
    while (fgets(line, sizeof line, f)) {
        Input in = {-1, 0, 0, 0, 0, -1, -1};
        char keys[128], *at = line;
        if (line[0] == '#') continue;
        if (*at == '@') {
            in.kind = strtol(at + 1, &at, 10);
            if (*at == '#') in.nth = strtol(at + 1, &at, 10);
        }
        if (sscanf(at, "%d %d %127s", &in.from, &in.to, keys) != 3) continue;
        for (char *k = strtok(keys, "+"); k; k = strtok(nullptr, "+")) {
            if (sscanf(k, "TOUCH:%d,%d", &in.x, &in.y) == 2) continue;
            bool known = false;
            for (auto &n : kNames)
                if (!strcmp(n.name, k)) in.pad |= n.bit, known = true;
            if (!known) fprintf(stderr, "unknown button %s\n", k);
        }
        out.push_back(in);
    }
    fclose(f);
    return true;
}

static void write_bmp(const char *path, bool mainOnly = false) {
    const int w = 256, h = mainOnly ? 192 : 384;
    FILE *f = fopen(path, "wb");
    if (!f) return;
    uint8_t head[54] = {'B', 'M'};
    *(uint32_t *) (head + 2) = 54 + w * h * 4;
    *(uint32_t *) (head + 10) = 54;
    *(uint32_t *) (head + 14) = 40;
    *(int32_t *) (head + 18) = w;
    *(int32_t *) (head + 22) = -h;
    *(uint16_t *) (head + 26) = 1;
    *(uint16_t *) (head + 28) = 32;
    fwrite(head, 1, 54, f);
    for (int y = 0; y < h; y++) {
        uint32_t row[256];
        const uint32_t *src = hw_screen[mainOnly || ((y < 192) == (hw_top_is_main != 0)) ? 0 : 1][y % 192];
        for (int x = 0; x < w; x++) row[x] = (src[x] & 0xff00ff00) | (src[x] >> 16 & 0xff) | (src[x] & 0xff) << 16;
        fwrite(row, 4, w, f);
    }
    fclose(f);
}

static volatile LONG sBeat;
static HANDLE sMain;
static DWORD WINAPI watchdog(void *) {
    for (LONG last = -1, still = 0;;) {
        Sleep(1000);
        still = sBeat == last ? still + 1 : 0;
        last = sBeat;
        if (still < 120) continue;  // seconds. A busy PC may give a test no time for a while
        SuspendThread(sMain);
        CONTEXT c;
        c.ContextFlags = CONTEXT_FULL;
        GetThreadContext(sMain, &c);
        char name[600];
        host_name_of((void *) (UINT_PTR) c.Eip, name, sizeof name);
        fprintf(stderr, "[step %u] no progress for 120 seconds, at %s\n", hw_frame, name);
        int shown = 0;
        for (DWORD *p = (DWORD *) (UINT_PTR) c.Esp, n = 0; n < 600 && shown < 14; n++) {
            if (IsBadReadPtr(p + n, 4)) break;
            host_name_of((void *) (UINT_PTR) (p[n] - 1), name, sizeof name);
            if (name[0] != '?' && strchr(name, '(')) fprintf(stderr, "  %s\n", name), shown++;
        }
        fflush(stderr);
        TerminateProcess(GetCurrentProcess(), 4);
    }
}

// The normal crash report is not reached from every game stack, so this looks first.
static LONG CALLBACK on_crash(EXCEPTION_POINTERS *e) {
    const EXCEPTION_RECORD *r = e->ExceptionRecord;
    if (r->ExceptionCode != EXCEPTION_ACCESS_VIOLATION && r->ExceptionCode != EXCEPTION_ILLEGAL_INSTRUCTION &&
        r->ExceptionCode != EXCEPTION_STACK_OVERFLOW && r->ExceptionCode != EXCEPTION_PRIV_INSTRUCTION) return EXCEPTION_CONTINUE_SEARCH;
    if (state_is_open()) return EXCEPTION_CONTINUE_SEARCH;  // write protected pages
    static int once;
    if (once++) return EXCEPTION_CONTINUE_SEARCH;
    const CONTEXT *c = e->ContextRecord;
    char name[600];
    fprintf(stderr, "[step %u] crash %08lx at %08lx, address %08lx, esp %08lx\n", hw_frame, r->ExceptionCode, c->Eip,
            r->NumberParameters > 1 ? (DWORD) r->ExceptionInformation[1] : 0, c->Esp);
    fflush(stderr);
    host_name_of((void *) (UINT_PTR) c->Eip, name, sizeof name);
    fprintf(stderr, "  %s\n", name);
    DWORD *p = (DWORD *) (UINT_PTR) (c->Esp & ~3u);
    MEMORY_BASIC_INFORMATION m;
    int room = VirtualQuery(p, &m, sizeof m) ? (int) ((BYTE *) m.BaseAddress + m.RegionSize - (BYTE *) p) / 4 : 0;
    for (int n = 0, shown = 0; n < room && shown < 24; n++) {
        if (p[n] < 0x10001000 || p[n] > 0x11000000) continue;
        host_name_of((void *) (UINT_PTR) (p[n] - 1), name, sizeof name);
        if (name[0] != '?' && strchr(name, '(')) fprintf(stderr, "  %s\n", name), shown++;
    }
    fflush(stderr);
    TerminateProcess(GetCurrentProcess(), 3);
    return EXCEPTION_CONTINUE_SEARCH;
}

static struct { int kind, start, count[400]; } sScene;

static unsigned sMash, sBot;
static bool sSpin;                     // the random buttons have R, too: the spin of the Deluxe mode
static unsigned next_random(unsigned *r) { return *r = *r * 1664525 + 1013904223, *r >> 8; }

// Only depends on the step, so going back gives the same again.
// Every player throws one ball after the other, player 4 stands in front. It has to be his own and hop along the ground. Kinds 2 and 3 are
// those of enemies: they fly up and hurt.
static bool sBalls;
static int sBallsBad, sBallsSeen[COOP_MAX_PLAYERS];
extern "C" void game_set_lives(int slot, int lives) __asm__("__Z17SetLivesRemainingii");
extern "C" int coop_bot_balls(int32_t *out);
static int balls_begun(int step) {
    static int begun = -1;
    if (sScene.kind == 3 && begun < 0) begun = step;
    return begun < 0 ? -1 : step - begun - 150;
}
static void balls(int step, int players) {
    const int at = balls_begun(step);
    if (at < 0 || at >= players * 60) return;
    int32_t b[16 * 5];
    const int n = coop_bot_balls(b);
    for (int i = 0; i < n; i++) {
        const int32_t *q = b + 5 * i;
        if (q[1] >= 0 && q[1] < COOP_MAX_PLAYERS) sBallsSeen[q[1]]++;
        if (q[0] == 2 || q[0] == 3 || q[1] > at / 60 || abs(q[2]) < 0x3000) sBallsBad++, printf("step %d: ball kind %d of player %d, speed %d %d WRONG\n", step, q[0], q[1] + 1, q[2], q[3]);
    }
}

static unsigned mash(int player, int step) {
    static const unsigned held[] = {PADB_RIGHT, PADB_RIGHT, PADB_RIGHT, PADB_LEFT, PADB_LEFT, PADB_DOWN, PADB_UP, 0};
    unsigned pad = 0, r;
    r = sMash * 7919 + player * 104729 + step / 24, next_random(&r), next_random(&r);
    pad |= held[next_random(&r) & 7];
    if (next_random(&r) & 3) pad |= PADB_Y;
    r = sMash * 6151 + player * 15485863 + step / 9, next_random(&r), next_random(&r);
    if (next_random(&r) % 5 < 2) pad |= PADB_A;
    if (sSpin && next_random(&r) % 4 == 0) pad |= PADB_R;
    return pad;
}

// Each candidate starts with a tick count followed by four masks per tick.
// This is for controller planning only. Publish no saves or exit results.
static bool compare_inputs(FILE *file, int start, int interval, bool pipe) {
    uint32_t checkpoint = state_save();
    uint64_t hash = state_hash();
    if (pipe) {
        printf("trial-ready %d\n", start);
        if (fflush(stdout)) return false;
    }
    unsigned remaining = 0, batches = 0, advances = 0;
    for (int test = 0; ; ++test) {
        bool advance = false;
        if (pipe && !remaining) {
            if (batches == 128) return true;
            int command;
            int rc = fscanf(file, "%d", &command);
            if (rc == EOF) return !ferror(file);  // host closed between batches
            if (rc != 1) return false;
            if (command == -1) {
                if (++advances > 128) return false;
                advance = true;
            } else {
                if (command < 1 || command > 128) return false;
                remaining = command;
                ++batches;
            }
            test = 0;
        }
        unsigned duration;
        const int rc = fscanf(file, "%u", &duration);
        if (rc == EOF) return !pipe && test > 0 && !ferror(file);
        if (rc != 1 || !duration || duration > 3600 || test >= 128) return false;
        // Consume one complete suffix before writing samples. Otherwise
        // long input and output can fill both anonymous pipes at once.
        struct Frame { CoopPad pads[COOP_MAX_PLAYERS]; };
        std::vector<Frame> frames(duration);
        for (auto &frame : frames) {
            for (int p = 0; p < 4; ++p) {
                unsigned mask;
                if (fscanf(file, "%u", &mask) != 1 || mask >= 4096) return false;
                frame.pads[p] = {0, -1, -1};
                frame.pads[p].buttons = mask;
            }
        }
        for (unsigned f = 0; f < duration; ++f) {
            ++sBeat;
            coop_step(frames[f].pads);
            if (!advance && (f + 1 == duration || (interval && f % interval == 0)))
                printf("trial %d %u %s\n", test, start + f, hw_state_json());
        }
        const uint64_t expected = advance ? state_hash() : 0;
        if (state_load(checkpoint) || state_hash() != hash) return false;
        if (advance) {
            // A host can choose only the first few ticks of a trial. Replay
            // precisely those inputs twice, checking both the old checkpoint
            // and the new state before accepting any further continuations.
            for (const auto &frame : frames) coop_step(frame.pads);
            checkpoint = state_save();
            hash = state_hash();
            if (hash != expected) return false;
            start += duration;
            printf("trial-advanced %d\n", start);
            if (fflush(stdout)) return false;
        } else if (pipe) {
            --remaining;
            printf("trial-ok %d\n", test);
            if (fflush(stdout)) return false;
        }
    }
}

static VOID CALLBACK trial_timeout(PVOID, BOOLEAN) {
    TerminateProcess(GetCurrentProcess(), 4);
}

// Search ordinary button inputs. Discarded runs are rolled back using the same
// machinery as netplay. The resulting trace must be replayed without search.
struct RouteSearch {
    static constexpr int span = 60;
    CoopPad plan[96][COOP_MAX_PLAYERS];
    bool adaptive = false, stalled = false;
    int progressArea = -1, highWater = -1000000, lastGain = 0, commitFrames = 0;
    int next = span;
    bool climb = false, platforms = false, sprint = false, chase = false;
    unsigned attempts = 0, decisions = 0;
    struct Landing { int slot, x, y; };
    std::vector<Landing> targets;
    size_t target = 0;
    int length = 0;

    // Choose a jump using normal controller inputs. Try a short run-up and
    // braking at several times. Never move a player or change the course.
    bool jump(int step, CoopPad *out) {
        if (next >= length && target < targets.size()) {
            const Landing goal = targets[target++];
            int32_t v[33];
            if (!coop_player_numbers(goal.slot, v) || !coop_player_plays(coop_player_object(goal.slot))) return false;
            const int dir = goal.x < v[0] / 4096 ? PADB_LEFT : PADB_RIGHT;
            const int reverse = dir == PADB_LEFT ? PADB_RIGHT : PADB_LEFT;
            const uint32_t start = state_save();
            const uint64_t hash = state_hash();
            int best = 10000000;
            length = 0;
            for (int delay : {1, 4, 8, 12, 16, 20, 26}) {
                for (int brake : {40, 27, 21, 15, 9, 4, 0}) {
                    CoopPad trial[span][COOP_MAX_PLAYERS] = {};
                    bool airborne = false;
                    for (int f = 0; f < span; ++f) {
                        ++sBeat;
                        for (auto &p : trial[f]) p = {0, -1, -1};
                        int press = PADB_Y | (f < delay + brake ? dir : reverse);
                        if (f >= delay && f < delay + 29) press |= PADB_A;
                        trial[f][goal.slot].buttons = press;
                        coop_step(trial[f]);
                        if (state_scene() != 3 || !coop_player_numbers(goal.slot, v) ||
                            !coop_player_plays(coop_player_object(goal.slot))) break;
                        if (!(v[14] & 1)) airborne = true;
                        if (!airborne || !(v[14] & 1) || f < delay + 8) continue;
                        const int error = abs(v[0] / 4096 - goal.x) + 5 * abs(v[1] / 4096 + goal.y)
                                          + abs(v[3] / 2048);
                        if (error < best) {
                            best = error;
                            length = f + 1;
                            memcpy(plan, trial, length * sizeof plan[0]);
                        }
                        break;
                    }
                    if (state_load(start) || state_hash() != hash) return false;
                    if (best < 6) break;
                }
                if (best < 6) break;
            }
            printf("Landing trial step %d length %d error %d\n", step, length, best);
            if (!length || best > 110) target = targets.size();
            next = 0;
        }
        if (next < length) memcpy(out, plan[next++], sizeof plan[0]);
        return true;
    }

    struct Front {
        int x = -1000000;
        int active = 0;
        bool stable = false;
    };
    Front front(int count) const {
        Front result;
        if (state_scene() != 3) return result;
        for (int seat = 0; seat < count; ++seat) {
            int32_t v[33];
            if (!coop_player_numbers(seat, v) || !coop_player_plays(coop_player_object(seat))) continue;
            result.active |= 1 << seat;
            if (v[0] / 4096 > result.x) {
                result.x = v[0] / 4096;
                result.stable = (v[14] & 1) || v[4] > 0;
            }
        }
        return result;
    }

    int score(int count) const {
        if (state_scene() != 3) return -10000000;
        int best = -1000000, alive = 0;
        for (int i = 0; i < count; ++i) {
            int32_t v[33];
            if (!coop_player_numbers(i, v) || !coop_player_plays(coop_player_object(i))) continue;
            ++alive;
            // Prefer forward travel, a high landing and a grounded or rising runner.
            int value = v[0] / 4096 + v[1] / 8192 + v[3] / 512 + v[4] / 1024;
            if (climb) value = v[1] / 4096 + v[4] / 1024;
            if (v[14] & 1) value += 22;
            if (value > best) best = value;
        }
        return best + alive * 42;
    }

    bool decide(int count, int step, CoopPad *out) {
        if (!targets.empty()) return jump(step, out);
        const int take = platforms ? 48 : span;
        const int horizon = platforms ? 96 : span;
        if (next >= (adaptive ? commitFrames : take)) {
            const Front before = (sprint || chase || adaptive) ? front(count) : Front{};
            if (adaptive) {
                // A pipe can lead from the far right to the next area's left edge.
                // Compare positions only within the same playable area.
                const int area = coop_bot_area();
                if (!decisions || (area >= 0 && area != progressArea) || before.x > highWater + 12) {
                    if (area >= 0) progressArea = area;
                    highWater = before.x;
                    lastGain = step;
                } else if (step - lastGain >= 432) {
                    printf("stalled: step %d last progress %d x %d\n", step, lastGain, highWater);
                    stalled = true;
                    return true;
                }
                commitFrames = take;
            }
            const uint32_t start = state_save();
            const uint64_t hash = state_hash();
            ++decisions;
            int best = -100000000;
            const int tries = adaptive ? (step - lastGain >= 96 ? 5 : 8) : chase ? 23 : platforms ? 15 : 9;
            for (int index = 0; index < tries; ++index) {
                const int attempt = adaptive ? (index * 7 + decisions - 1) % 15 : index;
                CoopPad trial[96][COOP_MAX_PLAYERS] = {};
                int value = 0;
                for (int f = 0; f < horizon; ++f) {
                    ++sBeat;
                    for (int i = 0; i < COOP_MAX_PLAYERS; ++i) {
                        int offset = (attempt * 7 + i * 11 + step / span * 3) % 45;
                        int held = attempt % 3 == 1 ? 8 : 25;
                        uint16_t buttons = PADB_RIGHT | PADB_Y;
                        if (attempt == 7 && f < 10) buttons = PADB_LEFT | PADB_Y;
                        if (climb) {
                            // Vertical courses need reversals to land on the next ledge.
                            bool left = attempt & 1;
                            if (attempt >= 2 && f >= 12 + (attempt / 2) * 7) left = !left;
                            if (attempt >= 6 && (i & 1)) left = !left;
                            buttons = PADB_Y | (left ? PADB_LEFT : PADB_RIGHT);
                            if (attempt == 8) buttons = PADB_UP;
                        }
                        if ((attempt != 8 || climb) && (f + 45 - offset) % 45 < held) buttons |= PADB_A;
                        if (chase && attempt >= 15) {
                            // A moving right edge can leave a runner pinned against a
                            // rotating hazard. Brake, allow the hazard to pass and jump.
                            const int brake = (attempt - 15) / 2;
                            const int pause = 16 + brake * 10;
                            buttons = PADB_Y;
                            if (f < 6 + 4 * brake) buttons |= PADB_LEFT;
                            if (f >= pause) buttons |= PADB_RIGHT;
                            const int leap = (attempt & 1) ? pause - 4 : 3;
                            if (f >= leap && (f - leap) % 51 < 31) buttons |= PADB_A;
                        } else if (platforms && attempt >= 9) {
                            // On an enemy, holding jump through contact makes a higher bounce.
                            // Also try waiting for a moving platform and walking off a ledge.
                            buttons = PADB_RIGHT | PADB_Y;
                            if (attempt == 13 && f < 16) buttons = PADB_Y;
                            if (attempt == 14 && f < 18) buttons = PADB_LEFT | PADB_Y;
                            const int press[] = {0, 6, 18, 32, 19, 28};
                            if (f >= press[attempt - 9] && (f < 69 || f >= 74)) buttons |= PADB_A;
                        }
                        trial[f][i] = {buttons, -1, -1};
                    }
                    coop_step(trial[f]);
                    if (f == take / 2 - 1) value = score(count);
                    if (platforms && f == take - 1) value += 2 * score(count);
                }
                ++attempts;
                value += 3 * score(count);
                bool enough = false;
                if (index == 0 || value > best) {
                    // Fast path only for an uninterrupted run with every active seat
                    // retained. Obstacles and falling leaders still get a full search.
                    if ((sprint || chase || adaptive) && before.active) {
                        const Front after = front(count);
                        enough = after.stable && (after.active & before.active) == before.active
                            && after.x - before.x >= (chase ? horizon / 2 : 2 * span);
                    }
                    best = value;
                    if (adaptive && enough) commitFrames = horizon;
                    memcpy(plan, trial, (adaptive ? commitFrames : take) * sizeof plan[0]);
                }
                if (state_load(start) || state_hash() != hash) return false;
                if (enough) break;
            }
            next = 0;
        }
        memcpy(out, plan[next++], sizeof plan[0]);
        return true;
    }
};

static int sIce = -1;
static void ice_pads(int step, CoopPad &pad) {
    static int frozenAt, got;
    if (step < 2) frozenAt = got = -1;
    if (sScene.kind != 3) return;
    static StateObject o[512];
    int32_t rows[600];
    const int n = deluxe_list(rows, 200), many = state_objects(o, 512);
    int ice = -1;
    for (int i = 0; i < n; i++) if (rows[i * 3] == 2) ice = rows[i * 3 + 1];
    int px = 0, py = 0;
    for (int i = 0; i < many; i++) if (o[i].kind == 21) { px = o[i].x >> 12, py = o[i].y >> 12; break; }       // the first player
    int ix = 0, iy = 0;
    for (int i = 0; i < many; i++) if (ice >= 0 && (int) o[i].id == ice) ix = o[i].x >> 12, iy = o[i].y >> 12;
    static int begun, was;
    if (step < 2 || sScene.start != was) begun = step, was = sScene.start;
    const int t = step - begun;
    if (t == 30) deluxe_wear(0, 1);
    if (t < 60) return;
    if (t % 60 == 0 && frozenAt < 0) printf("  step %d t %d he %d %d rows %d objects %d power %d\n", step, t, px, py, n, many, deluxe_power(0));
    if (ice < 0 && frozenAt < 0) { pad.buttons = PADB_RIGHT | (t % 30 < 3 ? PADB_Y : 0); return; }
    if (frozenAt < 0) frozenAt = step, printf("ice at step %d: he %d, ice %d %d\n", step, px, ix, iy);
    const int since = step - frozenAt;
    if (got < 0 && ice >= 0 && abs(ix - px) < 24 && sIce > 0) got = step;
    if (got < 0) pad.buttons = since > 40 ? PADB_RIGHT | (sIce > 0 ? PADB_Y : 0) : 0;
    else if (step - got < sIce) pad.buttons = PADB_Y | (step - got > 25 ? PADB_RIGHT : 0) | (step - got > 40 && step - got < 60 ? PADB_A : 0);
    if (since % 6 == 0 && since < 420) {
        int alive = 0;
        for (int i = 0; i < many; i++) alive += o[i].kind >= 0x53 && o[i].kind <= 0x55;
        printf("  %3d he %d %d, ice %s", since, px, py, ice < 0 ? "gone" : "");
        if (ice >= 0) printf("%d %d", ix, iy);
        printf(", buttons %x, Goombas %d\n", pad.buttons, alive);
    }
}

static void pads_for(int step, CoopPad *pads) {
    for (int p = 0; p < COOP_MAX_PLAYERS; p++) {
        pads[p] = {0, -1, -1};
        for (auto &in : sInput[p]) {
            int at = step;
            if (in.kind >= 0) {
                if (in.kind != sScene.kind || (in.nth && in.nth != sScene.count[sScene.kind])) continue;
                at = step - sScene.start;
            }
            if (at < in.from || at > in.to) continue;
            pads[p].buttons |= in.pad;
            if (in.x >= 0) pads[p].touch_x = in.x, pads[p].touch_y = in.y;
        }
        if (sBot >> p & 1) pads[p].buttons |= coop_bot(p);
        if (sGrabSeed && sScene.kind == 3) pads[p].buttons |= coop_bot_grab(p, sGrabSeed);
        if (sMash && sScene.kind == 3) pads[p].buttons |= mash(p, step);
        if (const int at = sBalls ? balls_begun(step) : -1; at >= 0 && at / 60 == p && at % 60 < 4) pads[p].buttons |= PADB_Y;
        else if (sBalls && at >= -140 && at < p * 26 - 140) pads[p].buttons |= PADB_RIGHT;
    }
}

static std::vector<int> sFind;
static bool sFlowers;
static int sFlowersBad;

// The flowers of the Deluxe mode, one every 200 steps after the level began. want: what is worn, and what lies in the box.
static void flowers(int step) {
    static const struct { int drop, worn, box; } kPlan[] = {{EXTRA_ICE, 1, 0}, {EXTRA_PROPELLER, 2, 0}, {EXTRA_PROPELLER, 2, 2}, {EXTRA_ACORN, 3, 2}, {-2, 0, 2}, {-1, 2, 2}, {EXTRA_NONE, 0, 2}};
    static int begun = -1;
    if (sScene.kind != 3) return;
    if (begun < 0) begun = step;
    const int at = step - begun - 100;
    if (at < 0 || at / 200 >= (int) (sizeof kPlan / sizeof *kPlan)) return;
    const auto &q = kPlan[at / 200];
    if (at % 200 == 0) q.drop == -2 ? deluxe_hurt(0) : deluxe_drop(0, q.drop);
    if (at % 200 == 199) {
        const bool ok = deluxe_power(0) == q.worn && deluxe_box(0) == q.box;
        sFlowersBad += !ok;
        printf("flower %d: wears %d, box %d: %s\n", at / 200, deluxe_power(0), deluxe_box(0), ok ? "ok" : "WRONG");
    }
}

extern "C" int coop_bot_hold(int slot);
extern "C" uint32_t gCourseEndFlags;
extern "C" int8_t gSharedSlotIndex;
extern "C" void coop_bot_memory_free(uint32_t out[4]);

// What this program does to the game between two steps. Going back does it again.
struct Outside { int step, what, a, b; };
static std::vector<Outside> sOutside;
static int outside(int step, int what, int a, int b, bool again = false) {
    if (!again) sOutside.push_back({step, what, a, b});
    if (what == 0) return coop_bot_hold(1);
    if (what == 1) coop_bot_power(a);
    else if (what == 3) return coop_bot_kill(a);
    else if (what == 4) coop_bot_hurry();
    else if (what == 5) coop_bot_stop();
    else if (what == 6) coop_bot_turn();
    else if (what == 7) coop_bot_red_coins();
    else if (what == 8) game_set_lives(0, a);
    else if (what == 9) coop_bot_flag(a);
    else coop_bot_go(a, b);
    return 1;
}

// Doors: 260 steps in every area. The least free memory while it was there.
static std::vector<int> sTour;
static uint32_t sFree[4] = {0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff};
static int sTourAt, sTourSteps, sTourDone, sTourStay = 260;
static void tour_line(const char *what) {
    printf("area %d (now in %d) %s: free %u KB (largest piece %u), for objects %u KB (largest %u)\n", sTourAt % (int) sTour.size(), coop_bot_area(), what, sFree[0] >> 10, sFree[1] >> 10, sFree[2] >> 10, sFree[3] >> 10);
    fflush(stdout);
    for (auto &f : sFree) f = 0xffffffff;
}
static void tour(int step) {
    if (sTour.empty() || sTourDone) return;
    if (state_scene() != 3) {
        if (sTourSteps > 0 && state_scene() == 9) tour_line("left the level"), sTourDone = 1;
        return;
    }
    uint32_t now[4];
    coop_bot_memory_free(now);
    for (int i = 0; i < 4; i++) sFree[i] = now[i] < sFree[i] ? now[i] : sFree[i];
    if (++sTourSteps % sTourStay) return;
    tour_line("ok");
    if (++sTourAt == (int) sTour.size() + 2 || sTour.size() == 1) sTourDone = 2;  // no door leads into its own area
    else outside(step, 2, sTourAt % (int) sTour.size(), sTour[sTourAt % sTour.size()]);
}

static int sWear, sItems[4], sFrozen;

// Counts the new items by kind, and everything that was frozen.
static void watch_extras(int step) {
    static int seen[2][64], at[2];
    int32_t row[64 * 3];
    for (int i = 0, n = deluxe_list(row, 64); i < n; i++) {
        const int what = row[i * 3] - 1, id = row[i * 3 + 1];
        if (what < 0 || what > 1) continue;      // moves and sounds stand in the list, too
        bool known = false;
        for (int k = 0; k < 64; k++) known |= seen[what][k] == id;
        if (known) continue;
        seen[what][at[what]++ & 63] = id;
        if (what == 0) sItems[row[i * 3 + 2] & 3]++;
        else sFrozen++;
        if (what == 0) printf("item %d at step %d\n", row[i * 3 + 2], step);
    }
}

int main(int argc, char **argv) {
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
    host_install_crash_reports();
    AddVectoredExceptionHandler(1, on_crash);
    hw_fixed_clock = 1;
    snd_muted = 1;
    static void *const bots = calloc(1, coop_bot_memory(nullptr));
    coop_bot_memory(bots);
    CoopSession session = {COOP_OFF, 2, 0, COOP_START_TITLE, 1, 0};
    auto &r = session.rules;
    int steps = 600, every = 0, files = 0, logEvery = 0, back = 0, guess = 0;
    bool created = false, verbose = false, twice = false, watch = false;
    bool story = false, personal = false;
    int dumpAt = -1;
    std::string dumpPath;
    int hurryAt = -1, stopAt = -1, kill = -1, killAt = -1, killStopped = -1, stopped = 0, redAt = -1;
    bool showBalls = false;
    std::vector<int> turnAt;
    int power = -1, hold = -1, from = 0, at = 1 << 30;
    int search = -1;
    int trialSeconds = 0;
    RouteSearch route;
    int objectsAt = -1, numbersAt = -1;
    std::string prefix, hashPath, savePath, goalPrefix, storyPath, padPath, trials, cameraPath;
    std::vector<std::pair<int, int>> livesAt, flagsAt, kills;
    int goalAt = -1;
    bool on_map = false;
    bool sparseShots = false, mainShots = false;
    std::vector<std::pair<int, std::string>> shots;
    for (int i = 2; i < argc; i++) {
        std::string a = argv[i];
        auto next = [&]() -> const char * { return i + 1 < argc ? argv[++i] : ""; };
        if (a == "--mode") {
            std::string m = next();
            session.mode = m == "versus" ? COOP_VERSUS : m == "campaign" ? COOP_CAMPAIGN : COOP_OFF;
        } else if (a == "--start") {
            std::string m = next();
            session.start = m == "versus" ? COOP_START_VERSUS : m == "map" ? COOP_START_MAP : COOP_START_TITLE;
        } else if (a == "--players") session.players = atoi(next());
        else if (a == "--view") session.view = atoi(next());
        else if (a == "--seed") session.seed = strtoul(next(), nullptr, 16);
        else if (a == "--p") {
            const char *f = next();
            if (files >= COOP_MAX_PLAYERS || !read_input(f, sInput[files++])) return fprintf(stderr, "cannot read %s\n", f), 1;
        } else if (a == "--own-camera") r.camera = COOP_CAMERA_OWN;
        else if (a == "--contact") r.contact = atoi(next());
        else if (a == "--separate") r.separate_lives = 1;
        else if (a == "--steps") steps = atoi(next());
        else if (a == "--shots") every = atoi(next()), prefix = next();
        else if (a == "--shot") {
            int n = atoi(next());
            shots.push_back({n, next()});
        } else if (a == "--lives") {
            const int at = atoi(next());
            livesAt.push_back({at, atoi(next())});
        } else if (a == "--put") {
            for (int k = 0, second = hw_place[3] ? 5 : 0; k < 4; k++) hw_place[second + k] = atoi(next());      // given twice: a second place after the first
        } else if (a == "--camera") {
            wide_wanted = atoi(next()), cameraPath = next();
        } else if (a == "--hash-log") hashPath = next();
        else if (a == "--log") logEvery = atoi(next());
        else if (a == "--verbose") verbose = true;
        else if (a == "--created") created = true;                    // prints which things of the level list were ever made: number:kind@x,y in tiles (all_there.py)
        else if (a == "--objects") objectsAt = atoi(next());
        else if (a == "--find") for (char *w = strtok((char *) next(), ","); w; w = strtok(nullptr, ",")) sFind.push_back(atoi(w));  // every object of these kinds when it appears
        else if (a == "--ds-dump") dumpAt = atoi(next()), dumpPath = next(), ds_heap_wanted = 1;   // the 4 MB of the DS at this step, 0xEE where nothing is known
        else if (a == "--numbers") numbersAt = atoi(next());          // -7: in every step of a level (steady.py)
        else if (a == "--put-speed") hw_place[4] = atoi(next());
        else if (a == "--put-who") hw_place_slot = atoi(next()) - 1;
        else if (a == "--level") for (int k = 0; k < 3; k++) hw_level_override[k] = atoi(next());
        else if (a == "--entrance") hw_level_override[4] = atoi(next());
        else if (a == "--kept") hw_level_override[3] = 1 | atoi(next()) << 8;   // the item player 1 has in the box, with --level: 5 = Mega Mushroom
        else if (a == "--beat") coop_hash_beat = 1;                  // what the enemies hop to is compared too
        else if (a == "--save") savePath = next();
        else if (a == "--main-shots") mainShots = true;
        else if (a == "--shot-only") sparseShots = true;
        else if (a == "--no-draw") hw_no_draw = 1;
        else if (a == "--hidden") hw_no_draw = hw_hidden = 1;     // what a step costs that is only played again
        else if (a == "--continue") on_map = true;
        else if (a == "--alone") r.alone = 1;
        else if (a == "--goal") goalPrefix = next();
        else if (a == "--bot") sBot = atoi(next());
        else if (a == "--spin") sSpin = true;
        else if (a == "--balls") sBalls = true, power = 2;         // with --players 4: everybody throws fire
        else if (a == "--show-balls") showBalls = true;            // every ball in every step: player, place, speed
        else if (a == "--mash") sMash = strtoul(next(), nullptr, 0);
        else if (a == "--grab") sGrabSeed = strtoul(next(), nullptr, 0);
        else if (a == "--no-carry") r.no_carry = 1;
        else if (a == "--ice") r.deluxe = 1, sWear = 1, sIce = atoi(next());
        else if (a == "--who") r.who = (int32_t) strtol(next(), nullptr, 0);  // CoopRules.who
        else if (a == "--deluxe") r.deluxe = 1, sWear = atoi(next());  // both wear this ExtraPower, put on again every 5 seconds
        else if (a == "--quiet") deluxe_quiet = toad_quiet = 1;  // like a PC with the original sounds and voices: the same game must come out
        else if (a == "--flowers") r.deluxe = 1, sFlowers = true;  // picks up, swaps, stores, gets hurt, uses the box
        else if (a == "--watch") watch = true;
        else if (a == "--hurry") hurryAt = atoi(next());
        else if (a == "--stop") stopAt = atoi(next());
        else if (a == "--kill") kill = atoi(next()), killAt = atoi(next()), kills.push_back({killAt, kill});          // player and step, from 0. More than once: each of them
        else if (a == "--kill-stopped") kill = atoi(next()), killStopped = atoi(next());  // so many steps after something has stopped the level
        else if (a == "--hold") hold = atoi(next());
        else if (a == "--red-coins") redAt = atoi(next());           // seven are taken
        else if (a == "--flag") {                                  // step and number: a switch of the level
            const int at = atoi(next());
            flagsAt.push_back({at, atoi(next())});
        } else if (a == "--turn") turnAt.push_back(atoi(next()));
        else if (a == "--power") power = atoi(next());
        else if (a == "--tour") for (char *w = strtok((char *) next(), ","); w; w = strtok(nullptr, ",")) sTour.push_back(atoi(w));
        else if (a == "--stay") sTourStay = atoi(next());
        else if (a == "--twice") twice = true;
        else if (a == "--climb") route.climb = true;
        else if (a == "--land") {
            RouteSearch::Landing t = {atoi(next()), atoi(next()), atoi(next())};
            if (t.slot < 0 || t.slot >= COOP_MAX_PLAYERS || t.x < 0 || t.x > 65535 || t.y < 0 || t.y > 65535) return 1;
            route.targets.push_back(t);
        }
        else if (a == "--platforms") route.platforms = true;
        else if (a == "--adaptive") route.adaptive = route.platforms = true;
        else if (a == "--chase") route.chase = route.platforms = true;
        else if (a == "--sprint") route.sprint = true;
        else if (a == "--search-from") search = atoi(next());
        else if (a == "--trials") trials = next();
        else if (a == "--trial-pipe") {
            char *end;
            trialSeconds = strtol(next(), &end, 10);
            if (*end || trialSeconds < 1 || trialSeconds > 1800 ||
                GetFileType(GetStdHandle(STD_INPUT_HANDLE)) != FILE_TYPE_PIPE)
                return fprintf(stderr, "Trial pipe needs redirected stdin and 1 to 1800 seconds.\n"), 1;
        }
        else if (a == "--story") story = true;
        else if (a == "--story-out") storyPath = next();
        else if (a == "--pad-out") padPath = next();
        else if (a == "--personal") personal = true;
        else if (a == "--rollback") back = atoi(next());
        else if (a == "--guess") guess = atoi(next()), hw_no_draw = 1;
        else if (a == "--from") from = atoi(next());
        else if (a == "--at") at = atoi(next());
        else return fprintf(stderr, "unknown option %s\n", a.c_str()), 1;
    }
    const bool comparing = trialSeconds || !trials.empty();
    if (comparing && (search >= 0 || session.players != 4 || !storyPath.empty() || !padPath.empty()))
        return fprintf(stderr, "Trials need four seats and no search or output saves.\n"), 1;
    auto load = [](const char *path) {
        std::vector<uint8_t> d;
        if (FILE *f = fopen(path, "rb")) {
            fseek(f, 0, SEEK_END), d.resize(ftell(f)), fseek(f, 0, SEEK_SET);
            if (fread(d.data(), 1, d.size(), f) != d.size()) d.clear();
            fclose(f);
        }
        return d;
    };
    std::vector<uint8_t> rom = load(argv[1]);
    if (rom.empty()) return fprintf(stderr, "cannot read the ROM\n"), 1;
    if (!savePath.empty()) {
        auto save = load(savePath.c_str());
        hw_save_set(save.data(), (uint32_t) save.size());
    }
    if (trialSeconds) {
        // A single hard deadline covers startup, simulation and blocked
        // reads/writes even if the caller stops responding.
        HANDLE deadline;
        if (!trials.empty() || !CreateTimerQueueTimer(&deadline, nullptr, trial_timeout, nullptr,
                                                     trialSeconds * 1000, 0, WT_EXECUTEONLYONCE)) return 1;
    } else {
        DuplicateHandle(GetCurrentProcess(), GetCurrentThread(), GetCurrentProcess(), &sMain, 0, FALSE, DUPLICATE_SAME_ACCESS);
        CreateThread(nullptr, 0, watchdog, nullptr, 0, nullptr);
    }
    void *first = nullptr;
    int passes = twice ? 2 : 1, bad = 0;
    std::vector<uint8_t> chip;
    for (int pass = 0; pass < passes; pass++) {
    if (pass) hw_save_set(chip.data(), (uint32_t) chip.size());
    hw_idle_yields = 0, hw_save_writes = 0;
    memset(&sScene, 0, sizeof sScene);
    int e = hw_boot(rom.data(), (uint32_t) rom.size());
    if (!pass) chip.assign(hw_save, hw_save + sizeof hw_save);
    else memset(bots, 0, coop_bot_memory(nullptr));  // the bots begin anew, too
    if (!e && (story || personal)) {
        session.mode = story ? COOP_CAMPAIGN : COOP_OFF;
        session.start = COOP_START_MAP;
        e = core_start(0, 0, CORE_START_CONTINUE);
    }
    if (e || (on_map && !story && !personal && (e = core_start(0, 0, CORE_START_CONTINUE))) || (e = coop_start(&session))) return fprintf(stderr, "start failed: %d\n", e), 1;
    if (story) Story::begin(hw_save);
    if (twice && !back) state_open(2);  // makes the list of the pages that are compared
    static void *begin = nullptr;
    if (twice && !pass) begin = state_copy();
    if (twice && pass) {  // what the first game left behind
        static char left[60000];
        printf("left from the first game: %d bytes %s\n", state_compare(begin, left, sizeof left), left);
    }
    FILE *log = hashPath.empty() ? nullptr : fopen(hashPath.c_str(), "wb");
    FILE *record = padPath.empty() ? nullptr : fopen(padPath.c_str(), "wb");
    if (!padPath.empty() && !record) return 1;
    if (!route.targets.empty() && (search < 0 || route.platforms || route.climb)) return 1;
    for (const auto &t : route.targets) if (t.slot >= session.players) return 1;
    if (route.sprint && (search < 0 || route.climb || route.platforms || !route.targets.empty()))
        return fprintf(stderr, "--sprint requires a horizontal search.\n"), 1;
    if (route.platforms && (route.climb || search < 0))
        return fprintf(stderr, "--platforms requires a non-climbing search.\n"), 1;
    if ((search >= 0 || comparing) && (back || twice || !hw_no_draw || !story || sBot || sGrabSeed || sMash ||
                        !livesAt.empty() || !cameraPath.empty() || sWear || sFlowers || !sTour.empty() || power >= 0 || state_open(2)))
        return fprintf(stderr, "Search needs a headless story without other input generators or overrides.\n"), 1;
    FILE *cameraLog = cameraPath.empty() ? nullptr : fopen(cameraPath.c_str(), "wb");
    if (back) state_open(back + 2);
    if (guess) state_open(guess + 2);
    struct Kept { uint32_t save; CoopPad pads[COOP_MAX_PLAYERS]; };
    std::vector<Kept> kept;
    if (sparseShots && (shots.empty() || hw_no_draw || comparing || search >= 0 || every || !goalPrefix.empty()))
        return fprintf(stderr, "--shot-only requires an explicit frame list for replay.\n"), 1;
    sScene.kind = -1;
    for (int step = 0; step < steps; step++) {
        if (sparseShots) {
            hw_no_draw = 1;
            for (const auto &shot : shots)
                if (shot.first == step) hw_no_draw = 0;
        }
        sBeat++;
        if (r.deluxe) watch_extras(step);
        if (sFlowers) flowers(step);
        if (sBalls) balls(step, session.players);
        if (int32_t b[16 * 5]; showBalls && sScene.kind == 3)
            for (int i = 0, n = coop_bot_balls(b); i < n; i++) printf("ball %d player %d speed %d %d\n", step, b[i * 5 + 1] + 1, b[i * 5 + 2], b[i * 5 + 3]);
        CoopPad pads[COOP_MAX_PLAYERS];
        pads_for(step, pads);
        if (search >= 0 && step >= search && state_scene() == 3 && !route.decide(session.players, step, pads))
            return fprintf(stderr, "Route restore mismatch at %d\n", step), 1;
        if (route.stalled) {
            steps = step;
            break;
        }
        if (sIce >= 0) ice_pads(step, pads[0]);
        if (record) for (int i = 0; i < session.players; ++i) {
            unsigned sample = pads[i].buttons;
            if (pads[i].touch_x >= 0)
                sample |= 0x8000u | ((unsigned)pads[i].touch_x << 16) | ((unsigned)pads[i].touch_y << 24);
            fprintf(record, "%u%c", sample, i + 1 == session.players ? '\n' : ' ');
        }
        if (back) {
            Kept k;
            k.save = state_save();
            memcpy(k.pads, pads, sizeof pads);
            kept.push_back(k);
            if ((int) kept.size() > back) kept.erase(kept.begin());
        }
        if (sWear && sScene.kind == 3 && step % 300 == 0) for (int p = 0; p < session.players; p++) deluxe_wear(p, sWear);
        if (guess && sScene.kind == 3) {     // online: so many steps ahead of the last buttons of player 1 that have arrived. Where is the shared picture then?
            static CoopPad last;
            const uint32_t here = state_save();
            for (int i = 0; i < guess; i++) {
                CoopPad ahead[COOP_MAX_PLAYERS];
                pads_for(step + i, ahead);
                ahead[0] = last;
                coop_step(ahead);
                int32_t n[40];
                if (i >= guess - 2 && coop_player_numbers(0, n)) printf("guess %d %d %d %d %d\n", step, i - guess + 1, n[17], n[18], n[21]);  // the last two steps: that is what a picture is drawn from
            }
            if (state_load(here)) return fprintf(stderr, "state_load failed at step %d\n", step), 1;
            last = pads[0];
        }
        coop_step(pads);
        if (back && step > 60 && step >= from && (int) kept.size() == back) {
            uint64_t want = state_hash();
            void *copy = verbose ? state_copy() : nullptr;
            if (state_load(kept[0].save)) return fprintf(stderr, "state_load failed at step %d\n", step), 1;
            for (int i = 0; i < back; i++) {
                if (i) kept[i].save = state_save();
                int draw = hw_no_draw;
                hw_no_draw = 1;
                hw_hidden = back - 1 - i > 2;    // as in host_ahead.cpp
                if (const int at = step - back + 1 + i; sWear && sScene.kind == 3 && at % 300 == 0) for (int p = 0; p < session.players; p++) deluxe_wear(p, sWear);
                coop_step(kept[i].pads);
                hw_no_draw = draw;
                hw_hidden = 0;
                for (size_t k = i + 1 < back ? sOutside.size() : 0; k > 0 && sOutside[k - 1].step >= step - back + 1 + i;)
                    if (const Outside &o = sOutside[--k]; o.step == step - back + 1 + i) outside(o.step, o.what, o.a, o.b, true);
            }
            if (state_hash() != want && bad++ < 5) {
                static char text[3000];
                if (copy) state_compare(copy, text, sizeof text);
                fprintf(stderr, "step %d: another state after going back %d steps %s\n", step, back, text);
                if (const char *at = copy ? strstr(text, "hw_main_arena+") : nullptr) {  // whose bytes?
                    const uint8_t *place = (const uint8_t *) hw_main_arena + strtoul(at + 14, nullptr, 16);
                    static StateObject o[1000];
                    const StateObject *best = nullptr;
                    for (int i = 0, n = state_objects(o, 1000); i < n; i++)
                        if ((const uint8_t *) o[i].address <= place && (!best || o[i].address > best->address)) best = &o[i];
                    if (best) fprintf(stderr, "  object of kind %d, byte %x\n", best->kind, (unsigned) (place - (const uint8_t *) best->address));
                }
            }
            state_copy_free(copy);
        }
        if (hold >= 0 && step >= hold && outside(step, 0, 0, 0)) printf("step %d: player 2 is held\n", step), hold = -1;
        if (power >= 0 && state_scene() == 13) outside(step, 1, power, 0);
        stopped = coop_bot_stopped() & 0x26 ? stopped + 1 : 0;
        if (verbose && stopped == 1) printf("step %d: the level stands (%x)\n", step, coop_bot_stopped());
        for (auto &l : livesAt)
            if (l.first == step) outside(step, 8, l.second, 0);
        for (auto &k : kills) if (k.first == step && (k.first != killAt || k.second != kill) && outside(step, 3, k.second, 0)) printf("step %d: player %d dies\n", step, k.second + 1);
        if ((step == killAt || (killStopped >= 0 && stopped == killStopped + 1 && step > 400)) && outside(step, 3, kill, 0)) printf("step %d: player %d dies\n", step, kill + 1), killStopped = -1;
        if (step == hurryAt) outside(step, 4, 0, 0);
        if (step == stopAt) outside(step, 5, 0, 0);
        for (int at : turnAt) if (step == at) outside(step, 6, 0, 0);
        for (auto &f : flagsAt) if (step == f.first) outside(step, 9, f.second, 0);
        if (step == redAt) outside(step, 7, 0, 0);
        if (static int was = -1; !turnAt.empty() && coop_bot_turned() != was) was = coop_bot_turned(), printf("step %d: the room %s\n", step, was < 0 ? "cannot be turned" : was == 0 ? "stands" : was == 1 ? "is turned over" : "turns");
        tour(step);
        if (sTourDone) steps = step < steps - 60 ? step + 60 : steps, sTour.clear();
        coop_bot_check();  // after the comparison: it asks the game for tiles, and the game remembers the last answer
        if (static int still = 0; coop_bot_count()->still != still && (still = coop_bot_count()->still) == 300) printf("step %d: the clock of the level stands while somebody plays\n", step);
        if (twice && step >= at && step < at + 40) {  // --at STEP: the first bytes that differ in the second game
            static void *there[40];
            static char other[60000];
            if (!pass) there[step - at] = state_copy();
            else if (int n = state_compare(there[step - at], other, sizeof other)) printf("step %d: %d bytes differ %s\n", step, n, other);
        }
        int kind = state_scene();
        if (kind != sScene.kind) {
            sScene.kind = kind;
            sScene.start = step + 1;
            if (kind < 400) sScene.count[kind]++;
            if (verbose) fprintf(stderr, "step %d (turn %d): scene %d\n", step, state_turn(), kind);
        }
        if (log) {
            fprintf(log, "%d %d", step, kind);
            for (int i = 0; i < COOP_HASH_PARTS; i++) fprintf(log, " %08x", (unsigned) coop_hash_part(i));
            fprintf(log, " %08x", (unsigned) state_checksum());      // what online co-op compares, net_ahead.cpp
            fputs("\n", log);
        }
        if (!trialSeconds && logEvery && step % logEvery == 0) printf("step %d %s\n", step, hw_state_json());
        if (cameraLog && wide_frame() && (wide_frame()->flags & WIDE_LEVEL)) {
            const WideFrame *w = wide_frame();
            const WideView v = {wide_wanted, 1, 1, 1, WIDE_SIDES_MIRROR, WIDE_HUD_KEEP, 0};
            fprintf(cameraLog, "%d %d %d %d %.2f %.2f %.2f %d %d %d\n", step, w->world, w->level, w->area, w->camera.x / 4096.0, w->camera.y / 4096.0, wide_origin(&v, nullptr, nullptr), w->camera.zoom, w->camera.room_left, w->camera.room_right);
        }
        if (step == numbersAt || (numbersAt == -7 && state_scene() == 3))
            for (int p = 0; p < session.players; p++) {
                static const char *const names[] = {"x", "y", "z", "vx", "vy", "vz", "power", "func", "action", "anim", "motion", "flags", "status", "extra", "contact", "safe", "blocked", "left", "top", "wide", "high", "zoom", "rect", "bottom", "override", "topbound", "scroll", "toplimit", "bottomlimit", "center", "catchup", "water", "surface"};
                int32_t v[33];
                const int n = coop_player_numbers(p, v);
                printf("step %d player %d:", step, p + 1);
                for (int i = 0; i < n; i++) printf(i > 9 && i < 15 ? " %s %x" : " %s %d", names[i], v[i]);
                puts("");
            }
        if (!sFind.empty() && state_scene() == 3) {
            static StateObject o[1000];
            static std::vector<int> known;
            for (int i = 0, n = state_objects(o, 1000); i < n; i++)
                if (std::find(sFind.begin(), sFind.end(), o[i].kind) != sFind.end() && std::find(known.begin(), known.end(), o[i].id) == known.end())
                    known.push_back(o[i].id), printf("step %d: kind %d param %x at %d %d\n", step, o[i].kind, o[i].param, o[i].x >> 12, o[i].y >> 12);
        }
        if (step == dumpAt) {
            std::vector<uint8_t> all(0x400000, 0xee);
            if (ds_begin(hw_frame) == 0) {
                for (uint32_t k = 0; k < 0x400000; k += 4) ds_read(0x02000000 + k, &all[k], 4);
                printf("dump: heap followed %d\n", ds_heap_followed());
                ds_end();
            }
            if (FILE *f = fopen(dumpPath.c_str(), "wb")) fwrite(all.data(), 1, all.size(), f), fclose(f);
        }
        for (int i = 0, what[3]; created && coop_bot_created(i, what) >= 0; i++) {}
        if (step == objectsAt) {
            static StateObject o[1000];
            for (int i = 0, n = state_objects(o, 1000); i < n; i++)
                printf("%d kind %d param %x cat %d life %d pos %d %d vel %d %d\n", o[i].id, o[i].kind, o[i].param, o[i].category,
                       o[i].lifecycle, o[i].x, o[i].y, o[i].vx, o[i].vy);
        }
        for (auto &s : shots)
            if (s.first == step) write_bmp(s.second.c_str(), mainShots);
        if (!goalPrefix.empty()) {
            if (sScene.kind != 3) goalAt = -1;
            else if (goalAt < 0 && gCourseEndFlags & 3) goalAt = step, printf("goal at step %d by player %d\n", step, gSharedSlotIndex + 1);
            if (goalAt >= 0 && (step - goalAt) % 30 == 0 && step - goalAt < 600) write_bmp((goalPrefix + std::to_string(goalAt) + "_" + std::to_string(step - goalAt) + ".bmp").c_str());
        }
        if (every && step % every == 0) {
            char name[32];
            snprintf(name, sizeof name, "%05d.bmp", step);
            write_bmp((prefix + name).c_str());
        }
    }
    if (comparing) {
        FILE *file = trialSeconds ? stdin : fopen(trials.c_str(), "rb");
        if (!file) return fprintf(stderr, "Could not open controller trials.\n"), 1;
        bool ok = compare_inputs(file, steps, logEvery, trialSeconds != 0);
        fclose(file);
        if (log) fclose(log);
        if (!ok) return fprintf(stderr, "Invalid trial or rollback mismatch.\n"), 1;
        return 0;
    }
    if (story) {
        if (!Story::tagged(hw_save + Story::BASE, 'N') || hw_save[Story::BASE + 4] != 1 ||
            !(hw_save[Story::SNAPSHOT + 4] & 1)) {
            fprintf(stderr, "The map published no valid story.\n");
            bad++;
        }
        printf("confirmed map world %d node %d, %d chip writes\n", hw_save[Story::SNAPSHOT + 0x20],
               hw_save[Story::SNAPSHOT + 0x28], hw_save_writes);
        for (int n = 0; n < Story::CELLS; ++n)
            if (hw_save[Story::BASE + 8 + n]) printf("earned world %d node %d mask %02x\n",
                n / 25, n % 25, hw_save[Story::BASE + 8 + n]);
    }
    if (personal) {
        const uint8_t *d = coop_bot_slot();
        const unsigned w = d[0x20];
        if (w >= 8 || state_scene() != 9) return fprintf(stderr, "personal map unavailable\n"), 1;
        printf("personal world %u node %u courses ", w, d[0x28]);
        for (int i = 0; i < 25; ++i) printf("%02x", d[0x70 + w * 25 + i]);
        printf(" paths ");
        for (int i = 0; i < 30; ++i) printf("%02x", d[0x138 + w * 30 + i]);
        putchar('\n');
    }
    if (story && !storyPath.empty() && !bad) {
        FILE *out = fopen(storyPath.c_str(), "wb");
        if (!out || fwrite(hw_save, 1, sizeof hw_save, out) != sizeof hw_save || fclose(out))
            return fprintf(stderr, "cannot write test chip\n"), 1;
    }
    if (route.platforms) printf("platform search: %u trials in %u decisions\n", route.attempts, route.decisions);
    if (route.sprint) printf("sprint: %u trials in %u decisions (full search %u)\n",
                              route.attempts, route.decisions, 9u * route.decisions);
    if (record) fclose(record);
    if (log) fclose(log);
    if (cameraLog) fclose(cameraLog);
    if (!back && !twice) state_open(2);
    if (r.deluxe) printf("items: %d fire, %d ice, %d propeller, %d acorn; frozen %d\n", sItems[0], sItems[1], sItems[2], sItems[3], sFrozen);
    printf("end: step %d scene %d coop %016llx state %016llx, %d bad rollbacks\n", steps, state_scene(),
           (unsigned long long) coop_hash(), (unsigned long long) state_hash(), bad);
    if (created) {
        printf("created:");
        for (int i = 0, what[3], there; (there = coop_bot_created(i, what)) >= 0; i++) if (there) printf(" %d:%d@%d,%d", i, what[0], what[1], what[2]);
        puts("");
    }
    if (sBalls) {
        for (int p = 0; p < session.players; p++) printf("player %d: his ball was there for %d steps\n", p + 1, sBallsSeen[p]), sBallsBad += sBallsSeen[p] < 1;      // a friend close by may stop it at once
        printf("balls: %s\n", sBallsBad ? "WRONG" : "ok");
        bad += sBallsBad;
    }
    if (sGrabSeed) printf("picked up %d, let go %d, in a wall %d (last at %d %d, course step %d)\n", (int) coop_bot_count()->picked, (int) coop_bot_count()->released, (int) coop_bot_count()->walls, (int) coop_bot_count()->x, (int) coop_bot_count()->y, (int) coop_bot_count()->frame);
    if (watch) {  // every level must be able to end: nobody held for ever, and the clock runs
        const CoopGrabCount &n = *coop_bot_count();
        const bool stuck = n.held > 1900 || n.nobody > 900 || n.clock > 2400 || n.still > 600;
        printf("%s: held %d steps at most, nobody played for %d, clock stood for %d, things stood for %d; %d levels, at the end scene %d\n", stuck ? "STUCK" : "ok", (int) n.held, (int) n.nobody, (int) n.clock, (int) n.still, sScene.count[3], state_scene());
        bad += stuck;
    }
    if (twice) {
        static char text[4000];
        int n = first ? state_compare(first, text, sizeof text) : 0;
        if (first) printf("second time: %d bytes differ %s\n", n, text), bad += n != 0;
        else first = state_copy();
        state_close();
        hw_shutdown();
    }
    }
    fflush(nullptr);
    TerminateProcess(GetCurrentProcess(), bad ? 3 : 0);
}
