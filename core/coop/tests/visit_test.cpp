// Plays an open game (core/coop/visit.h) without a window: the host runs through levels by himself, visitors come and go.
//
// visit_test ROM [options]
//   --hidden             as a PC that catches up: no corners in 3D
//   --steps N            stops after N steps (default 6000)
//   --open N             the game is open from step N on (default 1). -1 = never: the original for one player
//   --come SEED          visitors come and go at random moments. --rivals: player 4 is a rival
//   --partners           a room of friends: everybody's progress counts, and player 1 comes and goes, too
//   --pause SEAT STEP    this player opens the pause menu then. With --visit SEAT FROM TO: he leaves while it is open, and it has to close by itself
//   --write-save FILE    the save chip at the end
//   --auto-save          the map saves by itself, as the program asks for it. Says when the progress changes and when it is written
//   --place X Y FROM TO SPEED   the player is held there, e.g. at a flag
//   --gone STEP          with --partners: player 1 leaves at this step, the others play on
//   --visit P FROM TO [R]  player P (2 to 4) is there during these steps, R = 1: a rival. More than once is possible
//   --level W L A        every level start loads this one
//   --save FILE          save memory at the start (never written)
//   --mash               visitors press random buttons instead of running to the right. --host-mash: the host, too
//   --deluxe             the mode with more power-ups
//   --rollback N         after every step: back N steps and again. The complete memory must be the same
//   --log FILE           state_checksum() after every step
//   --tap STEP X Y       touches the lower screen there for 8 steps, on the map: another world. More than once is possible. Then nobody walks on the map
//   --listen             makes the sound, too, and says which map is silent for 5 seconds
//   --join STEP FILE     at this step writes the last description, all buttons since then and the complete state into FILE
//   --replay FILE        a PC that joins: starts from the description in FILE, plays the buttons hidden and compares the state
//   --shots EVERY PREFIX pictures, upper screen first
//   --describe TURN      prints the values behind the checksum after that turn
//   --profile            where the time goes
//   --starts FILE        adds every description of this run to FILE
//   --fuzz FILE SEED COUNT STEPS  descriptions from that file with 1 to 20 wrong bytes: what visit_check takes is played with random buttons. The
//                        number is written before each one, so a crash or an endless loop has a name (fuzz_visit.py runs many of these)
//   --keep               no more restarts once the game is open: the same game must come out, turn by turn
//   --missing            names the variables that a restart does not bring back, apart from the heap
//   --things             prints every object of a level when it appears, and what is there at the end
//   --put X Y FROM TO SPEED X Y FROM TO SPEED   holds the host at two places of the level, one after the other. 0 0 0 0 0 = no second one
//   --put-who N          ... this player instead of the host
//   --entrance N         with --level: comes in here
//   --host-holds B A E   the host presses these buttons (DS bits) from step A of the level to step E and does nothing else
//   --who P F FROM       player P (1 to 4) asks to be figure F (0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad) from step FROM on. More than once is possible
//   --who-seed SEED      everybody asks for a random figure, and for another one every few hundred steps
//                        Both print who everybody is whenever that changes: "who STEP: a b c d", - = not there
//   --verbose
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <algorithm>
#include <map>
#include <string>
#include <vector>
#include "coop.h"
#include "../../deluxe/deluxe.h"
#include "platform.h"
#include "state.h"

struct Pads { uint32_t pad[4]; };
struct Tap { int step, x, y; };
static uint32_t sRandom = 12345;
static uint32_t rnd(uint32_t n) { sRandom = sRandom * 1664525 + 1013904223; return (sRandom >> 8) % n; }

static std::vector<Tap> sTaps;
static const Tap *sTap;

static void step(const Pads &p) {            // as the program does it, core/ext/host/host_ahead.cpp
    visit_input(p.pad);
    if (!coop_campaign()) return hw_step(p.pad[0] & 0x3fffff, sTap ? sTap->x : -1, sTap ? sTap->y : -1);
    start_options(p.pad[0]);
    CoopPad c[4];
    for (int i = 0; i < 4; i++) c[i] = {(uint16_t) (p.pad[i] & 0x7fff), -1, -1};
    if (sTap) c[0].touch_x = (int16_t) sTap->x, c[0].touch_y = (int16_t) sTap->y;
    coop_step(c);
}

struct Visit { int player, from, to, rival; };
static std::vector<Visit> sVisits;
static bool sMash, sHostMash, sRivals, sPartners;
static uint32_t sSeed;
static int sGone = 1 << 30, sPauseSeat = -1, sPauseAt;
extern "C" uint8_t gMenuOpen;
static bool sAuto;
static std::string sWriteSave;               // the save chip as it is at the end
extern uint8_t save_cache[584] __asm__("_gSaveCache");
struct Wish { int player, figure, from; };
static std::vector<Wish> sWishes;
static uint32_t sWhoSeed;
static int sScene = -1, sSince;

