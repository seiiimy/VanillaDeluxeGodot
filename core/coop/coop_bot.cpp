// A simple player for tests: runs right, jumps over enemies, walls and holes. Not used by the game.
#include "coop.h"
#include "main/smoothed_value.h"
#include "platform.h"
#include "types.h"
#include "autoload_2/object_lists.h"
#include "autoload_2/process_kinds.h"
#include "main/display_and_geometry_init.h"
#include "main/process_lists.h"
#include "main/save_blocks.h"
#include "main/remembered_game_state.h"
#include "main/course_entries.h"
#include "main/course_table.h"
#include "main/set_next_and_loaded_object_id.h"
#include "main/slot_players.h"
#include "ov000/collider.h"
#include "ov000/course_scene.h"
#include "ov000/world_object.h"
#include "autoload_3/course_tables_rect_entries.h"
#include "autoload_3/slot_and_material_texture_state.h"
#include "ov000/reactive_object.h"
#include "ov000/tile_map_view_ov000.h"
#include "ov010/slot_player.h"

// What the test players remember lies in memory of the test program, not in the game's: saved states must not hold it.
struct BotMemory {
    struct { s32 x, stuck, hold; } bot[COOP_MAX_PLAYERS];
    struct { s32 hold, rest, wall, was; } grab[COOP_MAX_PLAYERS];
    CoopGrabCount count;
    u32 seen;
    s32 held[COOP_MAX_PLAYERS], safe[COOP_MAX_PLAYERS], inside[COOP_MAX_PLAYERS], nobody, clock, time, still;
    u8 made[4096];      // things of the level list that were made at some time
};
static BotMemory *sMemory;
extern "C" uint32_t coop_bot_memory(void *memory) {
    if (memory) sMemory = (BotMemory *) memory;
    return sizeof(BotMemory);
}
#define sBot (sMemory->bot)
#define sGrab (sMemory->grab)
#define coop_grabs (sMemory->count)

static BOOL solid(s32 x, s32 y) {  // it also looks past the edge of the map
    if (gTilePages[gTileMapView->GetTilePageIndex((u16) (x >> 12), (u16) (-y >> 12))] == NULL) return FALSE;
    const s32 kept = gTileMapView->mTileFlags;  // the game keeps the last answer: a test must not leave a trace
    const BOOL full = GetTileValueAtFixedPos(x, y) != 0;
    gTileMapView->mTileFlags = kept;
    return full;
}

extern "C" uint32_t coop_bot(int player) {
    if (gCurrentKind != 3) return 0;
    SlotPlayer *p = GetObjectBySlot(player);
    if (p == NULL) return 0;
    enum { PX = 0x1000 };
    u32 pad = PADB_RIGHT | PADB_Y;
    if (gTilePages == NULL || gTileMapView == NULL) return 0;  // between two areas
    if (!coop_player_plays(p) || p->mActionsBlocked) return gCourseFrames & 32 ? PADB_A : 0;
    s32 x = p->mPos.x, y = p->mPos.y;
    BOOL ground = (p->mContactFlags & 1) != 0 || p->mVelocity.y == 0;
    sBot[player].stuck = x - sBot[player].x < PX / 2 ? sBot[player].stuck + 1 : 0;
    sBot[player].x = x;
    BOOL jump = sBot[player].stuck > 3;
    BOOL floor = FALSE;
    for (s32 d = 0; d < 6; d++) floor |= solid(x + 28 * PX, y - (8 + d * 16) * PX);
    if (!floor) jump = TRUE;
    for (ObjectLink *link = gExecuteList.mUnk_00; link != NULL; link = link->mNextLink) {
        WorldObject *o = (WorldObject *) link->mOwner;
        if (o->mCategory != 2 || o->mKindNumber == 0x15 || o->mGroup != 2) continue;
        if (o->mKindNumber >= PROCESS_KIND_QUAD_GRID_HAZE && o->mKindNumber <= PROCESS_KIND_QUAD_GRID_TCLOUD_B) continue;  // haze and clouds lie around the shown view: not for this player to jump over
        s32 dx = o->mPos.x - x, dy = o->mPos.y - y;
        if (dx > 0 && dx < 52 * PX && dy < 24 * PX && dy > -28 * PX) jump = TRUE;
    }
    if (sBot[player].hold > 0) {
        sBot[player].hold--;
        pad |= PADB_A;
    } else if (jump && ground) {
        sBot[player].hold = 16 + (sBot[player].stuck > 40 ? 10 : 0);
    }
    if (sBot[player].stuck > 90) pad = (pad & ~PADB_RIGHT) | PADB_LEFT;
    if (sBot[player].stuck > 130) sBot[player].stuck = 0;
    return pad;
}

