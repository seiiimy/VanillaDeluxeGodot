// Open games between programs: the host plays the real game, visitors find him in an address book, catch up, play and go. No window.
//
// visit_net_test ROM host SECONDS [options]        visit_net_test ROM guest SECONDS [options]
//   --book ADDRESS       the made-up address book (book_server.exe). Without it the real one, with a list of its own
//   --space WORD         which list. "vd-test-" is always put in front
//   --code-file FILE     host: writes the code of the game into it, friends only. guest: reads it there
//   --rival, --rivals    guest: comes as a rival. host: rivals are welcome
//   --name TEXT   --log FILE (step, scene and checksum of every final step)   --seed N   --mash
//   --bad MS JITTER LOSS a bad connection, one way
//   --level W L A   --save FILE
//   --partners           host: a room of friends, everybody's progress counts
//   --after SECONDS      begins only then   --stay SECONDS   leaves by the menu after so long (guest: in the game)   --vanish SECONDS   ends without a word then
//   --cut FROM FOR       the network cable of this PC is pulled out, for so many seconds
//   --at PLACE WHAT      in the game and at the map, card, start, middle or goal of a level: leave, vanish or cut (for 6 seconds). Not before second 4
//   --who HEX            the secret number of this PC: with the same one a program that starts again gets its old place back
//   --players N          guest: so many players at this PC
//   --pause FROM TO      host: his game stands during these seconds, while nobody visits him. Then it has to go on at once, else the result is 6
//   --again AT           host: opens the game again then, after --close
//   --stall AT MS        this program stands still for so long, like a busy PC. MS below 0: again and again, up to -MS
//   --rom HEX            the number of the game file: a guest with another one hears "rom"
//   --close AT           host: closes the game for others then   --remove AT      host: sends everybody home
//   --wrong AT           guest: something in his game changes by itself: he has to notice and to catch up again
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <timeapi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <algorithm>
#include <string>
#include <vector>
#include "../../coop/coop.h"
#include "../../deluxe/deluxe.h"
#include "../../platform/ahead.h"
#include "../../platform/platform.h"
#include "../../platform/state.h"
#include "../net_api.h"
#include "../visit_net.h"

extern "C" void game_set_lives(int slot, int lives) __asm__("__Z17SetLivesRemainingii");
static int64_t sRate;
static int64_t now() { LARGE_INTEGER t; QueryPerformanceCounter(&t); return t.QuadPart; }
static uint32_t sSum[256], sStep[256];
static int sSceneOf[256];

