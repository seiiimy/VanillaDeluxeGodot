// 42 packed pictures of the original's own screens that are part of its program, not of its files: the start-up screen, the
// touch buttons and the frames of the minigames. The decompiled source had their bytes. Here they come from the player's
// ROM, like everything else, so neither the source nor the built game holds them.
//
// The Chinese version (iQue) was put into the order of the USA version when the player chose it (scripts/ui/data/
// rom_versions.gd). What lies inside its program has other places and sizes, so it comes in a list behind the files: "VDX1"
// and the place of the list at 0x1f8 of the file. The list: how many, then number, place and size of each. Numbers: 0 the
// menu archive, 1 the archive with texts and fonts, 2 the table of all sounds, 3.. the pictures in the order of kData.
#include "platform.h"
#include "types.h"

extern "C" void MIi_UncompressBackward(u8 *end);
extern "C" {
void *malloc(__SIZE_TYPE__ size);
void free(void *p);
void *memcpy(void *dst, const void *src, __SIZE_TYPE__ size);
void *memset(void *dst, int value, __SIZE_TYPE__ size);
}

// So long is a picture of this size at most when it is packed. The USA version needs far less.
#define ROOM(size) (((size) * 9 / 8 + 11) & ~3)

u16 gBg1CharDataCompressed[ROOM(3072) / 2];
u8 gMainBg0CharData[ROOM(8192)];
u8 gMainBg0ScrData[ROOM(2048)];
u8 gSubBg2CharData[ROOM(16384)];
u8 gSubBg2ScrData[ROOM(2048)];
u8 gKind22Chars[ROOM(4096)];
u8 gKind27Chars[ROOM(4096)];
u8 gKind21Chars[ROOM(4096)];
u8 gKind14Chars[ROOM(4096)];
u8 gKind40Chars[ROOM(4096)];
u8 gKind39Chars[ROOM(4096)];
u8 gKind41Chars[ROOM(4096)];
u8 gKind43Chars[ROOM(4096)];
u8 gKind25Chars[ROOM(4096)];
u8 gParticipantKindChars[ROOM(4096)];
u8 gKind45Chars[ROOM(4096)];
u8 gKind42Chars[ROOM(4096)];
u8 gKind7Chars[ROOM(4096)];
u8 gKind44Chars[ROOM(4096)];
u8 gKind20Chars[ROOM(4096)];
u8 gKindsAfterParticipantChars[ROOM(4096)];
u8 gKind26Chars[ROOM(4096)];
u8 gKind4Chars[ROOM(4096)];
u8 gKind23Chars[ROOM(4096)];
u8 gKind12Chars[ROOM(4096)];
u8 gKind13Chars[ROOM(4096)];
u8 gKind24Chars[ROOM(4096)];
u8 gKind3Chars[ROOM(4096)];
u8 gKind11Chars[ROOM(4096)];
u8 gKind10Chars[ROOM(4096)];
u8 gKind6Chars[ROOM(4096)];
u8 gKind16Chars[ROOM(4096)];
u8 gKind15Chars[ROOM(4096)];
u8 gKind8Chars[ROOM(4096)];
u8 gKind9Chars[ROOM(4096)];
u8 gKind5Chars[ROOM(4096)];
u8 gKind19Chars[ROOM(4096)];
u8 gPlayerEntriesChars[ROOM(4096)];
u8 gKind18Chars[ROOM(4096)];
u8 gKind17Chars[ROOM(4096)];
u8 gValueTableCompressedObjHalfwords[ROOM(3744)];
u8 gKindChars0[ROOM(4096)];

