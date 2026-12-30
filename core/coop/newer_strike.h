#pragma once
#include "newer.h"

namespace newer {
// The original 16-element tables share a fixed address layout on the DS.
// Restore the observed result for the extra 1.19 brick without reading
// adjacent data, which need not even be in the same order on the host.
template <class Tile, class Item, unsigned Count>
inline bool brick_strike(unsigned code, const Tile (&tiles)[Count], const Item (&items)[Count],
                         Tile &tile, unsigned *content = 0) {
    const unsigned index = code & 0x3f;
    if (index < Count) {
        tile = tiles[index];
        if (content) *content = items[index];
        return true;
    }
    if (index != 0x35 || !layout119()) return false;
    // Overlay 0 loads 0 at 020C207A and 002C002B at 020C21C4.
    // Only the low five item bits enter the bumped block's parameters.
    tile = 0;
    if (content) *content = 11;
    return true;
}

// The 1.19 normal item spawn at 020D07B4 converts a Hammer to a Mushroom
// for small and mini players, preserving direction, owner and movement.
inline unsigned block_item(unsigned params, int requestedPower) {
    if ((params & 15) == 11 && (requestedPower == 0 || requestedPower == 4) && layout119())
        return params & ~15u;
    return params;
}
}
