// A game that is open: somebody plays the campaign, and others come and go while it runs. See docs/QUICKPLAY.md.
//
// An open game is a session of the campaign for four in which places can be empty (`visit_on`). A place is taken and left again by a bit beside
// the buttons of that player (VISIT_HERE), so it is part of the input like a button: the same on every PC, it can be guessed, corrected and
// played again. That is so for all four, also for player 1: whoever began the game can leave it, and the others play on.
//
// Nobody loads the memory of somebody else. An open game starts anew, unseen, whenever the original changes to the card of a level or to the
// map, in the black between two pictures. It starts from a short description (VisitStart) of everything that counts then, and every PC does
// that by itself. So a PC that joins needs only the last description and the buttons since then, and plays them hidden.
#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    VISIT_HERE = 1 << 24,        // beside the buttons of a player: somebody is there
    VISIT_RIVAL = 1 << 25,       // he plays against the others
    VISIT_OPEN = 1 << 26,        // beside those of the PC that keeps the game: others may come. Without it the game is the original for one player
    VISIT_LEADS = 1 << 27,       // his progress counts: the flag, pipes, Star Coins, the common lives. Without it he is a guest in somebody's game
    // Who he would like to be: so many figures further than the usual one of his place (Mario, Luigi, Yellow Toad, Blue Toad; coop_figure of coop.h).
    // 0 = the usual one, so a game from before there were wishes is the same game
    VISIT_WHO_SHIFT = 22, VISIT_WHO = 3 << VISIT_WHO_SHIFT,
    VISIT_BITS = VISIT_HERE | VISIT_RIVAL | VISIT_OPEN | VISIT_LEADS | VISIT_WHO,
};
enum { VISIT_START_MOST = 1024, RIVAL_TRIES = 3 };

extern int visit_on;             // this game is open. Never changes within a scene

// Before every step: the buttons of all players with the bits above.
void visit_input(const uint32_t pad[4]);

uint32_t visit_who_bits(int place, int figure);   // the bits for beside the buttons of this place: he would like to be this figure, -1 = no wish
uint32_t visit_who_bits_of(int brother, int place, int figure);   // the same for a game that was begun with this brother, without looking at the game
int visit_brother(void);         // the brother this game was begun with: 0 Mario, 1 Luigi
int visit_here(int slot);        // somebody plays him. Always 1 when the game is not open
int visit_nobody(int slot);      // an empty place while others play: enemies do not look at it
int visit_guest(int slot);       // he is there, but his progress does not count: a visitor, friend or rival
int visit_first(void);           // the first of those who lead. When nobody is left who does: the first who is there
int visit_rival(int slot);
int visit_leads(int slot);       // the map, the menus, the common lives, the file, the cannon to another world: 0 = not for him
int visit_joins(int slot);       // flags, pipes, doors, Star Coins, keys: everybody but a rival
int visit_alone(void);           // open, and only one is there
// The fight in this level: slot of the rival or -1, the tries he has left, and how it ended: 0 not yet, 1 he has lost, 2 he has won
int visit_fight(int *tries, int *ended);

// ---- the start of a part of the game
// After a restart: the description this part began with, and its number of the step (hw_frame). 0 = this is not an open game
int visit_started(void *out, int room, uint32_t *step);
int visit_starts(void);                                    // counts up with every restart
int visit_check(const void *start, int size);              // 0 = every number in it is a possible one
int visit_begin(const void *start, int size);              // a PC that joins: after hw_rom is known. 0 = ok

// ---- hooks
int visit_takes_scene(int kind, uint32_t param);           // sys_start.cpp: a scene is about to be created. Does not return when the game starts anew
int visit_fills(int *kind, uint32_t *param);               // the first scene after that. 1 = done
int visit_anew(void);                                      // the scene that is created now is that first one: nothing the scene before it had loaded is there
int visit_waits(void);                                     // core_restart: it is ours
void visit_boot(void);
int visit_map_again(void);                                 // the map waits for buttons: 1 = it goes away now and comes back open
int visit_after_player(void *player);                      // 1 = he is not there, nothing else to do for him
void visit_created(void *player);        // at the end of his creation
int visit_contact(void *first, void *second);              // -1 = the rules for friends, 0 = done, 1 = the original's rules for two
int visit_ball(int from, int to);                          // a fireball: 1 = it hits him
int visit_spares(int slot);                                // 1 = this loss costs no life
void visit_reset(void);
extern int visit_keeps;                                    // tests: 1 = no more restarts once the game is open, to compare with
extern void (*visit_looks)(int when);                      // tests: 0 = a restart is about to happen, 1 = its first scene is about to be created

#ifdef __cplusplus
}
#endif
