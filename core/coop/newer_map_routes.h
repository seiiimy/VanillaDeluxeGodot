#pragma once

#include "ov008/common.h"

namespace newer {
namespace map119 {

// All indices are zero-based. The World 5 cannon leads to World 6.
// Completing the castle leads to World 7, even with the Mini power-up.
inline int after_castle(int world) {
    const int destinations[] = {1, 2, 3, 4, 6, 7, 7, 7};
    return unsigned(world) < 8 ? destinations[world] : 7;
}

// 1.19 changes the camera targets without changing the exit/path masks.
// E03's supplied target is 25 on a 24-node map. Keep the original target
// (the next course) there instead of reading beyond the position array.
inline int reveal_focus(int world, int course, int exit, int fallback) {
    if (world == 0 && course == 12) return 13;
    if (world == 4 && course == 8 && exit == 0) return 9;
    return fallback;
}

// Keep the stock map tables intact. Both the playable cursor and the
// cutscene cursor read these pointers throughout the lifetime of the scene.
struct ActiveRoutes {
    WorldMapNode nodes[25];
    u8 *scripts[5];
    u8 travel[20];

    void select(int world, WorldMapNode *&current, int count, u8 **&pairs) {
        if (world != 5 && world != 7) return;
        if (count < 12 || count > 25) return;
        for (int i = 0; i < count; ++i) nodes[i] = current[i];
        current = nodes;

        // The second tower in each world is a regular course. Keep its
        // original area and save node, and remove the tower entry animation.
        const bool sixth = world == 5;
        WorldMapNode &course = nodes[sixth ? 8 : 11];
        course.mKind = sixth ? 5 : 9;
        course.mBits &= ~WORLD_MAP_NODE_BIT_THIRD_SCRIPT;
        if (sixth) {
            nodes[10].mKind = 6;
            nodes[11].mKind = 7;
        }

        // Join the two existing travel scripts across the former tower.
        // Preserve departure, start-of-run and castle arrival flags. The
        // 1.19 W8 animation visits segment 11 twice before entering the castle.
        const int index = sixth ? 1 : 2;
        for (int i = 0; i < (sixth ? 4 : 5); ++i) scripts[i] = pairs[i];
        int pos = 0;
        for (int i = 0; i < (sixth ? 8 : 12); ++i) travel[pos++] = pairs[index][i];
        if (!sixth) {
            travel[pos++] = 11;
            travel[pos++] = 0;
        }
        for (int i = 2; i < (sixth ? 14 : 6); ++i) travel[pos++] = i == 3 ? 0 : pairs[3][i];
        travel[18] = 0xff;
        travel[19] = 0;
        scripts[index] = travel;
        pairs = scripts;
    }
};

} // namespace map119
} // namespace newer
