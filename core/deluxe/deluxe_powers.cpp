#include "deluxe.h"
#include "coop.h"
#include "ov010/slot_player.h"
#include "ov010/slot_zoom.h"
#include "ov000/tile_map_view_ov000.h"
#include "ov010/content_object.h"
#include "ov000/reactive_object.h"
#include "ov011/slot_player_state.h"
#include "main/slot_players.h"
#include "main/remembered_game_state.h"
#include "main/common.h"
#include "main/display_and_geometry_init.h"
#include "autoload_3/course_and_remembered_game_state.h"
#include "main/process_lists.h"
#include "autoload_2/object_lists.h"
#include "main/sound_ids.h"
#include "main/sound_requests.h"
#include "autoload_2/process_kinds.h"

int deluxe_on;
static s32 players_now(void) { return coop_players > 2 ? coop_players : 2; }  // the original has two places

enum {
    PIXEL = 0x1000,
    FROZEN_STEPS = 420,       // 7 seconds, it trembles in the last one
    FLY_SPEED = 0x3e00,       // about 8 blocks high
    FLOAT_FALL = -0x1400,     // propeller, jump held
    // The acorn moves as in New Super Mario Bros. U, measured there picture by picture (a block is 16 pixels in both):
    // it glides down 0.66 pixels per step, is pushed up 113 pixels in 46 steps at half its speed, and falls 1.4 after that.
    WEIGHT = 0x400,           // what one step of falling adds after these limits
    GLIDE_FALL = -0xa90 + WEIGHT,
    SAIL_FALL = -0x1660 + WEIGHT,
    ACORN_PUSH = 0x3c00,
    PUSH_FULL = 16,           // steps at full speed, then 0x200 less each step
    PUSH_SPEED = 0x1800,      // sideways, it grows a little until the top
    ROLL_STEPS = 18,
    CLING_STEPS = 90,         // so long the acorn holds on to a wall
    KEY_R = 0x100,
    SPIN_JUMP = 0x2d00,       // R on the ground: as high as a jump that is held, about 4 blocks, but longer in the air. The whirling platforms: 0x6000
    SPIN_STEPS = 16,          // R in the air: once around, and as long it hardly falls
    SPIN_PAUSE = 30,          // until the next one
    SPIN_FALL = -0x500,
    SOUNDS = 8,
    THINGS = 24,
    SLOTS = 4,
    ICE_STANDS = 0, ICE_HELD, ICE_SLIDES,      // what a block of ice does: nothing, it is in somebody's hands, it was thrown or let go
    ICE_SPEED = 0x3400,       // thrown: a little faster than a shell that is kicked
    ICE_FALL = -0x4000,
    ICE_SAFE = 14,            // so many steps it does not break at the one who threw it
};

static struct Extra {
    struct { s32 power, box, used, wore, move, since, cling, wall_x, spin, rest; } player[SLOTS];   // used: the push of this jump is gone
    struct { s32 what; u32 step; } sound[SOUNDS];
    s32 next_sound;
    struct { u32 id; s32 power; } item[THINGS];
    struct { ReactiveObject *thing; u32 id; s32 left; u32 seen; s32 how, slot, dir, speed, fall, since; } frozen[THINGS];
    s32 next_item;
    u32 steps;
} s;

void deluxe_reset(int on) {
    s = Extra();
    deluxe_on = on;
    deluxe_pictures_reset(on);
}
int deluxe_steps(void) { return (int) s.steps; }
void deluxe_keep(uint32_t out[9]) {
    out[0] = s.steps;
    for (s32 i = 0; i < 4; i++) out[1 + i * 2] = deluxe_on ? s.player[i].power : 0, out[2 + i * 2] = deluxe_on ? s.player[i].box : 0;
}
void deluxe_put(const uint32_t in[9]) {
    s.steps = in[0];
    for (s32 i = 0; i < 4; i++) s.player[i].power = in[1 + i * 2], s.player[i].box = in[2 + i * 2];
}

// The real sound goes to the display. 1 = the DS one stays away.
static int sound(s32 what, int slot, s32 power) {
    s.sound[s.next_sound].what = what | power << 8 | slot << 16;
    s.sound[s.next_sound].step = s.steps;
    s.next_sound = (s.next_sound + 1) % SOUNDS;
    return deluxe_quiet;
}

