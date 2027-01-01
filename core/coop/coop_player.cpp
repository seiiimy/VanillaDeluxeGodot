// The players of the campaign: coming back after a loss, going through pipes together, touching each other.
#include "coop.h"
#include "visit.h"
#include "../deluxe/deluxe.h"
#include "platform.h"
#include "types.h"
#include "ov010/slot_player_pch.h"
#include "main/slot_players.h"
#include "main/slot_input.h"
#include "ov010/slot_player.h"
#include "main/text_reader_and_canvas.h"
#include "main/sub_oam_entries.h"
#include "types.h"
#include "ov010/shoot_flight_launch_args.h"
#include "ov010/slot_player_value_tables.h"
#include "ov011/slot_player_facing_power_acceleration.h"
#include "autoload_3/sound_request_state_and_build_time_text.h"
#include "autoload_3/course_tables_rect_entries.h"
#include "autoload_3/slot_and_material_texture_state.h"
#include "main/screen_transition.h"
#include "main/file_slot_loading.h"
#include "main/view_bounds_checks.h"
#include "main/kind_overlays.h"
#include "main/display_and_geometry_init.h"
#include "main/sound_ids.h"
#include "main/sound_requests.h"
#include "main/rect_records.h"
#include "main/course_entries.h"
#include "main/screen_transition_process.h"
#include "main/emitter_managers.h"
#include "main/textured_strip.h"
#include "particle_system.h"
#include "ov000/course_scene.h"
#include "ov000/tile_map_view_ov000.h"
#include "ov000/collider.h"
#include "ov000/world_object.h"
#include "ov000/tile_contact.h"
#include "ov000/tile_contact_tile_pairs.h"
#include "ov000/tile_contact_find.h"
#include "ov000/sub_screen_panel.h"
#include "main/frame_counter.h"
#include "ov010/content_object.h"
#include "ov010/content_block.h"
#include "ov010/content_object_value_tables.h"
#include "ov000/reactive_object.h"
#include "main/model_render.h"
#include "animation_lookup.h"
#include "render_object_resources_5.h"
#include "main/plane_vector.h"
#include "autoload_2/object_lists.h"
#include "autoload_2/approach_target_values.h"
#include "autoload_2/process_create_delete.h"
#include "autoload_2/process_kinds.h"
#include "itcm/irq_wake.h"
#include "main/file_slot.h"
#include "main/line_attachment.h"
#include "parent_start_and_heap_forwarding.h"
#include "itcm/tile_contact_itcm.h"
#include "ov010/scrolling_quad_grid.h"
#include "ov010/coin.h"
#include "ov010/cross_watcher.h"
#include "ov010/slot_zoom.h"
#include "ov010/transient.h"
#include "ov010/projectile.h"
#include "ov010/model_projectile.h"
#include "ov010/carrying_segment_chain.h"
#include "ov010/slot_shakes.h"
#include "ov010/segment_chain.h"
#include "ov010/rotated_strip.h"
#include "ov010/load_idokan_nsbtx_wrapper.h"
#include "ov010/common.h"
#include "ov010/round_banner.h"
#include "ov010/path_progress_tracker.h"
#include "ov000/common.h"
#include "ov000/camera_process.h"
#include "ov011/slot_player_state.h"
#include "main/line_rider.h"
#include "main/second_startup_screen.h"
#include "ov011/common.h"
#include "main/input_repeat.h"
#include "autoload_3/scratch_matrix.h"
#include "ov010/growing_part_quad_bar.h"
#include "ov011/character_model.h"
#include "ov011/cap_model.h"
#include "ov012/s_flag.h"
#include "ov012/tile_follower_platform.h"
#include "ov012/yajirusi.h"
#include "ov054/common.h"
#include "ov054/tobira.h"
#include "registers.h"
#include "matrix_4x3_basic_2.h"
#include "heap_block_free_and_resize.h"
#include "fixed_vector_math_3.h"
#include "animation_object_calc.h"

enum {
    PIXEL = 0x1000,
    RETURN_MIN = 60,         // steps until the player may let go
    RETURN_MAX = 300,        // then he falls by himself
    RETURN_SAFE = 120,       // invulnerable steps after it
    AWAY_LIMIT = 90,         // steps outside the shared picture
    BESIDE = 52 * PIXEL,     // so far beside the DS picture one is still seen in a wide one (342 dots), or nearly
    STAND_LIMIT = 300,       // steps the level may stand still while somebody walks around in it
    EDGE_LIMIT = 90,         // steps the edge of the picture holds one back for somebody who does nothing
    HELD_LIMIT = 1800,       // steps held still while the level runs: whatever held him is gone
    DROP_KEYS = 0xc03,       // A B X Y
    BUBBLE_KEYS = 0x300,     // L and R together. Not Select: on controllers it opens the menu
    GRAB_REACH = 22 * PIXEL, // distance between the two when one picks up the other
    GRAB_LEVEL = 10 * PIXEL, // and how much higher or lower the other may stand
    GRAB_KEY = 8,            // steps a press of the run button counts
    GRAB_PAUSE = 30,         // steps before the same player can be picked up again
    THROW_X = 0x3000,
    THROW_Y = -0x3000,       // forwards and down: he slides along the ground like a shell and knocks out what he hits
    THROW_MOST = 0x3333,
    LIFT = 11,               // steps until he is over the head
    THROW_SHOWN = 40,
};

static struct {
    s32 held;
    s32 frames;
    s32 away;
    s32 grab_key;    // steps left of a press of the run button
    s32 no_grab;     // steps in which nobody can pick him up
    s32 lift;        // carrier: steps since he took hold
    s32 letting;     // carrier: steps since the throw began, 0 = none
    s32 from_x;      // where the other one stood
    s32 was_x, was_y;  // carrier: where he was a step ago
    s32 soft, touched;  // he has just appeared: goes through the others until they are apart. In contact with somebody, steps
    s32 wish;        // in the bubble: steps since he or a friend wanted him out of it
    s32 squash;      // steps since somebody jumped on his head, 0 = nobody
} sState[COOP_MAX_PLAYERS];
enum { SQUASH_STEPS = 15 };

// A new game: nothing of the one before. Online the others may not have played it.
extern "C" void coop_goal_reset(void);
extern "C" void coop_player_reset(void) {
    coop_goal_reset();
    coop_trip_reset();
    for (s32 i = 0; i < COOP_MAX_PLAYERS; i++) sState[i] = {};
}

static SlotPlayer *partner_of(s32 slot) {
    SlotPlayer *first = visit_on ? GetObjectBySlot(visit_first()) : NULL;  // guests come to the host
    if (first != NULL && visit_first() != slot && coop_player_plays(first)) return first;
    for (s32 i = 0; i < coop_players; i++)
        if (i != slot && !visit_rival(i) && GetObjectBySlot(i) != NULL && coop_player_plays(GetObjectBySlot(i))) return GetObjectBySlot(i);
    return NULL;
}

// Is there room for him? The tiles at the feet, the middle and the head.
static BOOL is_free(SlotPlayer *p) {
    static const s32 kHeights[] = {2 * PIXEL, 12 * PIXEL, 24 * PIXEL};
    for (u32 i = 0; i < 3; i++)
        if (GetTileValueAtFixedPos(p->mPos.x, p->mPos.y + kHeights[i]) != 0) return FALSE;
    return TRUE;
}

// The boss's key was touched: the scene with it begins when this player next stands on the ground. Starting anew must not
// forget that, nobody else can take the key any more and the level would never end.
static void start_anew(SlotPlayer *p) {
    const u32 key = p->mStatusFlags & PLAYER_FLAG_START_BOSS_KEY_GET;
    p->ResetState();
    p->mStatusFlags |= key;
}

// A friend touches the bubble: it bursts, as in the newer games
static BOOL is_touched(SlotPlayer *p) {
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (i == p->mOwnerSlot || q == NULL || visit_rival(i) || !coop_player_plays(q) || q->mActionsBlocked) continue;
        const s32 dx = q->mPos.x - p->mPos.x, dy = p->mPos.y - q->mPos.y;
        if (dx > -25 * PIXEL && dx < 25 * PIXEL && dy > -22 * PIXEL && dy < (q->mPower == 0 ? 22 : 34) * PIXEL) return TRUE;
    }
    return FALSE;
}

