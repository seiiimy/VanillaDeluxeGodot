#pragma once

#include <stdint.h>
#include "newer_cart.h"

// Course-local data only. Never hold an actor pointer or a pointer into the
// loaded area across steps. Process IDs and clocks are part of the snapshot.
namespace newer {
namespace motion {

enum { Groups = 32, Members = 80, Tile = 65536, Turn = 65536 };

struct Settings {
    uint16_t kind;
    uint8_t amount, depth;
    uint32_t item;
    uint8_t multiplier, axes, offsets, dx, dy, firstEvent, secondEvent, drawDistance;
};

constexpr bool allowed(int kind) {
    // The native factory table also contains menus and whole scenes. Restrict
    // dispatch to classes actually referenced by 1.19 movement records.
    switch (kind) {
    case 28: case 31: case 41: case 57: case 66: case 67: case 77: case 80:
    case 95: case 100: case 110: case 127: case 161: case 162: case 168:
    case 172: case 182: case 198: case 218: case 219: case 232: case 254:
    case 279: case 299:
        return true;
    }
    return false;
}

constexpr bool settings(const uint8_t *data, unsigned count, unsigned index, Settings &out) {
    // Block 14 starts with the original 16-byte course requirements.
    if (!data || count <= 1 || index >= count - 1 || index >= 16) return false;
    const uint8_t *r = data + 16 * (index + 1);
    out.kind = r[0] | ((r[1] & 1) << 8);
    out.drawDistance = r[1] >> 4;
    out.amount = r[2];
    out.depth = r[3];
    out.item = r[4] | (r[5] << 8) | (r[6] << 16) | (uint32_t(r[7]) << 24);
    out.multiplier = r[8];
    out.axes = r[10];
    out.offsets = r[11];
    out.dx = r[12];
    out.dy = r[13];
    out.firstEvent = r[14];
    out.secondEvent = r[15];
    return allowed(out.kind) && out.amount && out.amount <= 16 &&
           out.firstEvent <= 64 && out.secondEvent <= 64 &&
           (out.kind != 67 || ((out.item >> 8) & 15) < 3);
}

struct Point { int x, y; };
struct Group {
    Settings model;
    uint32_t command, time;
    Point origin;
    int pathTime;
    uint16_t widthTiles, heightTiles;
    uint8_t first, parent, trigger, room;
    bool running;

    constexpr unsigned shape() const { return (command >> 4) & 3; }
    constexpr int speed() const {
        const int s = (command >> 8) & 15;
        return (s < 8 ? s : s - 16) * (model.multiplier + 1);
    }
    constexpr bool enabled(uint64_t flags) const {
        return !trigger || (trigger <= 64 && ((flags >> (trigger - 1)) & 1));
    }
    constexpr int phase(unsigned i) const {
        const int count = model.amount;
        // A ring with a gap uses the original fractional extra spacing.
        const int size = 4 * count * count + ((model.axes & 1) ? 3 * count - 4 : 0);
        return ((command >> 16) & 15) * (Turn / 16) + int(i) * Turn * 4 * count / size;
    }
    template <class Trig>
    int position(int i, const Trig &trig) const {
        int angle = phase(i);
        int rate = speed();
        if (shape() >= 2) {
            if (pathTime <= 0) return angle & 65535;
            // Node speeds are in units of eight game ticks per pixel.
            angle += int((int64_t(time) * Turn * 256 / pathTime) % Turn) * (rate < 0 ? -1 : 1);
        } else if (!(command & 128)) {
            angle += int(time % 800) * rate * int64_t(Turn) / 800 % Turn;
        } else if (rate) {
            const int amount = (command >> 12) & 15;
            const int magnitude = rate < 0 ? -rate : rate;
            const int delay = 1 + int((command >> 20) & 15) * 20;
            const int start = (160 + magnitude - 1) / magnitude;
            const int travel = (320 + magnitude - 1) / magnitude;
            int level = 0;
            if (time < unsigned(start)) level = time * magnitude;
            else {
                int t = (time - start) % (2 * (delay + travel));
                int dir = t < delay + travel ? 1 : -1;
                t %= delay + travel;
                level = dir * (160 - (t < delay ? 0 : (t - delay) * magnitude));
            }
            int w = (model.axes & 2) ? level * 4096 / 160 : trig.sin(level * (Turn / 4) / 160);
            angle += (rate < 0 ? -w : w) * amount * 16 / 15;
        }
        return angle & (Turn - 1);
    }
    template <class Trig>
    Point point(unsigned i, const Trig &trig) const {
        Point p = origin;
        p.x += model.dx * Tile + ((model.offsets & 1) ? Tile / 2 : 0);
        p.y += model.dy * Tile + ((model.offsets & 2) ? Tile / 2 : 0);
        int a = position(i, trig);
        int scale = (model.offsets & 4) ? Tile / 2 : Tile;
        int width = (command >> 28) * scale;
        int height = ((command >> 24) & 15) * scale;
        if (shape() == 1) {
            int t = 2 * a - Turn;
            p.x += int64_t(width) * t / Turn;
            p.y -= int64_t(height) * t * t / (int64_t(Turn) * Turn);
        } else {
            p.x += width / 4096 * trig.sin(a);
            p.y += height / 4096 * trig.sin(a + Turn / 4);
        }
        return p;
    }
};

struct Member {
    Point previous;
    int id;
    uint8_t flags;
    bool gone;
};

struct Bank {
    Group groups[Groups];
    Member members[Members];
    unsigned count, size, started, live, stars;