static void begin(int slot, s32 move) {
    if (s.player[slot].move == move) return;
    s.player[slot].move = move;
    s.player[slot].since = (s32) s.steps;
}

int deluxe_throw_sound(int slot) { return deluxe_power(slot) == EXTRA_ICE && sound(SOUND_THROW_ICE, slot, EXTRA_ICE); }
int deluxe_wear_sound(int slot) { return deluxe_power(slot) != EXTRA_NONE && sound(SOUND_WEAR, slot, deluxe_power(slot)); }

int deluxe_power(int slot) { return deluxe_on && slot >= 0 && slot < SLOTS ? s.player[slot].power : EXTRA_NONE; }
int deluxe_box(int slot) { return deluxe_on && slot >= 0 && slot < SLOTS && GetSlotStoredPower(slot) == SLOT_PLAYER_STATE_POWER_PROJECTILE ? s.player[slot].box : EXTRA_NONE; }
int deluxe_throws(int slot) { return deluxe_power(slot) <= EXTRA_ICE; }

// ---------------------------------------------------------------- items
// A flower out of a block: which one depends only on the place, so a level is the same every time.
void deluxe_item_created(void *item, int from_box, int slot) {
    if (!deluxe_on) return;
    ContentObject *o = (ContentObject *) item;
    const u32 place = (u32) (o->mPos.x >> 16) + (u32) (o->mPos.y >> 16) * 3;
    s.item[s.next_item].id = o->mId;
    s.item[s.next_item].power = from_box ? s.player[slot & 3].box : (s32) (place % EXTRA_KINDS);
    s.next_item = (s.next_item + 1) % THINGS;
}

int deluxe_item(const void *item) { return deluxe_item_kind(((const ContentObject *) item)->mId); }

int deluxe_item_kind(uint32_t id) {
    if (!deluxe_on) return EXTRA_NONE;
    for (s32 i = 0; i < THINGS; i++)
        if (s.item[i].id == id && id != 0) return s.item[i].power;
    return EXTRA_NONE;
}

int deluxe_item_take(void *item, void *player) {
    if (!deluxe_on) return 0;
    SlotPlayer *p = (SlotPlayer *) player;
    const s32 power = deluxe_item(item), slot = p->mOwnerSlot;
    if (p->mPower != SLOT_PLAYER_STATE_POWER_PROJECTILE) {
        if (p->mPower == 0 || p->mPower == 1 || p->mPower == SLOT_PLAYER_STATE_POWER_TINY) s.player[slot].power = power;
        return 0;                       // the original does the rest: change of the suit, or the reserve box
    }
    if (s.player[slot].power == power) return 0;
    s.player[slot].power = power;       // from one suit to another at once
    if (power == EXTRA_NONE || !sound(SOUND_WEAR, slot, power)) StartSoundId(SE_PLY_CHANGE_BIG, &p->mPos);
    return 1;
}

void deluxe_item_stored(void *item, int slot) {
    if (deluxe_on) s.player[slot & 3].box = deluxe_item(item);
}

// ---------------------------------------------------------------- moves
int deluxe_takes_r(void) { return deluxe_on; }

void deluxe_one_up(int slot) {
    SlotPlayer *p = deluxe_on && slot >= 0 && slot < SLOTS ? GetObjectBySlot(slot) : NULL;
    if (p != NULL) p->StartSoundStacked(p->mTableSetIndex ? SE_VOC_LU_WIN : SE_VOC_MA_WIN, &p->mPos);
}

// Spin jump and spin in the air, as in New Super Mario Bros. U with R. The jump is the original's own from the whirling platforms,
// with all it can do (Down: straight to the ground). 1 = a new movement began.
static int spin(SlotPlayer *p) {
    auto &e = s.player[p->mOwnerSlot];
    if ((p->mPressedBits & KEY_R) == 0 || e.rest > 0 || p->mPower == SLOT_PLAYER_STATE_POWER_GIANT) return 0;
    if (p->mLinkedObject != NULL || (p->mActionFlags & PLAYER_FLAG_CARRYING) != 0 || (p->mMotionFlags & PLAYER_FLAG_SPIN_JUMP) != 0) return 0;
    if ((p->mContactFlags & SLOT_PLAYER_CONTACT_CENTER_UNDER_SURFACE) != 0) return 0;
    if ((p->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED) != 0) {
        if ((p->mContactFlags & SLOT_PLAYER_CONTACT_POSITIVE_Y_BLOCKED) != 0) return 0;
        SpinJumpStartParams record;
        record.mJumpSpeed = SPIN_JUMP;
        record.mSpinAnglePerCall = 0x1200;
        record.mWithSound = 1;
        e.rest = SPIN_PAUSE;
        TryEnterSpinJumpWithParams(p, &record);
        // From a platform he flies so high that the camera steps back and follows him. This one is a jump like any other
        if (gZoomFactorCounts[p->mOwnerSlot][2] != 0) gZoomFactorCounts[p->mOwnerSlot][2]--;
        gIsAlternateFollowActive[p->mOwnerSlot] = 0;
        return 1;
    }
    if (p->mCurrentFunc != &SlotPlayer::AdvanceFall) return 0;
    e.spin = SPIN_STEPS;
    e.rest = SPIN_PAUSE;
    StartSoundIdStacked(SE_PLY_JUMPDAI, &p->mPos);
    return 0;
}

