// Single-owner mobile frame driver. Keep scanline order aligned with
// platform/sys_boot.cpp and the button and stylus fields with sys_services.cpp.
#include "components.h"
#include "party.h"
#include "rom.h"
#include "../platform/platform.h"
#include "autoload_3/main_thread_and_idle_thread_stack.h"
#include "autoload_3/thread_and_vram_state.h"
#include "interrupt_control_4.h"
#include "interrupt_table_init.h"
#include "registers.h"
#include "gfx2d.h"
#include "gfx3d.h"
#include <string.h>

int hw_line;
uint8_t hw_mic_level;
static bool running, stepping;
static uint32_t extraTicks;
alignas(16) static uint32_t picture3d[256 * 192];
static void (*initialHandlers[22])(void);

uint64_t hw_ticks() {
    uint64_t lines = (uint64_t)hw_frame * 263 + (hw_line + 71) % 263;
    return lines * (355 * 6) / 64 + extraTicks++;
}

static void input(uint32_t pad, int x, int y) {
    // Keep the shared DS byte layout independent of native pointer width.
    constexpr unsigned work = 0xc00;
    static const uint8_t levels[] = {0, 12, 24, 36, 48, 80, 128, 200};
    hw_mic_level = levels[(pad >> 12) & 7];
    reg_PAD_KEYINPUT = ~pad & 0x3ff;
    uint16_t xy = (~pad & 0xc00) | 0x2000;
    uint32_t touch = 0;
    if ((unsigned)x < 256 && (unsigned)y < 192)
        touch = (x * 16 + 8) | ((y * 16 + 8) << 12) | (1 << 24);
    memcpy(hw_shared + work + 0x3a8, &xy, sizeof xy);
    memcpy(hw_shared + work + 0x3aa, &touch, sizeof touch);
    memcpy(hw_shared + work + 0x3c, &hw_frame, sizeof hw_frame);
}

// Restore exactly the latch written by input(), leaving frame time alone.
void frame_save_pad(PartySnapshot &out) {
    uint16_t keys = reg_PAD_KEYINPUT;
    memcpy(out.hardware, &keys, sizeof keys);
    memcpy(out.hardware + 2, hw_shared + 0xc00 + 0x3a8, 6);
    out.hardware[8] = hw_mic_level;
}

void frame_restore_pad(const PartySnapshot &in) {
    uint16_t keys;
    memcpy(&keys, in.hardware, sizeof keys);
    reg_PAD_KEYINPUT = keys;
    memcpy(hw_shared + 0xc00 + 0x3a8, in.hardware + 2, 6);
    hw_mic_level = in.hardware[8];
}

int vd_frame_start(void (*entry)(void *)) {
    if (!entry || running || game_is_running()) return 0;
    memcpy(initialHandlers, gWordBase, sizeof initialHandlers);
    memset(OSi_IrqCallbackInfo, 0, sizeof(OSIrqCallbackInfo) * 8);
    OSi_ThreadInfo = {};
    OSi_LauncherThread = {};
    OSi_IdleThread = {};
    OSi_CurrentThreadPtr = nullptr;
    OSi_StackForDestructor = nullptr;
    OSi_SystemCallbackInSwitchThread = nullptr;
    OSi_IsThreadInitialized = OSi_ThreadIdCount = OSi_RescheduleCount = 0;
    OS_InitIrqTable();
    memset(hw_io, 0, sizeof hw_io);
    memset(hw_pal, 0, sizeof hw_pal);
    memset(hw_vram, 0, sizeof hw_vram);
    memset(hw_shared, 0, sizeof hw_shared);
    rom_session_begin();
    for (size_t i = 0; i < sizeof hw_oam; i += 4) {
        uint32_t disabled = 0x200;
        memcpy(hw_oam + i, &disabled, sizeof disabled);
    }
    hw_line = 192;
    hw_frame = hw_idle_yields = extraTicks = 0;
    reg_OS_PAUSE = 1;
    input(0, -1, -1);
    party_reset();
    vram_reset();
    dma_reset();
    gfx3d_reset();
    host_fibers_begin();
    game_start(entry);
    running = true;
    return 1;
}

