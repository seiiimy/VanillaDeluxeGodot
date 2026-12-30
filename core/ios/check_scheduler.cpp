// Linked only by tools/check_ios_scheduler.py. No actual OS or ROM needed.
#include "../platform/platform.h"
#include "../platform/host_fiber.h"
#include "components.h"
#include "party.h"
#include "coop.h"
#include "fixed_arctangent.h"
#include "fixed_vector_math_3.h"
#include "main/slot_input.h"
#ifdef VD_CHECK_PREVIEW
#include "preview.h"
#endif
#include "ov010/countdown_timer.h"
#include "autoload_2/process_kinds.h"
#include "autoload_3/thread_and_vram_state.h"
#include "autoload_3/main_thread_and_idle_thread_stack.h"
#include "dma_copy_fill_wait_5.h"
#include "interrupt_table_init.h"
#include "registers.h"
#include "thread_scheduler_2.h"
#include "thread_sync_and_console_info_7.h"
#include "thread_sync_and_console_info_8.h"
#include "gfx3d.h"
#include "background_pointer_getters.h"
#include "cpu_clear_copy_fill_bytes.h"
#include "dma_copy_fill_wait_6.h"
#include "geometry_clear_fog_and_matrix_stack.h"
#include "file_archive_access_3.h"
#include "file_archive_access_4.h"
#include "file_archive_access_5.h"
#include "file_archive_access_6.h"
#include "file_archive_access_7.h"
#include "file_handle_setup.h"
#include "overlay_rom_loader.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

// Standalone ARM64 test image, without the OS C library. Preserve alignment
// and track allocation sizes because the renderer grows several buffers.
// free() is a no-op in this test executable. Retain space for the extra
// four-seat and restart sessions' stacks after the 176-area sweep.
alignas(16) static uint8_t pool[16 << 20];
static size_t used;
void *malloc(size_t n) {
    if (n > sizeof pool || n + 16 > sizeof pool - used) return nullptr;
    memcpy(pool + used, &n, sizeof n);
    auto ptr = pool + used + 16;
    used += (n + 31) & ~(size_t)15;
    return ptr;
}
void *calloc(size_t n, size_t size) {
    if (size && n > sizeof pool / size) return nullptr;
    auto ptr = malloc(n * size);
    return ptr ? memset(ptr, 0, n * size) : nullptr;
}
void *realloc(void *p, size_t n) {
    auto next = malloc(n);
    if (p && next) {
        size_t old;
        memcpy(&old, (uint8_t *)p - 16, sizeof old);
        memcpy(next, p, old < n ? old : n);
    }
    return next;
}
void free(void *) {}
void operator delete(void *p, size_t) noexcept { free(p); }
void abort() { __builtin_trap(); }
extern "C" void __cxa_pure_virtual() { abort(); }
double fabs(double x) { return __builtin_fabs(x); }
float fabsf(float x) { return __builtin_fabsf(x); }
double floor(double x) { return __builtin_floor(x); }
float floorf(float x) { return __builtin_floorf(x); }
double sqrt(double x) { return __builtin_sqrt(x); }
float sqrtf(float x) { return __builtin_sqrtf(x); }
float fminf(float x, float y) { return __builtin_fminf(x, y); }
float fmaxf(float x, float y) { return __builtin_fmaxf(x, y); }
// Unused HD model metadata and interpolation paths should never execute.
float logf(float) { abort(); }
void qsort(void *, size_t, size_t, int (*)(const void *, const void *)) { abort(); }
char *strncpy(char *, const char *, size_t) { abort(); }
int strncmp(const char *, const char *, size_t) { abort(); }
#ifdef __APPLE__
// This freestanding test image has no libSystem. Keep Clang's checks active.
extern "C" {
uintptr_t __stack_chk_guard = 0x5a714c8e12d38000ULL;
void __stack_chk_fail() { abort(); }
void bzero(void *p, size_t n) { memset(p, 0, n); }
}
#endif
void *memcpy(void *d, const void *s, size_t n) {
    for (size_t i = 0; i < n; ++i) ((u8 *)d)[i] = ((const u8 *)s)[i];
    return d;
}
void *memset(void *d, int c, size_t n) {
    for (size_t i = 0; i < n; ++i) ((u8 *)d)[i] = c;
    return d;
}
int memcmp(const void *a, const void *b, size_t n) {
    for (size_t i = 0; i < n; ++i) {
        int diff = ((const u8 *)a)[i] - ((const u8 *)b)[i];
        if (diff) return diff;
    }
    return 0;
}
void *memmove(void *d, const void *s, size_t n) {
    if ((uintptr_t)d < (uintptr_t)s) return memcpy(d, s, n);
    while (n) { --n; ((u8 *)d)[n] = ((const u8 *)s)[n]; }
    return d;
}

static OSThread worker;
static OSMutex mutex;
alignas(16) static u8 worker_stack[512];
static u32 phase, irq, seen;
static u8 snapshot[8192];

static void on_irq(u32) {
    if (OS_GetProcMode() == 18 && game_is_running()) ++irq;
}

static void run_worker(u32 arg) {
    if (arg != 77 || OSi_ThreadInfo.mUnk_04 != &worker || phase != 1) abort();
    phase = 2;
    OS_LockMutex(&mutex);
    if (phase != 3 || mutex.mHolder != &worker) abort();
    phase = 4;
    OS_SleepThread(&OSi_IrqThreadQueue);
    if (irq != 3 || OSi_ThreadInfo.mUnk_04 != &worker) abort();
    // Return through OS_ExitThread. It must release our mutex and wake the joiner.
    phase = 5;
}

