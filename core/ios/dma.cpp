// The Windows DMA registers store process pointers. Here all registers and
// latched cursors stay in the 32-bit bus domain, including repeat transfers.
#include "../platform/platform.h"
#include "components.h"
#include <string.h>

namespace {
constexpr uint32_t enable = 1u << 31, repeat = 1u << 25, irq = 1u << 30;
struct Cursor { uint32_t src, dst; };
Cursor cursor[4];

volatile uint32_t *regs(unsigned channel) {
    return (volatile uint32_t *)(hw_io + 0xb0 + channel * 12);
}

// Resolve the entire span before the first write, including backward copies.
// A regular write may never straddle the geometry command ports.
uint8_t *resolve(uint32_t address, int stride, uint32_t count, uint32_t unit, bool write) {
    uint32_t distance = stride ? (count - 1) * unit : 0;
    if (stride < 0 && address < distance) return nullptr;
    uint32_t first = stride < 0 ? address - distance : address;
    uint32_t bytes = distance + unit;
    if (write && first < 0x04000600 && uint64_t(first) + bytes > 0x04000400) return nullptr;
    auto base = vd_memory_range(first, bytes);
    return base && stride < 0 ? base + distance : base;
}

bool transfer(unsigned channel, bool execute) {
    auto r = regs(channel);
    uint32_t ctl = r[2], count = ctl & 0x1fffff;
    if (!count) count = 0x200000;
    int unit = (ctl & (1u << 26)) ? 4 : 2;
    unsigned srcMode = (ctl >> 23) & 3, dstMode = (ctl >> 21) & 3;
    if (srcMode == 3) return false;
    int sourceStep = srcMode == 2 ? 0 : srcMode == 1 ? -unit : unit;
    int targetStep = dstMode == 2 ? 0 : dstMode == 1 ? -unit : unit;
    auto &c = cursor[channel];
    uint32_t from = c.src & ~(unit - 1u), to = c.dst & ~(unit - 1u);
    bool geometry = to >= 0x04000400 && to < 0x04000600;
    unsigned timing = (ctl >> 27) & 7;
    if (geometry && (unit != 4 || targetStep)) return false;
    // As on desktop, a geometry FIFO request drains synchronously. A
    // repeating FIFO has no subsequent trigger in this implementation.
    if (timing == 7 && (!geometry || to >= 0x04000440 || (ctl & repeat))) return false;
    auto source = resolve(from, sourceStep, count, unit, false);
    auto target = geometry ? nullptr : resolve(to, targetStep, count, unit, true);
    if (!source || (!geometry && !target)) return false;
    if (!execute) return true;
    uint32_t bytes = count * unit;
    if (geometry) {
        uint32_t port = to - 0x04000000;
        if (sourceStep == 4) hw_g3_write_block(port, source, count);
        else for (int i = 0; i < (int)count; ++i) {
            uint32_t value;
            memcpy(&value, source + sourceStep * i, 4);
            hw_g3_write(port, value);
        }
    } else if (sourceStep == unit && targetStep == unit && (from + bytes <= to || to + bytes <= from)) {
        memcpy(target, source, bytes);
    } else {
        // The DS copies one unit at a time. Overlap can feed the next read.
        for (int i = 0; i < (int)count; ++i) {
            uint32_t word;
            memcpy(&word, source + sourceStep * i, unit);
            memcpy(target + targetStep * i, &word, unit);
        }
    }
    c.src = from + sourceStep * count;
    c.dst = dstMode == 3 ? r[1] : to + targetStep * count;
    if (!(ctl & repeat) || !((ctl >> 27) & 7)) r[2] = ctl & ~enable;
    if (ctl & irq) irq_raise(0x100u << channel);
    return true;
}

void trigger(unsigned timing) {
    for (unsigned ch = 0; ch < 4; ++ch) {
        auto r = regs(ch);
        uint32_t ctl = r[2];
        if ((ctl & enable) && ((ctl >> 27) & 7) == timing && !transfer(ch, true))
            r[2] = ctl & ~enable;
    }
}
}

void dma_reset() {
    for (unsigned ch = 0; ch < 4; ++ch) {
        cursor[ch] = {};
        regs(ch)[2] = 0;
    }
}
void dma_on_vblank() { trigger(1); }
void dma_on_hblank() { trigger(2); }

int vd_dma_start(uint32_t channel, uint32_t source, uint32_t target, uint32_t control) {
    if (channel >= 4) return 0;
    auto r = regs(channel);
    r[0] = source;
    r[1] = target;
    r[2] = control;
    cursor[channel] = {source, target};
    if (!(control & enable)) return 1;
    unsigned timing = (control >> 27) & 7;
    bool now = timing == 0 || timing == 7;
    if ((!now && timing > 2) || !transfer(channel, now)) {
        r[2] = control & ~enable;
        return 0;
    }
    if (now && game_is_running()) irq_poll();
    return 1;
}
