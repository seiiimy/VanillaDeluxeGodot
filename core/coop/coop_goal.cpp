// The end of a level for several players: who comes in time takes hold of the pole, too, and all run home together. And the
// pipe: the first one waits in it for the others.
//
// The original stops everybody else as soon as one has the flag. The scene of the first one (SlotPlayer::AdvanceGoalPole) goes on
// as it is, with its times, its music and its points. The others play on beside it: they can come to the pole until the first one
// runs home, get the points for their own height, and stand and run beside him. He holds on to the pole for them for a while: then they
// come down together with the flag.
#include "coop.h"
#include "visit.h"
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
#include "ov012/goal_flag.h"

enum {
    PIXEL = 0x1000,
    BEHIND = -0x80000,       // the depth of the first one when he runs into the castle
    RUN_SPEED = 0x1800,      // his speed
    CATCH_UP = 0x2800,       // of one who is far behind him
    FAR_BEHIND = 40 * PIXEL,
    NEAR_POLE = 256 * PIXEL, // each with his own picture: who is so near when the first one runs goes with him
    ON_THE_WAY = 768 * PIXEL,// and so near is somebody who can still come. He had to stand still beyond one picture, three were enough for the end (report of 1 Jan 2027)
    PIPE_WAIT = 90,          // steps the first one waits in the pipe for the others
    POLE_WAIT = 300,         // steps he holds on to the pole for them, when they are on the way
};
enum {  // mActionFuncStep of AdvanceCoopGoal
    GOAL_BEGIN = 0,
    GOAL_HOLD,
    GOAL_SLIDE,
    GOAL_TURN,
    GOAL_LET_GO,
    GOAL_JUMP,
    GOAL_LAND,
    GOAL_STAND,
    GOAL_CAP,
    GOAL_CAP_END,
    GOAL_WAIT,
    GOAL_RUN,
    GOAL_HOME,
};

static struct {
    s32 on;               // the flag of this level is taken
    s32 first;            // by this player
    s32 broken;           // a Mega Mario has knocked it away
    s32 x, bottom, top;   // the pole
    s32 count;            // how many took hold of it after him
    s32 waited;           // steps he has held on for the others
    struct {
        s32 plays;        // goes on playing
        s32 rank;         // 1 = the next one at the pole, 0 = he did not come in time
        s32 award;        // picture of his points
        s32 award_y;
        s32 steps;
    } of[COOP_MAX_PLAYERS];
} sGoal;
static s32 sPipe[COOP_MAX_PLAYERS];  // steps that he waits in a pipe

extern "C" void coop_goal_reset(void) {
    sGoal = {};
    for (s32 i = 0; i < COOP_MAX_PLAYERS; i++) sPipe[i] = 0;
}

static SlotPlayer *first_one(void) { return GetObjectBySlot(sGoal.first); }

// The flag is taken: 1 = this other player goes on.
int coop_goal_on(void) { return coop_campaign() && sGoal.on; }
int coop_goal_goes_on(int slot) { return coop_campaign() && sGoal.on && slot >= 0 && slot < COOP_MAX_PLAYERS && sGoal.of[slot].plays; }

int coop_goal_begin(int first, int32_t x, int32_t bottom, int32_t top, int broken) {
    if (!coop_campaign() || coop_rules.alone) return 0;
    sGoal = {};
    sGoal.on = 1, sGoal.first = first, sGoal.broken = broken, sGoal.x = x, sGoal.bottom = bottom, sGoal.top = top;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (i == first || p == NULL || !visit_here(i)) continue;
        const s32 away = p->mPos.x - x;
        sGoal.of[i].plays = coop_rules.camera == COOP_CAMERA_SHARED || (away < ON_THE_WAY && away > -ON_THE_WAY);
        if (!sGoal.of[i].plays) p->TryEnterInertAction(1);
    }
    return 1;
}

