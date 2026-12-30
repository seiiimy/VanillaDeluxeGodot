// The last flag door in H12_3 loads J05_1. This is a separate room
// with a real switch block. Event 2 opens the door in the battle room.
// Only the block's event 1 in this room starts the rescue.
static void load_rescue() {
    auto &r = s.rescue;
    textures(2707, r.art, 2);
    if (AcquireHeapFileInActiveSlots(1594-131,0) && AcquireHeapFileInActiveSlots(1593-131,0)) {
        auto *m = new ModelRenderAnimation();
        if (m && m->TryInitModelAndAnm(FindSlotFileData(1594-131),FindSlotFileData(1593-131),0,0,0)) {
            r.model = m;
            m->StartAnimation(0,0,Unit,0);
        }
    }
    gTimeRemainingGateFlags |= 0x10;
    gCourseGateFlags |= 1;
}

static void step_rescue() {
    auto &r = s.rescue;
    if (gCourseEndFlags & COURSE_END_SLOT_BITS) return;
    if (!r.tick && !(gFlags & 1)) {
        if (r.model) r.model->mFrameIndexCounter.AdvanceFrame();
        return;
    }
    // The carrier may be the only available player. Detach the pair
    // before selecting a lead or assigning either participant a position.
    release_party();
    unsigned present = 0;
    for (int i=0; i<players(); ++i)
        if (ready(GetObjectBySlot(i))) present |= 1u << i;
    const unsigned joined = present & ~r.participants;
    if (present != r.participants) {
        r.participants = present;
        if (!r.tick || !(present & (1u << r.lead))) {
            int best = 0x7fffffff;
            for (int i=0; i<players(); ++i) if (present & (1u << i)) {
                int d = GetObjectBySlot(i)->mPos.x-r.x;
                if (d < 0) d = -d;
                if (d < best) { best = d; r.lead = i; }
            }
        }
        for (int &rank : r.rank) rank = 0;
        for (int i=0; i<players(); ++i) {
            if (i == r.lead || !(present & (1u << i))) continue;
            auto *p = GetObjectBySlot(i);
            r.rank[i] = 1;
            for (int j=0; j<players(); ++j) {
                if (j == r.lead || !(present & (1u << j))) continue;
                auto *q = GetObjectBySlot(j);
                if (q->mPos.x > p->mPos.x || (q->mPos.x == p->mPos.x && j < i)) ++r.rank[i];
            }
        }
    }
    // Wait through a simultaneous return. No slot can own the course
    // result until someone is back under ordinary player control.
    if (!present) return;
    if (r.model) r.model->mFrameIndexCounter.AdvanceFrame();
    auto *lead = GetObjectBySlot(r.lead);
    const int t = ++r.tick - 60;
    if (t == 1) {
        StopSeqAndClearRequest(30);
        StartSeqUnlessCurrent(0x6f,0);
        Vector pos(r.x,r.y,0);
        StartSoundId(SE_EMY_WANWAN_GACHI,&pos);
    }
    if (r.model) {
        if (t == 5) r.model->StartAnimation(6,0x40000000,Unit,0);
        if (t == 50) r.model->StartAnimation(7,0,Unit,0);
        if (t == 210) r.model->StartAnimation(8,0x40000000,Unit,0);
        if (t == 230) r.model->StartAnimation(9,0,Unit,0);
        if (t == 490 && lead)
            r.model->StartAnimation(!lead->mPower || lead->mPower == 4 ? 11 : 10,0x40000000,Unit,0);
    }
    for (int i = 0; i < players(); ++i) {
        auto *p = GetObjectBySlot(i);
        if (!(present & (1u << i))) continue;
        bool entering = (joined & (1u << i)) != 0;
        if (entering) {
            p->mFacing = 0;
            p->mRotation.mAngleY = 0x3000;
        }
        if (entering || t == 50 || t == 230 || t == 300 || t == 330 || t == 565) {
            int pose = t < 50 ? 0 : t < 230 ? 0x8a : t < 300 ? 1 :
                       t < 330 ? 0 : t < 565 ? 0x8b : 0x87;
            p->StartAnm(pose,pose == 0x8a || pose == 0x8b ? 0x40000000 : 1,0,Unit,0);
        }
        // The switch disappears during the pound. Complete the fall
        // instead of freezing on the spot where its top used to be.
        const int floor = r.y - 80*Unit;
        if (t >= 300) p->mPos.y = floor;
        else if (p->mPos.y > floor) {
            int dy = p->mPos.y - floor;
            p->mPos.y -= dy < 4*Unit ? dy : 4*Unit;
        }
        const int target = r.x - (18 + 18*r.rank[i]) * Unit;
        if (t > 300) p->mPos.x = target;
        if (t > 230 && t <= 300) {
            const int dx = target - p->mPos.x;
            // Keep the usual one-pixel walk, but let distant helpers
            // catch up before the fixed frame-300 pose. Recompute from
            // the current position so rollback needs no extra state.
            const int remaining = 301 - t;
            const int distance = dx < 0 ? -dx : dx;
            int stride = (distance + remaining - 1) / remaining;
            if (stride < Unit) stride = Unit;
            p->mPos.x += dx < -stride ? -stride : dx > stride ? stride : dx;
            // Keep the whole party in the closing shot.
            if (t < 300) SetSlotZoom(Unit - (t-230)*(players()>1 ? 17 : 26),i);
        }
        if (entering && t >= 300) SetSlotZoom(Unit-69*(players()>1 ? 17 : 26),i);
    }
    if (t == 330 && lead) StartSoundId(GetSlotCharacter(r.lead) ? SE_VOC_LU_WIN : SE_VOC_MA_WIN,&lead->mPos);
    if (t == 565 && lead) StartSoundId(GetSlotCharacter(r.lead) ? SE_VOC_L_HOEE : SE_VOC_M_HOEE,&lead->mPos);
    // The rescue has its own fade before the course exit. Derive the
    // brightness from the cutscene clock (0 at 721, black at 737).
    if (t >= 721 && t <= 737) {
        const u16 brightness = t == 721 ? 0 : 0x8000 | (t - 721);
        reg_GX_MASTER_BRIGHT = brightness;
        reg_GXS_DB_MASTER_BRIGHT = brightness;
    }
    if (t == 737) {
        gTimeRemainingGateFlags &= ~0x10;
        gCourseGateFlags &= ~1;
        gSharedSlotIndex = r.lead;
        SetRevealPathRowFromFlagWord(0);
        gCourseEndFlags |= COURSE_END_SLOT0_BIT | 0x10;
    }
}

static void draw_rescue() {
    auto &r = s.rescue;
    const int t = r.tick - 60;
    int fall = t <= 50 ? 0 : t < 211 ? t-50 : 161;
    quad(r.art[1],r.x,r.y-9*Unit,8,132,8,128,0,0x60000);
    if (r.model) {
        auto *matrix = &r.model->mDrawMatrix;
        WriteTranslationMatrix(matrix,r.x,r.y-fall*(Unit/2),0x80000);
        ConcatRotationMatrixY(matrix,t < 5 ? 0xa000 : 0xd000);
        Vector scale(Unit,Unit,Unit);
        r.model->DrawWithScale(&scale);
    }
    quad(r.art[0],r.x,r.y+50*Unit,64,112,64,112,0,0xa0000,16);
}
