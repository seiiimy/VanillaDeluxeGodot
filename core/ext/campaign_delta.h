// Bounded, in-memory VCDIFF decoder for local patch imports. RFC 3284,
// default code table, standard address caches and xdelta's Adler-32 field.
// No filesystem access. Application headers are never used as filenames.
#pragma once
#include <stdint.h>
#include <string.h>

namespace vd_delta {
using Byte = uint8_t;
constexpr uint32_t Limit = 256u << 20;
struct Input {
    const Byte *data;
    uint32_t left;
    bool take(uint32_t n, Input &out) {
        if (n > left) return false;
        out = {data, n};
        data += n;
        left -= n;
        return true;
    }
    bool next(uint32_t &v) {
        if (!left) return false;
        v = *data++;
        --left;
        return true;
    }
    bool integer(uint32_t &v) {
        v = 0;
        for (int i = 0; i < 5; ++i) {
            uint32_t part;
            if (!next(part) || v > (UINT32_MAX >> 7)) return false;
            v = (v << 7) | (part & 127);
            if (!(part & 128)) return true;
        }
        return false;
    }
};

inline uint32_t adler32(const Byte *data, uint32_t size) {
    uint32_t lo = 1, hi = 0;
    while (size) {
        uint32_t part = size < 5552 ? size : 5552;
        size -= part;
        for (; part; --part) {
            lo += *data++;
            hi += lo;
        }
        lo %= 65521;
        hi %= 65521;
    }
    return hi << 16 | lo;
}

struct Window {
    Input literals, sizes, offsets;
    const Byte *source;
    Byte *dest;
    uint32_t length, limit, used = 0;
    uint32_t recent[4] = {}, same[768] = {}, slot = 0;

    bool run(uint32_t count) {
        uint32_t value;
        if (!count || count > limit - used || !literals.next(value)) return false;
        memset(dest + used, value, count);
        used += count;
        return true;
    }
    bool add(uint32_t count) {
        Input values;
        if (!count || count > limit - used || !literals.take(count, values)) return false;
        memcpy(dest + used, values.data, count);
        used += count;
        return true;
    }
    bool copy(uint32_t mode, uint32_t count) {
        if (!count || count > limit - used) return false;
        uint32_t loc, here = length + used;
        if (mode < 6) {
            if (!offsets.integer(loc)) return false;
            if (mode == 1) {
                if (loc > here) return false;
                loc = here - loc;
            } else if (mode >= 2) {
                if (loc > here - recent[mode - 2]) return false;
                loc += recent[mode - 2];
            }
        } else {
            if (mode > 8 || !offsets.next(loc)) return false;
            loc = same[(mode - 6) * 256 + loc];
        }
        if (loc >= here) return false;
        recent[slot] = loc;
        slot = (slot + 1) % 4;
        same[loc % 768] = loc;
        if (loc < length) {
            if (count > length - loc) return false;
            memcpy(dest + used, source + loc, count);
        } else {
            // VCDIFF allows an overlapping target copy (a repeated pattern).
            // It must read bytes just emitted by this instruction.
            uint32_t index = loc - length;
            if (count <= used - index) memcpy(dest + used, dest + index, count);
            else for (uint32_t i = 0; i < count; ++i) dest[used + i] = dest[index + i];
        }
        used += count;
        return true;
    }
    bool decode() {
        uint32_t op;
        while (sizes.next(op)) {
            uint32_t n;
            if (op < 2) {
                if (!sizes.integer(n) || !(op ? add(n) : run(n))) return false;
            } else if (op < 19) {
                if (!add(op - 1)) return false;
            } else if (op < 163) {
                op -= 19;
                n = op % 16;
                if (n) n += 3;
                else if (!sizes.integer(n)) return false;
                if (!copy(op / 16, n)) return false;
            } else if (op < 235) {
                op -= 163;
                if (!add(1 + (op % 12) / 3) || !copy(op / 12, 4 + op % 3)) return false;
            } else if (op < 247) {
                op -= 235;
                if (!add(1 + op % 4) || !copy(6 + op / 4, 4)) return false;
            } else if (!copy(op - 247, 4) || !add(1)) return false;
        }
        return used == limit && !literals.left && !offsets.left;
    }
};

// First pass bounds the entire output and section sizes before allocating it.
// The second pass checks every instruction and every optional checksum.
inline uint32_t unpack(Input source, Input patch, Byte *out = nullptr, uint32_t room = Limit) {
    if (!source.data || !patch.data || source.left > Limit || patch.left > Limit || room > Limit) return 0;
    Input magic;
    uint32_t flags, n;
    if (!patch.take(4, magic) || memcmp(magic.data, "\xd6\xc3\xc4\x00", 4) ||
        !patch.next(flags) || (flags & ~5u)) return 0;
    if ((flags & 1) && !patch.next(n)) return 0;  // still reject compressed sections below
    if ((flags & 4) && (!patch.integer(n) || !patch.take(n, magic))) return 0;
    uint32_t total = 0, windows = 0;
    while (patch.left) {
        uint32_t which, length = 0, start = 0;
        if (++windows > 65536 || !patch.next(which) || (which & ~7u) || (which & 3) == 3) return 0;
        if ((which & 3) && (!patch.integer(length) || !patch.integer(start))) return 0;
        uint32_t available = (which & 2) ? total : source.left;
        if (length > available || start > available - length) return 0;
        Input delta;
        if (!patch.integer(n) || !patch.take(n, delta)) return 0;
        uint32_t limit, encoding, a, b, c, check = 0;
        if (!delta.integer(limit) || !limit || limit > room - total ||
            !delta.next(encoding) || encoding ||
            !delta.integer(a) || !delta.integer(b) || !delta.integer(c) || !b) return 0;
        if (which & 4) for (int j = 0; j < 4; ++j) {
            if (!delta.next(n)) return 0;
            check = check << 8 | n;
        }
        Input literals, sizes, offsets;
        if (!delta.take(a, literals) || !delta.take(b, sizes) || !delta.take(c, offsets) || delta.left) return 0;
        if (out) {
            Window w{literals, sizes, offsets, ((which & 2) ? out : source.data) + start,
                     out + total, length, limit};
            if (!w.decode() || ((which & 4) && adler32(out + total, limit) != check)) return 0;
        }
        total += limit;
    }
    return total;
}
}  // namespace vd_delta
