#include "ov010/coin.h"
#include "fixed12.h"
#include "main/smoothed_value.h"
#include "ov010/rotating_platform.h"
#include "newer.h"
#include "ov010/scrolling_quad_grid.h"
#include "ov010/cross_watcher.h"
#include "ov010/slot_zoom.h"
#include "ov000/tile_contact_find.h"
#include "types.h"
#include "main/plane_vector.h"
#include "autoload_2/object_lists.h"
#include "autoload_2/approach_target_values.h"
#include "autoload_2/process_create_delete.h"
#include "autoload_2/process_kinds.h"
#include "itcm/irq_wake.h"
#include "main/file_slot.h"
#include "ov010/course_camera.h"
#include "ov010/model_object.h"
#include "ov010/animated_model_object.h"
#include "ov010/bulge_curve_strip.h"
#include "ov010/transient.h"
#include "render_object_resources_5.h"
#include "ov010/slot_player.h"
#include "main/common.h"
#include "ov010/path_progress_tracker.h"
#include "ov010/slot_shakes.h"
#include "ov000/common.h"
#include "ov011/slot_player_state.h"
#include "main/text_reader_and_canvas.h"
#include "main/sub_oam_entries.h"
#include "main/line_rider.h"
#include "main/slot_players.h"
#include "main/second_startup_screen.h"
#include "ov011/common.h"
#include "main/sound_requests.h"
#include "ov000/reactive_object.h"
#include "ov010/three_part_quad.h"
#include "ov010/tile_follower_platform_scale.h"
#include "ov010/rotated_strip.h"
#include "main/file_slot_loading.h"
#include "registers.h"
#include "heap_block_free_and_resize.h"
#include "model_material_set.h"
#include "angle.h"
#include "ov010/frame_cycles.h"
#include "func_step.h"

static inline void SetPositionY(SlotPlayer *object, s32 newHeight) {
    Vector *positionPtr = &object->mPos;
    Vector positionCopy = *positionPtr;
    positionCopy.y = newHeight;
    object->mPos = positionCopy;
}

static inline BOOL IsObjectLinked(SlotPlayer *object) {
    return object->mLinkedObject != NULL;
}

static inline BOOL IsGroupValueEqual(s32 value, s32 expected) {
    return value == expected;
}

static inline void WriteTexCoordSignExtended(s16 horizontalTextureCoord, s16 verticalTextureCoord) {
    reg_G3_TEXCOORD = horizontalTextureCoord | (verticalTextureCoord << 16);
}

static inline void WriteVertexXYZSignExtended(s16 horizontal, s16 vertical, s16 depth) {
    reg_G3_VTX_16 = horizontal | (vertical << 16);
    reg_G3_VTX_16 = depth;
}

static inline void WriteVertexXYSignExtended(s16 horizontal, s16 vertical) {
    reg_G3_VTX_XY = horizontal | (vertical << 16);
}

inline ModelObject::~ModelObject() {}

RotatingPlatformFn gRotatingPlatformDefaultFuncEntry = &RotatingPlatform::AdvanceMotion;

ProcessKindRecord gRotatingPlatformRecord = {{&CreateRotatingPlatform, 0xfe, 0x5b}, &LoadRotatingPlatformModel};
ProcessKindRecord gRotatingPlatformKind255Record = {{&CreateRotatingPlatformKind255, 0xff, 0x5c}, 0};
ProcessKindRecord gRotatingPlatformKind256Record = {{&CreateRotatingPlatformKind256, 0x100, 0x5d}, 0};

Process *CreateRotatingPlatform(void) {
    return new RotatingPlatform();
}

Process *CreateRotatingPlatformKind255(void) {
    return new RotatingPlatformKind255();
}

Process *CreateRotatingPlatformKind256(void) {
    return new RotatingPlatformKind256();
}

void RotatingPlatform::RecordSlotAndStartTimer(RotatingPlatform *platform, ReactiveObject *otherObject) {
    if (IsGroupValueEqual(otherObject->mGroup, 1)) {
        s8 slotIndex = otherObject->mOwnerSlot;
        platform->mSlotTimers[slotIndex] = 8;
        platform->mRecordedSlots[slotIndex] = slotIndex;
    }
}

