// Standalone foreground stage. The writer and tile selection tables are
// extracted from the same game sources used by the desktop Process.
#include "components.h"
#include "newer_scenery.h"
#include "newer_terrain.h"
#include "../platform/platform.h"
#include "hw.h"
#include "registers.h"
#include "cpu_copy_clear_16.h"
#include "file_handle_setup.h"
#include "file_archive_access_6.h"
#include "file_archive_access_7.h"
#include "overlay_rom_loader.h"
#include "autoload_3/course_tables_rect_entries.h"
#include "main/file_slot.h"
#include "main/smoothed_value.h"
#include "main/rect_records.h"
#include "main/frame_counter.h"
#include "main/course_table.h"
#include "main/file_ids.h"
#include <string.h>

extern u32 gWrapMask;
namespace {
#include "tile_data.inc"

struct TileMapView {
    u8 mTilePageIndices[512], mAttributePageIndices[512];
    u16 mNextTilePageIndex;
    using Handler = void (TileMapView::*)(TileRectWriter *);
    static Handler HandlerForGroup2(s32);
    static Handler HandlerForGroup7(s32);
    static Handler HandlerForGroup8(s32);
    static Handler HandlerForGroup12(s32);
    void GetOrCreateTilePage(TileRectWriter *);
    void ReplaceSixTileValuesAtRandom(TileRectWriter *);
    void ReplaceSixAndHighTileValuesAtRandom(TileRectWriter *);
    void ReplaceTileFromViewTableAtRandom(TileRectWriter *);
    void ReplaceSixTileValuesAtRandom2(TileRectWriter *);
    void ReplaceThreeTileValuesAtRandom(TileRectWriter *);
    void ReplaceFourTileValuesAtRandom(TileRectWriter *);
    void ReplaceFourHighTileValuesAtRandom(TileRectWriter *);
    void ReplaceFlaggedTileValue(TileRectWriter *, u32);
    void ReadTileEntry(TileRectWriter *, s32);
    void StoreDecodedTile(TileRectWriter *);
    void WriteEntryRow(TileRectWriter *, s32 *, s32);
    void WriteBlockAt(TileRectWriter *, s32, s32, TileEntryBlock *);
    void WriteRectFromBlocks(TileRectWriter *);
    void WriteRectFromRowEntries(TileRectWriter *);
    void CopyTilePageIndicesLeftToRight();
    u16 StoreQuadGridValueAndGetTile(u16, u16, u16);
    u32 mTileFlags;
    u32 ComputeRemappedTileFlags(u32, u32);
    u32 ComputeAlternateTileFlags(u32);
    u32 ComputeTileFlagsForListedTiles(u32, u32);
    void RefreshTileFlags(u32);
};
using RandomTileValueFn = TileMapView::Handler;
RandomTileValueFn gRandomTileValueHandlers[76];
TileMapView view;
constexpr u32 gLinkSessionKind = 0;
constexpr s32 gCurrentSlot = 0;
u8 gQuadGridCellValues[1024];
s32 gSFlagPosX, gSFlagPosY;
u16 gTileChangeFlagTables[1][8192];
u16 storage[256][256], *gTilePages[256];
u32 gFileAndHandlerTableIndex, rng;
u32 AdvanceRandomAndSetCaller() { return AdvanceRandomState(&rng); }
// GetOrCreateTilePage bounds-checks the index before requesting a page.
void *AllocBufferFromCurrentHeap(u32) { return storage[view.mNextTilePageIndex]; }

// The original flag selector only asks whether any participating player
// is giant. Project that input from the simulation without linking actors.
u32 gTileFlagTable[0x500];
VDTerrainState active;
// Android's uint64_t and the game's u64 can be different underlying types.
// Match the member type so the reference never binds to a converted copy.
const uint64_t &gFlags = active.flags;
const u8 &gGlobalTimerId = active.timer_id;
const u8 &gIsAlternateTileMode = active.alternate;
struct SlotPlayer { u8 mPower; };
constexpr s32 coop_players = 4;
bool coop_campaign() { return active.giant_slots & 14; }
SlotPlayer *GetObjectBySlot(u32 slot) {
    static SlotPlayer giant = {SLOT_PLAYER_STATE_POWER_GIANT};
    return gSlotEntries[slot] && (active.giant_slots & (1u << slot)) ? &giant : nullptr;
}
#include "tile_writer.inc"

bool ready, uses119;
u32 skipped, fallbacks;
u16 screens[0x1800];
u8 characters[0xe000], palettes[0x2000];
struct Scenery {
    BackgroundEntry entry;
    u8 chars[0x5000], colors[0x400];
    u16 screen[64 * 64];
};
Scenery sky, landscape;
int scenery;

struct File {
    const u8 *data;
    u32 size;
};
struct Bank {
    File data, offsets;
};

// Borrow from the mounted ROM after the SDK resolves each file. No pointer
// into this storage survives the build call.
bool read(FSFileID base, u32 logical, File &out) {
    if (logical >= 0x8000 || logical > 65535 - base.mFileId) return false;
    base.mFileId += logical;
    FSFile f;
    FS_InitFile(&f);
    if (!FS_OpenFileFast(&f, base)) return false;
    u32 start = f.mProp.p.mUnk_04, end = f.mProp.p.mUnk_08;
    if (!FS_CloseFile(&f) || start >= end || end > hw_rom_size) return false;
    out = {hw_rom + start, end - start};
    return true;
}

bool load_raw(FSFileID base, u32 logical, void *out, u32 bytes) {
    File f;
    if (!read(base, logical, f) || f.size != bytes) return false;
    memcpy(out, f.data, bytes);
    return true;
}

// Decode a DS type-10 stream with both input and destination limits. The
// final back-reference may extend into padding beyond the declared size.
bool decompress(FSFileID base, u32 logical, u8 *out, u32 capacity, bool variable = false) {
    File f;
    if (!read(base, logical, f) || f.size < 4 || f.data[0] != 0x10) return false;
    u32 length = f.data[1] | (f.data[2] << 8) | (f.data[3] << 16);
    if (!length || length > capacity) return false;
    if (length != capacity) {
        if (!variable && !(capacity == 0x800 && length == 0x400)) return false;
        memset(out + length, 0, capacity - length);
    }
    u32 src = 4, n = 0;
    while (n < length) {
        if (src >= f.size) return false;
        u8 flags = f.data[src++];
        for (u32 mask = 128; mask && n < length; mask >>= 1) {
            if (src >= f.size) return false;
            u8 byte = f.data[src++];
            if (!(flags & mask)) { out[n++] = byte; continue; }
            if (src >= f.size) return false;
            u32 distance = 1 + ((byte & 15) << 8) + f.data[src++];
            if (distance > n) return false;
            for (u32 len = 3 + (byte >> 4); len && n < length; --len, ++n)
                out[n] = out[n - distance];
        }
    }
    return true;
}

// Bound the original sentinel-based parser, including its three fixed row
// tables. A block header must have a non-empty rectangular set of rows.
bool valid_script(const u8 *p, u32 size) {
    if (!size) return false;
    bool blocks = (*p & RECT_WRITER_HEADER_FLAG) != 0;
    u32 rows = 0, width = 0, columns = 0, headers = 0;
    for (u32 i = 0; i < size && i < 65536;) {
        u8 op = p[i++];
        if (op == 0xff) return !columns && rows;
        if (op == 0xfe) {
            if (!columns || ++rows > 256 || (blocks && width && width != columns)) return false;
            width = columns;
            columns = 0;
        } else if (op & 0x80) {
            if (!blocks || columns || (i == 1 ? op > 0x83 : (!rows || op < 0x84 || op > 0x85))) return false;
            u32 mask = 1u << (op & 7);
            if (headers & mask) return false;
            headers |= mask;
            rows = width = 0;
        } else {
            if (op > 4 || size - i < 2 || ++columns > 512 || p[i+1] >= 6) return false;
            i += 2;
        }
    }
    return false;
}

bool expand(Bank *banks) {
    TileRectWriter writer = {};
    VDCourseTile tile;
    u32 remaining = 1024 * 1024;
    for (u32 i = 0; vd_course_tile(i, &tile); ++i) {
        if (tile.kind == 0x1fff) continue;
        if (tile.kind >= 0x3000 || !tile.width || !tile.height || tile.width > 512 || tile.height > 256 ||
            tile.width * tile.height > remaining) return false;
        remaining -= tile.width * tile.height;
        // The native page lookup clips coordinates to the 512x256 grid.
        if (tile.x >= 512 || tile.y >= 256) continue;
        const Bank &b = banks[tile.kind >> 12];
        u32 pos = (tile.kind & 4095) * 4;
        // The desktop game loads each offset file into a zero-cleared
        // 0x800-byte heap block. A reference to its unwritten tail therefore
        // selects script zero. Never read beyond the actual mounted file.
        if (pos + 4 > 0x800 || b.offsets.size % 4) return false;
        constexpr u8 zeroHeader[4] = {};
        bool padded = pos + 4 > b.offsets.size;
        if (padded) ++fallbacks;
        const u8 *hd = padded ? zeroHeader : b.offsets.data + pos;
        u32 off = hd[0] | (hd[1] << 8);
        if (off >= b.data.size) return false;
        // FE FF gives the block writer one empty row and no orientation.
        if (off + 1 < b.data.size && b.data.data[off] == 0xfe && b.data.data[off + 1] == 0xff) {
            ++skipped;
            continue;
        }
        if (!valid_script(b.data.data + off, b.data.size - off)) return false;
        writer.mEntriesId = tile.kind;
        writer.mLeft = tile.x;
        writer.mTop = tile.y;
        writer.mWidth = tile.width;
        writer.mHeight = tile.height;
        writer.mEntriesOffset = off;
        writer.mUnk_c04 = hd[2];
        writer.mUnk_c05 = hd[3];
        // The desktop writer uses a mutable pointer but only reads the script.
        writer.mEntries = const_cast<u8 *>(b.data.data + off);
        if (*writer.mEntries & RECT_WRITER_HEADER_FLAG) view.WriteRectFromBlocks(&writer);
        else view.WriteRectFromRowEntries(&writer);
    }
    return view.mNextTilePageIndex > 1;
}

u32 tile_file(bool newer, u32 index, u32 part, const u32 *table) {
    if (newer && (index == 68 || index == 69)) return 3137 - 131 + (index - 68) * 6 + part;
    return table[index] & 0xffff;
}

bool load_images(FSFileID base, bool newer, u32 idx, u32 pal, u32 theme) {
    u32 common = 0x68, color = 0x113;
    if (newer && (theme < 6 || theme == 255)) {
        common = (theme == 255 ? 2643 : 2738 + theme) - 131;
        color = 2750 - 131 + (theme == 255 ? 3 : theme);
    }
    memset(palettes, 0, sizeof palettes);
    return load_raw(base, 0x22b, screens, 0x800) &&
           load_raw(base, tile_file(newer, idx, 2, gBg2ScreenFileIds), screens + 0x400, 0x1800) &&
           load_raw(base, FILE_BG_PNL_D_2D_PA_I_S_NOHARA_BIN, screens + 0x1000, 0x1000) &&
           decompress(base, common, characters, 0x3000) &&
           decompress(base, tile_file(newer, idx, 0, gBg2CharFileIds), characters + 0x3000, 0x7000) &&
           decompress(base, FILE_BG_NCG_D_2D_I_S_TIKEI_NOHARA_NCG_BIN, characters + 0xa000, 0x4000) &&
           decompress(base, color, palettes, 0x400) &&
           decompress(base, tile_file(newer, pal, 1, gCyclePaletteFileIds), palettes + 0x400, 0x800) &&
           decompress(base, FILE_BG_NCL_D_2D_I_S_TIKEI_NOHARA_NCL_BIN, palettes + 0xc00, 0x400) &&
           decompress(base, FILE_BG_NCL_D_2D_A_J_JYOTYU_F_NCL_BIN, palettes + 0x1e00, 0x200);
}

int load_layer(FSFileID base, Scenery &layer, const RectRecord *rect, bool far) {
    u32 block = far ? 2 : 4;
    if (!gTableRecordCounts[block]) return 0;
    if (gTableRecordCounts[block] > gTableSizes[block] / sizeof(BackgroundEntry)) return -1;
    auto record = gCourseTables[0].mRecord;
    auto &entry = layer.entry;
    entry = far ? *GetBg1EntryOrFirst(rect->mBg1BackgroundId) : *GetBg3EntryOrFirst(rect->mBg3BackgroundId);
    u32 image = far ? record->mBg1CharFileIndex : record->mBg3CharFileIndex;
    u32 screen = entry.mScreenIndex;
    u32 palette = gCourseTables[block].mBackgroundEntries->mPaletteIndex;
    if (image == 0xffff || screen == 0xffff || palette == 0xffff || entry.mVerticalMode == 0xffff) return 0;
    if (image >= 76 || screen >= 76 || palette >= 76) return -1;
    u32 number = far ? 1 : 3;
    image = newer::scenery_file(uses119, number, image, newer::Image, far ? gBg1CharFileIds : gBg3CharFileIds) & 0xffff;
    screen = newer::scenery_file(uses119, number, screen, newer::Screen, far ? gBg1ScreenFileIds : gBg3ScreenFileIds) & 0xffff;
    palette = newer::scenery_file(uses119, number, palette, newer::Palette, far ? gFirstPaletteFileIds : gSecondPaletteFileIds) & 0xffff;
    if (image == 0x7a5 || screen == 0x7a5 || palette == 0x7a5) return 0;
    if (!decompress(base, image, layer.chars, sizeof layer.chars, true) ||
        !decompress(base, screen, (u8 *)layer.screen, sizeof layer.screen) ||
        !decompress(base, palette, layer.colors, sizeof layer.colors)) return -1;
    return far ? 2 : 8;
}

// At 1:1 zoom the ordinary horizontal parallax is relative to the left
// view edge, while vertical modes alternate between bottom and top anchors.
// Line scroll, half-screen swaps and time-dependent offsets need a game tick.
void draw_layer(const Scenery &layer, bool far, s32 left, s32 top) {
    const auto &entry = layer.entry;
    s32 horizontal = left - GetSlotRectLeft(0);
    if (gWrapMask == UINT32_MAX && (far || gFileAndHandlerTableIndex != 30)) {
        s32 limit = GetSlotRectRight(0) - GetSlotRectLeft(0);
        if (horizontal < 0) horizontal = 0;
        if (horizontal > limit) horizontal = limit;
    }
    s32 x = entry.mHorizontalMode >= 0x100 ? 0 : horizontal * gParallaxFactors[entry.mHorizontalMode & 15];
    bool fromTop = (entry.mVerticalMode & BACKGROUND_ENTRY_VERTICAL_MODE_OFFSET) != 0;
    s32 vertical = fromTop ? top - GetSlotRectTop(0) : GetSlotRectBottom(0) - top - 192;
    s32 y = vertical * gParallaxFactors[entry.mVerticalMode & 15];
    y = fromTop ? y + 0x20000 : 0x140000 - y - 0x20000;
    y += (s16)entry.mVerticalOffset * 0x8000;
    memcpy(hw_vram + (far ? 0x11000 : 0xc000), layer.chars, sizeof layer.chars);
    memcpy(hw_vram + (far ? 0x887400 : 0x887000), layer.colors, sizeof layer.colors);
    if (far) {
        // BG1 text screens are four 32x32 pages. BG3 is a linear affine map.
        auto dst = (u16 *)(hw_vram + 0x1c000);
        for (u32 i = 0; i < 64; ++i) {
            u32 row = (i >> 5) * 2048 + (i & 31) * 32;
            memcpy(dst + row, layer.screen + i * 64, 64);
            memcpy(dst + row + 1024, layer.screen + i * 64 + 32, 64);
        }
        reg_G2_BG1CNT = 0xf88b;
        u16 scroll[] = {(u16)(x >> 12), (u16)(y >> 12)};
        memcpy(hw_io + 0x14, scroll, sizeof scroll);
    } else {
        memcpy(hw_vram + 0x1a000, layer.screen, sizeof layer.screen);
        reg_G2_BG3CNT = 0xb40a;
        s32 affine[] = {0x100, 0x01000000, x >> 4, y >> 4};
        memcpy(hw_io + 0x30, affine, sizeof affine);
    }
}
}

