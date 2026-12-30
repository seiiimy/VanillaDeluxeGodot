// The session: who plays, whose view is shown, and the buttons of every player for the current step. See coop.h.
#include "coop.h"
#include "deluxe.h"
#include "newer.h"
#include "newer_restart.h"
#include "newer_events.h"
#include "group.h"
#include "platform.h"
#include "types.h"
#include "autoload_3/sound_request_state_and_build_time_text.h"
#include "wireless_system_commands.h"
#include "autoload_2/object_lists.h"
#include "autoload_2/process_create_delete.h"
#include "autoload_3/course_and_remembered_game_state.h"
#include "autoload_3/root_list_and_random_state.h"
#include "main/connection_callback_queue.h"
#include "main/display_and_geometry_init.h"
#include "main/input_repeat.h"
#include "main/process_lists.h"
#include "main/random_init_from_ticks.h"
#include "main/save_blocks.h"
#include "main/set_next_and_loaded_object_id.h"
#include "main/slot_players.h"
#include "main/slot_input.h"
#include "main/wireless_connection_stages.h"
#include "ov000/camera_process.h"
#include "ov000/tile_contact_find.h"
#include "ov000/course_scene.h"
#include "ov000/world_object.h"
#include "ov010/slot_zoom.h"
#include "ov010/slot_player.h"

