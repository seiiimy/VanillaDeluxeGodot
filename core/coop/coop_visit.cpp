// Visitors in a running game, see visit.h and docs/QUICKPLAY.md.
#include "coop.h"
#include "visit.h"
#include "deluxe.h"
#include "platform.h"
#include "types.h"
#include "ov010/slot_player_pch.h"
#include "main/slot_players.h"
#include "story_checkpoint.h"
#include "main/slot_input.h"
#include "ov010/slot_player.h"
#include "ov010/slot_player_value_tables.h"
#include "ov011/slot_player_facing_power_acceleration.h"
#include "autoload_3/sound_request_state_and_build_time_text.h"
#include "autoload_3/course_and_remembered_game_state.h"
#include "autoload_3/course_node_bits.h"
#include "autoload_3/root_list_and_random_state.h"
#include "autoload_3/slot_and_material_texture_state.h"
#include "autoload_2/approach_target_values.h"
#include "autoload_2/process_create_delete.h"
#include "autoload_2/process_kinds.h"
#include "main/connection_callback_queue.h"
#include "main/display_and_geometry_init.h"
#include "main/input_repeat.h"
#include "main/random_init_from_ticks.h"
#include "main/course_table.h"
#include "main/remembered_game_state.h"
#include "main/screen_transition_process.h"
#include "main/save_blocks.h"
#include "main/set_next_and_loaded_object_id.h"
#include "main/sound_ids.h"
#include "main/sound_requests.h"
#include "main/wireless_connection_stages.h"
#include "ov000/camera_process.h"
#include "ov000/course_scene.h"
#include "ov000/tile_map_view_ov000.h"
#include "ov008/common.h"
#include "ov008/world_map_scene.h"
#include "ov010/slot_zoom.h"
#include "ov011/slot_player_state.h"
#include "ov011/common.h"
#include "ov008/world_map_scene.h"

extern "C" void core_ask_restart(void);
extern s32 gNextProcessId;
extern u8 gRevealSetIndices[4];
extern SavedGameState gSavedGameState;
extern "C" {
void *memcpy(void *dst, const void *src, __SIZE_TYPE__ size);
void *memset(void *dst, int value, __SIZE_TYPE__ size);
}

enum { SCENE_LEVEL = 3, SCENE_MAP = 9, SCENE_CARD = 13, PLACES = COOP_MAX_PLAYERS, PIXEL = 0x1000, HIT_SAFE = 90, HIT_SPEED = 0x1000, FLOATS_AWAY = 50, EVERYBODY = (1 << COOP_MAX_PLAYERS) - 1 };
enum { MOST_SCORE = 99999999 };
enum { START_MAGIC = 0x31545356, START_VERSION = 3, START_NEWER = 5 };       // "VST1"

// Everything that counts when a scene begins and nothing of a level is left. Plain numbers, no addresses: visit_check looks at each of them.
struct VisitStart {
    u32 mMagic, mVersion, mSize;
    u32 mStep;                       // hw_frame: the numbers of the steps go on
    u32 mOpen, mPlayers;             // mOpen 0: back to the original for one player
    u32 mHere, mRival, mLead;        // bits of the places
    u32 mDeluxe, mCharacter, mFile;
    u32 mScene, mParam;              // which one is created
    u32 mGroup, mSubgroup, mItem;    // the level of a card
    u32 mEntry, mSetupBits;
    u32 mRandoms[5], mExchangeSeed, mTurn, mNextId;
    u32 mSceneFlags;
    u8 mReveal[4];
    u32 mMapValue, mNodeBits, mNodeKind, mCourseSetup, mProgress, mLayout, mSound;
    s32 mCourseFrames, mCourseSceneFrames, mTime;      // of the last level: they stay until the next one
    u16 mDown[PLACES], mRepeat[PLACES];   // buttons that are held: they are no new presses
    u8 mRememberedCourse, mRememberedWorld, mRememberedSet, mRememberedBits, mPendingBits, mCoinBits, mWatch, mWatchMode;
    u8 mTries[PLACES];
    s32 mLives[PLACES], mCoins[PLACES], mScore[PLACES], mPower[PLACES], mStored[PLACES];
    u32 mExtra[2 * PLACES + 1];      // Deluxe mode
    u8 mWho[PLACES], mAsked[PLACES]; // coop_who and coop_who_asked: who is who
    SavedGameState mSaved;
    SlotSaveBlock mFileData;         // the file as the game would save it now
};

