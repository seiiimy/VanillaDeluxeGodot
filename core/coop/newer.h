// Hooks for the native data adapter. All calls are gated by the private
// VDN2 mount marker. Keep host presentation out of simulation state.
#pragma once
struct ObjectEntry;
class Projectile;
class SlotPlayer;
namespace newer {
bool enabled();
bool layout119();
bool final_arena();
bool final_camera_x(int &center);
bool rescue_complete();
extern int credits_frame;
bool start_roll();
bool playing_roll();
bool castle_roll();
void roll_release(int requested);
bool finish_roll();
bool roll_coin();
int roll_coins();
unsigned roll_hash();
bool spawn_cannonball(int x, int y, unsigned settings);
enum TilePart { Image, Palette, Screen, Flags, Entries, Offsets };
unsigned tile_file(unsigned index, unsigned part, unsigned fallback);
void load_tile_cycle(unsigned set);
void step_tile_cycle(unsigned char *chars, bool coinPicture);
void begin_area();
void reset_dragon_coins();
struct VisitMidpoint {
    unsigned char group, subgroup, flat, entry, owner;
};
VisitMidpoint capture_midpoint();
void restore_midpoint(VisitMidpoint flag);
bool collect(const ObjectEntry *entry);
void load();
void step();
void step_end();
int boosted_speed(SlotPlayer *p);
unsigned chase_hash();
bool ride(SlotPlayer *p);
bool riding(int slot);
void ride_coins(SlotPlayer *p);
bool carry_locked(SlotPlayer *p);
void release_for_script(SlotPlayer *carrier);
bool cart_view(int &x, int &y, int width, int height);
unsigned cart_hash();
unsigned sky_hash();
bool rider_view(SlotPlayer *p, int &angle, int &scale);
void draw();
void clear_shot(Projectile *p);
void projectile(Projectile *p);
bool hammer(Projectile *p);
bool checking_throw();
bool fly(Projectile *p);
bool draw_hammer(Projectile *p);
int describe(char *out, int space);
}
