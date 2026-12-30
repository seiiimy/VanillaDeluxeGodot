// 1.19 ghost-house actor. The same area file can contain unrelated rooms.
// Preload from the player's mount, but don't advance the chase outside its view.
static void load_chase() {
    auto &b = s.chase;
    if (!b.param) return;
    for (unsigned j = 0; j < gTableRecordCounts[7]; ++j) {
        const auto &r = gCourseTables[7].mRectRecords[j];
        const int x = b.x / Unit, y = -b.y / Unit;
        if (x < r.mLeft || x >= r.mLeft+r.mWidth || y < r.mTop || y >= r.mTop+r.mHeight) continue;
        b.left = r.mLeft; b.right = b.left+r.mWidth;
        b.top = r.mTop; b.bottom = b.top+r.mHeight;
        break;
    }
    b.origin = b.x;
    for (unsigned i = 0; i < gTableRecordCounts[8]; ++i) {
        const auto &zone = gCourseTables[8].mZoneRects[i];
        if (zone.mId == ((b.param >> 8) & 255)) b.limit = (zone.mLeft + zone.mWidth) * Unit;
    }
    if (!b.right || !AcquireHeapFileInActiveSlots(2699-131,0) || !AcquireHeapFileInActiveSlots(2700-131,0)) return;
    textures(2645, &b.ice, 1);
    auto *m = new ModelRenderAnimation();
    if (m && m->TryInitModelAndAnm(FindSlotFileData(2699-131),FindSlotFileData(2700-131),0,0,0)) {
        b.model = m;
        m->StartAnimation(0,0,0x800,0);
    }
}

static void chase_phase(Chase::Phase phase, int animation) {
    auto &b = s.chase;
    b.timer = 0;
    b.phase = phase;
    b.turn = 0x2800;
    b.model->StartAnimation(animation,0,animation ? 0x1000 : 0x800,0);
}

static void volley() {
    auto &b = s.chase;
    bool large = (AdvanceRandomAndCount() & 1) != 0;
    for (int i = 0; i < 3; ++i) {
        if (large != (i == 2)) continue;
        auto &shot = b.shots[i];
        int direction = i == 2 ? ((AdvanceRandomAndCount() & 1) ? 1 : -1) : (i ? -1 : 1);
        int angle = direction * ((i == 2 ? 53 : (i ? 40 : 56)) - int(AdvanceRandomAndCount() % 10)) * 65536 / 360;
        int speed = i == 2 ? 4 : 3;
        shot = {b.x + 32*Unit, b.y - 24*Unit, speed*FX_CosIdx((u16)angle),
                speed*FX_SinIdx((u16)angle), angle, i == 2 ? 16 : 8, 0, false};
    }
}