// The scene of a boss holds the friend, and the bubble waited for him: whoever had been behind the wall of the fight hung in the air until the scene was over
// (two reports of 1 Jan 2027). He is set down at once, on firm ground inside the wall.
static BOOL in_scene(SlotPlayer *p);
static BOOL set_down_x(SlotPlayer *p, SlotPlayer *partner, s32 *x) {
    if ((gCourseGateFlags & 1) == 0 || !in_scene(partner)) return FALSE;
    const s32 wall = gTileMapView->mScrollLimits[p->mOwnerSlot].mLeftLimit;
    static const s32 kBeside[2] = {20 * PIXEL, -20 * PIXEL};
    *x = partner->mPos.x;
    for (u32 i = 0; i < 2; i++) {
        const s32 there = partner->mPos.x + kBeside[i];
        if ((wall == 0 || there >= wall + 20 * PIXEL) && GetTileValueAtFixedPos(there, partner->mPos.y + 8 * PIXEL) == 0 && GetTileValueAtFixedPos(there, partner->mPos.y - 8 * PIXEL) != 0) {
            *x = there;
            break;
        }
    }
    return TRUE;
}

// A lost player floats in a bubble beside the one who still plays and comes back with a jump button, or when a friend touches him. It does not burst by itself
// any more (wish of 1 Jan 2027). Only guests of an open game fall out of it after a while.
BOOL SlotPlayer::AdvanceCoopReturn(s32 unused) {
    s32 slot = mOwnerSlot;
    SlotPlayer *partner = partner_of(slot);
    switch (mActionFuncStep) {
        case -1:
            mActionFlags &= ~PLAYER_FLAG_HIDDEN;
            break;
        case 0: {
            BOOL lost = IsDeathStarted(slot);
            mActionFuncStep++;
            UnlinkObjectIfLinked();
            mLifeRemoved = 0;
            gDeathStartedForScroll[slot] = 0;
            s32 argument = 0;
            SetCurrentFunc(0, 0);
            SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &argument);
            if (lost) {
                mPower = 0;
                mPrevPower = mPower;
                mRequestedPower = mPower;
                mCharacterModel.MoveAnimationObjects(mModelIndex, gPowerTable[mRequestedPower].mModelIndex);
                StartTexturePatternAnimation(0);
            }
            start_anew(this);
            BlockActions();
            gIsSoundRequestSkippedForSlot[slot] = 0;
            mPos.x = partner ? partner->mPos.x : mPos.x;
            mPos.y = -gViewTop[slot] + 32 * PIXEL;
            mPos.z = 0x100000;
            sState[slot].frames = 0;
            sState[slot].wish = 0;
            StartAnm(PLAYER_ANIMATION_JUMPED, 1, 0, 0x1000, 0);
            break;
        }
        default: {
            s32 frame = ++sState[slot].frames;
            AdvanceAnimation();
            if (partner == NULL) break;  // the last one is gone, too: the level ends
            mContainingRectId = partner->mContainingRectId;
            Vector goal = partner->mPos;
            // Where the partner stands in a corner there may be no room behind him: then the other side, and at last his own place
            s32 &wish = sState[slot].wish;
            if (wish > 0) wish++;
            else if (frame >= RETURN_MIN && ((visit_on && frame >= RETURN_MAX) || (gParticipantInputBits[slot].mPressedBits & DROP_KEYS) != 0 || is_touched(this))) wish = 1;
            const s32 turn = wish <= 30 ? 0 : (wish - 30) / 60 % 3 + 1;
            goal.x += turn == 3 ? 0 : (partner->mFacing != 0) == (turn != 1) ? 20 * PIXEL : -20 * PIXEL;
            const BOOL scene = set_down_x(this, partner, &goal.x);
            goal.y += (turn == 3 ? 0 : 48 * PIXEL) + FX_SinIdx((u16) (frame * 0x300)) * (turn == 3 ? 0 : 4);
            ApproachTargetValueByFraction(&mPos.x, goal.x, 0x180, 0x5000, 0x100);
            ApproachTargetValueByFraction(&mPos.y, goal.y, 0x180, 0x5000, 0x100);
            mFacing = partner->mFacing;
            mRotation.mAngleY = ComputeFacingAngle(mFacing);
            if (frame & 4) mActionFlags |= PLAYER_FLAG_HIDDEN;
            else mActionFlags &= ~PLAYER_FLAG_HIDDEN;
            const s32 away = mPos.x - goal.x;
            if (scene && wish == 0 && away < 2 * PIXEL && away > -2 * PIXEL) wish = 1;
            if (wish == 0 || !is_free(this) || (partner->mActionsBlocked && !scene)) break;
            mActionFlags &= ~PLAYER_FLAG_HIDDEN;
            start_anew(this);
            mPos.z = 0;
            StartDefaultActionAndFall();
            mInvulnerableTimer = RETURN_SAFE;
            break;
        }
    }
    return TRUE;
}

// ---------------------------------------------------------------- picking each other up
// The original can lift and throw another player with its rules for shells (TryCarryObject, group 1), but nothing in it
// moves the carried one. That half is here.
static SlotPlayer *carrier_of(SlotPlayer *p) {
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (q != NULL && q != p && q->mLinkedObject == (ColliderObject *) p) return q;
    }
    return NULL;
}

// The way of the hands when a player is lifted in the later games: down to the ground, up, a little too far, and still. In 1/256
// of the height at which they stay. The held one stands on them.
static BOOL is_ducking(SlotPlayer *p) { return p->mAnimationIndex == PLAYER_ANIMATION_STOOP || p->mAnimationIndex == PLAYER_ANIMATION_SQUAT_START; }

static void hold_above(SlotPlayer *p, SlotPlayer *carrier) {
    static const s16 kHands[LIFT + 1] = {0, 0, 10, 68, 128, 192, 232, 256, 263, 261, 258, 256};
    auto &s = sState[carrier->mOwnerSlot];
    const s32 step = s.lift < LIFT ? s.lift : LIFT;
    s32 top = carrier->mPower == 0 ? 20 * PIXEL : 32 * PIXEL;  // small and big: on the hands, just over the cap
    if (is_ducking(carrier)) top = top * 5 / 8;
    s32 x = carrier->mPos.x;
    if (step < 4) x += (s.from_x - x) / 4 * (4 - step);
    p->mPos.x = x;
    p->mPos.y = carrier->mPos.y + top / 256 * kHands[step];
    p->mPos.z = carrier->mPos.z;  // the same depth, as in the later games
    p->mFacing = carrier->mFacing;
    p->mContainingRectId = carrier->mContainingRectId;
    p->mVelocity.x = 0;
    p->mVelocity.y = 0;
    p->mMoveSpeed = 0;
    p->mTargetSpeed = 0;
}

// Out of the hands to a place with room: where he is, else where the carrier stands, which is free for sure.
static void leave_hands(SlotPlayer *p, SlotPlayer *carrier) {
    if (carrier != NULL && !is_free(p)) {
        p->mPos.x = carrier->mPos.x;
        p->mPos.y = carrier->mPos.y;
    }
    const s32 z = carrier != NULL ? carrier->mPos.z : 0;
    p->mActionFlags &= ~PLAYER_FLAG_HIDDEN;
    start_anew(p);
    p->StartDefaultActionAndFall();
    p->mPos.z = z;
    sState[p->mOwnerSlot].no_grab = GRAB_PAUSE;
}

// Coins, Star Coins and what comes out of blocks are there for the one on the hands, too (two wishes of 1 Jan 2027). Nothing else touches him. A mushroom
// counts when he stands on his own feet again
enum { THINGS_TO_TAKE = 6 };                      // ColliderParams.mCategory of all of them, enemies have others
static u16 sTouches[COOP_MAX_PLAYERS];            // what he touches otherwise
static void takes_things(SlotPlayer *p, BOOL on) {
    u16 &mask = p->mCollider.mParams.mCategoryMask;
    const u16 only = 1 << THINGS_TO_TAKE;
    if (on && mask != only) sTouches[p->mOwnerSlot] = mask, mask = only;
    else if (!on && mask == only) mask = sTouches[p->mOwnerSlot];
}
static void takes_coins(SlotPlayer *p) {
    const s32 high = p->mPower == 0 ? 20 : 30;
    for (s32 y = 4; y <= high; y += 8)
        for (s32 x = -5; x <= 5; x += 10) {
            s32 at = p->mPos.x + x * PIXEL;
            if ((u8) (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP) != 0) at &= gWrapMask;
            const s32 up = p->mPos.y + y * PIXEL;
            const u16 column = (u16) (at >> 12), row = (u16) (-up >> 12);
            if (up >= 0) continue;
            const s32 value = GetTileValueAtFixedPos(at, up);
            if ((value & TILE_VALUE_COIN) == 0) continue;
            Vector middle((column & 0xfff0) * PIXEL + 8 * PIXEL, -(row & 0xfff0) * PIXEL - 8 * PIXEL, 0);
            p->mMainTileContact.CollectCoinTile(column, row, value, &middle);
        }
}

