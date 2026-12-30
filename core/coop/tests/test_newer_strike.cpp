#include "../newer_strike.h"

static bool patched;
bool newer::layout119() { return patched; }

int main() {
    const unsigned short tiles[16] = {57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72};
    const int items[16] = {15, 0, 1, 7, 2, 4, 10, 31, 15, 15, 15, 15, 15, 15, 15, 15};
    for (int layout = 0; layout < 2; ++layout) {
        patched = layout != 0;
        for (unsigned code = 0; code < 256; ++code) {
            const unsigned index = code & 63;
            const bool extra = patched && index == 53;
            unsigned short tile = 999, broken = 999;
            unsigned item = code;
            if (newer::brick_strike(item, tiles, items, tile, &item) != (index < 16 || extra)) return 1;
            if (newer::brick_strike(code, tiles, items, broken) != (index < 16 || extra)) return 2;
            if (broken != tile) return 3;
            if (index < 16) {
                if (tile != tiles[index] || item != unsigned(items[index])) return 4;
            } else if (extra) {
                if (tile != 0 || item != 11) return 5;
            } else if (tile != 999 || item != code) return 6;
        }
        for (unsigned seat = 0; seat < 4; ++seat) {
            const unsigned base = 0x80800020 | (seat << 16);
            for (int power = 0; power <= 5; ++power) {
                const bool mushroom = patched && (power == 0 || power == 4);
                if (newer::block_item(base | 11, power) != (mushroom ? base : base | 11)) return 7;
                if (newer::block_item(base | 2, power) != (base | 2)) return 8;
            }
        }
    }
    return 0;
}