void NopRotatingPlatformBoundsCallback(void *platform, void *otherObject) {}

BOOL LoadRotatingPlatformModel(void) {
    AcquireHeapFileInActiveSlots(0xc70d05d6, 0);
    return TRUE;
}

BOOL RotatingPlatform::SetCurrentFunc(RotatingPlatformFn *newEntry) {
    if (mCurrentFuncEntry != newEntry) {
        if (mCurrentFuncEntry != NULL) {
            mCurrentFuncStep = FUNC_STEP_EXIT;
            (this->*(*mCurrentFuncEntry))();
        }
        mCurrentFuncEntry = newEntry;
        mCurrentFuncStep = FUNC_STEP_ENTER;
        (this->*(*mCurrentFuncEntry))();
    }
    return TRUE;
}

void RotatingPlatform::AdvanceCurrentFuncOrDefault() {
    if (mCurrentFuncEntry == NULL) {
        SetCurrentFunc(&gRotatingPlatformDefaultFuncEntry);
    }
    (this->*(*mCurrentFuncEntry))();
}

BOOL RotatingPlatform::PlaceEachSlotObject() {
    Vector slotPositionCopy;
    for (s32 slot = 0; slot < PLAYER_SLOTS; slot++) {
        if (mRecordedSlots[slot] >= 0) {
            SlotPlayer *firstSlotObject = GetObjectBySlot(mRecordedSlots[slot]);
            Vector *firstSlotPosition = &firstSlotObject->mPos;
            s32 firstHorizontalOffset = firstSlotPosition->x;
            slotPositionCopy.x = firstHorizontalOffset;
            slotPositionCopy.y = firstSlotPosition->y;
            slotPositionCopy.z = firstSlotPosition->z;
            s32 firstAnglePerCall;
            s32 firstPlatformHorizontal = mPos.x;
            firstAnglePerCall = mAnglePerCall;
            firstHorizontalOffset = firstHorizontalOffset - firstPlatformHorizontal;
            s32 firstSineAngle;
            if (firstAnglePerCall != 0) {
                firstSineAngle = 0x1000;
                if (firstHorizontalOffset < 0) {
                    firstSineAngle = -0x7000;
                }
            } else {
                firstSineAngle = 0;
                if (firstHorizontalOffset < 0) {
                    firstSineAngle = -ANGLE_HALF_TURN;
                }
            }
            if (IsObjectLinked(firstSlotObject) == 0) {
                if (firstHorizontalOffset < 0) {
                    firstHorizontalOffset = -firstHorizontalOffset;
                }
                firstSlotObject->SetDrivenPosXAndAnglePerCall(
                    firstPlatformHorizontal +
                        MUL_FIXED12_ROUNDED(firstHorizontalOffset, FX_SinCosTable_[(((u16) firstSineAngle >> 4) << 1) + 1]),
                    firstAnglePerCall + 0x600);
            }
        }
    }
    return FALSE;
}

BOOL RotatingPlatform::AdvanceAngleToTarget(s16 *anglePtr, s16 targetAngle, s16 angleStep) {
    s16 oldAngle = *anglePtr;
    if ((s16) (oldAngle - targetAngle) > 0) {
        *anglePtr = oldAngle + angleStep;
        return FALSE;
    }
    *anglePtr = oldAngle + angleStep;
    s32 stepTimesPastTarget = (s32) angleStep * (s16) (*anglePtr - targetAngle);
    if (stepTimesPastTarget >= 0) {
        *anglePtr = targetAngle;
        return TRUE;
    }
    return FALSE;
}