BOOL SlotPlayer::AdvanceCoopCarried(s32 unused) {
    s32 slot = mOwnerSlot;
    SlotPlayer *carrier = carrier_of(this);
    if (mActionFuncStep == -1) {  // anything else takes over: a pipe, a loss, the goal
        if (carrier != NULL) TryUnlinkObject(carrier, (ColliderObject *) this);
        mStatusFlags &= ~PLAYER_FLAG_NO_SLOT_CONTACT;
        mCollider.mDisabledBits &= ~COLLIDER_DISABLED_ACTIONS_BLOCKED;
        takes_things(this, FALSE);
        return TRUE;
    }
    if (mActionFuncStep == 0) {
        mActionFuncStep++;
        UnlinkObjectIfLinked();
        s32 argument = 0;
        SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &argument);
        UnblockActions();  // the level's clock goes on
        takes_things(this, TRUE);
        mStatusFlags |= PLAYER_FLAG_NO_SLOT_CONTACT;
        StartAnm(PLAYER_ANIMATION_WAIT, 1, 0, 0x1000, 0);  // he stands on the hands
        sState[slot].frames = 0;
    }
    if (carrier == NULL) {  // let go, see coop_after_player for the throw
        leave_hands(this, NULL);
        return TRUE;
    }
    sState[slot].frames++;
    mSecondInvulnerableTimer = 2;  // what hits the pair hits the carrier
    hold_above(this, carrier);
    mRotation.mAngleY = ComputeFacingAngle(mFacing);
    takes_coins(this);
    RefreshCollidersByAnimation(0);
    RefreshDepthFiltersAndAddCollider();
    // He has his hands free: fire and ice fly from up there, too, with the throw of AdvanceAddProjectile (wish of Jay, 31 Dec)
    if (mAnimationIndex == PLAYER_ANIMATION_FIRE_AT && !is_ducking(carrier)) {
        if (DoesAnimationReachFrame(4) != 0) {
            const Vec3 &hand = mCharacterModel.mNodeMatrices[1].mRows[3];
            Vector from(hand.x, hand.y - 4 * PIXEL, hand.z);
            if ((u8) (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP) != 0) from.x &= gWrapMask;
            if (!deluxe_throw_sound(mOwnerSlot)) StartSoundStacked(0x168, &mPos);
            AddSlotProjectile(BALL_KIND_OF_SLOT(mOwnerSlot), &from, mFacing);
        }
        if (IsAnimationAtEnd() != 0) StartAnm(PLAYER_ANIMATION_WAIT, 1, 0, 0x1000, 0);
    } else if (mPower == SLOT_PLAYER_STATE_POWER_PROJECTILE && deluxe_throws(mOwnerSlot) && sState[slot].frames > LIFT && !is_ducking(carrier) &&
               gProjectileCounts[BALL_KIND_OF_SLOT(mOwnerSlot)] < 2 && IsProjectileKeyPressed() != 0) {
        StartAnm(PLAYER_ANIMATION_FIRE_AT, 0, 0, 0x1000, 0);
    } else if (is_ducking(carrier) != (mAnimationIndex == PLAYER_ANIMATION_STOOP))
        StartAnm(is_ducking(carrier) ? PLAYER_ANIMATION_STOOP : PLAYER_ANIMATION_WAIT, 1, 0, 0x1000, 0);
    AdvanceAnimation();
    BOOL jump = IsJumpKeyPressed();
    if (!coop_player_plays(carrier) || carrier->mActionsBlocked || (gCourseEndFlags & COURSE_END_SLOT_BITS) != 0 ||
        (jump && sState[slot].frames > LIFT)) {
        TryUnlinkObject(carrier, (ColliderObject *) this);
        leave_hands(this, carrier);
        if (jump) StartJumpAfterContact(NULL);  // he wriggles free
    }
    return TRUE;
}

static BOOL can_carry(SlotPlayer *p) {
    return coop_player_plays(p) && !p->mActionsBlocked && p->mLinkedObject == NULL && p->mActionFunc == &SlotPlayer::AdvanceDefaultAction &&
           (p->mActionFlags & PLAYER_FLAG_CARRYING) == 0 && (p->mStatusFlags & PLAYER_FLAG_START_BOSS_KEY_GET) == 0 && (p->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED) != 0 &&
           (p->mContactFlags & SLOT_PLAYER_CONTACT_CENTER_UNDER_SURFACE) == 0 && p->mPower == p->mRequestedPower && p->mPowerChangeState == 0;  // on the hands a change would never end
}

static void try_grab(SlotPlayer *p) {
    s32 slot = p->mOwnerSlot;
    if (sState[slot].grab_key == 0 || !can_carry(p)) return;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (i == slot || q == NULL || !can_carry(q) || sState[i].no_grab != 0) continue;
        if (q->mPower == SLOT_PLAYER_STATE_POWER_GIANT || q->mInvulnerableTimer != 0) continue;
        s32 dx = q->mPos.x - p->mPos.x, dy = q->mPos.y - p->mPos.y;
        if (dx < -GRAB_REACH || dx > GRAB_REACH || dy < -GRAB_LEVEL || dy > GRAB_LEVEL) continue;
        s32 side = p->mFacing ? -dx : dx;  // facing 0 = right
        if (side < -4 * PIXEL) continue;
        const s32 speed = p->mMoveSpeed;
        p->mMoveSpeed = 0;  // he stops to lift
        if (!p->TryCarryObject((ColliderObject *) q)) {
            p->mMoveSpeed = speed;
            continue;
        }
        p->mTargetSpeed = 0;
        p->mVelocity.x = 0;
        sState[slot].grab_key = 0;
        sState[slot].lift = 0;
        sState[slot].letting = 0;
        sState[slot].from_x = q->mPos.x;
        q->SetActionFunc(&SlotPlayer::AdvanceCoopCarried, 0);
        StartSoundIdStacked(SE_PLY_QUAT, &p->mPos);  // he bends down. The throw has its voice in AdvanceCarryThrow
        return;
    }
}

// The carrier has let go this step: thrown forwards, or put down when he ducks or stands still with Down held.
static void let_go(SlotPlayer *p, SlotPlayer *carrier) {
    BOOL gentle = (gParticipantInputBits[carrier->mOwnerSlot].mDownBits & 0x80) != 0;
    s32 slot = p->mOwnerSlot, dir = carrier->mFacing ? -1 : 1;
    leave_hands(p, carrier);
    p->mFacing = carrier->mFacing;
    if (gentle) {
        Vector before = p->mPos;
        p->mPos.x += dir * 14 * PIXEL;
        p->mPos.y = carrier->mPos.y + 4 * PIXEL;
        if (!is_free(p)) p->mPos = before;
        return;
    }
    s32 speed = THROW_X;
    if (carrier->mMoveSpeed * dir > 0) speed += carrier->mMoveSpeed * dir * 7 / 20;
    if (speed > THROW_MOST) speed = THROW_MOST;
    p->SetCurrentFunc(&SlotPlayer::AdvanceSlip, 0);
    p->mMoveSpeed = dir * speed;
    p->mVelocity.x = p->mMoveSpeed;
    p->mVelocity.y = THROW_Y;
    StartSoundId(SE_EMY_KAME_KERU, &p->mPos);  // he flies off like a kicked shell
}

// The two are as high as they look: the head of the one above went through blocks and walls (report of 1 Jan 2027). What a ceiling is: TileContact::ProbeUndersideTile
static BOOL is_ceiling(s32 x, s32 y) {
    if (y >= 0) return FALSE;
    if ((u8) (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP) != 0) x &= gWrapMask;
    if (gTilePages[gTileMapView->GetTilePageIndex((u16) (x >> 12), (u16) (-y >> 12))] == NULL) return FALSE;
    const s32 value = GetTileValueAtFixedPos(x, y);
    if ((value & (TILE_VALUE_COIN | 0x20000000)) != 0 || (value & 0x48990000) == 0) return FALSE;
    return (value & 0x8000000) == 0 || (value & 0xf & (1 << ((x >> 15 & 1) + ((-y >> 15 & 1) << 1)))) != 0;
}
static BOOL bumps(SlotPlayer *p, SlotPlayer *q, s32 x, s32 y) {
    const s32 feet = y + (p->mPower == 0 ? 20 : 32) * PIXEL, high = (q->mPower == 0 ? 16 : 26) * PIXEL;
    for (s32 up = 2 * PIXEL; up <= high; up += high / 2 - PIXEL)
        if (is_ceiling(x - 5 * PIXEL, feet + up) || is_ceiling(x + 5 * PIXEL, feet + up)) return TRUE;
    return FALSE;
}
static void carry_bumps(SlotPlayer *p, SlotPlayer *q) {
    auto &s = sState[p->mOwnerSlot];
    const s32 x = p->mPos.x, y = p->mPos.y;
    const BOOL far = x - s.was_x > 12 * PIXEL || s.was_x - x > 12 * PIXEL || y - s.was_y > 12 * PIXEL || s.was_y - y > 12 * PIXEL;      // he has just begun, or came through a door
    if (s.lift >= LIFT && !far && !p->mActionsBlocked && !is_ducking(p) && bumps(p, q, x, y) && !bumps(p, q, s.was_x, s.was_y)) {
        const BOOL beside = !bumps(p, q, s.was_x, y), below = !bumps(p, q, x, s.was_y);
        if (beside || !below) p->mPos.x = s.was_x, p->mMoveSpeed = 0, p->mVelocity.x = 0;      // a wall
        if (!beside && y > s.was_y) {                                                          // a ceiling
            p->mPos.y = s.was_y;
            if (p->mVelocity.y > 0) p->mVelocity.y = 0;
        }
    }
    s.was_x = p->mPos.x, s.was_y = p->mPos.y;
}

