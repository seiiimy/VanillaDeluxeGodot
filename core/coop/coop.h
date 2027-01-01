// More than one player in one game: Mario vs. Luigi and the campaign together. See docs/COOP.md.
//
// One core simulates everything and shows the view of one player. A second view (split screen, or the other PC of an
// online game) is a second core that gets the same session and the same buttons at every step. Only CoopSession.view
// differs, and it changes nothing that the players can touch: coop_hash() is the same on all of them after each step.
//
//   hw_boot(rom, size)
//   coop_start(&session)            before the first step; without it the core is the original game
//   coop_step(pads)                 instead of hw_step(): the buttons of every player for this step
//
// The whole result depends on: the ROM, the save memory at coop_start, the session, and the pads of every step.
#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum { COOP_MAX_PLAYERS = 4 };

typedef enum {
    COOP_OFF = 0,
    COOP_VERSUS = 1,    // Mario vs. Luigi over a direct link. Two players
    COOP_CAMPAIGN = 2,  // the normal game with several players
    COOP_MINIGAMES = 3, // the minigames for 2 to 4 consoles. Start it with group_start() of group.h
} CoopMode;

typedef enum {
    COOP_START_TITLE = 0,   // title screen, like the original
    COOP_START_VERSUS = 1,  // the character page of Mario vs. Luigi
    COOP_START_MAP = 2,     // the world map of the save slot
} CoopStart;

enum { COOP_CAMERA_SHARED = 0, COOP_CAMERA_OWN = 1 };
enum { COOP_CONTACT_FULL = 0, COOP_CONTACT_HEAD = 1, COOP_CONTACT_NONE = 2 };

// How the campaign is played together. Everything is part of the game's rules: the same on all cores.
typedef struct CoopRules {
    int32_t camera;         // COOP_CAMERA_SHARED: one picture for all (always with three and four). OWN: every core follows its player
    int32_t separate_lives; // 0 = one supply of lives and coins for all
    int32_t contact;        // 0 = bounce on the head and push, 1 = only the bounce, 2 = through each other. Never hurts
    int32_t map_player_one; // 1 = only player 1 moves on the map and in menus, 0 = everyone
    int32_t no_carry;       // 1 = players cannot pick each other up
    int32_t no_zoom;        // 1 = the shared camera never zooms out
    int32_t deluxe;         // 1 = the Deluxe mode with its power-ups, core/deluxe
    int32_t alone;          // 1 = as up to 1.0.5: who has the flag or goes into a pipe stops the others. For recordings of that time
    int32_t who;            // 0 = Mario, Luigi, Yellow Toad, Blue Toad in this order. Else two bits for each player, the first one lowest: how many
                            // figures further he is than usual (see coop_figure). An open game takes that from beside the buttons, visit.h
} CoopRules;

typedef struct CoopPad {
    uint16_t buttons;          // PADB_* of hw.h
    int16_t touch_x, touch_y;  // pixels on the lower screen, x = -1: not touching
} CoopPad;

typedef struct CoopSession {
    int32_t mode;      // CoopMode
    int32_t players;   // campaign 1..4, Mario vs. Luigi 2, minigames 2..4
    int32_t view;      // the player whose view this core shows, 0..players-1
    int32_t start;     // CoopStart
    uint32_t seed;     // for the random numbers that depend on the clock in the original. Same on all cores
    int32_t save_slot; // campaign: file 0..2
    CoopRules rules;   // campaign. All 0 = the defaults
    uint16_t names[COOP_MAX_PLAYERS][12];  // UTF-16, at most 10 letters, 0 at the end. Empty: "Player 1" ...
} CoopSession;

int coop_start(const CoopSession *session);  // 0 = ok
void coop_step(const CoopPad *pads);         // pads: one per player of the session
int coop_view(void);
uint64_t coop_hash(void);                    // everything that must agree between the cores of a session
enum { COOP_HASH_PARTS = 6 };
uint64_t coop_hash_part(int part);           // to see where two cores differ, see coop_session.cpp
void coop_link_quality(int bars);            // 0..3 for the antenna picture of the original, -1 = none. Display only