int vd_frame_stop() {
    if (!running || stepping) return 0;
    // Archive registration restores the SDK interrupt mask. No pending
    // game handler may run on the host stack after its threads are gone.
    reg_OS_IME = 0;
    game_shutdown();
    gfx3d_shutdown();
    host_fibers_end();
    memcpy(gWordBase, initialHandlers, sizeof initialHandlers);
    rom_session_end();
    party_reset();
    running = false;
    return 1;
}

static void begin_line(int y) {
    hw_line = y;
    reg_GX_VCOUNT = y;
    uint16_t stat = reg_GX_DISPSTAT & ~7;
    if (y >= 192 && y < 262) stat |= 1;
    if (((stat >> 8) | ((stat & 0x80) << 1)) == y) stat |= 4;
    reg_GX_DISPSTAT = stat;
    if ((stat & 0x24) == 0x24) hw_irq(4);
}

static void end_line() {
    if (hw_line < 192) dma_on_hblank();
    reg_GX_DISPSTAT |= 2;
    if (reg_GX_DISPSTAT & 0x10) hw_irq(2);
}

int vd_frame_step(uint32_t pad, int x, int y, const uint32_t *layer3d) {
    const VDPad first = {(uint16_t)pad, (int16_t)((unsigned)x < 256 ? x : -1),
                         (int16_t)((unsigned)y < 192 ? y : -1)};
    return vd_frame_step_party(&first, 1, 0, layer3d);
}

int vd_frame_step_party(const VDPad *pads, unsigned players, unsigned layouts, const uint32_t *layer3d) {
    if (!running || stepping || !pads || !players || players > 4 || layouts > 15) return 0;
    stepping = true;
    if (!hw_frame) game_run();
    ++hw_frame;
    begin_line(192);
    input(pads[0].buttons, pads[0].touch_x, pads[0].touch_y);
    party_latch(pads, players, layouts);
    // Latch the submitted list before VBlank DMA or any game handler can
    // submit a new one. Texture uploads during VBlank affect this frame.
    gfx3d_vblank();
    dma_on_vblank();
    if (reg_GX_DISPSTAT & 8) irq_raise(1);
    game_run();
    hw_top_is_main = (reg_GX_POWCNT >> 15) & 1;
    end_line();
    for (int line = 193; line < 263; ++line) {
        begin_line(line);
        end_line();
    }
    gfx2d_frame_begin();
    if (!layer3d && ((reg_GX_DISPCNT & 8) || (reg_GX_DISPCAPCNT & 0x80000000))) {
        // Always use a DS-sized surface, even if another view was widened.
        gfx3d_view view = {};
        view.scale = 1;
        view.blend = 1;
        gfx3d_render_view(picture3d, &view);
        layer3d = picture3d;
    }
    for (int line = 0; line < 192; ++line) {
        begin_line(line);
        gfx2d_line(0, line, layer3d ? layer3d + line * 256 : nullptr, hw_screen[0][line]);
        gfx2d_line(1, line, nullptr, hw_screen[1][line]);
        end_line();
    }
    gfx2d_frame_end();
    stepping = false;
    return 1;
}

const uint32_t *vd_frame_display(unsigned screen) {
    if (!running || stepping || !hw_frame || screen > 1) return nullptr;
    return hw_screen[screen ^ !hw_top_is_main][0];
}

int vd_frame_copy(void *rgba, uint32_t bytes) {
    static_assert(sizeof hw_screen == VD_FRAME_BYTES);
    if (!rgba || bytes < VD_FRAME_BYTES) return 0;
    const auto top = vd_frame_display(0);
    const auto bottom = vd_frame_display(1);
    if (!top || !bottom) return 0;
    // Both spans have the same length. Reject overlap before either copy
    // so the caller cannot corrupt a swapped pair of display buffers.
    const uintptr_t dst = (uintptr_t)rgba, src = (uintptr_t)hw_screen;
    if ((dst < src ? src - dst : dst - src) < VD_FRAME_BYTES) return 0;
    memcpy(rgba, top, sizeof hw_screen[0]);
    memcpy((uint8_t *)rgba + sizeof hw_screen[0], bottom, sizeof hw_screen[1]);
    return 1;
}