static void run_main(void *) {
    // Keep a stack-local counter live across two host resumes and a rewind.
    volatile u32 local = 123;
    if ((uintptr_t)&local <= UINT32_MAX || ((uintptr_t)&worker <= UINT32_MAX)) abort();
    OS_InitThread();
    OS_InitMutex(&mutex);
    OS_LockMutex(&mutex);
    worker.mR4 = worker.mR5 = worker.mPcPlus4 = 0xdeadbeef;
    OS_CreateThread(&worker, run_worker, 77, worker_stack + sizeof worker_stack, sizeof worker_stack, 8);
    if (OS_GetStackStatus(&worker) || OS_GetStackStatus(&OSi_LauncherThread) ||
        OS_GetStackStatus(&OSi_IdleThread)) abort();
    phase = 1;
    OS_WakeupThreadDirect(&worker);
    if (phase != 2 || OSi_ThreadInfo.mUnk_04 != &OSi_LauncherThread || mutex.mQueue.mHead != &worker) abort();
    OS_EnableInterrupts();
    for (;;) {
        hw_wait_vblank();
        seen = ++local;
        irq_poll();
        if (seen == 126) {
            phase = 3;
            OS_UnlockMutex(&mutex);
            if (phase != 4 || OSi_IrqThreadQueue.mHead != &worker) abort();
            OS_JoinThread(&worker);
            if (!OS_IsThreadTerminated(&worker) || phase != 5 || mutex.mHolder) abort();
            phase = 6;
        }
    }
}

static int test_course_image() {
    // One named root file sets the game's file ID origin. The two area
    // resources are opened by their game table IDs, just as on a full card.
    static u8 image[0x1b00];
    const u8 names[] = {8,0,0,0,0,0,1,0, 7,'0','0','D','U','M','M','Y',0};
    const u32 table[] = {0x200, sizeof names, 0x220, 0x2b7 * 8};
    const u32 files[] = {0x1800,0x18c4, 0x1900,0x190c, 0x1a00,0x1ac4, 0x1900,0x190c};
    const u32 parts[][2] = {{112,32}, {}, {}, {}, {}, {144,20}, {164,16}, {180,16}};
    const u16 bounds[] = {0,0,500,100};
    const u16 coords[] = {48,32};
    const u16 placement[] = {3,1,2,4,5,0xffff};
    memcpy(image + 12, "A2DE", 4);
    memcpy(image + 0x40, table, sizeof table);
    memcpy(image + 0x200, names, sizeof names);
    memcpy(image + 0x220 + 0x2b3 * 8, files, sizeof files);
    auto course = image + 0x1800;
    memcpy(course, parts, sizeof parts);
    memcpy(course + 144, coords, sizeof coords);
    course[144 + 8] = 3; // header ID 0 is absent, use the first record
    course[164] = 9;
    memset(course + 176, 255, 4);
    memcpy(course + 180, bounds, sizeof bounds);
    memcpy(image + 0x1900, placement, sizeof placement);
    memcpy(image + 0x1a00, course, 196);
    image[0x1a03] = 255; // invalid first table offset
    VDCourseStart start;
    VDCourseObject object;
    VDCourseTile tile;
    if (!vd_rom_mount(image, sizeof image) || !vd_course_open(0, 4, &start) || start.entry != 3 ||
        start.x[0] != 56 * 4096 || start.y[0] != -48 * 4096 || start.x[3] != 36 * 4096 ||
        start.right != 500 || start.bottom != 100 || start.tile_count != 1) return 84;
    if (vd_course_open(1, 1, &start) || vd_course_open_entry(0, 1, 0, &start) ||
        !vd_course_object(0, &object) || object.kind != 9 || !vd_course_tile(0, &tile) ||
        tile.width != 4 || vd_course_tile(1, &tile)) return 85;
    if (vd_course_build_map(42) || vd_course_map_cell(0, 0) != -1 || vd_course_draw_map(0, 0) ||
        vd_course_load_scenery() != -1) return 87;
    if (!vd_rom_unmount() || vd_course_object(0, &object)) return 86;
    return 0;
}

static int courseResult = 66;
static bool terrain(u32 tile, u32 expected, u64 flags = 0, u8 timer = 0, u8 alternate = 0, u8 giants = 0) {
    VDTerrainState state = {flags, timer, alternate, giants};
    u32 value;
    return vd_course_tile_flags(tile, &state, &value) && value == expected;
}