// ---------------------------------------------------------------- two who pick each other up all the time
static uint32_t dice(uint32_t v) {
    v = (v ^ v >> 15) * 0x2c1b3c6du;
    v = (v ^ v >> 12) * 0x297a2d39u;
    return v ^ v >> 15;
}

// Runs to the other one, presses the run button beside him, carries him for a while, lets go. Mostly to the right.
extern "C" uint32_t coop_bot_grab(int player, uint32_t seed) {
    if (gCurrentKind != 3) return 0;
    SlotPlayer *p = GetObjectBySlot(player), *q = GetObjectBySlot(player ^ 1);
    for (s32 i = 0; coop_players > 2 && p != NULL && i < coop_players; i++) {  // the nearest one
        SlotPlayer *o = GetObjectBySlot(i);
        if (i == player || o == NULL || !coop_player_plays(o)) continue;
        if (q == NULL || q == p || __builtin_abs(o->mPos.x - p->mPos.x) < __builtin_abs(q->mPos.x - p->mPos.x)) q = o;
    }
    if (p == NULL || q == NULL) return 0;
    uint32_t r = dice(seed * 77 + player * 1013 + gCourseFrames / 12), pad = 0;
    auto &g = sGrab[player];
    if (!coop_player_plays(p)) return gCourseFrames & 32 ? PADB_A : 0;
    if (coop_player_carried(p)) return r % 23 == 0 ? PADB_A : 0;
    if (p->mLinkedObject != NULL) {
        if (g.hold == 0) g.hold = 10 + r % 90;
        if (--g.hold == 0) return (r >> 8) % 4 == 0 ? PADB_DOWN : 0;  // lets go
        pad = PADB_Y | (r % 5 ? PADB_RIGHT : PADB_LEFT);
        if ((r >> 4) % 3 == 0) pad |= PADB_A;
        if ((r >> 6) % 11 == 0) pad |= PADB_DOWN;
        return pad;
    }
    g.hold = 0;
    s32 dx = q->mPos.x - p->mPos.x;
    if (r % 4 == 0) pad = coop_bot(player);
    else pad = dx > 0 ? PADB_RIGHT : PADB_LEFT;
    if (dx > -0x18000 && dx < 0x18000 && (gCourseFrames + player * 5) % 10 < 5) pad |= PADB_Y;
    if ((r >> 5) % 6 == 0) pad |= PADB_A;
    return pad;
}

