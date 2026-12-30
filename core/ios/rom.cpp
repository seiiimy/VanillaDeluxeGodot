// Read-only host-owned card image. The SDK owns file commands and queues.
// ROM offsets stay 32-bit even when the host address is above 4 GiB.
#include "rom.h"
#include "components.h"
#include "../platform/platform.h"
#include "archive_load_and_table_reading.h"
#include "file_archive_access_2.h"
#include "file_archive_access_3.h"
#include "file_archive_access_5.h"
#include "file_archive_access_6.h"
#include "file_archive_access_7.h"
#include "file_command_handlers.h"
#include "file_handle_setup.h"
#include "overlay_rom_loader.h"
#include "autoload_3/file_archive_list_and_fifo_flag.h"
#include "autoload_3/file_system_rom_state.h"
#include <string.h>

static_assert(offsetof(FileCommandData, w.mUnk_04) == offsetof(FileCommandData, d.mId.mFileId));
static_assert(offsetof(FileCommandData, w.mUnk_08) == offsetof(FileCommandData, p.mUnk_08));
static_assert(offsetof(FileCommandData, w.mUnk_08) == offsetof(FileCommandData, h.mPos));
static_assert(offsetof(Unk02068edc, mUnk_04) == offsetof(FSDirEntry, mUnk_00.h.mOwnId));
static_assert(offsetof(Unk02068edc, mUnk_14) == offsetof(FSDirEntry, mUnk_14));
static_assert(sizeof(Unk02068edc) == sizeof(FSDirEntry));

const uint8_t *hw_rom;
uint32_t hw_rom_size;
namespace {
bool locked;
u32 word(const u8 *p) {
    u32 n;
    memcpy(&n, p, sizeof n);
    return n;
}
u16 half(const u8 *p) {
    u16 n;
    memcpy(&n, p, sizeof n);
    return n;
}
bool span(u32 at, u32 count, u32 size) {
    return at <= size && count <= size - at;
}

// FSi_ReadTable assumes a valid directory tree. Check every record before
// giving the SDK any pointers, including the parent links used by "..".
bool validate(const u8 *data, u32 size) {
    if (!data || size < 0x200 || size > INT32_MAX || memcmp(data + 12, "A2DE", 4)) return false;
    u32 fnt = word(data + 0x40), nameSize = word(data + 0x44);
    u32 fat = word(data + 0x48), fileSize = word(data + 0x4c);
    if (fnt < 0x200 || fat < 0x200 || !span(fnt, nameSize, size) || !span(fat, fileSize, size) ||
        nameSize < 9 || !fileSize || fileSize % 8 || fileSize / 8 > 65536) return false;
    for (u32 i = 0; i < fileSize; i += 8) {
        u32 start = word(data + fat + i), end = word(data + fat + i + 4);
        if (start > end || end > size) return false;
    }
    const u8 *table = data + fnt;
    u32 dirs = half(table + 6);
    if (!dirs || dirs > 4095 || dirs * 8 > nameSize) return false;
    u8 incoming[4096] = {};
    u32 budget = nameSize - dirs * 8;
    for (u32 i = 0; i < dirs; ++i) {
        u32 offset = word(table + i * 8), index = half(table + i * 8 + 4);
        if (offset < dirs * 8) return false;
        u32 pos = offset;
        for (;;) {
            if (pos >= nameSize || pos - offset >= budget) return false;
            u8 tag = table[pos++];
            if (!tag) break;
            u32 len = tag & 127;
            if (!len || !span(pos, len, nameSize)) return false;
            for (u32 j = 0; j < len; ++j) {
                u8 c = table[pos++];
                if (!c || c == '/' || c == '\\') return false;
            }
            if (tag & 128) {
                if (!span(pos, 2, nameSize)) return false;
                u32 child = half(table + pos) & 4095;
                if (!child || child >= dirs || incoming[child] ||
                    (half(table + child * 8 + 6) & 4095) != i) return false;
                incoming[child] = (u8)(len + 1);
                pos += 2;
            } else if (index++ >= fileSize / 8) return false;
        }
        budget -= pos - offset;
    }
    // Prevent cyclic directory ancestry and lengths that overflow the
    // SDK's 16-bit path buffer count, including a maximum-size final name.
    for (u32 i = 1; i < dirs; ++i) {
        u32 node = i, len = 6 + 127;
        for (u32 depth = 0; node; ++depth) {
            if (depth >= dirs || !incoming[node]) return false;
            len += incoming[node];
            if (len > 65535) return false;
            node = half(table + node * 8 + 6) & 4095;
        }
    }
    return true;
}

void reset(bool releaseCourse = true) {
    if (releaseCourse) vd_course_close();
    current_dir_pos = {};
    arc_list = nullptr;
    fsi_arc_rom = {};
    fsi_ovt7 = fsi_ovt9 = {};
    is_init = 0;
}
}

