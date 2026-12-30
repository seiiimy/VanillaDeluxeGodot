#include "../platform/platform.h"
#include "dma_copy_fill_wait_5.h"
#include "interrupt_control_4.h"
#include <stdlib.h>

// interrupt_control_8.c reads gWordBase as u32 slots on the 32-bit core.
// Match the SDK setter's native function-pointer stride on ARM64.
extern "C" void (*OS_GetIrqFunction(u32 bits))(u32) {
    for (unsigned i = 0; i < 22; ++i, bits >>= 1) {
        if (!(bits & 1)) continue;
        if (i >= 8 && i <= 11) return OSi_IrqCallbackInfo[i - 8].mFunc;
        if (i >= 3 && i <= 6) return OSi_IrqCallbackInfo[i + 1].mFunc;
        return (void (*)(u32)) gWordBase[i];
    }
    return nullptr;
}

extern "C" void hw_panic(const char *, ...) {
    abort();
}

// The desktop port defines these alongside DMA and virtual peripheral
// services. Only the SDK scheduler dependencies are linked here.
extern "C" void HaltWithRegisters() { abort(); }

extern "C" void OSi_IdleThreadProc() {
    OS_EnableInterrupts();
    for (;;) OS_Halt();
}

extern "C" void MIi_CpuClear32(u32 data, void *dst, u32 size) {
    auto out = (u32 *)dst;
    for (s32 left = (s32)size; left > 0; left -= 4) *out++ = data;
}