// ---------------------------------------------------------------- for the hooks in the game and platform code
extern int coop_mode;       // CoopMode
extern int coop_players;
extern int coop_own;        // the view of this core
extern int coop_linked;     // the wireless link is replaced by the direct one
uint32_t coop_first_kind(void);  // scene after start-up. 4 = title
uint32_t coop_link_start(void);
uint32_t coop_link_share(const void *own_record);
uint32_t coop_link_stop(void);
int coop_link_bars(void);
extern int32_t coop_search_wanted; // PC, original menus: a page looks for another DS now
extern int32_t coop_search_turn;     // gElapsedFrames when the original last searched for another DS
int coop_link_is_child(void);     // connected and not the first player: the screens of the second console
uint32_t coop_seed(void);
void coop_link_opponent(void);    // the name on the result screen
// coop_minigames.cpp
int coop_minigames(void);         // 1 while several consoles play the minigames
uint32_t coop_minigames_share(void *own_record);


// Campaign, coop_campaign.cpp and coop_player.cpp. All do nothing unless coop_mode is COOP_CAMPAIGN.
extern CoopRules coop_rules;
extern int coop_menu_player;      // whose buttons the pause menu follows
void coop_music_reset(void);      // coop_music.cpp: a new level
int coop_music_of(int slot);      // 1 = this player's star, mega mushroom and end are heard here
int coop_music_stopped(void);     // 1 = nobody plays any more: no new music of the level
int coop_music_first(int slot);   // 1 = nobody else does the same already
extern int coop_hash_beat;        // tests: the beat counts for coop_hash
void coop_music_together(void);   // something starts for everybody now
void coop_music_level(void);      // the level begins
void coop_music_step(void);
void coop_music_beat(void);
int coop_voices(void);            // loads the voices of both brothers. 0 = not in co-op
void coop_voices_reset(void);     // the console starts anew: nothing is loaded
int coop_voice(int slot, uint32_t sound);   // a player is about to make this sound. 1 = he is a Toad, and the display has his own voice for it
extern int coop_voice_pitch;      // so much higher is the next sound, in 1/64 of a half tone: the DS has no voice for a Toad, a brother's stands in
void coop_voice_over(void);          // the sound that coop_voice() was asked for has been started
extern int coop_voice_tracks, coop_voice_silent;   // which tracks of that sound are the voice, and which are not played
void coop_voice_start(int slot, uint32_t sound, const void *position);   // the same for a voice that somebody else starts: the fish that eats him, the map
void coop_voice_step(void);       // once per step
int coop_voice_list(int32_t *out, int max);   // rows of 2 for the display: voice | Toad << 8 | slot << 16, steps ago
extern int toad_quiet;            // per PC, not part of the game: the display plays the voices of the Toads
int coop_campaign(void);          // 1 while several play the campaign
uint32_t coop_buttons(uint32_t player);
int coop_touch(uint32_t player, void *record);  // fills the touch part of a SharedRecord
void coop_level_start(uint8_t *mask, uint8_t *first_character, uint8_t *second_character);
void coop_focus(void *process);   // before a thing of the level works: "the player" is the nearest one for it
void coop_unfocus(void);
int coop_rules_slots(void);       // number of players for rules that differ in Mario vs. Luigi: 1 in the campaign
int coop_limit_slots(int slot);   // bits of the players whose camera gets a limit that is set for this one
int coop_purse(int slot);         // whose lives, coins and score
void *coop_zone_player(int which, int zone);  // things that know two players: 0 = the first of them, 1 = the second
extern int coop_toad_in_shell;      // the player that is drawn now lies inside his blue shell (coop_toad.cpp)
void coop_toad_banner(void *tiles); // the banner of the goal was put into the memory of the sprites: with the name of a Toad if he took the flag
extern int solo_look;               // the campaign alone: 0 = one of the brothers, 1 = Yellow Toad, 2 = Blue Toad (sys_start.cpp)
// Who each player of the campaign is: 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad. Usually the first is the brother the game was begun with, the
// second the other one, then the Toads. Everybody can ask for another one (coop_who_wish); nobody gets one that somebody else has.
int coop_figure(int slot);
int coop_usual_figure(int slot);    // without any wish
int coop_look(int slot);            // 0 = one of the brothers, 1 = Yellow Toad, 2 = Blue Toad: what hw_paint wants
int coop_wanted_body(int slot);     // whose body, movements and voice he gets when the next level begins: 0 Mario, 1 Luigi
int coop_body(int slot);            // and the one he has now
void coop_who_wish(int slot, int further, uint32_t here);   // he asks for the figure that is so many further than his usual one. here: bits of who plays
void coop_who_reset(void);
void coop_faces(void);              // in every step: which Toad's face stands for which brother's on the DS panels (gfx2d_faces)
extern uint8_t coop_who[COOP_MAX_PLAYERS];    // 1 + figure, 0 = the usual one. Part of the game's memory
extern uint8_t coop_who_asked[COOP_MAX_PLAYERS];
extern int hw_paint;                // the 3D pictures: 1 = this is player 3, 2 = player 4 (core/hw/hw.h, coop_toad.cpp)
int coop_zoom(int slot);                  // how far back the picture of all goes, 0x1000 = not at all
void coop_view_exact(int slot, int *left, int *top);  // the corner of that picture with its fractions. The game cuts them off, and the picture trembles
int coop_looks_ahead(int slot, int ahead);  // how far the picture looks ahead (tile_map_view_ov000.cpp)
int coop_height_exact(int slot);           // 1 = its height is counted with fractions, too (tile_map_view_ov000.cpp)
extern int coop_view_nudge[2];            // so much they were added to: the ground is drawn by registers of its own (display_and_geometry_init.cpp)
int coop_view_of(int slot);         // whose view shows this player: with one picture for all the first one's
int coop_water_now(void);           // whose water counts for what is done now
int coop_water_slot(int rect);      // the player who stands for this room: the first one in it
void coop_water_spread(int rect, int liquid);  // the water of this room has moved: for all in it. liquid as in gSurfaceInitValueBySlot, -1 = as it was
void coop_water_enter(int slot, int sea);      // a player comes into a room, sea: all of it is under water
void coop_sea(int rect);            // this room is under the sea
int coop_own_cameras(void);         // 1 = the campaign with a camera for each player
int coop_draws_for_both(void);      // 1 = a camera each, and the game draws now: what one of the two sees is drawn by both
int coop_panel(int slot);           // 1 = the lower screen of this console is the one of this player: the campaign has one for all
int coop_together(void);           // 1 while others are in the same level: together at home or online, or as visitors of an open game
void coop_flag_place(int x, int y); // where the flag of the castle beside this place of the level (dots, y down) goes up
int coop_slots(void);               // how many can own something: 2 as in the original, or the players of the campaign
int coop_nobody(void);              // whose it is when nobody did it: 3 as in the original, 7 when that is the fourth player
int coop_in_rect(int rect);        // 1 = one of the players of this level is in this part of it (what the original asks for two)
int coop_others_play(int slot);   // 1 = another player is still in the level
void coop_view_center(int slot);
void coop_views_shared(void);
void coop_go_back(int by);       // one picture: everybody in it and the picture itself that far to the left, in a corridor that repeats itself
int coop_player_plays(void *player);    // alive and in control of the level's rules, not floating back
void coop_show_floating(void *object);
int coop_player_returns(void *player);  // floating back
int coop_in_room(int slot);             // does he keep the things of the room he is in? Not an empty place of an open game
int coop_player_numbers(int slot, int32_t *out);  // tests: the 33 numbers that coop_hash_part looks at, with his view
void coop_voices_card(void);             // the card of a level is shown
void coop_voices_start(int slot, int frame, const void *position);  // after a turn in the level: the others speak, too
void coop_all_look_on(void);             // the Toad of a house shows what there is
int coop_player_carried(void *player);  // held up by another player
// Scenes with a boss are written for one player, often for the first one. The player who is in the scene: this one, or the
// other one when he is not in the level now.
void *coop_scene_player(void *player);
void *coop_near_player(void);           // the first player in the original, the nearest one in the campaign for several
int coop_gets_prize(int slot, void *finder);  // 1 = the red coins are complete, and he gets a prize of his own: everybody who plays in the part of the finder
void coop_nobody_moves(void *first);     // a boss comes: he and everybody in the same room let go of the buttons for this step
void coop_all_startled(void *player);    // he is startled by a boss: the others who wait, too
int coop_scene_over(void *player);      // the scene is over: all who waited go on. 0 = not the campaign for several
void coop_let_out(int slot);            // what held him still has gone away
int coop_arms_up(void *player);         // holds another player over the head
// How the two stand to each other, for the picture: 6 numbers per player. 0 role (1 lifts or throws, 2 is held), 1 steps since he
// was picked up, 2 steps since the throw began or -1, 3 on the ground, 4 speed (4096 = 1 pixel per step), 5 ducks
enum { COOP_CARRY_NUMBERS = 6 };
int coop_carry_list(int32_t *out);      // returns the number of players, 0 = nobody carries
void *coop_player_object(int slot);
void coop_after_player(void *player);
int coop_hops_out(void *player);         // he has fallen into a pit: 1 = he is seen once more
int coop_falls_free(void *player);
int coop_edges(int slot, int32_t x, int32_t *edges);   // 1 = he is at the edge of the picture of all, and it holds him: its left and right border
int coop_holds(int slot);         // steps that the edge has held him back
void coop_travel(void *player);   // through a pipe or door to another place of the same level
void coop_trip_reset(void);       // a new level
void coop_watch(int slot);         // a camera each: who has no life left watches a friend
void coop_trip_step(void);        // once per step: the picture goes along when the first player is not there
void coop_in_pipe(void *player, int lies);     // he sits in the pipe he will come out of. lies: it lies on its side
int coop_waits_at_door(void *player);          // 1 = somebody else comes out of the same door before him
int coop_door_stays_open(void *player);        // 1 = somebody comes after him, who closes it
int coop_one_place(int entrance);              // 1 = all begin in the same place there: doors, vines, pipes
int coop_first_there(void *player);            // 0 = he only comes after another one, after coop_in_pipe
int coop_others_arrive(void);     // 1 = somebody still comes out of a pipe: a platform that starts under the first one waits
int coop_waits_inside(void *player);           // 1 = the one before him is not out yet
void coop_stands_beside(void *player);  // the level begins: he gets a place of his own beside the first one
void coop_nobody_follows(void *player);   // he went into a passage that is shut after him
int coop_waits_in_pipe(void *player);     // 1 = the first one waits in the pipe for the others
int coop_pipe_stops_nobody(int slot);     // 1 = the world goes on while he goes into a pipe
// The flag, coop_goal.cpp. Returns 0 when it is not the campaign for several
int coop_goal_begin(int first, int32_t x, int32_t bottom, int32_t top, int broken);
int coop_goal_on(void);                    // somebody has the flag
int coop_goal_goes_on(int slot);          // this other player may still come to the pole
int coop_pole_below(void *player);        // he slides down the pole onto somebody: 1 = and goes on with him, 2 = who has arrived
int coop_goal_award(int slot, int32_t *x, int32_t *y);
int coop_goal_waits(int slot);            // this first one still holds the pole for the others
void coop_squash(int slot, void *scale);  // somebody has jumped on his head: the figure is pressed together for a moment, only in the picture
void coop_goal_after_player(void *player);
int coop_contact(void *first, void *second);
uint32_t coop_bot(int player);     // buttons of a simple test player, coop_bot.cpp
uint32_t coop_bot_grab(int player, uint32_t seed);  // one who picks up and throws the other all the time
// held, nobody, clock: longest time in steps that a player was held still, that nobody played, that the level's clock stood
// inside: longest time in steps that an enemy stood in somebody who could be hurt, and nothing happened
// safe: longest time in steps that nothing could hurt somebody who plays and is not carried, safe_why: bits, see coop_bot_check
typedef struct CoopGrabCount { int32_t picked, released, walls, x, y, frame, held, nobody, clock, still, safe, safe_why, safe_who, safe_frame, inside, inside_who, inside_kind, inside_frame; } CoopGrabCount;
uint32_t coop_bot_memory(void *memory);   // needs so many bytes, set to 0, before the first bot. Starts with nothing of the game
const CoopGrabCount *coop_bot_count(void);
void coop_bot_check(void);
int coop_bot_area(void);                // tests: number of the area in the level, -1 = none
int coop_bot_go(int area, int entry);  // tests: through a door to another area of the same level, by the game's own way
int coop_bot_kill(int slot);            // tests: this player loses a life now
void coop_bot_place(int slot, int x, int y);   // tests: he stands here
void coop_bot_hurry(void);              // tests: the time is almost up
int coop_bot_turned(void);
int coop_bot_created(int i, int *what);
void coop_bot_red_coins(void);    // tests: seven of the eight are taken, the next one is the last
void coop_bot_flag(int flag);     // tests: a switch of the level, by the number that its things have in the level file
void coop_bot_turn(void);         // the room is turned over, as by the switch in World 8
void coop_bot_stop(void);               // tests: everything in the level stands still, and nobody ends it
int coop_bot_stopped(void);             // tests: which kinds of things of the level stand still
void coop_bot_power(int power);         // tests: what both wear when the next level starts

#ifdef __cplusplus
}
#endif
#include "visit.h"   // visitors in a running game
