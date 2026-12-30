// SDK helpers for GX. Pointers to matrices and command lists frequently
// refer to the native stack, outside the 32-bit DS bus.
#include "components.h"
#include "../platform/platform.h"
#include "cpu_clear_copy_fill_bytes.h"
#include "cpu_copy_clear_16.h"
#include "dma_copy_fill_wait_5.h"
#include "dma_copy_fill_wait_6.h"
#include "fifo_clear_nop.h"
#include "interrupt_control.h"
#include "interrupt_control_4.h"
#include "vram_load_3d_graphics.h"
#include "zero_36_bytes.h"
#include <string.h>

namespace {
bool send(const void *src, volatile void *dest, u32 count) {
    uintptr_t offset = (uintptr_t)dest - (uintptr_t)hw_io;
    if (offset < 0x400 || offset >= 0x600) return false;
    if (count) hw_g3_write_block((uint32_t)offset, src, count);
    return true;
}

void copy(const void *src, void *dest, u32 words) {
    if (send(src, dest, words)) return;
    // Forward copies preserve the SDK's overlap behavior.
    for (u32 i = 0; i < words; ++i) {
        u32 word;
        memcpy(&word, (const u8 *)src + i * 4, 4);
        memcpy((u8 *)dest + i * 4, &word, 4);
    }
}
}

extern "C" {
void MI_Copy32B(const void *src, void *dst) { copy(src, dst, 8); }
void MI_Copy36B(const void *src, void *dst) { copy(src, dst, 9); }
void MI_Copy48B(const void *src, void *dst) { copy(src, dst, 12); }
void MI_Copy64B(const void *src, void *dst) { copy(src, dst, 16); }
void MI_Zero36B(void *dst) { memset(dst, 0, 36); }
void GX_SendFifo48B(const void *src, void *dst) { copy(src, dst, 12); }
void GXi_NopClearFifo128_(void *dst) {
    static const u32 zeros[128] = {};
    send(zeros, dst, 128);
}

void MIi_CpuSend32(const void *src, vu32 *dest, u32 bytes) {
    if (send(src, dest, bytes / 4)) return;
    for (u32 i = 0; i < bytes / 4; ++i) *dest = ((const u32 *)src)[i];
}
void MIi_CpuCopy16(const void *src, void *dst, s32 bytes) {
    for (s32 i = 0; i < bytes / 2; ++i) ((u16 *)dst)[i] = ((const u16 *)src)[i];
}
void MIi_CpuClear16(u16 data, void *dst, s32 bytes) {
    for (s32 i = 0; i < bytes / 2; ++i) ((u16 *)dst)[i] = data;
}

void OSi_EnterDmaCallback(u32 channel, void (*callback)(u32), u32 arg) {
    if (channel >= 4) return;
    auto &info = OSi_IrqCallbackInfo[channel];
    info.mFunc = callback;
    info.mArg = arg;
    u32 mask = 0x100u << channel;
    info.mEnable = OS_EnableIrqMask(mask) & mask;
}

// The SDK initializes the edge, fog and toon tables using channel 3.
// Preserve DMA register state and completion IRQs for bus destinations.
void MI_DmaFill32Async(u32 channel, void *dst, u32 data, u32 bytes, void (*callback)(u32), u32 arg) {
    if (channel >= 4) return;
    if (!bytes) {
        if (callback) callback(arg);
        return;
    }
    if ((bytes & 3) || bytes / 4 > 0x200000) return;
    u32 target = vd_bus_address(dst, bytes);
    if (!target && vd_bus_address(dst, 1)) return; // straddles the end of a bus region
    u32 from = 0x040000e0 + channel * 4;
    memcpy(vd_memory_range(from, 4), &data, 4);
    u32 ctl = 0x85000000 | ((bytes / 4) & 0x1fffff);
    if (callback) {
        OSi_EnterDmaCallback(channel, callback, arg);
        ctl |= 0x40000000;
    }
    if (target) {
        vd_dma_start(channel, from, target, ctl);
    } else {
        // Destinations belonging to trusted SDK code can also be host RAM.
        MIi_CpuClear32(data, dst, bytes);
        if (callback) {
            irq_raise(0x100u << channel);
            if (game_is_running()) irq_poll();
        }
    }
}
void MI_DmaFill32(u32 channel, void *dst, u32 data, u32 bytes) {
    MI_DmaFill32Async(channel, dst, data, bytes, nullptr, 0);
}
}
