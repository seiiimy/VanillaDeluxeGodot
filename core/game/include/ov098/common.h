#pragma once
#include "types.h"
#include "main/file_ids.h"
#include "newer.h"

// Both suspended block variants use the same model pair. Keep acquisition
// and lookup on identical external IDs (mounted 1.19 FAT 2684 and 2685).
inline u32 SuspendedBlockNormalFile() {
    return newer::layout119() ? 0x9f9 : FILE_ENEMY_I_HATENA_NORMAL_NSBMD;
}

inline u32 SuspendedBlockUsedFile() {
    return newer::layout119() ? 0x9fa : 0xc50b0528;
}

class BulgeCurveBlock;

class HangingStripBlock;

BOOL LoadRopeNsbtx(void);

void SetPointValue(u32 positionX, u32 positionY, u16 value);

u16 GetPointValue(u32 positionX, u32 positionY);

#define BLOCK_STRIKE_KIND_VERTICAL_CONTACT 1

#define BLOCK_STRIKE_KIND_GROUND_POUND_DIVE 2

#define BLOCK_BREAK_CODE_VERTICAL_STRIKE 2

#define BLOCK_BREAK_CODE_CONTACT_BY_GIANT 3
