// Run with tools/check_actor_contacts.py. Real i686 actor methods, synthetic
// contacts. No ROM, display, device input, game loop or audio output.
#include "coop.h"
#include "autoload_3/slot_and_material_texture_state.h"
#include "autoload_3/sound_player_state_and_kind_records.h"
#include "main/course_table.h"
#include "main/display_and_geometry_init.h"
#include "main/slot_input.h"
#include "main/slot_players.h"
#include "ov010/slot_player.h"
#include "ov010/curve_weight.h"
#include "ov059/bellows_cork_parent.h"
#include "ov088/w_negi.h"
#include "ov090/spring_mushroom.h"
#include "ov097/height_bump_surface.h"
#include "ov097/pendulum_platform.h"
#include "ov107/pendulum_chain.h"

extern "C" __declspec(dllimport) unsigned __stdcall SetErrorMode(unsigned);
extern "C" int printf(const char *, ...);

// The inline constructor is local to pendulum_platform.cpp.
inline StraightLine::StraightLine() {}

// Process constructors register intrusive links. Keep each instance alive
// for the lifetime of this short test process, without a game heap.
enum { caseCount = PLAYER_SLOTS * (PLAYER_PLACES + 1) };
template<class T> static T &fixture(unsigned index) {
    alignas(T) static unsigned char storage[caseCount][sizeof(T)];
    return *::new (storage[index]) T;
}

#define CHECK(condition) do { if (!(condition)) { \
    printf("Failed line %d, mode %d, players %d, slot %d, %s\n", \
           __LINE__, coop_mode, coop_players, slot, #condition); \
    return 1; \
} } while (0)

