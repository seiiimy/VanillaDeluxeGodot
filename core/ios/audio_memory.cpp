#include "components.h"
#include "audio_memory.h"
#include "../hw/snd_internal.h"

int snd_muted;
static uint8_t *samples;
static uint32_t capacity;
static uint32_t origin;

void vd_audio_bind(uint8_t *data, uint32_t size, uint32_t base) {
    spu_reset();
    samples = data;
    origin = base;
    capacity = data && base && (uint64_t)base + size <= 0x100000000ULL ? size : 0;
}

uint8_t *vd_audio_range(uint32_t address, uint64_t offset, uint32_t size) {
    if (address < origin || offset > capacity) return nullptr;
    uint64_t start = (address - origin) + offset;
    if (!samples || start > capacity || size > capacity - start) return nullptr;
    return samples + start;
}

void vd_audio_run(uint32_t cycles) { spu_run(cycles); }
uint32_t vd_audio_read(int16_t *stereo, uint32_t frames) {
    if (!stereo) return 0;
    uint32_t ready = snd_ready();
    if (frames > ready) frames = ready;
    if (frames) snd_mix(stereo, (int)frames);
    return frames;
}
