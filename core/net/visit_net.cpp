// See visit_net.h
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include "visit_net.h"
#include <windows.h>
#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <algorithm>
#include <atomic>
#include <deque>
#include <mutex>
#include <string>
#include <vector>
#include "coop.h"
#include "deluxe.h"
#include "platform.h"
#include "state.h"
#include "card.h"
#include "openlist.h"
#include "upnp.h"

using namespace net;

extern "C" void net_status_now(const char *const *notes, int count);      // net_api.cpp: the status is written now, with these lines for the log
extern "C" int (*visit_net_prepare)(const char *settings);
int (*visit_net_prepare)(const char *settings);

namespace {
enum { SEATS = 4, HERE_MOST = 3, HOST_BACK = 10, GUEST_BACK = 20, SUMS = 256, WAY_BACK_LONGEST = 18000, FAR_BEHIND = 150, KNOCKS = 24 };     // steps
enum : uint32_t { WHO_HE_IS = VISIT_HERE | VISIT_RIVAL | VISIT_LEADS, HOST_PAD = 0x3fffffu, PAD = 0x7fffu };
enum : uint8_t { FROM_HOST = 1, FROM_GUEST = 2, GOODBYE = 3, FROM_MATE = 4, MOVED = 5 };
enum : uint8_t { H_START = 1, H_STANDS = 2, H_TOO_LONG = 4, H_IN = 8, H_NAMES = 16, H_MEMBERS = 32, H_GAP = 64, H_ALONE = 128 };
enum class Bye : uint8_t { Left = 0, Removed, Closed, Lost, LostFight, WonFight };
enum : uint8_t { NEEDS_START = 0, CATCHES_UP = 1, IS_READY = 2 };
const Micros PERIOD = 16667, LOST = 2000000, KEEP_LOST = 120000000, COMING = 25000000, TRY = 14000000, NEXT_TRY = 3500000, HOST_LOST = 1500000, AGAIN_ALONE = 1200000, AGAIN = 115000000;

struct Stamp { uint32_t number = 0, step = 0, pad = 0, held = 0; int16_t x = -1, y = -1; uint8_t pen = 0, player = 0; };       // player: 0, 1 .. at his PC
struct Rec { uint32_t pad[SEATS] = {}; int16_t x[SEATS] = {-1, -1, -1, -1}, y[SEATS] = {-1, -1, -1, -1}; bool operator==(const Rec &o) const { return !memcmp(this, &o, sizeof o); } };

// ---------------------------------------------------------------- packets
void put_touch(Writer &w, int x, int y) { w.u8((uint32_t) x), w.u8((uint32_t) y); }
void put_stamp(Writer &w, const Stamp &s, uint32_t base) {
    w.var(s.step - base);
    w.var((s.pad & 0xfffffff) << 4 | (uint32_t) s.player << 2 | (s.x >= 0 ? 2u : 0u) | s.pen);
    w.var(s.held);
    if (s.x >= 0) put_touch(w, s.x, s.y);
}
Stamp get_stamp(Reader &r, uint32_t base, uint32_t allowed) {
    Stamp s;
    s.step = base + r.var();
    const uint32_t v = r.var();
    s.pad = v >> 4 & allowed, s.player = v >> 2 & 3, s.pen = v & 1, s.held = r.var() & allowed;
    if (v & 2) s.x = (int16_t) r.u8(), s.y = (int16_t) std::min(r.u8(), 191u);
    return s;
}
void put_rec(Writer &w, const Rec &a) {
    for (int p = 0; p < SEATS; p++) {
        w.var(a.pad[p] << 1 | (a.x[p] >= 0));
        if (a.x[p] >= 0) put_touch(w, a.x[p], a.y[p]);
    }
}
Rec get_rec(Reader &r) {
    Rec a;
    for (int p = 0; p < SEATS; p++) {
        const uint32_t v = r.var();
        a.pad[p] = v >> 1 & (p ? PAD | VISIT_BITS : HOST_PAD | VISIT_BITS);
        if (v & 1) a.x[p] = (int16_t) r.u8(), a.y[p] = (int16_t) std::min(r.u8(), 191u);
    }
    return a;
}
// Steps from `first` on, equal ones together. Returns the first one that found no room
uint32_t put_records(Writer &w, const std::deque<Rec> &rec, uint32_t rec_first, uint32_t first, uint32_t last, int room) {
    const int at = w.at + 4;
    int runs = 0;
    // `first` can come from another PC: never look outside of what is there
    const uint32_t end = rec_first + (uint32_t) rec.size();          // the first one that is not there yet
    if (first < rec_first || first > end) first = 0;
    if ((int32_t) (last + 1 - end) > 0) last = end - 1;
    w.u32(first);
    w.u16(0);
    while (first && first < end && (int32_t) (last - first) >= 0 && room - w.at > 60 && runs < 400) {
        const Rec &a = rec[first - rec_first];
        uint32_t n = 1;
        while ((int32_t) (last - first - n) >= 0 && n < 16000 && rec[first + n - rec_first] == a) n++;
        w.var(n), put_rec(w, a);
        first += n, runs++;
    }
    w.p[at] = (uint8_t) runs, w.p[at + 1] = (uint8_t) (runs >> 8);
    return first;
}
void put_address(Writer &w, const Address &a) {
    w.u8(a.v4() ? 4 : 6);
    w.raw(a.ip + (a.v4() ? 12 : 0), a.v4() ? 4 : 16);
    w.u16(a.port);
}
Address get_address(Reader &r) {
    Address a;
    const bool four = r.u8() == 4;
    if (four) a.ip[10] = a.ip[11] = 0xff;
    r.raw(a.ip + (four ? 12 : 0), four ? 4 : 16);
    a.port = (uint16_t) r.u16();
    return a;
}

// ---------------------------------------------------------------- everything that both threads know
std::recursive_mutex sLock;
struct Hold { std::lock_guard<std::recursive_mutex> h{sLock}; };
Hub sHub;
Upnp sRouter;
UdpMail sMail;
Book sBook(sMail);
OpenList sList(sBook);
HANDLE sThread, sWake;
std::atomic<bool> sStop;
enum class Role { Off, Host, Seek, Guest } sRole = Role::Off;
std::vector<uint8_t> sWord;                   // of the room: that the game begins
std::string sName = "Player", sSpace, sError, sCode, sMessage, sSettings;
bool sPrepare;                                // a room: the game is still to be started
uint8_t sSecret[32];                          // a random number of this PC. Nobody else ever sees it
uint32_t sRom;                                // the first bytes of the SHA-1 of the game file
Micros sCloseAt;                              // the network stays for a moment after the game was closed for others, to say so
bool sKeepsFile = true;                       // whose file has the progress: that of the PC that began the game
std::vector<std::string> sBlocked, sStun;
std::vector<Address> sBlockedFrom;            // and where they came from
bool sUpnp = true, sOpened = false, sBookOpen = false, sOwnBook = false, sCut = false;
BadNetSettings sBad;
int64_t sRate = 1;
AheadConfig sConfig;
std::atomic<int> sShown;                      // counts what the display should hear about at once
uint8_t sGeneration;                          // counts the hosts of this game
uint8_t sPlayers = 1;                         // at this PC, as wished
int sWants[3] = {-1, -1, -1};                 // who the players of this PC would like to be: 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad, -1 no wish
int sSentWants[3] = {-1, -1, -1};             // the same as the host of the game we are in knows it: he decides with it
struct Event { int number, seat; std::string what, name; };
std::deque<Event> sEvents;                    // for the small lines on the screen
int sEventNumber;
std::string sSeen[SEATS];                     // who sat where when the last event was made
uint32_t sTaken;                              // of the scheduler's stamps
bool sLocal;                                  // the scheduler knows the own places

struct Link {                                 // the clock of the packets with one other PC
    uint32_t out = 0, in = 0, stamp = 0;
    Micros stamp_at = 0, heard = 0, sent = 0;
    double rtt = 0, all[16] = {};
    double fast[4] = {}, least = 0;           // the shortest way there and back, of a second each and of the last four
    int count = 0;
    Micros fast_at = 0;
};
struct Guest {                                // host: one other PC. Its number is that of its place in the hub
    bool on = false;
    uint8_t id = 0;                           // of everybody who ever came to this game: the smallest one is the next host
    uint8_t who[16] = {}, pass[16] = {}, shared[32] = {};       // marks of his numbers, see mark()
    bool by_letter = false;
    std::string name = "Player";
    bool rival = false, leads = false;
    int count = 1;                            // players at his PC
    int wants[3] = {-1, -1, -1};              // who his players would like to be, as sWants
    Micros since = 0;
    Link link;
    bool here = false, lost = false;          // connected; was connected
    uint8_t phase = NEEDS_START;
    uint32_t start = 0, have = 0;             // the start he has, and the newest step of the record
    uint32_t next = 0;                        // the next step of the record to send. Again from `have` when he does not say that they arrived
    Micros next_since = 0;
    int seat = -1, old_seat = -1;
    bool leaves = false;                      // the game thread takes him out of the game
    bool forget = false;                      // and then he is forgotten
    std::vector<Stamp> stamps;                // arrived, not yet given to the scheduler
    std::deque<Stamp> live;                   // given to it, not yet final: for the others
    uint32_t stamp_in = 0, closed = 0;
    uint8_t members = 0;                      // the version of the list of members that he has
    uint32_t mask() const { return seat < 0 ? 0 : ((1u << count) - 1) << seat; }
} sGuest[HUB_PEERS];
struct Gone { uint8_t pass[16]; int seat; bool leads; Micros at; };
std::vector<Gone> sGone;                      // who was here: he gets his old place when it is free
struct Host {                                 // the host's game, written by the game thread
    int open = 0;
    bool rivals = false, partners = false;    // partners: a room of friends, everybody's progress counts
    bool runs = false;                        // the game is open (visit_on)
    int seat = 0, count = 1;                  // the own places
    int brother = 0;                          // visit_brother() of the game, for the wishes of the others
    int starts = -1;
    int not_here = -1;                        // visit_starts() of a place that was closed for others: its record has a hole, they come in at the next one
    std::vector<uint8_t> start;
    uint32_t start_step = 0;
    std::deque<Rec> rec;                      // of the steps from rec_first on
    uint32_t rec_first = 1, final = 0;
    std::deque<Stamp> own_live;
    uint32_t clock_step = 0;                  // this step was due at clock_at
    Micros clock_at = 0;
    bool stands = false;
    uint32_t remote = 0;                      // places that the scheduler takes from others
    uint32_t ghosts = 0;                      // of a host who is gone: to be taken out
    uint32_t base = 0;                        // the record of the host before went up to here
    int fight = 0, fight_was = 0;             // how the fight of this level ended, visit_fight()
    uint8_t next_id = 1, members = 1;
    uint8_t secret[32] = {};                  // the keys for the ways between the others come from it
    int moved = -1;                           // our line was cut, and the others have gone on: this one keeps their game
    uint8_t moved_generation = 0;
    int goes_to = -1;
    Micros goes_since = 0;
    uint32_t mask() const { return ((1u << count) - 1) << seat; }
} sHost;
struct Mate {                                 // visitor: another one in this game
    uint8_t id = 0, pass[16] = {};
    int seat = -1, count = 1, peer = -1;
    bool rival = false, leads = false;
    std::string name;
    // when the host is gone
    Micros heard = 0;
    bool lost = false, first_host = false, keyed = false, tried = false, was_up = false;       // keyed: his way uses this key and not that of the room
    uint8_t key[32] = {};
    std::vector<Address> to;
    Micros since = 0;
    uint32_t have = 0;
};
struct Visit {
    bool newer = false;
    int peer = -1;                            // of the host
    Link link;
    std::string names[SEATS];
    uint8_t phase = NEEDS_START, id = 0, members = 0;
    int open = 1;
    bool rivals = false, partners = false;
    std::string code;
    std::vector<Mate> mates;
    std::vector<uint8_t> start;
    uint32_t start_step = 0;
    std::deque<Rec> rec;
    uint32_t rec_first = 1, have = 0;         // have: newest step of the record, without a gap from rec_first on
    int seat = -1, count = 1, host_seat = 0;
    uint32_t said_ids = 0;
    uint8_t host[32] = {};                    // key of the host on the list
    bool looks_again = false;
    Micros mates_at = 0;                      // when the last list of the others was taken
    std::vector<Address> knocked;             // addresses of others that the host has named
    bool in = false, stands = false, too_long = false, rival = false, leads = false, display = true, was_in = false;
    std::vector<Stamp> live[SEATS];           // of the others, newer than the record
    std::deque<Stamp> mine;                   // not yet confirmed by the host
    std::deque<Stamp> past;                   // for what is held after a step
    uint32_t number = 0, closed = 0;
    struct { uint32_t step = 0, sum = 0; } sums[8];
    double clock[48] = {};                    // host's clock minus ours, in steps, without the way
    int clocks = 0;
    Micros gone = 0, mate_sent = 0;           // since when the host is not heard any more
    bool said_bye = false, alone = false, take_over = false;
    // game thread
    bool begun = false, follows = false;
    uint32_t at = 0, fed = 0;                 // at: the game stands after this step
    uint32_t applied[SEATS] = {};
    int again = 0, starts = -1;
    Micros last_send = 0;
    bool ended = false;
    uint32_t mask() const { return seat < 0 ? 0 : ((1u << count) - 1) << seat; }
} sVisit;
struct Try { uint8_t key[32], shared[32]; int peer = 0; Micros since = 0; bool answered = false; };
struct Seek {                                 // the search
    int wish = 0;
    bool by_code = false;
    std::string code;
    Micros since = 0, last = 0;
    std::vector<Try> tries;
    std::vector<std::string> over;            // keys of games that did not work
    int seen = 0;
    bool again = false;                       // the host went away while he was still on his way in: the others go on somewhere
} sSeek;
uint32_t sSum[SUMS], sSumStep[SUMS];          // checksums of the newest runs, game thread

int64_t counts(Micros us) { return us / 1000000 * sRate + us % 1000000 * sRate / 1000000; }
Micros micros(int64_t c) { return c / sRate * 1000000 + c % sRate * 1000000 / sRate; }
int64_t counts_now() { LARGE_INTEGER t; QueryPerformanceCounter(&t); return t.QuadPart; }
void note(const char *format, ...) {
    char t[240];
    va_list v;
    va_start(v, format);
    vsnprintf(t, sizeof t, format, v);
    va_end(v);
    if (sHub.notes.size() < 400) sHub.notes.push_back(t);
}
void event(const char *what, const std::string &name, int seat) {
    sEvents.push_back({++sEventNumber, seat, what, name});
    while (sEvents.size() > 8) sEvents.pop_front();
    sShown++;
}
bool same_who(const uint8_t *a, const uint8_t *b) { return !memcmp(a, b, 16); }
// The number that a PC shows to a host is made from its secret: `who` is always the same, for the block list; `pass` is another one for each game,
// so whoever learns it as the host of one game cannot take a place in another with it. What a host keeps, shows or hands on is only the mark of a
// number: it can be compared, but nobody can come with it.
void number_of(uint8_t out[16], const char *what, const std::string &game) {
    uint8_t h[32];
    hash_key(h, sSecret, what, game.data(), (int) game.size());
    memcpy(out, h, 16);
}
void mark(uint8_t out[16], const uint8_t number[16]) {
    static const uint8_t none[32] = {};
    uint8_t h[32];
    hash_key(h, none, "mark", number, 16);
    memcpy(out, h, 16);
}
bool is_somebody(const uint8_t *a) { for (int i = 0; i < 16; i++) if (a[i]) return true; return false; }
std::string who_text(const uint8_t *who) {
    std::string o;
    char t[4];
    for (int i = 0; i < 16; i++) snprintf(t, sizeof t, "%02x", who[i]), o += t;
    return o;
}

// ---------------------------------------------------------------- the clock of the packets
void head(Writer &w, uint8_t kind, Link &l, Micros now) {
    w.u8(kind);
    w.u8(sGeneration);
    w.u32(++l.out);
    w.u32((uint32_t) now | 1);
    w.u32(l.stamp);
    w.u32((uint32_t) (now - l.stamp_at));
}
bool take_head(Reader &r, Link &l, Micros at, bool *newest) {
    const uint32_t seq = r.u32(), stamp = r.u32(), echo = r.u32(), held = r.u32();
    if (r.bad) return false;
    l.heard = at;
    *newest = (int32_t) (seq - l.in) > 0;
    if (*newest) l.in = seq, l.stamp = stamp, l.stamp_at = at;
    if (echo) {
        const double rtt = (double) (int32_t) ((uint32_t) at - echo - held);
        if (rtt > -1000 && rtt < 5e6) {
            l.all[l.count++ & 15] = std::max(rtt, 0.0);
            double v[16];
            const int n = std::min(l.count, 16);
            memcpy(v, l.all, sizeof v);
            std::nth_element(v, v + n / 2, v + n);
            l.rtt = v[n / 2];
            if (!l.fast_at) for (double &f : l.fast) f = v[n / 2];
            if (!l.fast_at || at - l.fast_at > 1000000) {
                for (int i = 3; i > 0; i--) l.fast[i] = l.fast[i - 1];
                l.fast[0] = std::max(rtt, 0.0), l.fast_at = at;
            }
            l.fast[0] = std::min(l.fast[0], std::max(rtt, 0.0));
            l.least = std::min(std::min(l.fast[0], l.fast[1]), std::min(l.fast[2], l.fast[3]));
        }
    }
    return true;
}
void (*sTap)(const uint8_t *d, int size);      // tests: sees every packet
void hub_send(int peer, const uint8_t *d, int size, Micros now) {
    if (sTap) sTap(d, size);
    if (!sCut) sHub.send(peer, d, size, now);
}
void goodbye(int peer, Bye why, Micros now) {
    uint8_t d[2] = {GOODBYE, (uint8_t) why};
    for (int i = 0; i < 4; i++) hub_send(peer, d, 2, now);
}

// ---------------------------------------------------------------- host: the network's side
uint32_t taken_seats() {
    uint32_t m = sHost.mask();
    for (auto &g : sGuest) if (g.on) m |= g.mask();
    return m;
}
int free_seats() {
    int n = SEATS - sHost.count;
    for (auto &g : sGuest) if (g.on && !g.lost) n -= g.count;
    return std::max(n, 0);
}
bool has_rival() { for (auto &g : sGuest) if (g.on && !g.lost && g.rival) return true; return false; }

void remember(const Guest &g, Micros now) {
    if (g.seat < 0 || g.rival || !is_somebody(g.pass)) return;
    for (size_t i = 0; i < sGone.size(); i++) if (same_who(sGone[i].pass, g.pass)) sGone.erase(sGone.begin() + (long) i--);
    Gone o;
    memcpy(o.pass, g.pass, 16);
    o.seat = g.seat, o.leads = g.leads, o.at = now;
    sGone.push_back(o);
    if (sGone.size() > 8) sGone.erase(sGone.begin());
}
// He is not in the game any more. lost: his connection broke, and he may be back soon
void drop_guest(int peer, Micros now, bool say = false, Bye why = Bye::Closed, bool lost = false) {
    Guest &g = sGuest[peer];
    if (!g.on) return;
    if (say && g.here) goodbye(peer, why, now);
    if (g.by_letter) sList.done(g.shared);
    if (say && why == Bye::Removed) { for (size_t i = 0; i < sGone.size(); i++) if (same_who(sGone[i].pass, g.pass)) sGone.erase(sGone.begin() + (long) i--); }
    else remember(g, now);
    sHost.members++;
    g.lost = lost, g.here = false, g.since = now;
    if (!lost) g.forget = true;
    if (g.seat >= 0) { g.leaves = true; sShown++; return; }
    if (lost) return;
    sHub.remove_player(peer);
    g = Guest();
    sShown++;
}

void mate_key(uint8_t key[32], int a, int b) {
    const uint8_t both[2] = {(uint8_t) std::min(a, b), (uint8_t) std::max(a, b)};
    hash_key(key, sHost.secret, "mates", both, 2);
}
void put_members(Writer &w, const Guest &to) {
    w.u8(sHost.members);
    w.u8(to.id);
    w.u8((uint32_t) sHost.open | (sHost.rivals ? 4u : 0u) | (sHost.partners ? 8u : 0u));
    char code[6] = {};
    memcpy(code, sCode.data(), std::min(sCode.size(), sizeof code));
    w.raw(code, 6);
    int n = 0;
    auto told = [&](const Guest &g) { return g.on && (g.here || g.lost || !g.by_letter) && &g != &to && g.id; };      // who is lost may come back: the way to him stays
    for (auto &g : sGuest) n += told(g);
    w.u8((uint32_t) n);
    for (int k = 0; k < HUB_PEERS; k++) {
        const Guest &g = sGuest[k];
        if (!told(g)) continue;
        w.u8(g.id), w.raw(g.pass, 16), w.u8((uint32_t) (g.lost ? 0 : g.seat + 1) | (uint32_t) g.count << 3 | (g.rival ? 64u : 0u) | (g.leads ? 128u : 0u));
        const std::string name = clean_name(g.name);
        w.u8((uint32_t) name.size()), w.raw(name.data(), (int) name.size());
        uint8_t key[32];
        mate_key(key, g.id, to.id);
        w.raw(key, 32);
        const auto a = sHub.addresses(k);
        const int many = (int) std::min(a.size(), (size_t) 4);
        w.u8((uint32_t) many);
        for (int i = 0; i < many; i++) put_address(w, a[(size_t) i]);
    }
}

std::string host_name(int seat) {                                          // who sits there
    if (sHost.mask() >> seat & 1) return seat == sHost.seat ? clean_name(sName) : clean_name(sName) + " " + std::to_string(seat - sHost.seat + 1);
    for (auto &g : sGuest) if (g.on && !g.lost && g.mask() >> seat & 1) return seat == g.seat ? g.name : g.name + " " + std::to_string(seat - g.seat + 1);
    return "";
}

void send_to_guest(int peer, Micros now) {
    Guest &g = sGuest[peer];
    if (!g.on || (!g.here && !g.lost)) return;
    uint8_t d[MAX_PACKET];
    Writer w(d, sizeof d);
    head(w, FROM_HOST, g.link, now);
    const uint32_t since = sHost.final - sHost.start_step;
    const bool too_long = g.phase == NEEDS_START && since > WAY_BACK_LONGEST;
    const bool start = g.phase == NEEDS_START && !too_long && !sHost.start.empty() && sHost.runs;
    const bool names = !start && g.link.out % 20 == 1, members = !start && !names && g.members != sHost.members && g.link.out % 4 == 2;
    w.u8((start ? H_START : 0u) | (sHost.stands ? H_STANDS : 0u) | (too_long ? H_TOO_LONG : 0u) | (g.seat >= 0 && !g.leaves ? H_IN : 0u) | (names ? H_NAMES : 0u) | (members ? H_MEMBERS : 0u) |
         (g.phase != NEEDS_START && sHost.runs && (int32_t) (g.have + 1 - sHost.rec_first) < 0 ? H_GAP : 0u) | (sHost.remote ? 0u : H_ALONE));
    w.u8((uint32_t) (g.seat < 0 ? 0 : g.seat) | (uint32_t) g.count << 2 | (g.rival ? 16u : 0u) | (g.leads ? 32u : 0u));
    w.u8((uint32_t) sHost.seat);
    w.u32(sHost.base);
    w.u32(g.stamp_in);
    const double clock = sHost.clock_step + (sHost.stands ? 0.0 : (double) (now - sHost.clock_at) / PERIOD);
    w.u32((uint32_t) clock);
    w.u8((uint32_t) ((clock - floor(clock)) * 256));
    if (names)
        for (int p = 0; p < SEATS; p++) {
            const std::string n = host_name(p);
            w.u8((uint32_t) n.size()), w.raw(n.data(), (int) n.size());
        }
    if (members) put_members(w, g);
    if (start) {
        w.u16((uint32_t) sHost.start.size());
        w.raw(sHost.start.data(), (int) sHost.start.size());
    }
    // The record from where he is
    w.u32(sHost.final);
    const uint32_t wanted = g.have + 1;
    if ((int32_t) (g.next - wanted) < 0 || now - g.next_since > (Micros) (g.link.rtt * 1.5) + 60000) g.next = wanted, g.next_since = now;
    const uint32_t first = g.phase == NEEDS_START || g.next < sHost.rec_first ? 0 : g.next;
    const uint32_t next = put_records(w, sHost.rec, sHost.rec_first, first, sHost.final, w.size);
    if (first) g.next = next;
    // Checksums of some final steps: with them he sees whether his game is the same
    const uint32_t at = sHost.final & ~7u;
    const bool known = at && sSumStep[at % SUMS] == at;
    w.u8(known);
    if (known) w.u32(at), w.u32(sSum[at % SUMS]);
    // What the others press right now, not final yet
    const int live_at = w.at;
    int live = 0;
    w.u8(0);
    auto add = [&](int seat, const std::deque<Stamp> &l) {
        for (auto &s : l) if ((int32_t) (s.step - sHost.final) > 0 && w.size - w.at > 40 && live < 60) w.u8((uint32_t) (seat + s.player)), w.var(s.number), put_stamp(w, s, sHost.final), live++;
    };
    add(sHost.seat, sHost.own_live);
    for (auto &o : sGuest) if (o.on && o.seat >= 0 && !o.leaves && &o != &g) add(o.seat, o.live);
    d[live_at] = (uint8_t) live;
    if (w.bad) return;
    g.link.sent = now;
    hub_send(peer, d, w.at, now);
}

void take_from_guest(int peer, Reader &r, Micros at) {
    Guest &g = sGuest[peer];
    bool newest;
    if (g.lost) g.link.in = 0;               // he comes back, perhaps after he had kept a game himself: his packets count from 1 again
    if (!take_head(r, g.link, at, &newest)) return;
    const uint8_t phase = (uint8_t) r.u8(), members = (uint8_t) r.u8(), wish = (uint8_t) r.u8();
    uint8_t who[16], pass[16];
    const bool ids = r.u8() == 1;
    if (ids) r.raw(who, 16), r.raw(pass, 16);
    const uint32_t start = r.u32(), have = r.u32(), closed = r.u32(), first = r.u32();
    const int count = (int) r.u8();
    if (r.bad || phase > IS_READY || count > 60 || have > sHost.final || (int32_t) (closed - sHost.final) > 2000) return;
    std::vector<Stamp> in;
    const uint32_t bits = VISIT_HERE | (g.rival ? (uint32_t) VISIT_RIVAL : 0u) | (g.leads ? (uint32_t) VISIT_LEADS : 0u);
    for (int i = 0; i < count; i++) {
        Stamp s = get_stamp(r, closed > 4096 ? closed - 4096 : 0, g.leads ? PAD : 0x7ff3u);      // a guest has no Start and no Select: the menus are the host's
        s.number = first + (uint32_t) i;
        if (s.player >= g.count) s.player = 0;
        const uint32_t all = bits | (g.seat >= 0 && s.player < 3 ? visit_who_bits_of(sHost.brother, g.seat + s.player, g.wants[s.player]) : 0u);
        s.pad |= all, s.held |= all;         // that he is there and who he would like to be is decided here
        in.push_back(s);
    }
    if (r.bad) return;
    if (g.lost) {                            // he is back: everything as if he came anew, but he has the game already
        if (free_seats() < g.count) return;
        g.lost = false, g.here = true, g.since = at;
        note("a player is back");
        sList.renew_code(at);
        event("back", g.name, g.old_seat);
        sHost.members++;
    }
    if (ids) {
        uint8_t m[16];
        if (is_somebody(who)) mark(g.who, who);
        if (is_somebody(pass)) { mark(m, pass); if (!same_who(m, g.pass)) memcpy(g.pass, m, 16), sHost.members++; }
    }
    g.members = members;
    if (g.seat < 0) g.count = std::min(std::max((int) wish, 1), (int) HERE_MOST);
    if (!g.stamp_in && count) g.stamp_in = first - 1;
    for (auto &s : in) if (s.number == g.stamp_in + 1) { g.stamp_in++; if (g.seat >= 0 && !g.leaves) g.stamps.push_back(s); }
    if (g.stamps.size() > 4000) return drop_guest(peer, at, true, Bye::Removed);
    if ((int32_t) (closed - g.closed) > 0) g.closed = closed;
    if (!newest) return;
    if (start != g.start || (int32_t) (have - g.have) > 0 || phase != g.phase) {
        if (have != g.have) g.next_since = at;
        g.start = start, g.have = have, g.phase = phase;
    }
    if (sWake) SetEvent(sWake);
}

std::string own_card(bool answer) {
    Card c;
    c.answer = answer;
    c.router = sHub.router();
    c.port = sHub.port();
    const Address outside = sRouter.outside();
    c.open = outside.port && !sRouter.behind_another();
    if (c.open) c.outside.push_back(outside);
    for (auto &a : sHub.seen()) if (a.v4() && !(a.ip[12] == 100 && (a.ip[13] & 0xc0) == 64)) c.outside.push_back(a);
    for (size_t k = 1; k < c.outside.size();) {
        if (!memcmp(c.outside[k].ip, c.outside[0].ip, 16)) c.outside.erase(c.outside.begin() + (long) k);
        else k++;
    }
    static std::vector<Address> home;        // Windows takes some time for it
    static Micros home_at;
    if (!home_at || now_us() - home_at > 5000000) home = Udp::own(sHub.port()), home_at = now_us();
    for (auto a : home) {
        a.port = sHub.port();
        if (!a.v4()) c.six.push_back(a);
        else if (std::find(c.outside.begin(), c.outside.end(), a) == c.outside.end()) c.home.push_back(a);
    }
    return write_card(c);
}
bool is_hard(RouterKind k) { return k == RouterKind::Hard || k == RouterKind::Steps; }
bool is_open() { return sRouter.outside().port && !sRouter.behind_another(); }

// The number, or an address he came from. Without the port: the next program has another one
bool is_blocked(const std::string &who, const std::vector<Address> &from) {
    if (std::find(sBlocked.begin(), sBlocked.end(), who) != sBlocked.end()) return true;
    for (auto &a : from) for (auto &b : sBlockedFrom) if (!memcmp(a.ip, b.ip, 16)) return true;
    return false;
}

void hear_letter(const OpenList::Ask &a, Micros now) {
    Card c;
    if (read_card(a.letter.card, &c) != CardError::None) return;
    Verdict v = Verdict::Come;
    uint8_t who_mark[16], pass_mark[16] = {};
    mark(who_mark, a.letter.who);
    if (is_somebody(a.letter.pass)) mark(pass_mark, a.letter.pass);
    const std::string who = who_text(who_mark);
    int peer = -1, seat = -1;
    bool leads = sHost.partners && a.letter.code == sCode && !a.letter.rival;
    const int wish = std::min(std::max((int) a.letter.players, 1), (int) HERE_MOST);
    // Somebody whom we have lost, with a new program or a new address: he takes the place of his old self
    for (int k = 0; k < HUB_PEERS; k++) if (sGuest[k].on && is_somebody(pass_mark) && same_who(sGuest[k].pass, pass_mark)) drop_guest(k, now);
    for (auto &g : sGone) if (is_somebody(pass_mark) && same_who(g.pass, pass_mark) && now - g.at < 600000000) seat = g.seat, leads |= g.leads && sHost.partners;
    if (a.letter.build != state_program_id()) v = Verdict::OtherVersion;
    else if (a.letter.rom != sRom) v = Verdict::OtherGame;
    else if (is_blocked(who, c.all()) || free_seats() == 0 || (sHost.open == 0 && seat < 0)) v = Verdict::Full;      // whoever is blocked does not learn it
    else if (sHost.open == 1 && a.letter.code != sCode) v = Verdict::Full;
    else if (a.letter.rival && (!sHost.rivals || has_rival())) v = Verdict::Full;
    else if (is_hard(sHub.router().kind) && is_hard(c.router.kind) && !is_open() && !c.open) v = Verdict::NoWay;
    for (int k = HUB_PEERS - 1; k > 0 && v == Verdict::Come; k--) if (!sGuest[k].on) peer = k;
    if (v == Verdict::Come && peer < 0) v = Verdict::Full;
    note("a letter: %s", v == Verdict::Come ? "he may come" : v == Verdict::Full ? "no place" : v == Verdict::NoWay ? "no way between two difficult routers" : v == Verdict::OtherGame ? "another game file" : "another version");
    sList.answer(a, v, v == Verdict::Come ? own_card(true) : "");
    if (v != Verdict::Come) return;
    Guest &g = sGuest[peer];
    g = Guest();
    g.on = true, g.by_letter = true;
    g.id = sHost.next_id++;
    memcpy(g.shared, a.shared, 32), memcpy(g.who, who_mark, 16), memcpy(g.pass, pass_mark, 16);
    g.name = a.letter.name.empty() ? "Player" : a.letter.name;
    g.rival = a.letter.rival, g.leads = leads, g.count = std::min(wish, free_seats()), g.wants[0] = a.letter.wants;
    // His old place first. Else the usual place of the figure he asks for: there he is that one from the first moment on, also with a brother's body
    g.old_seat = seat >= 0 || a.letter.wants < 0 ? seat : a.letter.wants < 2 ? (a.letter.wants ^ sHost.brother) & 1 : a.letter.wants;
    g.since = now;
    uint8_t key[32];
    hash_key(key, a.shared, "play", nullptr, 0);
    sHub.add_pair(peer, key, true);
    for (auto &x : c.all()) sHub.add_address(peer, x);
    sHub.peer_router(peer, c.router);
    sShown++;
}

void see_names(std::string name[SEATS], uint32_t own) {      // small lines for the screen: who came, who left. The own places are not told
    for (int p = 0; p < SEATS; p++) {
        if (own >> p & 1) { sSeen[p] = name[p]; continue; }
        if (name[p] == sSeen[p]) continue;
        const bool rival = visit_rival(p) != 0;
        if (!sSeen[p].empty()) event("out", sSeen[p], p);
        if (!name[p].empty()) event(rival ? "rival" : "in", name[p], p);
        sSeen[p] = name[p];
    }
}

void host_tick(Micros now) {
    OpenList::Ask a;
    while (sList.ask(&a)) hear_letter(a, now);
    for (int k = 0; k < HUB_PEERS; k++) {
        Guest &g = sGuest[k];
        if (!g.on || g.leaves) continue;
        if (g.lost) {
            if (now - g.since > KEEP_LOST) { g.lost = false; drop_guest(k, now); }
            else if (now - g.link.sent > 400000) send_to_guest(k, now);          // his program is still there and only the line was gone: so he finds us again
            continue;
        }
        if (!g.here && sHub.up(k)) {
            g.here = true, g.link.heard = now, sHost.members++, sShown++;
            if (g.by_letter) sList.done(g.shared), g.by_letter = false;
            auto from = sHub.addresses(k);           // the first one is where his packets really come from
            if (from.size() > 1) from.resize(1);
            if (is_blocked(who_text(g.who), from)) { drop_guest(k, now, true, Bye::Removed); continue; }
        }
        if (!g.here && now - g.since > COMING) { drop_guest(k, now); continue; }
        if (g.here && !g.link.in && !sWord.empty() && now - g.next_since > 100000) g.next_since = now, sHub.send_room(k, sWord.data(), (int) sWord.size(), now);
        if (g.here && now - g.link.heard > (g.link.in ? LOST : COMING)) { note("a player is lost"); drop_guest(k, now, false, Bye::Lost, true); continue; }
        if (g.here && now - g.link.sent > 50000) send_to_guest(k, now);
    }
    OpenGame o;
    o.free = std::min(free_seats(), 3);
    o.guests = true, o.rivals = sHost.rivals && !has_rival(), o.hard = is_hard(sHub.router().kind) && !is_open();
    o.deluxe = deluxe_on != 0;
    sList.set(o);
    sList.listed(sHost.open == 2 && sHost.runs);
    std::string name[SEATS];
    for (int p = 0; p < SEATS; p++) {
        bool in = sHost.mask() >> p & 1;
        for (auto &g : sGuest) in |= g.on && !g.leaves && g.mask() >> p & 1;
        if (in) name[p] = host_name(p);
    }
    see_names(name, sHost.mask());
}

// ---------------------------------------------------------------- the visitor's side
void end_visit(const std::string &why) {
    if (sVisit.ended) return;
    sVisit.ended = true;
    sMessage = why;
    note("the visit ends: %s", why.c_str());
    sShown++;
}
// A host could name the address of somebody who has nothing to do with the game. So only a few in one visit, and not for long
void knock_at(const Mate &m) {
    static const bool test = getenv("VD_MUTE") != nullptr;
    for (auto &a : m.to) {
        if (!a.ok() || (a.v4() && a.ip[12] == 127 && !test)) continue;
        auto &all = sVisit.knocked;
        if (std::find(all.begin(), all.end(), a) == all.end()) {
            if (all.size() >= KNOCKS) continue;
            all.push_back(a);
        }
        sHub.add_address(m.peer, a);
    }
}
void take_members(Reader &r) {
    auto &v = sVisit;
    const uint8_t version = (uint8_t) r.u8(), id = (uint8_t) r.u8(), flags = (uint8_t) r.u8();
    char code[7] = {};
    r.raw(code, 6);
    const int n = (int) r.u8();
    if (r.bad || n > 7) { r.bad = true; return; }
    std::vector<Mate> all;
    for (int i = 0; i < n; i++) {
        Mate m;
        m.id = (uint8_t) r.u8();
        r.raw(m.pass, 16);
        const uint32_t f = r.u8();
        m.seat = (int) (f & 7) - 1, m.count = std::min(std::max((int) (f >> 3 & 7), 1), 3), m.rival = f & 64, m.leads = f & 128;
        char name[256] = {};
        const int size = (int) r.u8();
        r.raw(name, size);
        m.name = clean_name(std::string(name, (size_t) size));
        uint8_t key[32];
        r.raw(key, 32);
        std::vector<Address> to((size_t) std::min(r.u8(), 6u));
        for (auto &a : to) a = get_address(r);
        if (r.bad) return;
        memcpy(m.key, key, 32), m.to = to, m.since = now_us();
        for (auto &old : v.mates) if (old.id == m.id) m.peer = old.peer, m.keyed = old.keyed && !memcmp(old.key, key, 32), m.since = old.since, m.tried = old.tried && !memcmp(old.key, key, 32) && (old.seat >= 0 || m.seat < 0), m.was_up = old.was_up;
        all.push_back(m);
    }
    // Not more often than once a second. The host says it again and again until it was taken
    const Micros now = now_us();
    if (v.mates_at && now - v.mates_at < 1000000) return;
    v.mates_at = now;
    for (size_t at = 0; at < all.size(); at++) {
        Mate &m = all[at];
        if (m.peer < 0 && !m.tried) {
            m.keyed = true;
            // In a room everybody has a way to everybody already, and the number is the place there
            for (int k = HUB_PEERS - 1; k >= 0; k--) {
                bool used = k == v.peer || sHub.is_on(k);
                for (auto &o : v.mates) used |= o.peer == k;
                for (auto &o : all) used |= o.peer == k;
                if (!used) m.peer = k;
            }
            if (m.peer < 0) continue;
            sHub.add_pair(m.peer, m.key, id < m.id);
            knock_at(m);
        }
    }
    for (auto &old : v.mates) {
        bool there = false;
        for (auto &m : all) there |= m.id == old.id;
        if (!there && old.peer >= 0) sHub.remove_player(old.peer);
    }
    v.mates = all;
    v.members = version, v.id = id, v.open = flags & 3, v.rivals = flags & 4, v.partners = flags & 8;
    if (is_code(code)) v.code = code;
}
void take_records(Reader &r, uint32_t final) {
    auto &v = sVisit;
    uint32_t first = r.u32();
    const int runs = (int) r.u16();
    if (runs > 400) { r.bad = true; return; }
    for (int i = 0; i < runs && !r.bad; i++) {
        const uint32_t n = r.var();
        const Rec a = get_rec(r);
        if (r.bad || n > 20000 || (int32_t) (final - (first + n - 1)) < 0) { r.bad = true; return; }
        for (uint32_t k = 0; k < n; k++, first++)
            if (v.start_step && first == v.have + 1 && v.rec.size() < 400000) v.rec.push_back(a), v.have++;
    }
}
// Another PC keeps the game now
void new_host(int peer, uint8_t generation) {
    auto &v = sVisit;
    std::string name;
    int seat = -1;
    for (size_t i = 0; i < v.mates.size(); i++) if (v.mates[i].peer == peer) name = v.mates[i].name, seat = v.mates[i].seat, v.mates.erase(v.mates.begin() + (long) i--);
    note("another PC keeps the game now");
    if (v.peer >= 0 && v.peer != peer) sHub.remove_player(v.peer);
    v.peer = peer;
    sGeneration = generation;
    v.link = Link();
    v.clocks = 0, v.gone = 0, v.said_bye = false, v.members = 0;
    for (auto &l : v.live) l.clear();
    memset(v.applied, 0, sizeof v.applied);
    for (auto &x : v.sums) x = {};
    for (auto &m : v.mates) m.lost = false, m.heard = 0;
    event("host", name, seat);
}
void take_from_host(int peer, uint8_t generation, Reader &r, Micros at) {
    auto &v = sVisit;
    if (peer != v.peer) {
        bool mate = false;
        for (auto &m : v.mates) mate |= m.peer == peer;
        if (!mate || (int8_t) (generation - sGeneration) <= 0) return;
        // Our host is still there: it is one whose own line was cut and who has played on alone. He goes back to the host by himself
        if (!v.gone && !v.said_bye && at - v.link.heard < 500000) return;
        new_host(peer, generation);
    } else sGeneration = generation;
    bool newest;
    if (!take_head(r, v.link, at, &newest)) return;
    v.gone = 0;
    const uint32_t flags = r.u8(), seat = r.u8(), host_seat = r.u8(), base = r.u32(), ack = r.u32(), whole = r.u32(), part = r.u8();
    if (r.bad) return;
    std::string names[SEATS];
    if (flags & H_NAMES)
        for (auto &n : names) {
            char t[256] = {};
            const int size = (int) r.u8();
            r.raw(t, size);
            n = clean_name(std::string(t, (size_t) size));
        }
    if (flags & H_MEMBERS) take_members(r);
    std::vector<uint8_t> start;
    if (flags & H_START) {
        const int size = (int) r.u16();
        if (r.bad || size > r.left() || size > VISIT_START_MOST) return;
        start.resize((size_t) size);
        r.raw(start.data(), size);
    }
    const uint32_t final = r.u32();
    if (r.bad) return;
    if (v.start_step && base && (int32_t) (v.have - base) > 0 && (int32_t) (v.rec_first - base) <= 0 && v.have > final) {
        // The new host has not seen the last steps of the old one: they never happened
        while (v.have != base && !v.rec.empty()) v.rec.pop_back(), v.have--;
        if (v.follows && (int32_t) (ahead_final_step() - base) > 0) v.phase = NEEDS_START, v.start.clear(), v.start_step = 0, v.begun = false, sLocal = false;
        else if ((int32_t) (v.fed - base) > 0) v.fed = base;
    }
    if (flags & H_NAMES) for (int p = 0; p < SEATS; p++) if (v.names[p] != names[p]) v.names[p] = names[p], sShown++;
    if (!start.empty() && v.phase == NEEDS_START && v.start.empty()) {
        const int check = visit_check(start.data(), (int) start.size());
        if (check) { note("the description of the game was refused: %d", check); return end_visit("This game could not be joined."); }
        v.start = start;
        v.start_step = 0;                                            // the game thread reads it
    }
    if ((flags & H_GAP) && v.phase != NEEDS_START && v.start_step) v.phase = NEEDS_START, v.start.clear(), v.start_step = 0, v.begun = false, sLocal = false;      // away for too long: from the last start
    take_records(r, final);
    if (r.bad) return;
    if (r.u8() == 1) {
        const uint32_t step = r.u32(), sum = r.u32();
        if (r.bad) return;
        auto &o = v.sums[step / 8 % 8];
        if (step > o.step) o.step = step, o.sum = sum;
    }
    const int live = (int) r.u8();
    for (int i = 0; i < live; i++) {
        const int p = (int) r.u8();
        const uint32_t number = r.var();
        Stamp s = get_stamp(r, final, p ? PAD | VISIT_BITS : HOST_PAD | VISIT_BITS);
        if (r.bad || p >= SEATS) return;
        s.number = number;
        if (v.in && v.mask() >> p & 1) continue;
        auto &l = v.live[p];
        if (l.empty() || (int32_t) (number - l.back().number) > 0) l.push_back(s);
        if (l.size() > 200) l.erase(l.begin(), l.begin() + 100);
    }
    while (!v.mine.empty() && (int32_t) (v.mine.front().number - ack) <= 0) v.mine.pop_front();
    if (newest) {
        v.stands = flags & H_STANDS;
        v.too_long = flags & H_TOO_LONG;
        const bool in = flags & H_IN;
        if (in != v.in) {
            v.in = in, v.was_in |= in, sLocal = false, sShown++;
            v.seat = in ? (int) (seat & 3) : -1, v.count = std::max((int) (seat >> 2 & 3), 1);
        }
        v.rival = seat & 16, v.leads = seat & 32, v.host_seat = (int) (host_seat & 3);
        v.clock[v.clocks++ % 48] = whole + part / 256.0 - (double) at / PERIOD;
        if (v.in) see_names(v.names, v.mask());
    }
    if (sWake) SetEvent(sWake);
}
void send_to_host(Micros now) {
    auto &v = sVisit;
    if (v.peer < 0 || v.ended) return;
    uint8_t d[MAX_PACKET];
    Writer w(d, sizeof d);
    head(w, FROM_GUEST, v.link, now);
    w.u8(v.phase);
    w.u8(v.members);
    w.u8(sPlayers);
    const bool ids = !v.in || (v.said_ids++ & 15) == 0;
    w.u8(ids);
    if (ids) {
        uint8_t who[16], pass[16] = {};
        number_of(who, "who", "");
        if (!v.code.empty()) number_of(pass, "pass", v.code);
        w.raw(who, 16), w.raw(pass, 16);
    }
    w.u32(v.phase == NEEDS_START ? 0 : v.start_step);
    w.u32(v.start_step ? v.have : 0);
    w.u32(v.closed);
    w.u32(v.mine.empty() ? 0 : v.mine.front().number);
    const int n = (int) std::min(v.mine.size(), (size_t) 60);
    w.u8((uint32_t) n);
    const uint32_t base = v.closed > 4096 ? v.closed - 4096 : 0;
    for (int i = 0; i < n; i++) put_stamp(w, v.mine[(size_t) i], base);
    if (w.bad) return;
    v.link.sent = now;
    hub_send(v.peer, d, w.at, now);
}

// The host is gone. Everybody tells everybody how far his record goes. The one who came first goes on with the longest one.
void send_to_mates(Micros now, bool lost) {
    auto &v = sVisit;
    for (auto &m : v.mates) {
        if (m.peer < 0 || !sHub.up(m.peer)) continue;
        uint8_t d[MAX_PACKET];
        Writer w(d, sizeof d);
        w.u8(FROM_MATE), w.u8(sGeneration), w.u8(v.id), w.u8(lost), w.u32(v.start_step ? v.have : 0);
        const uint32_t first = m.have && (int32_t) (v.have - m.have) > 0 ? m.have + 1 : 0;
        put_records(w, v.rec, v.rec_first, first, v.have, w.size);
        if (!w.bad) hub_send(m.peer, d, w.at, now);
    }
    v.mate_sent = now;
}
void take_from_mate(int peer, Reader &r, Micros at) {
    auto &v = sVisit;
    const uint8_t id = (uint8_t) r.u8();
    const bool lost = r.u8() == 1;
    const uint32_t have = r.u32();
    if (r.bad) return;
    for (auto &m : v.mates) {
        if (m.peer != peer || m.id != id) continue;
        m.heard = at, m.lost = lost, m.have = have;
        take_records(r, have);
        if (!v.gone && at - v.mate_sent > 100000) send_to_mates(at, false);       // we still hear the host
    }
}
bool lost_host(Micros now) {                  // true: this PC keeps the game from now on
    auto &v = sVisit;
    if (now - v.mate_sent > 40000) send_to_mates(now, true);
    if (!v.follows || !v.was_in) return false;
    int mates = 0, agreed = 0, ways = 0;
    uint32_t longest = v.have;
    uint8_t first = v.id;
    bool heard = false;
    for (auto &m : v.mates) {
        if (m.seat < 0) continue;
        mates++, ways += m.was_up;
        if (!m.heard || now - m.heard > 700000) continue;
        if (!m.lost) { heard = true; continue; }
        agreed++;
        if ((int32_t) (m.have - longest) > 0) longest = m.have;
        if (!m.rival && m.id < first) first = m.id;
    }
    const Micros gone = now - v.gone;
    if (heard && !v.said_bye && !v.alone) return false;                       // the others still have him: it is our own line that is broken
    if (!agreed && !v.said_bye && !v.alone) {
        // Others with whom we have talked are silent, too: it is our own line. Else nobody is left to ask, or there is no way to him (yet)
        bool others = mates > 0;
        for (int p = 0; p < SEATS; p++) others |= p != v.host_seat && !(v.mask() >> p & 1) && !v.names[p].empty();
        // Ten seconds are enough: he plays on alone. If it was only his line he goes back to the others as soon as it is there again
        return gone > (ways ? 10000000 : others ? 4000000 : AGAIN_ALONE);
    }
    if (agreed < mates && gone < 600000 && !v.alone) return false;            // the rest may still say something
    if (v.have != longest) return false;                                      // the missing steps are on their way
    return first == v.id;
}
void guest_tick(Micros now) {
    auto &v = sVisit;
    if (v.ended) return;
    if (!v.gone && (v.said_bye || now - v.link.heard > HOST_LOST)) v.gone = now, sShown++, note(v.said_bye ? "the host has left" : "the host is not heard any more");
    if (v.gone && !v.take_over) {
        if (lost_host(now)) v.take_over = true, note("this PC keeps the game now");
        else if (v.alone && (!v.follows || !v.was_in)) return end_visit("");
        else if (!v.was_in && now - v.gone > 700000) v.looks_again = true;      // on the game's thread, see visit_net_work
        else if (now - v.gone > (v.was_in ? AGAIN : COMING)) return end_visit("The connection to the others is lost.");
    }
    if (now - v.link.sent > 20000) send_to_host(now);
    for (auto &m : v.mates) {                 // a way to another guest that does not come about: with the key that the host has given to both of us
        if (m.peer < 0 || m.keyed || sHub.up(m.peer)) { if (m.peer >= 0 && sHub.up(m.peer)) m.since = now, m.was_up = true; continue; }
        if (now - m.since < 2500000) continue;
        m.keyed = true, m.since = now;
        sHub.remove_player(m.peer);
        sHub.add_pair(m.peer, m.key, v.id < m.id);
        knock_at(m);
    }
    for (auto &m : v.mates)                   // nobody answers there: enough
        if (m.peer >= 0 && m.keyed && !v.gone && !sHub.up(m.peer) && now - m.since > 8000000) sHub.remove_player(m.peer), m.peer = -1, m.tried = true, note("no way to another player");
}

// ---------------------------------------------------------------- the search
void begin_visit(int peer, Micros now) {
    const bool partner = sSeek.by_code;
    uint8_t host[32] = {};
    for (auto &t : sSeek.tries) {
        if (t.peer == peer) memcpy(host, t.key, 32);
        sList.forget(t.key);
        if (t.peer != peer) { if (sHub.up(t.peer)) goodbye(t.peer, Bye::Left, now); sHub.remove_player(t.peer); }
    }
    sSeek.tries.clear();
    sList.look(false);
    const bool display = sVisit.display;
    sVisit = Visit();
    sVisit.display = display;
    sVisit.peer = peer;
    memcpy(sVisit.host, host, 32);
    sVisit.link.heard = now;
    if (partner) sVisit.code = sSeek.code;
    sLocal = false, sKeepsFile = false, sGeneration = 0;
    for (auto &n : sSeen) n.clear();
    sRole = Role::Guest;
    note("connected to an open game");
    sShown++;
}
void ask_game(const uint8_t key[32], bool rival, Micros now) {
    int peer = 0;
    for (int k = HUB_PEERS - 1; k > 0; k--) { bool used = false; for (auto &t : sSeek.tries) used |= t.peer == k; if (!used) peer = k; }
    if (!peer) return;
    Letter l;
    number_of(l.who, "who", "");
    if (sSeek.by_code) number_of(l.pass, "pass", sSeek.code);
    l.name = sName, l.rival = rival, l.build = state_program_id(), l.rom = sRom, l.card = own_card(false), l.players = sPlayers, l.wants = sSentWants[0];
    if (sSeek.by_code) l.code = sSeek.code;
    Try t;
    memcpy(t.key, key, 32);
    t.peer = peer, t.since = now;
    sList.write(key, l, t.shared);
    uint8_t k[32];
    hash_key(k, t.shared, "play", nullptr, 0);
    sHub.add_pair(peer, k, false);           // he knocks as soon as he has read the letter. Some routers let him in at once
    sSeek.tries.push_back(t);
    sSeek.last = now;
    sShown++;
}
void give_up(size_t i) {
    const Try t = sSeek.tries[i];
    sSeek.over.push_back(std::string((const char *) t.key, 32));
    sList.forget(t.key);
    sHub.remove_player(t.peer);
    sSeek.tries.erase(sSeek.tries.begin() + (long) i);
    sShown++;
}
void seek_tick(Micros now) {
    if (sSeek.again && now - sSeek.since > 20000000) {
        sVisit = Visit();
        sRole = Role::Guest;
        return end_visit("The connection to the others is lost.");
    }
    for (auto &t : sSeek.tries) if (sHub.up(t.peer)) return begin_visit(t.peer, now);
    OpenList::Answer b;
    while (sList.answered(&b))
        for (size_t i = 0; i < sSeek.tries.size(); i++) {
            Try &t = sSeek.tries[i];
            if (memcmp(t.shared, b.shared, 32) || t.answered) continue;
            Card c;
            if (b.verdict == Verdict::Come && read_card(b.card, &c) == CardError::None) {
                t.answered = true;
                t.since = now;
                for (auto &a : c.all()) sHub.add_address(t.peer, a);
                sHub.peer_router(t.peer, c.router);
            } else {
                give_up(i--);
                if (sSeek.by_code && sSeek.tries.empty()) sError = b.verdict == Verdict::OtherVersion ? "version" : b.verdict == Verdict::NoWay ? "no_way" : b.verdict == Verdict::OtherGame ? "rom" : "full";
            }
            break;
        }
    for (size_t i = 0; i < sSeek.tries.size(); i++) if (now - sSeek.tries[i].since > (sSeek.by_code ? COMING : TRY)) { give_up(i--); if (sSeek.by_code && sSeek.tries.empty()) sError = "no_way"; }
    if (!sHub.router_known(now) && now - sSeek.since < 3000000) return;       // the letter says where we are
    if (sSeek.by_code) {
        uint8_t key[32];
        // The host can have changed a moment ago: then the note says another one, and he is asked, too
        bool asked = sSeek.tries.size() >= 3;
        if (sList.code_game(key)) for (auto &t : sSeek.tries) asked |= !memcmp(t.key, key, 32);
        if (!asked && sList.code_game(key) && std::find(sSeek.over.begin(), sSeek.over.end(), std::string((const char *) key, 32)) == sSeek.over.end()) ask_game(key, sSeek.wish == 1, now);
        return;
    }
    std::vector<std::pair<OpenGame, bool>> good;
    int seen = 0;
    for (auto &g : sList.games(now)) {
        const bool rival = sSeek.wish == 1 || (sSeek.wish == 2 && !g.guests);
        if (rival ? !g.rivals : !g.guests) continue;
        seen++;
        if (std::find(sSeek.over.begin(), sSeek.over.end(), std::string((const char *) g.key, 32)) != sSeek.over.end()) continue;
        if (g.hard && is_hard(sHub.router().kind) && !is_open()) continue;
        bool asked = false;
        for (auto &t : sSeek.tries) asked |= !memcmp(t.key, g.key, 32);
        if (!asked) good.push_back({g, rival});
    }
    if (seen != sSeek.seen) sSeek.seen = seen, sShown++;
    if (good.empty() || sSeek.tries.size() >= 3 || (!sSeek.tries.empty() && now - sSeek.last < NEXT_TRY)) return;
    uint32_t pick;
    random_bytes(&pick, 4);
    const auto &g = good[pick % std::min(good.size(), (size_t) 5)];           // not everybody the newest one
    ask_game(g.first.key, g.second, now);
}

// ---------------------------------------------------------------- the network thread
void close_network(bool wait = false);
void receive(Micros now) {
    sHub.tick(now);
    uint8_t d[MAX_PACKET + 64];
    int peer;
    Micros at;
    for (int i = 0; i < 400; i++) {
        const int n = sHub.receive(&peer, d, sizeof d, &at);
        if (!n) break;
        if (sCut) continue;
        Reader r(d, n);
        const uint8_t kind = (uint8_t) r.u8();
        if (kind == GOODBYE) {
            const uint32_t k = std::min(r.u8(), 5u);
            if (sRole == Role::Host && sGuest[peer].on && !sGuest[peer].leaves && !sGuest[peer].lost) drop_guest(peer, at);
            else if (sRole == Role::Guest && peer == sVisit.peer) {
                static const char *const why[] = {"", "You were sent home.", "The game is closed now.", "", "You are out. The host has won!", "You have won!"};
                if (why[k][0] && !(k == (uint32_t) Bye::Closed && sVisit.was_in)) end_visit(why[k]);
                else if (k != (uint32_t) Bye::Lost) sVisit.said_bye = true;    // he is gone, the game is not
            }
            continue;
        }
        const uint8_t generation = (uint8_t) r.u8();
        if (sRole == Role::Host) {
            if (kind == FROM_GUEST && sGuest[peer].on && !sGuest[peer].leaves && generation <= sGeneration) take_from_guest(peer, r, at);
            else if (kind == FROM_HOST && sGuest[peer].on && sGuest[peer].lost && sHost.moved != peer && n > 20) {
                // The line is back, and both keep a game. Whoever took over later goes back when he is alone, else the first one comes to him
                const bool alone_here = sHost.remote == 0, alone_there = d[18] & H_ALONE;
                const int8_t later = (int8_t) (generation - sGeneration);
                const bool goes = later > 0 ? !alone_there : later < 0 ? alone_here : alone_here != alone_there ? alone_here : d[20] < sHost.seat;
                if (!goes) { if (sHost.goes_to == peer) sHost.goes_to = -1; continue; }
                // Both have to see it the same way, or each would go to the other one: only when it stays like this for a moment
                if (sHost.goes_to != peer) sHost.goes_to = peer, sHost.goes_since = at;
                if (at - sHost.goes_since < 700000) continue;
                sHost.moved = peer, sHost.moved_generation = generation;           // the display does it, or asks first
                event("moved", sGuest[peer].name, sGuest[peer].old_seat);
            }
        } else if (sRole == Role::Guest && !sVisit.ended) {
            if (kind == FROM_HOST) take_from_host(peer, generation, r, at);
            else if (kind == FROM_MATE) take_from_mate(peer, r, at);
        }
    }
}
DWORD WINAPI pump(void *) {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
    HANDLE timer = CreateWaitableTimerExW(nullptr, nullptr, 2 /* high resolution */, TIMER_ALL_ACCESS);
    if (!timer) timer = CreateWaitableTimerW(nullptr, FALSE, nullptr);
    int shown = 0;
    Micros said = 0;
    while (!sStop) {
        LARGE_INTEGER t;
        t.QuadPart = -10000;                  // one millisecond
        SetWaitableTimer(timer, &t, 0, nullptr, nullptr, FALSE);
        WaitForSingleObject(timer, 20);
        const Micros now = now_us();
        std::vector<std::string> notes;
        {
            Hold hold;
            if (!sOpened) continue;
            if (sRole == Role::Off && now > sCloseAt) close_network();
            receive(now);
            if (sBookOpen && !sCut) sBook.tick(now), sList.tick(now);
            if (sRole == Role::Host) host_tick(now);
            else if (sRole == Role::Seek) seek_tick(now);
            else if (sRole == Role::Guest) guest_tick(now);
            notes.swap(sHub.notes);
        }
        if (now - said > 100000 || sShown != shown || !notes.empty()) {           // not inside the lock: it asks for it itself
            said = now, shown = sShown;
            std::vector<const char *> lines;
            for (auto &n : notes) lines.push_back(n.c_str());
            net_status_now(lines.data(), (int) lines.size());
        }
    }
    CloseHandle(timer);
    return 0;
}
DWORD WINAPI lookup(void *p) {                // names of the STUN servers and of the first places of the address book: may take seconds
    const std::string text = *(const std::string *) p;
    delete (const std::string *) p;
    const size_t colon = text.rfind(':');
    Address a;
    if (colon == std::string::npos || !Address::find(text.substr(5, colon - 5).c_str(), (uint16_t) atoi(text.c_str() + colon + 1), false, &a)) return 0;
    Hold hold;
    if (text[0] == 's') sHub.ask_outside(a);
    else sBook.know(a);
    return 0;
}
void find_name(const char *kind, const std::string &name) {
    if (HANDLE t = CreateThread(nullptr, 0, lookup, new std::string(kind + name), 0, nullptr)) CloseHandle(t);
}
void open_book() {                            // with the lock
    if (sBookOpen || !sMail.udp.open(0, true)) return;
    if (getenv("VD_MUTE") && sSpace.empty()) sSpace = "vd-test-mute", sOwnBook = true;       // a test that forgot it never reaches players
    static const char *const first[] = {"router.bittorrent.com:6881", "dht.transmissionbt.com:6881", "router.utorrent.com:6881", "dht.libtorrent.org:25401"};
    if (!sOwnBook) for (auto *f : first) find_name("book ", f);
    for (auto &s : sStun) {
        Address a;
        if (Address::parse(s.c_str(), &a)) sHub.ask_outside(a);
        else find_name("stun ", s);
    }
    if (sUpnp && !Udp::lab.port) sRouter.open(sHub.port());
    char build[12];
    snprintf(build, sizeof build, "%08x", state_program_id());
    sList.begin((sSpace.empty() ? std::string("vd1") : sSpace) + " " + build);
    sBookOpen = true;
}
void begin_thread() { if (!sThread) sStop = false, sThread = CreateThread(nullptr, 0, pump, nullptr, 0, nullptr); }
bool open_network() {                         // with the lock
    if (sOpened) return true;
    if (!sHub.open(GAME_PORT) && !sHub.open(0)) { sError = "network"; return false; }
    sHub.bad.set = sBad;
    open_book();
    if (!sBookOpen) { sHub.close(); sError = "network"; return false; }
    sOpened = true;
    begin_thread();
    return true;
}
void close_network(bool wait) {               // with the lock. wait: this program ends now, and the others should hear of it
    if (!sOpened) return;
    const Micros now = now_us();
    if (sRole == Role::Host) for (int k = 0; k < HUB_PEERS; k++) if (sGuest[k].on && sGuest[k].here) goodbye(k, Bye::Left, now);
    if (sRole == Role::Guest && !sVisit.ended && sVisit.peer >= 0) goodbye(sVisit.peer, Bye::Left, now);
    bool alone = true;
    for (auto &g : sGuest) alone &= !g.on || g.seat < 0;
    if (alone) sList.goodbye();               // else the next host goes on with the same code
    for (const Micros end = now_us() + 250000; wait && sRole == Role::Host && now_us() < end; sHub.wait(2)) if (sBookOpen) sBook.tick(now_us()), sList.tick(now_us());
    sList.end();
    sBook.close_all();
    sRouter.close();
    for (int k = 0; k < HUB_PEERS; k++) sHub.remove_player(k);
    sHub.close();
    sMail.udp.close();
    sOpened = sBookOpen = false;
    sCode.clear();
    sGone.clear();
    for (auto &g : sGuest) g = Guest();
}
void become_host(int open, bool rivals, bool partners, const std::string &code) {      // with the lock, the network is open
    open_book();
    sRole = Role::Host;
    sHost = Host();
    sHost.open = open, sHost.rivals = rivals, sHost.partners = partners;
    random_bytes(sHost.secret, 32);
    sList.host();
    sCode = is_code(code) ? code : game_code();
    sList.under_code(sCode);
    for (auto &g : sGuest) g = Guest();
}

// ---------------------------------------------------------------- the game thread
AheadInput input_of(const Rec &a) {
    AheadInput in = {};
    for (int p = 0; p < SEATS; p++) in.pad[p] = a.pad[p];
    in.touch_x = a.x[0], in.touch_y = a.y[0];
    for (int p = 1; p < SEATS; p++) in.more[p - 1].x = a.x[p], in.more[p - 1].y = a.y[p];
    return in;
}
void tell(int player, uint32_t step, uint32_t pad, uint32_t held, int x, int y, bool pen) {
    AheadStamp s = {};
    s.step = step, s.player = (uint32_t) player, s.pad = pad, s.held = held, s.touch_x = (int16_t) x, s.touch_y = (int16_t) y, s.pen = pen;
    ahead_partner(&s);
}
int64_t clamp64(int64_t v, int64_t a, int64_t b) { return v < a ? a : v > b ? b : v; }
Stamp stamp_of(const AheadStamp &s, int seat) {
    Stamp o;
    o.number = s.number, o.step = s.step, o.pad = s.pad, o.held = s.held, o.x = s.touch_x, o.y = s.touch_y, o.pen = s.pen != 0, o.player = (uint8_t) ((int) s.player - seat);
    return o;
}

void take_start() {                           // host: the game has started anew. What was before is only for those who are still catching up
    uint8_t d[VISIT_START_MOST];
    uint32_t step = 0;
    sHost.starts = visit_starts();
    sHost.brother = visit_brother();
    const int size = visit_started(d, sizeof d, &step);
    const int wrong = size > 0 ? visit_check(d, size) : 0;
    if (wrong) note("this game cannot be joined: number %d of its start is wrong", wrong);
    sHost.runs = size > 0 && !wrong && visit_on;
    if (!size || wrong) { sHost.start.clear(); return; }
    sHost.start.assign(d, d + size);
    sHost.start_step = step;
    if (sHost.rec.empty()) sHost.rec_first = step + 1, sHost.final = step;
}
// A place for so many players of one PC, beside each other. The old one first. A rival is the last player, all others come from the front
int find_seat(uint32_t used, int count, int old, bool rival) {
    const uint32_t many = (1u << count) - 1;
    if (old >= 0 && old + count <= SEATS && !(used & many << old)) return old;
    int seat = -1;
    for (int p = 0; p + count <= SEATS; p++) if (!(used & many << p) && (seat < 0 || rival)) seat = p;
    return seat;
}
void host_work(int64_t now) {                 // with the lock, before the scheduler works
    const Micros us = now_us();
    if (visit_on && visit_starts() == sHost.not_here) return;
    if (visit_starts() != sHost.starts || sHost.runs != (visit_on != 0)) take_start();
    if (!visit_on) return;
    const uint32_t due = ahead_due_step(now);
    // A long stop of this PC, for example while Windows moves its window: the game goes on from here, the others follow
    const int32_t late = (int32_t) (due - ahead_live_step());
    if (late > 12) ahead_shift_clock((int64_t) ((late - 1) * (double) sRate / 60.0));
    uint32_t gone = sHost.ghosts;
    for (auto &g : sGuest) if (g.on && g.leaves) gone |= g.mask();
    for (int k = 0; k < HUB_PEERS; k++) {
        Guest &g = sGuest[k];
        if (!g.on || g.leaves || g.lost || !g.here || g.seat >= 0 || g.phase != IS_READY || sHost.stands || (int32_t) (sHost.final - g.have) > 40) continue;
        const uint32_t used = taken_seats() | gone;
        int seat = find_seat(used, g.count, g.old_seat, g.rival);
        if (seat < 0 && g.count > 1) g.count = 1, seat = find_seat(used, 1, g.old_seat, g.rival);
        if (seat < 0) continue;
        const uint32_t mask = ((1u << g.count) - 1) << seat;
        if (ahead_set_players(sHost.mask(), sHost.remote | mask, HOST_BACK + 2)) continue;      // at the next moment
        sHost.remote |= mask;
        g.seat = seat, g.old_seat = seat;
        g.live.clear(), g.stamps.clear();
        const uint32_t bits = VISIT_HERE | (g.rival ? (uint32_t) VISIT_RIVAL : 0u) | (g.leads ? (uint32_t) VISIT_LEADS : 0u);
        for (int p = seat; p < seat + g.count; p++) {
            const uint32_t all = bits | (p - seat < 3 ? visit_who_bits_of(sHost.brother, p, g.wants[p - seat]) : 0u);
            tell(p, ahead_live_step() + 1, all, all, -1, -1, false);
        }
        g.closed = 0;
        sHost.members++;
        note("a player is in the game, place %d", seat + 1);
        sShown++;
    }
    if (gone) {
        // From the first step on that is not final they are not there any more
        for (int p = 0; p < SEATS; p++) if ((gone | sHost.mask()) >> p & 1) ahead_partner_done((uint32_t) p, due);
        const uint32_t rest = sHost.remote & ~gone;
        if (rest == sHost.remote || ahead_set_players(sHost.mask(), rest, HOST_BACK + 2) == 0) {
            sHost.remote = rest, sHost.ghosts = 0;
            for (int k = 0; k < HUB_PEERS; k++) {
                Guest &g = sGuest[k];
                if (!g.on || !g.leaves) continue;
                g.leaves = false, g.seat = -1, g.live.clear(), g.stamps.clear();
                if (g.forget) sHub.remove_player(k), g = Guest();
                sHost.members++, sShown++;
            }
        }
    }
    if (sHost.open == 0 && !sHost.remote && !sHost.ghosts) {
        bool any = false;
        for (auto &g : sGuest) any |= g.on && (g.here || g.lost);
        if (!any) { sRole = Role::Off, sCloseAt = us + 3000000, sShown++; return; }
    }
    // What the others have pressed
    const uint32_t final = ahead_final_step(), oldest = due - HOST_BACK;
    for (auto &g : sGuest) {
        if (!g.on || g.leaves || g.seat < 0) continue;
        size_t used = 0;
        for (auto &s : g.stamps) {
            if ((int32_t) (s.step - final) >= 50) break;              // his clock is far ahead: later
            used++;
            if ((int32_t) (s.step - final) <= 0) s.step = final + 1, s.pad = s.held, s.x = s.pen ? s.x : (int16_t) -1;       // too late for its step. What he holds still counts
            tell(g.seat + s.player, s.step, s.pad, s.held, s.x, s.y, s.pen != 0);
            g.live.push_back(s);
        }
        g.stamps.erase(g.stamps.begin(), g.stamps.begin() + (long) used);
        while (!g.live.empty() && (int32_t) (g.live.front().step - final) <= 0) g.live.pop_front();
        const uint32_t closed = g.stamps.empty() ? g.closed : std::min(g.closed, g.stamps[0].step - 1);
        for (int p = g.seat; p < g.seat + g.count; p++) ahead_partner_done((uint32_t) p, (int32_t) (closed - oldest) > 0 ? closed : oldest);
    }
}
void host_after(int64_t now, int did) {       // with the lock, after the scheduler has worked
    if (!visit_on || visit_starts() == sHost.not_here) return;
    const Micros us = now_us();
    bool send = false;
    AheadStamp s;
    while (ahead_next_stamp(sTaken, &s)) {
        sTaken = s.number;
        if (!(sHost.mask() >> s.player & 1)) continue;
        sHost.own_live.push_back(stamp_of(s, sHost.seat));
        send = true;
    }
    const uint32_t final = ahead_final_step(), due = ahead_due_step(now);
    if ((int32_t) (final - sHost.final) > 0) {
        for (uint32_t k = sHost.final + 1; (int32_t) (final - k) >= 0; k++) {
            AheadInput in;
            Rec a;
            if (ahead_used_input(k, &in) == 0) {
                for (int p = 0; p < SEATS; p++) a.pad[p] = in.pad[p] & ((p ? PAD : HOST_PAD) | VISIT_BITS);
                a.x[0] = in.touch_x, a.y[0] = in.touch_y;
                for (int p = 1; p < SEATS; p++) a.x[p] = in.more[p - 1].x, a.y[p] = in.more[p - 1].y;
                for (int p = 0; p < SEATS; p++) if (a.x[p] < 0) a.x[p] = a.y[p] = -1;
            }
            if (sHost.rec.empty()) sHost.rec_first = k;
            sHost.rec.push_back(a);
        }
        sHost.final = final;
        while (!sHost.own_live.empty() && (int32_t) (sHost.own_live.front().step - final) <= 0) sHost.own_live.pop_front();
        uint32_t keep = sHost.start_step + 1;
        for (auto &g : sGuest) if (g.on && g.phase != NEEDS_START && g.have) keep = std::min(keep, g.have + 1);
        while (!sHost.rec.empty() && (int32_t) (sHost.rec_first - keep) < 0) sHost.rec.pop_front(), sHost.rec_first++;
    }
    if (!sHost.stands) sHost.clock_at = us - micros(now - ahead_step_time(due));
    if (due != sHost.clock_step) sHost.clock_step = due, send = true;
    if (send) for (int k = 0; k < HUB_PEERS; k++) if (sGuest[k].here) send_to_guest(k, us);
    // A fight with a rival ends with the level
    int tries, ended;
    visit_fight(&tries, &ended);
    if (ended != sHost.fight_was) {
        sHost.fight_was = ended;
        if (ended) sHost.fight = ended;
    }
    if (sHost.fight && (state_scene() != 3 || (sHost.fight == 1 && tries == 0))) {
        for (int k = 0; k < HUB_PEERS; k++) {
            Guest &g = sGuest[k];
            if (!g.on || !g.rival || g.seat < 0 || g.leaves) continue;
            event(sHost.fight == 1 ? "won" : "lost", g.name, g.seat);
            drop_guest(k, us, true, sHost.fight == 1 ? Bye::LostFight : Bye::WonFight);
        }
        sHost.fight = 0;
    }
}

// ---- the visitor
// Game thread. Who the players of this PC would like to be goes along while the game is open: before that these bits belong to start_options
uint32_t own_bits(int player = 0) {
    const uint32_t who = visit_on && player >= 0 && player < 3 && (sRole == Role::Host || (sRole == Role::Guest && sVisit.in))
        ? visit_who_bits(visit_net_seat() + player, (sRole == Role::Guest ? sSentWants : sWants)[player]) : 0u;
    if (sRole == Role::Host) return VISIT_HERE | VISIT_LEADS | (sHost.open > 0 ? (uint32_t) VISIT_OPEN : 0u) | who;
    if (sRole == Role::Off || sRole == Role::Seek) return visit_on ? (uint32_t) VISIT_HERE | VISIT_LEADS : 0u;      // closed, and the next scene is the original again
    return sRole == Role::Guest && sVisit.in ? VISIT_HERE | (sVisit.rival ? (uint32_t) VISIT_RIVAL : 0u) | (sVisit.leads ? (uint32_t) VISIT_LEADS : 0u) | who : 0u;
}
uint32_t held_after(uint32_t step, int player) {          // his own buttons after this step
    uint32_t held = own_bits(player);
    for (auto &s : sVisit.past) if (s.player == player && (int32_t) (s.step - step) <= 0) held = s.held;
    return held;
}
double transit() { return sVisit.link.rtt / 2 / PERIOD; }
double host_clock(Micros at) {                // the step that the host plays at this moment
    double best = -1e18;
    for (int i = 0; i < std::min(sVisit.clocks, 48); i++) best = std::max(best, sVisit.clock[i]);         // the fastest packet tells the truth
    // and so its way is half of the shortest one there and back. It was half of the usual one: when a wireless line was slow for a third of a
    // second, the clock jumped ahead by that and back again, and the picture jerked although the ping was good (reports of 30 Dec)
    return best + sVisit.link.least / 2 / PERIOD + (double) at / PERIOD;
}
// The host is gone before this PC was in the game. Another one keeps it now: the code leads to him, or the list to somebody else
void look_again() {                           // with the lock, on the game's thread
    const std::string code = sVisit.code, before = sSeek.by_code ? sSeek.code : "";
    ahead_stop();
    if (state_is_open()) state_close();
    for (int k = 0; k < HUB_PEERS; k++) sHub.remove_player(k);
    sSeek.over.push_back(std::string((const char *) sVisit.host, 32));
    const bool display = sVisit.display;
    sVisit = Visit();
    sVisit.display = display;
    sSeek.tries.clear(), sSeek.since = now_us(), sSeek.last = 0, sSeek.again = true;
    sSeek.by_code = !code.empty(), sSeek.code = code;
    open_book();
    if (code.empty()) sList.look(true);
    else if (code != before) sList.find_code(code);
    sLocal = false;
    sError.clear();
    sRole = Role::Seek;
    note("looks for the game again");
    sShown++;
}
int catch_up(int64_t now) {                   // plays the record, unseen and as fast as it goes
    auto &v = sVisit;
    if (!v.begun) {
        std::vector<uint8_t> start;
        { Hold hold; start = v.start; }
        if (start.empty()) return 0;
        if (v.follows) ahead_stop(), v.follows = false;
        if (state_is_open()) state_close();
        const int joined = visit_begin(start.data(), (int) start.size());
        if (joined) {
            Hold hold;
            end_visit(joined == 2 ? "Install the same campaign version as the host before joining." :
                                   "This game could not be joined.");
            return 0;
        }
        Hold hold;
        v.newer = hw_rom && hw_rom_size >= 0x200 && !memcmp(hw_rom+0x1ac,"VDN2",4);
        v.begun = true;
        v.at = v.have = hw_frame;
        v.start_step = hw_frame;
        v.starts = visit_starts();
        v.rec.clear();
        v.rec_first = v.at + 1;
        v.phase = CATCHES_UP;
        for (auto &l : v.live) l.clear();
        for (auto &x : v.sums) x = {};
        send_to_host(now_us());
        return AHEAD_DID_RUN;
    }
    const int draw = hw_no_draw;
    hw_no_draw = 1;
    int did = 0;
    while (counts_now() - now < sRate / 80) {
        Rec a;
        uint32_t left;
        {
            Hold hold;
            left = v.have - v.at;
            if (!left) break;
            a = v.rec[v.at + 1 - v.rec_first];
        }
        hw_hidden = left > 6;
        if (core_wants_restart()) core_restart();
        const AheadInput in = input_of(a);
        sConfig.run(v.at + 1, &in);
        v.at++;
        static int16_t sound[1024][2];        // nobody hears it
        for (int n = snd_ready(); n > 0; n -= 1024) snd_mix(sound[0], n < 1024 ? n : 1024);
        visit_net_after(v.at);
        did = AHEAD_DID_RUN;
    }
    hw_hidden = 0;
    hw_no_draw = draw;
    Hold hold;
    if (v.have != v.at || !v.display || v.gone || v.clocks < 5 || host_clock(now_us()) - v.at > 45) return did;
    if (core_wants_restart()) core_restart();
    AheadConfig c = sConfig;
    c.local = 0, c.remote = 15, c.back = GUEST_BACK, c.delay = 0, c.final = nullptr;
    if (ahead_start(&c, now)) { end_visit("This game could not be joined."); return did; }
    v.follows = true;
    v.fed = v.at;
    v.phase = IS_READY;
    sLocal = false;
    memset(v.applied, 0, sizeof v.applied);
    if (!v.rec.empty()) for (int p = 0; p < SEATS; p++) tell(p, v.at + 1, v.rec.back().pad[p], v.rec.back().pad[p], -1, -1, false);
    AheadStamp s;
    while (ahead_next_stamp(sTaken, &s)) sTaken = s.number;        // from before: they belong to nothing
    v.mine.clear(), v.past.clear();
    send_to_host(now_us());
    sShown++;
    return AHEAD_DID_RUN;
}
// The host is gone and the others agree: this PC goes on as the host, from the end of the record
void take_over() {                            // with the lock
    auto &v = sVisit;
    const Visit was = v;
    const uint32_t final = v.have;
    std::vector<Mate> mates;
    const Micros us = now_us();
    for (auto &m : was.mates) if (m.peer >= 0 && m.seat >= 0 && m.lost && m.heard && us - m.heard < 1500000) mates.push_back(m);
    if (was.peer >= 0 && was.said_bye) sHub.remove_player(was.peer);
    become_host(was.open, was.rivals, was.partners, was.code);
    sGeneration++;
    auto &h = sHost;
    h.seat = was.seat, h.count = was.count;
    h.rec = was.rec, h.rec_first = was.rec_first, h.final = h.base = final;
    h.starts = -1;
    h.next_id = (uint8_t) (was.id + 1);
    uint32_t stays = 0;
    for (auto &m : mates) {
        Guest &g = sGuest[m.peer];
        g.on = g.here = true;
        g.id = m.id, h.next_id = std::max(h.next_id, (uint8_t) (m.id + 1));
        memcpy(g.pass, m.pass, 16);
        g.name = m.name, g.rival = m.rival, g.leads = m.leads, g.seat = g.old_seat = m.seat, g.count = m.count;
        g.phase = IS_READY, g.have = m.have, g.link.heard = us;
        stays |= g.mask();
    }
    // Those whose line is cut may come back, the old host, too: they hear from now on that the game goes on here
    auto wait_for = [&](int peer, const Mate *m) {
        if (peer < 0 || sGuest[peer].on || !sHub.is_on(peer)) return;
        Guest &g = sGuest[peer];
        g.on = g.lost = true, g.since = us, g.id = h.next_id++;
        if (m) memcpy(g.pass, m->pass, 16), g.name = m->name, g.rival = m->rival, g.leads = m->leads, g.old_seat = m->seat, g.count = m->count;
        else g.leads = was.partners, g.old_seat = was.host_seat, g.name = was.host_seat >= 0 && !was.names[was.host_seat].empty() ? was.names[was.host_seat] : std::string("Player");
    };
    for (auto &m : was.mates) wait_for(m.peer, &m);
    if (!was.said_bye) wait_for(was.peer, nullptr);
    h.remote = 15 & ~h.mask();
    h.ghosts = h.remote & ~stays;
    if (!h.ghosts) h.ghosts = 0x80;                                  // also then the scheduler has to be told anew
    h.clock_step = ahead_due_step(counts_now()), h.clock_at = us;
    for (auto &s : was.past) if ((int32_t) (s.step - final) > 0) h.own_live.push_back(s);
    sKeepsFile = false;
    event("mine", "", was.host_seat);
    sLocal = false;
    v = Visit();
}
int follow(int64_t now) {
    auto &v = sVisit;
    const Micros us = now_us();
    {
        Hold hold;
        const uint32_t final = ahead_final_step();
        if ((int32_t) (v.have - final) > FAR_BEHIND && !v.gone) {       // the line was gone for a while: fast and unseen to where the others are
            ahead_stop();
            state_close();
            v.at = final, v.follows = false, v.phase = CATCHES_UP, sLocal = false;
            sShown++;
            return AHEAD_DID_RUN;
        }
        if (!sLocal) sLocal = ahead_set_players(v.in ? v.mask() : 0, 15, GUEST_BACK) == 0;
        // The record
        for (; v.fed != v.have && (int32_t) (v.fed + 1 - final) < 50; v.fed++) {
            const uint32_t k = v.fed + 1;
            if ((int32_t) (k - v.rec_first) < 0) continue;
            const Rec &a = v.rec[k - v.rec_first];
            for (int p = 0; p < SEATS; p++) {
                uint32_t held = a.pad[p];
                bool pen = a.x[p] >= 0;
                if (v.in && v.mask() >> p & 1) held = held_after(k, p - v.seat);
                else for (auto &s : v.live[p]) if (s.step == k) held = s.held, pen = s.pen;
                tell(p, k, a.pad[p], held, a.x[p], a.y[p], pen);
                ahead_partner_done((uint32_t) p, k);
            }
        }
        for (int p = 0; p < SEATS; p++) {
            for (auto &s : v.live[p])
                if ((int32_t) (s.number - v.applied[p]) > 0 && (int32_t) (s.step - v.fed) > 0 && (int32_t) (s.step - final) < 55) tell(p, s.step, s.pad, s.held, s.x, s.y, s.pen != 0), v.applied[p] = s.number;
            auto &l = v.live[p];
            while (!l.empty() && (int32_t) (l.front().step - v.fed) < 0) l.erase(l.begin());
        }
        const uint32_t next = ahead_due_step(now) + 1;
        if (v.take_over && v.fed == v.have && final == v.have) { take_over(); return AHEAD_DID_RUN; }
        // The clock of the host, and so far ahead of it that what is pressed here arrives in time
        if (!v.stands && !v.gone && v.clocks > 0) {
            const double lead = std::min(std::max(transit() + 2.0 - HOST_BACK, 0.0), 6.0);
            const double due_us = ((double) next - lead - (host_clock(us) - (double) us / PERIOD)) * PERIOD;
            const int64_t off = counts((Micros) due_us) - ahead_step_time(next);
            const int64_t most = llabs(off) > sRate / 50 ? sRate / 1200 : sRate / 6000;      // of a step: 1 %, and 5 % when it is far away. Nobody sees either
            if (llabs(off) > sRate / 6) ahead_shift_clock(off);
            else if (next != v.closed + 1) ahead_shift_clock(clamp64(off / 16, -most, most));
        }
        v.closed = next - 1;
    }
    const int did = ahead_work(now);
    Hold hold;
    AheadStamp s;
    bool send = false;
    while (ahead_next_stamp(sTaken, &s)) {
        sTaken = s.number;
        if (!v.in || !(v.mask() >> s.player & 1)) continue;
        Stamp o = stamp_of(s, v.seat);
        o.number = ++v.number;
        v.mine.push_back(o);
        v.past.push_back(o);
        if (v.past.size() > 400) v.past.pop_front();
        if (v.mine.size() > 2000) v.mine.pop_front();
        send = true;
    }
    const uint32_t closed = ahead_due_step(now);
    if (closed != v.closed || us - v.last_send > PERIOD) send = true;
    v.closed = closed;
    if (send) v.last_send = us, send_to_host(us);
    if (did & AHEAD_NEW_FINAL) {
        const uint32_t final = ahead_final_step();
        v.at = final;
        if (visit_starts() != v.starts) {     // a new part of the game: whoever keeps the game after the host needs it from here on
            uint8_t d[VISIT_START_MOST];
            uint32_t step;
            v.starts = visit_starts();
            if (visit_started(d, sizeof d, &step)) v.start_step = step;
        }
        while (!v.rec.empty() && (int32_t) (v.rec_first - v.start_step) <= 0 && v.rec_first + 600 < final) v.rec.pop_front(), v.rec_first++;
        for (auto &x : v.sums) {
            if (!x.step || (int32_t) (final - x.step) < 0) continue;
            if (sSumStep[x.step % SUMS] == x.step && sSum[x.step % SUMS] != x.sum) {
                note("the game is different after step %u (%08x here, %08x there)", x.step, sSum[x.step % SUMS], x.sum);
                if (++v.again > 3) { end_visit("The games on the two PCs became different."); return did; }
                v.phase = NEEDS_START, v.start.clear(), v.start_step = 0, v.begun = false, sLocal = false;      // from the last start again. The host does not notice
                return did;
            }
            x.step = 0;
        }
    }
    return did;
}
}  // namespace