// The first one holds the pole: 1 = he does not slide down yet, somebody is still on the way. The flag comes down with him.
int coop_goal_waits(int slot) {
    if (!coop_campaign() || coop_rules.alone || !sGoal.on || sGoal.broken || slot != sGoal.first || sGoal.waited >= POLE_WAIT) return 0;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (i == slot || p == NULL || !sGoal.of[i].plays || sGoal.of[i].rank != 0 || visit_rival(i) || !coop_player_plays(p) || p->mPower == SLOT_PLAYER_STATE_POWER_GIANT) continue;
        const s32 away = p->mPos.x - sGoal.x;
        if (coop_rules.camera != COOP_CAMERA_SHARED && (away > ON_THE_WAY || away < -ON_THE_WAY)) continue;
        sGoal.waited++;
        return 1;
    }
    return 0;
}

// Which picture of points hangs at the pole for this player, 0 = none
int coop_goal_award(int slot, int32_t *x, int32_t *y) {
    if (!sGoal.on || !coop_campaign() || slot >= coop_players || sGoal.of[slot].award == 0) return 0;
    *x = sGoal.x - 16 * PIXEL - 24 * PIXEL * sGoal.of[slot].rank;
    *y = sGoal.of[slot].award_y;
    return sGoal.of[slot].award;
}

// The points for the height, as GoalFlag::TryStartGrabAndAward counts them.
static void award(SlotPlayer *p) {
    static const u16 kAwards[8] = {8, 7, 6, 5, 4, 3, 2, 1};
    static const s32 kPoints[8] = {8000, 4000, 2000, 1000, 800, 400, 200, 100};
    s32 from_top = (sGoal.top - p->mPos.y) >> 12;
    s32 band = from_top < 0 ? 0 : from_top / 18;
    if (band > 7) band = 7;
    auto &s = sGoal.of[p->mOwnerSlot];
    s.award = kAwards[band];
    s.award_y = sGoal.bottom;
    if (from_top < -4) {  // over the top
        s.award = 9;
        StartSoundId(SE_SYS_ONE_UP, &p->mPos);
        AddLifeToSlot(p->mOwnerSlot);
    } else {
        AddScore(p->mOwnerSlot, kPoints[band]);
    }
}

static BOOL runs_home(SlotPlayer *first) {
    return first != NULL && first->mActionFunc == &SlotPlayer::AdvanceGoalPole && first->mActionFuncStep >= SLOT_PLAYER_POLE_STEP_RUN_MODEL_OFFSET &&
           first->mActionFuncStep <= SLOT_PLAYER_POLE_STEP_DIGIT_SCORE_BURST;
}

// After the turn of a player who goes on: does he come to the pole, or is it time to run?
void coop_goal_after_player(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    const s32 slot = p->mOwnerSlot;
    if (sGoal.on && (gCourseEndFlags & COURSE_END_SLOT_BITS) == 0) sGoal.on = 0;  // another level
    if (!coop_goal_goes_on(slot) || !coop_player_plays(p) || p->mActionFunc == &SlotPlayer::AdvanceCoopGoal) return;
    p->mSecondInvulnerableTimer = 2;  // nothing can happen to him any more
    if (p->mActionsBlocked || p->mPowerChangeState != 0 || p->mPower != p->mRequestedPower || p->mPower == SLOT_PLAYER_STATE_POWER_GIANT) return;
    if (p->mActionFunc != &SlotPlayer::AdvanceDefaultAction) return;
    if (runs_home(first_one())) {
        const s32 away = p->mPos.x - sGoal.x;
        if (coop_rules.camera != COOP_CAMERA_SHARED && (away > NEAR_POLE || away < -NEAR_POLE)) {  // he did not come in time
            sGoal.of[slot].plays = 0;
            p->TryEnterInertAction(1);
            return;
        }
        if ((p->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED) != 0) p->SetActionFunc(&SlotPlayer::AdvanceCoopGoal, 0);
        return;
    }
    if (sGoal.broken || p->mPos.x < sGoal.x - 9 * PIXEL || p->mPos.x > sGoal.x + 12 * PIXEL || p->mPos.y < sGoal.bottom - 24 * PIXEL) return;
    // Thrown over the pole he held on to the air above it (report of 1 Jan 2027). He falls past it, or comes down to its top
    if (p->mPos.y > sGoal.top + 20 * PIXEL) return;  // so far up the ball at its top reaches
    sGoal.of[slot].rank = ++sGoal.count;
    award(p);
    if (p->mPos.y > sGoal.top) p->mPos.y = sGoal.top;
    p->mStompChainCount = 0;
    p->SetActionFunc(&SlotPlayer::AdvanceCoopGoal, 0);
}