static void carry_after_player(SlotPlayer *p) {
    s32 slot = p->mOwnerSlot;
    if (coop_rules.no_carry) return;
    if (sState[slot].no_grab > 0) sState[slot].no_grab--;
    if (sState[slot].grab_key > 0) sState[slot].grab_key--;
    if ((gSlotPressedBits[slot] & gSlotActionMasks[slot].mRunMask) != 0) sState[slot].grab_key = GRAB_KEY;
    const BOOL holds = p->mLinkedObject != NULL && p->mLinkedObject->mGroup == 1;
    if (holds && sState[slot].lift < 0x10000) sState[slot].lift++;
    if (holds && sState[slot].letting == 0 && p->mAnimationIndex == PLAYER_ANIMATION_CARRY_THROW) sState[slot].letting = 1;
    else if (sState[slot].letting != 0 && ++sState[slot].letting > THROW_SHOWN) sState[slot].letting = 0;
    // Held by this one: moves with him in the same step. Let go in this step: starts to fly.
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (i == slot || q == NULL || q->mActionFunc != &SlotPlayer::AdvanceCoopCarried) continue;
        if (q == (SlotPlayer *) p->mLinkedObject) carry_bumps(p, q), hold_above(q, p);
        else if (carrier_of(q) == NULL) let_go(q, p);
    }
    if (p->mActionFunc != &SlotPlayer::AdvanceCoopCarried) try_grab(p);
}

extern "C" {

int coop_player_plays(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    return p != NULL && !IsDeathStarted(p->mOwnerSlot) && !p->mLifeRemoved && p->mActionFunc != &SlotPlayer::AdvanceCoopReturn && p->mActionFunc != &SlotPlayer::AdvanceVisitAway;
}

int coop_player_carried(void *player) { return ((SlotPlayer *) player)->mActionFunc == &SlotPlayer::AdvanceCoopCarried; }

static BOOL in_scene(SlotPlayer *p) {
    return p->mActionFunc == &SlotPlayer::AdvanceGoalJumpFacingZero || p->mActionFunc == &SlotPlayer::AdvanceGoalJumpThenSurprise ||
           p->mActionFunc == &SlotPlayer::AdvanceGoalJumpFacingAim;
}

void *coop_scene_player(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    if (!coop_campaign() || p == NULL) return player;
    for (s32 i = 0; i < coop_players; i++)
        if (GetObjectBySlot(i) != NULL && coop_player_plays(GetObjectBySlot(i)) && in_scene(GetObjectBySlot(i))) return GetObjectBySlot(i);
    if (coop_player_plays(p)) return p;
    SlotPlayer *other = partner_of(p->mOwnerSlot);
    return other != NULL ? other : p;
}

void *coop_near_player(void) { return GetObjectBySlot(coop_campaign() ? gCurrentSlot : 0); }

int coop_gets_prize(int slot, void *finder) {
    if (!coop_campaign()) return slot == 0;
    const SlotPlayer *first = (SlotPlayer *) finder;
    SlotPlayer *p = slot < coop_players ? GetObjectBySlot(slot) : NULL;
    if (p == NULL || first == NULL) return 0;
    if (slot == first->mOwnerSlot) return 1;
    return coop_player_plays(p) && p->mContainingRectId == first->mContainingRectId && (!visit_on || visit_joins(slot) == visit_joins(first->mOwnerSlot));
}

// A boss appears: the original stops its only player. With several it was the nearest one, and the others ran on: at Bowser in World 1 one of them was at
// the switch before he had landed, and the bridge fell under the one who waited (report of 30 Dec). Now everybody in the room waits in the same way.
// Who is in the air comes straight down, so that the boss does not land on him. Over the lava he finishes his jump first.
static void waits_for_boss(SlotPlayer *p) {
    if ((gCourseGateFlags & 1) == 0 || in_scene(p) || !coop_player_plays(p)) return;
    SlotPlayer *first = NULL;
    for (s32 i = 0; i < coop_players && first == NULL; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (q != NULL && coop_player_plays(q) && in_scene(q) && (coop_rules.camera == COOP_CAMERA_SHARED || q->mContainingRectId == p->mContainingRectId)) first = q;
    }
    if (first == NULL) return;
    // The place of the fight gets a wall on its left side now. Who stands there or behind it would be shut out: he comes in his bubble
    if (!p->mActionsBlocked && !coop_player_carried(p) && gTileMapView->mScrollLimits[p->mOwnerSlot].mLeftLimit != 0 && p->mPos.x < gTileMapView->mScrollLimits[p->mOwnerSlot].mLeftLimit + 16 * PIXEL) {
        p->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
        return;
    }
    p->mActionFlags |= PLAYER_FLAG_INPUT_CLEARED;  // for his next turn
    BOOL floor = FALSE;
    const auto answer = gTileMapView->mTileFlags;  // the game remembers the last tile it was asked for
    for (s32 y = p->mPos.y; y > first->mPos.y - 3 * 16 * PIXEL && !floor; y -= 8 * PIXEL) floor = GetTileValueAtFixedPos(p->mPos.x, y) != 0;
    gTileMapView->mTileFlags = answer;
    if (floor) p->mMoveSpeed = 0, p->mVelocity.x = 0;
    if (p->mActionsBlocked || coop_player_carried(p) || (p->mMainTileContact.mContactFlags & TILE_CONTACT_TOP_MASK) == 0) return;
    s32 funcArgument = 1;
    p->mMoveSpeed = 0;
    p->SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &funcArgument);
    p->SetActionFunc(first->mActionFunc, 0);
}

// The Toad of a house shows what there is: everybody looks on, not only the first one. StartDefaultActionWithGroundMove lets all of them go again
void coop_all_look_on(void) {
    SlotPlayer *first = GetObjectBySlot(0);
    if (!coop_campaign() || coop_rules.alone) return;
    for (s32 i = 0; i < coop_players && first != NULL; i++) if (GetObjectBySlot(i) != NULL && in_scene(GetObjectBySlot(i))) first = GetObjectBySlot(i);
    for (s32 i = 0; i < coop_players && first != NULL && in_scene(first); i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (q == NULL || q == first || !coop_player_plays(q) || in_scene(q)) continue;
        s32 funcArgument = 1;
        q->UnlinkObjectIfLinked();
        q->mMoveSpeed = 0;
        q->SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &funcArgument);
        q->SetActionFunc(first->mActionFunc, 0);
    }
}

// The tank of World 6 has no such scene, it only takes the buttons away
void coop_nobody_moves(void *first) {
    ((SlotPlayer *) first)->mActionFlags |= PLAYER_FLAG_INPUT_CLEARED;
    for (s32 i = 0; i < coop_players && coop_campaign(); i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (q != NULL && q->mContainingRectId == ((SlotPlayer *) first)->mContainingRectId) q->mActionFlags |= PLAYER_FLAG_INPUT_CLEARED;
    }
}

// The boss is so big that the one who sees it is startled: the others, too. The game asks for it once
void coop_all_startled(void *player) {
    for (s32 i = 0; i < coop_players && coop_campaign(); i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (q != NULL && q != player && coop_player_plays(q) && q->mActionFunc == &SlotPlayer::AdvanceGoalJumpThenSurprise && q->mActionFuncStep > SLOT_PLAYER_GOAL_JUMP_STEP_JUMP)
            q->StartAnm(PLAYER_ANIMATION_BT_SURPRISE, 1, 0, 0x1000, 0);
    }
}

