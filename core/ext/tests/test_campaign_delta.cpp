// No game assets. Hand-built windows exercise every default RFC 3284 opcode.
#include "../campaign_delta.h"
#include <stdio.h>
#include <vector>
#include <assert.h>

using Bytes = std::vector<uint8_t>;
using vd_delta::Input;

static void number(Bytes &out, unsigned value) {
    if (value >= 128) {
        number(out, value >> 7);
        out.back() |= 128;
    }
    out.push_back(value & 127);
}
static void append(Bytes &out, const Bytes &in) { out.insert(out.end(), in.begin(), in.end()); }
static Input view(const Bytes &v) { return {v.data(), (uint32_t)v.size()}; }
static void window(Bytes &patch, unsigned source, unsigned len, Bytes data, Bytes code, Bytes positions, const Bytes &expected) {
    patch.push_back(source | 4);
    if (source) { number(patch, len); number(patch, 0); }
    Bytes delta;
    number(delta, (unsigned)expected.size());
    delta.push_back(0);
    number(delta, (unsigned)data.size());
    number(delta, (unsigned)code.size());
    number(delta, (unsigned)positions.size());
    uint32_t sum = vd_delta::adler32(expected.data(), (uint32_t)expected.size());
    for (int i = 3; i >= 0; --i) delta.push_back(sum >> (8 * i));
    append(delta, data); append(delta, code); append(delta, positions);
    number(patch, (unsigned)delta.size());
    append(patch, delta);
}

static bool check(const Bytes &base, const Bytes &patch, const Bytes &expected) {
    auto n = vd_delta::unpack(view(base), view(patch));
    if (!n || n != expected.size()) return false;
    Bytes result(n);
    return n == vd_delta::unpack(view(base), view(patch), result.data(), n) && result == expected;
}

int main() {
    const Bytes header{0xd6, 0xc3, 0xc4, 0, 4, 3, 'v', 'd', '1'};
    const Bytes base(80, 's');
    assert(vd_delta::adler32((const uint8_t *)"123456789", 9) == 0x091e01deU);
    for (unsigned i = 0; i < 256; ++i) {
        Bytes patch = header, inst{(uint8_t)i}, ad;
        unsigned add = 0, copy = 0, mode = 0;
        if (i < 2) { add = 21; inst.push_back(21); }
        else if (i < 19) add = i - 1;
        else if (i < 163) {
            mode = (i - 19) / 16;
            copy = (i - 19) % 16;
            if (copy) copy += 3;
            else { copy = 31; inst.push_back(31); }
        } else if (i < 235) {
            mode = (i - 163) / 12;
            add = 1 + (i - 163) / 3 % 4;
            copy = 4 + (i - 163) % 3;
        } else if (i < 247) {
            mode = 6 + (i - 235) / 4;
            add = 1 + (i - 235) % 4;
            copy = 4;
        } else { mode = i - 247; copy = 4; add = 1; }
        if (copy) number(ad, mode == 1 ? 80 + (i >= 247 ? 0 : add) : 0);
        Bytes expected(add, 'a');
        expected.insert(i >= 247 ? expected.begin() : expected.end(), copy, 's');
        window(patch, 1, 80, Bytes(i == 0 ? 1 : add, 'a'), inst, ad, expected);
        assert(check(base, patch, expected));
        patch.pop_back();
        assert(!check(base, patch, expected));
    }
    Bytes patch = header, repeat(700, 'r');
    window(patch, 0, 0, {'r'}, {2, 19, 0x85, 0x3b}, {0}, repeat);
    window(patch, 2, 700, {}, {19, 0x85, 0x3c}, {0}, repeat);
    assert(check(base, patch, Bytes(1400, 'r')));
    patch.back() = 1;  // source window overrun
    assert(!check(base, patch, Bytes(1400, 'r')));
    patch = header;
    window(patch, 1, 32, {}, {20, 52, 116}, {3, 4, 7}, Bytes(12, 's'));
    assert(check(base, patch, Bytes(12, 's')));
    patch = header;
    window(patch, 0, 0, {'x'}, {2}, {}, {'x'});
    patch[patch.size() - 2] = 'y';
    assert(!check(base, patch, {'y'}));  // Adler mismatch
    patch = header;
    window(patch, 0, 0, {}, {20}, {0}, Bytes(4, 's'));
    assert(!check(base, patch, Bytes(4, 's')));  // read before output
    assert(!vd_delta::unpack(view(base), view(Bytes{0xd6, 0xc3, 0xc4, 0, 4, 255, 255, 255, 255, 255, 0})));
    printf("Local patch decoder passed all 256 opcodes, address caches, overlap, prior windows, checksums and bounds.\n");
}