static int course_checks() {
    VDCourseStart start;
    VDCourseObject object;
    VDCourseTile tile;
    // A host-staged area remains available when control enters the game.
    if (!vd_course_object(0, &object) || object.kind != 93 || object.tile_x != 18 ||
        object.tile_y != 29 || object.parameter != 69633 || object.rectangle != 0) return 67;
    if (!vd_course_tile(0, &tile) || tile.kind != 0x1033 || tile.x != 6 || tile.y != 31 ||
        tile.width != 2 || tile.height != 2) return 68;
    if (vd_course_object(92, &object) || vd_course_tile(869, &tile) ||
        vd_course_open(180, 1, &start) || vd_course_open(0, 5, &start)) return 69;
    if (!vd_course_open(0, 4, &start)) return 70;
    const u32 records[] = {1,1,1,1,1,12,92,1,4,1,0,8,0,5};
    if (memcmp(start.records, records, sizeof records) || start.tile_count != 869 ||
        start.seconds != 400 || start.world != 1 || start.course != 1 || start.area != 1) return 71;
    if (start.entry || start.rectangle || start.zoom != 4096 || start.players != 4 ||
        start.left != 112 || start.right != 4968 || start.top != 224 || start.bottom != 512) return 72;
    const int x[] = {240,224,232,220};
    for (u32 i = 0; i < 4; ++i)
        if (start.x[i] != x[i] * 4096 || start.y[i] != -480 * 4096) return 73;
    for (u32 i = 0; i < start.records[6]; ++i) if (!vd_course_object(i, &object)) return 74;
    for (u32 i = 0; i < start.tile_count; ++i) if (!vd_course_tile(i, &tile)) return 75;
    if (!vd_course_open(1, 2, &start) || start.area != 2 || start.records[6] != 45 ||
        start.tile_count != 165 || start.x[2] || vd_course_object(45, &object)) return 76;
    if (!vd_course_open(2, 1, &start) || start.area != 3 || start.records[7] != 2 ||
        start.records[6] != 5 || start.tile_count != 238 || start.x[1]) return 77;
    if (vd_course_open_entry(0, 1, 127, &start) || !vd_course_tile(237, &tile) ||
        vd_course_tile(238, &tile)) return 80;
    // Independent totals from the supplied 1.19 course and background files.
    u32 totals[14] = {}, tiles = 0, pages = 0;
    u32 bg1 = 0, bg3 = 0;
    for (u32 flat = 0; flat < 180; ++flat) {
        int ok = vd_course_open(flat, 4, &start);
        if (flat == 47 || flat == 77 || flat == 108 || flat == 133) {
            if (ok) return 81; // no entries, no rectangles
            continue;
        }
        if (flat == 49 || flat == 55) {
            // Entry zero has no matching rectangle. Select the room's
            // valid pipe exit by ID instead of assigning an arbitrary view.
            if (ok) return 82;
            ok = vd_course_open_entry(flat, 4, flat == 49 ? 2 : 1, &start);
        }
        if (!ok) return 1000 + flat;
        if (vd_course_map_cell(0, 0) != -1) return 88;
        u32 count = vd_course_build_map(42);
        if (!count) return 2000 + flat;
        // The native heap clears the unwritten tail of each offset file.
        u32 padded = flat == 140 ? 68 : (flat == 30 || flat == 143 || flat == 175);
        if (vd_course_map_fallbacks() != padded || vd_course_map_skipped() != (flat == 10)) return 3000 + flat;
        if ((flat == 140 && vd_course_map_cell(66, 44) != 0x3e0) ||
            (flat == 143 && vd_course_map_cell(289, 32) != 0x190) ||
            (flat == 10 && vd_course_map_cell(368, 46) != 499)) return 96;
        if ((flat == 28 && count != 98) || (flat == 169 && count != 23)) return 89;
        if ((flat == 28 && !terrain(0x19c, 0x10000)) || (flat == 169 && !terrain(0x19c, 0))) return 5000 + flat;
        if (flat == 14 && (!terrain(0x11d, 0x15000) || !terrain(0x11d, 0x14000, 0, 0, 1))) return 5100;
        if (flat == 21 && !terrain(0x31, 0x05500435)) return 5106;
        if (flat == 58 && (!terrain(0x1a5, 0x207007) || !terrain(0x1a5, 0x10000, 1 << 13) ||
                           !terrain(0x1b4, 0x800000a, 1 << 13))) return 5101;
        if (flat == 63 && (!terrain(0xa6, 0x10010002) || !terrain(0xa7, 0x80001) ||
                           !terrain(0xa8, 0x10000))) return 5102;
        int layers = vd_course_load_scenery();
        if (layers < 0) return 4000 + flat;
        bg1 += (layers & 2) != 0;
        bg3 += (layers & 8) != 0;
        pages += count;
        for (int i = 0; i < 14; ++i) totals[i] += start.records[i];
        tiles += start.tile_count;
    }
    const u32 expected[] = {176,347,176,178,178,715,12149,347,282,227,141,1223,1198,409};
    if (memcmp(totals, expected, sizeof expected) || tiles != 92998) return 83;
    if (bg1 != 172 || bg3 != 170) return 97;
    if (pages != 6930 || !vd_course_open(0, 4, &start) || vd_course_build_map(42) != 60) return 90;
    u32 interaction;
    if (!vd_course_tile_flags(vd_course_map_cell(7, 30), nullptr, &interaction) || interaction != 0x10000 ||
        !terrain(0x19c, 0x80200001) || !terrain(0x522, 0x10000) || !terrain(1, 0) ||
        !terrain(1, 0x2a, 1ull << 61) || !terrain(0x1d, 0x80004, 0, 4) ||
        !terrain(0x24, 0x20004, 0, 1) || !terrain(0xb0, 0x20040030) ||
        vd_course_tile_flags(0x600, nullptr, &interaction) || vd_course_tile_flags(0, nullptr, nullptr)) return 5103;
    for (int slot = 0; slot < 4; ++slot)
        if (!terrain(0xb0, 0, 0, 0, 0, 1 << slot)) return 5104;
    VDTerrainState invalid = {0, 0, 0, 16};
    if (vd_course_tile_flags(0xb0, &invalid, &interaction) || !terrain(0xb0, 0x20040030)) return 5105;
    // World 1-1 has a counted brick at this actual placement. Ten hits
    // during its 200 active ticks qualify the next strike for a reward.
    u32 hit;
    if (vd_course_map_cell(69, 22) != 0x55 || vd_course_counted_strike(7, 30, nullptr, &hit) ||
        vd_course_counted_strike(512, 0, nullptr, &hit)) return 5107;
    for (int i = 0; i < 9; ++i)
        if (!vd_course_counted_strike(69, 22, nullptr, &hit) || hit) return 5108;
    if (vd_actors_step(0x80, 0) != 1) return 5109;
    for (int i = 0; i < 199; ++i) vd_actors_step(0, 0);
    if (!vd_course_counted_strike(69, 22, nullptr, &hit) || hit) return 5110;
    vd_actors_step(0, 0);
    if (!vd_course_counted_strike(69, 22, nullptr, &hit) || hit != 0x800a ||
        vd_actors_step(0, 0) != 1 || vd_actors_step(0, 0) != 0) return 5111;
    if (vd_course_map_cell(7, 30) != 273 || vd_course_map_cell(8, 30) != 261 ||
        vd_course_map_cell(512, 0) != -1 || vd_course_map_cell(0, 256) != -1 ||
        vd_course_draw_map(8192, 0) || vd_course_draw_map(0, 4096) ||
        !vd_course_draw_map(112, 320)) return 91;
    return 0;
}

static void course_entry(void *) {
    OS_InitThread();
    courseResult = course_checks();
    for (;;) OS_Halt();
}

