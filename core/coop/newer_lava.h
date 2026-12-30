#pragma once

// The two repeating 1.19 waves use a broad crest and a four-cycle ripple.
// Keep collision and artwork on the same 96-tick clock on every peer.
static bool submerged(const WorldObject &o) {
    const auto &w = s.lava;
    const int x = o.mPos.x, y = o.mPos.y;
    if (x < w.left || x >= w.right || y < w.bottom - 256*Unit ||
        y > w.bottom + w.height*Unit) return false;
    const int period = (w.width + int((w.param >> 16) & 15)*16)*Unit;
    const int local = (x - w.left - w.offset) % period;
    if (local > w.width*Unit) return y <= w.bottom;
    const int phase = product(local,65536,w.width*Unit);
    const int main = Unit + FX_CosIdx((u16)phase);
    const int ripple = Unit + FX_CosIdx((u16)(4*phase + (w.frame/8)*65536/12));
    const int drop = (w.height/16 + 1) * (6*main + ripple/2);
    return y <= w.bottom + (w.height-2)*Unit - drop;
}

static void lava_enemies(int kind) {
    Process *it = nullptr;
    while ((it = FindNextObjectOfKind(kind,it))) {
        if (it->mEndRequested || it->mLifecycleState != PROCESS_LIFECYCLE_STATE_IN_EXECUTE_LIST) continue;
        auto *enemy = static_cast<ReactiveObject *>(it);
        if (enemy->mContainingRectId != s.lava.room || enemy->mDefeated || !submerged(*enemy)) continue;
        const bool giant = kind == PROCESS_KIND_MET;
        if (giant && !(enemy->mCreationParam & 0xf00)) continue;
        const bool shell = giant ? static_cast<Met *>(enemy)->mModelKind == 2
                                 : static_cast<KoopaTroopa *>(enemy)->mStateNumber == 1;
        Vector pos(enemy->mPos);
        CreateEmitterAt(22,&pos);
        if (giant) {
            pos.x -= 8*Unit;
            CreateEmitterAt(22,&pos);
            pos.x += 16*Unit;
            pos.y += 8*Unit;
            CreateEmitterAt(22,&pos);
        }
        if (!shell) {
            auto *bones = static_cast<ReactiveObject *>(CreateWithStartValues(
                giant ? 56 : 55,0,&enemy->mPos,0,0,0));
            if (bones) {
                bones->mFacing = enemy->mFacing;
                bones->mRotation.mAngleY = giant ? enemy->mRotation.mAngleY : (enemy->mFacing ? -0x2000 : 0x2000);
                if (giant) {
                    bones->mScale.x = bones->mScale.x * 13/10;
                    bones->mScale.y = bones->mScale.y * 13/10;
                    bones->mScale.z = bones->mScale.z * 13/10;
                    auto &box = bones->mCollider.mParams;
                    box.mHalfWidth = box.mHalfWidth * 13/10;
                    box.mHalfHeight = box.mHalfHeight * 14/10;
                    box.mOffsetY += 5*Unit;
                }
            }
        }
        enemy->RequestEnd();
    }
}

static void step_lava() {
    auto &w = s.lava;
    const int period = (w.width + int((w.param >> 16) & 15)*16)*Unit;
    w.offset -= int((w.param >> 8) & 7)*0x250;
    if (w.offset <= -period) w.offset = 0;
    w.frame = (w.frame + 1) % 96;
    if (gCourseEndFlags & COURSE_END_SLOT_BITS) return;
    for (int slot=0; slot<players(); ++slot) {
        SlotPlayer *p = GetObjectBySlot(slot);
        if (!p || !coop_player_plays(p) || p->mContainingRectId != w.room ||
            (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
        if (submerged(*p)) p->TryStartDamageReaction(NULL,0,0,SLOT_PLAYER_REACTION_DEATH);
    }
    lava_enemies(PROCESS_KIND_KOOPA_TROOPA);
    lava_enemies(PROCESS_KIND_MET);
}