int deluxe_air_move(void *player) {
    if (!deluxe_on) return 0;
    SlotPlayer *p = (SlotPlayer *) player;
    auto &e = s.player[p->mOwnerSlot];
    if (spin(p)) return 1;
    if (p->mPower != SLOT_PLAYER_STATE_POWER_PROJECTILE || e.power < EXTRA_PROPELLER) return 0;
    if ((p->mContactFlags & (SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED | SLOT_PLAYER_CONTACT_CENTER_UNDER_SURFACE)) != 0) {
        e.used = 0;
        return 0;
    }
    if (p->mLinkedObject != NULL || (p->mActionFlags & PLAYER_FLAG_CARRYING) != 0) return 0;
    const BOOL spins = (p->mMotionFlags & PLAYER_FLAG_SPIN_JUMP) != 0;
    if (!spins && p->mCurrentFunc != &SlotPlayer::AdvanceFall) return 0;
    if (e.power == EXTRA_PROPELLER) {
        if (!e.used && !spins && p->mVelocity.y < 0x2800 && p->IsJumpKeyPressed()) {
            e.used = 1;
            SpinJumpStartParams record;
            record.mJumpSpeed = FLY_SPEED;
            record.mSpinAnglePerCall = 0x1200;
            record.mWithSound = !deluxe_quiet;
            p->mJumpStage = 0;
            if (!deluxe_quiet) StartSoundIdStacked(SE_PLY_JUMPDAI, &p->mPos);
            begin(p->mOwnerSlot, MOVE_FLY);
            return TryEnterSpinJumpWithParams(p, &record);
        }
        if (spins && e.used && p->IsJumpKeyDown() && (p->mActionFlags & PLAYER_FLAG_SPIN_JUMP_DIVING) == 0 && p->mVelocity.y < FLOAT_FALL)
            p->mVelocity.y = FLOAT_FALL;
        return 0;
    }
    if (e.move == MOVE_PUSH || e.move == MOVE_ROLL) return 0;
    if (!e.used && p->mVelocity.y < 0x1000 && p->IsProjectileKeyPressed()) {
        e.used = 1;
        p->mVelocity.y = ACORN_PUSH;
        if (!deluxe_quiet) StartSoundIdStacked(SE_PLY_SWIM, &p->mPos);
        begin(p->mOwnerSlot, MOVE_PUSH);
    } else if (p->IsJumpKeyDown() && p->mVelocity.y < (e.used ? SAIL_FALL : GLIDE_FALL)) {
        p->mVelocity.y = e.used ? SAIL_FALL : GLIDE_FALL;
        begin(p->mOwnerSlot, e.used ? MOVE_SAIL : MOVE_GLIDE);
    }
    return 0;
}

// ---------------------------------------------------------------- ice
// Things that go down with one ball in the original. Bosses and big ones take an ice ball like a fire ball.
static BOOL can_freeze(u32 kind) {  // the last three: Goombas
    static const u16 kKinds[] = {PROCESS_KIND_PUKUPUKU, PROCESS_KIND_BOMBHEI, PROCESS_KIND_TOGEZO, PROCESS_KIND_THROWING_BROS, PROCESS_KIND_KOOPA_TROOPA,
        PROCESS_KIND_PARATROOPA, PROCESS_KIND_NET_NOKONOKO, PROCESS_KIND_SMALL_PAKKUN, PROCESS_KIND_KERONPA, PROCESS_KIND_CEILING_TOGEZO, PROCESS_KIND_GESSO,
        PROCESS_KIND_GESSO_CHILD, PROCESS_KIND_CROW, PROCESS_KIND_FIRE_BROS, PROCESS_KIND_BOOMERANG_BROS, 0x53, 0x54, 0x55};
    for (u32 i = 0; i < sizeof kKinds / sizeof *kKinds; i++)
        if (kKinds[i] == kind) return TRUE;
    return FALSE;
}

