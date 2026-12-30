#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

// Return bytes required (out == NULL), bytes written or zero on error.
// Provide separate, non-overlapping buffers and verify the final image
// against the campaign manifest before mounting or persisting it.
uint32_t vd_apply_patch(const uint8_t *base, uint32_t base_size,
                        const uint8_t *patch, uint32_t patch_size,
                        uint8_t *out, uint32_t room);

// DS bus addresses are 32-bit values. The API returns full host pointers
// only for complete ranges in the mapped blocks. No pointer truncation.
uint8_t *vd_memory_range(uint32_t address, uint32_t bytes);
uint32_t vd_bus_address(const void *data, uint32_t bytes);
// Mount a verified, immutable A2DE image. The caller owns its storage
// until successful replacement or unmount. These three host operations
// are available only while the frame session is stopped. Mount checks
// filesystem structure, not game identity beyond the four-byte code.
int vd_rom_mount(const uint8_t *data, uint32_t size);
int vd_rom_unmount(void);
// Read a NitroFS path, clamping at EOF. Pass NULL and size 0 for the
// remaining byte count. Returns -1 on error. Use a separate output buffer.
int32_t vd_rom_read_file(const char *path, uint32_t offset, void *dst, uint32_t size);

// Campaign area resources for the simulation thread. A flat index of 0
// selects the first area. The caller receives copies, never engine pointers.
// Open, inspect or close between frames or from the native game entry.
typedef struct {
    uint32_t world, course, area, players; // one-based numbers
    uint32_t records[14], tile_count;
    uint32_t seconds, entry, rectangle, zoom;
    int32_t left, top, right, bottom; // pixels
    int32_t x[4], y[4]; // signed 20.12 game coordinates
} VDCourseStart;
typedef struct {
    uint32_t kind, tile_x, tile_y, flags, parameter, rectangle;
} VDCourseObject;
typedef struct {
    uint16_t kind, x, y, width, height;
} VDCourseTile;
int vd_course_open(uint32_t flat_index, uint32_t players, VDCourseStart *out);
// A transition can request an exact entry ID. Unknown IDs fail without
// replacing the previous area. The default call follows the game's
// first-record fallback when the header ID is absent.
int vd_course_open_entry(uint32_t flat_index, uint32_t players, uint32_t entry, VDCourseStart *out);
// A row in the current entrance table. Positions are in map pixels.
// A target is a resource link, not proof that an exit is unlocked.
typedef struct {
    uint32_t id, x, y, rectangle, kind, flags;
    uint32_t world, course, area, flat, entry;
} VDCourseLink;
int vd_course_link(uint32_t index, VDCourseLink *link);
int vd_course_follow(uint32_t index, VDCourseStart *out);
int vd_course_object(uint32_t index, VDCourseObject *out);
int vd_course_tile(uint32_t index, VDCourseTile *out);
// Expand the current area's static foreground using the game's tile writer.
// Returns the number of populated pages, or zero on failure. A failed build
// invalidates the previous map. Query by 16px cell, -1 if out of range.
uint32_t vd_course_build_map(uint32_t seed);
// Empty scripts do nothing. References into the native offset buffer's
// zero-filled tail execute script zero and count as fallbacks.
uint32_t vd_course_map_skipped(void);
uint32_t vd_course_map_fallbacks(void);
int32_t vd_course_map_cell(uint32_t column, uint32_t row);
// Evaluate a logical tile from vd_course_map_cell in the current area.
// Pass NULL for the initial state. Giant bits 0..3 correspond to seats.
typedef struct {
    uint64_t flags;
    uint8_t timer_id, alternate, giant_slots;
} VDTerrainState;
int vd_course_tile_flags(uint32_t tile, const VDTerrainState *state, uint32_t *out);
// Record a hit on a counted brick. Returns zero for other tiles. The result
// is zero while the timer runs. On expiration bit 15 is set and the low
// byte contains the prior hit count. Call vd_actors_step once per game tick.
int vd_course_counted_strike(uint32_t column, uint32_t row, const VDTerrainState *state, uint32_t *result);
// Optionally include the current view's static scenery in subsequent draws.
// Return bits 1 and 3 for the available BG1 and BG3 layers, or -1 on error.
int vd_course_load_scenery(void);
// Configure main BG2 for the next frame. Camera coordinates are pixels,
// increasing right and down. Uses main VRAM banks A and E.
int vd_course_draw_map(uint32_t left, uint32_t top);
void vd_course_close(void);

