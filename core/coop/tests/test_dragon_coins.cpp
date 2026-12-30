// Run with clang++ -std=c++14 -fsyntax-only test_dragon_coins.cpp
#include "../newer_dragon_coins.h"

namespace {
using namespace newer;

constexpr bool collection() {
    DragonCollection run{};
    DragonCoins area{};
    // The first four pickups in 2-3 are in the second area. Passing through
    // the checkpoint room and re-entering must keep the collection intact.
    area.add(35, 57, 0x0003);
    area.add(81, 44, 0x1003);
    for (int slot = 0; slot < 4; ++slot)
        if (run.take(area.coins[0].bit) != (slot ? -1 : 4)) return false;
    if (run.take(area.coins[1].bit) != 5) return false;
    area = DragonCoins{};
    area.add(81, 44, 0x1003);
    area.add(159, 55, 0x3303);
    area.add(204, 74, 0x2103);
    if (run.take(area.coins[0].bit) != -1 || run.take(area.coins[1].bit) != 6) return false;
    const DragonCollection checkpoint = run;
    if (run.take(area.coins[2].bit) != 7) return false;
    run = checkpoint;
    if (run.take(area.coins[2].bit) != 7 || run.mask != 15) return false;
    area = DragonCoins{};
    area.add(115, 44, 0x4103);
    if (run.take(area.coins[0].bit) != 8 || run.count || run.mask != 31) return false;
    if (run.take(area.coins[0].bit) != -1) return false;
    run = DragonCollection{};
    return run.take(area.coins[0].bit) == 4;
}

constexpr bool geometry() {
    DragonCoins area{};
    for (int i = 0; i < 17; ++i) area.add(20, 30, (i << 12) | 0x703);
    const DragonCoin &coin = area.coins[15];
    if (area.count != 16 || coin.bit != 0x8000 || coin.depth != 0x200000) return false;
    if (coin.x != 0x144000 || coin.y != -0x1e8000) return false;
    const int x = coin.x + 0x9000 * 7 / 5, y = coin.y + 0x10000;
    return coin.overlaps(x, y, 0x7000, 0x8000)
        && !coin.overlaps(x + 0x11800, y, 0x7000, 0x8000)
        && !coin.overlaps(x, y - 0x16000, 0x7000, 0x8000);
}
static_assert(collection(), "shared rewards, area transitions and rollback");
static_assert(geometry(), "bounded placement storage and pickup overlap");
}