    constexpr bool add(uint32_t command, Point origin, unsigned event,
                       const uint8_t *data, unsigned length, unsigned parent = 0, unsigned mask = 0) {
        Settings cfg{};
        unsigned idx = command & 15;
        if (count >= Groups || (mask & (1u << idx)) || event > 64 ||
            !settings(data, length, idx, cfg) || size + cfg.amount > Members) return false;
        unsigned n = count++, first = size;
        size += cfg.amount;
        Group &g = groups[n];
        g = Group{};
        g.command = command;
        g.model = cfg;
        g.origin = origin;
        g.first = first;
        g.parent = parent;
        g.trigger = event;
        for (unsigned i = 0; i < cfg.amount; ++i) {
            members[first + i] = Member{};
            if (cfg.kind == 299 && !add(cfg.item, origin, cfg.firstEvent, data, length,
                                        first + i + 1, mask | (1u << idx))) {
                count = n;
                size = first;
                return false;
            }
        }
        return true;
    }
};

// Integration units are 1/256 game frame, with speed measured in pixels
// per eight frames. Use only integer arithmetic so replaying a path does
// not depend on the processor's floating point environment.
template <class Rail>
int follow(const Rail &rail, const Group &group, int elapsed, Point *out) {
    int p = 0;
    while (p < rail.count && rail.paths[p].mId != (group.command >> 24)) ++p;
    if (!rail.usable(p)) return 0;
    const int count = rail.paths[p].mPointCount;
    const bool closed = group.shape() == 3;
    int speed = closed ? rail.point(p, count - 1).mTargetSpeed : 0;
    if (speed < 0 || speed > 4096) return 0;
    int total = 0;
    for (int n = 0; n < count - !closed; ++n) {
        const auto &a = rail.point(p, n);
        const auto &b = rail.point(p, (n + 1) % count);
        int dx = b.mX - a.mX, dy = b.mY - a.mY;
        int distance = newer::length(dx * 256, dy * 256);
        if (!distance) continue;
        int target = a.mTargetSpeed, accel = a.mSpeedPerCall ? a.mSpeedPerCall : 1;
        if (target <= 0 || target > 4096 || accel <= 0 || accel > 4096) return 0;
        if (speed > target) accel = -accel;
        int ramp = int(int64_t(target * target - speed * speed) * 128 / accel);
        int end = target * 256;
        if (ramp > distance) {
            ramp = distance;
            end = root(int64_t(speed) * speed * 65536 + int64_t(accel) * distance * 512);
        }
        int start = int(int64_t(ramp) * 4096 / (speed * 256 + end));
        int run = (distance - ramp) * 8 / target;
        int t = elapsed - total;
        if (out && t >= 0 && t < start + run) {
            int traveled = t < start ? speed * t / 8 + int64_t(accel) * t * t / 32768
                                     : ramp + target * (t - start) / 8;
            out->x = a.mX * Unit + int64_t(dx) * traveled * Unit / distance;
            out->y = -a.mY * Unit - int64_t(dy) * traveled * Unit / distance;
            return 1;
        }
        if (start + run > 0x3fffffff - total) return 0;
        total += start + run;
        speed = target;
    }
    return total;
}
}
}