// Nobody slides through somebody else: who comes from above stops on the shoulders of the one below him, as in the newer games (wish of Jay, 31 Dec).
// 0 nobody is there, 1 he goes down with him, 2 he has arrived on him
static s32 pole_step(SlotPlayer *q) {  // 1 he hangs on the pole, 2 he stands at its foot
    if (q->mActionFunc == &SlotPlayer::AdvanceGoalPole)
        return q->mActionFuncStep == SLOT_PLAYER_POLE_STEP_ANIMATION_END || q->mActionFuncStep == SLOT_PLAYER_POLE_STEP_DROP_UNTIL_GROUND ? 1 :
               q->mActionFuncStep == SLOT_PLAYER_POLE_STEP_TREE_FACING_ANGLE || q->mActionFuncStep == SLOT_PLAYER_POLE_STEP_GOAL_JUMP_TIMER ? 2 : 0;
    if (q->mActionFunc == &SlotPlayer::AdvanceCoopGoal) return q->mActionFuncStep == GOAL_HOLD || q->mActionFuncStep == GOAL_SLIDE ? 1 : q->mActionFuncStep == GOAL_TURN || q->mActionFuncStep == GOAL_LET_GO ? 2 : 0;
    return 0;
}
int coop_pole_below(void *player) {
    SlotPlayer *p = (SlotPlayer *) player, *below = NULL;
    if (!coop_goal_on() || sGoal.broken) return 0;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *q = GetObjectBySlot(i);
        if (q == NULL || q == p || pole_step(q) == 0) continue;
        if (q->mPos.y > p->mPos.y || (q->mPos.y == p->mPos.y && q->mOwnerSlot > p->mOwnerSlot)) continue;     // in the same place the one with the smaller number is below
        if (below == NULL || q->mPos.y > below->mPos.y) below = q;
    }
    if (below == NULL) return 0;
    const s32 top = below->mPos.y + (below->mPower == SLOT_PLAYER_STATE_POWER_TINY ? 7 : below->mPower == 0 ? 14 : 24) * PIXEL;
    if (p->mPos.y > top) return 0;
    // They took hold at almost the same height: he stays until the other one is far enough below, and is not thrown up
    const s32 was = p->mPos.y - p->mVelocity.y;
    if (was >= top) p->mPos.y = top;
    else p->mPos.y = was + (pole_step(below) == 2 ? 2 * PIXEL : 0) > top ? top : was + (pole_step(below) == 2 ? 2 * PIXEL : 0);
    return p->mPos.y == top ? pole_step(below) : 1;
}

static void stand_still(SlotPlayer *p) {
    p->mMoveSpeed = 0;
    p->mTargetSpeed = 0;
    p->mVelocity.x = 0;
    p->mVelocity.y = 0;
}

