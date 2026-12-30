// Host-only smoke checks. No device, audio output, ROM or network required.
#include "components.h"
#include "audio_memory.h"
#include "snd_internal.h"
#include "registers.h"
#include "fixed_vector_math_4.h"
#include <string.h>

// The host math probe links without the 3D command processor.
extern "C" void MI_Copy48B(const void *src, void *dst) {
    __builtin_memmove(dst, src, 48);
}

extern "C" int vd_math_probe() {
    const uint32_t bases[] = {0x02000000, 0x027ff000, 0x04000000, 0x05000000, 0x06000000, 0x07000000};
    for (auto base : bases) {
        auto p = vd_memory_range(base + 4, 12);
        if (!p || vd_bus_address(p, 12) != base + 4) return 4;
    }
    if (vd_memory_range(0x023fffff,2) || vd_memory_range(0x068a3fff,2) ||
        vd_memory_range(0xfffffff0,32) || vd_bus_address(&bases, 4)) return 5;
    static uint32_t main[256*192], sub[256*192];
    if (vd_render_screens(nullptr, main, main + 1, 256*192) ||
        vd_render_screens(nullptr, main, sub, 256*192 - 1)) return 6;
    // Main backdrop red, sub backdrop blue. No game assets or display needed.
    hw_io[0x305] = 2;  // POWCNT1 enables the second engine.
    hw_io[2] = hw_io[0x1002] = 1;
    hw_pal[0] = 31;
    hw_pal[0x401] = 0x7c;
    if (!vd_render_screens(nullptr, main, sub, 256*192)) return 7;
    for (unsigned i=0; i<256*192; ++i)
        if ((main[i]&255)<240 || (main[i]&0xffff00) ||
            (sub[i]&65535) || ((sub[i]>>16)&255)<240) return 8;
    reg_CP_DIVCNT = 0;
    reg_CP_DIV_NUMER = (uint32_t)-17;
    reg_CP_DIV_DENOM = 5;
    if ((int64_t)hw_div_quotient() != -3 || (int64_t)hw_div_remainder() != -2) return 1;
    reg_CP_SQRTCNT = 1;
    reg_CP_SQRT_PARAM = (uint64_t)1 << 54;
    if (hw_sqrt_root() != (1u << 27)) return 2;
    Vec3 v{3*4096, 4*4096, 0};
    return VEC_Mag(&v) != 5*4096 ? 3 : 0;
}

extern "C" int vd_audio_probe() {
    uint8_t bytes[128];
    memset(bytes, 32, sizeof bytes);
    int16_t frames[128] = {};
    const uint32_t origin = 0x02000000;
    vd_audio_bind(bytes, sizeof bytes, origin);
    if (vd_audio_range(origin,124,4) != bytes+124 || vd_audio_range(origin-1,0,4) ||
        vd_audio_range(origin,125,4) || vd_audio_range(origin,UINT64_MAX,1)) return 1;
    spu_set_source(0, origin, 0, 16);
    spu_set_timer(0, (uint16_t)(65536 - SPU_FRAME_CYCLES));
    spu_set_cnt(0, 0x8840007fu);
    vd_audio_run(64 * SPU_FRAME_CYCLES);
    if (vd_audio_read(frames,64) != 64 || vd_audio_read(frames,1)) return 2;
    if (!frames[100] || frames[100] != frames[101]) return 3;
    vd_audio_bind(bytes, 128, 0xffffffc0u);
    if (vd_audio_range(0xffffffc0u,0,4)) return 4;
    vd_audio_bind(nullptr, 0, 0);
    return 0;
}
