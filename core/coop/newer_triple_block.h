#pragma once

// Included inside namespace newer. Keep the physical block in the course's
// process tree so its bounds follow normal room teardown and rollback.
class TripleBlock : public ReactiveObject {
    Bounds solid;
    unsigned entry, age, uses, bounce;
    bool downward, spent, broken;
    int origin;

    static void above(void *self, void *other) {
        static_cast<TripleBlock *>(self)->touch(static_cast<ReactiveObject *>(other), 1);
    }
    static void below(void *self, void *other) {
        static_cast<TripleBlock *>(self)->touch(static_cast<ReactiveObject *>(other), -1);
    }
    static void side(void *self, void *other) {
        static_cast<TripleBlock *>(self)->touch(static_cast<ReactiveObject *>(other), 0);
    }

    void touch(ReactiveObject *other, int direction) {
        if (!other || broken) return;
        int slot = other->mOwnerSlot;
        if (other->mGroup == 1) {
            SlotPlayer *player = (SlotPlayer *)other;
            if (player->mPower == SLOT_PLAYER_STATE_POWER_GIANT) {
                broken = true;
                StartSoundId(SE_OBJ_BLOCK_BREAK, &mPos);
                StartSoundId(SE_PLY_STAR_ATTACK, &mPos);
                for (int i = -1; i <= 1; ++i) {
                    Vector pos(mPos);
                    pos.x += i * 16 * Unit;
                    CreateWithStartValues(0xf1, spent ? 0x600000 : 0x300000, &pos, 0, 0, 0);
                }
                RequestEnd();
                return;
            }
            if (!direction || (direction > 0 && !(player->mMotionFlags & PLAYER_FLAG_GROUND_POUND_DIVE))) return;
        } else {
            if (direction || other->mGroup != WORLD_OBJECT_GROUP_REACTIVE_OBJECT) return;
            int kind = other->mKindNumber;
            if (kind != 94 && kind != 95 && kind != 54 && kind != 40 &&
                other->mBehaviorState != BEHAVIOR_STATE_SLIDE) return;
        }
        if (bounce || spent) return;
        const u32 flags = s.triples[entry].params;
        downward = direction > 0;
        bounce = 10;
        ++uses;
        ++s.tripleHits;
        spent = !(flags & 0x100000) || uses >= 10;
        if (slot < 0 || slot >= players()) slot = 0;
        for (int i = 0; i < 3; ++i) {
            Vector pos(mPos);
            pos.x += (1 - i) * 16 * Unit;
            const unsigned item = (flags >> (4 * i)) & 15;
            const u32 params = item | (slot << 16) | (downward ? 0xc0000 : 0);
            CreateWithStartValues(PROCESS_KIND_CONTENT_OBJECT, params, &pos, 0, 0, 0);
            StartSoundId(item == 2 ? SE_OBJ_GET_COIN : SE_OBJ_ITEM_APPEAR, &pos);
        }
    }

public:
    static Process *make() { return new TripleBlock; }
    s32 TryInitOnCreate() override {
        entry = mCreationParam;
        age = uses = bounce = 0;
        broken = spent = downward = false;
        origin = mPos.y;
        mViewBoundsSize.mX = 96;
        mViewBoundsSize.mY = 64;
        RefreshRectIdAt(&mPos);
        solid.InitWithBounds(this, -24 * Unit, 16 * Unit, 24 * Unit, 0, (void *)above,
                             below, side, TILE_VALUE_STRIKE_ALLOWED, 0, 0);
        solid.AddToList();
        return TRUE;
    }

    BOOL AdvanceNormalState() override {
        if (bounce) {
            --bounce;
            const int distance = bounce > 5 ? 10 - bounce : bounce;
            mPos.y = origin + (downward ? -distance : distance) * Unit;
        } else if (!spent) {
            age = (age + 1) % 64;
            // The repeatable version also runs down while idle after the first hit.
            if (uses && !(age % 32) && uses < 9) ++uses;
        }
        // Refresh also clears last frame's riders. A stationary or spent
        // block must release them before an enemy despawns and is recycled.
        solid.RefreshBounds();
        return TRUE;
    }

    s32 DrawObject() override {
        if (!broken && entry < s.tripleCount) {
            Texture tex = s.tripleTexture[s.triples[entry].variant][spent ? 1 : 0];
            quad(tex, mPos.x, mPos.y + 8 * Unit, 48, 16, 32, 16, 0, 0x2000, spent ? 0 : (age / 8) * 16);
        }
        return TRUE;
    }
};

static void start_triples() {
    // The same profile number has a different title-screen factory in stock.
    // Scope replacement to the synchronous allocation, never a whole scene.
    const int profile = 306;
    KindTableRecord record = {};
    record.mKind = {TripleBlock::make, profile, 0x60};
    while (s.tripleStarted < s.tripleCount) {
        const unsigned index = s.tripleStarted++;
        const auto &b = s.triples[index];
        Vector pos(b.x, b.y, 0x2000);
        KindTableRecord *saved = gKindRecordsByNumber[profile];
        gKindRecordsByNumber[profile] = &record;
        CreateWithStartValues(profile, index, &pos, 0, 0, 0);
        gKindRecordsByNumber[profile] = saved;
    }
}
