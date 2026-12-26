// The Deluxe game mode: more power-ups on top of the original game. Off = the original, step for step. See docs/DELUXE_MODE.md.
//
// A new power is worn like the fire suit (power 2): the same hits, the same reserve box, the same doors and saves. Only what the
// buttons do differs. Everything here is part of the game's state: saved, rolled back and the same on both PCs of an online game.
#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    EXTRA_NONE = 0,       // the original fire flower
    EXTRA_ICE = 1,        // ice flower: what a ball hits is frozen, and breaks when touched
    EXTRA_PROPELLER = 2,  // propeller mushroom: a second press of jump in the air
    EXTRA_ACORN = 3,      // super acorn: glides while jump is held, run gives one more push
    EXTRA_KINDS = 4,
} ExtraPower;

// What a player in one of the new suits does right now. The display moves and sounds like the Wii U game by it.
typedef enum {
    MOVE_NONE = 0,
    MOVE_FLY,             // propeller, up
    MOVE_FLOAT,           // propeller, down with jump held
    MOVE_DRILL,           // propeller, straight down
    MOVE_GLIDE,           // acorn, jump held
    MOVE_PUSH,            // acorn, the push up in the air
    MOVE_ROLL,            // acorn, the somersault at the top of the push
    MOVE_SAIL,            // acorn, after the push: down with flapping arms, jump held
    MOVE_CLING,           // acorn, holds on to a wall
} ExtraMove;

// Sounds of the new suits. The DS has none of them: it plays the nearest one it has, unless the display has the real ones.
typedef enum {
    SOUND_THROW_ICE = 1, SOUND_FREEZE, SOUND_ICE_BREAKS, SOUND_THAW, SOUND_WEAR, SOUND_WALL_JUMP,
} ExtraSound;

extern int deluxe_quiet;            // per PC, not part of the game: the display plays the real sounds, the DS ones stay away
extern int deluxe_on;               // set before the game starts
void deluxe_reset(int on);          // new game
int deluxe_power(int slot);         // ExtraPower the player wears now
void deluxe_step(int slot);         // after a player's step

// Hooks. All do nothing when deluxe_on is 0.
int deluxe_air_move(void *player);              // in place of throwing a ball. 1 = a new movement began
int deluxe_box(int slot);                       // ExtraPower of the flower in the reserve box
int deluxe_throw_sound(int slot);               // a ball flies. 1 = no DS sound for it
int deluxe_wear_sound(int slot);                // the suit is put on. 1 = no DS sound for it
int deluxe_throws(int slot);                    // 0 = this power has no ball
void deluxe_item_created(void *item, int from_box, int slot);
int deluxe_item(const void *item);              // ExtraPower of a flower
int deluxe_item_take(void *item, void *player); // before the original gives it. 1 = done here
void deluxe_item_stored(void *item, int slot);
int deluxe_freeze(void *thing);                 // a ball hit it. 1 = it is frozen now, the original does nothing
int deluxe_frozen(void *thing);                 // 1 = it does not move in this step
int deluxe_ball_colour(int slot);               // palettes further
int deluxe_item_kind(uint32_t id);              // the same as deluxe_item, by the number of the object

void deluxe_wear(int slot, int power);           // for tests: puts the suit on
void deluxe_drop(int slot, int power);           // for tests: a flower on the player's place, -1 = the one out of his box
void deluxe_hurt(int slot);                      // for tests

// The pictures of the new items, deluxe_pictures.cpp. Made in the level's first step, in place of the Fire Flower's
struct OamSourceEntry;
int deluxe_steps(void);                          // steps since the game began
void deluxe_pictures_reset(int on);
void deluxe_pictures_step(void);
struct OamSourceEntry *deluxe_item_entries(const void *item, struct OamSourceEntry *ds);  // in the level
struct OamSourceEntry *deluxe_box_entries(int slot, struct OamSourceEntry *ds);           // on the lower screen
int deluxe_box_pixels(uint32_t *out);  // the three of the lower screen for the display, 64 x 64 each, 0xAABBGGRR. 0 = not made yet
struct OamSourceEntry *deluxe_map_entries(int slot, struct OamSourceEntry *ds);           // on the world map

// For the picture: rows of 3 numbers: what (0 player, 1 item, 2 frozen thing), its object id, ExtraPower or steps left.
// 3: a player's move: object id, ExtraMove | slot << 4 | steps since it began << 8. 4: a sound: ExtraSound | ExtraPower << 8 | slot << 16, steps ago.
int deluxe_list(int32_t *out, int max);
#ifdef __cplusplus
}
#endif
