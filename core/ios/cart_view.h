#pragma once
#include <stdint.h>
#include "../coop/newer_enemy_cart.h"
#include "components.h"

struct MobileCartEncounter {
    newer::EnemyCart enemies[8]{};
    newer::CartArmor armor{};
    unsigned count = 0, hits = 0, stomps = 0;
    struct Stake {
        int x, y, angle, shake;
        unsigned room, owner;
    } stakes[2]{};
    unsigned stakeCount = 0, activated = 0;
    bool wrecked = false;
    bool load(unsigned objects);
    void step(int left, int top, VDCartPose &rider);
};

// Internal to the in-process mobile client. No engine pointers or additions
// to VDCartPose, which also has clients built against the original C ABI.
struct MobileCartView {
    int left, top, right, bottom;
    int direction, wheel, rotation;
    uint32_t pan, room;
    bool airborne;
};
unsigned mobile_cart_exit(unsigned settings);
bool mobile_cart_candidate(const VDCourseObject &object, newer::Cart &out);
bool mobile_cart_view(MobileCartView &out, uint32_t room);
namespace newer { struct Cart; }
void mobile_cart_save(newer::Cart &out);
void mobile_cart_restore(const newer::Cart &state);