// Exercise the same path table and rider controls as the Windows build.
// The host chooses the boarding event. There is no mobile course scene yet.
static int test_cart() {
    VDCourseStart area;
    if (!vd_course_open(28, 4, &area) || area.world != 2 || area.course != 4) return 144;
    VDCartPose pose;
    if (vd_course_cart_begin(area.records[6], &pose) || vd_course_cart_step(15, &pose)) return 145;
    unsigned object = 0;
    while (object < area.records[6] && !vd_course_cart_begin(object, &pose)) ++object;
    if (object == area.records[6] || pose.owner_mask || pose.motion != VD_ROLLING ||
        vd_course_cart_step(15, &pose)) return 146;
    VDPad pads[4] = {{0,-1,-1}, {0,-1,-1}, {0,-1,-1}, {0,-1,-1}};
    if (!vd_frame_step_party(pads, 4, 8, nullptr) || vd_course_cart_step(0, &pose) ||
        vd_course_cart_step(16, &pose) || !vd_course_cart_step(15, &pose) ||
        pose.motion != VD_ROLLING || vd_course_cart_step(15, &pose)) return 147;
    pads[3].buttons = 2;
    if (!vd_frame_step_party(pads, 4, 8, nullptr) || !vd_course_cart_step(15, &pose) ||
        pose.motion != VD_JUMPED || pose.owner_mask != 8 || pose.shortened) return 148;
    pads[0].buttons = 1;
    if (!vd_frame_step_party(pads, 4, 8, nullptr) || !vd_course_cart_step(15, &pose) ||
        pose.motion != VD_AIR || pose.owner_mask != 8 || pose.shortened) return 149;
    pads[3].buttons = 0;
    if (!vd_frame_step_party(pads, 4, 8, nullptr) || !vd_course_cart_step(15, &pose) ||
        pose.motion != VD_AIR || pose.owner_mask != 8 || !pose.shortened) return 150;
    vd_course_close();
    if (!vd_frame_step_party(pads, 4, 8, nullptr) || vd_course_cart_step(15, &pose)) return 151;
    // Leave an active course for the subsequent session shutdown check.
    if (!vd_course_open(0, 4, &area) || vd_course_build_map(42) != 60) return 152;
    return 0;
}

alignas(4) static u8 card[0x400];
static int test_mount(const u8 *real, u32 realSize) {
    const u8 fnt[] = {16,0,0,0,0,0,2,0, 23,0,0,0,0,0,0,0xf0,
                      0x83,'d','i','r',1,0xf0,0, 4,'t','e','s','t',0};
    const u32 tables[] = {0x200, sizeof fnt, 0x240, 8};
    const u32 fat[] = {0x300, 0x308};
    memcpy(card + 12, "A2DE", 4);
    memcpy(card + 0x40, tables, sizeof tables);
    memcpy(card + 0x200, fnt, sizeof fnt);
    memcpy(card + 0x240, fat, sizeof fat);
    memcpy(card + 0x300, "01234567", 8);
    const char path[] = "rom:/dir/test";
    if (vd_rom_read_file(path, 0, nullptr, 0) != -1 || !vd_rom_mount(card, sizeof card)) return 47;
    u8 bad[sizeof card];
    const u32 corrupt[] = {12, 0x43, 0x4b, 0x200, 0x206, 0x210, 0x214, 0x21c, 0x247};
    for (u32 at : corrupt) {
        memcpy(bad, card, sizeof card);
        bad[at] = 255;
        if (vd_rom_mount(bad, sizeof bad)) return 48;
    }
    if (vd_rom_mount(card, 0x307) || vd_rom_mount(nullptr, 0)) return 49;
    u8 out[16] = {};
    if (vd_rom_read_file(path, 2, nullptr, 0) != 6 ||
        vd_rom_read_file("ROM:/DiR/TeSt", 5, out, sizeof out) != 3 || memcmp(out, "567", 4) ||
        vd_rom_read_file(path, 8, out, 4) || vd_rom_read_file(path, 9, out, 2) != -1 ||
        vd_rom_read_file("rom:/missing", 0, out, 1) != -1) return 50;
    if (!vd_rom_unmount() || vd_rom_unmount() || hw_rom || hw_rom_size) return 51;
    int course = test_course_image();
    if (course) return course;
    if (!real) return vd_rom_mount(card, sizeof card) ? 0 : 52;
    if (!vd_rom_mount(real, realSize)) return 53;
    // Compare the original SDK's path lookup and file reads with the
    // supplied campaign's two World 1-1 entries in the raw card FAT.
    const char *paths[] = {"rom:/course/A01_1.bin", "rom:/course/A01_1_bgdat.bin"};
    const u32 sizes[] = {1856, 8692};
    u8 bytes[8700];
    u32 fatOffset, fatSize;
    memcpy(&fatOffset, real + 0x48, 4);
    memcpy(&fatSize, real + 0x4c, 4);
    if (fatSize / 8 <= 823) return 54;
    for (int i = 0; i < 2; ++i) {
        u32 begin, end;
        memcpy(&begin, real + fatOffset + (822 + i) * 8, 4);
        memcpy(&end, real + fatOffset + (822 + i) * 8 + 4, 4);
        if (end - begin != sizes[i] || vd_rom_read_file(paths[i], 0, bytes, sizeof bytes) != (s32)sizes[i] ||
            memcmp(bytes, real + begin, sizes[i])) return 55;
    }
    VDCourseStart area;
    if (!vd_course_open(0, 1, &area) || !vd_frame_start(course_entry) ||
        !vd_frame_step(0, -1, -1, nullptr)) return 78;
    if (courseResult) return courseResult;
    // The two reference frames were checked independently from the card's
    // LZ streams, 8x8 screen entries, flip bits and RGB555 palettes.
    const u32 digests[] = {0x1958af77u, 0xf7dff4bdu, 0xe54b3e23u, 0x13db52f9u};
    const u32 counts[] = {10911, 11711, 49138, 49137};
    for (int n = 0; n < 4; ++n) {
        if (n == 2 && vd_course_load_scenery() != 10) return 98;
        if (n && (!vd_course_draw_map(n & 1 ? 119 : 112, n & 1 ? 323 : 320) ||
                  !vd_frame_step(0, -1, -1, nullptr))) return 92;
        auto pixels = vd_frame_display(0);
        if (!pixels) return 93;
        u32 digest = 2166136261u, colored = 0;
        for (int i = 0; i < 256 * 192; ++i) {
            digest = (digest ^ pixels[i]) * 16777619u;
            if (pixels[i] & 0xffffff) ++colored;
        }
        if (digest != digests[n] || colored != counts[n]) return 94;
    }
    int rail = test_cart();
    if (rail) return rail;
    if (!vd_frame_stop() || vd_course_draw_map(112, 320) || vd_course_map_cell(7, 30) != -1) return 95;
    VDCourseObject object;
    if (vd_course_object(0, &object)) return 79;
    return vd_rom_mount(card, sizeof card) ? 0 : 56;
}

