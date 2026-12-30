#pragma once

namespace newer {
// H12_1's lift passes between two overlapping scroll regions. At its
// edges the vertical probe can hit a filled boundary column and retain
// the old camera limit. Probe the open middle of the lift instead, so
// the upper warp comes into view and activates. Keep horizontal bounds
// and player collision at the real position.
inline int liftProbeX(int x, int y, int left, int top, int right, int bottom) {
    if (left == 256 && top == 824 && right == 2608 && bottom == 1536 &&
        x >= 2400 && x < 2560 && y >= top && y <= 1344)
        return 2480;
    return x;
}

struct CameraRider {
    int slot, x, y;
    bool launched;
};

// In a tall shaft the vertical midpoint can put the entire group outside
// the picture. Retain the launch seat while the split lasts, including
// after landing. Only a seat number needs to be saved for rollback.
struct VerticalFocus {
    int seatPlusOne;

    int target(const CameraRider *riders, int count, int centerX, int midpoint,
               int width, int height, int spread) {
        const int previous = seatPlusOne;
        seatPlusOne = 0;
        if (count < 2 || height <= 0 || width <= 0 || spread <= height) return midpoint;
        const CameraRider *best = 0;
        int bestRank = -1, bestDistance = 0;
        for (int i = 0; i < count; ++i) {
            const CameraRider &p = riders[i];
            if (p.x < centerX - width / 2 || p.x > centerX + width / 2) continue;
            const int distance = p.y > midpoint ? p.y - midpoint : midpoint - p.y;
            // Keep ordinary framing if another rider is still in view.
            if (distance < height / 2) return midpoint;
            const int rank = p.slot + 1 == previous ? 2 : p.launched ? 1 : 0;
            if (rank > bestRank || (rank == bestRank &&
                (distance < bestDistance || (distance == bestDistance && p.y > best->y)))) {
                best = &p;
                bestRank = rank;
                bestDistance = distance;
            }
        }
        // Ordinary high jumps briefly leave the feet of both players just
        // outside the frame. Moving the camera there changes their wall
        // collisions. Only a launch can start this special framing.
        if (!best || !bestRank) return midpoint;
        seatPlusOne = best->slot + 1;
        return best->y;
    }
};
} // namespace newer
