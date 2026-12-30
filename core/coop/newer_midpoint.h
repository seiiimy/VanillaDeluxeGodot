// Keep the restart choice across area reloads, independently of textures
// and per-area actors. This translation unit is in the rollback snapshot.
static struct SavedMidpoint {
    int group, subgroup, flat, entry, owner;
} savedMidpoint;

VisitMidpoint capture_midpoint() {
    if (!layout119() || !savedMidpoint.owner) return {};
    return {(u8)savedMidpoint.group, (u8)savedMidpoint.subgroup, (u8)savedMidpoint.flat,
            (u8)savedMidpoint.entry, (u8)savedMidpoint.owner};
}
void restore_midpoint(VisitMidpoint flag) {
    savedMidpoint = {flag.group, flag.subgroup, flag.flat, flag.entry, flag.owner};
}
void forget_midpoint() { savedMidpoint = {}; }
bool has_midpoints() { return layout119() && s.flagCount != 0; }
static bool same_midpoint_course() {
    return savedMidpoint.owner && layout119() && IsRememberedCourseCurrent() &&
           savedMidpoint.group == gCurrentGroup && savedMidpoint.subgroup == gCurrentSubgroup;
}
int restart_area(int fallback) {
    return same_midpoint_course() && savedMidpoint.entry ? savedMidpoint.flat : fallback;
}
int restart_entry(int fallback) {
    return same_midpoint_course() && savedMidpoint.entry && savedMidpoint.flat == gCurrentFlatItemIndex
        ? savedMidpoint.entry : fallback;
}
unsigned midpoint_hash() {
    unsigned h = 0;
    auto mix = [&](unsigned v) { h = (h ^ v) * 16777619u; };
    if (savedMidpoint.owner) {
        mix(savedMidpoint.group); mix(savedMidpoint.subgroup); mix(savedMidpoint.flat);
        mix(savedMidpoint.entry); mix(savedMidpoint.owner);
    }
    // Equal score totals can hide different pickups. Include the shared
    // collection across room changes, even in rooms without a flag.
    if (collected.mask) {
        mix(collected.mask); mix(collected.count);
    }
    for (int i=0; i<s.flagCount; ++i) {
        mix(s.flags[i].owner); mix(s.flags[i].shake);
    }
    return h;
}

static void step_midpoints() {
    if (gCourseEndFlags & COURSE_END_SLOT_BITS) return;
    for (int i=0; i<s.flagCount; ++i) {
        auto &f = s.flags[i];
        if (f.shake) {
            if (f.shake == 360) {
                Vector pos(f.x,f.y,0);
                // The two banner textures identify the brother model, not
                // the seat. Route the delayed call through the player's
                // normal voice selection, including either Toad.
                SlotPlayer *claimer = f.seat < players() ? GetObjectBySlot(f.seat) : nullptr;
                if (claimer)
                    claimer->StartSoundStacked(f.owner == 2 ? SE_VOC_LU_JUMP_03 : SE_VOC_MA_JUMP_03, &pos);
            }
            f.shake -= 20;
        }
        if (f.owner) continue;
        // The optional early checkpoint must not mark a later area complete.
        if (IsRememberedCourseCurrent() && (!same_midpoint_course() ||
            (savedMidpoint.entry ? savedMidpoint.flat == gCurrentFlatItemIndex : true))) {
            f.owner = same_midpoint_course() ? savedMidpoint.owner : 1;
            continue;
        }
        const int co = FX_CosIdx((u16)f.angle), si = FX_SinIdx((u16)f.angle);
        const int x = f.x + 8*co - 36*si, y = f.y + 8*si + 36*co;
        const bool tilted = (f.angle & 0x3fff) != 0;
        const int w = tilted ? 16 : (si ? 25 : 3);
        const int h = tilted ? 24 : (si ? 3 : 25);
        for (int seat=0; seat<players(); ++seat) {
            SlotPlayer *p = GetObjectBySlot(seat);
            if (!p || !coop_player_plays(p) || p->mContainingRectId != f.room) continue;
            if (!riding(seat) && (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
            const auto &box = p->mCollider.mParams;
            int dx = x - p->mPos.x - box.mOffsetX, dy = y - p->mPos.y - box.mOffsetY;
            if ((dx < 0 ? -dx : dx) > w*Unit + box.mHalfWidth ||
                (dy < 0 ? -dy : dy) > h*Unit + box.mHalfHeight) continue;
            f.owner = GetSlotCharacter(seat) == 1 ? 2 : 1;
            f.seat = seat;
            f.shake = 720;
            SetRememberedCourseAndLowBits();
            savedMidpoint = {s.group, s.subgroup, gCurrentFlatItemIndex + int(f.area), int(f.entry), f.owner};
            if (f.event && f.event <= 64) gFlags |= 1ull << (f.event - 1);
            Vector pos(x - 4*si,y + 4*co,0);
            CreateEmitterAt(65,&pos);
            StartSoundId(SE_SYS_MID_POINT,&pos);
            break;
        }
    }
}
