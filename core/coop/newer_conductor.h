#pragma once

// Newer 1.19, sprite 297. Tile-aligned conductors must be visible to
// the tile-following Amp AI. Half-tile ones need a separate solid surface.
class ConductorBlock : public ReactiveObject {
    Bounds surface;
    unsigned index;
    bool shifted;

    bool overlaps(ColliderObject *actor, int extraX, int extraY) const {
        auto &collider = actor->mCollider;
        if (actor->mContainingRectId != mContainingRectId || !collider.mInList ||
            (collider.mDisabledBits & COLLIDER_DISABLED_ANY)) return false;
        const auto &b = collider.mParams;
        const auto &c = s.conductors[index];
        const int dx = actor->mPos.x + b.mOffsetX - mPos.x;
        const int dy = actor->mPos.y + b.mOffsetY - mPos.y + 0x1800;
        const int reachX = (c.width / 2 + extraX) * Unit + b.mHalfWidth;
        const int reachY = (c.height / 2 + extraY) * Unit + b.mHalfHeight;
        return dx >= -reachX && dx <= reachX && dy >= -reachY && dy <= reachY;
    }

public:
    static Process *make() { return new ConductorBlock; }

    s32 TryInitOnCreate() override {
        index = mCreationParam;
        if (index >= s.conductorCount) return FALSE;
        const auto &c = s.conductors[index];
        mViewBoundsSize.mX = c.width + 32;
        mViewBoundsSize.mY = c.height + 32;
        RefreshRectIdAt(&mPos);
        shifted = (c.settings & 0xf000) || !gTileMapView || gTileMapView->mMirrorWidth;
        // Page zero is the shared empty page. If any part would land in
        // an unallocated page, bind one solid surface for the entire box.
        for (int y=0; !shifted && y<c.height; y+=16) {
            for (int x=0; x<c.width; x+=16) {
                const u8 page = gTileMapView->GetTilePageIndex(c.x+x,c.y+y);
                if (!page || !gTilePages[page]) { shifted = true; break; }
            }
        }
        if (shifted) {
            const int x = c.width * Unit / 2, y = c.height * Unit / 2;
            surface.InitWithBounds(this,-x,y,x,-y,NULL,NULL,NULL,0,0,0);
            surface.AddToList();
        } else {
            for (int y=0; y<c.height; y+=16)
                for (int x=0; x<c.width; x+=16)
                    gTileMapView->ReplaceTileValue(c.x+x,c.y+y,8,0);
        }
        return TRUE;
    }

    BOOL AdvanceNormalState() override {
        if (shifted) surface.RefreshBounds();
        auto &c = s.conductors[index];
        Process *amp = nullptr;
        while ((amp = FindNextObjectOfKind(PROCESS_KIND_BILIKYU,amp))) {
            if (amp->mEndRequested || amp->mLifecycleState != PROCESS_LIFECYCLE_STATE_IN_EXECUTE_LIST) continue;
            auto *actor = static_cast<ReactiveObject *>(amp);
            if (!actor->mDefeated && overlaps(actor,0,0)) {
                c.charge = 6;
                break;
            }
        }
        if (c.sound) --c.sound;
        if (!c.charge) return TRUE;
        if (!c.sound) {
            StartSoundId(SE_PLY_TOUCH_BIRI,&mPos);
            c.sound = 21;
        }
        // Keep sparks deterministic without consuming the course RNG.
        c.spark = c.spark * 1664525u + 1013904223u;
        const int col = (c.spark >> 16) % (c.width / 16 + 1);
        const int row = (c.spark & 65535) % (c.height / 16 + 1);
        Vector pos((c.x+16*col)*Unit,-(c.y+16*row)*Unit,mPos.z);
        CreateEmitterAt(40,&pos);
        for (int i=0; i<players(); ++i) {
            SlotPlayer *p = GetObjectBySlot(i);
            if (p && coop_player_plays(p) && !p->mInvulnerableTimer && !gInvincibleTimers[i] &&
                overlaps(p,(c.settings & 0x10000) ? 0 : 6,(c.settings & 0x20000) ? 0 : 6))
                p->TryTakeDamage(this,0,0x4000,3);
        }
        --c.charge;
        return TRUE;
    }

    s32 DrawObject() override {
        const auto &c = s.conductors[index];
        const Texture tex = s.conductorArt[c.charge != 0];
        const bool plain = (c.settings & 0x100) != 0;
        for (int y=0; y<c.height; y+=16) {
            for (int x=0; x<c.width; x+=16) {
                const bool left = !x, right = x+16 == c.width;
                int part = left ? 6 : right ? 7 : 8;
                if (!y) part = left ? 0 : right ? 1 : 4;
                else if (y+16 == c.height)
                    part = plain ? (left ? 9 : right ? 10 : 11) : (left ? 2 : right ? 3 : 5);
                quad(tex,(c.x+x+8)*Unit,-(c.y+y+8)*Unit,16,16,16,16,0,-20000,part*16);
            }
        }
        return TRUE;
    }
};

static void start_conductors() {
    KindTableRecord record = {};
    record.mKind = {ConductorBlock::make,167,0xce};
    for (unsigned i=0; i<s.conductorCount; ++i) {
        auto &c = s.conductors[i];
        c.spark = i+1;
        Vector center((c.x+c.width/2)*Unit,-(c.y+c.height/2)*Unit,-20000);
        KindTableRecord *saved = gKindRecordsByNumber[167];
        gKindRecordsByNumber[167] = &record;
        CreateWithStartValues(167,i,&center,0,0,0);
        gKindRecordsByNumber[167] = saved;
    }
}