namespace net {
bool who_of_room(const std::string &settings, int out[MAX_PLAYERS][3]) {
    for (int p = 0; p < MAX_PLAYERS; p++) for (int i = 0; i < 3; i++) out[p][i] = -1;
    size_t at = settings.find("\"who\":[");
    if (at == std::string::npos) return false;
    at += 7;
    bool any = false;
    for (int p = 0, i = 0, deep = 0; at < settings.size(); at++) {
        const char c = settings[at];
        if (c == '[') { deep++; i = 0; }
        else if (c == ']') { if (--deep < 0) break; if (deep == 0) p++; }
        else if (c >= '0' && c <= '3' && deep == 1 && p < MAX_PLAYERS && i < 3) out[p][i++] = c - '0', any = true;
        else if (c != ',' && c != ' ' && c != '-' && !(c >= '0' && c <= '9') && c != '.') break;
    }
    return any;
}

void visit_from_room(Hub &hub, int own_place, const RoomPlayer player[MAX_PLAYERS], const std::string &settings, const std::vector<uint8_t> &word) {
    LARGE_INTEGER f;
    QueryPerformanceFrequency(&f);
    Hold hold;
    sRate = f.QuadPart;
    int who[MAX_PLAYERS][3];
    const bool chosen = who_of_room(settings, who);
    const std::string code = sCode;          // "use_code"
    close_network();
    sHub.swap(hub);
    sHub.bad.set = sBad.delay_ms > 0 || sBad.loss > 0 ? sBad : sHub.bad.set;
    sOpened = true;
    sGeneration = 0;
    sEvents.clear();
    for (auto &n : sSeen) n.clear();
    const Micros now = now_us();
    sPlayers = (uint8_t) std::max(player[own_place].seats, 1);
    if (own_place == 0) {
        sKeepsFile = true;
        become_host(1, false, true, code);
        sHost.count = sPlayers;
        if (chosen) for (int i = 0; i < 3; i++) sWants[i] = who[0][i];       // the room has decided who everybody is: he asks for it beside his buttons
        int seat = sHost.count;
        for (int k = 1; k < MAX_PLAYERS; k++) {
            if (!player[k].here || player[k].seats < 1) continue;
            Guest &g = sGuest[k];
            g.on = g.leads = true;
            g.id = (uint8_t) k, g.name = clean_name(player[k].name).empty() ? "Player" : clean_name(player[k].name), g.count = player[k].seats, g.since = now;
            for (int i = 0; i < 3; i++) g.wants[i] = chosen ? who[k][i] : -1;
            g.old_seat = seat;
            seat += g.count;
        }
        sHost.next_id = MAX_PLAYERS;
        sSettings = settings, sPrepare = true;
        sWord = word;
    } else {
        sKeepsFile = false;
        const bool display = sVisit.display;
        sVisit = Visit();
        sVisit.display = display;
        sVisit.peer = 0, sVisit.link.heard = now, sVisit.partners = true, sVisit.code = code;
        for (int k = 1; k < MAX_PLAYERS; k++)
            if (k != own_place && player[k].here) { Mate m; m.id = (uint8_t) k, m.peer = k, m.name = player[k].name, m.leads = true; sVisit.mates.push_back(m); }
        sVisit.id = (uint8_t) own_place;
        for (int i = 0; i < 3; i++) sSentWants[i] = chosen ? who[own_place][i] : -1;
        sRole = Role::Guest;
        sLocal = false;
    }
    begin_thread();
    sShown++;
}

std::string visit_status() {
    Hold hold;
    static const char *const roles[] = {"off", "host", "seek", "guest"};
    std::string o = "{\"role\":\"" + std::string(roles[(int) sRole]) + "\"";
    auto add = [&](const char *format, ...) {
        char t[300];
        va_list v;
        va_start(v, format);
        vsnprintf(t, sizeof t, format, v);
        va_end(v);
        o += t;
    };
    auto text = [&](const std::string &s) {
        std::string t = "\"";
        for (const char c : s) { if (c == '"' || c == '\\') t += '\\', t += c; else if ((uint8_t) c < 32) t += ' '; else t += c; }
        return t + "\"";
    };
    o += ",\"error\":" + text(sError) + ",\"message\":" + text(sMessage);
    add(",\"blocked\":%s", sBookOpen && sBook.blocked(now_us()) ? "true" : "false");
    if (sRole == Role::Host) {
        int coming = 0, lost = 0;
        for (auto &g : sGuest) coming += g.on && !g.lost && g.seat < 0, lost += g.on && g.lost;
        add(",\"open\":%d,\"rivals\":%s,\"partners\":%s,\"runs\":%s,\"listed\":%s,\"code\":\"%s\",\"code_known\":%s,\"coming\":%d,\"lost\":%d,\"free\":%d,\"seat\":%d,\"count\":%d,\"keeps_file\":%s,\"moved\":%s,\"visitors\":[", sHost.open, sHost.rivals ? "true" : "false",
            sHost.partners ? "true" : "false", sHost.runs ? "true" : "false", sList.on_list() ? "true" : "false", sCode.c_str(), sList.code_known() ? "true" : "false", coming, lost, free_seats(), sHost.seat, sHost.count, sKeepsFile ? "true" : "false", sHost.moved >= 0 ? "true" : "false");
        bool first = true;
        for (auto &g : sGuest) {
            if (!g.on || g.seat < 0 || g.leaves) continue;
            add("%s{\"seat\":%d,\"count\":%d,\"rival\":%s,\"ping\":%.0f,\"who\":\"%s\",\"name\":", first ? "" : ",", g.seat, g.count, g.rival ? "true" : "false", g.link.rtt / 1000, who_text(g.who).c_str());
            o += text(g.name) + "}";
            first = false;
        }
        o += "]";
    }
    if (sRole == Role::Seek) {
        uint8_t k[32];
        add(",\"found\":%d,\"asked\":%d,\"failed\":%d,\"looked\":%s,\"code_found\":%s", sSeek.seen, (int) sSeek.tries.size(), (int) sSeek.over.size(), sList.looked() ? "true" : "false", sList.code_game(k) ? "true" : "false");
    }
    if (sRole == Role::Guest) {
        const auto &v = sVisit;
        if (v.begun) add(",\"newer\":%s", v.newer ? "true" : "false");
        const char *state = v.ended ? "ended" : v.gone ? "again" : v.follows && v.in ? "playing" : v.follows ? "waiting" : v.too_long ? "too_long" : v.was_in ? "again" : "catching_up";
        add(",\"state\":\"%s\",\"was_in\":%s,\"seat\":%d,\"count\":%d,\"rival\":%s,\"leads\":%s,\"stands\":%s,\"ping\":%.0f,\"behind\":%d,\"again\":%d,\"deluxe\":%s,\"code\":\"%s\"", state, v.was_in ? "true" : "false", v.in ? v.seat : -1, v.count,
            v.rival ? "true" : "false", v.leads ? "true" : "false", v.stands ? "true" : "false", v.link.rtt / 1000, (int) (v.start_step ? v.have - v.at : 0), v.again, v.start_step && deluxe_on ? "true" : "false", v.code.c_str());
    }
    if (sRole == Role::Guest || sRole == Role::Host) {
        o += ",\"names\":[";
        for (int p = 0; p < SEATS; p++) o += (p ? "," : "") + text(sSeen[p]);
        o += "]";
    }
    o += ",\"events\":[";
    for (size_t i = 0; i < sEvents.size(); i++) add("%s{\"n\":%d,\"what\":\"%s\",\"seat\":%d,\"name\":", i ? "," : "", sEvents[i].number, sEvents[i].what.c_str(), sEvents[i].seat), o += text(sEvents[i].name) + "}";
    o += "]";
    static const bool talks = getenv("VISIT_LOG") != nullptr;
    if (talks) {
        o += ",\"book\":" + text(sBook.report()) + ",\"talk\":\"";
        add("gen %d start %u final %u rec %u+%u remote %x ghosts %x", sGeneration, sHost.start_step, sHost.final, sHost.rec_first, (unsigned) sHost.rec.size(), sHost.remote, sHost.ghosts);
        for (auto &g : sGuest) if (g.on) add(" | guest %d phase %d start %u have %u next %u stamps %u closed %u seat %d here %d lost %d", g.id, g.phase, g.start, g.have, g.next, g.stamp_in, g.closed, g.seat, g.here, g.lost);
        add(" | visit id %d phase %d start %u at %u have %u fed %u rec %u+%u begun %d follows %d clocks %d gone %d mates", sVisit.id, sVisit.phase, sVisit.start_step, sVisit.at, sVisit.have, sVisit.fed, sVisit.rec_first, (unsigned) sVisit.rec.size(), sVisit.begun,
            sVisit.follows, sVisit.clocks, sVisit.gone != 0);
        for (auto &m : sVisit.mates) add(" %d(peer %d up %d lost %d have %u)", m.id, m.peer, m.peer >= 0 && sHub.up(m.peer), m.lost, m.have);
        o += "\"";
    }
    if (!sBlockedFrom.empty()) {
        o += ",\"blocked_from\":\"";
        for (auto &a : sBlockedFrom) o += a.text() + " ";
        o += "\"";
    }
    if (sBookOpen) {                          // for the next start
        o += ",\"known\":\"";
        const auto k = sBook.known();
        for (size_t i = k.size() > 30 ? k.size() - 30 : 0; i < k.size(); i++) o += k[i].text() + " ";
        o += "\"";
    }
    return o + "}";
}
}  // namespace net