int deluxe_freeze(void *thing) {
    ReactiveObject *o = (ReactiveObject *) thing;
    if (deluxe_power(o->mOwnerSlot) != EXTRA_ICE || o->mDefeated || !can_freeze(o->mKindNumber)) return 0;
    s32 place = 0;                                      // a free place, else the one that was not seen for the longest time
    for (s32 i = 0; i < THINGS; i++)
        if (s.frozen[i].left == 0) { place = i; break; }
        else if (s.frozen[i].seen < s.frozen[place].seen) place = i;
    s.frozen[place].thing = o;
    s.frozen[place].id = o->mId;
    s.frozen[place].left = FROZEN_STEPS;
    s.frozen[place].seen = s.steps;
    s.frozen[place].how = ICE_STANDS;
    o->mCollider.mDisabledBits |= COLLIDER_DISABLED_ACTIONS_BLOCKED;
    if (!sound(SOUND_FREEZE, o->mOwnerSlot, EXTRA_ICE)) StartSoundId(SE_PLY_ICE_SLIP, &o->mPos);
    return 1;
}

static void free_thing(s32 i) {
    s.frozen[i].thing->mCollider.mDisabledBits &= ~COLLIDER_DISABLED_ACTIONS_BLOCKED;
    s.frozen[i].left = 0;
}

// The ice breaks, and what is in it goes down as from a ball.
static void break_ice(s32 i, int slot, BOOL to_right) {
    ReactiveObject *o = s.frozen[i].thing;
    free_thing(i);
    o->mContactSide = to_right;
    o->SetOwnerSlot(slot);
    o->mThrowRequestBits &= ~(1 | REACTIVE_THROW_REQUEST_SLIDE_AFTER);
    if (!sound(SOUND_ICE_BREAKS, slot, EXTRA_ICE)) StartSoundId(SE_OBJ_BLOCK_BREAK, &o->mPos);
    o->ReactToProjectile();
}

// A block that slides takes everything with it that a ball can beat. TRUE = it hit something and is broken, too
static BOOL hits_others(s32 i) {
    ReactiveObject *o = s.frozen[i].thing;
    const Collider &c = o->mCollider;
    for (ObjectLink *link = gExecuteList.mUnk_00; link != NULL; link = link->mNextLink) {
        ReactiveObject *other = (ReactiveObject *) link->mOwner;
        if (link->mOwner->mCategory != 2 || other == o || !can_freeze(other->mKindNumber) || other->mDefeated) continue;
        const Collider &d = other->mCollider;
        const s32 dx = other->mPos.x + d.mParams.mOffsetX - (o->mPos.x + c.mParams.mOffsetX), dy = other->mPos.y + d.mParams.mOffsetY - (o->mPos.y + c.mParams.mOffsetY);
        const s32 wide = c.mParams.mHalfWidth + d.mParams.mHalfWidth + 2 * PIXEL, high = c.mParams.mHalfHeight + d.mParams.mHalfHeight;
        if (dx < -wide || dx > wide || dy < -high || dy > high) continue;
        const int slot = s.frozen[i].slot;
        for (s32 k = 0; k < THINGS; k++) if (s.frozen[k].left != 0 && s.frozen[k].id == other->mId) free_thing(k);
        other->mContactSide = s.frozen[i].dir > 0;
        other->SetOwnerSlot(slot);
        other->ReactToProjectile();
        return TRUE;
    }
    return FALSE;
}

