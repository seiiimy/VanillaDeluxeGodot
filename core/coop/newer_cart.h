// Native co-op controls and rail motion for a player-supplied campaign.
// Fixed-point, one transition per simulation tick. Only Cart is persistent.
// The course owns the paths and nodes. Construct a view after each restore.
#pragma once
#include <stdint.h>

namespace newer {
enum { Unit = 0x1000, Seats = 4, RailTag = 0x40, Loop = 1 };

// Compact occupied seats around the center even when a player is returning
// in a bubble. The controller bit always refers to the original player.
inline int seat_offset(unsigned occupied, int slot) {
    int before = 0, total = 0;
    for (int i = 0; i < Seats; ++i) if (occupied & (1u << i)) {
        before += i < slot;
        ++total;
    }
    if (total <= 1) return 3;
    return (total - 1 - 2 * before) * (total == 2 ? 8 : 5);
}

// A crowded cart has ten pixels per seat. Keep the feet inside the
// rim as the model shrinks. These values never feed back into physics.
inline int rider_draw_scale(unsigned occupied) {
    int count = 0;
    for (int i = 0; i < Seats; ++i) count += (occupied >> i) & 1;
    return count >= 3 ? 5 * Unit / 8 : Unit;
}

struct Riders {
    unsigned previous, owner, next;
    bool shortened;

    // Each button is a bit per seat after applying that player's layout.
    // The tie-break seat rotates for simultaneous presses. Retransmits and
    // holding through a landing cannot turn into a second jump.
    unsigned press(unsigned held, unsigned occupied, bool allowed) {
        unsigned edges = held & occupied & ~previous;
        previous = held;
        if (owner || !allowed) return 0;
        for (unsigned n = 0; n < Seats; ++n) {
            unsigned seat = (next + n) % Seats;
            if (edges & (1u << seat)) {
                owner = 1u << seat;
                next = (seat + 1) % Seats;
                shortened = false;
                return owner;
            }
        }
        return 0;
    }
    bool released(unsigned held) {
        if (!owner || shortened || (owner & held)) return false;
        shortened = true;
        return true;
    }
    void land() { owner = 0; shortened = false; }
};

struct Cart {
    Riders controls;
    int x, y, vx, vy, along, speed, wheel, rotation;
    int path, node, speedSetting, jump, direction, brakes, bounce;
    bool airborne, valid, ownerAway;