// ---- --jr: a player who stays between two walls (DS pixels) and fights the thing of this kind, with luck. Says when it falls below its floor
static int sFight[4], sFightAt[3], sFightSeen, sFightLow;      // kind, left, right, floor | x, y of it, x of the player
static int sFightAt12, sFightTurns;                            // --fight-at: Bowser Jr. with two hits is put to this place (1/4096 pixels) while he stands
extern "C" int boss_jr(void *address, int put_x, int *x);
static int sFightX, sFightHurt, sFightWait;                             // --fight-wait: Bowser Jr. with two hits is left alone, the player hangs above him and moves now and then
static uint32_t fighter(int n) {
    static StateObject o[1000];
    static uint32_t held, until;
    int me = 0, it = 0, vx = 0;
    bool there = false;
    for (int i = 0, m = state_objects(o, 1000); i < m; i++) {
        if (o[i].kind == 21 && !me) me = o[i].x >> 12, sFightAt[2] = me;
        if (o[i].kind == sFight[0] && sFightWait) sFightHurt = boss_jr((void *) o[i].address, sFightHurt >= 0x60 ? sFightAt12 : 0, &sFightX);
        if (o[i].kind == sFight[0]) there = true, it = o[i].x >> 12, vx = o[i].vx, sFightAt[0] = it, sFightAt[1] = o[i].y >> 12;
    }
    if (there) sFightSeen = n;
    if (there && sFightAt[1] < sFight[3] - 6) {
        if (!sFightLow++) printf("LOW turn %d it %.4f %d player %d\n", n, sFightX / 4096.0, sFightAt[1], me);
    } else if (there) sFightLow = 0;
    if (sFightWait && there && sFightHurt >= 0x60 && sFightHurt < 0x90) {
        if (sFightAt12) {
            if (there && sFightAt[1] > sFight[3] + 30 && !sFightTurns) sFightTurns = n, printf("JUMP turn %d\n", n);
            hw_place[0] = sFight[1] + 14, hw_place[1] = -sFight[3] - 130, hw_place[2] = 1, hw_place[3] = 100000, hw_place[4] = 4;
            return 0;
        }
        if ((uint32_t) n >= until) until = (uint32_t) n + 60 + rnd(200), hw_place[0] = sFight[1] + (int) rnd((uint32_t) (sFight[2] - sFight[1])), hw_place[1] = -sFight[3] - 130, hw_place[2] = 1, hw_place[3] = 100000, hw_place[4] = 4;
        return 0;
    }
    if ((uint32_t) n >= until) {
        until = (uint32_t) n + 6 + rnd(26);
        const int way = it + vx / 0x1000 * 12 - me;
        held = rnd(5) ? (way > 0 ? PADB_RIGHT : PADB_LEFT) : rnd(3) ? 0 : (way > 0 ? PADB_LEFT : PADB_RIGHT);
        if (there && abs(way) < 60 ? rnd(3) != 0 : rnd(4) == 0) held |= PADB_B;
        if (rnd(3) == 0) held |= PADB_Y;
        if (rnd(7) == 0) held |= PADB_R;
        if (rnd(9) == 0) held |= PADB_DOWN;
    }
    uint32_t b = held;
    if (me < sFight[1]) b = (b & ~(uint32_t) (PADB_LEFT | PADB_DOWN)) | PADB_RIGHT;
    if (me > sFight[2]) b = (b & ~(uint32_t) (PADB_RIGHT | PADB_DOWN)) | PADB_LEFT;
    return b;
}

static int sHold[3];
extern "C++" { extern int gCourseFrames __asm__("_gCourseFrames"); }

