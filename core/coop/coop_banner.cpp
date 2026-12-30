// "Toad Clear": the DS game has its goal banner for Mario and for Luigi only. When a Toad took the flag his name is put in the place of the
// other one, in the game's own letters: a black edge, and one colour for each line of dots. The "a" is the one out of the word beside it.
#include "coop.h"
#include "types.h"
#include "main/slot_players.h"
#include "ov000/reactive_object.h"

namespace {
enum { WIDE = 224, HIGH = 32, NAME = 114, A_FROM = 176, A_WIDE = 19, FIRST = 14 };   // the banner in dots, where the name ends, the "a" of "Clear"

u8 *dot(u8 *tiles, s32 x, s32 y, s32 *half) {     // three squares of 64 x 32 and one of 32 x 32, 16 colours
    const s32 part = x >> 6, across = part < 3 ? 8 : 4, in = x & 63;
    *half = (x & 1) * 4;
    return tiles + part * 1024 + ((y >> 3) * across + (in >> 3)) * 32 + (y & 7) * 4 + ((x & 7) >> 1);
}
s32 get(u8 *tiles, s32 x, s32 y) { s32 half; const u8 *p = dot(tiles, x, y, &half); return *p >> half & 15; }
void put(u8 *tiles, s32 x, s32 y, s32 colour) { s32 half; u8 *p = dot(tiles, x, y, &half); *p = (u8) ((*p & ~(15 << half)) | colour << half); }

BOOL ring(s32 x, s32 y) {                         // 19 x 19 dots, with its corners cut and a small hole
    if (x < 0 || x > 18 || y < 0 || y > 18) return FALSE;
    const s32 dx = x < 9 ? 9 - x : x - 9, dy = y < 9 ? 9 - y : y - 9;
    return dx + dy <= 13 && !(dx <= 1 && dy <= 2) && !(dx <= 2 && dy <= 1);
}
BOOL filled(s32 letter, s32 x, s32 y) {           // y: line of the banner, capital letters stand from 2 to 27
    switch (letter) {
        case 0: return x >= 0 && x < 22 && y >= 2 && y < 10 || x >= 7 - (y > 18) && x < 15 + (y > 18) && y >= 2 && y < 28;
        case 1: return ring(x, y - 9);
        case 3: return ring(x, y - 9) || x >= 11 && x < 19 && y >= 2 && y < 28;
    }
    return FALSE;
}
}  // namespace

extern "C" void coop_toad_banner(void *at) {
    if (coop_campaign() ? coop_look(gSharedSlotIndex) == 0 : solo_look == 0) return;
    static const s32 kPlace[4] = {FIRST, FIRST + 22, FIRST + 43, FIRST + 65};
    u8 *tiles = (u8 *) at;
    static u8 name[HIGH][NAME];
    for (s32 y = 0; y < HIGH; y++) for (s32 x = 0; x < NAME; x++) name[y][x] = 0;
    for (s32 y = 0; y < HIGH; y++)
        for (s32 x = 0; x < NAME; x++) {
            BOOL in = FALSE;
            for (s32 l = 0; l < 4; l++) {
                if (l != 2) in |= filled(l, x - kPlace[l], y);
                else if (x >= kPlace[2] && x < kPlace[2] + A_WIDE) in |= get(tiles, A_FROM + x - kPlace[2], y) > 1;
            }
            name[y][x] = in;
        }
    // which colour a line has: the one of the letter C beside it
    for (s32 y = 0; y < HIGH; y++) {
        s32 colour = 0;
        for (s32 x = NAME; x < WIDE && colour < 2; x++) colour = get(tiles, x, y);
        for (s32 x = 0; x < NAME; x++) {
            BOOL edge = FALSE;
            for (s32 b = -3; b <= 2 && !edge; b++)
                for (s32 a = -2; a <= 2; a++) {
                    if ((a == 2 || a == -2) && (b == -3 || b == 2)) continue;
                    if (y + b >= 0 && y + b < HIGH && x + a >= 0 && x + a < NAME && name[y + b][x + a]) edge = TRUE;
                }
            put(tiles, x, y, name[y][x] ? (colour > 1 ? colour : 3) : edge ? 1 : 0);
        }
    }
}