    // An empty vehicle pauses its physics. Still consume input edges so
    // returning riders cannot turn a held button into a second takeoff.
    void pause(unsigned held) {
        controls.press(held, 0, false);
        if (controls.owner) ownerAway = true;
    }
};

// Feet and rail coordinates use 20.12 units, positive up. A parked
// vehicle catches a falling rider. An entrance vehicle collects the
// party even when the pipe places them outside the seat rectangle.
inline bool cart_boardable(const Cart &cart, unsigned settings, int x, int y, int vy) {
    if (!cart.valid || cart.airborne) return false;
    int64_t dx = int64_t(x) - cart.x - 24 * Unit;
    int64_t dy = int64_t(y) - cart.y;
    if (settings & (1u << 22))
        return dx >= -112 * Unit && dx <= 112 * Unit && dy >= -112 * Unit && dy <= 112 * Unit;
    return dx >= -24 * Unit && dx <= 24 * Unit && dy >= -8 * Unit && dy <= 36 * Unit && vy <= 0;
}

// Each cart can name two release zones. Resolve overlapping rectangles
// in course order, with the far edges excluded as in the scene code.
template<class Zone>
inline unsigned cart_exit_zone(int x, int y, unsigned settings, const Zone *zones, unsigned count) {
    const int px = x / Unit, py = -(y / Unit);
    for (unsigned i=0; i<count; ++i) {
        const Zone &z = zones[i];
        if (!z.mId || (z.mId != (settings >> 28) && z.mId != ((settings >> 24) & 15))) continue;
        if (px >= z.mLeft && px < z.mLeft + z.mWidth && py >= z.mTop && py < z.mTop + z.mHeight)
            return z.mId;
    }
    return 0;
}

enum Motion { Rolling, Jumped, Air, Landed, OffRail, Invalid };

inline int root(uint64_t n) {
    uint64_t bit = uint64_t(1) << 62, result = 0;
    while (bit > n) bit >>= 2;
    while (bit) {
        if (n >= result + bit) {
            n -= result + bit;
            result = (result >> 1) + bit;
        } else result >>= 1;
        bit >>= 2;
    }
    return (int)result;
}
inline int product(int a, int b, int div) { return (int)((int64_t)a * b / div); }
inline int64_t cross(int ax, int ay, int bx, int by) { return (int64_t)ax * by - (int64_t)ay * bx; }
inline int length(int ax, int ay) { return root((int64_t)ax * ax + (int64_t)ay * ay); }

// Path and Point match the port's native records. The level loader moves
// one set of path indices by the number of the preceding set of points.
template <class Path, class Point> struct Rails {
    const Path *paths;
    const Point *points;
    int count, nodes;

    bool usable(int p) const {
        if (p < 0 || p >= count || !paths || !points) return false;
        int at = paths[p].mFirstPointIndex, n = paths[p].mPointCount;
        return n >= 2 && at <= nodes - n;
    }
    const Point &point(int p, int i) const { return points[paths[p].mFirstPointIndex + i]; }
    int neighbor(int p, int i, int dir) const {
        int next = i + dir, size = paths[p].mPointCount;
        if (next >= 0 && next < size) return next;
        if (!(point(p, 0).mBits & Loop)) return -1;
        return next < 0 ? size - 1 : 0;
    }
    bool begin(Cart &c, uint32_t settings) const {
        c = Cart{};
        c.direction = settings & (1u << 20) ? -1 : 1;
        c.speedSetting = (settings >> 16) & 15;
        c.node = settings & 255;
        c.jump = -1;
        for (int p = 0; p < count; ++p) {
            if (!usable(p) || paths[p].mId != ((settings >> 8) & 255) || c.node >= paths[p].mPointCount) continue;
            c.path = p;
            c.x = point(p, c.node).mX * Unit;
            c.y = -point(p, c.node).mY * Unit;
            c.valid = neighbor(p, c.node, c.direction) >= 0;
            return c.valid;
        }
        return false;
    }

    bool landing(Cart &c, int oldX, int oldY) const {
        int best = Unit + 1, path = -1, node = 0, dist = 0, x = 0, y = 0;
        for (int p = 0; p < count; ++p) {
            if (!usable(p) || !(point(p, 0).mBits & RailTag)) continue;
            for (int n = 0; n < paths[p].mPointCount; ++n) {
                int k = neighbor(p, n, 1);
                if (k < 0) continue;
                const Point &a = point(p, n), &b = point(p, k);
                int dx = b.mX - a.mX, dy = a.mY - b.mY;
                if (dx < 0 || (!dx && !dy)) continue;
                int ax = a.mX * Unit, ay = -a.mY * Unit;
                // Accept only a crossing from above the track. Compute both
                // fractions in 64-bit so long tracks stay deterministic.
                int64_t h0 = cross(dx, dy, oldX - ax, oldY - ay);
                int64_t h1 = cross(dx, dy, c.x - ax, c.y - ay);
                // Leaving an open end starts exactly on its last point.
                // It cannot immediately land on that point again.
                if (h0 <= 0 || h1 > 0) continue;
                int f = (int)(h0 * Unit / (h0 - h1));
                if (f >= best) continue;
                int hitX = oldX + product(c.x - oldX, f, Unit);
                int hitY = oldY + product(c.y - oldY, f, Unit);
                int64_t dot = (int64_t)(hitX - ax) * dx + (int64_t)(hitY - ay) * dy;
                int64_t sq = (int64_t)dx * dx + (int64_t)dy * dy;
                if (dot < 0 || dot > sq * Unit) continue;
                best = f;
                path = p;
                node = c.direction > 0 ? n : k;
                // Snap onto the rail itself. A quantized time of impact
                // can otherwise leave the cart hovering above a flat rail.
                x = ax + (int)(dot * dx / sq);
                y = ay + (int)(dot * dy / sq);
                int len = length(dx * Unit, dy * Unit);
                dist = (int)(dot * Unit / len);
                if (c.direction < 0) dist = len - dist;
            }
        }
        if (path < 0) return false;
        c.path = path; c.node = node; c.along = dist;
        c.x = x; c.y = y;
        c.airborne = false; c.jump = -1; c.bounce = 28;
        c.controls.land();
        c.ownerAway = false;
        return true;
    }

    Motion tick(Cart &c, unsigned held, unsigned seats) const {
        if (!c.valid || !usable(c.path) || c.node < 0 || c.node >= paths[c.path].mPointCount) return Invalid;
        if (c.airborne) {
            c.controls.press(held, seats, false);
            // A vacant seat sends neutral input. It isn't a jump release.
            // Keep the jump owned through rebounds and prevent a replacement
            // in that slot from cutting it short before the wheels land.
            if (c.controls.owner && !(c.controls.owner & seats)) c.ownerAway = true;
            int oldX = c.x, oldY = c.y;
            c.vy -= 0x400;
            if (c.vy < -0x6000) c.vy = -0x6000;
            c.x += c.vx; c.y += c.vy;
            if (!c.ownerAway && c.controls.released(held) && c.jump == 0 && c.vy > 0) c.vy -= 0x2000;
            if (c.jump <= 2) c.rotation = c.vy / 10;
            else c.rotation = (int16_t)(c.rotation + (c.jump == 5 || (c.jump != 6 && c.direction < 0) ? 0x300 : -0x300));
            if (landing(c, oldX, oldY)) return Landed;
            return Air;
        }
        int p = c.path;
        int raw = c.speedSetting * Unit + (int16_t)point(p, c.node).mDelay;
        if (c.brakes > 0) --c.brakes;
        c.speed = raw > 0 ? raw * 50 / (50 + c.brakes) : 0;
        if (c.bounce > 0) --c.bounce;
        c.wheel = (int16_t)(c.wheel - c.direction * c.speed / 16);
        c.along += c.speed;
        for (int pass = 0; pass <= paths[p].mPointCount; ++pass) {
            int k = neighbor(p, c.node, c.direction);
            if (k < 0) {
                c.airborne = true; c.jump = 0;
                c.controls.press(held, seats, false);
                return OffRail;
            }
            const Point &a = point(p, c.node), &b = point(p, k);
            int dx = (b.mX - a.mX) * Unit, dy = (a.mY - b.mY) * Unit;
            int len = length(dx, dy);
            if (c.along >= len) {
                c.node = k;
                c.along -= len;
                c.x = b.mX * Unit; c.y = -b.mY * Unit;
                continue;
            }
            c.x = a.mX * Unit + product(dx, c.along, len);
            c.y = -a.mY * Unit + product(dy, c.along, len);
            c.vx = product(dx, c.speed, len);
            c.vy = product(dy, c.speed, len);
            int mode = c.direction > 0 ? a.mTargetSpeed : b.mTargetSpeed;
            if (!c.controls.press(held, seats, mode != 1 && mode >= 0 && mode <= 6)) return Rolling;
            c.airborne = true; c.jump = mode; c.bounce = 0;
            if (mode == 0) {
                c.vx = c.direction * c.speed; c.vy = 7 * Unit; c.y += Unit;
            } else if (mode == 3) {
                c.direction = -c.direction; c.vx = c.direction * c.speed; c.vy = -7 * Unit;
            } else {
                c.vx -= product(dy, c.direction * 5 * Unit, len);
                c.vy += product(dx, c.direction * 5 * Unit, len);
                c.direction = -c.direction;
            }
            return Jumped;
        }
        c.valid = false; // All points in a loop coincided.
        return Invalid;
    }
};
}  // namespace newer