bool newer::layout119() { return uses119; }

void mobile_tiles_reset() {
    ready = false;
    uses119 = false;
    scenery = 0;
    skipped = fallbacks = 0;
}

uint32_t vd_course_map_skipped() { return ready ? skipped : 0; }
uint32_t vd_course_map_fallbacks() { return ready ? fallbacks : 0; }

uint32_t vd_course_build_map(uint32_t seed) {
    mobile_tiles_reset();
    if (!hw_rom || !gSlotEntries[0] || !gTableRecordCounts[0] ||
        gTableSizes[3] < sizeof(BackgroundEntry)) return 0;
    auto region = FindRectById(gSlotEntries[0]->mContainingRectId, nullptr);
    u32 idx = gCourseTables[0].mRecord->mFileAndHandlerTableIndex;
    u32 pal = gCourseTables[3].mBackgroundEntries->mPaletteIndex;
    if (!region || idx >= 76 || pal >= 76) return 0;
    FS_Init(2);
    FSFileID base;
    if (!FS_ConvertPathToFileID(&base, (const u8 *)"rom:/00DUMMY")) return 0;
    // The original 1.19 ROM lacks the desktop import stamp. Detect its
    // expanded FAT layout and validate each resource before use.
    u32 fatBytes;
    memcpy(&fatBytes, hw_rom + 0x4c, 4);
    bool newer = base.mFileId == 131 && fatBytes == 3149 * 8;
    uses119 = newer;
    Bank banks[3];
    if (!read(base, 0x257, banks[0].data) || !read(base, 0x258, banks[0].offsets) ||
        !read(base, tile_file(newer, idx, 4, gEntryDataFileIds), banks[1].data) ||
        !read(base, tile_file(newer, idx, 5, gEntryOffsetsFileIds), banks[1].offsets) ||
        !read(base, FILE_BG_UNT_I_S_NOHARA_BIN, banks[2].data) ||
        !read(base, FILE_BG_UNT_I_S_NOHARA_HD_BIN, banks[2].offsets)) return 0;
    view = {};
    view.mNextTilePageIndex = 1;
    memset(gTilePages, 0, sizeof gTilePages);
    gTilePages[0] = storage[0];
    MIi_CpuClear16(gTileValueTable[14], storage[0], 0x200);
    rng = seed;
    gFileAndHandlerTableIndex = idx;
    init_handlers();
    ready = expand(banks) && load_images(base, newer, idx, pal, region->mBg3BackgroundId) &&
            load_raw(base, tile_file(newer, idx, 3, gTileFlagFileIds), gTileFlagTable, 0xc00) &&
            load_raw(base, FILE_BG_CHK_NOHARASUBUNITCHANGEDATA_BIN, gTileFlagTable + 0x300, 0x800);
    if (ready && gWrapMask != UINT32_MAX) view.CopyTilePageIndicesLeftToRight();
    return ready ? view.mNextTilePageIndex - 1 : 0;
}

