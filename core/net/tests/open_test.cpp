// Tests of the list of open games (openlist.h) with a made-up address book and made-up time. open_test [PART OF A NAME]
#include <stdio.h>
#include <functional>
#include <memory>
#include <set>
#include "../openlist.h"
#include "../secure.h"
#include "fake_book.h"

using namespace net;

static int sChecks, sFailed;
static const char *sName;
#define CHECK(x) do { sChecks++; if (!(x)) { sFailed++; printf("  FAILED %s: %s (line %d)\n", sName, #x, __LINE__); } } while (0)

static int64_t sWall;
static int64_t wall() { return sWall; }

struct Pc {
    Book book;
    OpenList list;
    int64_t wrong = 0;              // its clock, milliseconds beside the right time
    bool off = false;
    explicit Pc(FakeBook &b) : book(b.add()), list(book) {
        for (int i = 0; i < 3; i++) book.know(b.node[(size_t) i].at);
        list.work_bits = 6;
    }
};
struct World {
    FakeBook book;
    std::deque<Pc> pc;
    int64_t begin = 1800000000000ll + 600000;
    explicit World(int nodes = 80) : book(nodes) {}
    Pc &add() { pc.emplace_back(book); return pc.back(); }
    double seconds() const { return (double) book.now / 1e6; }
    void run(double s, const std::function<bool()> &until = nullptr) {
        for (const Micros end = book.now + (Micros) (s * 1e6); book.now < end;) {
            book.step(book.now + 5000);
            for (auto &p : pc) {
                if (p.off) continue;
                sWall = begin + book.now / 1000 + p.wrong;
                p.book.tick(book.now);
                p.list.tick(book.now);
            }
            sWall = begin + book.now / 1000;
            if (until && until()) return;
        }
    }
};
static OpenGame offer(int free = 3, bool rivals = false) { OpenGame g; g.free = free, g.guests = true, g.rivals = rivals; return g; }
static Pc &host(World &w, const char *space, const OpenGame &g = offer()) {
    Pc &p = w.add();
    p.list.begin(space);
    p.list.host();
    p.list.set(g);
    p.list.listed(true);
    return p;
}
static Pc &seeker(World &w, const char *space) {
    Pc &p = w.add();
    p.list.begin(space);
    p.list.look(true);
    return p;
}
static bool sees(const World &w, const Pc &who, const Pc &what) {
    for (auto &g : who.list.games(w.book.now)) if (!memcmp(g.key, what.list.key(), 32)) return true;
    return false;
}
static Letter letter(const char *name) {
    Letter l;
    random_bytes(l.who, 16);
    l.name = name, l.build = 0x1234, l.rom = 7, l.card = "VDabcdefgh0123456789";
    return l;
}