// In the hands it goes along with them, where the game has its shells. Let go it falls and stands, thrown it slides over the ground until it meets a
// wall or an enemy. 1 = done for this step
static int carried(s32 i) {
    auto &f = s.frozen[i];
    ReactiveObject *o = f.thing;
    if (f.how == ICE_HELD) {
        SlotPlayer *p = GetObjectBySlot(f.slot);
        if (p != NULL && p->mLinkedObject == o) {
            s32 depth = 0x4000, up = -0x2000;
            if (p->mPower == 0) depth += 0x1000;
            if (p->mPower <= 1 && p->IsDownKeyDownWrapper()) up += p->mPower == 0 ? 0x2000 : 0x1000;
            o->mOwnerSlot = f.slot;
            o->PlaceAtCarrier(depth, up, 0);
            o->mPos.z = p->mPos.z;
            return 1;
        }
        const BOOL thrown = (o->mThrowRequestBits & REACTIVE_THROW_REQUEST_SLIDE_AFTER) != 0;
        o->mThrowRequestBits &= ~(1 | REACTIVE_THROW_REQUEST_SLIDE_AFTER);
        o->mFacing = p != NULL ? p->mFacing : o->mFacing;
        f.how = ICE_SLIDES, f.dir = o->mFacing == FACING_RIGHT ? 1 : -1, f.since = s.steps;
        f.speed = thrown ? ICE_SPEED : 0, f.fall = 0;
        o->mVelocity.x = o->mVelocity.y = o->mVelocity.z = 0;
        if (o->RefreshSideContactAndIsCenterSolid()) {      // against a wall there is no room for it
            break_ice(i, f.slot, f.dir > 0);
            return 1;
        }
    }
    if (f.how != ICE_SLIDES) return 0;
    f.fall = f.fall - 0x300 < ICE_FALL ? ICE_FALL : f.fall - 0x300;
    o->mVelocity.x = f.dir * f.speed, o->mVelocity.y = f.fall;
    o->mPos.x += o->mVelocity.x, o->mPos.y += o->mVelocity.y;
    o->RefreshSurfaceVelocity();
    o->mMainTileContact.RefreshContactFlags(o->mMainTileContact.mContactFlags);
    o->RefreshSideContactsByMove();
    const u32 contact = o->mMainTileContact.mContactFlags;
    if ((contact & TILE_CONTACT_TOP_MASK) != 0) f.fall = 0;
    if (f.speed != 0 && ((contact & (TILE_CONTACT_SIDE_RIGHT_MASK << (f.dir > 0 ? FACING_RIGHT : FACING_LEFT))) != 0 || hits_others(i))) {
        break_ice(i, f.slot, f.dir > 0);
        return 1;
    }
    if (f.speed == 0 && (contact & TILE_CONTACT_TOP_MASK) != 0) f.how = ICE_STANDS, o->mVelocity.y = 0;
    o->RequestEndIfOutOfBounds(0);
    return 0;
}

// Called before the thing would move. Whoever touches it breaks it, or picks it up when he holds the button for running.
int deluxe_frozen(void *thing) {
    if (!deluxe_on) return 0;
    ReactiveObject *o = (ReactiveObject *) thing;
    for (s32 i = 0; i < THINGS; i++) {
        if (s.frozen[i].left == 0 || s.frozen[i].id != o->mId) continue;
        s.frozen[i].seen = s.steps;
        if (carried(i)) return 1;
        const Collider &c = o->mCollider;
        for (s32 slot = 0; slot < players_now(); slot++) {
            SlotPlayer *p = GetObjectBySlot(slot);
            if (p == NULL || p->mActionsBlocked) continue;
            const s32 dx = p->mPos.x - (o->mPos.x + c.mParams.mOffsetX), dy = p->mPos.y + 12 * PIXEL - (o->mPos.y + c.mParams.mOffsetY);
            const s32 wide = c.mParams.mHalfWidth + 9 * PIXEL, high = c.mParams.mHalfHeight + 14 * PIXEL;
            if (dx < -wide || dx > wide || dy < -high || dy > high) continue;
            if (s.frozen[i].how == ICE_SLIDES && slot == s.frozen[i].slot && (s32) s.steps - s.frozen[i].since < ICE_SAFE) continue;
            if (s.frozen[i].how == ICE_STANDS && dy <= c.mParams.mHalfHeight && p->TryCarryObject(o)) {
                s.frozen[i].how = ICE_HELD, s.frozen[i].slot = slot;
                o->SetOwnerSlot(slot);
                return 1;
            }
            if (dy > c.mParams.mHalfHeight && p->mVelocity.y < 0) p->mVelocity.y = 0x3000;  // a small hop off the ice
            break_ice(i, slot, dx > 0);
            return 0;
        }
        if (--s.frozen[i].left == 0) {
            free_thing(i);
            sound(SOUND_THAW, 0, EXTRA_ICE);
            return 0;
        }
        return 1;
    }
    return 0;
}