static int test_card_thread() {
    FS_Init(2);
    if (memcmp(hw_shared + 0xe00, card, 0x160) || vd_rom_unmount() || vd_rom_mount(card, sizeof card) ||
        vd_rom_read_file("/dir/test", 0, nullptr, 0) != -1) return 57;
    FSFile file;
    FS_InitFile(&file);
    FSFileID id;
    if (!FS_ChangeDir((const u8 *)"rom:/dir") ||
        !FS_ConvertPathToFileID(&id, (const u8 *)"../dir/test") || id.mFileId) return 58;
    id.mFileId = 0x20000000;
    if (FS_OpenFileFast(&file, id) || FS_CreateFileFromRom(&file, 0xffffffff, 8)) return 59;
    id.mFileId = 0;
    if (!FS_OpenFileFast(&file, id) || file.mProp.p.mUnk_08 - file.mProp.p.mUnk_04 != 8 ||
        !FS_SeekFile(&file, -4, FILE_SEEK_FROM_END)) return 60;
    u8 path[16] = {};
    file.mArg.b = {path, sizeof path, 0, 0};
    if (!FSi_SendCommand(&file, 5) || memcmp(path, "rom:/dir/test", 14)) return 65;
    u8 out[8] = {};
    if (FS_ReadFileAsync(&file, out, 8) != 4 || !FS_WaitAsync(&file) || memcmp(out, "4567", 5) ||
        !FS_CloseFile(&file)) return 61;
    if (!FS_CreateFileFromRom(&file, 12, 4) || FS_ReadFile(&file, out, 4) != 4 ||
        memcmp(out, "A2DE", 4) || !FS_CloseFile(&file)) return 62;
    return 0;
}

static unsigned vertical, horizontal, compare, dmaDone;
static int cardResult = 63;
static void on_dma(u32) {
    if (reg_GX_VCOUNT != 192) abort();
    ++dmaDone;
}
static void on_vertical(u32) {
    if (reg_GX_VCOUNT != 192 || !(reg_GX_DISPSTAT & 1)) abort();
    ++vertical;
    hw_pal[0] = 31;
    hw_pal[1] = 0;
    reg_GX_POWCNT = vertical == 1 ? 0x820c : 0x020c;
}
static void on_horizontal(u32) {
    if (!(reg_GX_DISPSTAT & 2)) abort();
    ++horizontal;
}
static void on_compare(u32) {
    if (reg_GX_VCOUNT != 96 || !(reg_GX_DISPSTAT & 4)) abort();
    ++compare;
    hw_pal[0] = 0xe0;
    hw_pal[1] = 3;
}
static void frame_entry(void *) {
    if (vd_frame_stop() || vd_frame_step(0, -1, -1, nullptr)) abort();
    OS_InitThread();
    cardResult = test_card_thread();
    OS_SetIrqFunction(1, on_vertical);
    OS_SetIrqFunction(2, on_horizontal);
    OS_SetIrqFunction(4, on_compare);
    OS_SetIrqFunction(0x200, on_dma);
    reg_OS_IME = 1;
    reg_OS_IE = 0x207;
    reg_GX_DISPSTAT = (96 << 8) | 0x38;
    hw_io[2] = hw_io[0x1002] = 1;
    hw_pal[0x401] = 0x7c;
    OS_EnableInterrupts();
    for (;;) OS_Halt();
}

static int test_dma() {
    constexpr u32 src = 0x02000000, dst = 0x06000100;
    auto input = (u16 *)vd_memory_range(src, 1024);
    auto out = (u16 *)vd_memory_range(dst, 64);
    for (unsigned i = 0; i < 512; ++i) input[i] = i + 1;
    if (!vd_dma_start(0, src, dst, 0x84000002) || out[0] != 1 || out[3] != 4) return 22;
    if (!vd_dma_start(0, src + 6, dst, 0x80800004) || out[0] != 4 || out[3] != 1) return 23;
    if (!vd_dma_start(0, src + 8, dst + 6, 0x80200004) || out[0] != 8 || out[3] != 5) return 24;
    if (!vd_dma_start(0, src + 8, dst, 0x81000004) || out[0] != 5 || out[3] != 5) return 25;
    if (!vd_dma_start(0, src, dst, 0x80400004) || out[0] != 4 || out[1] != 5) return 26;
    if (!vd_dma_start(0, dst, dst + 2, 0x80000003) || out[3] != 4) return 27;
    if (vd_dma_start(4, src, dst, 0x80000001) || vd_dma_start(0, src, 0x04000400, 0x84000001) ||
        vd_dma_start(0, src, dst, 0x98000001) || vd_dma_start(0, src, dst, 0x81800001) ||
        vd_dma_start(0, src, dst, 0x80800002) || vd_dma_start(0, 0x023ffffc, dst, 0x84000002) ||
        vd_dma_start(0, src, 0x068a3ffe, 0x80000002) || out[0] != 4) return 28;
    // Every visible line reads a new halfword but reloads the same destination.
    // Channel 1 fires once at VBlank. Channel 2 crosses the end of RAM on
    // its second HBlank and must stop without touching a second destination.
    *(u16 *)vd_memory_range(0x023ffffe, 2) = 99;
    if (!vd_dma_start(0, src, dst, 0x92600001) || !vd_dma_start(1, src, dst + 2, 0xc8000001) ||
        !vd_dma_start(2, 0x023ffffe, dst + 4, 0x92000001)) return 29;
    return 0;
}

static u32 fillDone;
static void on_fill(u32 arg) {
    if (OS_GetProcMode() != 18) abort();
    fillDone = arg;
}

static int test_gx_sdk() {
    memset(hw_io + 0x330, 0xff, 16);
    memset(hw_io + 0x360, 0xff, 96);
    G3X_Init();
    if (reg_G3X_CLEAR_DEPTH != 0x7fff) return 40;
    for (int i = 0; i < 96; ++i)
        if (hw_io[0x360 + i] || (i < 16 && hw_io[0x330 + i])) return 41;
    reg_G2_BG0CNT = 0x0500;
    if (G2_GetBG0ScrPtr() != hw_vram + 0x2800 || G2S_GetBG0CharPtr() != hw_vram + 0x200000) return 42;
    reg_G2_BG0CNT = 0;
    const s32 scale[9] = {8192,0,0, 0,4096,0, 0,0,4096};
    const s32 move[12] = {4096,0,0, 0,4096,0, 0,0,4096, 1024,-512,256};
    s32 matrix[16] = {};
    G3_LoadMtx43(move);
    G3_MultMtx43(move);
    G3_MultMtx33(scale);
    if (G3X_GetClipMtx(matrix) || matrix[0] != 8192 || matrix[12] != 2048 ||
        matrix[13] != -1024 || matrix[14] != 512 || matrix[15] != 4096) return 43;
    const u32 identity[] = {0x15};
    MIi_CpuSend32(identity, &reg_G3X_GXFIFO, sizeof identity);
    if (G3X_GetVectorMtx(matrix) || matrix[0] != 4096 || matrix[4] != 4096 || matrix[8] != 4096) return 44;
    MI_DmaFill32Async(3, hw_vram + 0x2000, 0x10203040, 32, on_fill, 77);
    if (fillDone || hw_vram[0x2000] != 0x40 || hw_vram[0x201f] != 0x10) return 45;
    game_run();
    if (fillDone != 77 || (reg_OS_IE & 0x800)) return 46;
    return 0;
}

