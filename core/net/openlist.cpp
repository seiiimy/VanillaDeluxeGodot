// See openlist.h
#include "openlist.h"
#include <algorithm>
#include <memory>
#include <thread>
#include "secure.h"
extern "C" {
#include "third_party/monocypher/monocypher.h"
}
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#endif

namespace net {

namespace {
enum { LINE = 32 + 4 + 1 + 4, LETTER_PLAIN = 232, LETTER = 32 + 24 + 16 + LETTER_PLAIN, ANSWER_PLAIN = 160, ANSWER = 24 + 16 + ANSWER_PLAIN };
enum : uint8_t { F_GUESTS = 4, F_RIVALS = 8, F_DELUXE = 16, F_HARD = 32 };
const uint8_t NOTHING[32] = {};
const Micros LETTER_PAUSE = 2500000, PAGE_PAUSE = 20000000, SEEK_PAUSE = 2000000, ANSWER_PAUSE = 700000, REFRESH = 40000000, AGAIN = 5000000;

std::string of(const uint8_t *k) { return std::string((const char *) k, 32); }

void seal(std::vector<uint8_t> &out, const uint8_t key[32], const uint8_t *plain, int size) {
    uint8_t nonce[24];
    random_bytes(nonce, 24);
    const size_t at = out.size();
    out.resize(at + 40 + (size_t) size);
    memcpy(&out[at], nonce, 24);
    crypto_aead_lock(&out[at + 40], &out[at + 24], key, nonce, nullptr, 0, plain, (size_t) size);
}
bool unseal(uint8_t *plain, int size, const uint8_t key[32], const uint8_t *in) {
    return crypto_aead_unlock(plain, in + 24, key, in, nullptr, 0, in + 40, (size_t) size) == 0;
}
void shared_key(uint8_t out[32], const uint8_t secret[32], const uint8_t other[32], const uint8_t letter[32], const uint8_t game[32]) {
    uint8_t raw[32], both[64];
    crypto_x25519(raw, secret, other);
    memcpy(both, letter, 32), memcpy(both + 32, game, 32);
    hash_key(out, raw, "visit", both, 64);
    crypto_wipe(raw, sizeof raw);
}
int bits_of(const uint8_t *h) {
    int n = 0;
    while (n < 64 && !(h[n / 8] >> (7 - n % 8) & 1)) n++;
    return n;
}
struct WorkOf { uint8_t base[32]; };
bool work_fits(const uint8_t base[32], uint32_t nonce, int bits) {
    uint8_t d[36], h[8];
    memcpy(d, base, 32), memcpy(d + 32, &nonce, 4);
    crypto_blake2b(h, sizeof h, d, sizeof d);
    return bits_of(h) >= bits;
}
void work_base(uint8_t out[32], const std::string &space, const uint8_t key[32], uint32_t epoch) {
    uint8_t d[36];
    memcpy(d, key, 32), memcpy(d + 32, &epoch, 4);
    uint8_t s[32];
    hash_key(s, NOTHING, "work", space.data(), (int) space.size());
    hash_key(out, s, "line", d, sizeof d);
}
uint32_t epoch_now() { return (uint32_t) (wall_clock() / 1000 / OpenList::EPOCH); }
const char CODE_LETTERS[] = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";      // as in net_notes.gd: none that look alike
}  // namespace

// The colours of somebody's clothes come in front of his name: a sign that no name can have, and six letters from a to o (scripts/ui/data/own_colours.gd).
// Only the other players of his game get them, not the open list
static bool has_colours(const std::string &name) {
    if (name.size() < 7 || name[0] != 0x7f) return false;
    for (int i = 1; i < 7; i++) if (name[(size_t) i] < 'a' || name[(size_t) i] > 'o') return false;
    return true;
}
std::string plain_name(const std::string &name) { return clean_name(has_colours(name) ? name.substr(7) : name); }

std::string clean_name(const std::string &name) {
    if (has_colours(name)) {
        const std::string rest = plain_name(name);
        return name.substr(0, 7) + (rest.empty() ? "Player" : rest);
    }
    std::string out;
    int signs = 0;
    for (size_t i = 0; i < name.size() && signs < 14;) {
        const uint8_t c = (uint8_t) name[i];
        const int n = c < 0x80 ? 1 : c >= 0xc2 && c < 0xe0 ? 2 : c >= 0xe0 && c < 0xf0 ? 3 : c >= 0xf0 && c < 0xf5 ? 4 : 0;
        if (!n || i + (size_t) n > name.size()) { i++; continue; }
        uint32_t v = n == 1 ? c : c & (0xffu >> (n + 1));
        bool good = true;
        for (int k = 1; k < n; k++) good &= ((uint8_t) name[i + (size_t) k] & 0xc0) == 0x80, v = v << 6 | ((uint8_t) name[i + (size_t) k] & 0x3f);
        // No control signs, nothing that turns the writing direction, no signs without a width, no private ones
        const bool bad = v < 32 || (v >= 127 && v < 160) || v == 0xad || (v >= 0x300 && v < 0x370) || (v >= 0x200b && v <= 0x200f) || (v >= 0x2028 && v <= 0x202e) ||
                         (v >= 0x2060 && v <= 0x206f) || (v >= 0xd800 && v < 0xf900) || (v >= 0xfe00 && v <= 0xfe0f) || v == 0xfeff || (v >= 0xfff0 && v <= 0xffff) || v >= 0xe0000 || v == 0x3000 ||
                         (v >= 0x2800 && v <= 0x28ff) || v == 0x115f || v == 0x1160 || v == 0x3164 || v == 0xffa0;
        if (good && !bad) out.append(name, i, (size_t) n), signs++;
        i += good ? (size_t) n : 1;
    }
    while (!out.empty() && out[0] == ' ') out.erase(0, 1);
    while (!out.empty() && out.back() == ' ') out.pop_back();
    return out;
}

std::string game_code() {
    std::string out;
    while (out.size() < 6) {
        uint8_t b;
        random_bytes(&b, 1);
        if (b < 248) out += CODE_LETTERS[b % 31];
    }
    return out;
}
bool is_code(const std::string &t) {
    if (t.size() != 6) return false;
    for (const char c : t) if (!c || !strchr(CODE_LETTERS, c)) return false;
    return true;
}

// ---------------------------------------------------------------- shelves
void OpenList::page_seed(uint8_t out[32], uint32_t epoch) const {
    const std::string t = space_ + " " + std::to_string(epoch);
    hash_key(out, NOTHING, "Vanilla Deluxe open games", t.data(), (int) t.size());
}
void OpenList::ask_seed(uint8_t out[32], const uint8_t key[32]) const { hash_key(out, NOTHING, "Vanilla Deluxe letters", key, 32); }

void OpenList::begin(const std::string &space) {
    end();
    space_ = space;
    on_ = true;
}
void OpenList::end() {
    if (!on_) return;
    for (auto &p : pages_) book_.close(p.shelf);
    for (int &s : letters_) if (s) book_.close(s), s = 0;
    for (auto &t : told_) book_.close(t.shelf);
    for (auto &a : asked_) {
        for (int s : a.shelf) book_.close(s);
        book_.close(a.answer);
    }
    if (code_shelf_) book_.close(code_shelf_);
    code_shelf_ = 0;
    pages_.clear(), told_.clear(), asked_.clear(), asks_.clear(), answers_.clear(), read_.clear();
    host_ = listed_ = look_ = on_ = code_found_ = false, code_number_ = 0;
    closing_ = 0;
    mine_ = OpenGame();
    crypto_wipe(secret_, sizeof secret_);
}

// ---------------------------------------------------------------- lines
bool OpenList::fresh(const OpenGame &g) const {
    const int64_t now = wall_clock() / 1000, age = now - (int64_t) g.at;
    return age < FRESH && age > -600;
}
bool OpenList::has_work(const OpenGame &g, uint32_t epoch) const {
    uint8_t base[32];
    work_base(base, space_, g.key, epoch);
    return work_fits(base, g.work, work_bits);
}
void OpenList::begin_work(uint32_t epoch) {
    if (work_.count(epoch)) return;
    Work *w = new Work();                    // stays for the life of the program: a few bytes per half hour, and the thread may still use it
    work_[epoch] = w;
    w->epoch = epoch;
    w->state = 1;
    uint8_t base[32];
    work_base(base, space_, key_, epoch);
    std::vector<uint8_t> b(base, base + 32);
    const int bits = work_bits;
    auto run = [w, b, bits] {
        uint32_t n = 0;
        while (!work_fits(b.data(), n, bits)) n++;
        w->result = n;
        w->state = 2;
    };
    if (bits < 12) { run(); return; }
    std::thread t(run);
#ifdef _WIN32
    SetThreadPriority((HANDLE) t.native_handle(), THREAD_PRIORITY_IDLE);
#endif
    t.detach();
}

void OpenList::take_page(Page &p, const Book::News &news) {
    const std::vector<uint8_t> &note = news.note;
    bool own = false;
    for (size_t at = 0; note.size() % LINE == 0 && at < note.size() && at < (size_t) LINE * LINES; at += LINE) {
        Reader r(&note[at], LINE);
        OpenGame g;
        r.raw(g.key, 32);
        g.at = r.u32();
        const uint32_t f = r.u8();
        g.free = (int) (f & 3), g.guests = f & F_GUESTS, g.rivals = f & F_RIVALS, g.deluxe = f & F_DELUXE, g.hard = f & F_HARD;
        g.work = r.u32();
        if (host_ && !memcmp(g.key, key_, 32)) {                               // nobody else decides about that one
            const auto l = p.lines.find(of(key_));
            own = l != p.lines.end() && g.at == l->second.at && g.free == l->second.free;
            continue;
        }
        auto known = p.lines.find(of(g.key));
        if (known != p.lines.end() && known->second.at >= g.at) continue;
        if (known == p.lines.end() && p.lines.size() >= MOST_LINES) continue;       // whoever writes thousands of lines does not fill our memory
        if (!fresh(g) || (known == p.lines.end() && !has_work(g, p.epoch))) continue;
        if (known != p.lines.end() && known->second.work != g.work && !has_work(g, p.epoch)) continue;
        p.lines[of(g.key)] = g;
    }
    for (auto i = p.lines.begin(); i != p.lines.end();) i = fresh(i->second) ? std::next(i) : p.lines.erase(i);
    if (p.wrote && !own && news.number > book_.written(p.shelf)) p.missing = true;      // somebody has written here without our line
}
std::vector<uint8_t> OpenList::page_note(const Page &p, bool with_mine) const {
    std::vector<OpenGame> all;
    for (auto &l : p.lines) if (of(key_) != l.first && fresh(l.second)) all.push_back(l.second);
    std::sort(all.begin(), all.end(), [](const OpenGame &a, const OpenGame &b) { return a.at > b.at; });
    if (all.size() > LINES - 1) all.resize(LINES - 1);
    if (with_mine) all.insert(all.begin(), p.lines.at(of(key_)));
    std::vector<uint8_t> out(all.size() * LINE);
    Writer w(out.data(), (int) out.size());
    for (auto &g : all) {
        w.raw(g.key, 32);
        w.u32(g.at);
        w.u8((uint32_t) (g.free & 3) | (g.guests ? F_GUESTS : 0u) | (g.rivals ? F_RIVALS : 0u) | (g.deluxe ? F_DELUXE : 0u) | (g.hard ? F_HARD : 0u));
        w.u32(g.work);
    }
    return out;
}
void OpenList::open_pages(uint32_t epoch, bool all) {
    uint8_t seed[32];
    page_seed(seed, epoch);
    for (int n = 0; n < SHELVES; n++) {
        if (!all && n != key_[0] % SHELVES) continue;
        bool there = false;
        for (auto &p : pages_) there |= p.epoch == epoch && p.number == n;
        if (there) continue;
        Page p;
        p.epoch = epoch, p.number = n;
        p.shelf = book_.open(seed, std::to_string(n));
        book_.watch(p.shelf, look_ ? SEEK_PAUSE : PAGE_PAUSE);
        pages_.push_back(p);
    }
}
void OpenList::close_pages(uint32_t but, uint32_t but_too) {
    for (size_t i = 0; i < pages_.size(); i++)
        if (pages_[i].epoch != but && pages_[i].epoch != but_too) book_.close(pages_[i].shelf), pages_.erase(pages_.begin() + (long) i--);
}

// ---------------------------------------------------------------- host
void OpenList::host() {
    random_bytes(secret_, 32);
    crypto_x25519_public_key(key_, secret_);
    work_.clear();
    host_ = true;
    uint8_t seed[32];
    ask_seed(seed, key_);
    for (int i = 0; i < 2; i++) {
        letters_[i] = book_.open(seed, std::to_string(i));
        book_.watch(letters_[i], LETTER_PAUSE);
    }
}
void OpenList::listed(bool on) {
    if (listed_ == on) return;
    if (!on) goodbye();
    else {
        closing_ = 0;
        for (auto &p : pages_) book_.watch(p.shelf, look_ ? SEEK_PAUSE : PAGE_PAUSE);
    }
    listed_ = on;
}
bool OpenList::on_list() const {
    if (!listed_) return false;
    for (auto &p : pages_) if (p.wrote && book_.stored(p.shelf) >= 3) return true;
    return false;
}
// The line is not taken away: the others would put it back from what they know. It says that there is no place, until it is old
void OpenList::goodbye() {
    if (!host_ || !listed_) return;
    closing_ = 1;
    for (auto &p : pages_) p.missing = true, book_.watch(p.shelf, SEEK_PAUSE);
}

// The place and the key of the note come from the code, slowly: trying out all codes would take years
static void code_keys(const std::string &code, uint8_t seed[32], uint8_t key[32]) {
    crypto_argon2_config c;
    c.algorithm = CRYPTO_ARGON2_ID, c.nb_blocks = 8192, c.nb_passes = 2, c.nb_lanes = 1;
    std::vector<uint64_t> area(8192 * 128);
    static const char salt[] = "Vanilla Deluxe open game";
    crypto_argon2_inputs in;
    in.pass = (const uint8_t *) code.data(), in.pass_size = (uint32_t) code.size(), in.salt = (const uint8_t *) salt, in.salt_size = sizeof salt - 1;
    uint8_t root[32];
    crypto_argon2(root, 32, area.data(), c, in, crypto_argon2_no_extras);
    hash_key(seed, root, "place", nullptr, 0);
    hash_key(key, root, "words", nullptr, 0);
}
void OpenList::under_code(const std::string &code) {
    if (code_shelf_) book_.close(code_shelf_), code_shelf_ = 0;
    if (!is_code(code) || !host_) return;
    uint8_t seed[32];
    code_keys(code, seed, code_key_);
    code_shelf_ = book_.open(seed, space_.substr(0, 40));
    std::vector<uint8_t> note;
    seal(note, code_key_, key_, 32);
    book_.write(code_shelf_, note);
    book_.watch(code_shelf_, 20000000);
}
void OpenList::renew_code(Micros now) {
    if (!host_ || !code_shelf_ || now - code_at_ < 4000000) return;
    code_at_ = now;
    std::vector<uint8_t> note;
    seal(note, code_key_, key_, 32);         // other bytes every time: it counts as a new one
    book_.write(code_shelf_, note);
}

std::vector<std::vector<uint8_t>> OpenList::letters_of(const std::vector<uint8_t> &note) {
    std::vector<std::vector<uint8_t>> out;
    if (note.size() % LETTER == 0)
        for (size_t at = 0; at < note.size() && out.size() < LETTERS; at += LETTER) out.emplace_back(note.begin() + (long) at, note.begin() + (long) (at + LETTER));
    return out;
}
bool OpenList::ask(Ask *out) {
    if (asks_.empty()) return false;
    *out = asks_.front();
    asks_.erase(asks_.begin());
    return true;
}
void OpenList::answer(const Ask &to, Verdict verdict, const std::string &card) {
    uint8_t seed[32], key[32], plain[ANSWER_PLAIN] = {};
    hash_key(seed, to.shared, "answer place", nullptr, 0);
    hash_key(key, to.shared, "answer words", nullptr, 0);
    Writer w(plain, sizeof plain);
    w.u8(1), w.u8((uint32_t) verdict), w.u8((uint32_t) card.size()), w.raw(card.data(), (int) card.size());
    if (w.bad) return;
    std::vector<uint8_t> note;
    seal(note, key, plain, sizeof plain);
    int shelf = 0;
    for (auto &t : told_) if (!memcmp(t.shared, to.shared, 32)) shelf = t.shelf;
    if (!shelf) {
        while (told_.size() >= 6) book_.close(told_[0].shelf), told_.erase(told_.begin());
        Told t;
        memcpy(t.shared, to.shared, 32);
        t.shelf = shelf = book_.open(seed, "");
        told_.push_back(t);
    }
    book_.write(shelf, note);
}
void OpenList::done(const uint8_t shared[32]) {
    for (size_t i = 0; i < told_.size(); i++)
        if (!memcmp(told_[i].shared, shared, 32)) book_.close(told_[i].shelf), told_.erase(told_.begin() + (long) i--);
}

// ---------------------------------------------------------------- somebody who looks for a game
void OpenList::look(bool on) {
    look_ = on;
    if (!on && !listed_ && !closing_) close_pages(0, 0);
}
bool OpenList::looked() const {
    if (pages_.empty()) return false;
    for (auto &p : pages_) if (!p.looked) return false;
    return true;
}
std::vector<OpenGame> OpenList::games(Micros) const {
    std::map<std::string, OpenGame> all;
    for (auto &p : pages_)
        for (auto &l : p.lines)
            if (fresh(l.second) && l.first != of(key_) && (!all.count(l.first) || all[l.first].at < l.second.at)) all[l.first] = l.second;
    std::vector<OpenGame> out;
    for (auto &l : all) if (l.second.free > 0) out.push_back(l.second);
    std::sort(out.begin(), out.end(), [](const OpenGame &a, const OpenGame &b) { return a.at > b.at; });
    return out;
}
void OpenList::find_code(const std::string &code) {
    if (code_shelf_) book_.close(code_shelf_), code_shelf_ = 0;
    code_found_ = false, code_number_ = 0;
    if (!is_code(code)) return;
    uint8_t seed[32];
    code_keys(code, seed, code_key_);
    code_shelf_ = book_.open(seed, space_.substr(0, 40));
    book_.watch(code_shelf_, ANSWER_PAUSE);
}
bool OpenList::code_game(uint8_t key[32]) const {
    if (code_found_) memcpy(key, code_game_, 32);
    return code_found_;
}
void OpenList::write(const uint8_t key[32], const Letter &l, uint8_t shared[32]) {
    Asked a;
    memcpy(a.key, key, 32);
    uint8_t secret[32], own[32], plain[LETTER_PLAIN] = {}, words[32], seed[32];
    random_bytes(secret, 32);
    crypto_x25519_public_key(own, secret);
    shared_key(a.shared, secret, key, own, key);
    crypto_wipe(secret, sizeof secret);
    memcpy(shared, a.shared, 32);
    const std::string name = plain_name(l.name);
    Writer w(plain, sizeof plain);
    w.u8(1), w.u8(l.rival), w.u32(l.build), w.u32(l.rom), w.raw(l.who, 16), w.raw(l.pass, 16);
    w.u8((uint32_t) name.size()), w.raw(name.data(), (int) name.size());
    char code[6] = {};
    memcpy(code, l.code.data(), std::min(l.code.size(), sizeof code));
    w.raw(code, 6), w.u8((uint32_t) (l.players & 15) | (uint32_t) (l.wants < 0 || l.wants > 3 ? 0 : l.wants + 1) << 4);
    w.u8((uint32_t) l.card.size()), w.raw(l.card.data(), (int) l.card.size());
    a.letter.assign(own, own + 32);
    hash_key(words, a.shared, "letter", nullptr, 0);
    seal(a.letter, words, plain, sizeof plain);
    ask_seed(seed, key);
    for (int i = 0; i < 2; i++) {
        a.shelf[i] = book_.open(seed, std::to_string(i));
        book_.watch(a.shelf[i], AGAIN / 2);
    }
    random_bytes(&a.on, 1);
    a.on &= 1;
    hash_key(seed, a.shared, "answer place", nullptr, 0);
    a.answer = book_.open(seed, "");
    book_.watch(a.answer, ANSWER_PAUSE);
    asked_.push_back(a);
}
bool OpenList::answered(Answer *out) {
    if (answers_.empty()) return false;
    *out = answers_.front();
    answers_.erase(answers_.begin());
    return true;
}
void OpenList::forget(const uint8_t key[32]) {
    for (size_t i = 0; i < asked_.size(); i++) {
        if (memcmp(asked_[i].key, key, 32)) continue;
        for (int s : asked_[i].shelf) book_.close(s);
        book_.close(asked_[i].answer);
        asked_.erase(asked_.begin() + (long) i--);
    }
}

// ----------------------------------------------------------------
void OpenList::tick(Micros now) {
    if (!on_) return;
    const uint32_t epoch = epoch_now(), in = (uint32_t) (wall_clock() / 1000 % EPOCH);
    const uint32_t other = in < OVERLAP ? epoch - 1 : in > EPOCH - OVERLAP ? epoch + 1 : epoch;       // the clocks of two PCs are not quite equal
    if (closing_ == 1) closing_ = now + 60000000;
    if (closing_ && now > closing_) closing_ = 0;
    if (look_ || listed_ || closing_) {
        close_pages(epoch, other);
        open_pages(epoch, look_);
        if (other != epoch) open_pages(other, look_);
    }
    Book::News n;
    while (book_.news(&n)) {
        for (auto &p : pages_) if (p.shelf == n.shelf) take_page(p, n);
        if (host_ && (n.shelf == letters_[0] || n.shelf == letters_[1]))
            for (auto &l : letters_of(n.note)) {
                const std::string from((const char *) l.data(), 32);
                if (std::find(read_.begin(), read_.end(), from) != read_.end()) continue;
                read_.push_back(from);
                if (read_.size() > 200) read_.erase(read_.begin());
                Ask a;
                uint8_t words[32], plain[LETTER_PLAIN];
                shared_key(a.shared, secret_, l.data(), l.data(), key_);
                hash_key(words, a.shared, "letter", nullptr, 0);
                if (!unseal(plain, sizeof plain, words, l.data() + 32)) continue;
                Reader r(plain, sizeof plain);
                const uint32_t version = r.u8(), rival = r.u8();
                a.letter.rival = rival == 1;
                a.letter.build = r.u32(), a.letter.rom = r.u32();
                r.raw(a.letter.who, 16), r.raw(a.letter.pass, 16);
                char t[256] = {};
                int size = (int) r.u8();
                r.raw(t, size);
                a.letter.name = clean_name(std::string(t, (size_t) size));
                char code[7] = {};
                r.raw(code, 6);
                a.letter.code = code;
                const uint32_t many = r.u8();
                a.letter.players = (int) (many & 15), a.letter.wants = std::min((int) (many >> 4), 4) - 1;
                size = (int) r.u8();
                memset(t, 0, sizeof t);
                r.raw(t, size);
                a.letter.card.assign(t, (size_t) size);
                if (r.bad || version != 1 || rival > 1 || asks_.size() > 8) continue;
                asks_.push_back(a);
            }
        if (n.shelf == code_shelf_ && host_ && n.number >= book_.written(code_shelf_)) renew_code(now);
        // The newest one counts: after a change of the host some places still have the note of the old one
        uint8_t game[32];
        if (n.shelf == code_shelf_ && !host_ && n.note.size() == 40 + 32 && (!code_found_ || n.number >= code_number_) && unseal(game, 32, code_key_, n.note.data()))
            memcpy(code_game_, game, 32), code_number_ = n.number, code_found_ = true;
        for (auto &a : asked_) {
            if (n.shelf != a.answer || n.note.size() != ANSWER) continue;
            uint8_t key[32], plain[ANSWER_PLAIN];
            hash_key(key, a.shared, "answer words", nullptr, 0);
            if (!unseal(plain, sizeof plain, key, n.note.data())) continue;
            Reader r(plain, sizeof plain);
            Answer got;
            memcpy(got.shared, a.shared, 32);
            const uint32_t version = r.u8(), verdict = r.u8();
            char t[256] = {};
            const int size = (int) r.u8();
            r.raw(t, size);
            if (r.bad || version != 1 || verdict > (uint32_t) Verdict::OtherGame) continue;
            got.verdict = (Verdict) verdict;
            got.card.assign(t, (size_t) size);
            answers_.push_back(got);
        }
        // Another one has written to the same shelf: his letter stays, and ours comes beside it
        for (auto &a : asked_) {
            if (n.shelf != a.shelf[a.on]) continue;
            auto all = letters_of(n.note);
            if (std::find(all.begin(), all.end(), a.letter) != all.end()) continue;
            all.push_back(a.letter);
            while (all.size() > LETTERS) all.erase(all.begin());
            std::vector<uint8_t> note;
            for (auto &l : all) note.insert(note.end(), l.begin(), l.end());
            book_.write(n.shelf, note);
            a.sent = true, a.at = now;
        }
    }
    for (auto &p : pages_) {
        p.looked = p.looked || book_.looks(p.shelf) > 0;
        if (!host_ || !(listed_ || closing_) || p.number != key_[0] % SHELVES || !p.looked || (closing_ && !p.lines.count(of(key_)))) continue;
        begin_work(p.epoch);
        Work *w = work_[p.epoch];
        if (w->state != 2) continue;
        // Our line is there, is right, and is not old: nothing to do
        const auto l = p.lines.find(of(key_));
        const int free = closing_ ? 0 : mine_.free;
        const bool same = l != p.lines.end() && l->second.free == free && l->second.guests == mine_.guests && l->second.rivals == mine_.rivals && l->second.deluxe == mine_.deluxe && l->second.hard == mine_.hard;
        if (p.wrote && now - p.wrote < (same && !p.missing ? REFRESH : same ? 3000000 : 1000000)) continue;
        OpenGame g = mine_;
        g.free = free;
        memcpy(g.key, key_, 32);
        g.at = std::max((uint32_t) (wall_clock() / 1000), l != p.lines.end() ? l->second.at + 1 : 0);
        g.work = w->result;
        p.lines[of(key_)] = g;
        book_.write(p.shelf, page_note(p, true));
        p.wrote = now;
        p.missing = false;
    }
    for (auto &a : asked_) {
        if (!a.at) a.at = now;
        // Nobody has written there: our letter alone. After a while without an answer the other shelf, too
        if (!a.sent && book_.looks(a.shelf[a.on]) > 0) book_.write(a.shelf[a.on], a.letter), a.sent = true, a.at = now;
        else if (a.sent && now - a.at > AGAIN) a.on ^= 1, a.sent = false, a.at = now;
    }
}

}  // namespace net