static Pads buttons(int n, int open) {         // by the turns of the game: a restart takes a step without a turn
    Pads p = {};
    n = state_turn();
    static uint32_t held[4], until[4];
    static int here[4], leave[4], come[4];
    if (state_scene() == 9) {                 // the map: on to the next level
        const int t = n - sSince;
        if (t > 200 && sTaps.empty()) for (int i = 0; i < 4; i++) p.pad[i] = t % 120 < 5 ? PADB_A : t % 240 / 8 == 8 ? PADB_RIGHT : t % 960 / 8 == 50 ? PADB_UP : t % 960 / 8 == 80 ? PADB_DOWN : 0;
    } else if (state_scene() == 3) {
        for (int i = 0; i < 4; i++) {
            if (!i && sFight[0]) { p.pad[0] = fighter(n); continue; }
            if (!i && sHold[2] > 0) { p.pad[0] = gCourseFrames >= sHold[1] && gCourseFrames < sHold[2] ? sHold[0] : 0; continue; }
            if (!(i ? sMash : sHostMash)) { p.pad[i] = coop_bot(i); continue; }
            if ((uint32_t) n >= until[i])
                until[i] = (uint32_t) n + 4 + rnd(40), held[i] = (rnd(4) ? PADB_RIGHT : PADB_LEFT) | (rnd(2) ? PADB_B : 0) | (rnd(2) ? PADB_Y : 0) | (rnd(6) ? 0 : PADB_DOWN) | (rnd(9) ? 0 : PADB_UP) | (i && !rnd(20) ? PADB_START : 0);
            p.pad[i] = held[i];
        }
    }
    uint32_t bits[4] = {};
    for (auto &v : sVisits) if (n >= v.from && n < v.to) bits[v.player] = VISIT_HERE | (v.rival ? VISIT_RIVAL : 0);
    for (int i = 1; sSeed && i < 4; i++) {
        if (!here[i] && !come[i]) come[i] = n + 100 + (int) rnd(1500);
        if (!here[i] && n >= come[i]) here[i] = 1, leave[i] = n + 30 + (int) rnd(3000);
        if (here[i] && n >= leave[i]) here[i] = 0, come[i] = 0;
        if (here[i]) bits[i] = VISIT_HERE | (sRivals && i == 3 ? VISIT_RIVAL : 0);
    }
    for (int i = 1; i < 4; i++) p.pad[i] = visit_on && bits[i] ? p.pad[i] | bits[i] : 0;
    if (open >= 0) p.pad[0] |= VISIT_HERE | VISIT_LEADS | (n >= open ? (uint32_t) VISIT_OPEN : 0);
    for (int i = 0; visit_on && i < 4; i++) {       // who each of them would like to be, as the program puts it beside his buttons
        if (!(p.pad[i] & VISIT_HERE)) continue;
        int figure = -1;
        for (auto &w : sWishes) if (w.player == i && n >= w.from) figure = w.figure;
        if (sWhoSeed) figure = (int) (((uint32_t) (n / (300 + 77 * i)) * 2654435761u + (uint32_t) i * 40503u + sWhoSeed * 97u) >> 13 & 3);
        p.pad[i] |= visit_who_bits(i, figure);
    }
    // --partners: everybody's progress counts, and player 1 can go, too. The first who is there keeps the game open
    if (sPartners && visit_on) {
        for (int i = 1; i < 4; i++) if (p.pad[i] & VISIT_HERE) p.pad[i] |= VISIT_LEADS | VISIT_OPEN;
        bool others = false;
        for (int i = 1; i < 4; i++) others |= (p.pad[i] & VISIT_HERE) != 0;
        static int away;
        if (sSeed && others && n % 700 == 0) away = rnd(3) == 0;
        if ((away || n >= sGone) && others) p.pad[0] = 0;
    }
    static int map_since;
    map_since = state_scene() == 9 ? map_since + 1 : 0;
    if (sAuto && map_since >= 1 && map_since <= 8) p.pad[0] |= 3u << 20;
    if (sPauseSeat >= 0 && n >= sPauseAt && n < sPauseAt + 6) p.pad[sPauseSeat] |= 8;
    return p;
}

static void write_bmp(const char *path) {
    const int w = 256, h = 384;
    FILE *f = fopen(path, "wb");
    if (!f) return;
    uint8_t head[54] = {'B', 'M'};
    *(uint32_t *) (head + 2) = 54 + w * h * 4, *(uint32_t *) (head + 10) = 54, *(uint32_t *) (head + 14) = 40, *(int32_t *) (head + 18) = w, *(int32_t *) (head + 22) = -h;
    *(uint16_t *) (head + 26) = 1, *(uint16_t *) (head + 28) = 32;
    fwrite(head, 1, 54, f);
    for (int y = 0; y < h; y++) {
        uint32_t row[256];
        const uint32_t *src = hw_screen[(y < 192) == (hw_top_is_main != 0) ? 0 : 1][y % 192];
        for (int x = 0; x < w; x++) row[x] = (src[x] & 0xff00ff00) | (src[x] >> 16 & 0xff) | (src[x] & 0xff) << 16;
        fwrite(row, 4, w, f);
    }
    fclose(f);
}

// ---- where the time goes: looks at the game thread a few hundred times per second
static HANDLE sMain;
static std::vector<DWORD> sAt;
static volatile LONG sStop, sStopped;
static DWORD WINAPI look(void *) {
    sAt.reserve(1 << 20);                     // the game thread may hold the lock of the memory while it is stopped
    while (!sStop && sAt.size() < 1 << 20) {
        Sleep(1);
        SuspendThread(sMain);
        CONTEXT c;
        c.ContextFlags = CONTEXT_CONTROL;
        GetThreadContext(sMain, &c);
        ResumeThread(sMain);
        sAt.push_back(c.Eip);
    }
    sStopped = 1;
    return 0;
}