extern "C" {
int visit_net_command(const char *line) {
    const std::string all(line), word = all.substr(0, all.find(' ')), rest = all.size() > word.size() ? all.substr(word.size() + 1) : "";
    LARGE_INTEGER f;
    QueryPerformanceFrequency(&f);
    Hold hold;
    sRate = f.QuadPart;
    const Micros now = now_us();
    auto hex = [](const std::string &t, uint8_t *out, size_t n) { for (size_t i = 0; i < n; i++) out[i] = i * 2 + 1 < t.size() ? (uint8_t) strtoul(t.substr(i * 2, 2).c_str(), nullptr, 16) : 0; };
    if (word == "name") sName = clean_name(rest).empty() ? "Player" : clean_name(rest);
    else if (word == "who") hex(rest, sSecret, 16);
    else if (word == "blocked_from") {
        sBlockedFrom.clear();
        for (size_t at = 0; at < rest.size();) {
            const size_t end = std::min(rest.find(' ', at), rest.size());
            Address a;
            if (Address::parse(rest.substr(at, end - at).c_str(), &a) && sBlockedFrom.size() < 100) sBlockedFrom.push_back(a);
            at = end + 1;
        }
    }
    else if (word == "rom") {                       // the second number: what decides how the game goes. Only the progress is sent here, so texts and pictures may be others
        const size_t at = rest.find(' ');
        sRom = (uint32_t) strtoul(rest.substr(at == std::string::npos ? 0 : at + 1, 8).c_str(), nullptr, 16);
    }
    else if (word == "space") sSpace = rest.substr(0, 60);
    else if (word == "stun") { if (std::find(sStun.begin(), sStun.end(), rest) == sStun.end()) sStun.push_back(rest); }
    else if (word == "book") {
        Address a;
        if (Address::parse(rest.c_str(), &a)) sBook.any_address = true, sBook.know(a), sOwnBook = true;
    }
    else if (word == "upnp") sUpnp = rest == "1";
    else if (word == "cut") sCut = rest == "1";
    else if (word == "simulate") {
        sscanf(rest.c_str(), "%lf %lf %lf", &sBad.delay_ms, &sBad.jitter_ms, &sBad.loss);
        sHub.bad.set = sBad;
    } else if (word == "know") {
        for (size_t at = 0; at < rest.size();) {
            const size_t end = std::min(rest.find(' ', at), rest.size());
            Address a;
            if (Address::parse(rest.substr(at, end - at).c_str(), &a)) sBook.know(a);
            at = end + 1;
        }
    } else if (word == "blocked") {
        sBlocked.clear();
        for (size_t at = 0; at + 32 <= rest.size(); at += 33) sBlocked.push_back(rest.substr(at, 32));
    } else if (word == "use_code") { if (sRole == Role::Off) sCode = is_code(rest) ? rest : ""; }
    else if (word == "wants") {             // who the players of this PC would like to be: up to three numbers
        int w[3] = {-1, -1, -1};
        sscanf(rest.c_str(), "%d %d %d", &w[0], &w[1], &w[2]);
        for (int i = 0; i < 3; i++) sWants[i] = std::min(std::max(w[i], -1), 3);
    }
    else if (word == "open") {
        int who = 0, rivals = 0, partners = 0;
        sscanf(rest.c_str(), "%d %d %d", &who, &rivals, &partners);
        sError.clear();
        if (who <= 0 && sRole != Role::Host) return 0;
        if (sRole == Role::Seek || sRole == Role::Guest) return 1;
        if (who > 0 && sRole == Role::Off) {
            close_network();
            if (!open_network()) return 1;
            sGeneration = 0, sKeepsFile = true;
            sEvents.clear();
            for (auto &n : sSeen) n.clear();
            // Closed and opened again in the same level: the game still has its four places. Who plays at this PC is known from before, else all
            // four would count as his and nobody could ever come in
            const bool again = visit_on != 0;
            const auto seat = sHost.seat, count = sHost.count;
            become_host(who, rivals != 0, partners != 0, "");
            sHost.count = coop_campaign() ? coop_players : 1;
            if (again) sHost.seat = seat, sHost.count = count, sHost.not_here = visit_starts();
        }
        sHost.open = who, sHost.rivals = rivals != 0;
        sHost.members++;
        if (who > 0 && sCode.empty()) sCode = game_code(), sList.under_code(sCode);
        if (!sHost.rivals) for (int k = 0; k < HUB_PEERS; k++) if (sGuest[k].on && sGuest[k].rival) drop_guest(k, now, true, Bye::Removed);
        if (who <= 0) {                       // nobody new. Who plays along stays until he leaves or is sent home, and he can come back
            bool any = sHost.remote != 0;
            for (int k = 0; k < HUB_PEERS; k++) {
                if (!sGuest[k].on) continue;
                if (sGuest[k].seat >= 0 || sGuest[k].lost) any = true;
                else drop_guest(k, now, true, Bye::Removed);
            }
            sList.listed(false);
            if (!any) sCode.clear(), sList.under_code(""), sRole = Role::Off, sCloseAt = now + 3000000;
        }
    } else if (word == "remove" || word == "block") {
        const int seat = atoi(rest.c_str());
        for (int k = 0; k < HUB_PEERS; k++)
            if (sGuest[k].on && seat >= 0 && sGuest[k].mask() >> seat & 1) {
                if (word == "block") {
                    if (is_somebody(sGuest[k].who)) sBlocked.push_back(who_text(sGuest[k].who));
                    const auto from = sHub.addresses(k);
                    if (!from.empty()) sBlockedFrom.push_back(from[0]);
                }
                drop_guest(k, now, true, Bye::Removed);
            }
    } else if (word == "seek" || word == "code") {
        if (sRole == Role::Host || !hw_rom) return 1;
        close_network();
        sError.clear(), sMessage.clear(), sEvents.clear();
        if (word == "code" && !is_code(rest.substr(0, 6))) { sError = "code"; return 1; }
        if (!open_network()) return 1;
        sSeek = Seek();
        sSeek.since = now;
        sPlayers = 1;
        memcpy(sSentWants, sWants, sizeof sSentWants);
        sRole = Role::Seek;
        if (word == "code") {
            sSeek.by_code = true, sSeek.code = rest.substr(0, 6);
            if (rest.size() > 7) sPlayers = (uint8_t) std::min(std::max(atoi(rest.c_str() + 7), 1), (int) HERE_MOST);
            sList.find_code(sSeek.code);
        } else sSeek.wish = atoi(rest.c_str()), sList.look(true);
    } else if (word == "display") sVisit.display = rest != "0";
    else if (word == "back") {                // to the others, who have gone on while our line was cut
        const int peer = sHost.moved;
        if (sRole != Role::Host || peer < 0) return 1;
        const bool partners = sHost.partners;
        const std::string code = sCode;
        sGeneration = sHost.moved_generation;
        for (int k = 0; k < HUB_PEERS; k++) if (k != peer) sHub.remove_player(k);
        for (auto &g : sGuest) g = Guest();
        sList.end();
        sBook.close_all();
        sMail.udp.close();
        sBookOpen = false;
        sVisit = Visit();
        sVisit.peer = peer, sVisit.link.heard = now, sVisit.partners = partners, sVisit.code = code;
        sLocal = false, sKeepsFile = false;
        for (auto &n : sSeen) n.clear();
        sRole = Role::Guest;
        sHost = Host();
        ahead_stop();
        sShown++;
    }
    else if (word == "alone") { if (sRole == Role::Guest) sVisit.alone = true; }
    else if (word == "leave") {
        close_network(true);
        sRole = Role::Off, sPrepare = false;
    } else return 2;
    return 0;
}
void visit_net_close(void) {
    visit_net_command("leave");
    if (HANDLE t = sThread) {
        sStop = true;
        sThread = nullptr;
        WaitForSingleObject(t, 1000);
        CloseHandle(t);
    }
}

bool visit_net_on(void) { return sRole == Role::Guest || sRole == Role::Host || visit_on; }
bool visit_net_starts_itself(void) { return sRole == Role::Guest || sPrepare; }
bool visit_net_listens(void) { return sRole == Role::Seek ? false : sRole == Role::Guest ? sVisit.begun && sVisit.follows && !sVisit.ended : !sPrepare; }
bool visit_net_remote(void) { return sRole == Role::Guest || (sRole == Role::Host && (sHost.remote != 0 || sPrepare)); }
int visit_net_keeps_file(void) { return sKeepsFile; }
uint32_t visit_net_bits(int player) {
    Hold hold;
    const uint32_t bits = own_bits(player);
    return player == 0 || sRole == Role::Off ? bits : player < visit_net_seats() ? bits & ~(uint32_t) VISIT_OPEN : 0u;
}
int visit_net_seat(void) { return sRole == Role::Guest ? sVisit.in ? sVisit.seat : 1 : sHost.seat; }
int visit_net_seats(void) { return sRole == Role::Guest ? sVisit.count : sHost.count; }
uint32_t visit_net_confirmed(int player) {
    Hold hold;
    const uint32_t due = ahead_due_step(counts_now());
    if (sRole == Role::Guest) return sVisit.in && sVisit.mask() >> player & 1 ? due : sVisit.fed;
    for (auto &g : sGuest) if (g.on && g.mask() >> player & 1) return g.closed;
    return due;
}
void visit_net_config(const AheadConfig *config) { sConfig = *config; }
void visit_net_event(void *event) { sWake = event; }
void visit_net_stands(int on) {
    Hold hold;
    if (sHost.stands == (on != 0)) return;
    sHost.stands = on != 0;
    sHost.clock_at = now_us();
}
void visit_net_after(uint32_t step) {
    if (sRole == Role::Off || sRole == Role::Seek) return;
    sSum[step % SUMS] = state_checksum(), sSumStep[step % SUMS] = step;
}

static uint32_t sPads[SEATS], sToldBits;
void visit_net_held(int player, uint32_t pad) { if (player >= 0 && player < SEATS) sPads[player] = pad; }
// A controller that nobody touches says nothing new, but that the game is open now has to reach the next step
static void tell_bits(int64_t now) {
    const uint32_t bits = own_bits();
    if (bits == sToldBits || sRole == Role::Seek) return;
    sToldBits = bits;
    for (int i = 0; i < visit_net_seats(); i++) ahead_stamp((uint32_t) (visit_net_seat() + i), sPads[i] | visit_net_bits(i), -1, -1, now);
}

int visit_net_work(int64_t now) {
    if (sPrepare) {                           // a room: the host's game begins on the map of his file, and his friends join as soon as they have it
        std::string settings;
        { Hold hold; settings = sSettings; }
        ahead_stop();
        if (state_is_open()) state_close();
        const bool good = visit_net_prepare && visit_net_prepare(settings.c_str()) == 0;
        Hold hold;
        AheadConfig c = sConfig;
        c.local = sHost.mask(), c.remote = 0, c.back = 0, c.delay = 0;
        sPrepare = false;
        if (!good || ahead_start(&c, counts_now())) { sError = "start"; return 0; }
        AheadStamp s;
        while (ahead_next_stamp(sTaken, &s)) sTaken = s.number;
        const uint32_t bits = own_bits();
        for (int p = 0; p < sHost.count; p++) ahead_stamp((uint32_t) (sHost.seat + p), p ? own_bits(p) & ~(uint32_t) VISIT_OPEN : bits, -1, -1, counts_now());
        return AHEAD_DID_RUN;
    }
    if (sRole == Role::Guest) {
        if (sVisit.ended) return 0;
        if (sVisit.looks_again) { Hold hold; look_again(); return AHEAD_DID_RUN; }
        if (sVisit.begun && sVisit.follows) return follow(now);
        return catch_up(now);
    }
    if (sRole == Role::Host) { Hold hold; host_work(now); }
    tell_bits(now);
    const int did = ahead_work(now);
    if (sRole == Role::Host) { Hold hold; host_after(now, did); }
    return did;
}
}