static std::vector<uint8_t> hex(const char *s) {
    std::vector<uint8_t> out;
    for (; *s; s += 2) { unsigned v; sscanf(s, "%2x", &v); out.push_back((uint8_t) v); }
    return out;
}
static void test_signatures() {
    uint8_t h[64];
    sha1(h, (const uint8_t *) "abc", 3);
    CHECK(!memcmp(h, hex("a9993e364706816aba3e25717850c26c9cd0d89d").data(), 20));
    sha512(h, (const uint8_t *) "abc", 3);
    CHECK(!memcmp(h, hex("ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f").data(), 64));
    // Every length from 0 to 399, against another program (Python's hashlib): the hash of all the hashes
    std::vector<uint8_t> all1, all512;
    for (int n = 0; n < 400; n++) {
        std::vector<uint8_t> m((size_t) n);
        for (int i = 0; i < n; i++) m[(size_t) i] = (uint8_t) (i * 7 + n);
        sha1(h, m.data(), m.size()), all1.insert(all1.end(), h, h + 20);
        sha512(h, m.data(), m.size()), all512.insert(all512.end(), h, h + 64);
    }
    sha1(h, all1.data(), all1.size());
    CHECK(!memcmp(h, hex("45effe12c48cb3702970faf8fca90054420d5c20").data(), 20));
    sha512(h, all512.data(), all512.size());
    CHECK(!memcmp(h, hex("8165ec30b61f5f58b609cd1eee477f5e992f9a95b04b9d7fdb42b2d8c5f41e3100c47aeae65c6ce2a2a60d3299bc5a929a325b0a738845aafe84b8f292e5f08b").data(), 64));
    // RFC 8032, 7.1, tests 1 and 3
    const auto seed = hex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60"), key = hex("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a");
    uint8_t k[32], s[64];
    sign_key(k, seed.data());
    CHECK(!memcmp(k, key.data(), 32));
    sign(s, seed.data(), nullptr, 0);
    CHECK(!memcmp(s, hex("e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b").data(), 64));
    CHECK(sign_check(s, k, nullptr, 0));
    CHECK(!sign_check(s, k, (const uint8_t *) "x", 1));
    const auto seed3 = hex("c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7");
    const uint8_t two[2] = {0xaf, 0x82};
    sign(s, seed3.data(), two, 2);
    CHECK(!memcmp(s, hex("6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a").data(), 64));
    // BEP 44, tests 1 and 2: the same signature and the same place as every other program of the book
    const auto bk = hex("77ff84905a91936367c01360803104f92432fcd904a43511876df5cdf3e7e548");
    uint8_t t[20];
    sha1(t, bk.data(), 32);
    CHECK(!memcmp(t, hex("4a533d47ec9c7d95b1ad75f576cffc641853b750").data(), 20));
    const char *m = "3:seqi1e1:v12:Hello World!";
    CHECK(sign_check(hex("305ac8aeb6c9c151fa120f120ea2cfb923564e11552d06a5d856091e5e853cff1260d3f39e4999684aa92eb73ffd136e6f4f3ecbfda0ce53a1608ecd7ae21f01").data(), bk.data(), (const uint8_t *) m, strlen(m)));
    m = "4:salt6:foobar3:seqi1e1:v12:Hello World!";
    CHECK(sign_check(hex("6834284b6b24c3204eb2fea824d82f88883a3d95e8b4a21b8c0ded553d17d17ddf9a8a7104b1258f30bed3787e6cb896fca78c58f8e03b5f18f14951a87d9a08").data(), bk.data(), (const uint8_t *) m, strlen(m)));
}
static void test_names() {
    CHECK(clean_name("Mario") == "Mario");
    CHECK(clean_name("\x7f" "abcdef" "Jay\n") == "\x7f" "abcdef" "Jay" && plain_name("\x7f" "abcdef" "Jay\n") == "Jay");        // the colours of his clothes
    CHECK(clean_name("\x7f" "abcdef") == "\x7f" "abcdef" "Player" && clean_name("\x7f" "abcxyz") == "abcxyz");
    CHECK(clean_name("\x7f" "abcdef" "abcdefghijklmnopqrstuvwxyz") == "\x7f" "abcdef" "abcdefghijklmn");
    CHECK(clean_name("  a\nb\tc\x7f\x01  ") == "abc");
    CHECK(clean_name("J\xc3\xbcrgen \xe9\xa9\xac\xe9\x87\x8c\xe5\xa5\xa5") == "J\xc3\xbcrgen \xe9\xa9\xac\xe9\x87\x8c\xe5\xa5\xa5");
    CHECK(clean_name("abcdefghijklmnopqrstuvwxyz") == "abcdefghijklmn");
    CHECK(clean_name("x\xe2\x80\xaey\xe2\x80\x8b\xcc\x81z") == "xyz");                   // turned writing, no width, a sign over a sign
    CHECK(clean_name("a\xff\xc3(b\xe9\xa9") == "a(b");                                     // broken
    CHECK(clean_name("\xe3\x85\xa4\xe2\xa0\x80   ") == "");                                // looks empty
    for (int i = 0; i < 50; i++) CHECK(is_code(game_code()));
    CHECK(!is_code("ABC12") && !is_code("ABCDE0") && !is_code("abcdef"));
}
// One host, one who looks: the whole way until both know each other
static double sWorst;
static void meet(double loss, double ms, int nodes) {
    World w(nodes);
    w.book.loss = loss, w.book.wait_ms = ms;
    Pc &h = host(w, "test");
    w.run(60, [&] { return h.list.on_list(); });
    const double listed = w.seconds() - 1;
    CHECK(h.list.on_list());
    w.run(20);
    Pc &s = seeker(w, "test");
    const double from = w.seconds();
    w.run(30, [&] { return sees(w, s, h); });
    CHECK(sees(w, s, h));
    const double found = w.seconds() - from;
    uint8_t shared[32];
    if (!sees(w, s, h)) return;
    s.list.write(s.list.games(w.book.now)[0].key, letter("Peach"), shared);
    OpenList::Ask a;
    bool heard = false;
    w.run(30, [&] { return heard = heard || h.list.ask(&a); });
    CHECK(heard);
    if (!heard) return;
    CHECK(a.letter.name == "Peach" && a.letter.card == "VDabcdefgh0123456789" && a.letter.build == 0x1234 && a.letter.rom == 7 && !a.letter.rival);
    CHECK(!memcmp(a.shared, shared, 32));
    const double read = w.seconds() - from;
    h.list.answer(a, Verdict::Come, "VDhost00000000000000");
    OpenList::Answer b;
    bool got = false;
    w.run(30, [&] { return got = got || s.list.answered(&b); });
    CHECK(got && b.verdict == Verdict::Come && b.card == "VDhost00000000000000" && !memcmp(b.shared, shared, 32));
    CHECK(!h.list.ask(&a));                 // each letter once
    const double all = w.seconds() - from;
    sWorst = std::max(sWorst, all);
    printf("  loss %2.0f %%, %3.0f ms, %3d places: on the list after %.1f s; found %.1f s, letter read %.1f s, answer %.1f s after the look began\n", loss * 100, ms, nodes, listed, found, read, all);
}
static void test_meet() {
    meet(0, 60, 80);
    meet(0.05, 100, 200);
    meet(0.1, 200, 300);
    meet(0.2, 300, 60);
}
static void test_code() {
    World w;
    Pc &h = w.add();
    h.list.begin("test");
    h.list.host();
    const std::string code = game_code();
    h.list.under_code(code);
    w.run(30, [&] { return h.list.code_known(); });
    CHECK(h.list.code_known());
    Pc &s = w.add();
    s.list.begin("test");
    s.list.find_code(code);
    uint8_t key[32];
    const double from = w.seconds();
    w.run(20, [&] { return s.list.code_game(key); });
    CHECK(s.list.code_game(key) && !memcmp(key, h.list.key(), 32));
    printf("  found by its code after %.1f s\n", w.seconds() - from);
    Pc &other = w.add();
    other.list.begin("test");
    other.list.find_code(code == "222222" ? "333333" : "222222");
    Pc &version = w.add();
    version.list.begin("test 2");
    version.list.find_code(code);
    w.run(20);
    CHECK(!other.list.code_game(key) && !version.list.code_game(key));
    Pc &q = seeker(w, "test");              // friends only: strangers see nothing
    w.run(20);
    CHECK(q.list.looked() && q.list.games(w.book.now).empty());
}
static void test_many() {
    World w(300);
    std::vector<Pc *> h;
    for (int i = 0; i < 60; i++) {
        h.push_back(&host(w, "test"));
        w.run(0.4);
    }
    w.run(90);
    Pc &s = seeker(w, "test");
    w.run(10);
    int seen = 0;
    for (auto *p : h) seen += sees(w, s, *p);
    printf("  60 hosts that came within 24 s: %d of them seen\n", seen);
    CHECK(seen >= 55);
    // Half of them close their game, half of those without a word
    for (size_t i = 0; i < 30; i++) {
        if (i % 2) h[i]->list.listed(false);
        else h[i]->off = true;
    }
    w.run(20);
    int left = 0;
    for (size_t i = 1; i < 30; i += 2) left += sees(w, s, *h[i]);
    printf("  15 closed their game at the same moment, 15 vanished: %d of the first still seen after 20 s\n", left);
    CHECK(left <= 3);
    w.run(200);
    left = 0, seen = 0;
    for (size_t i = 0; i < 30; i++) left += sees(w, s, *h[i]);
    for (size_t i = 30; i < 60; i++) seen += sees(w, s, *h[i]);
    printf("  30 of them gone: %d still seen after 220 s, %d of the other 30 seen\n", left, seen);
    CHECK(!left && seen >= 28);
}
static void test_versions() {
    World w;
    Pc &a = host(w, "version 1"), &b = host(w, "version 2");
    Pc &s = seeker(w, "version 1");
    w.run(30);
    CHECK(sees(w, s, a) && !sees(w, s, b));
}
static void test_full() {
    World w;
    Pc &h = host(w, "test", offer(1));
    Pc &s = seeker(w, "test");
    w.run(30);
    CHECK(sees(w, s, h));
    h.list.set(offer(0));
    w.run(20, [&] { return !sees(w, s, h); });
    CHECK(!sees(w, s, h));
    h.list.set(offer(2, true));
    w.run(20, [&] { return sees(w, s, h); });
    CHECK(sees(w, s, h) && s.list.games(w.book.now)[0].rivals && s.list.games(w.book.now)[0].free == 2);
}
// Several want in at the same moment: the host reads every letter
static void test_crowd() {
    World w;
    Pc &h = host(w, "test");
    w.run(20);
    std::vector<Pc *> s;
    for (int i = 0; i < 5; i++) s.push_back(&seeker(w, "test"));
    w.run(20, [&] { bool all = true; for (auto *p : s) all &= sees(w, *p, h); return all; });
    uint8_t shared[32];
    for (int i = 0; i < 5; i++) s[(size_t) i]->list.write(h.list.key(), letter(("P" + std::to_string(i)).c_str()), shared);
    std::set<std::string> heard;
    OpenList::Ask a;
    const double from = w.seconds();
    w.run(40, [&] { while (h.list.ask(&a)) heard.insert(a.letter.name); return heard.size() == 5; });
    printf("  5 letters at the same moment: %d read after %.1f s\n", (int) heard.size(), w.seconds() - from);
    CHECK(heard.size() == 5);
}
// Somebody who knows the key of the list, as everybody does, fills the shelves with rubbish
static void test_rubbish() {
    World w;
    std::vector<Pc *> h;
    for (int i = 0; i < 6; i++) h.push_back(&host(w, "test"));
    w.run(20);
    Pc &bad = w.add();
    uint8_t seed[32];
    const uint8_t nothing[32] = {};
    const std::string name = "test " + std::to_string((w.begin + w.book.now / 1000) / 1000 / OpenList::EPOCH);
    hash_key(seed, nothing, "Vanilla Deluxe open games", name.data(), (int) name.size());
    int shelf[OpenList::SHELVES];
    for (int i = 0; i < OpenList::SHELVES; i++) shelf[i] = bad.book.open(seed, std::to_string(i));
    Random r(5);
    int found = 0, invented = 0;
    for (int turn = 0; turn < 12; turn++) {
        for (int s : shelf) {
            std::vector<uint8_t> junk((size_t) (turn % 3 == 0 ? r.below(900) : 41 * 20));
            for (auto &b : junk) b = (uint8_t) r.next();
            if (turn % 3 == 1) for (size_t at = 32; at + 9 <= junk.size(); at += 41) { const uint32_t t = (uint32_t) (sWall / 1000); memcpy(&junk[at], &t, 4), junk[at + 4] = 7; }      // looks like games, without the work
            bad.book.write(s, junk);
        }
        Pc &s = seeker(w, "test");
        w.run(10, [&] { for (auto *p : h) if (sees(w, s, *p)) return true; return false; });
        bool any = false;
        for (auto *p : h) any |= sees(w, s, *p);
        found += any;
        for (auto &g : s.list.games(w.book.now)) { bool ours = false; for (auto *p : h) ours |= !memcmp(g.key, p->list.key(), 32); invented += !ours; }
        s.off = true;
    }
    printf("  all shelves written full of rubbish every 10 s: a game was found in %d of 12 looks, invented games shown: %d\n", found, invented);
    CHECK(found >= 9 && invented <= 12);            // 6 bits of work in tests: one line in 64 passes by luck
}
static void test_epochs() {
    World w;
    w.begin = 1800000000000ll + (OpenList::EPOCH - 200) * 1000ll;
    Pc &h = host(w, "test");
    Pc &early = host(w, "test"), &late = seeker(w, "test"), &s = seeker(w, "test");
    early.wrong = 70000, late.wrong = -70000;       // clocks that are more than a minute wrong
    int dark = 0;
    w.run(20);
    for (int i = 0; i < 80; i++) {
        w.run(5);
        dark += !sees(w, s, h);
        dark += !sees(w, late, early);
    }
    printf("  over the change of the keys, clocks 140 s apart: not seen in %d of 160 looks\n", dark);
    CHECK(dark == 0);
}
static void test_blocked() {
    World w;
    w.book.loss = 1;
    Pc &s = seeker(w, "test");
    w.run(5);
    CHECK(!s.book.blocked(w.book.now));
    w.run(8);
    CHECK(s.book.blocked(w.book.now));
}
// Whatever arrives from outside must not break anything
static void test_garbage() {
    World w;
    Pc &h = host(w, "test"), &s = seeker(w, "test");
    w.run(10);
    Random r(3);
    const std::string some[] = {"d", "d1:rd5:tokeni5ee1:t2:aae", "d1:r", "dddddddddddddddddddddddd", "d1:t2:\1\1" "1:rd1:v999:xe", "i5e", "d1:rle1:t2:abe", "l", "d3:foo"};
    for (int i = 0; i < 20000; i++) {
        std::vector<uint8_t> d((size_t) (1 + r.below(300)));
        for (auto &b : d) b = (uint8_t) r.next();
        if (i % 2) { const std::string &t = some[i / 2 % 9]; d.assign(t.begin(), t.end()); }
        if (i % 5 == 0) { const std::string t = "d1:rd1:k32:" + std::string(32, 'k') + "3:seqi" + std::to_string(r.next()) + "e3:sig64:" + std::string(64, 's') + "1:v5:helloe1:t2:"; d.assign(t.begin(), t.end()); d.push_back((uint8_t) r.below(2)), d.push_back((uint8_t) r.next()); d.insert(d.end(), {'1', ':', 'y', '1', ':', 'r', 'e'}); }
        for (int c = 0; c < 2; c++) w.book.client[(size_t) c].in.push_back({w.book.node[r.below(40)].at, d});
        if (i % 100 == 0) w.run(0.05);
    }
    w.run(20);
    CHECK(sees(w, s, h));
}

int main(int argc, char **argv) {
    setvbuf(stdout, nullptr, _IONBF, 0);
    wall_clock = wall;
    const struct { const char *name; void (*run)(); } tests[] = {{"signatures", test_signatures}, {"names", test_names}, {"meet", test_meet}, {"code", test_code}, {"many", test_many}, {"versions", test_versions},
        {"full", test_full}, {"crowd", test_crowd}, {"rubbish", test_rubbish}, {"epochs", test_epochs}, {"blocked", test_blocked}, {"garbage", test_garbage}};
    for (auto &t : tests) {
        if (argc > 1 && !strstr(t.name, argv[1])) continue;
        sName = t.name;
        const int before = sFailed;
        printf("%s\n", t.name);
        t.run();
        printf("  %s\n", sFailed == before ? "ok" : "NOT OK");
    }
    printf("%d checks, %d failed\n", sChecks, sFailed);
    return sFailed != 0;
}