static int run(int slot, unsigned index) {
    const int owners = coop_players < 2 ? 2 : coop_players;
    const bool valid = slot >= 0 && slot < owners;
    CHECK(coop_slots() == owners);
    CHECK(coop_nobody() == (owners < 4 ? 3 : 7));
    TiledPartQuadBarCreationView tile;
    tile.mWord = 0x30550102u | TileRunOwnerBits(slot, owners);
    CHECK(tile.mFields.mDirection == 3 && tile.mFields.mLengthInTiles == 2);
    CHECK(TileRunOwner(tile.mFields) == (valid ? unsigned(slot) : unsigned(slot) & 1u));
    if (owners == 2) CHECK(tile.mWord == (0x30550102u | (unsigned(slot) << 31)));
    auto &player = fixture<SlotPlayer>(index);
    player.mGroup = 1;
    player.mOwnerSlot = slot;
    player.mDownBits = SLOT_PLAYER_STATE_KEY_DOWN;
    if (valid) player.SetSlotObject(slot);

    auto &rider = fixture<LineRider>(index);
    rider.mObject = &player;
    rider.mLineDistance = 0x50000;
    auto &platform = fixture<PendulumPlatform>(index);
    platform.mLine.mFirstRider = &rider;
    if (valid) gSlotDownBits[slot] = 0x10;
    s32 direction, count, other;
    CHECK(platform.ComputeRiderInputs(&direction, &count, &other) == valid);
    CHECK(direction == valid && count == valid && !other);

    auto &chain = fixture<PendulumChain>(index);
    chain.mSegmentChain.mFirstRider = &rider;
    chain.mFirstLength = 0x30000;
    chain.mTotalLength = 0x60000;
    chain.mPushGain = 0x100;
    chain.mAmplitude = 0x1000;
    chain.mRiderCount = 1;
    CHECK(chain.AdvanceFixedAmplitude() == valid);
    CHECK((chain.mFirstLength > 0x30000) == valid);
    CHECK(chain.AdvanceRiderDriven() == valid);
    CHECK(chain.mAmplitude == (valid ? 0x1100 : 0x1000));

    auto &contact = fixture<TileContact>(index);
    player.mMainTileContact.mTopBounds = &fixture<TileBoundsRecord>(index);
    contact.mOwner = &player;
    contact.mOwnerSlot = slot;
    contact.mPosition = &player.mPos;
    auto &bump = fixture<HeightBumpSurface>(index);
    bump.mBumps[0].Init(0);
    bump.mBounds.mAttachedContacts[1] = &contact;
    bump.mOwnerSlot = -1;
    bump.UpdateContactsAndStartBump();
    CHECK(bump.mOwnerSlot == (valid ? slot : -1));
    CHECK(bump.mBumps[0].mRiseSpeed == (valid ? 0x1000 : 0));

    auto &bellows = fixture<BellowsCorkParent>(index);
    bellows.mBounds.mAttachedContacts[0] = &contact;
    CHECK(bellows.TryClaimAttachedPlayer() == valid);
    CHECK(!valid || (bellows.mLine == &player && bellows.mUnk_4b6 == slot));

    auto &spring = fixture<SpringMushroom>(index);
    auto &attach = fixture<LineAttachment>(index);
    attach.mOwner = &player;
    spring.mLine.mFirstRider = &attach;
    // Outside the sound bounds. Use the airborne action that accepts a
    // launch velocity without entering a new course animation.
    spring.mPos.z = 0x76543210;
    spring.mPos.x = 0x7fffffff;
    player.mCurrentFunc = &SlotPlayer::AdvanceAddProjectile;
    if (valid) gJumpPressedHistory[slot][0] = 1;
    spring.LaunchPlayersAndStartSpring();
    CHECK(spring.mSpringAmplitude == (valid ? 0x4000 : 0));
    CHECK(player.mVelocity.y == (valid ? 0x4000 : 0));
    for (int i = 0; i < PLAYER_PLACES; ++i) {
        CHECK(spring.mBoostWindowBySlot[i][0] == (valid && i == slot ? 5 : 0));
        CHECK(spring.mBoostWindowBySlot[i][1] == (valid && i == slot ? 1 : 0));
    }
    spring.mLine.mFirstRider = nullptr;
    spring.mLine.mOwner = &spring;
    for (int i = 0; i < 5; ++i) {
        spring.AdvanceNormalState();
        CHECK(player.mVelocity.y == (!valid ? 0 : i < 4 ? 0x4000 : 0x4c00));
    }
    if (valid) gJumpPressedHistory[slot][0] = 0;

    auto &negi = fixture<WNegi>(index);
    negi.RecordSlotCarried(slot);
    for (int i = 0; i < PLAYER_PLACES; ++i) CHECK(negi.mIsSlotCarried[i] == (valid && i == slot));
    negi.mFullWidthBounds.mOwner = negi.mLeftBounds.mOwner = negi.mRightBounds.mOwner = &negi;
    negi.mPos.x = 150;
    negi.mCurrentFunc = &WNegi::AdvanceUntilPlayerContact;
    negi.AdvanceNormalState();
    CHECK(player.mPos.x == (valid ? 150 : 0));
    for (auto flag : negi.mIsSlotCarried) CHECK(!flag);
    negi.mPos.x = 170;
    negi.AdvanceNormalState();
    CHECK(player.mPos.x == (valid ? 150 : 0));
    return 0;
}

// main() already has game linkage in second_startup_screen.h.
extern "C" int actor_entry() asm("_main");
extern "C" int actor_entry() {
    SetErrorMode(3);
    // Supply process priorities without loading a level. Disable culling.
    static KindTableRecord record{};
    static KindTableRecord *kind = &record;
    gKindRecordsByNumber = &kind;
    gCourseSetupFlags = 2;
    unsigned index = 0;
    for (int n = 1; n <= PLAYER_SLOTS; ++n) {
        coop_mode = n == 1 ? COOP_OFF : COOP_CAMPAIGN;
        coop_players = n;
        for (int slot = -1; slot < PLAYER_PLACES; ++slot)
            if (run(slot, index++)) return 1;
    }
    printf("Passed %u ownership cases on six actors, including release and five-frame boost\n", index);
    return 0;
}
