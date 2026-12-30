#pragma once

#include "types.h"
#include "autoload_2/process_create_delete.h"

class TiledPartQuadBar;

struct TiledPartQuadBarCreationBits {
    u32 mLengthInTiles : 8;
    u32 mSplitTileCount : 8;
    u32 mKind : 6;
    u32 mSetIndex : 2;
    u32 pad_18 : 4;
    u32 mDirection : 2;
    u32 mSlotHigh : 1;  // PORT: preserve the original low bit at 31 for slots 0 and 1.
    u32 mSlotIndex : 1;
};

union TiledPartQuadBarCreationView {
    u32 mWord;
    TiledPartQuadBarCreationBits mFields;
};

// PORT: the original two-player encoding puts the owner in bit 31.
// Only use its spare bit for an actual third or fourth player.
static inline u32 TileRunOwnerBits(u32 slot, u32 slots) {
    return (slot << 31) | (slot < slots ? (slot & 2u) << 29 : 0u);
}

static inline u32 TileRunOwner(TiledPartQuadBarCreationBits bits) {
    return bits.mSlotIndex | (bits.mSlotHigh << 1);
}

extern u16 gPartQuadBarFirstPartKinds[];
extern u16 gPartQuadBarLastPartKinds[];
extern ProcessKindRecord gKindRecord211;