// ---------------------------------------------------------------- every step
// Ends a move that is over, and holds the acorn to a wall: whoever pushes against it falls hardly at all, for a while.
static void watch_move(SlotPlayer *p, int slot) {
    auto &e = s.player[slot];
    const BOOL ground = (p->mContactFlags & (SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED | SLOT_PLAYER_CONTACT_CENTER_UNDER_SURFACE)) != 0;
    if (ground) e.cling = 0;
    if (e.power == EXTRA_ACORN && p->mCurrentFunc == &SlotPlayer::AdvanceWallSlide) {
        const BOOL pushes = p->mFacing == FACING_RIGHT ? p->IsRightKeyDown() : p->IsLeftKeyDown();
        // He leans on the wall a little: where it is gone, he moves, and falls.
        const s32 lean = p->mFacing == FACING_RIGHT ? 0x800 : -0x800, moved = p->mPos.x - e.wall_x;
        const BOOL gone = e.move == MOVE_CLING && (lean > 0 ? moved >= 0x700 : moved <= -0x700);
        if (pushes && !gone && e.cling < CLING_STEPS) {
            e.cling++;
            e.used = 0;                 // from a wall there is a new push
            p->mVelocity.y = -1;        // still falling for the game: 0 would let go of the wall
            p->mVerticalAcceleration = 0;
            p->mMoveSpeed = lean;
            e.wall_x = p->mPos.x;
            (lean > 0 ? p->mWallJumpRightTimer : p->mWallJumpLeftTimer) = SLOT_PLAYER_WALL_JUMP_FRAMES;
            begin(slot, MOVE_CLING);
            return;
        }
        if (e.move == MOVE_CLING) p->mVerticalAcceleration = *p->mVerticalAccelerationTable;  // now it slides
    }
    if (e.move == MOVE_CLING && p->mCurrentFunc == &SlotPlayer::AdvanceWallJump) {
        e.cling = 0;
        sound(SOUND_WALL_JUMP, slot, EXTRA_ACORN);
    }
    if (e.power == EXTRA_ACORN && (e.move == MOVE_PUSH || e.move == MOVE_ROLL) && p->mCurrentFunc == &SlotPlayer::AdvanceFall && !ground) {
        const s32 steps = (s32) s.steps - e.since, limit = PUSH_SPEED + steps * 0x1c;
        if (steps < 60 && p->mMoveSpeed > limit) p->mMoveSpeed = limit;
        if (steps < 60 && p->mMoveSpeed < -limit) p->mMoveSpeed = -limit;
        if (e.move == MOVE_ROLL) {
            if (steps >= ROLL_STEPS && p->IsJumpKeyDown()) begin(slot, MOVE_NONE);  // else he stays rolled up until he lands
            return;
        }
        const s32 up = steps < PUSH_FULL ? ACORN_PUSH : ACORN_PUSH - (steps - PUSH_FULL) * 0x200;
        if (up <= 0 || (p->mContactFlags & SLOT_PLAYER_CONTACT_POSITIVE_Y_BLOCKED) != 0) begin(slot, MOVE_ROLL);
        else p->mVelocity.y = up;
        return;
    }
    const BOOL spins = (p->mMotionFlags & PLAYER_FLAG_SPIN_JUMP) != 0, falls = p->mCurrentFunc == &SlotPlayer::AdvanceFall;
    if (e.power == EXTRA_PROPELLER && spins && e.used && !ground) {
        if ((p->mActionFlags & PLAYER_FLAG_SPIN_JUMP_DIVING) != 0) begin(slot, MOVE_DRILL);
        else if (p->mVelocity.y > 0) begin(slot, MOVE_FLY);
        else begin(slot, MOVE_FLOAT);
    } else if (e.power == EXTRA_ACORN && falls && !ground && (e.move == MOVE_GLIDE || e.move == MOVE_SAIL) && p->IsJumpKeyDown() && p->mVelocity.y <= 0) {
    } else {
        begin(slot, MOVE_NONE);
    }
}