void RotatingPlatform::AdvanceAngle() {
    BOOL isRidden = FALSE;
    for (s32 slot = 0; slot < PLAYER_SLOTS; slot++) {
        if (mRecordedSlots[slot] != -1) isRidden = TRUE;
    }
    if (isRidden) {
        mAnglePerCallRamp += 1;
        if (mAnglePerCallRamp >= 0x40) {
            mAnglePerCallRamp = 0x40;
        }
        mRotation.mAngleY = mRotation.mAngleY + mAnglePerCall;
        mAnglePerCall = mAnglePerCall + mAnglePerCallRamp;
        if ((u32) mAnglePerCall >= 0xc00) {
            mAnglePerCall = 0xc00;
        }
        mAngleToTargetPending = 1;
    } else if (mAngleToTargetPending != 0) {
        mAnglePerCall -= 0x40;
        s32 reachedMinimum = 0;
        s32 anglePerCall = mAnglePerCall;
        if ((u32) anglePerCall <= 0x3aa || anglePerCall < 0) {
            reachedMinimum = 1;
            mAnglePerCall = 0x3aa;
        }
        if (reachedMinimum != 0) {
            if (AdvanceAngleToTarget(&mRotation.mAngleY, gQuarterRotation.mAngleY, mAnglePerCall) != 0) {
                mAngleToTargetPending = 0;
            }
        } else {
            mRotation.mAngleY = mRotation.mAngleY + mAnglePerCall;
        }
    } else {
        mAnglePerCallRamp = 0;
        if (gQuarterFrameIndex == 0) {
            mAnglePerCall = 0;
        } else {
            mAnglePerCall = 0x2aa;
        }
        mRotation.mAngleY = gQuarterRotation.mAngleY;
    }
}

void RotatingPlatform::AdvanceNodeOffsetAndBounds() {
    s32 timerRunning = 0;
    for (s32 slot = 0; slot < PLAYER_SLOTS; slot++) {
        if (mSlotTimers[slot] != 0) timerRunning = 1;
    }
    if (timerRunning != 0) {
        mNodeOffsetY -= 0x1000;
        if (mNodeOffsetY <= -0x6d36) {
            mNodeOffsetY = -0x6d36;
        }
        s32 loweredAmount = mNodeOffsetY;
        if (loweredAmount < 0) {
            loweredAmount = -loweredAmount;
        }
        s32 riderTopY = mPos.y + (0x1d000 - loweredAmount);
        for (s32 slot = 0; slot < PLAYER_SLOTS; slot++) {
            if (mRecordedSlots[slot] != -1) {
                SetPositionY(GetObjectBySlot(mRecordedSlots[slot]), riderTopY);
            }
        }
    } else {
        mNodeOffsetY += 0x3000;
        if (mNodeOffsetY >= 0) {
            mNodeOffsetY = 0;
        }
    }
    mNodeTranslation.y = mNodeOffsetY;
    s32 boundsLowered = mNodeOffsetY;
    if (boundsLowered < 0) {
        boundsLowered = -boundsLowered;
    }
    mBoundsRecord.mTop = 0x1d000 - boundsLowered;
    mBounds.InitFromRecord(this, &mBoundsRecord, 0, 0, &mBoundsScale);
}

BOOL RotatingPlatform::AdvanceMotion() {
    s8 step = mCurrentFuncStep;
    if (step == FUNC_STEP_ENTER) {
        mCurrentFuncStep = step + 1;
    } else if (step != FUNC_STEP_EXIT) {
        PlaceEachSlotObject();
        AdvanceAngle();
        AdvanceNodeOffsetAndBounds();
    }
    return TRUE;
}

void RotatingPlatform::SetCallbackUser(void *user) {
    mModel.mRenderObject.mPtrUser = user;
}

void WriteNodeTranslation(NNSG3dRS *renderState) {
    s32 nodeDesc;
    if ((renderState->mFlag & 0x10) != 0) {
        nodeDesc = renderState->mCurrentNodeDesc;
    } else {
        nodeDesc = -1;
    }
    NNSG3dJntAnmResult *jointResult = renderState->mJntAnmResult;
    NNSG3dRenderObj *renderObject = renderState->mRenderObj;
    RotatingPlatform *owner = (RotatingPlatform *) renderObject->mPtrUser;
    if (owner == NULL) {
        return;
    }
    if (nodeDesc != 1) {
        return;
    }
    jointResult->mFlag &= ~4;
    Vec3 *nodeTranslation = &owner->mNodeTranslation;
    jointResult->mTrans = *nodeTranslation;
}

void RotatingPlatform::SetRenderObjectCallback(NNSG3dSbcCallBackFunc callback) {
    mModel.SetRenderObjectCallback(callback, NULL, 6, 2);
}