extern "C" {

int visit_on;
void (*visit_looks)(int when);
int visit_keeps;
static VisitStart sStart;
// Frozen with sStart. A late join replays from the scene boundary, so it
// must not inherit a checkpoint taken later in the live course.
static newer::VisitMidpoint sStartFlag;
static s32 sWaits;                   // the game starts anew from sStart
static s32 sFills;                   // its first scene is still to come
static s32 sAnew;                    // it is created now
static s32 sStarted;                 // this game began from sStart
static s32 sStarts;
static u32 sOpen, sHere, sRival, sLead;  // the bits of this step
static s32 sTries[PLACES];
static s32 sFought, sEnded;          // a rival has been in this level; how it ended
static s32 sSafe[PLACES];            // steps in which nobody of the other side can hit him
static s32 sLeft[PLACES];            // steps since he has left: he floats away

// ---------------------------------------------------------------- who is there
int visit_here(int slot) { return !visit_on || (slot >= 0 && slot < PLACES && (sHere >> slot & 1) != 0); }
int visit_leads(int slot) { return !visit_on || (slot >= 0 && slot < PLACES && (sHere & sLead) >> slot & 1); }
int visit_nobody(int slot) { return visit_on && sHere != 0 && slot >= 0 && slot < PLACES && (sHere >> slot & 1) == 0; }
int visit_guest(int slot) { return visit_on && slot >= 0 && slot < PLACES && (sHere & ~sLead) >> slot & 1; }
int visit_rival(int slot) { return visit_guest(slot) && (sRival >> slot & 1) != 0; }
int visit_joins(int slot) { return !visit_on || (visit_here(slot) && !visit_rival(slot)); }
int visit_alone(void) { return visit_on && (sHere & (sHere - 1)) == 0; }
int visit_first(void) {
    if (!visit_on) return 0;
    for (s32 i = 0; i < PLACES; i++) if (visit_leads(i)) return i;
    for (s32 i = 0; i < PLACES; i++) if (visit_here(i) && !visit_rival(i)) return i;
    for (s32 i = 0; i < PLACES; i++) if (visit_here(i)) return i;
    return 0;
}

static s32 rival_slot(void) {
    for (s32 i = 0; visit_on && i < PLACES; i++) if (visit_rival(i)) return i;
    return -1;
}
int visit_fight(int *tries, int *ended) {
    const s32 r = rival_slot();
    *tries = r >= 0 ? sTries[r] : 0;
    *ended = sEnded;
    return r;
}

void visit_reset(void) {             // the console starts: hw_boot. A restart fills in what goes on
    visit_on = 0;
    sOpen = sHere = sRival = sLead = 0;
    sFills = sStarted = sAnew = 0;
    sFought = sEnded = 0;
    for (s32 i = 0; i < PLACES; i++) sTries[i] = 0, sSafe[i] = 0, sLeft[i] = 0;
}

// Somebody has just come: he has what everybody begins with. Whose progress does not count has a purse of his own
static void outfit(s32 slot) {
    SetSlotPower(slot, 0);
    SetSlotStoredPower(slot, 1);
    sTries[slot] = RIVAL_TRIES;
    if (visit_leads(slot)) return;
    SetCoinCount(slot, 0);
    SetScore(slot, 0);
    SetLivesRemaining(slot, visit_rival(slot) ? RIVAL_TRIES : 99);
}

uint32_t visit_who_bits_of(int brother, int place, int figure) {
    if (figure < 0 || figure > 3 || (u32) place >= PLACES) return 0;
    const s32 at = figure < 2 ? (figure ^ brother) & 1 : figure;       // where he stands in the usual order
    return (u32) ((at - place) & 3) << VISIT_WHO_SHIFT;
}
uint32_t visit_who_bits(int place, int figure) { return visit_who_bits_of(gCharacterIndex & 1, place, figure); }
int visit_brother(void) { return gCharacterIndex & 1; }

void visit_input(const u32 pad[4]) {
    u32 here = 0, rival = 0, lead = 0;
    sOpen = 0;
    for (s32 i = 0; i < PLACES; i++) {
        if ((pad[i] & VISIT_HERE) == 0) continue;
        here |= 1 << i;
        rival |= (pad[i] & VISIT_RIVAL) != 0 ? 1 << i : 0;
        lead |= (pad[i] & VISIT_LEADS) != 0 ? 1 << i : 0;
        sOpen |= (pad[i] & VISIT_OPEN) != 0;
    }
    const u32 came = here & ~sHere, gone = sHere & ~here;
    sHere = here, sRival = rival, sLead = lead;
    // Who everybody would like to be: when he comes, and when he asks for somebody else. A Toad is one at once, a brother from the next level on
    for (s32 i = 0; visit_on && i < PLACES; i++) {
        const u32 asked = pad[i] >> VISIT_WHO_SHIFT & 3;
        if ((here >> i & 1) != 0 && ((came >> i & 1) != 0 || asked != coop_who_asked[i])) coop_who_wish(i, asked, here);
    }
    if (!visit_on || (came | gone) == 0) return;
    // A live join on the map can retain that position immediately. No
    // previous clear or coin is an award for the arriving player.
    if (gCurrentKind == SCENE_MAP && Story::visit_event() && (came & (Story::visit_event()->seats | Story::visit_event()->partners)))
        Story::visit_map(gSaveCache);
    for (s32 i = 0; i < PLACES; i++) {
        SlotPlayer *p = gCurrentKind == SCENE_LEVEL ? GetObjectBySlot(i) : NULL;
        if ((came >> i & 1) != 0) {
            outfit(i);
            sLeft[i] = 0;
            if (p == NULL) continue;
            SetDeathStarted(i, 0);
            p->mLifeRemoved = 0;
            p->SetActionFunc(&SlotPlayer::AdvanceCoopReturn, 0);      // he floats in
        }
        if ((gone >> i & 1) != 0 && p != NULL) {
            sLeft[i] = coop_player_plays(p) && (gCourseEndFlags & COURSE_END_SLOT_BITS) == 0 ? 1 : 0;       // he floats away, when he was to be seen
            if (p->mActionFunc != &SlotPlayer::AdvanceVisitAway) p->SetActionFunc(&SlotPlayer::AdvanceVisitAway, 0);
        }
    }
}

// Nobody plays this one: he is not to be seen, touches nothing, and is where the first one is, so that every part of the level that counts
// players finds him in the same place. Whoever has just left goes up and out of the picture first, as he came.
BOOL SlotPlayer::AdvanceVisitAway(s32 unused) {
    SlotPlayer *host = GetObjectBySlot(visit_first());
    switch (mActionFuncStep) {
        case -1:
            mActionFlags &= ~PLAYER_FLAG_HIDDEN;
            break;
        case 0: {
            mActionFuncStep++;
            UnlinkObjectIfLinked();
            mLifeRemoved = 0;
            gDeathStartedForScroll[mOwnerSlot] = 0;
            SetDeathStarted(mOwnerSlot, 0);
            s32 argument = 0;
            SetCurrentFunc(0, 0);
            SetCurrentFunc(&SlotPlayer::AdvanceGroundMove, (s32) &argument);
            ResetState();
            BlockActions();
            gInvincibleTimers[mOwnerSlot] = 0;
            gIsSoundRequestSkippedForSlot[mOwnerSlot] = 1;
            StartAnm(sLeft[mOwnerSlot] != 0 ? PLAYER_ANIMATION_JUMPED : PLAYER_ANIMATION_WAIT, 1, 0, 0x1000, 0);
        }
            // FALLTHROUGH
        default:
            if (sLeft[mOwnerSlot] > 0 && sLeft[mOwnerSlot] < FLOATS_AWAY) {
                s32 speed = sLeft[mOwnerSlot] * 0x180;
                if (speed > 0x3000) speed = 0x3000;
                if (++sLeft[mOwnerSlot] & 4) mActionFlags |= PLAYER_FLAG_HIDDEN;
                else mActionFlags &= ~PLAYER_FLAG_HIDDEN;
                mPos.y += speed;
                mPos.z = 0x100000;
                mVelocity.x = mVelocity.y = 0;
                mMoveSpeed = mTargetSpeed = 0;
                mInvulnerableTimer = 2;
                AdvanceAnimation();
                break;
            }
            sLeft[mOwnerSlot] = 0;
            mActionFlags |= PLAYER_FLAG_HIDDEN;
            mPos.z = 0x100000;       // in front of everything: nothing of the level is there
            if (host != NULL && host != this) mPos.x = host->mPos.x, mPos.y = host->mPos.y, mContainingRectId = host->mContainingRectId;
            mVelocity.x = mVelocity.y = 0;
            mMoveSpeed = mTargetSpeed = 0;
            mInvulnerableTimer = 2;
            break;
    }
    return TRUE;
}

// A level begins: an empty place is away from the first step on. It was so only after its first turn, and while the picture opened a Toad stood
// beside a host who plays alone
void visit_created(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    if (!visit_nobody(p->mOwnerSlot)) return;
    sLeft[p->mOwnerSlot] = 0;
    p->SetActionFunc(&SlotPlayer::AdvanceVisitAway, 0);
}

int visit_after_player(void *player) {
    SlotPlayer *p = (SlotPlayer *) player;
    const s32 slot = p->mOwnerSlot;
    if (!visit_on) return 0;
    if (sSafe[slot] > 0) sSafe[slot]--;
    if (slot == 0) {
        // While the host is alone everything stands still when he changes, as in the original
        if (visit_alone()) gCourseSetupFlags |= 0x10;
        else gCourseSetupFlags &= ~0x10;
        const s32 r = rival_slot();
        if (r >= 0) sFought = 1;
        if (sFought && sEnded == 0) {
            if ((gCourseEndFlags & COURSE_END_SLOT_BITS) != 0 || (r >= 0 && sTries[r] <= 0)) sEnded = 1;
            else if (r >= 0 && IsDeathStarted(visit_first()) && !coop_others_play(visit_first())) sEnded = 2;
        }
    }
    if (visit_here(slot) && !(visit_rival(slot) && sTries[slot] <= 0)) return 0;
    if (p->mActionFunc != &SlotPlayer::AdvanceVisitAway) p->SetActionFunc(&SlotPlayer::AdvanceVisitAway, 0);
    return 1;
}

// ---------------------------------------------------------------- rivals
int visit_spares(int slot) { return visit_on && visit_leads(slot) && rival_slot() >= 0; }

// The rival has lost a try: he goes up into his bubble and comes back, as often as he has tries.
static void knock_out(SlotPlayer *p) {
    const s32 slot = p->mOwnerSlot;
    sTries[slot]--;
    SetLivesRemaining(slot, sTries[slot] > 0 ? sTries[slot] : 0);
    StartSoundId(SE_EMY_KAME_KERU, &p->mPos);
    p->UnlinkObjectIfLinked();
    p->SetActionFunc(sTries[slot] > 0 ? &SlotPlayer::AdvanceCoopReturn : &SlotPlayer::AdvanceVisitAway, 0);
}

static BOOL can_be_hit(SlotPlayer *p) {
    return coop_player_plays(p) && !p->mActionsBlocked && sSafe[p->mOwnerSlot] == 0 && p->mInvulnerableTimer == 0 && p->mSecondInvulnerableTimer == 0 &&
           gInvincibleTimers[p->mOwnerSlot] == 0 && p->mPower != SLOT_PLAYER_STATE_POWER_GIANT && p->mPowerChangeState == 0;
}

// Hit by somebody of the other side. A rival loses one of his tries. The host and his friends lose what they wear; who wears nothing is pushed
// away and stays alive.
static void hit(SlotPlayer *p, s32 from) {
    const s32 slot = p->mOwnerSlot;
    if (!can_be_hit(p)) return;
    sSafe[slot] = HIT_SAFE;
    if (visit_rival(slot)) {
        knock_out(p);
        return;
    }
    if (p->mPower != 0 && p->mPower != SLOT_PLAYER_STATE_POWER_TINY) {
        p->TryTakeDamage(NULL, 0, 0x4000, 0);
        return;
    }
    s32 speed = from < 0 ? -HIT_SPEED : HIT_SPEED;
    p->ShoveWithSpeedX(&speed, 0, 1);
}

int visit_contact(void *first, void *second) {
    SlotPlayer *a = (SlotPlayer *) first, *b = (SlotPlayer *) second;
    if (!visit_on || visit_rival(a->mOwnerSlot) == visit_rival(b->mOwnerSlot)) return -1;
    if (!coop_player_plays(a) || !coop_player_plays(b) || a->mActionsBlocked || b->mActionsBlocked || sEnded != 0) return 0;
    if (a->mPos.y < b->mPos.y) a = b, b = (SlotPlayer *) first;  // a is above
    if (a->mPos.y - b->mPos.y > b->mPowerRecord->mHeight / 2 && a->mVelocity.y < 0 && a->mVelocity.y < b->mVelocity.y) {
        a->StartJumpAfterContact(NULL);
        hit(b, b->mPos.x - a->mPos.x);
        return 0;
    }
    return 1;  // side by side they push each other as in Mario vs. Luigi: who runs faster knocks the other one back
}

int visit_ball(int from, int to) {
    if (!visit_on || visit_rival(from) == visit_rival(to)) return 0;
    SlotPlayer *p = GetObjectBySlot(to);
    if (p == NULL || !can_be_hit(p) || sEnded != 0) return 0;
    if (visit_rival(to)) sSafe[to] = HIT_SAFE, knock_out(p);
    else return 1;                                              // the original's rule: he is knocked back
    return 0;
}

// ---------------------------------------------------------------- the start of a part
static void describe(VisitStart *d, u32 kind, u32 param) {
    memset(d, 0, sizeof *d);
    d->mMagic = START_MAGIC, d->mVersion = START_VERSION, d->mSize = sizeof *d;
    d->mStep = hw_frame;
    d->mOpen = sOpen || !visit_alone() || visit_first() != 0;      // who keeps the game on another place than the first cannot go back to the original
    d->mPlayers = d->mOpen ? PLACES : 1;
    d->mHere = sHere, d->mRival = sHere & sRival, d->mLead = sHere & sLead;
    d->mDeluxe = deluxe_on != 0;
    d->mCharacter = gCharacterIndex;
    d->mFile = gSaveCache.mSlotIndexBlock.mSlotIndex;
    d->mScene = kind, d->mParam = param;
    if (kind == SCENE_CARD) {
        ObjectArgumentWord w;
        w.mWord = param;
        d->mGroup = gCurrentGroup, d->mSubgroup = gCurrentSubgroup, d->mItem = gUnreadItemIndex, d->mEntry = w.mFields.mEntryId;
        d->mSetupBits = ((gCourseSetupFlags & 1) != 0 ? 0 : 1) | ((gCourseSetupFlags & 2) != 0 ? 2 : 0);
    }
    d->mRandoms[0] = gCountedRandomState.mStateWord, d->mRandoms[1] = gCountedRandomAdvanceCount, d->mRandoms[2] = gByteExchangeRandomState.mStateWord;
    d->mRandoms[3] = gTickSeededRandomState.mStateWord, d->mRandoms[4] = gParticleRandomState;
    d->mExchangeSeed = gByteExchangeSeed, d->mTurn = gElapsedFrames, d->mNextId = gNextProcessId;
    d->mSceneFlags = gSceneStateFlags;
    for (s32 i = 0; i < 4; i++) d->mReveal[i] = gRevealSetIndices[i];
    d->mMapValue = gWorldMapCreationValue, d->mNodeBits = gCourseNodeBits, d->mNodeKind = gNodeKind, d->mCourseFrames = gCourseFrames, d->mCourseSceneFrames = gCourseSceneFrames, d->mTime = gTimeRemaining, d->mCourseSetup = gCourseSetupFlags, d->mProgress = gRememberedProgress;
    d->mLayout = gButtonLayouts[0], d->mSound = gSaveCache.mSlotIndexBlock.mCaptureOutputLevel;
    d->mRememberedCourse = gRememberedCourseIndex, d->mRememberedWorld = gRememberedWorldIndex, d->mRememberedSet = gIsRememberedGameStateSet;
    d->mRememberedBits = gRememberedLowBits, d->mPendingBits = gPendingCourseLowBits, d->mCoinBits = gUnreadCoinBits;
    d->mWatch = gStuckWatchEnabled, d->mWatchMode = gStuckWatchMode;
    for (s32 i = 0; i < PLACES; i++) {
        d->mTries[i] = sTries[i] > 0 ? sTries[i] : 0;
        d->mDown[i] = gParticipantInputBits[i].mDownBits, d->mRepeat[i] = gRepeatTimers[i];
        d->mLives[i] = gLivesRemaining[i], d->mCoins[i] = gCoinCounts[i], d->mScore[i] = gScores[i];
        d->mPower[i] = GetSlotPower(i), d->mStored[i] = GetSlotStoredPower(i);
    }
    deluxe_keep(d->mExtra);
    for (s32 i = 0; i < PLACES; i++) d->mWho[i] = coop_who[i], d->mAsked[i] = coop_who_asked[i];
    d->mSaved = gSavedGameState;
    d->mFileData = gSaveCache;
    // A file that was changed with a cheat device can hold anything. Others take only what visit_check allows, so such numbers are made right here
    SlotSaveBlock &f = d->mFileData;
    if (f.mScore > MOST_SCORE) f.mScore = MOST_SCORE;
    if (f.mRunningScore > MOST_SCORE) f.mRunningScore = MOST_SCORE;
    if (f.mFirstLowBitTotal > 240) f.mFirstLowBitTotal = 240;
    if (f.mSecondTotal > f.mFirstLowBitTotal) f.mSecondTotal = f.mFirstLowBitTotal;
    if (f.mUnk_3c > 1) f.mUnk_3c = 1;
    for (s32 w = 0; w < 8; w++) f.mWorldFlags.mWords[w] &= 0x1fff;
    if (d->mSaved.mScore > MOST_SCORE) d->mSaved.mScore = MOST_SCORE;
    if (d->mSaved.mRunningScore > MOST_SCORE) d->mSaved.mRunningScore = MOST_SCORE;
}

// Keep the original VST1 payload byte-for-byte for base adventures.
// An expansion start carries its entire local campaign ID and checkpoint in a trailer.
// No ROM data or file path is sent. Old clients reject the unknown size.
enum { CAMPAIGN_ID_BYTES = 64, FLAG_OFFSET = sizeof(VisitStart) + CAMPAIGN_ID_BYTES,
       EXPANSION_BYTES = FLAG_OFFSET + sizeof(sStartFlag) };
static_assert((int)EXPANSION_BYTES <= (int)VISIT_START_MOST);

static bool same_bytes(const u8 *left, const void *data, int count) {
    const u8 *right = static_cast<const u8 *>(data);
    for (int i=0; i<count; ++i) if (left[i] != right[i]) return false;
    return true;
}

static bool expansion_image(const u8 *data, u32 size) {
    return data && size >= 0x8000 && same_bytes(data + 12, "A2DE", 4) &&
           same_bytes(data + 0x1ac, "VDN2", 4);
}

static bool is_node(u32 world, u32 course) { return world < 8 && course < (u32) (u8) gWorldMapTables[world].mNodeCount; }
// A card is always that of the node where the player stands. Course 0 is the Toad House that walks around
static bool is_course_of(const SlotSaveBlock &f, s32 flat) {
    if (hw_level_override[0] >= 0) return true;                 // only in tests
    if (f.mCourseIndex != 0) return gWorldMapTables[f.mWorldIndex].mNodes[f.mCourseIndex].mFlatItemIndex == flat;
    const u8 which = f.mFirstEntryFlags.mFlagsByEntry[f.mWorldIndex][0] & 3;
    return gFlatItemIndexByEntryFlag[which] == flat;
}
static bool matches_checkpoint(const VisitStart &d, const newer::VisitMidpoint &flag) {
    if (!flag.owner) return !(flag.group || flag.subgroup || flag.flat || flag.entry);
    if (flag.owner > 2 || flag.entry > 15 || !d.mRememberedCourse ||
        !is_node(d.mRememberedWorld, d.mRememberedCourse)) return false;
    // The remembered node may differ from the current cursor on the map.
    // A custom restart can target a different area of that same course.
    const int first = gWorldMapTables[d.mRememberedWorld].mNodes[d.mRememberedCourse].mFlatItemIndex;
    s32 group, subgroup;
    return first >= 0 && SplitFlatItemIndex(first, &group, &subgroup, NULL) &&
           group == flag.group && subgroup == flag.subgroup &&
           SplitFlatItemIndex(flag.flat, &group, &subgroup, NULL) &&
           group == flag.group && subgroup == flag.subgroup;
}
int visit_check(const void *start, int size) {
    VisitStart d;
    const bool expansion = size == EXPANSION_BYTES;
    if (!start || (!expansion && size != (int)sizeof d)) return 1;
    memcpy(&d, start, sizeof d);
    if (d.mMagic != START_MAGIC || d.mVersion != (expansion ? START_NEWER : START_VERSION) ||
        d.mSize != (u32)size) return 2;
    if (expansion) {
        if (d.mDeluxe) return 25;
        const u8 *id = static_cast<const u8 *>(start) + sizeof d;
        for (int i=0; i<CAMPAIGN_ID_BYTES; ++i)
            if (!(id[i] >= '0' && id[i] <= '9') && !(id[i] >= 'a' && id[i] <= 'f')) return 25;
        newer::VisitMidpoint flag;
        memcpy(&flag, id + CAMPAIGN_ID_BYTES, sizeof flag);
        if (!matches_checkpoint(d, flag)) return 28;
    }
    if (d.mStep == 0 || d.mStep > 0x7fffffff || d.mOpen > 1 || d.mPlayers < 1 || d.mPlayers > PLACES || d.mHere < 1 || d.mHere > EVERYBODY || (d.mRival & ~d.mHere) != 0 || (d.mLead & ~d.mHere) != 0) return 3;
    if (d.mDeluxe > 1 || d.mCharacter > 1 || d.mFile > 2) return 4;
    if (d.mScene == SCENE_CARD) {
        if (d.mGroup > 9 || d.mSubgroup >= (u32)GetSubgroupCount(d.mGroup) ||
            d.mItem >= (u32)GetItemCount(d.mGroup, d.mSubgroup) || d.mEntry > 255 || d.mSetupBits > 3) return 5;
        const s32 flat = ComputeFlatItemIndex(d.mGroup, d.mSubgroup, d.mItem);
        if (flat < 0 || flat >= 188 || d.mParam != (u32) (flat << 16 | d.mEntry << 8)) return 6;
        if (d.mFileData.mWorldIndex > 7 || !is_node(d.mFileData.mWorldIndex, d.mFileData.mCourseIndex) || d.mEntry != 0xff || !is_course_of(d.mFileData, flat)) return 24;
    } else if (d.mScene != SCENE_MAP || (d.mParam & 0xf) > 7 || (d.mParam & ~0x7f0fu) != 0) return 7;
    if (d.mReveal[0] > 1 || d.mReveal[1] != 0 || d.mReveal[2] != 0 || d.mReveal[3] != 0 || d.mNodeKind > 23 || d.mNodeBits > 0xffff) return 8;
    if ((d.mMapValue & 0xf) > 7 || (d.mMapValue & ~0x7f0fu) != 0 || d.mLayout > 1 || d.mSound > 2) return 9;
    if ((d.mRememberedCourse > 24 && d.mRememberedCourse != 0xff) || (d.mRememberedWorld > 7 && d.mRememberedWorld != 0xff) || d.mRememberedSet > 1) return 10;
    if ((d.mSceneFlags & ~0xffu) != 0 || (d.mCourseSetup & ~0x800000ffu) != 0 || d.mProgress > PIXEL || d.mTime < 0 || d.mTime > 999 * PIXEL || d.mCourseFrames < 0 || d.mCourseSceneFrames < 0) return 19;
    if ((d.mWatchMode & 0x7f) > 2 || d.mRememberedBits > 7 || d.mExtra[0] > 0x7fffffff || d.mTurn > 0x7fffffff) return 20;
    if (d.mPendingBits > 7 || d.mCoinBits > 7 || d.mWatch > 1 || d.mNextId < 1 || d.mNextId > 0x7fffffff) return 11;
    for (s32 i = 0; i < PLACES; i++) {
        if (d.mTries[i] > RIVAL_TRIES || d.mRepeat[i] > 16 || d.mLives[i] < 0 || d.mLives[i] > 99 || (u32) d.mCoins[i] > 99 || (u32) d.mScore[i] > MOST_SCORE) return 12;
        if ((u32) d.mPower[i] > 5 || (u32) d.mStored[i] > 5) return 13;
        if (d.mExtra[1 + i * 2] > 3 || d.mExtra[2 + i * 2] > 3) return 14;
        if (d.mWho[i] > 4 || d.mAsked[i] > 3) return 28;
    }
    const SavedGameState &s = d.mSaved;
    if (s.mLivesRemaining > 99 || s.mCoinCount > 99 || (u32) s.mSlotPower > 5 || s.mSlotStoredPower > 5 || (s.mCourseIndex > 24 && s.mCourseIndex != 0xff) ||
        (s.mWorldIndex > 7 && s.mWorldIndex != 0xff) || s.mIsRememberedGameStateSet > 1 || s.mScore > MOST_SCORE || s.mRunningScore > MOST_SCORE || s.mProgress > PIXEL) return 15;
    const SlotSaveBlock &f = d.mFileData;
    if (f.mWorldIndex > 7 || f.mLastWorldIndex > 7 || f.mPrevWorldIndex > 7 || f.mCourseIndex > 24 || f.mLastCourseIndex > 24 || (u32) f.mPower > 5 || f.mUnk_5c > 5 ||
        f.mUnk_38 > 4 || f.mLivesRemaining > 99 || f.mCoinCount > 99) return 16;
    if (!is_node(f.mWorldIndex, f.mCourseIndex) || !is_node(f.mLastWorldIndex, f.mLastCourseIndex)) return 25;
    if ((s.mCourseIndex != 0xff && !is_node(s.mWorldIndex, s.mCourseIndex)) || (d.mRememberedCourse != 0xff && !is_node(d.mRememberedWorld, d.mRememberedCourse))) return 26;
    for (s32 w = 0; w < 8; w++) for (s32 i = 0; i < 2; i++) if (f.mRoamingEntries.mEntries[w][i][0] != 0xff && !is_node(w, f.mRoamingEntries.mEntries[w][i][0])) return 27;
    // Star Coins: those found and those spent. The map draws the difference
    if (f.mScore > MOST_SCORE || f.mRunningScore > MOST_SCORE || f.mFirstLowBitTotal > 240 || f.mSecondTotal > f.mFirstLowBitTotal || f.mUnk_3c > 1) return 21;
    for (s32 w = 0; w < 8; w++) if ((f.mWorldFlags.mWords[w] & ~0x1fff) != 0) return 23;
    for (s32 w = 0; w < 8; w++) {
        for (s32 i = 0; i < 2; i++) {
            const u8 *e = f.mRoamingEntries.mEntries[w][i];
            if ((e[0] > 24 && e[0] != 0xff) || (e[1] > 3 && e[1] != 0xff)) return 17;
        }
    }
    for (s32 i = 0; i < 2; i++)
        if ((s.mRoamingCourseIndices[i] > 24 && s.mRoamingCourseIndices[i] != 0xff) || (s.mRoamingKindIndices[i] > 3 && s.mRoamingKindIndices[i] != 0xff)) return 18;
    return 0;
}

int visit_started(void *out, int room, uint32_t *step) {
    const bool expansion = expansion_image(hw_rom, hw_rom_size);
    const int bytes = expansion ? EXPANSION_BYTES : (int)sizeof sStart;
    if (!sStarted || room < bytes) return 0;
    VisitStart description = sStart;
    description.mSize = bytes;
    description.mVersion = expansion ? START_NEWER : START_VERSION;
    memcpy(out, &description, sizeof description);
    if (expansion) {
        memcpy(static_cast<u8 *>(out)+sizeof description, hw_rom+0x1b0, CAMPAIGN_ID_BYTES);
        memcpy(static_cast<u8 *>(out)+FLAG_OFFSET, &sStartFlag, sizeof sStartFlag);
    }
    *step = sStart.mStep;
    return bytes;
}
int visit_starts(void) { return sStarts; }
int visit_waits(void) { return sWaits; }

int visit_takes_scene(int kind, uint32_t param) {
    if ((kind != SCENE_CARD && kind != SCENE_MAP) || gLinkSessionKind != 0 || coop_own_cameras() || coop_minigames()) return 0;
    if ((!visit_on && !sOpen) || (visit_on && visit_keeps) || sHere == 0) return 0;
    describe(&sStart, kind, param);
    sStartFlag = newer::capture_midpoint();
    // A restored map save can replace the remembered node independently
    // of the in-memory flag. Discard a stale flag on host and guest alike.
    if (!matches_checkpoint(sStart, sStartFlag)) sStartFlag = {};
    sWaits = 1;
    if (visit_looks != NULL) visit_looks(0);
    core_ask_restart();              // the console starts anew after this step
    return 1;
}

// In place of the console: the same on every PC, whatever ran before
static void boot_from(const u8 *rom, u32 size) {
    const VisitStart d = sStart;     // it lies in the memory of the game
    const newer::VisitMidpoint flag = sStartFlag;
    const s32 starts = sStarts;
    sWaits = 0;
    hw_shutdown();
    hw_fixed_clock = d.mOpen;        // the clock of this PC counts for nothing in an open game
    if (hw_boot(rom, size) != 0) hw_panic("the open game could not start");
    core_start(d.mFile, d.mCharacter, CORE_START_CONTINUE);
    CoopSession session = {COOP_CAMPAIGN, (s32) d.mPlayers, 0, COOP_START_MAP, 1, (s32) d.mFile, {}, {}};
    session.rules.deluxe = d.mDeluxe;
    if (d.mPlayers > 1) coop_start(&session);
    deluxe_reset(d.mDeluxe);
    for (s32 i = 0; i < PLACES; i++) coop_who[i] = d.mWho[i], coop_who_asked[i] = d.mAsked[i];
    sStart = d;
    sStartFlag = flag;
    visit_on = d.mOpen;
    sOpen = d.mOpen, sHere = d.mHere, sRival = d.mRival, sLead = d.mLead;
    for (s32 i = 0; i < PLACES; i++) sTries[i] = d.mTries[i];
    sFills = 1, sStarted = d.mOpen, sStarts = starts + 1;
    game_run();                      // start-up, until the game waits for the first time
    hw_frame = d.mStep;
}

void visit_boot(void) { boot_from(hw_rom, hw_rom_size); }

int visit_begin(const void *start, int size) {
    if (hw_rom == NULL || visit_check(start, size) != 0) return 1;
    const bool expansion = size > (int)sizeof sStart;
    const u8 *rom = hw_rom;
    u32 bytes = hw_rom_size;
    // Before a first join NetLink supplies two pinned local images. After
    // a reconnect the active image may already be the requested one.
    if (bytes >= 0x10000 + 12 && !expansion_image(rom, bytes)) {
        u32 footer[3];
        memcpy(footer,rom+bytes-12,12);
        if (footer[2] == 0x32424356 && footer[0] >= 0x8000 && footer[0] <= bytes-12 &&
            footer[1] == bytes-12-footer[0] && expansion_image(rom+footer[0],footer[1])) {
            if (expansion) rom += footer[0];
            bytes = footer[expansion ? 1 : 0];
        }
    }
    if (expansion != expansion_image(rom, bytes)) return 2;
    if (expansion && !same_bytes(rom+0x1b0, static_cast<const u8 *>(start)+sizeof sStart, CAMPAIGN_ID_BYTES)) return 2;
    memcpy(&sStart, start, sizeof sStart);
    sStartFlag = {};
    if (expansion) memcpy(&sStartFlag, static_cast<const u8 *>(start)+FLAG_OFFSET, sizeof sStartFlag);
    // Wire-only fields must not make the guest differ from the host.
    sStart.mSize = sizeof sStart;
    sStart.mVersion = START_VERSION;
    boot_from(rom,bytes);
    return 0;
}

// The first scene after a restart, in place of the title: everything is put back
int visit_fills(int *kind, uint32_t *param) {
    if (!sFills) return 0;
    sFills = 0;
    sAnew = 1;
    const VisitStart &d = sStart;
    static_cast<SlotSaveBlock &>(gSaveCache) = d.mFileData;
    gSaveCache.mSlotIndexBlock.mVersionTag = SLOT_INDEX_BLOCK_VERSION_TAG;
    gSaveCache.mSlotIndexBlock.mWrittenBits = 1;
    gSaveCache.mSlotIndexBlock.mSlotIndex = d.mFile;
    gSaveCache.mSlotIndexBlock.mButtonLayout = d.mLayout;
    gButtonLayouts[0] = d.mLayout;
    SetCaptureOutputLevel(d.mSound);
    gCharacterIndex = d.mCharacter;
    SetSoundCharacterIndex(d.mCharacter);
    ResetSlotsAndRememberedState();
    for (s32 i = 0; i < PLACES; i++) {
        gLivesRemaining[i] = d.mLives[i];
        gCoinCounts[i] = d.mCoins[i];
        gScores[i] = d.mScore[i];
        SetSlotPower(i, d.mPower[i]);
        SetSlotStoredPower(i, d.mStored[i]);
    }
    // Who had no purse of his own a moment ago, because the game was not open, or has left it
    for (s32 i = 0; d.mOpen && i < PLACES; i++) if ((d.mHere >> i & 1) == 0) SetSlotPower(i, 0), SetSlotStoredPower(i, 1);
    deluxe_put(d.mExtra);
    gRememberedCourseIndex = d.mRememberedCourse, gRememberedWorldIndex = d.mRememberedWorld, gIsRememberedGameStateSet = d.mRememberedSet;
    gRememberedProgress = d.mProgress;
    newer::restore_midpoint(sStartFlag);
    gSavedGameState = d.mSaved;
    if (d.mScene == SCENE_CARD) {
        gIsObjectRequestLocked = 1;  // everything that a request for a level does, without the request itself
        SetupCourseAndRequestObject(SCENE_CARD, 0, d.mGroup, d.mSubgroup, d.mItem, 0, 1, d.mCharacter, 1, d.mPower[0], d.mEntry, d.mSetupBits, 1, 0xff, 1, 0, -1);
        gIsObjectRequestLocked = 0;
    } else gCourseSetupFlags = d.mCourseSetup;
    gRememberedLowBits = d.mRememberedBits, gPendingCourseLowBits = d.mPendingBits, gUnreadCoinBits = d.mCoinBits;
    gStuckWatchEnabled = d.mWatch, gStuckWatchMode = d.mWatchMode;
    gSceneStateFlags = d.mSceneFlags;
    for (s32 i = 0; i < 4; i++) gRevealSetIndices[i] = d.mReveal[i];
    gWorldMapCreationValue = d.mMapValue, gCourseNodeBits = d.mNodeBits, gNodeKind = d.mNodeKind, gCourseFrames = d.mCourseFrames, gCourseSceneFrames = d.mCourseSceneFrames, gTimeRemaining = d.mTime;
    for (s32 i = 0; i < PLACES; i++) gParticipantInputBits[i].mPressedBits &= ~d.mDown[i], gRepeatTimers[i] = d.mRepeat[i];
    gCountedRandomState.mStateWord = d.mRandoms[0], gCountedRandomAdvanceCount = d.mRandoms[1], gByteExchangeRandomState.mStateWord = d.mRandoms[2];
    gTickSeededRandomState.mStateWord = d.mRandoms[3], gParticleRandomState = d.mRandoms[4];
    gByteExchangeSeed = d.mExchangeSeed, gElapsedFrames = d.mTurn, gNextProcessId = d.mNextId;
    *kind = d.mScene, *param = d.mParam;
    if (visit_looks != NULL) visit_looks(1);
    return 1;
}

int visit_anew(void) {
    const s32 is = sAnew;
    sAnew = 0;
    return is;
}

int visit_map_again(void) {
    if (visit_on || !sOpen || gLinkSessionKind != 0 || coop_own_cameras() || gIsWorldMapTimerExpired != 0) return 0;
    gIsMapHandlersEnabled = 0;
    StopSeqAndRequestScene(SCENE_MAP, gSaveCache.mWorldIndex);
    return 1;
}
}