static int test_geometry() {
    constexpr u32 addr = 0x02001000, fifo = 0x04000400;
    // Two white triangles cover [64,192) x [48,144) with an identity
    // projection. Commands travel through the DS bus, not host pointers.
    const u32 list[] = {
        0x40202960, 0xbfff0000, 0x1f00c0, 0x7fff, 0,
        0x23232323, 0x0800f800, 0, 0xf800f800, 0, 0xf8000800, 0, 0x0800f800, 0,
        0x50412323, 0xf8000800, 0, 0x08000800, 0, 0,
    };
    auto words = (u32 *)vd_memory_range(addr, sizeof list);
    memcpy(words, list, sizeof list);
    reg_GX_DISPCNT = 0x10108;
    reg_G3X_DISP3DCNT = 9;
    reg_G3X_CLEAR_COLOR = 0x3f000000;
    reg_G3X_CLEAR_DEPTH = 0x7fff;
    if (vd_dma_start(0, addr, fifo, 0x80400001) || vd_dma_start(0, addr, fifo, 0xbe400001) ||
        vd_dma_start(0, addr, fifo + 0x80, 0xbc400001) || vd_dma_start(0, addr, addr, 0xbc400001) ||
        vd_dma_start(0, 0x023ffffc, fifo, 0xbc400002)) return 32;
    if (!vd_dma_start(0, addr, fifo, 0xbc400000 | (sizeof list / 4)) || (hw_io[0xbb] & 128)) return 33;
    // The second SWAP arrives by DMA at VBlank, after the first list
    // latched. It must clear only the following frame.
    words[0] = 0;
    if (!vd_dma_start(0, addr, 0x04000540, 0x8c400001) || !vd_frame_step(0, -1, -1, nullptr)) return 34;
    gfx3d_stats stats;
    gfx3d_get_stats(&stats);
    if (!gfx3d_is_new_frame() || stats.polygons != 2 || stats.vertices != 6) return 35;
    auto pixels = vd_frame_display(1);
    for (unsigned y = 0; y < 192; ++y) for (unsigned x = 0; x < 256; ++x) {
        u32 backdrop = y < 96 ? 0xff0000fb : 0xff00fb00;
        bool inside = x >= 64 && x < 192 && y >= 48 && y < 144;
        if (pixels[y * 256 + x] != (inside ? 0xffffffff : backdrop)) return 36;
    }
    if (!vd_frame_step(0, -1, -1, nullptr) || !gfx3d_is_new_frame()) return 37;
    gfx3d_get_stats(&stats);
    if (stats.polygons || stats.vertices) return 38;
    for (unsigned i = 0; i < 256 * 192; ++i)
        if (pixels[i] != (i < 256 * 96 ? 0xff0000fb : 0xff00fb00)) return 39;
    return 0;
}

static int test_actors() {
    VDCountdown state;
    if (vd_countdown_create(42, 0, 0, 0, 0) || vd_countdown_create(0, 0, 4, 0, 0)) return 110;
    u32 root = vd_countdown_create(0, 0, -1, 0, 0);
    u32 child = vd_countdown_create(root, 1, 3, 0x50000, -0x20000);
    if (!root || !child || root == child || !vd_countdown_read(root, &state) || state.remaining != 200 ||
        !vd_countdown_read(child, &state) || state.parent != root || state.owner != 3 || state.parameter != 1 ||
        state.remaining != 512 || state.lifecycle != 1 || state.x != 0x50000 || state.y != -0x20000) return 111;
    auto first = FindObjectById<CountdownTimer>(root);
    auto second = FindObjectById<CountdownTimer>(child);
    if (!first || !second || second->GetParent() != first || (uintptr_t)second <= UINT32_MAX ||
        second->mKindNumber != PROCESS_KIND_COUNTDOWN_TIMER) return 112;
    if (vd_actors_step(0x80, 0) != 2 || second->mTimer != 512 || first->mTimer != 200) return 113;
    first->mGateBlockFlags = PROCESS_FLAG_BLOCK_CHILD_EXECUTE;
    if (vd_actors_step(0, 0) != 2 || second->mTimer != 511 || first->mTimer != 199) return 114;
    if (vd_actors_step(0, 0) != 2 || second->mTimer != 511 || first->mTimer != 198) return 115;
    first->mGateBlockFlags = 0;
    vd_actors_step(0, 0);
    second->mVelocity.x = 0x7000;
    second->mTargetVelocity.x = 0x7400;
    second->mSpeedPerCall = 0x800;
    second->mVerticalAcceleration = -0x9000;
    second->mTargetVelocity.y = -0x8400;
    second->mExtraVelocity.x = 0x1000;
    second->ApproachTargetVelocityX();
    second->AdvanceVelocityY();
    second->AdvancePosByVelocity();
    if (second->mVelocity.x != 0x7400 || second->mVelocity.y != -0x8400 ||
        second->mPos.x != 0x58000 || second->mPos.y != -0x28000) return 116;
    vd_actors_step(0, 255);
    if (second->mMoveDelta.x != 0x8000 || second->mMoveDelta.y != -0x8000 ||
        second->mTimer != 510 || second->TryPassDrawGate()) return 117;
    if (!vd_actor_end(root) || vd_actor_end(root) || vd_countdown_create(root, 0, 0, 0, 0)) return 118;
    if (vd_actors_step(0, 0) != 2 || !vd_countdown_read(child, &state) || state.lifecycle != 2 ||
        vd_actors_step(0, 0) || vd_countdown_read(root, &state) || FindObjectById(child)) return 119;
    for (int i = 0; i < 16; ++i) {
        child = vd_countdown_create(i ? child : 0, 0, i & 3, 0, 0);
        if (!child || child == root) return 120;
    }
    if (vd_countdown_create(0, 0, 0, 0, 0)) return 121;
    for (int i = 0; i < 201; ++i) vd_actors_step(0, 0);
    if (!vd_countdown_read(child, &state) || state.remaining) return 122;
    vd_course_close();
    return vd_countdown_read(child, &state) || vd_actors_step(0, 0) ? 123 : 0;
}

