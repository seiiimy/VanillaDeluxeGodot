// Standalone deterministic controls and movement tests. No game data.
#include "../newer_cart.h"
#include <assert.h>
#undef assert
#define assert(x) do { if (!(x)) { printf("FAILED on line %d: %s\n", __LINE__, #x); return 1; } } while (0)
#include <initializer_list>
#include <stdio.h>
#include <string.h>
using namespace newer;

struct Path { int mId, mFirstPointIndex, mPointCount; };
struct Point { int mX, mY, mTargetSpeed, mDelay, mBits; };

int main() {
    assert(seat_offset(1,0) == 3 && seat_offset(3,0) == 8 && seat_offset(3,1) == -8);
    assert(seat_offset(10,1) == 8 && seat_offset(10,3) == -8);
    assert(seat_offset(13,2) == 0 && seat_offset(13,3) == -10);
    for (int i = 0; i < Seats; ++i) assert(seat_offset(15,i) == 15 - 10*i);
    for (unsigned mask = 0; mask < 16; ++mask) {
        bool crowded = mask == 7 || mask == 11 || mask == 13 || mask == 14 || mask == 15;
        assert(rider_draw_scale(mask) == (crowded ? 2560 : Unit));
    }
    Riders group{};
    for (unsigned i = 0; i < 8; ++i) {
        unsigned owner = 1u << (i % Seats);
        assert(group.press(15,15,true) == owner);
        assert(group.press(owner,15,true) == 0 && !group.released(owner));
        assert(group.press(15 ^ owner,15,true) == 0 && group.released(15 ^ owner));
        assert(group.owner == owner);
        group.land();
        assert(group.press(15 ^ owner,15,true) == 0);
        assert(group.press(0,15,true) == 0);
    }
    Path paths[] = {{7, 0, 3}, {8, 3, 2}};
    Point nodes[] = {{40, 100, 0, 0, RailTag}, {640, 100, 0, 0, 0}, {850, 100, 0, 0, 0},
                     {40, 200, 0, 0, RailTag}, {850, 200, 0, 0, 0}};
    Rails<Path, Point> r{paths, nodes, 2, 5};
    Cart c;
    const uint32_t start = 7 << 8 | 3 << 16;
    assert(!r.begin(c, 9 << 8));
    assert(!r.begin(c, start | 2));
    assert(r.begin(c, start));
    assert(r.tick(c, 2, 3) == Jumped && c.controls.owner == 2);
    Cart snapshot = c;
    assert(r.tick(c, 3, 3) == Air && c.vy == 7 * Unit - 0x400);
    assert(r.tick(c, 2, 3) == Air && c.vy == 7 * Unit - 0x800);
    assert(r.tick(c, 1, 3) == Air && c.vy == 7 * Unit - 0xc00 - 0x2000);
    int shortened = c.vy;
    assert(r.tick(c, 2, 3) == Air && c.vy == shortened - 0x400);
    assert(r.tick(c, 1, 3) == Air && c.vy == shortened - 0x800);
    int frames = 5;
    while (c.airborne && frames++ < 100) r.tick(c, 1, 3);
    assert(c.controls.owner == 0 && !c.airborne && c.y == -100 * Unit);
    assert(r.tick(c, 1, 3) == Rolling); // no re-trigger of held jump
    assert(r.tick(c, 0, 3) == Rolling);
    assert(r.tick(c, 1, 3) == Jumped && c.controls.owner == 1);
    Cart full = snapshot;
    int duration = 0;
    while (full.airborne && duration++ < 100) r.tick(full, 2, 3);
    assert(duration > frames && !full.airborne);
    assert(r.tick(full, 0, 3) == Rolling);
    assert(r.tick(full, 3, 3) == Jumped && full.controls.owner == 1);
    for (unsigned seats : {1u, 2u, 4u, 8u, 3u, 15u}) {
        Cart a = snapshot, b = snapshot;
        for (unsigned i = 0; i < 105; i++) {
            unsigned mask = (i >> 2) & 15;
            Cart before = b;
            r.tick(a, mask, seats);
            r.tick(b, ~mask & 15, seats);
            b = before;
            r.tick(b, mask, seats);
            assert(memcmp(&a, &b, sizeof a) == 0);
        }
    }
    nodes[0].mTargetSpeed = 1; // no jump section
    assert(r.begin(c, start) && r.tick(c, 1, 3) == Rolling && !c.controls.owner);
    nodes[0].mTargetSpeed = 0;
    assert(r.tick(c, 1, 3) == Rolling);
    assert(r.tick(c, 0, 3) == Rolling);
    assert(r.tick(c, 8, 15) == Jumped && c.controls.owner == 8);
    assert(r.begin(c, start | 1 | 1 << 20) && r.tick(c, 1, 3) == Jumped && c.vx < 0);
    nodes[0].mTargetSpeed = 3;
    assert(r.begin(c, start) && r.tick(c, 2, 3) == Jumped && c.vy < 0 && c.direction == -1);
    nodes[0].mTargetSpeed = 2;
    assert(r.begin(c, start) && r.tick(c, 3, 3) == Jumped && c.direction == -1 && c.vy > 0);
    nodes[0].mTargetSpeed = 0;
    nodes[0].mBits = RailTag | Loop;
    assert(r.begin(c, start | 2));
    assert(r.tick(c, 0, 3) == Rolling && c.x < 850 * Unit);
    nodes[1].mX = nodes[2].mX = nodes[0].mX;
    assert(r.tick(c, 0, 3) == Invalid);
    nodes[1].mX = 80; nodes[2].mX = 100; nodes[0].mBits = RailTag;
    assert(r.begin(c, start));
    for (int i = 0; i < 70 && c.path == 0; ++i) r.tick(c, 0, 3);
    assert(!c.airborne && c.path == 1 && c.y == -200 * Unit);
    printf("Shared vehicle passed ownership, release, tie, rearm, reverse, loops, gaps, walls, ceiling and 630 rollback frames.\n");
}
