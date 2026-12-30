#pragma once
#include "components.h"
#include "cart_view.h"

// One native preview at a time on the Godot main thread. The host keeps
// the verified card buffer alive and immutable until close() returns.
struct MobilePreview {
    VDCourseStart start{};
    uint32_t pages = 0;
    int layers = 0;
    bool active = false;

    struct Walker {
        VDJump jump{};
        int x = 0;
        bool grounded = false;
        void check_support();
        bool advance(unsigned slot);
    };
    struct ReturnSeat {
        int x = 0, y = 0;
        unsigned ticks = 0;
    };
    struct Ride {
        ReturnSeat bubbles[4]{};
        unsigned protection[4]{};
        unsigned arrivalHeld[4]{};
        Walker walkers[4]{};
        unsigned walking = 0, fallen = 0, usedCount = 0, checkpoint = 0;
        uint32_t used[16]{};
        MobileCartView view{};
        MobileCartEncounter encounter{};
        VDCartPose pose{};
        uint32_t object = 0, room = 0, occupied = 0, duck = 0, frames = 0;
        uint32_t settings = 0, exitZone = 0, released = 0;
        int left = 0, top = 0, panX = 0, panY = 0;
        int co = 4096, si = 0;
        bool live = false, pending = false, rendered = false;
    } ride;
    struct Parked {
        newer::Cart rail{};
        uint32_t object = 0, settings = 0;
    } parked[16]{};
    unsigned parkedCount = 0;
    unsigned rewindable = 0;
    bool rewind_cart(unsigned frames);
    bool retry_checkpoint();
    bool has_picture() const { return active && (ride.rendered || (!ride.frames && !ride.live && !ride.walking)); }
    // Owned by the retained, read-only card. Never serialized.
    const uint8_t *cartArt = nullptr, *enemyArt = nullptr, *stakeArt = nullptr;

    bool open(const uint8_t *data, uint32_t size, int flat, int entry, int seats, bool scenery);
    bool sceneryEnabled = false;
    void bind_area(const uint8_t *data, uint32_t size);
    bool follow(unsigned index);
    int requested_link(unsigned slot) const;
    bool draw(uint32_t left, uint32_t top);
    bool start_cart(uint32_t object);
    bool board_cart(const int32_t *feet, unsigned length, unsigned eligible);
    bool step_cart(const int32_t *buttons, unsigned count, unsigned layouts, unsigned occupied,
                   const int32_t *pens = nullptr);
    bool start_walk();
    bool board_walkers();
    bool find_cart(const int32_t *feet, unsigned eligible);
    bool spent(uint32_t index) const;
    bool step_walk(const int32_t *buttons, unsigned count, unsigned layouts, const int32_t *pens = nullptr);
    bool step_party(const int32_t *buttons, unsigned count, unsigned layouts, unsigned occupied,
                    const int32_t *pens);
    void return_tick(int leader, bool riding);
    bool clear_for_return(int x, int y) const;
    void walk_tick();
    void cart_tick();
    void overlay_cart(uint8_t *rgba) const;
    void seat_position(int seat, int &x, int &y) const;
    void close();
};
