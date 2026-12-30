// Newer 1.19 ExtraPrize (kind 18, subtype 3). Coin IDs span the whole
// course, while positions and animation belong to the current area.
#pragma once

namespace newer {
struct DragonCollection {
    unsigned mask, count;

    constexpr int take(unsigned bit) {
        if (mask & bit) return -1;
        mask |= bit;
        const int reward = 4 + count; // native score indices 1000 through 1-Up
        count = (count + 1) % 5;
        return reward;
    }
};

struct DragonCoin {
    int x, y, depth;
    unsigned bit, chimes;

    constexpr bool overlaps(int px, int py, int halfWidth, int halfHeight) const {
        // Native box scaled by 1.4 horizontally and 2 vertically.
        const int dx = px - (x + 0x9000 * 7 / 5), dy = py - (y + 0x10000);
        const int w = halfWidth + 0x7800 * 7 / 5, h = halfHeight + 0xe000;
        return dx > -w && dx < w && dy > -h && dy < h;
    }
};

struct DragonCoins {
    DragonCoin coins[16];
    unsigned count, tick;

    constexpr void add(int tileX, int tileY, unsigned settings) {
        if (count == 16) return;
        const int x = tileX * 0x10000 - 0x4000 + ((settings & 0x100) ? 0x8000 : 0);
        const int y = -tileY * 0x10000 - 0x10000 + ((settings & 0x200) ? 0x8000 : 0);
        coins[count++] = {x, y, (settings & 0x400) ? 0x200000 : 0, 1u << ((settings >> 12) & 15), 0};
    }
};
} // namespace newer
