#pragma once

#include "types.h"

extern u16 gSlotDownBits[PLAYER_PLACES];
extern u16 gSlotRepeatBits[PLAYER_PLACES];
extern u16 gSlotRepeatTimer[PLAYER_PLACES];
extern u16 gSlotRepeatDelay[PLAYER_PLACES];
extern u16 gSlotRepeatInterval[PLAYER_PLACES];
extern u16 gUnreadSlotDownHighNibble[PLAYER_PLACES];
extern s32 gInputBytesRemaining;
extern s32 gSlotHistoryIndex;
extern s32 gInputBufferMode;
extern u8 *gInputBytePtr;
extern s32 gInputBytesRead;
extern u16 gSlotPressedBitsHistory[PLAYER_PLACES][4];
extern u16 gSlotDownBitsHistory[PLAYER_PLACES][4];

struct SlotActionMasks {
    union {
        struct {
            /* 00 */ u16 mUnk_00;
            /* 02 */ u16 mJumpMask;
            /* 04 */ u16 mUnk_04;
            /* 06 */ u16 mUnk_06;
            /* 08 */ u16 mUnk_08;
            /* 0a */ u16 mUnk_0a;
            /* 0c */ u16 mUnk_0c;
            /* 0e */ u16 mUnk_0e;
            /* 10 */ u16 mProjectileMask;
            /* 12 */ u16 mUnk_12;
            /* 14 */ u16 mUnk_14;
            /* 16 */ u16 mRunMask;
        };
        u16 mMasksByIndex[12];
    };
};

extern SlotActionMasks gSlotActionMasks[PLAYER_PLACES];