extern "C" {
CoopPad coop_pads[COOP_MAX_PLAYERS];
int coop_mode, coop_players = 1, coop_own, coop_linked;
static CoopSession sSession;
extern u16 gParticipantCount;
static int sBars = 3;

// Writes at most 10 letters, returns how many.
u32 coop_name(s32 player, u16 *out) {
    static const char kDefault[] = "Player ";
    const u16 *name = sSession.names[player];
    u32 n = 0;
    if (name[0] == 0) {
        for (; n < sizeof kDefault - 1; n++) out[n] = kDefault[n];
        out[n++] = '1' + player;
        return n;
    }
    for (; n < 10 && name[n] != 0; n++) out[n] = name[n];
    return n;
}

void coop_campaign_reset(void);
int coop_start(const CoopSession *s) {
    coop_campaign_reset();
    coop_who_reset();
    coop_mode = COOP_OFF, coop_players = 1, coop_own = 0, coop_linked = 0;
    if (s == NULL || s->mode == COOP_OFF) return 0;
    if (s->mode != COOP_VERSUS && s->mode != COOP_CAMPAIGN && s->mode != COOP_MINIGAMES) return 1;
    if (s->players < (s->mode == COOP_MINIGAMES ? 2 : 1) || s->players > (s->mode == COOP_VERSUS ? 2 : COOP_MAX_PLAYERS) || (s->mode == COOP_VERSUS && s->players != 2)) return 2;
    if (s->view < 0 || s->view >= s->players) return 3;
    sSession = *s;
    coop_mode = s->mode;
    coop_players = s->players;
    coop_own = s->view;
    coop_linked = s->mode != COOP_CAMPAIGN;
    coop_rules = s->rules;
    if (coop_mode == COOP_CAMPAIGN && coop_players > 2) coop_rules.camera = COOP_CAMERA_SHARED;  // the level keeps two views at most
    for (s32 i = 0; coop_mode == COOP_CAMPAIGN && coop_rules.who != 0 && i < coop_players; i++) coop_who_wish(i, coop_rules.who >> (i * 2) & 3, (1u << i) - 1);      // one after the other: the first may take what the second usually is
    deluxe_reset(coop_mode == COOP_CAMPAIGN && coop_rules.deluxe);
    if (coop_mode == COOP_CAMPAIGN && coop_rules.camera == COOP_CAMERA_SHARED) coop_own = 0;  // one picture for all
    NvramUserInfo *u = &SYSTEM_WORK_PTR->mNvramUserInfo;
    u16 name[11] = {0};
    u->mNickNameLength = coop_name(coop_own, name);
    for (s32 i = 0; i < 20; i++) u->mNickName[i] = ((u8 *) name)[i];
    return 0;
}

int coop_view(void) { return coop_mode ? sSession.view : 0; }
void coop_link_quality(int bars) { sBars = bars; }
int coop_link_bars(void) { return sBars; }
int32_t coop_search_wanted, coop_search_turn = -100;
u32 coop_seed(void) { return coop_mode ? sSession.seed : 0; }

u32 coop_first_kind(void) {
    if (coop_mode == COOP_VERSUS && sSession.start == COOP_START_VERSUS) {
        RegisterMessageScreenCallbacks();  // the title menu does this on the way there
        return 6;
    }
    return 4;
}

// The first player's buttons also go into the hardware registers: the menus before a match read those.
void coop_step(const CoopPad *pads) {
    static const CoopPad none = {0, -1, -1};
    for (s32 i = 0; i < COOP_MAX_PLAYERS; i++) coop_pads[i] = i < coop_players ? pads[i] : none;
    if (coop_campaign()) {  // the views of the level ask the connection how many play and who sits here
        gParticipantCount = coop_players;
        gOwnParticipantIndex = coop_own;
    }
    if (coop_minigames()) {  // every console reads its own buttons and sends them to the others
        const CoopPad own = coop_pads[coop_own];
        group_before_step(coop_pads);
        hw_step(own.buttons, own.touch_x, own.touch_y);
        group_after_step();
        return;
    }
    if (group_running()) {   // Mario vs. Luigi on one PC: the second console only shows the other view
        group_before_step(coop_pads);
        hw_step(coop_pads[0].buttons, coop_pads[0].touch_x, coop_pads[0].touch_y);
        group_after_step();
        return;
    }
    hw_step(coop_pads[0].buttons, coop_pads[0].touch_x, coop_pads[0].touch_y);
}

// ---------------------------------------------------------------- comparing the cores of a session
// Keep diagnostic scratch space out of rollback memory. Asking for a hash
// between two frames must not change the state of the next frame.
int coop_hash_beat;
// Six wire-compatible parts: general, random numbers, odd players, even players, views, objects.
u64 coop_hash_part(int part) {
    u64 hash = 0x6a09e667f3bcc909ull + part;
    auto mix = [&](u32 v) {
        hash = (hash ^ v) * 0x9e3779b97f4a7c15ull;
        hash ^= hash >> 29;
    };
    auto mix_words = [&](const void *data, u32 bytes) {
        for (u32 i = 0; i < bytes / 4; i++) mix(((const u32 *) data)[i]);
    };
    bool level = gCurrentKind == 3;
    const int slots = level ? coop_slots() : 0;
    switch (part) {
        case 0:
            mix(gElapsedFrames);
            mix(gCurrentKind);
            mix_words(gParticipantInputBits, 4 * sizeof gParticipantInputBits[0]);
            if (!level) break;
            mix(gCourseFrames);
            mix(gTimeRemaining);
            mix(gCourseEndFlags);
            if (newer::enabled()) {
                const unsigned roll = newer::roll_hash();
                if (roll) mix(roll);
                const unsigned chase = newer::chase_hash();
                if (chase) mix(chase);
                const unsigned cart = newer::cart_hash();
                if (cart) mix(cart);
                const unsigned sky = newer::sky_hash();
                if (sky) mix(sky);
                const unsigned checkpoint = newer::midpoint_hash();
                if (checkpoint) mix(checkpoint);
            }
            mix(gCourseGateFlags);
            mix(gExecuteBlockedMask);
            for (s32 i = 0; i < slots; i++) {
                mix(GetSlotLivesRemaining(i));
                mix(GetCoinCount(i));
                mix(GetScore(i));
                mix(GetCollectedCoinCount(i));
            }
            break;
        case 1:
            mix(gByteExchangeRandomState.mStateWord);
            mix(gCountedRandomState.mStateWord);
            for (s32 i = 0; i < 4 && level && coop_hash_beat; i++) mix(gSeqVariables[i]);
            break;
        case 2:
        case 3: {
            // Keep the two existing player buckets. An empty seat must
            // not hide the later player in the same bucket during re-entry.
            for (s32 slot = part - 2; slot < slots; slot += 2) {
                SlotPlayer *p = GetObjectBySlot(slot);
                if (slots > 2) mix(p ? slot + 1 : 0);
                if (!p) continue;
                if (coop_campaign()) {
                    mix(p->mActionsBlocked);
                    mix(p->mContainingRectId);
                }
                mix(p->mPos.x), mix(p->mPos.y), mix(p->mPos.z);  // not the whole object: it begins with an address
                mix(p->mVelocity.x), mix(p->mVelocity.y), mix(p->mVelocity.z);
                mix(p->mPower);
                mix(p->mCurrentFuncStep);
                mix(p->mActionFuncStep);
                mix(p->mAnimationIndex);
                mix(p->mMotionFlags);
                mix(coop_campaign() ? p->mActionFlags : p->mActionFlags & ~PLAYER_FLAG_SOUND_REQUESTED);  // Mario vs. Luigi: each hears his own star
                mix(p->mStatusFlags);
                mix(p->mExtraFlags);
                mix(p->mContactFlags);
                mix(p->mInvulnerableTimer);
            }
            break;
        }
        case 4:
            for (s32 i = 0; i < slots; ++i) {
                mix(gViewLeft[i]); mix(gViewTop[i]); mix(gZoom[i]);
                if (coop_campaign()) {
                    mix(gViewWidth[i]); mix(gViewHeight[i]);
                }
            }
            break;
        case 5: {
            // Match state_objects' list order and limit without a 48 KB scratch buffer.
            s32 seen = 0, kept = 0;
            for (ObjectLink *link = level ? gExecuteList.mUnk_00 : NULL;
                 link != NULL && seen < 1000; link = link->mNextLink, ++seen) {
                if (link->mOwner->mCategory < 2) continue;
                const WorldObject *o = (const WorldObject *) link->mOwner;
                if (o->mKindNumber >= PROCESS_KIND_QUAD_GRID_HAZE && o->mKindNumber <= PROCESS_KIND_QUAD_GRID_TCLOUD_B) continue;
                kept++;
                mix(o->mKindNumber);
                // It shows the own character at the start, and "win" or "lose" in another place at the end.
                if (o->mKindNumber == PROCESS_KIND_ROUND_BANNER) continue;
                mix(o->mCreationParam);
                if (o->mKindNumber == 22 && newer::enabled()) mix(newer::spawner_phase(o));
                mix(o->mLifecycleState);
                mix(o->mPos.x);
                mix(o->mPos.y);
                mix(o->mVelocity.x);
                mix(o->mVelocity.y);
            }
            mix(kept);
            break;
        }
    }
    return hash;
}

u64 coop_hash(void) {
    if (coop_minigames()) return group_hash();
    u64 all = 0;
    for (s32 i = 0; i < COOP_HASH_PARTS; i++) all = (all ^ coop_hash_part(i)) * 0x9e3779b97f4a7c15ull;
    return all;
}
}