struct RomData {
    void *to;
    u32 room;
    u32 size;      // in the USA version
    s32 overlay;   // -1 = the part that is always loaded
    u32 address;   // where the DS has it
};
static const RomData kData[] = {
    {gBg1CharDataCompressed, sizeof gBg1CharDataCompressed, 1120, -1, 0x02039218},
    {gMainBg0CharData, sizeof gMainBg0CharData, 1518, 1, 0x020cd144},
    {gMainBg0ScrData, sizeof gMainBg0ScrData, 494, 1, 0x020cd934},
    {gSubBg2CharData, sizeof gSubBg2CharData, 3368, 1, 0x020cdb24},
    {gSubBg2ScrData, sizeof gSubBg2ScrData, 696, 1, 0x020ce86c},
    {gKind22Chars, sizeof gKind22Chars, 376, 127, 0x020a9140},
    {gKind27Chars, sizeof gKind27Chars, 380, 127, 0x020a92b8},
    {gKind21Chars, sizeof gKind21Chars, 408, 127, 0x020a9434},
    {gKind14Chars, sizeof gKind14Chars, 448, 127, 0x020a95cc},
    {gKind40Chars, sizeof gKind40Chars, 472, 127, 0x020a978c},
    {gKind39Chars, sizeof gKind39Chars, 484, 127, 0x020a9964},
    {gKind41Chars, sizeof gKind41Chars, 536, 127, 0x020a9b48},
    {gKind43Chars, sizeof gKind43Chars, 560, 127, 0x020a9d60},
    {gKind25Chars, sizeof gKind25Chars, 616, 127, 0x020a9f90},
    {gParticipantKindChars, sizeof gParticipantKindChars, 624, 127, 0x020aa1f8},
    {gKind45Chars, sizeof gKind45Chars, 632, 127, 0x020aa468},
    {gKind42Chars, sizeof gKind42Chars, 636, 127, 0x020aa6e0},
    {gKind7Chars, sizeof gKind7Chars, 644, 127, 0x020aa95c},
    {gKind44Chars, sizeof gKind44Chars, 648, 127, 0x020aabe0},
    {gKind20Chars, sizeof gKind20Chars, 740, 127, 0x020aae68},
    {gKindsAfterParticipantChars, sizeof gKindsAfterParticipantChars, 836, 127, 0x020ab14c},
    {gKind26Chars, sizeof gKind26Chars, 996, 127, 0x020ab490},
    {gKind4Chars, sizeof gKind4Chars, 1048, 127, 0x020ab874},
    {gKind23Chars, sizeof gKind23Chars, 1048, 127, 0x020abc8c},
    {gKind12Chars, sizeof gKind12Chars, 1072, 127, 0x020ac0a4},
    {gKind13Chars, sizeof gKind13Chars, 1092, 127, 0x020ac4d4},
    {gKind24Chars, sizeof gKind24Chars, 1148, 127, 0x020ac918},
    {gKind3Chars, sizeof gKind3Chars, 1152, 127, 0x020acd94},
    {gKind11Chars, sizeof gKind11Chars, 1172, 127, 0x020ad214},
    {gKind10Chars, sizeof gKind10Chars, 1272, 127, 0x020ad6a8},
    {gKind6Chars, sizeof gKind6Chars, 1280, 127, 0x020adba0},
    {gKind16Chars, sizeof gKind16Chars, 1284, 127, 0x020ae0a0},
    {gKind15Chars, sizeof gKind15Chars, 1308, 127, 0x020ae5a4},
    {gKind8Chars, sizeof gKind8Chars, 1336, 127, 0x020aeac0},
    {gKind9Chars, sizeof gKind9Chars, 1352, 127, 0x020aeff8},
    {gKind5Chars, sizeof gKind5Chars, 1412, 127, 0x020af540},
    {gKind19Chars, sizeof gKind19Chars, 1472, 127, 0x020afac4},
    {gPlayerEntriesChars, sizeof gPlayerEntriesChars, 1828, 127, 0x020b0084},
    {gKind18Chars, sizeof gKind18Chars, 1888, 127, 0x020b07a8},
    {gKind17Chars, sizeof gKind17Chars, 1988, 127, 0x020b0f08},
    {gValueTableCompressedObjHalfwords, sizeof gValueTableCompressedObjHalfwords, 952, 128, 0x020fe000},
    {gKindChars0, sizeof gKindChars0, 848, 130, 0x021391cc},
};

static u32 word(u32 offset) { return *(const u32 *) (hw_rom + offset); }

extern "C" const u8 *rom_extra(u32 number, u32 *size) {
    *size = 0;
    if (hw_rom_size < 0x200 || word(0x1f8) != 0x31584456) return NULL;  // "VDX1"
    const u32 list = word(0x1fc);
    if (list > hw_rom_size - 4 || (list & 3) != 0) return NULL;
    const u32 count = word(list);
    if (count > 64 || list + 4 + count * 12 > hw_rom_size) return NULL;
    for (u32 i = 0; i < count; i++) {
        const u32 row = list + 4 + i * 12, place = word(row + 4), length = word(row + 8);
        if (word(row) != number || place > hw_rom_size || length > hw_rom_size - place) continue;
        *size = length;
        return hw_rom + place;
    }
    return NULL;
}
// The logo of the title is cut into other pieces in the other versions, and the tables for that are part of their program: number 45 of the list.
// i: the three words before and after their pictures are exchanged, then the trade mark, the line with the year, what lies on top. NULL: as in the USA.
struct OamSourceEntry;
extern "C" OamSourceEntry *rom_logo(u32 i, s32 *x, s32 *y) {
    u32 size;
    const u8 *d = rom_extra(45, &size);
    if (d == NULL || size < 9 * 8 || i >= 9 || ((u32) d & 3) != 0) return NULL;
    const u32 from = *(const u32 *) (d + i * 8);
    if (from < 9 * 8 || (from & 3) != 0) return NULL;
    for (u32 at = from; at <= size - 8; at += 8) {
        if (*(const u16 *) (d + at + 6) != 0xffff) continue;            // the last piece
        *x = *(const s16 *) (d + i * 8 + 4), *y = *(const s16 *) (d + i * 8 + 6);
        return (OamSourceEntry *) (d + from);
    }
    return NULL;
}
// Where the letters of a word of the minigames are in its picture: number 46. kind: TouchButton.mKind. NULL: as in the USA.
extern "C" OamSourceEntry *rom_word(s32 kind) {
    u32 size;
    const u8 *d = rom_extra(46, &size);
    if (d == NULL || size < 47 * 4 || kind < 3 || kind >= 47 || ((u32) d & 3) != 0) return NULL;
    const u32 from = *(const u32 *) (d + kind * 4);
    if (from < 47 * 4 || (from & 3) != 0) return NULL;
    for (u32 at = from; at <= size - 8 && at < from + 32 * 8; at += 8)
        if (*(const u16 *) (d + at + 6) == 0xffff) return (OamSourceEntry *) (d + from);
    return NULL;
}
extern "C" BOOL rom_has_extras(void) { return hw_rom_size >= 0x200 && word(0x1f8) == 0x31584456; }