static void step_volley() {
    for (auto &shot : s.chase.shots) {
        if (!shot.radius) continue;
        shot.x += shot.vx;
        shot.y += shot.vy;
        ++shot.age;
        bool near = false;
        for (int i = 0; i < players(); ++i) {
            auto *p = GetObjectBySlot(i);
            if (!coop_player_plays(p)) continue;
            const auto &box = p->mCollider.mParams;
            int dx = (p->mPos.x + box.mOffsetX - shot.x) / Unit;
            int dy = (p->mPos.y + box.mOffsetY - shot.y) / Unit;
            if (dx < -256 || dx > 256 || dy < -256 || dy > 256) continue;
            near = true;
            if (!ready(p) || p->mInvulnerableTimer || (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
            const int w = box.mHalfWidth / Unit + shot.radius - 2;
            const int h = box.mHalfHeight / Unit + shot.radius - 2;
            if (dx < -w || dx > w || dy < -h || dy > h) continue;
            p->TryStartDamageReaction(NULL, 0, 0, SLOT_PLAYER_REACTION_KNOCK_BACK);
            shot.radius = 0;
            break;
        }
        if (!near || !shot.radius || shot.age > 300) {
            shot.radius = 0;
            continue;
        }
        const u32 tile = GetTileValueAtFixedPos(shot.x,shot.y);
        if (!tile || (tile & 0x20000) || (shot.vy > 0 && (tile & 0x80000000))) {
            shot.bounced = false;
            continue;
        }
        Vector pos(shot.x,shot.y,0x130000);
        if (shot.bounced) {
            CreateEmitters121And122At(pos);
            shot.radius = 0;
            continue;
        }
        shot.bounced = true;
        shot.vy = -shot.vy;
        shot.angle = -shot.angle;
        StartSoundId(SE_OBJ_FIREBALL_DISAPP,&pos);
    }
}

// Exclude process-specific model pointers and renderer state.
unsigned chase_hash() {
    auto &b = s.chase;
    if (!b.phase) {
        auto &f = s.finalBattle;
        if (s.rescue.tick) {
            unsigned h = (unsigned(s.rescue.tick) << 4) | s.rescue.lead;
            h = (h ^ s.rescue.participants)*16777619u;
            for (int rank : s.rescue.rank) h = (h ^ rank)*16777619u;
            return h;
        }
        if (!f.param) return s.gate.tick;
        unsigned h = f.param;
        auto add = [&](unsigned n) { h = (h ^ n)*16777619u; };
        add(f.phase); add(f.timer); add(f.left); add(f.scroll); add(f.speed); add(f.cameraX); add(f.mixTicks);
        add(f.x); add(f.y); add(f.damage); add(f.junior);
        if (f.phase == FinalBattle::Barrage) add(f.bulletVolley);
        add(f.vx); add(f.subX); add(f.action); add(f.actionTimer); add(f.actionDelay);
        add(f.targetSeat); add(f.hitTimer);
        add(f.followY); add(f.diveOrigin); add(f.diveSpeed);
        add(f.fractionX); add(f.fractionY);
        if (f.phase == FinalBattle::Defeat) add(f.victorySeats);
        for (auto &v : f.fire) {
            add(v.life);
            if (v.life) { add(v.x); add(v.y); add(v.vx); add(v.vy); }
        }
        return h;
    }
    unsigned h = b.param;
    auto mix = [&](unsigned n) { h = (h ^ n) * 16777619u; };
    mix(b.phase); mix(b.timer); mix(b.stun); mix(b.x); mix(b.scale);
    for (const auto &shot : b.shots) {
        mix(shot.radius);
        if (!shot.radius) continue;
        mix(shot.x); mix(shot.y); mix(shot.vx); mix(shot.vy); mix(shot.age); mix(shot.bounced);
    }
    return h;
}

static void step_chase() {
    auto &b = s.chase;
    if (!b.model || b.phase == Chase::Defeat || (gCourseEndFlags & COURSE_END_SLOT_BITS)) return;
    SlotPlayer *lead = nullptr;
    for (int i = 0; i < players(); ++i) {
        auto *p = GetObjectBySlot(i);
        if (!coop_player_plays(p)) continue;
        int x = p->mPos.x / Unit, y = -p->mPos.y / Unit;
        if (x < b.left || x >= b.right || y < b.top || y >= b.bottom) continue;
        if (!lead || p->mPos.x > lead->mPos.x) lead = p;
    }
    if (!lead) return;
    Vector pos(b.x,b.y,0x220000);
    if (!b.phase) {
        b.scale = 80*Unit;
        chase_phase(Chase::Intro,0);
        StartSoundId(SE_EMY_FO_GLOW_UP,&pos);
    }
    if (gFlags & (1ull << ((b.param & 255)-1))) {
        for (auto &shot : b.shots) shot.radius = 0;
        chase_phase(Chase::Defeat,2);
        gSharedSlotIndex = lead->mOwnerSlot;
        gCourseEndFlags |= COURSE_END_SLOT0_BIT;
        StopSeqAndClearRequest(60);
        for (int i = 0; i < players(); ++i) {
            auto *p = GetObjectBySlot(i);
            if (coop_player_plays(p)) p->TryEnterInertAction(1);
        }
        return;
    }
    // The view advances with the pursuer. Bound every active seat, including
    // the single surviving rider on a shared camera. Stop advancing at the end
    // of the actor's location, where the level widens for the switch.
    const int zoom = int((b.param >> 16) & 255) << 8;
    int left = b.phase == Chase::Intro ? b.origin + 80*Unit : b.x;
    bool limited = left < b.limit;
    for (int i = 0; i < players(); ++i) {
        auto *p = GetObjectBySlot(i);
        if (!p || p->mPos.y > -b.top*Unit || p->mPos.y <= -b.bottom*Unit) continue;
        int z = gZoom[i];
        if (z < zoom) SetSlotZoom(z + (zoom-z < 16 ? zoom-z : 16), i);
        gSlotRectLeftRightFixed[i][0] = limited ? left : b.left*Unit;
        gSlotRectLeftRightFixed[i][1] = limited ? left + zoom*256 : b.right*Unit;
    }
    b.model->mFrameIndexCounter.AdvanceFrame();
    step_volley();
    if (b.stun) {
        if (!--b.stun) b.model->StartAnimation(0,0,0x800,0);
        return;
    }
    ++b.timer;
    switch (b.phase) {
    case Chase::Intro:
        if (b.timer >= 20 && b.timer <= 148) b.x += 0xa00;
        if (b.timer == 158) {
            b.model->StartAnimation(1,0,0x1000,0);
            StartSoundId(SE_EMY_TERESA,&pos);
        }
        if (b.timer == 245) chase_phase(Chase::Pursuit,0);
        return;
    case Chase::Pursuit:
        b.x += 0xa00;
        if (b.timer == 300) {
            chase_phase((AdvanceRandomAndCount() & 1) ? Chase::Spin : Chase::Charge,4);
            StartSoundId(SE_EMY_TERESA,&pos);
        }
        break;
    case Chase::Spin:
        if (b.timer < 85) b.turn += 2385;
        if (b.timer == 85) {
            b.turn = 0x2800;
            volley();
        }
        if (b.timer == 95) chase_phase(Chase::Pursuit,0);
        break;
    case Chase::Charge:
        if (b.timer == 61) b.model->StartAnimation(3,0,0x1000,0);
        if (b.timer > 60 && b.timer < 350) b.x += 0x1a00;
        if (b.timer == 350) chase_phase(Chase::Pursuit,0);
        break;
    default: break;
    }
    for (int i = 0; i < players(); ++i) {
        auto *p = GetObjectBySlot(i);
        if (!ready(p) || p->mInvulnerableTimer || (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
        const auto &box = p->mCollider.mParams;
        int dx = (p->mPos.x + box.mOffsetX - b.x) / Unit;
        int dy = (p->mPos.y + box.mOffsetY - b.y) / Unit;
        if (dx*dx+dy*dy > 84*84) continue;
        p->StartKnockBack(NULL,4*Unit,3*Unit);
        b.stun = 120;
        b.model->StartAnimation(4,0,0x1000,0);
        StartSoundId(SE_EMY_TERESA,&pos);
        break;
    }
}

// CourseScene changes state as soon as it sees the winning slot. Use that
// state's clock for the defeat sequence, then let its normal fade save the exit.
void step_end() {
    auto &b = s.chase;
    if (b.phase != Chase::Defeat) return;
    ++b.timer;
    if (b.scale) b.model->mFrameIndexCounter.AdvanceFrame();
    if (b.timer > 35 && b.scale) {
        b.scale -= Unit;
        b.x += Unit/2;
        if (!b.scale) {
            Vector pos(b.x,b.y,0x220000);
            StartSoundId(SE_PLY_STAR_ATTACK,&pos);
            CreateEmitters121And122At(pos);
        }
    }
    if (b.timer == 290) {
        SetRevealPathRowFromFlagWord(b.param);
        gCourseEndFlags |= 0x10;
    }
}

static void draw_chase() {
    auto &b = s.chase;
    if (!b.scale) return;
    auto *matrix = &b.model->mDrawMatrix;
    WriteTranslationMatrix(matrix,b.x,b.y,0x220000);
    ConcatRotationMatrixY(matrix,b.turn);
    Vector scale(b.scale,b.scale,b.scale);
    b.model->DrawWithScale(&scale);
}