int32_t vd_course_map_cell(uint32_t x, uint32_t y) {
    if (!ready || x >= 512 || y >= 256) return -1;
    u32 page = view.mTilePageIndices[(y >> 4) * 32 + (x >> 4)];
    return gTilePages[page][(y & 15) * 16 + (x & 15)];
}

int vd_course_tile_flags(uint32_t tile, const VDTerrainState *state, uint32_t *out) {
    if (!ready || !out || tile >= 0x600 || (state && state->giant_slots > 15)) return 0;
    active = state ? *state : VDTerrainState{};
    view.RefreshTileFlags(tile);
    *out = view.mTileFlags;
    return 1;
}

int vd_course_load_scenery() {
    scenery = 0;
    if (!ready) return -1;
    auto region = FindRectById(gSlotEntries[0]->mContainingRectId, nullptr);
    FSFileID base;
    if (!region || !FS_ConvertPathToFileID(&base, (const u8 *)"rom:/00DUMMY")) return -1;
    int far = load_layer(base, sky, region, true);
    int near = load_layer(base, landscape, region, false);
    if (far < 0 || near < 0) return -1;
    scenery = far | near;
    return scenery;
}

int vd_course_draw_map(uint32_t left, uint32_t top) {
    if (!ready || left >= 8192 || top >= 4096) return 0;
    hw_io[0x240] = 0x81;
    hw_io[0x244] = 0x84;
    vram_banks_changed();
    memcpy(hw_vram, characters, sizeof characters);
    memcpy(hw_vram + 0x884000, palettes, sizeof palettes);
    auto map = (u16 *)(hw_vram + 0x18000);
    // Cover the viewport and one extra tile on each scrolling edge.
    for (u32 row = 0; row <= 12; ++row) {
        for (u32 col = 0; col <= 16; ++col) {
            u32 x = (left / 16 + col) & (gWrapMask >> 16);
            u32 tile = vd_course_map_cell(x, top / 16 + row);
            if (tile >= 0x600) tile = gTileValueTable[14];
            tile = view.StoreQuadGridValueAndGetTile(tile, x * 16, (top / 16 + row) * 16);
            u16 *out = map + 128 * row + 2 * col;
            memcpy(out, screens + 4 * tile, 4);
            memcpy(out + 64, screens + 4 * tile + 2, 4);
        }
    }
    reg_GX_POWCNT = 0x820c;
    reg_GX_DISPCNT = 0x48010405 | (scenery << 8);
    reg_G2_BG2CNT = 0xb001;
    if (scenery & 2) draw_layer(sky, true, left, top);
    if (scenery & 8) draw_layer(landscape, false, left, top);
    u32 affine[] = {0x100, 0x01000000, (left & 15) << 8, (top & 15) << 8};
    memcpy(hw_io + 0x20, affine, sizeof affine);
    return 1;
}