// After each step: counts, and whether somebody has been inside a wall for half a second.
extern "C" void coop_bot_check(void) {
    u32 &seen = sMemory->seen;  // only while the level runs: before and after it there is no tile map
    // The clock of the level turns the coins and moves the sparkles. It must not stand while somebody plays.
    BOOL somebody = FALSE;
    for (s32 i = 0; gCurrentKind == 3 && i < coop_players; i++) somebody |= GetObjectBySlot(i) != NULL && coop_player_plays(GetObjectBySlot(i));
    const BOOL stands = somebody && gCourseFrames >= 60 && (gExecuteBlockedMask & 0x26) != 0 && gMenuOpen == 0 && (gCourseEndFlags & COURSE_END_SLOT_BITS) == 0;
    sMemory->still = stands ? sMemory->still + 1 : 0;
    if (sMemory->still > coop_grabs.still) coop_grabs.still = sMemory->still;
    const BOOL runs = gCurrentKind == 3 && gCourseFrames >= 60 && gCourseFrames != seen;
    seen = gCourseFrames;
    if (!runs) return;
    BOOL any = FALSE;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        const BOOL plays = p != NULL && coop_player_plays(p);
        any |= plays;
        sMemory->held[i] = plays && p->mActionsBlocked ? sMemory->held[i] + 1 : 0;
        if (sMemory->held[i] > coop_grabs.held) coop_grabs.held = sMemory->held[i];
        const s32 why = !plays || p->mActionsBlocked || coop_player_carried(p) || gInvincibleTimers[i] != 0 || p->mPower == SLOT_PLAYER_STATE_POWER_GIANT ? 0 :
            (p->mCollider.mDisabledBits != 0) | (p->mInvulnerableTimer != 0) << 1 | (p->mSecondInvulnerableTimer != 0) << 2 | ((p->mStatusFlags & PLAYER_FLAG_NO_DAMAGE) != 0) << 3 |
            (p->mPower != p->mRequestedPower) << 4 | (p->mPowerChangeState != 0) << 5 | (p->mKind == SLOT_PLAYER_KIND_KNOCK_BACK_OR_E_SHOCK || p->mKind == SLOT_PLAYER_KIND_DEATH) << 6 |
            ((p->mStatusFlags & PLAYER_FLAG_ROUND_WON) != 0) << 7 | ((p->mActionFlags & PLAYER_FLAG_SLIPPING) != 0) << 8;
        sMemory->safe[i] = why ? sMemory->safe[i] + 1 : 0;
        if (sMemory->safe[i] > coop_grabs.safe) coop_grabs.safe = sMemory->safe[i], coop_grabs.safe_why = why, coop_grabs.safe_who = i + 1, coop_grabs.safe_frame = gCourseFrames;
        s32 kind = 0;
        if (why == 0 && plays && !p->mActionsBlocked && !coop_player_carried(p) && gInvincibleTimers[i] == 0 && p->mPower != SLOT_PLAYER_STATE_POWER_GIANT)
            for (ObjectLink *link = gExecuteList.mUnk_00; link != NULL && kind == 0; link = link->mNextLink) {
                WorldObject *o = (WorldObject *) link->mOwner;
                if (o->mCategory != 2 || o->mGroup != 2 || o->mKindNumber < 0x53 || o->mKindNumber > 0x60) continue;  // Goombas, Koopas and the like
                ReactiveObject *e = (ReactiveObject *) o;
                if (e->mCollider.mParams.mContactCallback == NULL || e->mCollider.mDisabledBits != 0 || o->mKindNumber == 0x5e || o->mVelocity.x == 0) continue;  // a shell that lies there and a squashed one do nothing
                if (e->mCollider.mPrev == NULL && gColliderHead != &e->mCollider) continue;       // squashed
                const s32 dx = o->mPos.x - p->mPos.x, dy = o->mPos.y - p->mPos.y;
                if (dx > -6 * 0x1000 && dx < 6 * 0x1000 && dy > -8 * 0x1000 && dy < 12 * 0x1000) kind = o->mKindNumber;
            }
        sMemory->inside[i] = kind ? sMemory->inside[i] + 1 : 0;
        if (sMemory->inside[i] > coop_grabs.inside) coop_grabs.inside = sMemory->inside[i], coop_grabs.inside_who = i + 1, coop_grabs.inside_kind = kind, coop_grabs.inside_frame = gCourseFrames;
    }
    sMemory->nobody = any ? 0 : sMemory->nobody + 1;
    if (sMemory->nobody > coop_grabs.nobody) coop_grabs.nobody = sMemory->nobody;
    sMemory->clock = sMemory->time == gTimeRemaining ? sMemory->clock + 1 : 0;
    sMemory->time = gTimeRemaining;
    if (sMemory->clock > coop_grabs.clock) coop_grabs.clock = sMemory->clock;
    const s32 answer = gTileMapView->mTileFlags;  // the game remembers the last tile it was asked for: not one that only this test wanted
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p == NULL) continue;
        auto &g = sGrab[i];
        s32 carried = coop_player_carried(p);
        if (carried && !g.was) coop_grabs.picked++;
        if (!carried && g.was) coop_grabs.released++;
        g.was = carried;
        BOOL in = coop_player_plays(p) && !carried && !p->mActionsBlocked && GetTileValueAtFixedPos(p->mPos.x, p->mPos.y + 0x8000) != 0 && GetTileValueAtFixedPos(p->mPos.x, p->mPos.y + 0x11000) != 0;
        g.wall = in ? g.wall + 1 : 0;
        if (g.wall == 30) coop_grabs.walls++, coop_grabs.x = p->mPos.x >> 12, coop_grabs.y = p->mPos.y >> 12, coop_grabs.frame = gCourseFrames;
    }
    gTileMapView->mTileFlags = answer;
}