int coop_scene_over(void *player) {
    if (!coop_campaign()) return 0;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p == NULL || !coop_player_plays(p) || (p != player && !in_scene(p))) continue;
        s32 funcArgument = 1;
        p->SetCurrentFunc(0, 0);
        p->SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &funcArgument);
        p->SetActionFunc(&SlotPlayer::AdvanceDefaultAction, 0);
    }
    return 1;
}

// Things that swallow or hold a player keep him still until they are done with him. With two players the other one can take
// them away before that.
void coop_let_out(int slot) {
    SlotPlayer *p = GetObjectBySlot(slot);
    if (!coop_campaign() || p == NULL || !coop_player_plays(p) || !p->mActionsBlocked) return;
    p->mActionFlags &= ~PLAYER_FLAG_HIDDEN;
    start_anew(p);
    p->StartDefaultActionAndFall();
    p->mInvulnerableTimer = RETURN_SAFE;
}

int coop_arms_up(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    if (!coop_campaign() || p->mLinkedObject == NULL || p->mLinkedObject->mGroup != 1) return 0;
    return sState[p->mOwnerSlot].lift >= 4 && p->mAnimationIndex != PLAYER_ANIMATION_CARRY_THROW;
}

void *coop_player_object(int slot) { return gCurrentKind == 3 ? GetObjectBySlot(slot) : NULL; }

int coop_carry_list(int32_t *out) {
    if (!coop_campaign() || gCurrentKind != 3) return 0;
    BOOL any = FALSE;
    for (s32 i = 0; i < coop_players; i++, out += COOP_CARRY_NUMBERS) {
        SlotPlayer *p = GetObjectBySlot(i);
        for (s32 k = 0; k < COOP_CARRY_NUMBERS; k++) out[k] = 0;
        out[2] = -1;
        if (p == NULL) continue;
        const auto &s = sState[i];
        const BOOL holds = p->mLinkedObject != NULL && p->mLinkedObject->mGroup == 1;
        out[0] = holds || s.letting != 0 ? 1 : coop_player_carried(p) ? 2 : 0;
        out[1] = s.lift;
        out[2] = s.letting != 0 ? s.letting : -1;
        out[3] = (p->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED) != 0;
        out[4] = p->mMoveSpeed;
        out[5] = is_ducking(p);
        any |= out[0] != 0;
    }
    return any ? coop_players : 0;
}

// Tests: what coop_hash_part looks at
int coop_player_numbers(int slot, int32_t *out) {
    SlotPlayer *p = gCurrentKind == 3 ? GetObjectBySlot(slot) : NULL;
    if (p == NULL) return 0;
    const s32 all[] = {p->mPos.x, p->mPos.y, p->mPos.z, p->mVelocity.x, p->mVelocity.y, p->mVelocity.z, (s32) p->mPower, (s32) p->mCurrentFuncStep, (s32) p->mActionFuncStep,
                       (s32) p->mAnimationIndex, (s32) p->mMotionFlags, (s32) p->mActionFlags, (s32) p->mStatusFlags, (s32) p->mExtraFlags, (s32) p->mContactFlags, (s32) p->mInvulnerableTimer, (s32) p->mActionsBlocked,
                       gViewLeft[slot], gViewTop[slot], gViewWidth[slot], gViewHeight[slot], gZoom[slot], (s32) p->mContainingRectId,
                       gTileMapView->mBottomBound[slot], gBottomBoundOverrides[slot], gSlotTopBounds[slot], gVerticalScrolls[slot].mMainScroll, gTileMapView->mScrollLimits[slot].mTopLimit,
                       gTileMapView->mScrollLimits[slot].mBottomLimit, gSlotViewCenterPos[slot].y, (s32) gTileMapView->mScrollCatchUps[slot].mVerticalState, gSurfaceHeights[slot], p->mSurfacePosY};
    for (u32 i = 0; i < sizeof all / sizeof all[0]; i++) out[i] = all[i];
    return sizeof all / sizeof all[0];
}

// The 3D styles put a bubble around him, so he does not have to blink. Only for the picture: core/platform/sys_wide.cpp takes it back
void coop_show_floating(void *object) {
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p != NULL && p == object && coop_player_returns(p)) p->mIsVisible = 1;
    }
}
int coop_player_returns(void *player) { return ((SlotPlayer *) player)->mActionFunc == &SlotPlayer::AdvanceCoopReturn; }

// The things of a level stand still while somebody changes or goes through a door. Alone that ends with the player's next step,
// or the level ends with him. With others in the level nobody may take the end of it along: coins that do not turn, sparkles
// that stay in the air. Longer than STAND_LIMIT nothing of the game stops a level in which somebody walks around.
static s32 sStands;
static void let_go_on(void) {
    BOOL walks = FALSE;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        walks |= p != NULL && coop_player_plays(p) && !p->mActionsBlocked;
    }
    const BOOL stands = walks && (gExecuteBlockedMask & 0x26) != 0 && gMenuOpen == 0 && gMirrorTransitionState == 0 && (gCourseEndFlags & COURSE_END_SLOT_BITS) == 0;
    sStands = stands ? sStands + 1 : 0;
    if (sStands <= STAND_LIMIT) return;
    sStands = 0;
    gExecuteBlockedMask &= ~0x6e;
    for (s32 i = 0; i < coop_players; i++)
        if (GetObjectBySlot(i) != NULL) GetObjectBySlot(i)->mPaused = 0;
}

// Those who are left of this player, or below him, come to him. FALSE: there is nobody who could, or it is the picture of the one who leads
static BOOL fetch_those_behind(SlotPlayer *p, BOOL beside) {
    BOOL any = FALSE;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (i == p->mOwnerSlot || q == NULL || !visit_joins(i) || !coop_player_plays(q)) continue;
        if ((visit_on && visit_leads(i)) || q->mActionsBlocked || (beside ? q->mPos.x >= p->mPos.x : q->mPos.y >= p->mPos.y)) return FALSE;
        any = TRUE;
    }
    for (s32 i = 0; any && i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (i != p->mOwnerSlot && q != NULL && visit_joins(i) && coop_player_plays(q)) q->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
    }
    return any;
}