extern "C" {
void MI_CpuFill8(void *dst, u32 value, u32 size) { memset(dst, value, size); }
void MI_CpuCopy8(const void *src, void *dst, u32 size) {
    // A forward overlap feeds the bytes just written into subsequent reads.
    if ((uintptr_t)dst - (uintptr_t)src >= size) {
        memmove(dst, src, size);
        return;
    }
    for (u32 i = 0; i < size; ++i) ((u8 *)dst)[i] = ((const u8 *)src)[i];
}

s32 FSi_ReadRomCallback(FSArchive *, void *dst, u32 src, u32 len) {
    if (!hw_rom || !span(src, len, hw_rom_size) || (len && !dst)) return ARCHIVE_COMMAND_RESULT_FAILED;
    if (len) memcpy(dst, hw_rom + src, len);
    return ARCHIVE_COMMAND_RESULT_SUCCESS;
}

void hw_rom_read(u32 offset, void *dst, u32 size) {
    if (FSi_ReadRomCallback(nullptr, dst, offset, size) && dst) memset(dst, 0, size);
}

s32 FSi_WriteDummyCallback(FSArchive *, const void *, u32, u32) {
    return ARCHIVE_COMMAND_RESULT_UNSUPPORTED;
}

s32 FSi_RomArchiveProc(FSFile *file, u32 command) {
    // Validate before the SDK shifts the index to form a FAT offset.
    if (command == 6 && file->mArg.d.mId.mFileId >= fsi_arc_rom.mFatSize / 8)
        return ARCHIVE_COMMAND_RESULT_FAILED;
    if (command == ARCHIVE_COMMAND_INDEX_OPEN_BY_RANGE &&
        (file->mArg.w.mUnk_00 > file->mArg.w.mUnk_04 || file->mArg.w.mUnk_04 > hw_rom_size))
        return ARCHIVE_COMMAND_RESULT_FAILED;
    return ARCHIVE_COMMAND_RESULT_USE_DEFAULT;
}

void FSi_InitRom(u32 dmaNo) {
    if (!hw_rom || is_init) return;
    fsi_default_dma_no = dmaNo;
    FS_InitArchive(&fsi_arc_rom);
    if (!FS_RegisterArchiveName(&fsi_arc_rom, (const u8 *)"rom", 3)) return;
    FS_SetArchiveProc(&fsi_arc_rom, FSi_RomArchiveProc, (1 << 6) | (1 << 7));
    is_init = FS_LoadArchive(&fsi_arc_rom, nullptr, word(hw_rom + 0x48), word(hw_rom + 0x4c),
                            word(hw_rom + 0x40), word(hw_rom + 0x44), FSi_ReadRomCallback, FSi_WriteDummyCallback);
}

void FS_Init(u32 dmaNo) { FSi_InitRom(dmaNo); }

u32 FS_CreateFileFromRom(FSFile *file, u32 offset, u32 size) {
    if (!is_init || !span(offset, size, hw_rom_size)) return 0;
    return FS_OpenFileDirect(file, &fsi_arc_rom, offset, offset + size, 0xffff);
}

int vd_rom_mount(const uint8_t *data, uint32_t size) {
    if (locked || !validate(data, size)) return 0;
    reset();
    hw_rom = data;
    hw_rom_size = size;
    FS_Init(2);
    return is_init;
}

int vd_rom_unmount() {
    if (locked || !hw_rom) return 0;
    reset();
    hw_rom = nullptr;
    hw_rom_size = 0;
    return 1;
}

int32_t vd_rom_read_file(const char *path, uint32_t offset, void *dst, uint32_t size) {
    if (locked || !is_init || !path || (!dst && size) || size > INT32_MAX) return -1;
    FSFile file;
    FS_InitFile(&file);
    if (!FS_OpenFile(&file, (const u8 *)path)) return -1;
    u32 len = file.mProp.p.mUnk_08 - file.mProp.p.mUnk_04;
    s32 result = -1;
    if (offset <= len && FS_SeekFile(&file, offset, FILE_SEEK_FROM_START))
        result = dst ? FS_ReadFile(&file, dst, size) : (s32)(len - offset);
    FS_CloseFile(&file);
    return result;
}
}

void rom_session_begin() {
    locked = true;
    reset(false); // retain course resources staged before game entry
    if (hw_rom) memcpy(hw_shared + 0xe00, hw_rom, 0x160);
}
void rom_session_end() {
    locked = false;
    reset();
    if (hw_rom) FS_Init(2);
}