void SetFlatItemIndexAndEntryId(u8 entryId, s32 itemHandle);
u32 StopSeqAndRequestEntryFadeOut(void);
extern "C" int coop_bot_area(void) {
    s32 item = -1;
    return gCurrentKind == 3 && SplitFlatItemIndex(gCurrentFlatItemIndex, NULL, NULL, &item) ? item : -1;
}
extern "C" int coop_bot_go(int area, int entry) {
    if (coop_bot_area() == area) return 0;  // no door loads the area it is in: the game's tables are gone by then
    SetFlatItemIndexAndEntryId((u8) entry, area + 1);
    StopSeqAndRequestEntryFadeOut();
    return 1;
}
extern "C" int coop_bot_kill(int slot) {
    SlotPlayer *p = gCurrentKind == 3 ? GetObjectBySlot(slot) : NULL;
    if (p == NULL || !coop_player_plays(p)) return 0;
    p->SetActionFunc(&SlotPlayer::AdvanceDeath, 0);
    return 1;
}
// Here he stands, in whatever room this place is
extern "C" void coop_bot_place(int slot, int x, int y) {
    SlotPlayer *p = gCurrentKind == 3 ? GetObjectBySlot(slot) : NULL;
    if (p != NULL && coop_player_plays(p)) p->mPos.x = x << 12, p->mPos.y = -(y << 12), p->mVelocity.x = p->mVelocity.y = p->mMoveSpeed = 0;
}
// The switch of World 8 that turns the room over
extern "C" void coop_bot_red_coins(void) { for (s32 i = 0; i < 8; i++) gRedCoinCounts[i] = 7; }
extern "C" void coop_bot_flag(int flag) { gFlags ^= 1ull << (flag - 1); }
extern "C" void coop_bot_turn(void) { gFlags ^= 1ull << 35; }
// 0 it stands as in the level file, 1 turned over, 2 it is turning. -1: here nothing can be turned
extern "C" int coop_bot_turned(void) {
    if (gCurrentKind != 3 || gTileMapView->mBg2Screens[0].mScreenIndex != BG2_SCREEN_INDEX_MIRRORED) return -1;
    return gMirrorTransitionState != 0 ? 2 : gTileMapView->mMirrorWidth != 0;
}

extern "C" void coop_bot_hurry(void) { if (gCurrentKind == 3) gTimeRemaining = 0x1000; }
extern "C" void coop_bot_stop(void) { if (gCurrentKind == 3) gCourseSceneFlags |= 3; }
extern "C" int coop_bot_stopped(void) { return gCurrentKind == 3 ? gExecuteBlockedMask : 0; }
extern "C" void coop_bot_power(int power) {
    gSaveCache.mPower = power;
    for (s32 i = 0; i < coop_players; i++) SetSlotPower(i, (s8) power);
}

// --created: thing i of the level list. -1 = the list ends, 1 = it was there at some time. Call it in every step for what is there now
extern "C" int coop_bot_created(int i, int *what) {
    if (gCurrentKind != 3 || gCourseTables[6].mObjectEntries == NULL || i >= 4096) return -1;
    const ObjectEntry &e = gCourseTables[6].mObjectEntries[i];
    if (e.mKindIndex == OBJECT_ENTRY_KIND_INDEX_LIST_END) return -1;
    what[0] = e.mKindIndex, what[1] = e.mTileX, what[2] = e.mTileY;
    return sMemory->made[i] |= gEntryFlagTable[i] & 1;
}

extern "C" const CoopGrabCount *coop_bot_count(void) { return &coop_grabs; }
