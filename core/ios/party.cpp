// The campaign frame driver owns a local set of participants. Keep the
// separate participant and slot histories used by menus and player actors.
#include "party.h"
#include "coop.h"
#include "main/input_repeat.h"
#include "main/file_slot.h"
#include "main/slot_input.h"
#include "main/view_bounds_checks.h"
#include "main/display_and_geometry_init.h"
#include "main/wireless_connection_stages.h"
#include "main/connection_callback_queue.h"
#include "autoload_3/end_fade_hook.h"
#include <string.h>

static_assert(PLAYER_SLOTS == COOP_MAX_PLAYERS && PLAYER_SLOTS == 4);
int coop_mode, coop_players, coop_menu_player;
CoopPad coop_pads[COOP_MAX_PLAYERS];
CoopRules coop_rules;
u16 gCurrentKind;
u8 gIsEndFadeRequested, gOwnParticipantIndex;
u32 gButtonLayouts[PLAYER_PLACES];
static SharedRecord records[COOP_MAX_PLAYERS];

SharedRecord *FindParticipantRecordOrOwn(u32 index) {
    return index < (u32)coop_players ? &records[index] : nullptr;
}

#include "party_input.inc"

// Keep capture and restore in lockstep. Only value fields belong here:
// no input stream pointers, host callbacks or wireless record addresses.
template<class Copy> static void party_fields(Copy copy) {
    copy(coop_players, coop_menu_player, coop_pads, gButtonLayouts,
         gOwnParticipantInputIndex, gIsEndFadeBitsHeld,
         gParticipantInputBits, gRepeatTimers, gRepeatBits, gReleasedBits,
         gSlotActionMasks, gSlotDownBits, gSlotPressedBits, gSlotRepeatBits,
         gSlotRepeatTimer, gSlotRepeatDelay, gSlotRepeatInterval,
         gUnreadSlotDownHighNibble, gSlotHistoryIndex,
         gSlotPressedBitsHistory, gSlotDownBitsHistory);
}

void party_save(PartySnapshot &out) {
    auto *p = out.history;
    party_fields([&](const auto &...field) {
        static_assert((sizeof(field) + ...) <= sizeof out.history);
        ((memcpy(p, &field, sizeof field), p += sizeof field), ...);
    });
    frame_save_pad(out);
}

void party_restore(const PartySnapshot &in) {
    auto *p = in.history;
    party_fields([&](auto &...field) {
        ((memcpy(&field, p, sizeof field), p += sizeof field), ...);
    });
    // These are local participant records. Rebuild their input fields from
    // the restored pads without advancing either edge or repeat counters.
    for (int i = 0; i < coop_players; ++i) {
        records[i].mDownBits = coop_pads[i].buttons;
        coop_touch(i, &records[i]);
    }
    frame_restore_pad(in);
}

void party_reset() {
    coop_players = coop_menu_player = 0;
    coop_mode = COOP_CAMPAIGN;
    coop_rules = {};
    // Preserve separate pads before the course scene takes ownership.
    coop_rules.map_player_one = 1;
    gOwnParticipantIndex = gOwnParticipantInputIndex = 0;
    gIsEndFadeRequested = gIsEndFadeBitsHeld = 0;
    gInputBufferMode = gInputBytesRead = gInputBytesRemaining = 0;
    gInputBytePtr = nullptr;
    memset(gButtonLayouts, 0, sizeof gButtonLayouts);
    memset(gParticipantInputBits, 0, sizeof gParticipantInputBits);
    memset(gRepeatTimers, 0, sizeof gRepeatTimers);
    memset(gRepeatBits, 0, sizeof gRepeatBits);
    memset(gReleasedBits, 0, sizeof gReleasedBits);
    InitSlotInput();
}

void party_latch(const VDPad *pads, unsigned players, unsigned layouts) {
    coop_players = players;
    if ((unsigned)coop_menu_player >= players) coop_menu_player = 0;
    for (unsigned i = 0; i < PLAYER_SLOTS; ++i) {
        const VDPad pad = i < players ? pads[i] : VDPad{0, -1, -1};
        const bool touch = (unsigned)pad.touch_x < 256 && (unsigned)pad.touch_y < 192;
        CoopPad &p = coop_pads[i];
        p.buttons = pad.buttons & 0xfff;
        p.touch_x = touch ? pad.touch_x : -1;
        p.touch_y = touch ? pad.touch_y : -1;
        records[i].mDownBits = p.buttons;
        coop_touch(i, &records[i]);
        gButtonLayouts[i] = (layouts >> i) & 1;
        SetActionMasksByButtonLayout(gButtonLayouts[i], i);
    }
    UpdateInputAndRepeatBits();
    UpdateSlotInputBits();
}

int vd_frame_input(unsigned slot, VDSlotInput *out) {
    if (!out || slot >= (unsigned)coop_players) return 0;
    const TouchData touch = GetParticipantTouch(slot);
    const auto &masks = gSlotActionMasks[slot];
    *out = {gSlotDownBits[slot], gSlotPressedBits[slot], gReleasedBits[slot], gSlotRepeatBits[slot],
            masks.mJumpMask, masks.mRunMask, (s16)(touch.mDown ? touch.mX : -1),
            (s16)(touch.mDown ? touch.mY : -1)};
    return 1;
}