// After a player's turn. Shared camera: one who stays outside the picture floats back to the others.
void coop_after_player(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    if (!coop_campaign() || visit_after_player(p)) return;
    carry_after_player(p);
    coop_goal_after_player(p);
    waits_for_boss(p);
    s32 slot = p->mOwnerSlot;
    static s32 sBegan[COOP_MAX_PLAYERS];
    if (gCourseFrames < 4 && sBegan[slot] != gElapsedFrames - gCourseFrames) {  // his first turn in this level
        sBegan[slot] = gElapsedFrames - gCourseFrames;
        coop_stands_beside(p);
    }
    if (slot == 0) let_go_on();
    if (coop_player_plays(p)) coop_voices_start(slot, (s32) gCourseFrames, &p->mPos);
    // Out of a pipe, a door, the start of a level or floating back several can stand in the same place
    if (p->mActionsBlocked || coop_player_returns(p)) sState[slot].soft = 1;
    else if (sState[slot].touched == 0) sState[slot].soft = 0;
    if (sState[slot].touched > 0) sState[slot].touched--;
    if (sState[slot].squash > 0) sState[slot].squash = (sState[slot].squash + 1) % SQUASH_STEPS;
    // Into the bubble with L and R, when he cannot follow (wish of 1 Jan 2027)
    if ((gParticipantInputBits[slot].mPressedBits & BUBBLE_KEYS) != 0 && (gParticipantInputBits[slot].mDownBits & BUBBLE_KEYS) == BUBBLE_KEYS && coop_rules.camera == COOP_CAMERA_SHARED && !coop_rules.alone && coop_player_plays(p) && !p->mActionsBlocked &&
        !coop_player_carried(p) && p->mPower != SLOT_PLAYER_STATE_POWER_GIANT && p->mPower == p->mRequestedPower && coop_others_play(slot) && partner_of(slot) != NULL &&
        !(visit_on && visit_leads(slot)) && (gCourseEndFlags & COURSE_END_SLOT_BITS) == 0 && (gCourseGateFlags & 1) == 0) {
        p->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
        return;
    }
    // He is lost and there was no life left for him: the next 1-Up brings him back
    if (IsDeathStarted(slot) && p->mLifeRemoved && !coop_player_returns(p) && GetSlotLivesRemaining(slot) != 0 && coop_others_play(slot) &&
        (gCourseEndFlags & COURSE_END_SLOT_BITS) == 0) {
        p->UnlinkObjectIfLinked();
        p->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
        return;
    }
    // Nobody may be stuck for ever. No scene of the game, pipe or enemy holds a player this long.
    sState[slot].held = coop_player_plays(p) && p->mActionsBlocked ? sState[slot].held + 1 : 0;
    if (sState[slot].held > HELD_LIMIT) {
        sState[slot].held = 0;
        if ((gCourseEndFlags & COURSE_END_SLOT_BITS) == 0) coop_let_out(slot);
        else if (in_scene(p)) p->mStatusFlags |= PLAYER_FLAG_START_BOSS_KEY_GET;  // the boss is gone and nobody came for him
    }
    // The edge of the picture holds him because somebody else does nothing at the other one: that one is fetched
    if (coop_holds(slot) > EDGE_LIMIT) {
        SlotPlayer *last = NULL;
        const BOOL right = p->mPos.x > gViewLeft[0] + gViewWidth[0] / 2;
        // He is behind and does nothing himself, the picture only drags him along: then he comes, not the one ahead (report of 30 Dec)
        if (!right && p->mMoveSpeed == 0 && (gParticipantInputBits[slot].mDownBits & 0xf0) == 0 && !(visit_on && visit_leads(slot)) && !p->mActionsBlocked) {
            sState[slot].away = 0;
            p->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
            return;
        }
        for (s32 i = 0; i < coop_players; i++) {
            SlotPlayer *q = GetObjectBySlot(i);
            if (i == slot || q == NULL || !visit_joins(i) || !coop_player_plays(q) || q->mActionsBlocked || (last != NULL && (right ? q->mPos.x >= last->mPos.x : q->mPos.x <= last->mPos.x))) continue;
            last = q;
        }
        if (last != NULL && last->mMoveSpeed == 0 && (gParticipantInputBits[last->mOwnerSlot].mDownBits & 0xf0) == 0) last->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
    }
    if (coop_rules.camera != COOP_CAMERA_SHARED || !coop_player_plays(p) || !coop_others_play(slot) || p->mActionsBlocked ||
        (gCourseEndFlags & COURSE_END_SLOT_BITS) != 0) {
        sState[slot].away = 0;
        return;
    }
    s32 x = p->mPos.x - gViewLeft[slot];
    if ((u8) (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP) != 0) x &= gWrapMask;
    s32 y = -p->mPos.y - gViewTop[slot];
    const s32 beside = coop_rules.alone ? 8 * PIXEL : BESIDE;
    BOOL out = x < -beside || x > gViewWidth[slot] + beside || y < -48 * PIXEL || y > gViewHeight[slot] + 24 * PIXEL;
    sState[slot].away = out ? sState[slot].away + 1 : 0;
    if (sState[slot].away < (coop_rules.alone ? AWAY_LIMIT / 2 : AWAY_LIMIT)) return;
    sState[slot].away = 0;
    // As in the newer games the one who is behind comes in his bubble, not the one who ran or climbed ahead (report of 30 Dec)
    if ((x > gViewWidth[slot] + beside || y < -48 * PIXEL) && fetch_those_behind(p, x > gViewWidth[slot] + beside)) return;
    p->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
}

// Below the picture is a loss only at the bottom of the level. Higher up the others have just climbed.
int coop_falls_free(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    s32 slot = p->mOwnerSlot;
    if (!coop_campaign() || coop_rules.camera != COOP_CAMERA_SHARED || !coop_others_play(slot)) return 0;
    if (gViewTop[slot] + gViewHeight[slot] >= gTileMapView->mBottomBound[slot] - 16 * PIXEL) return 0;
    p->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);
    return 1;
}

// Into a pit: seen once more, with the hop of a lost life, before the bubble comes. He was simply gone (wish of 1 Jan 2027). Alone it stays as on the DS
int coop_hops_out(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    const s32 slot = p->mOwnerSlot;
    if (!coop_campaign() || coop_rules.alone || !coop_others_play(slot) || p->mPower == SLOT_PLAYER_STATE_POWER_GIANT) return 0;
    const s32 edge = -(gViewTop[slot] + gViewHeight[slot]) - 8 * PIXEL;
    if (p->mPos.y < edge) p->mPos.y = edge;
    p->UnlinkObjectIfLinked();
    p->SetActionFunc(&SlotPlayer::AdvanceDeath, 0);
    return 1;
}

// The picture belongs to the first place, and what it needs in another part of the level (its borders, colours, the music, the curtain) comes with that
// player when he is put at the entrance. When he has left the game or has no life any more he goes nowhere: the picture stayed at the start of the
// level while the others stood elsewhere, below its lower border, and all of them were lost at once (GitHub #53). So the places that do not go
// themselves are moved here, with the same steps as SlotPlayer::AdvancePlaceAtEntrance and without their players.
static struct { s32 step, mask, first, to; } sTrip;   // to: the player whom somebody watches, -1 = everybody goes to the entrance
enum { TRIP_NONE = 0, TRIP_CLOSES, TRIP_PLACES, TRIP_OPENS };

static s32 sArrives[COOP_MAX_PLAYERS];                      // see arrivals_step
enum { ARRIVES_STEPS = 150 };
static struct { s32 on, x, y; } sWatch[COOP_MAX_PLAYERS];   // where the picture of one without a life is

void coop_trip_reset(void) {
    sTrip = {};
    for (s32 i = 0; i < COOP_MAX_PLAYERS; i++) sWatch[i] = {}, sArrives[i] = 0;
}

// Somebody is on his way out of a pipe, or in the air behind it. It ends when he stands somewhere, at the latest after so many steps
static void arrivals_step(void) {
    for (s32 i = 0; i < coop_players; i++) {
        if (sArrives[i] <= 0) continue;
        SlotPlayer *p = GetObjectBySlot(i);
        --sArrives[i];
        if (p == NULL || !coop_player_plays(p) || (!p->mActionsBlocked && (p->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED) != 0)) sArrives[i] = 0;
    }
}

// The platform behind the red pipe of 2-6 drives off under the first one who lands on it, and all others came out above nothing (report of 30 Dec 2026)
int coop_others_arrive(void) {
    if (!coop_campaign()) return 0;
    for (s32 i = 0; i < coop_players; i++) if (sArrives[i] > 0) return 1;
    return 0;
}

static void trip_begins(s32 mask, s32 to) {
    if (mask == 0) return;
    ScreenTransition &t = gScreenTransitionHolder.mScreenTransition;
    sTrip = {TRIP_CLOSES, mask, (mask & 1 << coop_own) != 0, to};
    for (s32 i = 0; i < coop_players; i++) {
        if ((mask >> i & 1) == 0) continue;
        const u8 flags = gSlotFlags[i];
        t.mShapeIndex[i] = (flags & 8) != 0 ? 1 : (flags & 2) != 0 ? 8 : (flags & 4) != 0 ? 9 : GetShapeIndexForCharacter(GetSlotCharacter(i));
        gSlotFlags[i] &= ~6;
        t.mLevelFlags[i] |= SCREEN_TRANSITION_FLAG_FADE_OUT_BUSY | SCREEN_TRANSITION_FLAG_FADE_OUT_REQUEST;
        gFadeOutRequestedSlotBits |= (u8) (1 << i);
    }
    const s32 music = GetSlotSeqId(coop_own);
    if (sTrip.first && ((gTimeRemaining + 0xfff) >> 12) != 0 && music < 0x70 && music != gRememberedSeqId) StopSeqIfNoRequestAndSetLoadPending(30);
}

