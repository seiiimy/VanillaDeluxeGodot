#include "../newer_camera.h"

int main() {
    using namespace newer;
    VerticalFocus focus{};
    // 2-3 cannon flight, then the two stops on either side of the shaft.
    CameraRider pair[] = {{0, 2560, -882, true}, {2, 2569, -1168, false}};
    if (focus.target(pair, 2, 2564, -1025, 256, 192, 286) != -882) return 1;
    pair[0] = {0, 2629, -928, false};
    const auto snapshot = focus;
    pair[1].launched = true;
    if (focus.target(pair, 2, 2599, -1048, 256, 192, 240) != -928) return 2;
    focus = snapshot;
    if (focus.target(pair, 2, 2599, -1048, 256, 192, 240) != -928) return 3;
    // The original midpoint is preserved when the view fits, including
    // at the exact boundary and when zoom increases the visible height.
    for (int spread = 0; spread <= 192; ++spread) {
        const int midpoint = -928 - spread / 2;
        pair[1].y = -928 - spread;
        if (focus.target(pair, 2, 2599, midpoint, 256, 192, spread) != midpoint || focus.seatPlusOne) return 4;
    }
    pair[1].y = -1168;
    if (focus.target(pair, 2, 2599, -1048, 342, 256, 240) != -1048) return 5;
    if (focus.target(pair, 2, 2599, -1048, 256, 192, 240) != -1168) return 6;
    if (focus.target(pair, 1, 2629, -928, 256, 192, 0) != -928 || focus.seatPlusOne) return 7;
    // A split with a visible middle rider keeps its existing framing.
    CameraRider group[] = {{0, 0, 160, true}, {1, 300, 0, false},
                           {2, 300, -160, false}, {3, 300, -160, false}};
    if (focus.target(group, 4, 200, 0, 256, 192, 320) != 0 || focus.seatPlusOne) return 8;
    group[1].y = -160;
    if (focus.target(group, 4, 200, 0, 256, 192, 320) != 0) return 9;
    // A normal jump over a teammate should not start a cannon transition.
    focus = {};
    pair[1].launched = false;
    if (focus.target(pair, 2, 2599, -1048, 256, 192, 240) != -1048 || focus.seatPlusOne) return 10;
    // The left edge used to leave the camera at 1165 while the lift
    // rose past 944. Both edges must use the same clear column.
    for (int y = 1344; y >= 939; --y) {
        for (int x = 2408; x <= 2552; x += 72)
            if (liftProbeX(x, y, 256, 824, 2608, 1536) != 2480) return 11;
    }
    if (liftProbeX(2399, 1100, 256, 824, 2608, 1536) != 2399 ||
        liftProbeX(2560, 1100, 256, 824, 2608, 1536) != 2560 ||
        liftProbeX(2408, 1345, 256, 824, 2608, 1536) != 2408 ||
        liftProbeX(2408, 1100, 256, 824, 2608, 1600) != 2408) return 12;
    return 0;
}
