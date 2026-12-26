#pragma once

#include "types.h"

class SlotPlayer;

extern u8 gUnwrittenExecuteGateFlag;
extern s32 gSlotCount;
extern s32 gSlotMask;
extern u8 gHasDeathStarted[4];
extern s32 gIsAimRequested;
extern s16 gGaugeValues[PLAYER_PLACES];
extern s32 gIsSurpriseRequested;
extern s16 gUnreadSlotValues[PLAYER_PLACES];
extern u8 gSlotStoredPowers[4];
extern s16 gInvincibleTimers[PLAYER_PLACES];
extern u8 gSlotCharacters[4];
extern s16 gColorTimers[PLAYER_PLACES];
extern s8 gSlotPowers[4];
extern s32 gLifeRemovalCounts[PLAYER_PLACES];
extern s32 gSlotSignals[PLAYER_PLACES];
extern SlotPlayer *gObjectBySlot[PLAYER_PLACES];
extern s32 gCollectedCoinCounts[PLAYER_PLACES];
extern s32 gStarCoinCounts[PLAYER_PLACES];
extern u32 gCoinCounts[PLAYER_PLACES];
extern u32 gScores[PLAYER_PLACES];
extern s32 gClaimedCountPositions[PLAYER_PLACES];
extern s32 gReachedCountPositions[PLAYER_PLACES];
extern s32 gLivesRemaining[PLAYER_PLACES];
extern s32 gMoveTargetPos[3];
extern s32 gAimPos[3];
extern u16 gMatTexPlttBaseTable[12];
extern s32 gJumpPressedHistory[PLAYER_PLACES][4];
extern s32 gJumpDownHistory[PLAYER_PLACES][4];
extern s32 gMatTexImageParamTable[32];