void deluxe_step(int slot) {
    if (!deluxe_on) return;
    if (slot == 0) s.steps++, deluxe_pictures_step();
    if (SlotPlayer *p = GetObjectBySlot(slot)) {
        auto &e = s.player[slot];
        const BOOL wears = p->mPower == SLOT_PLAYER_STATE_POWER_PROJECTILE || p->mRequestedPower == SLOT_PLAYER_STATE_POWER_PROJECTILE;
        if (!wears) {
            if (e.wore) e.power = EXTRA_NONE;
            e.used = 0;
        } else if ((p->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED) != 0) {
            e.used = 0;
        }
        e.wore = wears;
        if (wears) watch_move(p, slot);
        else begin(slot, MOVE_NONE);
        if (e.rest > 0) e.rest--;
        if ((p->mContactFlags & (SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED | SLOT_PLAYER_CONTACT_CENTER_UNDER_SURFACE)) != 0 || p->mCurrentFunc != &SlotPlayer::AdvanceFall) e.spin = 0;
        if (e.spin > 0) {
            if (p->mVelocity.y < SPIN_FALL) p->mVelocity.y = SPIN_FALL;
            p->mRotation.mAngleY += (SPIN_STEPS + 1 - e.spin) * (0x10000 / SPIN_STEPS);
            e.spin--;
            begin(slot, MOVE_SPIN);
        }
    }
}

int deluxe_ball_colour(int slot) { return deluxe_power(slot) == EXTRA_ICE ? 3 : 0; }

void deluxe_wear(int slot, int power) {
    SlotPlayer *p = GetObjectBySlot(slot);
    if (!deluxe_on || p == NULL || p->mActionsBlocked) return;
    if (p->mPower == SLOT_PLAYER_STATE_POWER_PROJECTILE || p->TryRequestAllowedPower(SLOT_PLAYER_STATE_POWER_PROJECTILE)) s.player[slot].power = power;
}

void deluxe_drop(int slot, int power) {
    SlotPlayer *p = GetObjectBySlot(slot);
    if (!deluxe_on || p == NULL) return;
    Vector at = p->mPos;
    const s32 row = s.next_item;
    CreateWithStartValues(PROCESS_KIND_CONTENT_OBJECT, power < 0 ? 0x1089 : 0x89, &at, NULL, NULL, NULL);
    if (power >= 0) s.item[row].power = power;
}

void deluxe_hurt(int slot) {
    if (SlotPlayer *p = GetObjectBySlot(slot)) p->TryRequestPower(1);
}

int deluxe_list(int32_t *out, int max) {
    int n = 0;
    if (!deluxe_on) return 0;
    auto row = [&](s32 what, s32 id, s32 value) {
        if (n < max) out[n * 3] = what, out[n * 3 + 1] = id, out[n * 3 + 2] = value, n++;
    };
    for (s32 slot = 0; slot < players_now(); slot++)
        if (SlotPlayer *p = GetObjectBySlot(slot)) row(0, (s32) p->mId, p->mPower == SLOT_PLAYER_STATE_POWER_PROJECTILE ? s.player[slot].power : 0);
    for (s32 slot = 0; slot < players_now(); slot++) {
        SlotPlayer *p = GetObjectBySlot(slot);
        if (p != NULL && s.player[slot].move != MOVE_NONE) row(3, (s32) p->mId, s.player[slot].move | slot << 4 | (s32) (s.steps - (u32) s.player[slot].since) << 8);
    }
    // On the world map: 0 Mario's figure, 1 Luigi's, 2 and 3 the Toads'. The form he has there, and + 256 * the suit
    if (gCurrentKind == 9)
        for (s32 figure = 0; figure < players_now(); figure++) {
            const s32 slot = !coop_campaign() ? 0 : figure < 2 ? figure ^ (s32) (gCharacterIndex & 1) : figure, form = GetSlotPower(slot);
            row(5, figure, form | (form == SLOT_PLAYER_STATE_POWER_PROJECTILE ? s.player[slot].power << 8 : 0));
        }
    for (s32 i = 0; i < SOUNDS; i++)
        if (s.sound[i].what != 0 && s.steps - s.sound[i].step < 30) row(4, s.sound[i].what, (s32) (s.steps - s.sound[i].step));
    for (s32 i = 0; i < THINGS; i++)
        if (s.item[i].id != 0) row(1, (s32) s.item[i].id, s.item[i].power);
    for (s32 i = 0; i < THINGS; i++)
        if (s.frozen[i].left != 0 && s.frozen[i].seen + 4 >= s.steps) row(2, (s32) s.frozen[i].id, s.frozen[i].left);
    return n;
}
