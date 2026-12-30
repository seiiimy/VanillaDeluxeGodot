#pragma once

// One award per placed prize per adventure attempt. An area change rebuilds
// the visual actors, but the pickup bits and pending coins travel with it.
static void step_bonuses() {
    s.prizeTick = (s.prizeTick+1)%31;
    for (unsigned i=0; i<s.prizeCount; ++i) {
        auto &a = s.prizes[i];
        Vector pos(a.x+11*Unit,a.y+16*Unit,a.depth);
        if (a.owner) {
            if (a.owner > 0 && !a.type && a.age < 60 && !(++a.age % 30))
                StartSoundId(SE_SYS_ONE_UP,&pos);
            continue;
        }
        if (gCourseEndFlags & COURSE_END_SLOT_BITS) continue;
        const int sx = a.type == 4 ? 7 : 6, sy = a.type ? 7 : 6;
        for (int slot=0; slot<players(); ++slot) {
            SlotPlayer *p = GetObjectBySlot(slot);
            if (!p || !coop_player_plays(p) || p->mActionsBlocked ||
                (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
            if (p->mCollider.mDepthFilter && p->mCollider.mDepthFilter != COLLIDER_DEPTH_FILTER_ANY) continue;
            const auto &box = p->mCollider.mParams;
            int dx = p->mPos.x + box.mOffsetX - (a.x + 0x9000*sx/5);
            int dy = p->mPos.y + box.mOffsetY - (a.y + 0x8000*sy/5);
            if ((dx < 0 ? -dx : dx) >= box.mHalfWidth + 0x7800*sx/5 ||
                (dy < 0 ? -dy : dy) >= box.mHalfHeight + 0x7000*sy/5) continue;
            a.owner = slot+1;
            const unsigned area = u8(gCurrentFlatItemIndex);
            bonuses.taken[area] |= 1u<<i;
            bonuses.fingerprint = ((bonuses.fingerprint ^ (area*16+i+1))*16777619u) | 1;
            if (a.type == 4) {
                bonuses.coins[slot] += 10;
                CreateEmitterAt(0x41,&pos);
                pos.y += 16*Unit;
                AddTransientForSlotToPool(9,&pos,slot);
            } else if (a.type) {
                const int seconds = a.type == 1 ? 10 : 100;
                gTimeRemaining += seconds*Unit;
                StartSoundId(SE_SYS_SWITCH_CT_LAST,&pos);
                pos.y += 8*Unit;
                AddScoreAtPositionUnlessTwoSlots(&pos,a.type == 1 ? 9 : 0,slot);
            } else {
                StartSoundId(SE_SYS_ONE_UP,&pos);
                for (int j=-1; j<=1; ++j) {
                    Vector label(a.x+(8+j*32)*Unit,a.y+(j ? 24 : 40)*Unit,0);
                    AddTransientForSlotToPool(8,&label,slot);
                    AddLifeToSlot(slot);
                }
            }
            break; // simultaneous touches resolve in the same order on every peer
        }
    }
    for (int slot=0; slot<Capacity; ++slot) {
        if (!bonuses.coins[slot]) continue;
        const int owner = slot < players() ? slot : coop_purse(slot);
        if (owner < 0 || owner >= players()) continue;
        SlotPlayer *p = GetObjectBySlot(owner);
        if (!p) continue;
        do {
            --bonuses.coins[slot];
            AddScore(owner,100);
            TryAddCoin(owner);
        } while (bonuses.coins[slot] && (gCourseEndFlags & COURSE_END_SLOT_BITS));
        StartSoundId(SE_OBJ_GET_COIN,&p->mPos);
    }
}