// Native countdown process. Positions use 20.12 game coordinates. A zero
// parent creates a root, owner is -1 or seat 0..3. IDs expire at deletion.
typedef struct {
    uint32_t parent, parameter, remaining, lifecycle;
    int32_t owner, x, y;
} VDCountdown;
uint32_t vd_countdown_create(uint32_t parent, uint32_t parameter, int owner, int32_t x, int32_t y);
int vd_countdown_read(uint32_t id, VDCountdown *out);
int vd_actor_end(uint32_t id);
// Advance the native lists once. Returns the number of live processes.
uint32_t vd_actors_step(uint8_t block_execute, uint8_t block_draw);
void vd_actors_clear(void);
// Program one of four channels with DS bus addresses and the DS control
// word. Timing 0 runs now, 1 on VBlank and 2 on visible HBlanks. A fixed
// 32-bit geometry command destination feeds the 3D engine. Timing 7 drains
// the FIFO synchronously, without repeat. Invalid modes or spans return 0.
// Repeated transfers disarm on the first unmapped span. Clear bit 31 to stop.
int vd_dma_start(uint32_t channel, uint32_t source, uint32_t target, uint32_t control);
// Compose the two DS displays into caller-owned RGBA8 buffers. Pass NULL
// for the 3D surface to render only 2D. All surfaces are 256 by 192 pixels.
// The main and sub buffers must be distinct and each hold at least pixels.
int vd_render_screens(const uint32_t *layer3d, uint32_t *main_surface,
                      uint32_t *sub_surface, uint32_t pixels);

// ARM64 only. Run one native simulation on a single calling thread. The
// trusted entry receives NULL, must yield via the SDK and must never return.
// Start resets display registers and video memory, leaving main RAM intact.
// Step advances 263 scanlines with IRQ dispatch. Pass NULL to render the
// native 3D list or supply 256x192 3D pixels to override that step's drawing.
// Negative or out-of-range touch coordinates mean release.
// Display 0 is the top, 1 the bottom. Each returned 256x192 RGBA8 buffer is
// borrowed until step or stop. Calls return zero/NULL when out of sequence.
int vd_frame_start(void (*entry)(void *));
int vd_frame_step(uint32_t pad, int x, int y, const uint32_t *layer3d);
// Campaign controllers for one frame. Supply 1..4 pads in seat order.
// Seat zero also drives the hardware keys, microphone and lower screen.
// Layout bit i selects A/B jump and X/Y run for seat i. A clear bit
// selects A/X jump and B/Y run. The single-pad call uses layout zero.
typedef struct {
    uint16_t buttons;
    int16_t touch_x, touch_y;
} VDPad;
typedef struct {
    uint16_t down, pressed, released, repeat, jump_mask, run_mask;
    int16_t touch_x, touch_y;
} VDSlotInput;
int vd_frame_step_party(const VDPad *pads, unsigned players, unsigned layouts, const uint32_t *layer3d);
// Zero-based seats. Available to the game thread after input latches
// and to the host between steps. Released touch coordinates are -1.
int vd_frame_input(unsigned slot, VDSlotInput *out);
// Vertical part of a normal, unobstructed jump. Positions and speeds
// use signed 20.12 game units. The caller supplies horizontal speed and
// handles contact and action selection. Request takeoff only on valid
// ground. A missing jump edge returns zero without advancing the state.
typedef struct {
    int32_t y, speed_y, speed_x;
    uint8_t power, stage, speed_table; // 0..6, 0..2, 0..1
} VDJump;
int vd_jump_step(unsigned seat, VDJump *state, int takeoff);
// Course object index, not a path index. Start only after the caller
// resolves boarding and checkpoint rules. One active cart per area.
// Positions and velocities use 20.12 game units. Steps consume the most
// recent frame's controller masks once. Occupied bits correspond to seats.
enum { VD_ROLLING, VD_JUMPED, VD_AIR, VD_LANDED_ON_RAIL, VD_OFF_RAIL };
typedef struct {
    int32_t x, y, vx, vy, path, node;
    uint32_t motion, owner_mask, shortened;
} VDCartPose;
int vd_course_cart_begin(uint32_t object, VDCartPose *out);
int vd_course_cart_step(unsigned occupied, VDCartPose *out);
const uint32_t *vd_frame_display(unsigned screen);
// Copy the last complete frame into a caller-owned byte buffer for the
// portable Godot image path. Layout is RGBA8, top 256x192 then bottom
// 256x192 in display order. Returns 1 on success. A missing frame, a
// short buffer or overlap with either borrowed display leaves it untouched.
enum { VD_FRAME_BYTES = 256 * 384 * 4 };
int vd_frame_copy(void *rgba, uint32_t bytes);
int vd_frame_stop(void);

// Bind a contiguous region for DS audio DMA on the simulation thread.
// The caller owns the buffer until rebinding. Rebinding resets queued audio.
// Read interleaved stereo frames on the same thread before handing off to iOS.
void vd_audio_bind(uint8_t *data, uint32_t size, uint32_t base);
void vd_audio_run(uint32_t cycles);
uint32_t vd_audio_read(int16_t *stereo, uint32_t frames);

// The fixed-size state may be included in a frame snapshot. Each of the
// four low input bits corresponds to a seat. Start with a zeroed state.
typedef struct {
    uint8_t previous, owner, next, shortened;
} VDRiders;
enum { VD_LANDED = 1, VD_CAN_JUMP = 2, VD_SHORT_JUMP = 16 };
uint32_t vd_cart_tick(VDRiders *state, unsigned held, unsigned seats, unsigned flags);

void vd_story_begin(uint8_t *save, uint32_t size);
void vd_story_credit(uint8_t *save, uint32_t size, unsigned world, unsigned course,
                     unsigned coins, unsigned secret);
#ifdef __cplusplus
}
#endif