static bool check_packed_frame(u32 *image, const u32 *top, const u32 *bottom) {
    constexpr unsigned pixels = 256 * 192;
    if (!vd_frame_copy(image, VD_FRAME_BYTES) || image[pixels * 2] != 0x55555555) return false;
    for (unsigned i = 0; i < pixels; ++i)
        if (image[i] != top[i] || image[i + pixels] != bottom[i]) return false;
    return true;
}

static VDJump airborne[4];
static int latched;
static void party_entry(void *) {
    OS_InitThread();
    for (;;) {
        OS_Halt();
        for (unsigned i = 0; i < 4; ++i)
            if (!vd_jump_step(i, &airborne[i], latched == 0)) abort();
        ++latched;
    }
}

static int test_party() {
    VDSlotInput slot;
    VDPad pads[] = {{0x72f1, 255, 191}, {0x412, 17, 38}, {0x21, 256, 40}, {2, 77, 192}};
    airborne[1].speed_x = -0x3000;
    airborne[2].power = 4;
    airborne[3].power = 3;
    if (vd_frame_input(0, &slot) || !vd_frame_start(party_entry) ||
        vd_frame_step_party(nullptr, 4, 10, nullptr) || vd_frame_step_party(pads, 5, 10, nullptr) ||
        vd_frame_step_party(pads, 0, 0, nullptr) || vd_frame_step_party(pads, 4, 16, nullptr) ||
        vd_frame_input(0, &slot)) return 134;
    if (!vd_frame_step_party(pads, 4, 10, nullptr) || latched != 1 || hw_mic_level != 200 ||
        vd_frame_input(4, &slot) || vd_frame_input(2, nullptr)) return 135;
    const u16 down[] = {0x201, 0x412, 0x21, 2};
    const s32 rise[] = {0x3980, 0x3e00, 0x2ed8, 0x6c00};
    for (unsigned i = 0; i < 4; ++i) {
        if (!vd_frame_input(i, &slot) || slot.down != down[i] || slot.pressed != down[i] ||
            slot.repeat != down[i] || slot.released || slot.jump_mask != (i & 1 ? 3 : 0x401) ||
            slot.run_mask != (i & 1 ? 0xc00 : 0x802) ||
            slot.touch_x != (i < 2 ? pads[i].touch_x : -1) || slot.touch_y != (i < 2 ? pads[i].touch_y : -1) ||
            airborne[i].speed_y != rise[i] || airborne[i].y != rise[i]) return 136 + i;
    }
    pads[0].buttons = 1;
    pads[1].buttons = 0x410;
    if (!vd_frame_step_party(pads, 4, 10, nullptr) || latched != 2 ||
        airborne[0].speed_y != 0x3880 || airborne[1].speed_y != 0x3880 ||
        !vd_frame_input(1, &slot) || slot.released != 2 || slot.pressed || slot.repeat ||
        vd_jump_step(0, &airborne[0], 1) || vd_jump_step(1, &airborne[1], 1)) return 140;
    // Exercise the same game input update without rendering seventeen
    // more frames. The fourth player holds one button throughout.
    for (int i = 0; i < 16; ++i) {
        party_latch(pads, 4, 10);
        if (!vd_frame_input(3, &slot) || slot.pressed || slot.repeat != (i == 15 ? 2 : 0)) return 141;
    }
    if (gSlotHistoryIndex != 2 || gSlotDownBitsHistory[3][1] != 2 || gSlotPressedBitsHistory[3][1]) return 142;
    if (!vd_frame_stop() || vd_frame_input(0, &slot) || !vd_frame_start(party_entry) ||
        !vd_frame_step_party(pads, 4, 10, nullptr) || !vd_frame_input(3, &slot) ||
        slot.pressed != 2 || slot.repeat != 2 || slot.released || !vd_frame_stop()) return 143;
    return 0;
}

