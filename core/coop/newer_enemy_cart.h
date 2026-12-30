// Enemy carts share the rider's rails and fixed-point motion. No pointers
// into course tables are retained across an area change or rollback.
#pragma once
#include "newer_cart.h"

namespace newer {
struct EnemyCart {
    Cart car;
    unsigned settings;
    int tileX, tileY;
    enum Phase { Waiting, Moving, Defeated, Gone } phase;

    // The entry tile, not the first node, determines when the cart starts.
    // Match the native entry scanner's expansion in pixels on each edge.
    constexpr bool in_view(int left, int top, int width, int height) const {
        return width > 0 && height > 0 &&
               tileX >= ((left - 32) >> 4) && tileX <= ((left + width + 48) >> 4) &&
               tileY >= ((top - 16) >> 4) && tileY <= ((top + height + 32) >> 4);
    }

    template<class Track> Motion advance(const Track &rails) {
        if (phase == Defeated) {
            car.y -= 4 * Unit;
            car.rotation = (int16_t)(car.rotation + 0x200);
            if (car.y < -8192 * Unit) phase = Gone;
            return Air;
        }
        if (phase != Moving) return Invalid;
        const Motion result = rails.tick(car, 0, 0);
        if (result == Invalid || car.y < -8192 * Unit) phase = Gone;
        return result;
    }
};

enum CartContact { Clear, Stomp, Hit, Wreck };

struct CartArmor {
    bool damaged, checkpoint;
    unsigned blinking, smokeTicks;

    constexpr bool repair() {
        const bool restored = damaged;
        damaged = false;
        smokeTicks = 0;
        return restored;
    }

    constexpr bool step(bool atCheckpoint) {
        if (blinking) --blinking;
        const bool restored = atCheckpoint && !checkpoint && repair();
        checkpoint = atCheckpoint;
        return restored;
    }

    constexpr bool smoke() {
        if (!damaged || ++smokeTicks < 5) return false;
        smokeTicks = 0;
        return true;
    }

    // The cart has its own collecting box. Test the item's original
    // sprite data, before the stock power-up logic chooses a player form.
    static constexpr bool mushroom(unsigned settings, int x, int y, int halfWidth, int halfHeight) {
        if ((settings & 15) != 3) return false;
        const int dx = x - 21 * Unit, dy = y - 16 * Unit;
        const int w = 17 * Unit + halfWidth, h = 23 * Unit + halfHeight;
        return dx > -w && dx < w && dy > -h && dy < h;
    }

    constexpr CartContact contact_box(Cart &rider, int x, int y, int halfWidth, int halfHeight) {
        const int dx = x - rider.x, dy = y - rider.y;
        // The airborne stomp strip is at (+22, -8) with half width 18.
        if (rider.airborne && dx >= 4 * Unit - halfWidth && dx <= 40 * Unit + halfWidth &&
            dy >= -8 * Unit - halfHeight && dy <= -8 * Unit + halfHeight) {
            rider.jump = rider.bounce = 0;
            rider.vx = rider.direction * rider.speed;
            rider.vy = 7 * Unit;
            rider.y += Unit;
            // The rebound is still airborne. Keep the initiating seat and
            // its single release until the wheels make contact with a rail.
            // An automatic drop with no owner still gets the full rebound.
            return Stomp;
        }
        // The cart body is centered at (+24, +10) with radii (19, 12).
        if (blinking || dx <= 5 * Unit - halfWidth || dx >= 43 * Unit + halfWidth ||
            dy <= -2 * Unit - halfHeight || dy >= 22 * Unit + halfHeight) return Clear;
        if (damaged) return Wreck;
        damaged = true;
        blinking = 50;
        return Hit;
    }

    constexpr CartContact contact(Cart &rider, EnemyCart &enemy) {
        if (enemy.phase != EnemyCart::Moving) return Clear;
        const CartContact result = contact_box(rider, enemy.car.x + 24 * Unit,
                                              enemy.car.y + 10 * Unit, 19 * Unit, 12 * Unit);
        if (result == Stomp) enemy.phase = EnemyCart::Defeated;
        return result;
    }
};
} // namespace newer