BOOL RotatingPlatform::TryCreateModelsOrLocateTexture() {
    return mModel.InitModelRenderObject(FindSlotFileData(0xc70d05d6), 0, 0) != 0;
}

s32 RotatingPlatform::TryInitOnCreate() {
    if (TryCreateFittedHeap(0x40, gProcessHeap) == 0) {
        return 0;
    }
    CombineOrClearAllMaterialFlags(mModel.mModelResource, 1, 0x80);
    CombineOrClearAllMaterialFlags(mModel.mModelResource, 1, 0x400);
    SetRenderObjectCallback(WriteNodeTranslation);
    SetCallbackUser(this);
    // G10_1 places four spin platforms halfway between tile columns.
    // Offset the actor before binding the rider surface and rendering it.
    if ((mCreationParam & 1) && newer::layout119()) mPos.x += 0x8000;
    mPos.y -= 0xc000;
    mScale.x = 0x1000;
    mScale.y = 0x1000;
    mScale.z = 0x1000;
    mNodeTranslation.x = 0;
    mNodeTranslation.y = 0;
    mNodeTranslation.z = 0;
    mBoundsScale.x = mScale.x;
    mBoundsScale.y = mScale.y;
    mBoundsScale.z = mScale.z;
    mBoundsRecord.mLeft = -0xc000;
    mBoundsRecord.mRight = 0xc000;
    mBoundsRecord.mTop = 0x1d000;
    mBoundsRecord.mBottom = 0xc000;
    mBoundsRecord.mTopContactFunc = RotatingPlatform::RecordSlotAndStartTimer;
    mBoundsRecord.mUndersideContactFunc = NopRotatingPlatformBoundsCallback;
    mBoundsRecord.mSideContactFunc = NULL;
    mBounds.InitFromRecord(this, &mBoundsRecord, 0, 0, &mBoundsScale);
    mBounds.AddToList();
    u8 flagNumber = gCreationFlagHandles.mFlagHandleBytes[0];
    if (flagNumber != 0) {
        if ((gFlags & ((u64) 1 << (flagNumber - 1))) == 0) {
            mVisible = 0;
            mBounds.RemoveFromList();
        } else {
            mBounds.AddToList();
            mVisible = 1;
        }
    }
    mRotation.mAngleX = 0;
    mRotation.mAngleY = 0;
    mRotation.mAngleZ = 0;
    for (s32 all = 0; all < PLAYER_SLOTS; all++) mRecordedSlots[all] = -1;
    for (s32 all = 0; all < PLAYER_SLOTS; all++) mSlotTimers[all] = 0;
    mAnglePerCall = 0;
    mAngleToTargetPending = 0;
    mNodeOffsetY = 0;
    mChainCount = 1;
    mPendingReactions = 1;
    mAnglePerCallRamp = 0;
    mRotationOffset.mX = 0;
    mRotationOffset.mY = ANGLE_HALF_TURN;
    mDrawOffset.mX = 0;
    mDrawOffset.mY = 0x10000;
    mAlpha = 0xff;
    mUnk_49c = 0;
    SetCurrentFunc(&gRotatingPlatformDefaultFuncEntry);
    return 1;
}

BOOL RotatingPlatform::AdvanceNormalState() {
    BOOL enabled;
    for (s32 slot = 0; slot < PLAYER_SLOTS; slot++) {
        s8 timer = mSlotTimers[slot];
        if (timer != 0) {
            mSlotTimers[slot] = timer - 1;
        }
    }
    enabled = 1;
    if (mFirstFlagHandle != 0) {
        if ((gFlags & ((u64) enabled << (mFirstFlagHandle - 1))) == 0) {
            mVisible = 0;
            enabled = 0;
            mBounds.RemoveFromList();
        } else {
            mBounds.AddToList();
            mVisible = enabled;
        }
    }
    if (enabled != 0) {
        AdvanceCurrentFuncOrDefault();
        mBounds.RefreshBounds();
    }
    for (s32 all = 0; all < PLAYER_SLOTS; all++) mRecordedSlots[all] = -1;
    this->RequestEndIfOutOfBounds(0);
    return TRUE;
}

s32 RotatingPlatform::Release() {
    mBounds.RemoveFromList();
    return 1;
}