// One of the others from the pole to the castle. The steps are those of SlotPlayer::AdvanceGoalPole without what is there only
// once: the zoom, the clock, the music and the end of the level.
BOOL SlotPlayer::AdvanceCoopGoal(s32 unused) {
    auto &s = sGoal.of[mOwnerSlot];
    SlotPlayer *first = first_one();
    if (mActionFuncStep == -1) {
        mModelVerticalOffset = 0;
        return TRUE;
    }
    if (mActionFuncStep == GOAL_BEGIN) {
        UnlinkObjectIfLinked();
        s32 argument = 0;
        SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &argument);
        BlockActions();
        ClearInvincibleDrawFlag();
        UpdateGravityBySlowFall();
        mFacing = FACING_RIGHT;
        mVerticalTarget = -0x4000;
        stand_still(this);
        s.steps = 0;
        if (s.rank == 0) {
            StartAnm(PLAYER_ANIMATION_WAIT, 1, 0, 0x1000, 0);
            mActionFuncStep = GOAL_WAIT;
        } else {
            mMotionFlags |= PLAYER_FLAG_GOAL_FLAG_AT_BOTTOM;  // he does not wait for the flag, it is on its way down
            mTargetPos.x = sGoal.x;
            StartTreeStartAtTargetPosX();
            mActionFuncStep = GOAL_HOLD;
        }
        return TRUE;
    }
    s.steps++;
    if (s.award != 0 && s.award_y < sGoal.top - 24 * PIXEL) s.award_y += 0x1800;
    const s32 at = first != NULL && first->mActionFunc == &SlotPlayer::AdvanceGoalPole ? first->mActionFuncStep : 0;
    // He runs: nobody stays behind to take off his cap first, they stood there until he was in the castle (report of 31 Dec 2026)
    if (mActionFuncStep >= GOAL_LAND && mActionFuncStep < GOAL_WAIT && runs_home(first)) mActionFuncStep = GOAL_WAIT;
    switch (mActionFuncStep) {
        case GOAL_HOLD:
            if (at != 0 && at <= SLOT_PLAYER_POLE_STEP_ANIMATION_END) break;  // all together
            if (IsAnimationAtEndWrapper() != 0) {
                mActionFuncStep++;
                StartTreePose();
            }
            break;
        case GOAL_SLIDE:
            if (AdvanceDropUntilGroundContact() != 0) {
                mActionFuncStep++;
                mRotation.mAngleY += 1;
                StartTreeWait();
            }
            break;
        case GOAL_TURN:
            if (AdvanceTreeWaitFacingAngle() != 0) mActionFuncStep++;
            break;
        case GOAL_LET_GO:
            if (DecrementTimer() != 0) {
                static const s32 kPlaces[4] = {0, 0xd00, -0xd00, 0x1a00};  // beside the first one. With half of it they stood inside of each other (reports of 31 Dec)
                mActionFuncStep++;
                StartGoalJump();
                mMoveSpeed = RUN_SPEED + kPlaces[s.rank & 3];
                mTargetSpeed = mMoveSpeed;
            }
            break;
        case GOAL_JUMP:
            if (AdvanceGoalJump() != 0) {
                mActionFuncStep++;
                StartGoalJumpEdAnimation();
            }
            break;
        case GOAL_LAND:
            if (IsGoalJumpEdAnimationAtEndWrapper() != 0) mActionFuncStep++;
            break;
        case GOAL_STAND:  // until the first one takes off his cap: all together
            AdvanceFacingAngleToZero();
            if (at == SLOT_PLAYER_POLE_STEP_CAP_FIRST_PART && first->GetAnimationFrame() < 12) {
                mActionFuncStep++;
                StartGoalPutonCap();
            } else if (at > SLOT_PLAYER_POLE_STEP_CAP_FIRST_PART) {
                mActionFuncStep = GOAL_WAIT;
            }
            break;
        case GOAL_CAP:
            AdvanceFacingAngleToZero();
            if (AdvanceGoalPutonCapFirstPart() != 0) {
                mActionFuncStep++;
                SetAnimationSpeed(0x1000);
            }
            break;
        case GOAL_CAP_END:
            if (AdvanceGoalPutonCapSecondPart() != 0) mActionFuncStep++;
            break;
        case GOAL_WAIT:
            if (!runs_home(first)) break;
            if (mActionFuncTimer > s.rank * 6) mActionFuncTimer = s.rank * 6;  // close behind each other
            if (DecrementSignedHalfwordUnlessZero(&mActionFuncTimer) != 0 && s.rank != 0) break;
            mActionFuncStep++;
            StartRunToRight(mPower == SLOT_PLAYER_STATE_POWER_BLUE_SHELL);
            mUnk_b62 = 0;
            s.steps = 0;
            // FALLTHROUGH
        case GOAL_RUN: {
            const BOOL behind = first != NULL && first->mPos.x - mPos.x > FAR_BEHIND;
            mMoveSpeed = behind ? CATCH_UP : RUN_SPEED;
            mTargetSpeed = mMoveSpeed;
            if (mPos.x > sGoal.x + 24 * PIXEL) mPos.z = BEHIND - mOwnerSlot * 0x4000;  // behind the front of the castle
            if (s.steps > 60) ApproachTargetValueByFraction(&mModelVerticalOffset, mPower == 0 ? 0x3000 : 0x2000, 0x100, 0x1000, 0x100);
            // The pole stands on a block. He who did not come to it in time jumps over that
            const s32 to_pole = sGoal.x - mPos.x;
            if (!sGoal.broken && mVelocity.y <= 0 && to_pole > 16 * PIXEL && to_pole < 38 * PIXEL && (mMainTileContact.mContactFlags & TILE_CONTACT_TOP_MASK) != 0)
                mVelocity.y = 0x4800;
            if (AdvanceRunToRight(mPower == SLOT_PLAYER_STATE_POWER_BLUE_SHELL) != 0) {
                if (to_pole > 0 && s.steps < 600) StartRunToRight(mPower == SLOT_PLAYER_STATE_POWER_BLUE_SHELL), mVelocity.y = 0x4800;
                else mActionFuncStep++;
            }
            break;
        }
        default:
            break;
    }
    AdvanceAnimation();
    return TRUE;
}

