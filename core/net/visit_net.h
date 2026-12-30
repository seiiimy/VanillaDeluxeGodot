// Online co-op and Quick Play inside the core process: a game that others can join and leave at any time. See docs/QUICKPLAY.md.
//
// One PC keeps the game (the host). It plays with its own clock and never waits for anybody: what somebody presses counts for the step it was
// pressed in when it arrives within HOST_BACK steps, else it is too late. From then on the step is final, and its buttons go into the record that
// all others get. They run ahead of that record with guesses, as in every online game (core/platform/ahead.h), and correct themselves. So
// whoever is slow, or gone, is a problem of his own PC only, and whoever comes needs only the record.
//
// Everybody has the whole game. When the host is gone the others agree on the next one (the one who came first) and he goes on where the
// record ends. For that they know a way to each other from the beginning.
//
// Commands, as text after "visit " in net_command():
//   name TEXT   rom HEX (SHA-1 of the game file)   who HEX32 (a random number of this PC, always the same)   space TEXT (which list of open games)
//   stun HOST:PORT ...   upnp 0|1   know ADDRESS ADDRESS ... (who answered in the address book last time)   simulate MS JITTER LOSS
//   open WHO RIVALS [PARTNERS]   this game: 0 for nobody, 1 for friends who have the code, 2 for everybody. RIVALS 1 = rivals are welcome, too.
//                         PARTNERS 1 = the progress of friends counts, as in a room
//   remove SEAT   block SEAT   blocked HEX32,HEX32 ...
//   seek 0|1|2            looks for a game of somebody: 0 as a guest, 1 as a rival, 2 whatever is wanted there
//   code CODE [PLAYERS]   the game of the friend with this code, for so many players at this PC
//   use_code CODE         a room that becomes a game keeps its code
//   display 0|1           the picture of this PC is not ready: do not let me in yet
//   alone                 no more waiting for the lost connection: this PC goes on by itself
//   back                  our line was cut and the others have gone on ("moved"): to them
//   leave                 the visit or the search ends, or the game is closed for others
//   book ADDRESS          tests: a made-up address book (tests/book_server.cpp) instead of the real one
//   cut 0|1               tests: the network cable of this PC is pulled out
// The state is the part "visit" of net_status_json().
#pragma once
#include <stdint.h>
#include <string>
#include "../platform/ahead.h"
#include "hub.h"

namespace net {
std::string visit_status();
// A room of friends begins its co-op game: from now on it is an open game. hub: the ways to the others, taken over from the room.
struct RoomPlayer { bool here = false; std::string name; int seats = 1; };
// The host's settings say who everybody is, when somebody chose: "who":[[0],[3,1],[],[]], for each place of the room the figures of its players
// (0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad). out: -1 where nothing is said. Returns whether there is anything
bool who_of_room(const std::string &settings, int out[MAX_PLAYERS][3]);
void visit_from_room(Hub &hub, int own_place, const RoomPlayer player[MAX_PLAYERS], const std::string &settings, const std::vector<uint8_t> &word);      // word: that the game begins, for those who have not heard it yet
}

extern "C" {
int visit_net_command(const char *line);          // 0 = ok, 1 = not possible, 2 = unknown
void visit_net_close(void);                       // says goodbye, the threads end

// ---- game thread, for core/ext/host/host_ahead.cpp
bool visit_net_on(void);                          // call visit_net_work() instead of ahead_work()
bool visit_net_remote(void);                      // somebody at another PC plays with us now: nothing may stop the time
bool visit_net_starts_itself(void);               // the scheduler is started here, not by the display's command: a visitor, or a room
bool visit_net_listens(void);                     // buttons can be given to ahead_stamp() now: a visitor's scheduler begins later
int visit_net_keeps_file(void);                   // 1 = the game is saved in the file of this PC
void visit_net_held(int player, uint32_t pad);          // what he holds now, without those bits
uint32_t visit_net_bits(int player);              // to be added to the buttons of player 0, 1 .. at this PC
int visit_net_seat(void);                         // the first player at this PC
int visit_net_seats(void);
uint32_t visit_net_confirmed(int player);
// How the game runs a step, and what is done around it. config: rate, steps, show, run, before, after
void visit_net_config(const AheadConfig *config);
void visit_net_after(uint32_t step);              // after every run of a step
int visit_net_work(int64_t now);                  // AHEAD_DID_*, 0 = nothing to do
void visit_net_stands(int on);                    // the host has stopped his game. Only while nobody is with him
void visit_net_event(void *event);                // set when the game thread has something to do
extern int (*visit_net_prepare)(const char *settings);      // a room: the host's game stands before its first step after this. 0 = ok
}