static int test_frames() {
    static u32 image[256 * 384 + 1];
    image[0] = image[256 * 384] = 0x55555555;
    if (vd_frame_step(0, -1, -1, nullptr) || vd_frame_start(nullptr) ||
        !vd_frame_start(frame_entry) || vd_frame_start(frame_entry) || vd_frame_display(0)) return 12;
    if (vd_frame_copy(image, VD_FRAME_BYTES)) return 124;
    hw_vram[0x800000] = 77;
    hw_io[0x240] = 0x81;
    vram_banks_changed();
    if (hw_vram[0] != 77) return 13;
    hw_vram[0] = 88;
    hw_io[0x240] = 0x80;
    vram_banks_changed();
    if (hw_vram[0x800000] != 88) return 14;
    int result = test_dma();
    if (result) return result;
    if (!vd_frame_step(0x7401, 255, 191, nullptr) || vertical != 1 || compare != 1 || horizontal != 263) return 15;
    if (cardResult) return cardResult;
    auto dst = (u16 *)vd_memory_range(0x06000100, 8);
    if (dmaDone != 1 || dst[0] != 192 || dst[1] != 1 || dst[2] != 99 || dst[3] != 4 ||
        (hw_io[0xc7] & 128) || (hw_io[0xd3] & 128)) return 30;
    u32 touch;
    memcpy(&touch, hw_shared + 0xfaa, sizeof touch);
    if (reg_PAD_KEYINPUT != 0x3fe || hw_shared[0xfa9] != 0x28 || hw_mic_level != 200 ||
        touch != 0x1bf8ff8 || hw_shared[0xc3c] != 1) return 16;
    auto top = vd_frame_display(0), bottom = vd_frame_display(1);
    if (!top || !bottom || vd_frame_display(2)) return 17;
    if (vd_frame_copy(nullptr, VD_FRAME_BYTES) || vd_frame_copy(image, VD_FRAME_BYTES - 1) ||
        vd_frame_copy(hw_screen, VD_FRAME_BYTES) || vd_frame_copy(hw_screen[1], VD_FRAME_BYTES) ||
        image[0] != 0x55555555 || !check_packed_frame(image, top, bottom)) return 125;
    for (unsigned i = 0; i < 256 * 192; ++i) {
        // The 2D pipeline expands a 5-bit channel to 62/63 then 251/255.
        if (top[i] != (i < 256 * 96 ? 0xff0000fb : 0xff00fb00) || bottom[i] != 0xfffb0000) return 18;
    }
    uint64_t ticks = hw_ticks();
    if (!vd_frame_step(0, -1, -1, nullptr) || vertical != 2 || compare != 2 || horizontal != 526 ||
        vd_frame_display(0) != bottom || vd_frame_display(1) != top || hw_ticks() <= ticks) return 19;
    if (!check_packed_frame(image, bottom, top)) return 126;
    if (dmaDone != 1 || dst[0] != 384 || !vd_dma_start(0, 0, 0, 0) || (hw_io[0xbb] & 128)) return 31;
    memcpy(&touch, hw_shared + 0xfaa, sizeof touch);
    if (touch || hw_mic_level || reg_PAD_KEYINPUT != 0x3ff || hw_shared[0xc3c] != 2) return 20;
    result = test_gx_sdk();
    if (result) return result;
    result = test_geometry();
    if (result) return result;
    irq_raise(1);
    if (!vd_frame_stop() || vd_frame_stop() || vd_frame_display(1) || reg_OS_IME) return 21;
    if (vd_frame_copy(image, VD_FRAME_BYTES)) return 127;
    if (vd_rom_read_file("dir/test", 0, nullptr, 0) != 8 || !vd_rom_unmount()) return 64;
    return 0;
}

extern "C" int test_scheduler(const u8 *real, u32 realSize) {
    // An inclined rail must use the divider rather than an axis shortcut.
    if (FX_Div(-3, 2) != -6144 || FX_Atan2Idx(1, 2) != 4836) return 153;
    // A local fourth seat retains its own menu keys and stylus. Nothing
    // should route to seat one while map_player_one is enabled.
    party_reset();
    const VDPad local[] = {{0, -1, -1}, {0, -1, -1}, {0, -1, -1}, {12, 45, 67}};
    party_latch(local, 4, 0);
    VDSlotInput probe{};
    if (coop_buttons(3) != 12 || coop_buttons(0) || !vd_frame_input(3, &probe) ||
        probe.touch_x != 45 || probe.touch_y != 67 ||
        !vd_frame_input(0, &probe) || probe.touch_x != -1 || probe.touch_y != -1) return 154;
    party_reset();
#ifdef VD_CHECK_PREVIEW
    MobilePreview preview, other;
    if (!real || preview.draw(112, 320) || preview.open(real, realSize, 0, 127, 4, true) ||
        hw_rom || !preview.open(real, realSize, 0, -1, 4, true)) return 128;
    if (preview.start.players != 4 || preview.start.x[3] != 220 * 4096 ||
        preview.pages != 60 || preview.layers != 10 || preview.start.records[6] != 92 ||
        other.open(real, realSize, 0, 0, 1, true) || preview.draw(8192, 0) || vd_frame_display(0)) return 129;
    other.close();
    const u32 expected[] = {0xe54b3e23u, 0x13db52f9u};
    static u32 image[VD_FRAME_BYTES / 4];
    for (unsigned i = 0; i < 2; ++i) {
        if (!preview.draw(i ? 119 : 112, i ? 323 : 320) || !vd_frame_copy(image, VD_FRAME_BYTES)) return 130;
        u32 digest = 2166136261u;
        for (unsigned j = 0; j < 256 * 192; ++j) digest = (digest ^ image[j]) * 16777619u;
        if (digest != expected[i]) return 131;
    }
    preview.close();
    preview.close();
    if (hw_rom || vd_frame_display(0) || preview.draw(112, 320) ||
        !other.open(real, realSize, 1, -1, 2, false) || other.start.area != 2 ||
        other.start.players != 2 || other.layers || !other.draw(0, 0)) return 132;
    other.close();
    return hw_rom ? 133 : 0;
#else
    host_fibers_begin();
    OS_InitIrqTable();
    reg_OS_IME = 1;
    reg_OS_IE = (1u << 12) | (1u << 4);
    OS_SetIrqFunction(reg_OS_IE, on_irq);
    if (OS_GetIrqFunction(1u << 12) != on_irq || OS_GetIrqFunction(1u << 4) != on_irq) return 1;
    game_start(run_main);
    game_run();
    if (game_is_running() || phase != 2 || hw_idle_yields != 1) return 2;
    if (worker.mR4 != 0xdeadbeef || worker.mR5 != 0xdeadbeef || worker.mPcPlus4 != 0xdeadbeef) return 3;
    size_t size = host_fibers_size();
    if (!size || size > sizeof snapshot || host_fibers_save(snapshot) != size || host_fibers_fit(snapshot)) return 4;
    uint32_t sum = host_fibers_sum();
    hw_irq(1u << 12);
    if (irq != 1 || seen != 124) return 5;
    game_run();
    if (seen != 125) return 6;
    // Only the stack-local counter is rewound. IRQ and other global state
    // are deliberately outside the scope of these stack-only snapshots.
    host_fibers_load(snapshot);
    if (host_fibers_sum() != sum) return 7;
    hw_irq(1u << 4);
    if (irq != 2 || seen != 124 || reg_OS_IF) return 8;
    game_run();
    game_run();
    if (seen != 126 || phase != 4 || game_is_running() || OSi_ThreadInfo.mUnk_04 != &OSi_IdleThread) return 9;
    hw_irq(1u << 12);
    if (phase != 6 || irq != 3 || reg_OS_IF || OSi_IrqThreadQueue.mHead) return 10;
    game_shutdown();
    if (host_fibers_size() != sizeof(uint32_t)) return 11;
    host_fibers_end();
    int result = test_mount(real, realSize);
    if (result) return result;
    result = test_actors();
    if (result) return result;
    result = test_frames();
    if (result) return result;
    return test_party();
#endif
}