extern "C" unsigned char hw_begin_data_own[], hw_end_data_own[], hw_begin_bss_own[], hw_end_bss_own[];
static void missing(int when) {               // called on the stack of the game: only looks
    static std::vector<uint8_t> was[64][2];
    static std::map<std::string, int> all;
    for (int i = 0, n = 0; i <= hw_group_count && n < 64; i++) {
        if (i < hw_group_count && hw_groups[i].id != -1) continue;
        unsigned char *begin[2] = {i < hw_group_count ? hw_groups[i].data_begin : hw_begin_data_own, i < hw_group_count ? hw_groups[i].bss_begin : hw_begin_bss_own};
        unsigned char *end[2] = {i < hw_group_count ? hw_groups[i].data_end : hw_end_data_own, i < hw_group_count ? hw_groups[i].bss_end : hw_end_bss_own};
        for (int k = 0; k < 2; k++) {
            std::vector<uint8_t> &old = was[n][k];
            if (when == 0) { old.assign(begin[k], end[k]); continue; }
            for (size_t at = 0; at < old.size(); at += 4) {
                uint32_t x, y;
                if (at + 4 > old.size()) break;
                memcpy(&x, &old[at], 4), memcpy(&y, begin[k] + at, 4);
                if (x == y) continue;
                char name[600];
                host_name_of(begin[k] + at, name, sizeof name);
                std::string base(name, strcspn(name, "+ ("));
                if (!all[base]++) printf("missing: %s was %08x is %08x\n", name, x, y);
            }
        }
        n++;
    }
}

static std::vector<uint8_t> load(const char *path) {
    std::vector<uint8_t> d;
    if (FILE *f = fopen(path, "rb")) {
        fseek(f, 0, SEEK_END), d.resize((size_t) ftell(f)), fseek(f, 0, SEEK_SET);
        if (fread(d.data(), 1, d.size(), f) != d.size()) d.clear();
        fclose(f);
    }
    return d;
}
static uint32_t u32_at(const std::vector<uint8_t> &d, size_t at) { uint32_t v; memcpy(&v, &d[at], 4); return v; }

static int replay_file(const std::vector<uint8_t> &rom, const char *path) {      // a PC that joins
    const std::vector<uint8_t> all = load(path);
    if (all.size() < 16) return printf("cannot read %s\n", path), 1;
    const uint32_t size = u32_at(all, 0), count = u32_at(all, 4 + size), state = u32_at(all, 8 + size + count * sizeof(Pads)), sum = u32_at(all, all.size() - 4);
    std::vector<Pads> pads(count);
    if (count) memcpy(pads.data(), &all[8 + size], count * sizeof(Pads));
    LARGE_INTEGER rate, a, b, c;
    QueryPerformanceFrequency(&rate);
    hw_rom = rom.data(), hw_rom_size = (uint32_t) rom.size();
    QueryPerformanceCounter(&a);
    if (visit_begin(&all[4], (int) size)) return printf("the description was refused: %d\n", visit_check(&all[4], (int) size)), 1;
    QueryPerformanceCounter(&b);
    for (auto &p : pads) {
        hw_hidden = &pads.back() - &p > 4;
        if (core_wants_restart()) core_restart();
        step(p);
    }
    QueryPerformanceCounter(&c);
    state_open(2);
    // The complete memory of the other one is put into this program, and what is different then has a name
    const uint32_t own = state_checksum();
    void *copy = state_copy();
    static char text[60000], a_text[60000], b_text[60000];
    state_describe(a_text, sizeof a_text);
    const std::vector<uint8_t> theirs(all.begin() + (long) (12 + size + count * sizeof(Pads)), all.end() - 4);
    const int e = state_import(theirs.data(), theirs.size());
    const int bad = e ? -e : state_compare(copy, text, sizeof text);
    if (own != sum) {
        state_describe(b_text, sizeof b_text);
        for (char *x = a_text, *y = b_text; *x && *y; x++, y++) if (*x != *y) { printf("here:  %.200s\nthere: %.200s\n", x - std::min((long) (x - a_text), 60L), y - std::min((long) (y - b_text), 60L)); break; }
    }
    const double run = (double) (c.QuadPart - b.QuadPart) * 1000 / (double) rate.QuadPart;
    printf("%s joined: start %.0f ms, %u steps in %.0f ms (%.3f each). Checksum %08x, there %08x. Complete memory: %d bytes differ %s\n", own == sum ? "OK" : "DIFFERENT",
           (double) (b.QuadPart - a.QuadPart) * 1000 / (double) rate.QuadPart, count, run, run / std::max(count, 1u), own, sum, bad, bad > 0 ? text : "");
    return own == sum ? 0 : 3;
}