void coop_trip_step(void) {
    arrivals_step();
    if (sTrip.step == TRIP_NONE || gCurrentKind != 3) {
        sTrip.step = TRIP_NONE;
        return;
    }
    ScreenTransition &t = gScreenTransitionHolder.mScreenTransition;
    const s32 current = gCurrentSlot;
    gCurrentSlot = coop_own;
    BOOL closed = TRUE;
    for (s32 i = 0; i < coop_players; i++) if ((sTrip.mask >> i & 1) != 0) closed &= (t.mLevelFlags[i] & SCREEN_TRANSITION_FLAG_FADE_OUT_BUSY) == 0;
    if (sTrip.step == TRIP_CLOSES) {
        if (closed) sTrip.step = TRIP_PLACES;
    } else if (sTrip.step == TRIP_PLACES) {
        for (s32 i = 0; i < coop_players; i++) {
            if ((sTrip.mask >> i & 1) == 0) continue;
            const SlotPlayer *friend_ = sTrip.to >= 0 ? GetObjectBySlot(sTrip.to) : NULL;
            const s32 rect = friend_ != NULL ? friend_->mContainingRectId : gSlotEntries[i]->mContainingRectId;
            Vector position = ComputeEntryPositionAndSetSlotBit(gSlotEntryIds[i], i);
            if (friend_ != NULL) position = friend_->mPos;
            if (GetObjectBySlot(i) != NULL) GetObjectBySlot(i)->mContainingRectId = rect;
            if (i == coop_own) {
                UploadExtendedPalettes(rect);
                ApplyRectLightingIfCurrentSlot(i);
            }
            ResetSlotZoom(ComputeEntryZoom(gSlotEntryIds[i]), i);
            gSlotViewCenterPos[i] = position;
            gTileMapView->ResetSlot(&gSlotViewCenterPos[i], (u16) i, 0);
        }
        sTrip.step = TRIP_OPENS;
    } else {
        for (s32 i = 0; i < coop_players; i++) {
            if ((sTrip.mask >> i & 1) == 0) continue;
            // The game has put the picture of the first place back to himself by now. Everything below looks at it: it was far away again, and the curtain
            // closed anew, for ever (black picture without a life, report of 31 Dec 2026)
            if (sTrip.to >= 0 && sWatch[i].on) gSlotViewCenterPos[i].x = sWatch[i].x, gSlotViewCenterPos[i].y = sWatch[i].y;
            ResetPrevViewAndCreateEntryObjects((u8) i);
            const u8 shape = t.mShapeIndex[i];
            t.mShapeIndex[i] = (gSlotFlags[i] & 8) != 0 ? 1 : shape == 8 ? 9 : shape == 9 ? 8 : GetShapeIndexForCharacter(GetSlotCharacter(i));
            if ((gSlotEntries[i]->mFlags & 1) != 0) gSlotFlags[i] |= 1;
            else gSlotFlags[i] &= ~1;
            t.mLevelFlags[i] |= SCREEN_TRANSITION_FLAG_FADE_IN_BUSY | SCREEN_TRANSITION_FLAG_FADE_IN_REQUEST;
            gSlotFlags[i] &= ~8;
            gFadeOutRequestedSlotBits &= ~(1 << i);
        }
        gTileMapView->ApplyRectsAndRefreshSlots();
        if (sTrip.first) {
            if (((gTimeRemaining + 0xfff) >> 12) != 0) {
                SetAndMovePlayerVolume(0x7f, 1);
                StartSeqRememberingId(GetSlotSeqId(coop_own));
            }
            if ((gSlotEntries[coop_own]->mFlags & 1) != 0) reg_GX_POWCNT &= ~0x8000;
            else reg_GX_POWCNT |= 0x8000;
        }
        sTrip.step = TRIP_NONE;
    }
    gCurrentSlot = current;
}

// A camera each, and he has no life any more: his picture showed the place where he was lost until the others were done. Now he watches one of them,
// wherever that one goes. A 1-Up of the others brings him back as before.
void coop_watch(int slot) {
    static const s32 kFar = 320 * PIXEL;
    SlotPlayer *p = GetObjectBySlot(slot);
    auto &w = sWatch[slot];
    if (p == NULL || coop_player_plays(p) || coop_player_returns(p) || !p->mLifeRemoved || GetSlotLivesRemaining(slot) != 0) {
        w.on = 0;
        return;
    }
    if (w.on) gSlotViewCenterPos[slot].x = w.x, gSlotViewCenterPos[slot].y = w.y;   // the game puts it back to himself in every step
    if (sTrip.step != TRIP_NONE && !(sTrip.step == TRIP_OPENS && sTrip.to >= 0 && (sTrip.mask >> slot & 1) != 0)) return;
    if ((gCourseEndFlags & COURSE_END_SLOT_BITS) != 0) return;
    const SlotPlayer *q = sTrip.step == TRIP_OPENS ? GetObjectBySlot(sTrip.to) : partner_of(slot);
    if (q == NULL || q->mActionFunc == &SlotPlayer::AdvancePlaceAtEntrance || gSlotEntries[q->mOwnerSlot] == NULL ||
        (q->mActionsBlocked && gSlotEntries[q->mOwnerSlot]->mContainingRectId != q->mContainingRectId)) return;   // he is still in the pipe that leads to the other room
    const s32 dx = q->mPos.x - (gViewLeft[slot] + gViewWidth[slot] / 2), dy = q->mPos.y + gViewTop[slot] + gViewHeight[slot] / 2;
    if (sTrip.step == TRIP_NONE && (q->mContainingRectId != p->mContainingRectId || dx > kFar || dx < -kFar || dy > kFar || dy < -kFar)) {
        gSlotEntryIds[slot] = gSlotEntryIds[q->mOwnerSlot];
        gSlotEntries[slot] = gSlotEntries[q->mOwnerSlot];
        gSlotFlags[slot] = gSlotFlags[q->mOwnerSlot];
        trip_begins(1 << slot, q->mOwnerSlot);
        return;
    }
    // Softly, a third of the way in every step, as the shared picture: online the friend is put right again and again, and the picture jerked with him
    // (report of 1 Jan 2027). From far away it is there at once, behind the curtain
    const s32 to_x = gSlotViewCenterPos[q->mOwnerSlot].x, to_y = gSlotViewCenterPos[q->mOwnerSlot].y, off_x = to_x - w.x, off_y = to_y - w.y;
    const BOOL soft = w.on && sTrip.step == TRIP_NONE && off_x < 64 * PIXEL && off_x > -64 * PIXEL && off_y < 64 * PIXEL && off_y > -64 * PIXEL;
    w.x = soft ? w.x + off_x / 3 : to_x, w.y = soft ? w.y + off_y / 3 : to_y;
    w.on = 1;
    gSlotViewCenterPos[slot].x = w.x, gSlotViewCenterPos[slot].y = w.y;
}

// Whoever goes to another room takes the things of the old one away when nobody is left there. The empty places of an open game and a friend without
// a life come along one step later (trip_begins), and until then the old water was still there: the new room got none, because there is only ever
// one. In 8-2 everybody fell to the bottom (reports of 29 Dec).
int coop_in_room(int slot) {
    if (visit_nobody(slot)) return 0;
    if (!coop_campaign() || coop_rules.camera != COOP_CAMERA_SHARED) return 1;
    const auto there = [](s32 i) {
        void *p = GetObjectBySlot(i);
        return p != NULL && (coop_player_plays(p) || coop_player_returns(p) || ((SlotPlayer *) p)->mActionFunc == &SlotPlayer::AdvancePlaceAtEntrance);
    };
    if (there(slot)) return 1;
    for (s32 i = 0; i < coop_players; i++) if (i != slot && !visit_nobody(i) && there(i)) return 0;
    return 1;
}

// One picture: everyone goes through the pipe or door that one player took.
void coop_travel(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    if (!coop_campaign() || coop_rules.camera != COOP_CAMERA_SHARED) return;
    s32 from = p->mOwnerSlot, stay = 0;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (i == from || q == NULL || q->mActionFunc == &SlotPlayer::AdvancePlaceAtEntrance) continue;
        const BOOL goes = coop_player_plays(q) || coop_player_returns(q);
        if (!goes && coop_rules.alone) continue;
        gSlotEntryIds[i] = gSlotEntryIds[from];
        gSlotEntries[i] = gSlotEntries[from];
        gSlotFlags[i] = gSlotFlags[from];
        if (!goes) {
            stay |= 1 << i;
            continue;
        }
        q->UnlinkObjectIfLinked();
        s32 argument = 0;
        q->SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &argument);
        q->mMoveSpeed = 0;
        q->mTargetSpeed = 0;
        q->mVelocity.x = 0;
        q->mVelocity.y = 0;
        q->SetActionFunc(&SlotPlayer::AdvancePlaceAtEntrance, 0);
    }
    trip_begins(stay, -1);
}

// To the side, but never into a wall: with four in a narrow place somebody was pushed into it and nobody got out any more.
static void push(SlotPlayer *p, s32 x) {
    const s32 was = p->mPos.x;
    const auto answer = gTileMapView->mTileFlags;  // the game remembers the last tile it was asked for
    p->mPos.x += x;
    const s32 side = p->mPos.x + (x < 0 ? -7 * PIXEL : 7 * PIXEL);  // his shoulder, not only his middle
    if (!is_free(p) || GetTileValueAtFixedPos(side, p->mPos.y + 4 * PIXEL) != 0 || GetTileValueAtFixedPos(side, p->mPos.y + 12 * PIXEL) != 0) p->mPos.x = was;
    gTileMapView->mTileFlags = answer;
}

// All of them came out of a pipe in the same moment and in the same place, and stood in each other at the start of a level. As in
// New Super Mario Bros. U they come out one after the other, and stand side by side.
enum { OUT_STEPS = 22, PLACE = 15 * PIXEL };
static s32 sInside[COOP_MAX_PLAYERS];  // steps until he comes out of the pipe
static Vector sPipe[COOP_MAX_PLAYERS]; // where he sat in it

