// Fixed register storage for the mobile hardware components.
#include "registers.h"
#include "components.h"
#include "gfx2d.h"
alignas(64) uint8_t hw_io[0x2000];
alignas(64) uint8_t hw_pal[0x800];
alignas(64) uint8_t hw_vram[0x8a4000];
alignas(64) uint8_t hw_oam[0x800];
alignas(64) uint8_t hw_shared[0x1000];
uint32_t hw_frame;
uint32_t hw_screen[2][192][256];
int hw_top_is_main;
#include "../hw/divider.inl"

namespace {
alignas(64) uint8_t mainRam[4 * 1024 * 1024];
struct Block { uint32_t address, size; uint8_t *data; };
const Block blocks[] = {
    {0x02000000, sizeof(mainRam), mainRam},
    {0x027ff000, sizeof(hw_shared), hw_shared},
    {0x04000000, sizeof(hw_io), hw_io},
    {0x05000000, sizeof(hw_pal), hw_pal},
    {0x06000000, sizeof(hw_vram), hw_vram},
    {0x07000000, sizeof(hw_oam), hw_oam}
};
}

uint8_t *vd_memory_range(uint32_t address, uint32_t bytes) {
    for (const auto &block : blocks) {
        if (!bytes || bytes > block.size || address < block.address) continue;
        const uint32_t offset = address - block.address;
        if (offset <= block.size - bytes) return block.data + offset;
    }
    return nullptr;
}

uint32_t vd_bus_address(const void *data, uint32_t bytes) {
    const uintptr_t address = (uintptr_t)data;
    for (const auto &block : blocks) {
        if (!bytes || bytes > block.size || address < (uintptr_t)block.data) continue;
        const uintptr_t offset = address - (uintptr_t)block.data;
        if (offset <= block.size - bytes) return block.address + (uint32_t)offset;
    }
    return 0;
}

int vd_render_screens(const uint32_t *layer3d, uint32_t *main_surface,
                      uint32_t *sub_surface, uint32_t pixels) {
    if (!main_surface || !sub_surface || pixels < 256 * 192) return 0;
    const uintptr_t a = (uintptr_t)main_surface, b = (uintptr_t)sub_surface;
    if ((a < b ? b - a : a - b) < sizeof hw_screen[0]) return 0;
    gfx2d_frame_begin();
    for (int y = 0; y < 192; ++y) {
        gfx2d_line(0, y, layer3d ? layer3d + y * 256 : nullptr, main_surface + y * 256);
        gfx2d_line(1, y, nullptr, sub_surface + y * 256);
    }
    gfx2d_frame_end();
    return 1;
}
