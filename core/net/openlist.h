// The list of open games: how strangers find each other without a server, and how two PCs that do not know each other yet exchange
// their addresses. Everything lies as small notes in the public address book of book.h. See docs/QUICKPLAY.md.
//
//   The list     Some shelves that everybody who plays this version can find, read and write, with new keys every half hour. An open game is
//                a line of 41 bytes there: a key that was made for this session only, how many places are free, and what kind of visitors it
//                wants. No address, no name. Who adds his line keeps those of the others.
//   The letter   Somebody who wants in writes a letter to the key of the game: his name, his addresses, what he wants. Only the owner of the key can
//                read it. Up to three letters lie on a shelf beside each other.
//   The answer   Only now the host says something about himself, on a shelf that only these two can find, and only this one can read it.
//   With a code  A friend who has the code of six letters finds the key of the game with it, and goes on as above.
//
// Every line costs its writer some computing time (`work`), and lines without it are not taken: filling the list with invented games is
// slow. Somebody can still wipe a shelf. Then the hosts write their lines again.
#pragma once
#include <atomic>
#include <map>
#include "book.h"

namespace net {

struct OpenGame {
    uint8_t key[32] = {};
    uint32_t at = 0;             // when the line was written, seconds since 1970
    int free = 0;                // places, 0 to 3
    bool guests = false;         // friends of the host's game are welcome
    bool rivals = false;         // and so are rivals
    bool deluxe = false;         // the game mode
    bool hard = false;           // the router is a difficult one: somebody who also has one of those need not try
    uint32_t work = 0;
};

// What somebody who wants in writes to the host
struct Letter {
    uint8_t who[16] = {};        // of his PC, always the same: so that he can be blocked. Made from a random number that never leaves it
    uint8_t pass[16] = {};       // of him in this one game (with a code): he was here and wants his place back
    std::string name;
    bool rival = false;
    uint32_t build = 0, rom = 0;
    std::string code;            // when he has the code of the game: he is a friend
    int players = 1;             // so many sit at his PC
    int wants = -1;              // who his first player would like to be: 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad. -1: no wish
    std::string card;            // his addresses, card.h
};
enum class Verdict : uint8_t { Come = 0, Full, OtherVersion, NoWay, OtherGame };

std::string clean_name(const std::string &name);            // of a stranger: at most 14 signs, all of them printable
std::string plain_name(const std::string &name);            // the same without the colours of his clothes
std::string game_code();                                    // a new one, six letters
bool is_code(const std::string &text);

// Both sides. space: which list, usually the version of the game. Tests take one of their own, so nobody ever sees them.
class OpenList {
public:
    enum { SHELVES = 4, LINES = 23, LETTERS = 3, EPOCH = 1800, OVERLAP = 120, FRESH = 180, MOST_LINES = 300 };      // seconds
    explicit OpenList(Book &book) : book_(book) {}
    ~OpenList() { end(); }
    int work_bits = 19;                                     // about half a second of computing. Tests take less
    void begin(const std::string &space);
    void end();                                             // takes the own line away as well as possible, see goodbye()
    void tick(Micros now);

    // ---- host
    void host();                                            // makes the key of this session
    const uint8_t *key() const { return key_; }
    void set(const OpenGame &game) { mine_ = game; }        // places and wishes. key, at and work are filled in here
    void listed(bool on);                                   // on the list for everybody
    void renew_code(Micros now);                            // another one has kept the game for a while and wrote his key there
    void under_code(const std::string &code);               // friends find the game with it, "" = no more
    bool on_list() const;                                   // the line lies in the book
    bool code_known() const { return code_shelf_ && book_.stored(code_shelf_) >= 3; }
    struct Ask { uint8_t shared[32]; Letter letter; };
    bool ask(Ask *out);                                     // a new letter, each once
    void answer(const Ask &to, Verdict verdict, const std::string &card);
    void done(const uint8_t shared[32]);                    // he is here, or he will not come: the answer goes away
    void goodbye();                                         // the line says that there is no place any more. Needs some ticks to get out

    // ---- somebody who looks for a game
    void look(bool on);
    std::vector<OpenGame> games(Micros now) const;          // those that are fresh, the newest first
    bool looked() const;                                    // every shelf was read at least once
    void find_code(const std::string &code);                // the key comes with code_game()
    bool code_game(uint8_t key[32]) const;
    void write(const uint8_t key[32], const Letter &letter, uint8_t shared[32]);           // shared: the secret of the two
    struct Answer { uint8_t shared[32]; Verdict verdict = Verdict::Full; std::string card; };
    bool answered(Answer *out);
    void forget(const uint8_t key[32]);                     // this game is not asked any more

private:
    struct Page { int shelf = 0; uint32_t epoch = 0; int number = 0; std::map<std::string, OpenGame> lines; bool looked = false, missing = false; Micros wrote = 0; };
    struct Asked { uint8_t key[32], shared[32]; int shelf[2] = {}, answer = 0; std::vector<uint8_t> letter; int on = 0; Micros at = 0; bool sent = false; };
    struct Told { uint8_t shared[32]; int shelf; };
    void page_seed(uint8_t out[32], uint32_t epoch) const;
    void ask_seed(uint8_t out[32], const uint8_t key[32]) const;
    void take_page(Page &p, const Book::News &news);
    std::vector<uint8_t> page_note(const Page &p, bool with_mine) const;
    void open_pages(uint32_t epoch, bool all);
    void close_pages(uint32_t but, uint32_t but_too);
    bool fresh(const OpenGame &g) const;
    bool has_work(const OpenGame &g, uint32_t epoch) const;
    void begin_work(uint32_t epoch);
    static std::vector<std::vector<uint8_t>> letters_of(const std::vector<uint8_t> &note);

    Book &book_;
    std::string space_;
    uint8_t secret_[32] = {}, key_[32] = {};
    bool on_ = false, host_ = false, listed_ = false, look_ = false;
    Micros closing_ = 0;                                    // the line says that there is no place, until then
    OpenGame mine_;
    std::vector<Page> pages_;
    int letters_[2] = {};                                   // host: the shelves where letters arrive
    std::vector<std::string> read_;                         // letters that were read already
    std::vector<Ask> asks_;
    std::vector<Told> told_;
    int code_shelf_ = 0;
    uint8_t code_key_[32] = {};                             // what the note under the code is closed with
    bool code_found_ = false;
    int64_t code_number_ = 0;
    Micros code_at_ = 0;
    uint8_t code_game_[32] = {};
    std::vector<Asked> asked_;
    std::vector<Answer> answers_;
    struct Work { std::atomic<int> state{0}; uint32_t epoch = 0, result = 0; };       // 1 = computing, 2 = done
    std::map<uint32_t, Work *> work_;
};

}  // namespace net
