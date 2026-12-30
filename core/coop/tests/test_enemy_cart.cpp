// Standalone gameplay checks. Only synthetic rails, no game files or renderer.
#include "../newer_enemy_cart.h"

using namespace newer;

constexpr bool contact_checks() {
    CartArmor armor{};
    EnemyCart enemy{};
    Cart rider{};
    rider.speed = 4 * Unit;
    rider.direction = -1;
    enemy.tileX = 22;
    enemy.tileY = 5;
    if (enemy.in_view(0, 0, 256, 192) || !enemy.in_view(48, 0, 256, 192)) return false;
    if (enemy.in_view(48, 128, 256, 192)) return false;
    if (armor.contact(rider, enemy) != Clear) return false;
    enemy.phase = EnemyCart::Moving;
    rider.y = 24 * Unit;
    if (armor.contact(rider, enemy) != Clear) return false;
    rider.airborne = true;
    rider.controls.owner = 8;
    rider.controls.previous = 8;
    if (armor.contact(rider, enemy) != Stomp || enemy.phase != EnemyCart::Defeated) return false;
    if (rider.vx != -4 * Unit || rider.vy != 7 * Unit || rider.controls.owner != 8 ||
        rider.controls.previous != 8 || armor.damaged) return false;
    if (armor.contact(rider, enemy) != Clear) return false;
    enemy.phase = EnemyCart::Moving;
    rider.airborne = false;
    rider.y = 0;
    if (armor.contact(rider, enemy) != Hit || armor.blinking != 50) return false;
    for (int i = 0; i < 49; ++i) armor.step(false);
    if (armor.contact(rider, enemy) != Clear) return false;
    armor.step(false);
    const CartArmor snapshot = armor;
    if (armor.contact(rider, enemy) != Wreck) return false;
    armor = snapshot;
    armor.step(true);
    if (armor.contact(rider, enemy) != Hit) return false;
    for (int i = 0; i < 50; ++i) armor.step(true);
    return armor.contact(rider, enemy) == Wreck;
}
static_assert(contact_checks(), "view activation, rebound, shared damage, recovery and rollback");

constexpr bool flying_enemy_checks() {
    Cart rider{};
    rider.direction = 1;
    rider.airborne = true;
    rider.speed = rider.vx = 4 * Unit;
    rider.vy = -6 * Unit;
    rider.x = 1632 * Unit;
    rider.y = -1498 * Unit;
    CartArmor armor{};
    // First trio in 2-4. The native Paratroopa collider is 12 by 16.
    // Use its current position: this high flyer is out of reach.
    if (armor.contact_box(rider, 1656 * Unit, -1464 * Unit, 6 * Unit, 8 * Unit) != Clear) return false;
    if (armor.contact_box(rider, 1656 * Unit, -1512 * Unit, 6 * Unit, 8 * Unit) != Stomp) return false;
    if (armor.damaged || rider.vy != 7 * Unit || rider.vx != 4 * Unit) return false;
    // With the existing rail gravity the rebound reaches the next flat
    // segment (1816..1960 at y=1456) on the way down.
    bool crossed = false;
    for (int i = 0; i < 60; ++i) {
        const int before = rider.y;
        rider.vy -= 0x400;
        rider.x += rider.vx;
        rider.y += rider.vy;
        if (before > -1456 * Unit && rider.y <= -1456 * Unit) {
            crossed = rider.x >= 1816 * Unit && rider.x <= 1960 * Unit;
            break;
        }
    }
    if (!crossed) return false;
    rider.airborne = false;
    return armor.contact_box(rider, rider.x + 25 * Unit, rider.y + 8 * Unit, 6 * Unit, 8 * Unit) == Hit;
}
static_assert(flying_enemy_checks(), "Paratroopa rebound and side impact");

constexpr bool repair_checks() {
    // Native item collider has half extents (7, 8). The collection box
    // is independent of seat offsets and of the smaller cart damage box.
    if (!CartArmor::mushroom(0x10003, 44 * Unit, 46 * Unit, 7 * Unit, 8 * Unit)) return false;
    if (CartArmor::mushroom(3, 45 * Unit, 16 * Unit, 7 * Unit, 8 * Unit)) return false;
    if (CartArmor::mushroom(3, 21 * Unit, -15 * Unit, 7 * Unit, 8 * Unit)) return false;
    if (CartArmor::mushroom(7, 21 * Unit, 16 * Unit, 7 * Unit, 8 * Unit)) return false;
    CartArmor armor{};
    if (armor.repair() || armor.smoke()) return false;
    armor.damaged = true;
    armor.blinking = 50;
    for (int i = 0; i < 4; ++i) if (armor.smoke()) return false;
    const CartArmor before = armor;
    if (!armor.smoke() || armor.smoke()) return false;
    armor = before;
    if (!armor.smoke() || !armor.repair() || armor.repair()) return false;
    if (armor.blinking != 50 || armor.damaged || armor.smokeTicks) return false;
    for (int i = 0; i < 10; ++i) if (armor.smoke()) return false;
    armor.damaged = true;
    if (!armor.step(true) || armor.damaged) return false;
    armor.damaged = true;
    return !armor.step(true) && armor.damaged;
}
static_assert(repair_checks(), "mushroom collection, smoke and checkpoint restoration");

int main() {
    struct Path { int mId, mFirstPointIndex, mPointCount; };
    struct Point { int mX, mY, mTargetSpeed, mDelay, mBits; };
    const Path paths[] = {{11, 0, 2}, {13, 2, 2}};
    const Point points[] = {{40, 50, 0, 0, RailTag}, {60, 50, 0, 0, 0},
                            {0, 58, 0, 0, RailTag}, {100, 58, 0, 0, 0}};
    const Rails<Path, Point> rails{paths, points, 2, 4};
    EnemyCart enemy{};
    if (enemy.advance(rails) != Invalid || rails.begin(enemy.car, 0x120b05)) return 1;
    if (!rails.begin(enemy.car, 0x120b01)) return 2;
    enemy.phase = EnemyCart::Moving;
    if (enemy.advance(rails) != Rolling || enemy.car.x != 58 * Unit) return 3;
    const EnemyCart snapshot = enemy;
    for (int pass = 0; pass < 2; ++pass) {
        enemy = snapshot;
        for (int i = 0; i < 8; ++i) if (enemy.advance(rails) != Rolling) return 4;
        if (enemy.advance(rails) != OffRail) return 5;
        for (int i = 0; i < 20 && enemy.car.airborne; ++i) enemy.advance(rails);
        if (enemy.car.airborne || enemy.car.path != 1 || enemy.car.y != -58 * Unit) return 6;
    }
    enemy.phase = EnemyCart::Defeated;
    const int oldY = enemy.car.y, oldAngle = enemy.car.rotation;
    enemy.advance(rails);
    if (enemy.car.y != oldY - 4 * Unit || enemy.car.rotation != oldAngle + 0x200) return 7;
    return 0;
}