// At an entrance everybody has a place of his own, 8 dots apart. Out of a pipe that lies on its side they came out that much less far, stuck in its rim,
// and were thrown up into the air. For all of them it begins where it does for the first one.
static void same_place(SlotPlayer *p, s32 first, int lies) {
    if (!lies) {
        p->mPos.x = sPipe[first].x;
        return;
    }
    p->mPos.y = sPipe[first].y;
    p->mTargetPos.x += sPipe[first].x - p->mPos.x;
    p->mPos.x = sPipe[first].x;
}

static BOOL takes_turns(const SlotPlayer *p) {
    return coop_campaign() && coop_rules.camera == COOP_CAMERA_SHARED && !coop_rules.alone && gSlotEntries[p->mOwnerSlot] != NULL;
}

// A camera each: they arrive when they like, and only who comes out of the same pipe right now goes first (2-4, report of 30 Dec 2026)
static void turns_apart(SlotPlayer *p, int lies) {
    const s32 slot = p->mOwnerSlot;
    for (s32 i = 0; i < coop_players; i++) {
        const SlotPlayer *q = GetObjectBySlot(i);
        if (i == slot || q == NULL || !coop_player_plays((void *) q) || gSlotEntryIds[i] != gSlotEntryIds[slot] || gSlotEntries[i] == NULL) continue;
        if (q->mActionFunc != p->mActionFunc || q->mActionFuncStep <= 0) continue;
        if (sInside[i] + OUT_STEPS > sInside[slot]) sInside[slot] = sInside[i] + OUT_STEPS;
        same_place(p, i, lies);
    }
}

void coop_in_pipe(void *player, int lies) {
    SlotPlayer *p = (SlotPlayer *) player;
    const s32 slot = p->mOwnerSlot;
    sInside[slot] = 0;
    sPipe[slot] = p->mPos;
    if (coop_campaign()) sArrives[slot] = ARRIVES_STEPS;
    if (coop_campaign() && coop_rules.camera != COOP_CAMERA_SHARED && !coop_rules.alone) turns_apart(p, lies), sPipe[slot] = p->mPos;
    if (!takes_turns(p)) return;
    const SlotPlayer *first = NULL;
    for (s32 i = 0; i < slot; i++) {
        const SlotPlayer *q = GetObjectBySlot(i);
        if (q == NULL || !coop_player_plays((void *) q) || gSlotEntryIds[i] != gSlotEntryIds[slot]) continue;
        if (first == NULL) first = q;
        sInside[slot] += OUT_STEPS;
    }
    if (first == NULL) return;
    same_place(p, first->mOwnerSlot, lies);  // through the middle of the pipe, all of them
    sPipe[slot] = p->mPos;
}

// A door: whoever comes out first opens it, the last one closes it, and in between it stays open. 1 = somebody goes before him
static BOOL same_door(const SlotPlayer *p, const SlotPlayer *q) {
    return q != NULL && q != p && coop_player_plays((void *) q) && q->mActionFunc == p->mActionFunc && q->mActionFuncStep > 0 &&
           gSlotEntryIds[q->mOwnerSlot] == gSlotEntryIds[p->mOwnerSlot];
}

int coop_waits_at_door(void *player) {
    const SlotPlayer *p = (SlotPlayer *) player;
    if (!coop_campaign() || coop_rules.alone) return 0;
    for (s32 i = 0; i < p->mOwnerSlot; i++) if (same_door(p, GetObjectBySlot(i))) {
        if (GetObjectBySlot(i)->mActionFuncStep <= 2) return 1;      // SLOT_PLAYER_EXIT_DOOR_STEP_COLOR: he still steps out
    }
    return 0;
}

int coop_door_stays_open(void *player) {
    const SlotPlayer *p = (SlotPlayer *) player;
    if (!coop_campaign() || coop_rules.alone) return 0;
    for (s32 i = p->mOwnerSlot + 1; i < coop_players; i++) if (same_door(p, GetObjectBySlot(i)) && GetObjectBySlot(i)->mActionFuncStep <= 2) return 1;
    return 0;
}

// At doors, vines and pipes there is one place for all: everybody had a vine and a door of his own, 16 dots apart (2-Tower, 4-2, reports of 30 Dec 2026)
int coop_one_place(int entrance) { return coop_campaign() && !coop_rules.alone && ((entrance >= 2 && entrance <= 6) || (entrance >= 13 && entrance <= 21)); }

int coop_first_there(void *player) { return !coop_campaign() || sInside[((SlotPlayer *) player)->mOwnerSlot] <= 0; }

int coop_waits_inside(void *player) {
    s32 *left = &sInside[((SlotPlayer *) player)->mOwnerSlot];
    if (*left <= 0) return 0;
    --*left;
    return 1;
}

void coop_stands_beside(void *player) {
    static const s32 kPlace[COOP_MAX_PLAYERS] = {0, -1, 1, -2};
    SlotPlayer *p = (SlotPlayer *) player;
    const s32 slot = p->mOwnerSlot;
    if (!takes_turns(p) || slot <= 0 || slot >= COOP_MAX_PLAYERS || gSlotEntries[slot]->mEntranceType != 0) return;
    const auto answer = gTileMapView->mTileFlags;
    const auto ground = [&](s32 x) { return GetTileValueAtFixedPos(x, p->mPos.y - 4 * PIXEL) != 0; };
    const s32 was = p->mPos.x;
    const SlotPlayer *first = GetObjectBySlot(0);
    if (first != NULL && ground(was)) {
        for (s32 n = kPlace[slot]; n != 0; n += n < 0 ? 1 : -1) {      // nearer, if there is a wall or a hole
            p->mPos.x = first->mPos.x + n * PLACE;
            const s32 side = p->mPos.x + (n < 0 ? -7 * PIXEL : 7 * PIXEL);
            if (is_free(p) && ground(p->mPos.x) && GetTileValueAtFixedPos(side, p->mPos.y + 4 * PIXEL) == 0 && GetTileValueAtFixedPos(side, p->mPos.y + 12 * PIXEL) == 0 &&
                p->mPos.x - 8 * PIXEL > gSlotRectLeftRightFixed[slot][0]) break;
            p->mPos.x = was;
        }
    }
    gTileMapView->mTileFlags = answer;
}

// Pressed together, a little too tall for a moment, and as before
static const s32 kSquash[SQUASH_STEPS] = {0x1000, 0xea0, 0xce0, 0xba0, 0xb20, 0xb40, 0xc00, 0xd00, 0xe20, 0xf40, 0x1020, 0x10c0, 0x10d0, 0x1090, 0x1040};

void coop_squash(int slot, void *scale) {
    if (!coop_campaign() || slot < 0 || slot >= COOP_MAX_PLAYERS || sState[slot].squash == 0) return;
    const s32 high = kSquash[sState[slot].squash], wide = 0x1000 + (0x1000 - high) / 2;
    Vector *v = (Vector *) scale;
    v->x = MUL_FIXED12_ROUNDED(v->x, wide), v->y = MUL_FIXED12_ROUNDED(v->y, high), v->z = MUL_FIXED12_ROUNDED(v->z, wide);
}

// Returns 1 when the original's rules for two players shall go on. They can hurt, so the campaign has its own.
int coop_contact(void *first, void *second) {
    if (!coop_campaign()) return 1;
    if (const int fight = visit_contact(first, second); fight >= 0) return fight;
    SlotPlayer *a = (SlotPlayer *) first, *b = (SlotPlayer *) second;
    if (coop_rules.contact == COOP_CONTACT_NONE || a->mActionsBlocked || b->mActionsBlocked) return 0;
    if (a->mPos.y < b->mPos.y) a = b, b = (SlotPlayer *) first;  // a is above
    s32 height = b->mPowerRecord->mHeight;
    if (a->mPos.y - b->mPos.y > height / 2 && a->mVelocity.y < 0 && a->mVelocity.y < b->mVelocity.y) {
        a->StartJumpAfterContact(NULL);
        if (b->mVelocity.y > 0) b->mVelocity.y = 0;
        sState[b->mOwnerSlot].squash = 1;
        return 0;
    }
    if (coop_rules.contact != COOP_CONTACT_FULL) return 0;
    sState[a->mOwnerSlot].touched = sState[b->mOwnerSlot].touched = 2;
    if (sState[a->mOwnerSlot].soft || sState[b->mOwnerSlot].soft) return 0;
    BOOL left = a->mPos.x < b->mPos.x || (a->mPos.x == b->mPos.x && a->mOwnerSlot < b->mOwnerSlot);
    if (a->mMoveSpeed == b->mMoveSpeed && a->mPos.x != b->mPos.x) return 0;
    push(a, left ? -PIXEL : PIXEL);
    push(b, left ? PIXEL : -PIXEL);
    return 0;
}
}