// ---------------------------------------------------------------- pipes and doors
// The passages at the end of a room take one and are shut for everybody after him. Waiting for the others was in vain there: they ran against the end of the
// room for 100 steps, and players gave up ("2-3 is impossible with several", report of 31 Dec). They are taken along at once.
static int sAlone;  // bits: he went into one that nobody can follow him into
void coop_nobody_follows(void *player) { if (coop_campaign()) sAlone |= 1 << ((SlotPlayer *) player)->mOwnerSlot; }

// One is in the pipe: 1 = the picture does not change yet. The others can come after him, and those who do not are taken along.
int coop_waits_in_pipe(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    const s32 slot = p->mOwnerSlot;
    if (!coop_campaign() || coop_rules.alone || coop_rules.camera != COOP_CAMERA_SHARED || slot >= COOP_MAX_PLAYERS) return 0;
    if ((gCourseEndFlags & COURSE_END_SLOT_BITS) != 0) return 1;  // another one has the flag: this level is over
    sPipe[slot]++;
    if ((sAlone >> slot & 1) == 0 && sPipe[slot] <= PIPE_WAIT)
        for (s32 i = 0; i < coop_players; i++) {
            SlotPlayer *q = GetObjectBySlot(i);
            if (i != slot && q != NULL && coop_player_plays(q) && sPipe[i] == 0) return 1;
        }
    for (s32 i = 0; i < COOP_MAX_PLAYERS; i++) sPipe[i] = 0;
    sAlone = 0;
    return 0;
}

// Somebody goes into a pipe: 1 = the world and the others do not stop for him.
int coop_pipe_stops_nobody(int slot) {
    if (!coop_campaign() || coop_rules.alone || coop_rules.camera != COOP_CAMERA_SHARED || !coop_others_play(slot)) return 0;
    if (slot < COOP_MAX_PLAYERS) sPipe[slot] = 0;
    return 1;
}