// ---- somebody sends a wrong description on purpose
static int fuzz(const std::vector<uint8_t> &rom, const char *path, uint32_t seed, int count, int steps) {
    const std::vector<uint8_t> all = load(path);
    std::vector<std::vector<uint8_t>> good;
    for (size_t at = 0; at + 4 < all.size();) {
        const uint32_t n = u32_at(all, at);
        if (at + 4 + n > all.size()) break;
        good.emplace_back(all.begin() + (long) (at + 4), all.begin() + (long) (at + 4 + n));
        at += 4 + n;
    }
    if (good.empty()) return printf("no descriptions in %s\n", path), 1;
    hw_rom = rom.data(), hw_rom_size = (uint32_t) rom.size();
    int refused = 0;
    for (int k = 0; k < count; k++, seed++) {
        sRandom = seed * 2654435761u + 7;
        std::vector<uint8_t> d;
        int e = 1;
        for (int t = 0; t < 4000 && e; t++) {
            d = good[rnd((uint32_t) good.size())];
            for (int i = 1 + (int) rnd(20); i > 0; i--) {
                const size_t at = 12 + rnd((uint32_t) d.size() - 12);
                if (rnd(3)) d[at] = rnd(2) ? (uint8_t) rnd(256) : (uint8_t) (d[at] ^ 1u << rnd(8));
                else {                         // a whole number: the ends of what fits
                    static const uint32_t ends[] = {0, 1, 2, 7, 8, 24, 25, 99, 100, 240, 241, 255, 256, 999, 0x7f, 0x80, 0x1000, 0x7fff, 0xffff, 0x7fffffff, 0x80000000, 0xffffffff};
                    const uint32_t v = ends[rnd(sizeof ends / 4)];
                    memcpy(&d[at & ~3u], &v, 4);
                }
            }
            e = visit_check(d.data(), (int) d.size());
            refused += e != 0;
        }
        if (e) continue;
        printf("%u\n", seed);
        hw_hidden = (int) rnd(2);
        if (visit_begin(d.data(), (int) d.size())) return printf("taken and refused\n"), 1;
        uint32_t held[4] = {}, until[4] = {}, here = 1;
        for (int i = 0; i < 4; i++) here |= rnd(2) << i;
        for (int n = 0; n < steps; n++) {
            if (core_wants_restart()) core_restart();
            Pads p = {};
            for (int i = 0; i < 4; i++) {
                if ((uint32_t) n >= until[i]) until[i] = (uint32_t) n + 3 + rnd(30), held[i] = rnd(0x1000) & rnd(0x1000);
                p.pad[i] = (i ? held[i] & 0x7ff3 : held[i]) | (here >> i & 1 ? (uint32_t) VISIT_HERE | (i ? 0u : (uint32_t) VISIT_LEADS | VISIT_OPEN) | (i == 3 && seed % 3 == 0 ? (uint32_t) VISIT_RIVAL : 0u) : 0u);
            }
            if (rnd(200) == 0) here ^= 2u << rnd(3);
            step(p);
        }
    }
    printf("fine %d, refused %d\n", count, refused);
    return 0;
}

