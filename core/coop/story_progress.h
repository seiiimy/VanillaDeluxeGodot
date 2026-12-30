#pragma once
// Extra data lives after DS block 17, outside every DS file. The network uses
// a temporary chip. Never install it as a personal save. See StoryProgress.gd.
#include <stdint.h>
namespace Story {
enum { BASE = 18 * 128, STRIDE = 208, CELLS = 8 * 25, SNAPSHOT = BASE + 256, BYTES = 584 };
enum { NORMAL = 8, SECRET = 16, STANDARD_ROUTE = 32, MINI_ROUTE = 64 };
// Cannon nodes have one fixed destination per campaign and no castle
// branches. Their high three bits store the zero-based destination (4..7).
enum { CANNON = 128, DEST_SHIFT = 5 };
// Drop-in guests never own the host chip. Collect just this simulation
// tick's events in its scheduler record. Reruns replace predicted events.
// The pointer is set only around a live scheduled step, never replay catch-up.
struct VisitEvent {
    unsigned seats, partners;
    uint8_t cell, bits, campaign;
    uint8_t file[BYTES];
};
inline VisitEvent *&visit_event() {
    static VisitEvent *active = 0;
    return active;
}
inline void visit_snapshot(const void *slot, uint8_t campaign) {
    VisitEvent *e = visit_event();
    if (!e) return;
    const uint8_t *data = static_cast<const uint8_t *>(slot);
    for (int i=0; i<BYTES; ++i) e->file[i] = data[i];
    e->file[4] |= 1;
    e->campaign = campaign;
}
inline bool tagged(const uint8_t *p, char type) {
    return p[0] == 'V' && p[1] == 'D' && p[2] == type && p[3] == '1';
}
inline void begin(uint8_t *chip) {
    uint8_t *p = chip + BASE;
    for (int i = 0; i < STRIDE; ++i) p[i] = 0;
    p[0] = 'V'; p[1] = 'D'; p[2] = 'N'; p[3] = '1';
}
// Keep the result of this attempt even when the host already had all three coins.
inline void earn(uint8_t *chip, unsigned world, unsigned course, unsigned coins, bool secret, unsigned route = 0) {
    if (world >= 8 || course >= 25) return;
    const unsigned award = (coins & 7) | (secret ? SECRET : NORMAL) | route;
    if (VisitEvent *e = visit_event()) {
        e->cell = (uint8_t)(world*25 + course);
        e->bits |= award;
    }
    if (!tagged(chip + BASE, 'N')) return;
    chip[BASE + 8 + 25 * world + course] |= award;
}
inline void publish(uint8_t *chip, int &writes, const void *slot) {
    if (!tagged(chip + BASE, 'N')) return;
    const uint8_t *data = static_cast<const uint8_t *>(slot);
    for (int i = 0; i < BYTES; ++i) chip[SNAPSHOT + i] = data[i];
    chip[SNAPSHOT + 4] |= 1;
    chip[BASE + 4] = 1;
    ++writes;  // ahead.cpp exposes only the last frame for which all inputs are known
}
inline uint8_t earned(const uint8_t *chip, unsigned slot, unsigned world, unsigned course) {
    if (slot >= 3 || world >= 8 || course >= 25) return 0;
    const uint8_t *p = chip + BASE + slot * STRIDE;
    if (!tagged(p, 'P')) return 0;
    unsigned check = 0;
    for (unsigned i = 0; i < CELLS; i++) check = (check * 31 + p[8 + i]) & 65535;
    if (check != (unsigned)(p[4] | (p[5] << 8))) return 0;
    return p[8 + world * 25 + course];
}
// DS-style file management and the Deluxe menus must manage the same records.
// Never change an unrecognized extension on a player-provided chip.
inline void move_record(uint8_t *chip, unsigned dest, unsigned src = 3) {
    if (dest >= 3 || src == dest) return;
    uint8_t *out = chip + BASE + dest * STRIDE;
    const uint8_t *in = src < 3 ? chip + BASE + src * STRIDE : 0;
    if (in && !tagged(in, 'P')) in = 0;
    if (!tagged(out, 'P')) {
        if (!in) return;
        for (int i = 0; i < STRIDE; ++i) if (out[i] != 0 && out[i] != 255) return;
    }
    for (int i = 0; i < STRIDE; ++i) out[i] = in ? in[i] : 255;
}
} // namespace Story
