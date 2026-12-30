#pragma once

// H11_1 uses timed launches from block 14. Keep every projectile inside
// the native actor list so contacts and rollback use the same lifetime.
class Cannonball : public ReactiveObject {
public:
    static Process *make() { return new Cannonball; }

    s32 TryInitOnCreate() override {
        mPos.x += 8 * Unit;
        mPos.y += 8 * Unit;
        mPos.z = Unit;
        // Fixed-point results for the five supplied speed/direction pairs.
        // The campaign's angle conversion uses 3.14, including slight drift.
        switch (mCreationParam) {
        case 0x0120c: mVelocity.x = -6143; mVelocity.y = -9; break;
        case 0x0060f: mVelocity.x = 7680; mVelocity.y = 0; break;
        case 0x11215: mVelocity.x = -10751; mVelocity.y = -17; break;
        case 0x10015: mVelocity.x = 8; mVelocity.y = 10751; break;
        case 0x10c15: mVelocity.x = 8; mVelocity.y = -10751; break;
        default: RequestEnd(); return TRUE;
        }
        const int radius = (mCreationParam & 0x10000 ? 15 : 7) * Unit;
        ColliderParams params = {0, 0, radius, radius, 8, 0, 0x93, 0xfffc, 0, ResolveEnemyOrPlayerContact};
        mCollider.SetupCollider(this, &params, 0);
        mCollider.AddToColliderList();
        mEndBoundsSize.mX = mEndBoundsSize.mY = 1000;
        mViewBoundsSize.mX = mViewBoundsSize.mY = 32;
        RefreshRectIdAt(&mPos);
        return TRUE;
    }

    BOOL AdvanceNormalState() override {
        mPos.x += mVelocity.x;
        mPos.y += mVelocity.y;
        for (int i = 0; i < players(); ++i) {
            SlotPlayer *p = GetObjectBySlot(i);
            if (!ready(p)) continue;
            int dx = mPos.x - p->mPos.x, dy = mPos.y - p->mPos.y;
            if (dx >= -256 * Unit && dx <= 256 * Unit && dy >= -256 * Unit && dy <= 256 * Unit)
                return TRUE;
        }
        RequestEnd();
        return TRUE;
    }

    s32 DrawObject() override {
        const int side = mCreationParam & 0x10000 ? 32 : 16;
        quad(s.cannonball, mPos.x, mPos.y, side, side, 32, 32, 0, mPos.z);
        return TRUE;
    }
};

bool spawn_cannonball(int x, int y, unsigned settings) {
    // The stock profile is a platform. Only substitute the factory while
    // allocating this specific shot, never for unrelated platform loads.
    const int profile = 255;
    KindTableRecord record = {};
    record.mKind = {Cannonball::make, profile, 0x5c};
    Vector pos(x, y, Unit);
    KindTableRecord *saved = gKindRecordsByNumber[profile];
    gKindRecordsByNumber[profile] = &record;
    auto *shot = CreateWithStartValues(profile, settings, &pos, 0, 0, 0);
    gKindRecordsByNumber[profile] = saved;
    return shot != nullptr;
}