static void run(uint32_t, const AheadInput *in) {       // as host_ahead.cpp
    visit_input(in->pad);
    if (!coop_campaign()) return hw_step(in->pad[0] & 0x3fffff, in->touch_x, in->touch_y);
    start_options(in->pad[0]);
    CoopPad p[4];
    p[0] = {(uint16_t) (in->pad[0] & 0x7fff), in->touch_x, in->touch_y};
    for (int i = 1; i < 4; i++) p[i] = {(uint16_t) (in->pad[i] & 0x7fff), in->more[i - 1].x, in->more[i - 1].y};
    coop_step(p);
}
static double sWorst, sRunMs;
static void after(uint32_t step, int) {
    visit_net_after(step);
    sSum[step % 256] = state_checksum(), sStep[step % 256] = step, sSceneOf[step % 256] = state_scene();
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
static std::string part(const std::string &s, const char *name) {
    const size_t at = s.find(std::string("\"") + name + "\":");
    if (at == std::string::npos) return "";
    const size_t p = at + strlen(name) + 3;
    if (s[p] == '"') return s.substr(p + 1, s.find('"', p + 1) - p - 1);
    return s.substr(p, s.find_first_of(",}", p) - p);
}
static uint32_t sRandom;
static uint32_t rnd(uint32_t n) { sRandom = sRandom * 1664525 + 1013904223; return (sRandom >> 8) % n; }

int main(int argc, char **argv) {
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
    host_install_crash_reports();
    setvbuf(stdout, nullptr, _IONBF, 0);
    timeBeginPeriod(1);
    snd_muted = 1, hw_no_draw = 1;
    if (argc < 4) return 2;
    const bool host = !strcmp(argv[2], "host");
    const double seconds = atof(argv[3]);
    std::string book, space = "word", code_file, at_place, at_what, who, name = host ? "Host" : "Guest", log_path, save;
    double bad[3] = {}, begin_after = 0, stay = 1e9, vanish = 1e9, pause[2] = {1e9, 1e9}, stall[2] = {1e9, 0}, close_at = 1e9, remove_at = 1e9, wrong = 1e9, again_at = 1e9;
    bool rival = false, rivals = false, mash = false, partners = false;
    double cut[2] = {1e9, 0};
    int players = 1;
    static void *const bots = calloc(1, coop_bot_memory(nullptr));
    coop_bot_memory(bots);
    for (int i = 4; i < argc; i++) {
        const std::string a = argv[i];
        auto next = [&]() -> const char * { return i + 1 < argc ? argv[++i] : ""; };
        if (a == "--book") book = next();
        else if (a == "--space") space = next();
        else if (a == "--code-file") code_file = next();
        else if (a == "--rival") rival = true;
        else if (a == "--rivals") rivals = true;
        else if (a == "--name") name = next();
        else if (a == "--log") log_path = next();
        else if (a == "--seed") sRandom = strtoul(next(), nullptr, 0);
        else if (a == "--mash") mash = true;
        else if (a == "--partners") partners = true;
        else if (a == "--cut") cut[0] = atof(next()), cut[1] = atof(next());
        else if (a == "--at") at_place = next(), at_what = next();
        else if (a == "--who") who = next();
        else if (a == "--players") players = atoi(next());
        else if (a == "--bad") for (double &b : bad) b = atof(next());
        else if (a == "--level") for (int k = 0; k < 3; k++) hw_level_override[k] = atoi(next());
        else if (a == "--save") save = next();
        else if (a == "--after") begin_after = atof(next());
        else if (a == "--stay") stay = atof(next());
        else if (a == "--vanish") vanish = atof(next());
        else if (a == "--pause") pause[0] = atof(next()), pause[1] = atof(next());
        else if (a == "--stall") stall[0] = atof(next()), stall[1] = atof(next());
        else if (a == "--close") close_at = atof(next());
        else if (a == "--again") again_at = atof(next());
        else if (a == "--remove") remove_at = atof(next());
        else if (a == "--rom") net_command(("visit rom " + std::string(next())).c_str());
        else if (a == "--wrong") wrong = atof(next());
        else return printf("unknown option %s\n", a.c_str()), 2;
    }
    const std::vector<uint8_t> rom = load(argv[1]);
    LARGE_INTEGER f;
    QueryPerformanceFrequency(&f);
    sRate = f.QuadPart;
    if (rom.empty() || hw_boot(rom.data(), (uint32_t) rom.size())) return printf("cannot start\n"), 1;
    if (host) {
        if (!save.empty()) { const auto s = load(save.c_str()); hw_save_set(s.data(), (uint32_t) s.size()); }
        core_start(0, 0, save.empty() ? CORE_START_NEW : CORE_START_CONTINUE);
        deluxe_reset(0);
    }
    const int64_t begin = now();
    auto t = [&] { return (double) (now() - begin) / (double) sRate; };
    auto say = [&](const char *what) { printf("%7.2f %s\n", t(), what); };
    net_command(("visit space vd-test-" + space).c_str());
    net_command(("visit name " + name).c_str());
    net_command("visit upnp 0");
    if (!book.empty()) net_command(("visit book " + book).c_str());
    else net_command("visit stun stun.l.google.com:19302"), net_command("visit stun stun.nextcloud.com:443");
    char line[200];
    snprintf(line, sizeof line, "visit who %08x%08x%08x%08x", GetCurrentProcessId(), GetTickCount(), sRandom, 1);
    if (!who.empty()) snprintf(line, sizeof line, "visit who %s", who.c_str());
    net_command(line);
    snprintf(line, sizeof line, "visit simulate %f %f %f", bad[0], bad[1], bad[2]);
    net_command(line);
    AheadConfig c = {};
    c.rate = sRate, c.steps_per_second = 60, c.show = 2, c.local = 1, c.run = run, c.after = after;
    visit_net_config(&c);
    FILE *log = log_path.empty() ? nullptr : fopen(log_path.c_str(), "wb");
    if (host && ahead_start(&c, now())) return printf("no scheduler\n"), 1;
    bool asked = false, played = false, paused = false, closed = false, removed = false, stalled = false, wronged = false;
    double in_at = 0, said = 0, looked = -1, worst_gap = 0, last_step_at = 0;
    uint32_t told = 0, pads = 0;
    double next_press = 0;
    std::string was;
    int result = 0;
    while (t() < seconds) {
        const double s = t();
        if (s > begin_after && !asked) {
            if (host) net_command((std::string("visit open ") + (code_file.empty() ? "2" : "1") + (rivals ? " 1" : " 0") + (partners ? " 1" : " 0")).c_str()), asked = true;
            else if (code_file.empty()) net_command(rival ? "visit seek 1" : "visit seek 0"), asked = true;
            else if (auto code = load(code_file.c_str()); code.size() >= 6) net_command(("visit code " + std::string((const char *) code.data(), 6) + " " + std::to_string(players)).c_str()), asked = true;
            if (asked) say(host ? "opens the game" : "looks for a game"), looked = s;
        }
        if (s - said > 0.1) {
            said = s;
            std::string all = net_status_json();
            all = all.substr(all.find("\"visit\":") + 8);
            std::string brief;
            const std::string role = part(all, "role");
            static int seen_event;
            for (size_t at = all.find("{\"n\":"); at != std::string::npos; at = all.find("{\"n\":", at + 5)) {
                const std::string e = all.substr(at, all.find('}', at) - at + 1);
                if (const int n = atoi(part(e, "n").c_str()); n > seen_event) seen_event = n, say(("* " + part(e, "what") + " " + part(e, "name")).c_str());
            }
            if (role == "host") {
                brief = "open " + part(all, "open") + " runs " + part(all, "runs") + " listed " + part(all, "listed") + " code " + part(all, "code_known") + " coming " + part(all, "coming") + " visitors";
                for (size_t at = all.find("\"name\":\"", all.find("\"visitors\"")); at != std::string::npos; at = all.find("\"name\":\"", at + 5)) brief += " " + all.substr(at + 8, all.find('"', at + 8) - at - 8);
                if (!code_file.empty() && part(all, "code_known") == "true" && load(code_file.c_str()).empty())
                    if (FILE *o = fopen(code_file.c_str(), "wb")) fputs(part(all, "code").c_str(), o), fclose(o);
            } else {
                brief = part(all, "role") + " " + part(all, "state") + " found " + part(all, "found") + " asked " + part(all, "asked") + " seat " + part(all, "seat") + " again " + part(all, "again") + " " + part(all, "error") + " " + part(all, "message");
                const std::string state = part(all, "state");
                if (state == "playing" && !played) played = true, in_at = s, printf("%7.2f IN after %.2f s, ping %s\n", s, s - looked, part(all, "ping").c_str());
                if (state == "ended") { say(brief.c_str()); if (played) net_command("visit leave"); break; }
            }
            if ((played || host) && s - in_at > stay) { say("leaves"); net_command("visit leave"); break; }
            static double shown;
            if (getenv("VISIT_LOG") && s - shown > 2) shown = s, say(part(all, "talk").c_str());
            if (part(all, "moved") == "true") say("back to the others"), net_command("visit back");
            if (brief != was) say(brief.c_str()), was = brief;
        }
        if (!at_place.empty() && s > 4 && (played || host) && visit_net_remote()) {
            static int scene = -1, since;
            if (state_scene() != scene) scene = state_scene(), since = state_turn();
            const int turns = state_turn() - since;
            const bool now_there = at_place == "map" ? scene == 9 && turns > 20 : at_place == "card" ? scene == 13 && turns > 5 : at_place == "start" ? scene == 3 && turns > 2 && turns < 60 :
                                   at_place == "middle" ? scene == 3 && turns > 500 : at_place == "goal" ? scene == 3 && coop_goal_on() : false;
            if (now_there) {
                printf("%7.2f at the %s: %s\n", s, at_place.c_str(), at_what.c_str());
                at_place.clear();
                if (at_what == "leave") stay = 0;
                else if (at_what == "vanish") vanish = 0;
                else cut[0] = s, cut[1] = 6;
            }
        }
        if (s > vanish) { say("vanishes"); if (log) fclose(log); fflush(nullptr); TerminateProcess(GetCurrentProcess(), 0); }
        if (s > close_at && !closed) closed = true, say("closes the game"), net_command("visit open 0 0");
        if (s > again_at) again_at = 1e9, say("opens it again"), net_command(code_file.empty() ? "visit open 2 0 0" : "visit open 1 0 0");
        if (s > remove_at && !removed) removed = true, say("sends them home"), net_command("visit remove 1"), net_command("visit remove 2"), net_command("visit remove 3");
        if (s > stall[0] && !stalled) {
            if (stall[1] < 0) stall[0] = s + 1 + rnd(3000) / 1000.0, Sleep((DWORD) (rnd((uint32_t) -stall[1])));      // again and again, up to so long
            else stalled = true, say("stands still"), Sleep((DWORD) stall[1]);
        }
        static int cutting;
        if (s > cut[0] && !cutting) cutting = 1, say("the cable is out"), net_command("visit cut 1");
        if (s > cut[0] + cut[1] && cutting == 1) cutting = 2, say("the cable is in"), net_command("visit cut 0");
        const bool stop = host && s > pause[0] && s < pause[1] && !visit_net_remote();
        static double goes_on = -1;
        if (stop != paused) paused = stop, goes_on = stop ? -1 : s, say(stop ? "pauses" : "goes on"), ahead_pause(stop, now()), visit_net_stands(stop);
        if (goes_on >= 0 && s - goes_on > 1) goes_on = -1, result = 6, say("STANDS STILL after the pause");
        // The buttons of a player, about every 60 ms something new
        if (s > next_press) {
            next_press = s + 0.03 + rnd(60) / 1000.0;
            const int seat = visit_net_seat();
            for (int k = 0; k < visit_net_seats() && (host || visit_net_on()) && visit_net_listens(); k++) {
                if (state_scene() == 9) pads = rnd(4) == 0 ? PADB_A : rnd(6) == 0 ? PADB_RIGHT : rnd(20) == 0 ? PADB_UP : rnd(20) == 0 ? PADB_DOWN : 0;
                else if (mash) pads = (rnd(4) ? PADB_RIGHT : rnd(2) ? PADB_LEFT : 0) | (rnd(2) ? PADB_B : 0) | (rnd(3) ? PADB_Y : 0) | (rnd(10) ? 0 : PADB_DOWN) | (seat == 0 ? 0 : rnd(30) ? 0 : PADB_START);
                else pads = coop_bot(seat + k);
                ahead_stamp((uint32_t) (seat + k), pads | visit_net_bits(k), -1, -1, now());
            }
        }
        if (s > wrong && !wronged && played) wronged = true, say("something in the game changes by itself"), game_set_lives(0, 77);
        const int64_t a = now();
        const int did = visit_net_on() ? visit_net_work(a) : ahead_work(a);
        const double ms = (double) (now() - a) * 1000 / (double) sRate;
        sWorst = std::max(sWorst, ms);
        if (did & AHEAD_DID_RUN) sRunMs += ms;
        if (did & AHEAD_NEW_FINAL) {
            const uint32_t final = ahead_final_step();
            if (told && s - last_step_at > worst_gap && !paused) worst_gap = s - last_step_at;
            last_step_at = s;
            goes_on = -1;
            if (!told || final - told > 200) told = final - 1;
            for (; told != final; told++) if (log && sStep[(told + 1) % 256] == told + 1) fprintf(log, "%u %d %08x\n", told + 1, sSceneOf[(told + 1) % 256], sSum[(told + 1) % 256]);
        }
        if (!did) Sleep(1);
    }
    AheadStats st;
    ahead_get_stats(&st);
    if (!host && !played) result = 4;
    printf("%7.2f end: step %u, scene %d, corrections %u, %u steps again, %u too old, longest time without a final step %.0f ms, longest piece of work %.0f ms, lives %d\n", t(), told, state_scene(), st.corrections, st.steps_again, st.too_old,
           worst_gap * 1000, sWorst, (int) atoi(part(hw_state_json(), "lives").c_str()));
    const std::string all = net_status_json();
    size_t at = all.find("\"log\":[");
    printf("log %s\n", all.substr(at + 7, all.find(']', at) - at - 7).c_str());
    visit_net_close();
    if (log) fclose(log);
    fflush(nullptr);
    TerminateProcess(GetCurrentProcess(), (UINT) result);
}