// The Chinese font is far larger than the heaps of the USA version expect: such a font gets a place of its own. NULL: load it as usual.
extern "C" void MI_UncompressLZ8(void *from, void *to);
extern u8 gMessageCommonArchiveMemory[];
extern "C" u32 rom_last_file;
u32 rom_last_file;                      // what the game asked for last, for the message when it stops
extern "C" void *rom_large_font(u32 file) {
    alignas(32) static u8 room[2][0x100000];
    const u8 *d = gMessageCommonArchiveMemory;
    if (!rom_has_extras() || file - 0xca03 > 1 || *(const u32 *) d != 0x4352414e) return NULL;
    const u8 *places = d + 16, *data = places;                          // the first part: where the files are
    for (u32 i = 0; i < 2; i++) data += *(const u32 *) (data + 4);      // then names, then the files
    if ((file & 0xff) >= *(const u16 *) (places + 8)) return NULL;
    const u32 *place = (const u32 *) (places + 12 + (file & 0xff) * 8);
    const u8 *from = data + 8 + place[0];
    u32 size = place[1] - place[0];
    const BOOL packed = *(const u32 *) from == 0x37375a4c;              // "LZ77"
    if (packed) size = *(const u32 *) (from + 4) >> 8;
    if (size <= 0x8000 || size > sizeof room[0]) return NULL;
    if (packed) MI_UncompressLZ8((void *) (from + 4), room[file - 0xca03]);
    else memcpy(room[file - 0xca03], from, size);
    return room[file - 0xca03];
}

// main: the unpacked first part of the program, which begins at base.
extern "C" BOOL romdata_load(const u8 *main, u32 base, u32 size) {
    u8 *image = NULL;
    s32 loaded = -1;
    u32 imageBase = 0, imageSize = 0;
    BOOL good = TRUE;
    if (rom_has_extras()) {
        for (u32 i = 0; i < sizeof kData / sizeof kData[0]; i++) {
            u32 length;
            const u8 *from = rom_extra(3 + i, &length);
            memset(kData[i].to, 0, kData[i].room);                      // not found: nothing is drawn there
            if (from != NULL && length <= kData[i].room) memcpy(kData[i].to, from, length);
        }
        return TRUE;
    }
    for (const RomData &d : kData) {
        if (d.overlay >= 0 && d.overlay != loaded) {
            free(image);
            image = NULL;
            loaded = d.overlay;
            const u32 entry = word(0x50) + d.overlay * 32;  // overlay table: id, address, size, ..., file, packed size and flag
            if (entry + 32 > hw_rom_size) return FALSE;
            const u32 file = word(0x48) + word(entry + 24) * 8;
            if (file + 8 > hw_rom_size) return FALSE;
            const u32 from = word(file), length = word(file + 4) - from, packed = word(entry + 28);
            imageBase = word(entry + 4), imageSize = word(entry + 8);
            if (length > imageSize || imageSize > 0x100000 || from + length > hw_rom_size) return FALSE;
            image = (u8 *) malloc(imageSize);
            if (image == NULL) return FALSE;
            memset(image, 0, imageSize);
            memcpy(image, hw_rom + from, length);
            if ((packed >> 24 & 1) != 0) MIi_UncompressBackward(image + (packed & 0xffffff));
        }
        const u8 *from = d.overlay < 0 ? main : image;
        const u32 offset = d.address - (d.overlay < 0 ? base : imageBase), most = d.overlay < 0 ? size : imageSize;
        if (offset + d.size > most) good = FALSE;
        else memcpy(d.to, from + offset, d.size);
        if (((const u8 *) d.to)[0] != 0x10) good = FALSE;  // the mark of packed data
    }
    free(image);
    return good;
}

// For tests: one number over all of it. 0x8efd74ac with the USA version.
extern "C" u32 romdata_sum(void) {
    u32 h = 0x811c9dc5;
    for (const RomData &d : kData)
        for (u32 i = 0; i < d.size; i++) h = (h ^ ((const u8 *) d.to)[i]) * 0x01000193;
    return h;
}
