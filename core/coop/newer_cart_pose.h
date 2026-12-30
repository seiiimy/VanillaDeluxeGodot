#pragma once
#include "newer_cart.h"
#include "fixed_arctangent.h"
#include "autoload_2/sine_table.h"

namespace newer {
template<class Track>
inline void align_rail(Cart &c, Motion motion, const Track &rail) {
    // Keep the body, riders and hubs on one pivot, including on reverse rails.
    if (motion == Rolling || motion == Landed) {
        int next = rail.neighbor(c.path, c.node, c.direction);
        if (next >= 0) {
            const auto &a = rail.point(c.path, c.node);
            const auto &b = rail.point(c.path, next);
            int dx = (int(b.mX) - a.mX) * c.direction;
            int dy = (int(a.mY) - b.mY) * c.direction;
            if (dx || dy) {
                int target = FX_Atan2Idx(dy * Unit, dx * Unit);
                int delta = (s16)(target - c.rotation);
                int rate = c.speed / ((a.mBits & 2) ? 8 : 16);
                if (motion == Landed || (delta >= -rate && delta <= rate)) c.rotation = (s16)target;
                else c.rotation = (s16)(c.rotation + (delta > 0 ? rate : -rate));
            }
        }
    }
}


inline void advance_cart_camera(int rotation, int direction, uint32_t cameraNode, int &panX, int &panY) {
    // Course angles use 0x8000 per turn, the native sine table uses 0x10000.
    int angle = cameraNode >> 16;
    angle = angle ? angle * 2 : rotation + (direction < 0 ? 0x7800 : 0x800);
    int distance = cameraNode & 0xffff;
    if (!distance) distance = 100;
    int x = distance * FX_CosIdx((u16)angle);
    int y = 0x9800 + distance * FX_SinIdx((u16)angle);
    panX += (x - panX) / 35;
    panY += (y - panY) / 35;
}
} // namespace newer