int main(int argc, char **argv) {
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
    host_install_crash_reports();
    setvbuf(stdout, nullptr, _IONBF, 0);
    hw_fixed_clock = 1;
    snd_muted = 1;
    hw_no_draw = 1;
    static void *const bots = calloc(1, coop_bot_memory(nullptr));
    coop_bot_memory(bots);
    int steps = 6000, open = 1, back = 0, every = 0, join = -1, deluxe = 0, describe = -1;
    bool verbose = false, profile = false, things = false;
    std::string logPath, savePath, prefix, joinPath, replay, startsPath, fuzzPath;
    uint32_t fuzzSeed = 0;
    int fuzzCount = 0, fuzzSteps = 0;
    for (int i = 2; i < argc; i++) {
        const std::string a = argv[i];
        auto next = [&]() -> const char * { return i + 1 < argc ? argv[++i] : ""; };
        if (a == "--steps") steps = atoi(next());
        else if (a == "--open") open = atoi(next());
        else if (a == "--come") sSeed = strtoul(next(), nullptr, 0), sRandom = sSeed;
        else if (a == "--tap") { Tap t; t.step = atoi(next()), t.x = atoi(next()), t.y = atoi(next()); sTaps.push_back(t); }
        else if (a == "--listen") snd_muted = 0;
        else if (a == "--rivals") sRivals = true;
        else if (a == "--partners") sPartners = true;
        else if (a == "--gone") sGone = atoi(next());
        else if (a == "--auto-save") sAuto = true;
        else if (a == "--write-save") sWriteSave = next();
        else if (a == "--place") for (int k = 0; k < 5; k++) hw_place[k] = atoi(next());
        else if (a == "--pause") sPauseSeat = atoi(next()) - 1, sPauseAt = atoi(next());
        else if (a == "--who") { Wish w; w.player = atoi(next()) - 1, w.figure = atoi(next()), w.from = atoi(next()); sWishes.push_back(w); }
        else if (a == "--who-seed") sWhoSeed = (uint32_t) atoi(next());
        else if (a == "--put-who") hw_place_slot = atoi(next()) - 1;
        else if (a == "--visit") {
            Visit v = {atoi(next()) - 1, 0, 0, 0};
            v.from = atoi(next()), v.to = atoi(next());
            if (i + 1 < argc && argv[i + 1][0] != '-') v.rival = atoi(next());
            sVisits.push_back(v);
        } else if (a == "--level") for (int k = 0; k < 3; k++) hw_level_override[k] = atoi(next());
        else if (a == "--save") savePath = next();
        else if (a == "--mash") sMash = true;
        else if (a == "--host-mash") sHostMash = true;
        else if (a == "--deluxe") deluxe = 1;
        else if (a == "--rollback") back = atoi(next());
        else if (a == "--log") logPath = next();
        else if (a == "--join") join = atoi(next()), joinPath = next();
        else if (a == "--replay") replay = next();
        else if (a == "--starts") startsPath = next();
        else if (a == "--fuzz") fuzzPath = next(), fuzzSeed = strtoul(next(), nullptr, 0), fuzzCount = atoi(next()), fuzzSteps = atoi(next());
        else if (a == "--shots") every = atoi(next()), prefix = next(), hw_no_draw = 0;
        else if (a == "--profile") profile = true;
        else if (a == "--hidden") hw_hidden = 1;
        else if (a == "--describe") describe = atoi(next());
        else if (a == "--missing") visit_looks = missing;
        else if (a == "--keep") visit_keeps = 1;
        else if (a == "--verbose") verbose = true;
        else if (a == "--things") things = true;
        else if (a == "--host-holds") for (int k = 0; k < 3; k++) sHold[k] = strtol(next(), nullptr, 0);
        else if (a == "--luck") sRandom = strtoul(next(), nullptr, 0);   // other random buttons
        else if (a == "--entrance") hw_level_override[4] = atoi(next());
        else if (a == "--power") hw_level_override[3] = atoi(next());
        else if (a == "--fight-wait") sFightWait = 1;
        else if (a == "--fight-at") sFightWait = 1, sFightAt12 = (int) (atof(next()) * 4096);
        else if (a == "--fight") for (int k = 0; k < 4; k++) sFight[k] = atoi(next());   // kind, left, right, floor
        else if (a == "--put") for (int k = 0; k < 10; k++) hw_place[k] = atoi(next());   // two places, see platform.h
        else return fprintf(stderr, "unknown option %s\n", a.c_str()), 1;
    }
    const std::vector<uint8_t> rom = load(argv[1]);
    if (rom.empty()) return fprintf(stderr, "cannot read the ROM\n"), 1;
    if (!fuzzPath.empty()) {
        const int e = fuzz(rom, fuzzPath.c_str(), fuzzSeed, fuzzCount, fuzzSteps);
        fflush(nullptr);
        TerminateProcess(GetCurrentProcess(), (UINT) e);
    }
    if (!replay.empty()) {
        const int e = replay_file(rom, replay.c_str());
        fflush(nullptr);
        TerminateProcess(GetCurrentProcess(), (UINT) e);
    }
    LARGE_INTEGER rate, t0, t1, all0;
    QueryPerformanceFrequency(&rate);
    auto ms = [&] { QueryPerformanceCounter(&t1); return (double) (t1.QuadPart - t0.QuadPart) * 1000 / (double) rate.QuadPart; };
    if (!savePath.empty()) { const auto save = load(savePath.c_str()); hw_save_set(save.data(), (uint32_t) save.size()); }
    int e = hw_boot(rom.data(), (uint32_t) rom.size());
    if (e || (e = core_start(0, 0, savePath.empty() ? CORE_START_NEW : CORE_START_CONTINUE))) return fprintf(stderr, "start failed: %d\n", e), 1;
    deluxe_reset(deluxe);
    FILE *log = logPath.empty() ? nullptr : fopen(logPath.c_str(), "wb");
    if (back) state_open(back + 2);
    std::vector<Pads> since, kept;            // buttons since the last start; the last ones for the way back
    std::vector<uint32_t> saves;
    std::vector<const Tap *> tapped;          // and the touches
    int restarts = 0, bad = 0, levels = 0, visits = 0, wins[3] = {}, fought = -1;
    double restart_ms = 0, worst_ms = 0;
    uint32_t was = 0;
    if (profile) {
        DuplicateHandle(GetCurrentProcess(), GetCurrentThread(), GetCurrentProcess(), &sMain, 0, FALSE, DUPLICATE_SAME_ACCESS);
        CreateThread(nullptr, 0, look, nullptr, 0, nullptr);
    }
    QueryPerformanceCounter(&all0);
    for (int n = 0; n < steps; n++) {
        if (core_wants_restart()) {
            QueryPerformanceCounter(&t0);
            if (state_is_open()) state_restart();
            else core_restart();
            const double t = ms();
            restart_ms += t, worst_ms = std::max(worst_ms, t), restarts++;
            if (!startsPath.empty()) {
                uint8_t start[VISIT_START_MOST];
                uint32_t at;
                const uint32_t size = (uint32_t) visit_started(start, sizeof start, &at);
                if (const int why = size ? visit_check(start, (int) size) : 0) printf("step %d: its own description is refused: %d\n", n, why), bad++;
                if (FILE *f = size ? fopen(startsPath.c_str(), "ab") : nullptr) fwrite(&size, 4, 1, f), fwrite(start, 1, size, f), fclose(f);
            }
            since.clear(), kept.clear(), saves.clear(), tapped.clear();
            if (verbose) printf("step %d: starts anew, %.1f ms, open %d\n", n, t, visit_on);
        }
        const Pads p = buttons(n, open);
        if (!sWishes.empty() || sWhoSeed) {
            static int was[4] = {-2, -2, -2, -2};
            int now[4];
            bool other = false;
            for (int i = 0; i < 4; i++) now[i] = visit_on && visit_here(i) ? coop_figure(i) * 4 + coop_wanted_body(i) * 2 + coop_body(i) : -1, other |= now[i] != was[i], was[i] = now[i];
            if (other) {
                printf("who %d:", n);
                for (int i = 0; i < 4; i++) now[i] < 0 ? printf(" -") : printf(" %d%s", now[i] >> 2, (now[i] >> 1 & 1) != (now[i] & 1) ? "*" : "");      // *: his body comes with the next level
                printf("\n");
            }
        }
        for (int i = 1; i < 4; i++) {
            const uint32_t bit = 1u << i;
            visits += (p.pad[i] & VISIT_HERE) && !(was & bit);
            was = (p.pad[i] & VISIT_HERE) ? was | bit : was & ~bit;
        }
        sTap = nullptr;
        for (auto &t : sTaps) if (n >= t.step && n < t.step + 8) sTap = &t;
        if (back) saves.push_back(state_save()), kept.push_back(p), tapped.push_back(sTap);
        step(p);
        if (sAuto) {
            static uint8_t cache[584], chip[584];
            static int was, on_map;
            const int here = state_scene();
            on_map = here == 9 ? was == 9 ? on_map + 1 : 1 : 0, was = here;
            const uint8_t *now = hw_save + 2 * 0x80 + 10;
            if (memcmp(cache, save_cache, 584)) printf("step %d, map step %d: progress %d points, 1-1 %02x, open %02x%02x%02x\n", n, on_map, *(int *) (save_cache + 0x14), save_cache[0x71], save_cache[0x139], save_cache[0x13a], save_cache[0x13b]), memcpy(cache, save_cache, 584);
            if (memcmp(chip, now, 584)) printf("step %d, map step %d: WRITTEN %d points, 1-1 %02x, open %02x%02x%02x\n", n, on_map, *(const int *) (now + 0x14), now[0x71], now[0x139], now[0x13a], now[0x13b]), memcpy(chip, now, 584);
        }
        if (sPauseSeat >= 0) {
            static int open_, since_;
            if (gMenuOpen != open_) printf("step %d: the pause menu is %s\n", n, gMenuOpen ? "open" : "closed"), open_ = gMenuOpen, since_ = n;
            if (n == steps - 1 && open_) printf("still open after %d steps\n", n - since_), bad++;
        }
        if (!snd_muted) {
            static int quiet, heard;
            static int16_t part[4096];
            long long power = 0;
            for (int m; (m = snd_ready() < 2048 ? snd_ready() : 2048) > 0;) { snd_mix(part, m); for (int i = 0; i < m * 2; i++) power += abs(part[i]); }
            quiet = power != 0 || state_scene() != 9 ? 0 : quiet + 1, heard += power != 0;
            if (quiet == 300) printf("step %d: the map is silent\n", n), bad++;
            if (n == steps - 1) printf("sound in %d of %d steps\n", heard, steps);
        }
        since.push_back(p);
        if (back && (int) kept.size() > back) kept.erase(kept.begin()), saves.erase(saves.begin()), tapped.erase(tapped.begin());
        if (back && (int) kept.size() == back && !core_wants_restart()) {
            const uint64_t want = state_hash();
            if (state_load(saves[0])) return fprintf(stderr, "state_load failed at step %d\n", n), 1;
            for (int k = 0; k < back; k++) {
                if (k) saves[(size_t) k] = state_save();
                sTap = tapped[(size_t) k];
                step(kept[(size_t) k]);
            }
            if (state_hash() != want && bad++ < 5) printf("step %d: another state after going back %d steps\n", n, back);
        }
        if (sFight[0] && (sFightLow > 300 || (sFightSeen && state_turn() - sFightSeen > 60))) { printf("%s turn %d it %d %d player %d\n", sFightLow > 300 ? "STUCK" : "OVER", state_turn(), sFightAt[0], sFightAt[1], sFightAt[2]); break; }
        if (state_scene() != sScene) {
            sScene = state_scene(), sSince = state_turn(), levels += sScene == 3;
            if (verbose) printf("step %d: scene %d\n", n, sScene);
        }
        if (things && state_scene() == 3) {
            static StateObject o[1000];
            static std::map<uint32_t, bool> known;
            for (int i = 0, m = state_objects(o, 1000); i < m; i++)
                if (o[i].kind > 21 && !known[o[i].id]) known[o[i].id] = true, printf("thing %d %d %x %d %d\n", state_turn(), o[i].kind, o[i].param, o[i].x >> 12, o[i].y >> 12);
        }
        if (things && getenv("VD_KIND") && state_scene() == 3 && state_turn() % (atoi(getenv("VD_KIND")) == 21 ? 4 : 20) == 0) { static StateObject o[1000]; for (int i = 0, m = state_objects(o, 1000); i < m; i++) if ((o[i].kind > 21 || atoi(getenv("VD_KIND")) == 21) && (o[i].kind == atoi(getenv("VD_KIND")) || !atoi(getenv("VD_KIND")))) printf("at %d %d %d %d\n", state_turn(), o[i].x >> 12, o[i].y >> 12, o[i].kind); }
        int tries, ended;
        const int r = visit_fight(&tries, &ended), now = (r + 1) * 100 + tries * 10 + ended;
        if (now != fought) {
            if (verbose) printf("step %d: rival %d, %d tries, ended %d\n", n, r, tries, ended);
            if (fought >= 0 && ended && ended != fought % 10) wins[ended]++;
            fought = now;
        }
        if (log) fprintf(log, "%d %d %d %08x %d %d %d\n", state_turn(), n, state_scene(), state_checksum(), (int) core_wants_restart(), visit_on, (int) hw_frame);
        if (state_turn() == describe && !core_wants_restart()) { static char t[100000]; state_describe(t, sizeof t); puts(t); }
        if (every && n % every == 0) write_bmp((prefix + std::to_string(100000 + n).substr(1) + ".bmp").c_str());
        if (n == join) {
            uint8_t start[VISIT_START_MOST];
            uint32_t at;
            const uint32_t size = (uint32_t) visit_started(start, sizeof start, &at), count = (uint32_t) since.size();
            if (!size) printf("the game is not open\n");
            else if (FILE *f = fopen(joinPath.c_str(), "wb")) {
                if (!state_is_open()) state_open(2);
                std::vector<uint8_t> state(state_export(nullptr, 0));
                state.resize(state_export(state.data(), state.size()));
                const uint32_t bytes = (uint32_t) state.size(), sum = state_checksum();
                fwrite(&size, 4, 1, f), fwrite(start, 1, size, f), fwrite(&count, 4, 1, f), fwrite(since.data(), sizeof(Pads), count, f);
                fwrite(&bytes, 4, 1, f), fwrite(state.data(), 1, bytes, f), fwrite(&sum, 4, 1, f);
                fclose(f);
                printf("step %d: scene %d, description of %u bytes, %u steps since, check %d\n", n, state_scene(), size, count, visit_check(start, (int) size));
            }
            steps = n + 1;
        }
    }
    sStop = 1;
    if (!sWriteSave.empty()) if (FILE *f = fopen(sWriteSave.c_str(), "wb")) fwrite(hw_save, 1, sizeof hw_save, f), fclose(f);
    t0 = all0;
    const double took = ms();
    printf("end: scene %d, %d levels, %d visits, rivals lost %d and won %d, %d restarts of %.1f ms (at most %.1f), %.3f ms a step, checksum %08x, %d bad rollbacks\n", state_scene(), levels, visits, wins[1], wins[2], restarts,
           restarts ? restart_ms / restarts : 0, worst_ms, (took - restart_ms) / steps, state_checksum(), bad);
    if (verbose) printf("%s\n", hw_state_json());
    if (profile) {
        while (!sStopped) Sleep(10);
        std::map<std::string, int> seen;
        for (DWORD a : sAt) {
            char name[600];
            host_name_of((void *) (UINT_PTR) a, name, sizeof name);
            if (char *p = strchr(name, '+')) *p = 0;
            seen[name]++;
        }
        std::vector<std::pair<int, std::string>> l;
        for (auto &s : seen) l.push_back({s.second, s.first});
        std::sort(l.rbegin(), l.rend());
        for (size_t i = 0; i < l.size() && i < 32; i++) printf("%5.1f %% %s\n", l[i].first * 100.0 / (double) sAt.size(), l[i].second.c_str());
    }
    fflush(nullptr);
    TerminateProcess(GetCurrentProcess(), bad ? 3 : 0);
}
