// H12_3. Geometry and events come from the mounted campaign. The two models
// use the same transform. Only simulation code advances the encounter.
static ModelRenderAnimation *final_model(int file, int speed) {
    if (!AcquireHeapFileInActiveSlots(file - 131,0) ||
        !AcquireHeapFileInActiveSlots(file + 1 - 131,0)) return nullptr;
    auto *m = new ModelRenderAnimation();
    if (!m || !m->TryInitModelAndAnm(FindSlotFileData(file-131), FindSlotFileData(file+1-131),0,0,0))
        return nullptr;
    m->StartAnimation(0,0,speed,0);
    return m;
}

static void load_final() {
    auto &f = s.finalBattle;
    if (!f.param) return;
    for (unsigned j = 0; j < gTableRecordCounts[7]; ++j) {
        const auto &r = gCourseTables[7].mRectRecords[j];
        if (f.startX < r.mLeft || f.startX >= r.mLeft+r.mWidth ||
            f.floorY < r.mTop || f.floorY >= r.mTop+r.mHeight) continue;
        f.room = r.mId;
        f.right = r.mLeft + r.mWidth;
        f.bottom = r.mTop + r.mHeight;
        break;
    }
    for (unsigned j = 0; j < gTableRecordCounts[8]; ++j) {
        const auto &z = gCourseTables[8].mZoneRects[j];
        if (z.mId < 4) f.zone[z.mId] = z.mLeft;
    }
    if (!f.zone[0] || !f.right) return;
    f.body = final_model(2704,Unit);
    f.copter = final_model(2702,2*Unit);
    if (!f.body || !f.copter) return;
    LoadKoopaJrFilesAndObjVramFiles();
    LoadBombheiFiles();
    LoadKillerNsbmd();
    LoadMagKillerNsbmd();
    AcquireHeapFileInActiveSlots(0x616,0); // enemy/yajirusi_r.nsbmd
    textures(2706,&f.flame,1);
    f.x = f.startX - 75;
    f.y = f.floorY - 224;
    f.angle = -0x1000;
    f.left = f.zone[0];
}

// During the duel the camera is anchored to zone zero. Follow the same
// scrolling window for every seat, including while a player is returning.
// Keep vertical tracking, shake and the exit transition in the game camera.
bool final_camera_x(int &center) {
    const auto &f = s.finalBattle;
    if (!f.param || !f.cameraX || f.phase == FinalBattle::Wait ||
        f.phase == FinalBattle::Done || (gCourseEndFlags & COURSE_END_SLOT_BITS)) return false;
    center = f.cameraX;
    return true;
}

static int final_right_edge() {
    const auto &f = s.finalBattle;
    return f.left + 288 < f.right ? f.left + 288 : f.right;
}

static void final_camera_step() {
    auto &f = s.finalBattle;
    int target = (f.left+144)*Unit + f.scroll;
    const int end = f.right*Unit - gViewWidth[0]/2;
    if (target > end) target = end;
    int delta = target-f.cameraX;
    f.cameraX += delta < -0x1200 ? -0x1200 : delta > 0x1200 ? 0x1200 : delta;
}

// Control the existing sequence handle only. A delayed start or temporary
// replacement by another cue must not apply the boss mix to the wrong song.
static void final_mix() {
    auto &f = s.finalBattle;
    if (gCurrentSeqNo != 0x15 || gSeqStartDelayCount >= 0 ||
        (unsigned)gCurrentSeqPlayerIndex > 1 || f.phase >= FinalBattle::Defeat) {
        f.audioSlot = 0;
        return;
    }
    auto *handle = &gSeqPlayerSlots[gCurrentSeqPlayerIndex].mUnk_00;
    if (!handle->mPlayer) {
        f.audioSlot = 0;
        return;
    }
    int layer = f.mixTicks*127/240;
    int distance = f.left+256 - f.right + 288;
    int drum = f.phase < FinalBattle::Follow || distance <= 0 ? 0 :
        distance >= 256 ? 127 : distance*127/256;
    int slot = gCurrentSeqPlayerIndex+1;
    if (f.audioSlot != slot || layer != f.layerVolume)
        NNS_SndPlayerSetTrackVolume(handle, 0xc0, layer);
    if (f.audioSlot != slot || drum != f.drumVolume)
        NNS_SndPlayerSetTrackVolume(handle, 0x100, drum);
    f.audioSlot = slot;
    f.layerVolume = layer;
    f.drumVolume = drum;
}

static int final_x() { return s.finalBattle.x*Unit + s.finalBattle.fractionX; }
static int final_y() { return s.finalBattle.y*Unit + s.finalBattle.fractionY; }

static void draw_final() {
    auto &f = s.finalBattle;
    if (!f.body || !f.copter || f.phase >= FinalBattle::Defeat) return;
    Vector scale(Unit,Unit,Unit);
    ModelRenderAnimation *parts[] = {f.body,f.copter};
    for (auto *part : parts) {
        WriteTranslationMatrix(&part->mDrawMatrix,final_x(),-final_y(),0x220000);
        ConcatRotationMatrixY(&part->mDrawMatrix,f.angle);
        part->DrawWithScale(&scale);
    }
}

static void final_sound(int id) {
    Vector pos(final_x(),-final_y(),0x220000);
    StartSoundId(id,&pos);
}

static void final_phase(FinalBattle::Phase phase, int anim=0) {
    auto &f = s.finalBattle;
    const auto previous = f.phase;
    f.phase = phase;
    f.timer = 0;
    if (phase == FinalBattle::ChaseIntro) f.actionTimer = 0;
    if (phase == FinalBattle::Defeat) {
        // step_final no longer ticks fire in the win scene. Retire it
        // here so no frozen projectile survives the reveal of the exit.
        for (auto &v : f.fire) v.life = 0;
        release_party(f.room);
        f.victorySeats = 0;
    }
    if (phase == FinalBattle::Dive) {
        f.action = 0;
        f.diveOrigin = f.x*Unit + f.subX;
        f.fractionX = f.subX;
        f.vx = f.subX = f.diveSpeed = 0;
    }
    if (phase == FinalBattle::Follow) {
        f.followY = final_y();
        f.fractionX = f.fractionY = f.diveOrigin = f.diveSpeed = 0;
        if (previous == FinalBattle::Dive) f.copter->StartAnimation(0,0,2*Unit,0);
        f.vx = f.subX = 0;
        f.action = f.actionTimer = f.actionDelay = 0;
    }
    f.body->StartAnimation(anim,0,Unit,0);
    if (phase == FinalBattle::Dive || phase == FinalBattle::Rise)
        f.copter->StartAnimation(0,0,phase == FinalBattle::Dive ? 5*Unit : 2*Unit,0);
}

// The DS actor stores its lower left corner. Our quad and collision routines
// both use the centre. Count down the lifetime only on contact with terrain.
static void final_flame(int column) {
    auto &f = s.finalBattle;
    for (auto &v : f.fire) if (!v.life) {
        v = {(column+8)*Unit, -(f.floorY-200)*Unit, 0, -0x1800, 181};
        Vector pos(v.x,v.y,0);
        StartSoundId(SE_OBJ_FIREBALL_DISAPP,&pos);
        break;
    }
}

static void final_update_flames() {
    auto &f = s.finalBattle;
    for (auto &v : f.fire) if (v.life) {
        int row = -v.y/Unit+8;
        if (row >= f.bottom) {
            v.life = 0;
            continue;
        }
        u32 tile = GetTileValueAt(v.x/Unit,row);
        Vector pos(v.x,v.y,0x220000);
        if (tile && !(tile & 0x20000)) {
            if (!--v.life) {
                CreateEmitterAt(0xac,&pos);
                CreateEmitterAt(0xad,&pos);
                continue;
            }
        } else {
            if ((f.timer+v.x/Unit)%4 == 0) CreateEmitterAt(130,&pos);
            v.y += v.vy;
        }
        if ((f.timer+v.x/Unit)%3 == 0) CreateEmitterAt(121,&pos);
    }
}

static bool final_stomp(int centre, int row, int slot) {
    bool broken = false, solid = false;
    for (int x=centre-24; x<=centre+24; x+=16) {
        const u32 tile = GetTileValueAt(x,row);
        const unsigned type = (tile>>16)&255;
        if (type == 1 || tile == 0x80000000u) solid = true;
        else if (type == 5 || type == 8 || type == 16) {
            gTileMapView->ReplaceTileValue(x,row,0,slot);
            Vector pos((x&~15)*Unit,~((row&~15)*Unit),0x220000);
            unsigned material = type == 5 ? 3 : type == 16 ? 0 : (tile & 15);
            if (type == 8 && !material) material = 4;
            // A boss impact belongs to no player. Slot zero may already
            // be gone, and its power must not change the debris variant.
            unsigned init = 0x30 | (unsigned(coop_nobody())<<16) | (material<<20);
            if (!CreateWithStartValues(PROCESS_KIND_TIMED_BUMP,init,&pos,0,0,0))
                CreateEmitters121And122At(pos);
            StartSoundId(SE_OBJ_BLOCK_BREAK,&pos);
            broken = true;
        }
    }
    if (solid || broken) final_sound(SE_EMY_OLKP_LAND);
    if (solid) return true;
    // A dive removes one layer of a stacked bridge. Only an unsupported
    // layer lets the boss continue through the floor on the same dive.
    if (broken && row+16 < s.finalBattle.bottom) {
        for (int x=centre-24; x<=centre+24; x+=16) {
            const u32 tile = GetTileValueAt(x,row+16);
            const unsigned type = (tile>>16)&255;
            if (tile == 0x80000000u || type == 1 || type == 5 || type == 8 || type == 16)
                return true;
        }
    }
    return false;
}

static void final_throw_bomb() {
    auto &f = s.finalBattle;
    Vector pos(f.x*Unit, -(f.y-20)*Unit, 0x100000);
    auto *bomb = CreateWithStartValuesAs<Bombhei>(PROCESS_KIND_BOMBHEI,0x31000200,&pos,0,0,0);
    if (!bomb) return;
    const bool left = f.vx < 0;
    int speed = (left ? -f.vx : f.vx) + 0x200;
    if (speed < 2*Unit) speed = 2*Unit;
    bomb->mFacing = left ? 1 : 0;
    bomb->mRotation.mAngleY = left ? -0x2000 : 0x2000;
    bomb->mVelocity.x = left ? -speed : speed;
    bomb->mVelocity.y = 0x2380;
    final_sound(SE_EMY_OLKP_FALL_DOWN);
}

static KoopaJr *final_spawn_junior() {
    auto &f = s.finalBattle;
    Vector start(f.startX*Unit,-(f.floorY+8)*Unit,0);
    auto *jr = CreateWithStartValuesAs<KoopaJr>(PROCESS_KIND_KOOPA_JR,0x01020001,&start,0,0,0);
    if (jr) {
        f.junior = jr->mId;
        jr->mDamage = f.damage;
    }
    return jr;
}

// Keep the curve in pixels and the approach velocity in fixed point so
// ARM64 and Windows agree on the frame that crosses the baseline.
static void final_duel_motion(int lead) {
    auto &f = s.finalBattle;
    const int baseline = f.floorY-96;
    const int centre = f.zone[0]+144;
    if (f.timer == 1) {
        f.subX = f.actionTimer = 0;
        f.action = f.damage > 0x30 ? 0 : f.damage ? 3 : 1;
        f.vx = f.action == 1 ? -5000 : 0;
        f.x = f.action == 1 ? f.startX-75 : centre;
        f.y = baseline + (f.action == 1 ? 16 : 12);
    }
    int speed = f.vx;
    if (f.action == 1 || f.action == 3) {
        const int start = f.action == 1 ? f.startX-75 : centre;
        const int end = f.zone[0]+(f.action == 1 ? 224 : 240);
        const int span = end-start;
        speed += 10000/30;
        if (speed > 10000) speed = 10000;
        f.subX += speed;
        f.x += f.subX/Unit;
        f.subX %= Unit;
        int x = f.x-start;
        int height = f.action == 1 ? 16 : 12;
        // Pass through (0,height), (32,height+16), (span,0).
        if (span > 32) {
            f.y = baseline + height + x/2 -
                (height+span/2)*x*(x-32)/(span*(span-32));
        }
        if (x >= span) {
            f.x = end;
            f.y = baseline;
            f.action = f.action == 3 ? 2 : 0;
            speed = f.subX = 0;
        }
    } else if (f.action == 2) {
        // Repeated passes between the two sides after the first volley.
        int direction = f.actionTimer ? 1 : -1;
        speed += direction*(12000/30);
        if (speed > 12000) speed = 12000;
        if (speed < -12000) speed = -12000;
        f.subX += speed;
        f.x += f.subX/Unit;
        f.subX %= Unit;
        int offset = f.x-centre;
        f.y = baseline + 48 - offset*offset/192;
        if (offset < -96) f.actionTimer = 1;
        if (offset > 96) f.actionTimer = 0;
    } else {
        int limit = f.damage ? 14000 : 10000;
        int acceleration = f.damage ? 200 : 140;
        speed += (lead < f.x ? -acceleration : acceleration);
        if (speed > limit) speed = limit;
        if (speed < -limit) speed = -limit;
        f.subX += speed;
        f.x += f.subX/Unit;
        f.subX %= Unit;
        if (f.x < f.left || f.x > f.left+288) {
            f.x = f.x < f.left ? f.left : f.left+288;
            speed = f.subX = 0;
        }
        f.y = baseline+16 - 19*FX_SinIdx((u16)(f.timer*5215/16))/Unit;
    }
    f.vx = speed;
    f.angle = speed > Unit/2 ? Unit : speed < -Unit/2 ? -Unit : 2*speed;
}

static void final_follow(int lead) {
    auto &f = s.finalBattle;
    const int dx = lead-f.x;
    const int direction = dx < 0 ? -1 : 1;
    int zone = 0;
    for (int i=1; i<4; ++i) if (f.zone[i] && f.x>f.zone[i]) zone = i;
    // Use the same simulation RNG as Junior. Remain in pursuit for 30
    // frames after each throw before committing to the next attack.
    const int line = (f.floorY-96)*Unit;
    if (f.followY > line) {
        f.followY -= 0x140;
        if (f.followY < line) f.followY = line;
    } else if (!f.action && ++f.actionTimer > 30) {
        f.action = 1+((AdvanceRandomAndSetCallerWrapper() >> 16)&1);
        if (f.action == 2) f.actionDelay = 20 + (AdvanceRandomAndSetCallerWrapper() >> 16)%80;
        f.actionTimer = 0;
    } else if (f.action == 1) {
        if (!f.actionTimer) {
            if (dx*f.vx > 0) {
                f.body->StartAnimation(2,0,Unit,0);
                f.actionTimer = 1;
            }
        } else {
            ++f.actionTimer;
            if (f.actionTimer == 35) final_throw_bomb();
            if (f.actionTimer >= 60) {
                f.body->StartAnimation(0,0,Unit,0);
                f.action = f.actionTimer = 0;
            }
        }
    } else if (f.action == 2 && f.actionTimer++ > f.actionDelay) {
        if (dx > -32 && dx < 32) {
            final_phase(FinalBattle::Dive);
            return;
        }
        f.actionTimer = f.actionDelay - (AdvanceRandomAndSetCallerWrapper() >> 16)%20;
    }
    const int limit = zone == 1 ? 12000 : 10000;
    const int brake = zone == 1 ? 150 : 100;
    f.vx += direction*(zone == 1 ? 170 : 140);
    if (f.vx > limit) f.vx = limit;
    if (f.vx < -limit) f.vx = -limit;
    int next = f.x*Unit + f.subX + f.vx;
    if (next > final_right_edge()*Unit) f.vx -= brake;
    if (next < f.left*Unit) f.vx += brake;
    f.angle = f.vx*2;
    if (f.angle > Unit) f.angle = Unit;
    if (f.angle < -Unit) f.angle = -Unit;
    f.subX += f.vx;
    f.x += f.subX/Unit;
    f.subX %= Unit;
    f.fractionX = f.subX;
    int height = f.followY - 12*FX_SinIdx((u16)(unsigned(f.timer)*5215u/15));
    f.y = height/Unit;
    f.fractionY = height%Unit;
}

// Holding a shell or a bomb must not make a player disappear from the
// encounter. The normal damage handler takes care of dropping a held object.
static bool final_active(SlotPlayer *a) {
    return coop_player_plays(a) && a->mContainingRectId == s.finalBattle.room &&
        !a->mActionsBlocked && !coop_player_carried(a)
        && !(a->mMotionFlags & PLAYER_FLAG_GOAL_POLE_GRABBED)
        && a->mActionFunc == &SlotPlayer::AdvanceDefaultAction;
}

static void final_contact(SlotPlayer *a) {
    auto &f = s.finalBattle;
    const auto &box = a->mCollider.mParams;
    // Use the current collision dimensions (including ducking and tiny
    // powers) and the two separate damaging areas above and below the pod.
    int cx = a->mPos.x + box.mOffsetX;
    int cy = a->mPos.y + box.mOffsetY;
    int dx = cx - final_x();
    int dy = cy + final_y();
    int ax = dx < 0 ? -dx : dx;
    bool rotor = ax < 16*Unit + box.mHalfWidth &&
        dy > -36*Unit - box.mHalfHeight && dy < -28*Unit + box.mHalfHeight;
    bool face = ax < 18*Unit + box.mHalfWidth &&
        dy > 30*Unit - box.mHalfHeight && dy < 54*Unit + box.mHalfHeight;
    bool shell = a->mPower == SLOT_PLAYER_STATE_POWER_BLUE_SHELL && a->mAnimationIndex == 0x6e;
    bool hurt = false;
    for (const auto &v : f.fire) if (v.life) {
        int x = cx-v.x, y = cy-v.y;
        if (x > -5*Unit - box.mHalfWidth && x < 5*Unit + box.mHalfWidth &&
            y > -5*Unit - box.mHalfHeight && y < 5*Unit + box.mHalfHeight) {
            hurt = true;
            break;
        }
    }
    if ((rotor || face) && !shell) hurt = true;
    if (hurt) {
        if (a->TryStartDamageReaction(NULL,0,0,SLOT_PLAYER_REACTION_KNOCK_BACK) &&
            (rotor || face) && !shell)
            f.hitTimer = 4;
        return;
    }
    // The shell of the pod pushes laterally. Side contact is distinct
    // from taking a hit from its face or propeller.
    int reach = 28*Unit + box.mHalfWidth;
    if (ax >= reach || dy <= -24*Unit - box.mHalfHeight || dy >= 30*Unit + box.mHalfHeight)
        return;
    int sign = dx < 0 || (!dx && a->mFacing == 0) ? -1 : 1;
    int x = final_x() + sign*reach - box.mOffsetX;
    if (x < (f.left+8)*Unit) x = (f.left+8)*Unit;
    if (x > (final_right_edge()-8)*Unit) x = (final_right_edge()-8)*Unit;
    a->mPos.x = x;
    if (shell) {
        a->RequestPowerOneForListedPowers();
        return;
    }
    a->mVelocity.x = sign*3*Unit;
    a->mFacing = sign < 0;
    StartSoundId(SE_PLY_CLASH_2,&a->mPos);
}

static void final_dive(SlotPlayer *lead, int tick) {
    auto &f = s.finalBattle;
    if (f.angle > 0x180) f.angle -= 0x180;
    else if (f.angle < -0x180) f.angle += 0x180;
    else f.angle = 0;
    // Keep the windup stationary vertically. Sample the shared RNG once
    // per tick relative to the launch point so the vibration cannot drift.
    if (f.diveSpeed < 5*Unit) f.diveSpeed += 0x550;
    int x = f.diveOrigin + int(AdvanceRandomAndSetCallerWrapper() % (4*Unit)) - 2*Unit;
    f.x = x/Unit;
    f.fractionX = x%Unit;
    if (tick <= 40) return;
    int y = final_y();
    if (f.y+24 < f.bottom) {
        Vector trail(x,-y-48*Unit,0x220000);
        CreateEmitterAt(159,&trail);
        if (final_stomp(f.x,f.y+24,lead->mOwnerSlot)) {
            Vector impact(x,-y-32*Unit,0);
            CreateEmitterAt(52,&impact);
            StartShakeOnMatchingSlots(8,lead->mContainingRectId);
            final_phase(FinalBattle::Rise);
            return;
        }
    }
    y += f.diveSpeed;
    f.y = y/Unit;
    f.fractionY = y%Unit;
    if (y <= (f.bottom+384)*Unit) return;
    if (f.left < f.right-256) {
        f.y = f.floorY-80;
        f.fractionY = 0;
        final_phase(FinalBattle::Follow);
    } else {
        final_sound(SE_EMY_OLKP_CRY);
        final_sound(SE_EMY_OLKP_FALL_DOWN);
        final_phase(FinalBattle::Defeat);
    }
}

static void step_final() {
    auto &f = s.finalBattle;
    if (!f.body || !f.copter || f.phase == FinalBattle::Done || (gCourseEndFlags & COURSE_END_SLOT_BITS)) return;
    SlotPlayer *p = nullptr;
    const int count = players();
    for (int i=0; i<players(); ++i) {
        auto *a = GetObjectBySlot(i);
        if (!final_active(a)) continue;
        if (!p || p->mPos.x < a->mPos.x) p = a;
    }
    if (!p) return;
    // The leading seat opens the arena. Keep one target per attack so
    // two players crossing paths cannot make the pursuit oscillate.
    // A returning or eliminated seat gives way immediately.
    bool cycle = (f.phase == FinalBattle::Duel && !f.timer) ||
        (f.phase == FinalBattle::Follow && !f.action && !f.actionTimer &&
         f.followY <= (f.floorY-96)*Unit);
    int first = f.targetSeat ? f.targetSeat-1+int(cycle) : p->mOwnerSlot;
    SlotPlayer *target = p;
    for (int n=0; n<count; ++n) {
        int slot = (first+n)%count;
        auto *a = GetObjectBySlot(slot);
        if (!final_active(a) || (a->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
        if (cycle && a->mInvulnerableTimer) continue;
        target = a;
        if (f.phase == FinalBattle::Duel || f.phase == FinalBattle::Follow) f.targetSeat = slot+1;
        break;
    }
    bool plunging = f.phase == FinalBattle::Dive && f.timer >= 19;
    bool recovering = f.phase == FinalBattle::Rise && f.timer < 20;
    if (f.hitTimer && !plunging && !recovering && !--f.hitTimer &&
        f.phase != FinalBattle::ChaseIntro && f.phase != FinalBattle::Defeat)
        final_sound(SE_PLY_TARZAN_ROPE);
    const int aim = target->mPos.x / Unit;
    const int hover = f.floorY - 80;
    f.body->mFrameIndexCounter.AdvanceFrame();
    f.copter->mFrameIndexCounter.AdvanceFrame();
    if (f.phase == FinalBattle::Wait) {
        if (p->mPos.x < (f.left+24)*Unit) return;
        gFlags |= 1ull << (((f.param >> 8)&255)-1);
        f.cameraX = gViewLeftBeforeShake[0] + gViewWidth[0]/2;
        release_party(f.room);
        final_phase(FinalBattle::Intro);
    }
    final_camera_step();
    // The first fade spans the roar and the start of pursuit. The attack
    // timer resets on each dive, so retain this clock across phase changes.
    if (f.mixTicks < 240 && ((f.phase == FinalBattle::ChaseIntro && f.actionTimer >= 199) ||
        (f.phase >= FinalBattle::Follow && f.phase < FinalBattle::Defeat))) ++f.mixTicks;
    if (f.phase != FinalBattle::Intro || f.timer) final_mix();
    int t = ++f.timer;
    if (f.phase >= FinalBattle::Follow && f.phase < FinalBattle::Defeat && f.y < f.bottom) {
        Vector rotor(final_x(),-final_y(),0x220000);
        StartSoundIdUnlessRunning(plunging ? SE_PLY_MONKEY_BARS : SE_PLY_CANNON_BACK_SHOT,&rotor);
    }
    if (f.phase == FinalBattle::Intro) {
        if (t == 1) {
            gTimeRemainingGateFlags |= 0x10;
            StopSeqAndClearRequest(30);
            StartSeqUnlessCurrent(0x15,0);
            final_mix();
        }
        if (f.y < hover) f.y += 1+(hover-f.y)/40;
        if (t == 180) f.body->StartAnimation(1,0,Unit,0);
        if (t == 230) {
            StartShakeOnMatchingSlots(6,p->mContainingRectId);
            final_sound(SE_EMY_OLKP_BARK);
        }
        if (t == 340) f.body->StartAnimation(0,0,Unit,0);
        if (t >= 470 && final_spawn_junior()) {
            gTimeRemainingGateFlags &= ~0x10;
            final_phase(FinalBattle::Duel);
        }
        return;
    }
    if (f.phase == FinalBattle::Duel || f.phase == FinalBattle::Barrage) {
        KoopaJr *jr = FindObjectById<KoopaJr>(f.junior);
        // Losing a despawned actor is not evidence of a win. Recover at
        // the last confirmed damage stage and hold the attack timer.
        if (!jr) {
            --f.timer;
            final_spawn_junior();
            return;
        }
        if (jr->mDamage >= 0x90) {
            jr->RequestEnd();
            f.x = f.left+144;
            f.y = f.floorY-224;
            f.angle = 0;
            final_phase(FinalBattle::ChaseIntro);
            return;
        }
        // Creation can reset damage after the replacement was requested.
        // Keep every observed hit, but latch the pattern on the opening hit:
        // crossing 0x30 mid-flight must not retime an attack already underway.
        if (jr->mDamage < f.damage) jr->mDamage = f.damage;
        if (jr->mDamage > f.damage) {
            f.damage = jr->mDamage;
            if (f.phase == FinalBattle::Duel) {
                f.bulletVolley = f.damage <= 0x30;
                final_phase(FinalBattle::Barrage,2);
                t = 0;
            }
        }
        if (f.phase == FinalBattle::Duel) {
            final_duel_motion(aim);
        } else {
            const bool bullets = f.bulletVolley;
            const int returnAt = bullets ? 360 : 760;
            const int descendAt = bullets ? 400 : 790;
            if (t < returnAt && f.y > f.floorY-224) --f.y;
            if (t == returnAt) {
                f.x = f.left+144;
                f.y = f.floorY-224;
                f.body->StartAnimation(0,0,Unit,0);
            }
            f.angle = 0;
            if (bullets && t == 60) final_sound(SE_OBJ_HONE_IN_TSUBO);
            if (bullets && t == 90) {
                for (int i=0;i<5;++i) {
                    Vector pos((f.left+(i%2 ? 304 : -16))*Unit,-(f.bottom-184+i*32)*Unit,0);
                    CreateWithStartValues(PROCESS_KIND_KILLER,0,&pos,0,0,0);
                }
            }
            if (!bullets && t>=90 && t<=500 && t%40==0) {
                int column = f.left+24+(((t-90)/40+4)%8)*32;
                int distance = jr->mPos.x/Unit-8-column;
                if (distance < -16 || distance > 16) final_flame(column);
            }
            if (t > descendAt) {
                int remaining = f.floorY-84-f.y;
                if (remaining > 0) f.y += 1+remaining/40;
                else final_phase(FinalBattle::Duel);
            }
        }
    }
    if (f.phase == FinalBattle::ChaseIntro) {
        if (t == 50 || t == 170 || t == 290) final_sound(SE_OBJ_HONE_IN_TSUBO);
        if (t == 80 || t == 200 || t == 320) {
            Vector shot((f.left-32)*Unit,-(f.bottom-96)*Unit,0);
            CreateWithStartValues(PROCESS_KIND_MAG_KILLER,0,&shot,0,0,0);
            shot.x = (f.left+320)*Unit;
            shot.y += 48*Unit;
            CreateWithStartValues(PROCESS_KIND_KILLER,0,&shot,0,0,0);
            shot.y -= 96*Unit;
            CreateWithStartValues(PROCESS_KIND_KILLER,0,&shot,0,0,0);
        }
        if (t>=500 && t<=965 && !(t%35)) {
            int n = (t-500)/35;
            int column = (n+2)%9*2 - (n>=7);
            final_flame(f.left+16+column*16);
        }
        if (t > 1235) {
            const int perch = f.floorY-68;
            if (!f.actionTimer && f.y < perch) {
                f.y += 1+(perch-f.y)/40;
            } else {
                int beat = ++f.actionTimer;
                if (beat == 20) f.body->StartAnimation(1,0,0xaaa,0);
                if (beat == 95) {
                    StartShakeOnMatchingSlots(7,p->mContainingRectId);
                    final_sound(SE_EMY_OLKP_BARK);
                }
                if (beat == 200) StartShakeOnMatchingSlots(0,p->mContainingRectId);
                if (beat == 260) f.body->StartAnimation(0,0,Unit,0);
                if (beat == 290) {
                    Vector cue((f.left+40)*Unit,-(f.floorY+8)*Unit,0);
                    StartSoundId(SE_OBJ_SWITCH_APP,&cue);
                    CreateEmitterAt(52,&cue);
                    if (FindSlotFileData(0x616))
                        CreateWithStartValues(0x4d,0x00010001,&cue,0,0,0);
                }
                int scale = beat <= 260 ? 120 : 380-beat;
                f.y = perch - 6 + 6*FX_CosIdx((u16)(beat*260))*scale/(120*Unit);
                if (beat >= 380) {
                    final_phase(FinalBattle::Follow);
                    return;
                }
            }
        }
    }
    if (f.phase >= FinalBattle::Follow && f.phase < FinalBattle::Defeat) {
        if (f.left < f.right-256) {
            if (f.speed < Unit/2) f.speed += 100;
            f.scroll += f.speed;
            f.left += f.scroll/Unit;
            f.scroll %= Unit;
        }
        if (f.phase == FinalBattle::Follow) {
            final_follow(aim);
        } else if (f.phase == FinalBattle::Dive) {
            final_dive(p,t);
        } else if (f.phase == FinalBattle::Rise && t==20) {
            StartShakeOnMatchingSlots(0,p->mContainingRectId);
            final_sound(f.hitTimer ? SE_PLY_TARZAN_ROPE : SE_PLY_CLIMB_ROPE);
            f.hitTimer = 0;
        } else if (f.phase == FinalBattle::Rise && t>20) {
            f.y -= 2;
            if (final_y() < (f.floorY-96)*Unit) final_phase(FinalBattle::Follow);
        }
    }
    if (f.phase == FinalBattle::Defeat) {
        // Another seat can be airborne when the leading player lands. Do
        // not reset or stall the celebration on changes of camera leader.
        if (!f.timer) return;
        SlotPlayer *winner = nullptr;
        for (int i=0; i<players(); ++i) {
            auto *a = GetObjectBySlot(i);
            if (final_active(a) && (a->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED)) {
                winner = a;
                break;
            }
        }
        if (!winner && t == 1) {
            --f.timer;
            return;
        }
        // The first grounded seat starts the timer. If that seat leaves,
        // use the remaining leader as audio origin while others land.
        if (!winner) winner = p;
        if (t == 1) {
            gTimeRemainingGateFlags |= 0x10;
            StopSeqAndClearRequest(30);
        }
        if (t == 20) {
            StartSeqUnlessCurrent(0x13,0);
            StartSoundId(GetSlotCharacter(winner->mOwnerSlot) ? SE_VOC_LU_WIN : SE_VOC_MA_WIN,&winner->mPos);
        }
        for (int i=0; i<count; ++i) {
            auto *a = GetObjectBySlot(i);
            unsigned bit = 1u << i;
            if (!(f.victorySeats & bit)) continue;
            if (!ready(a) || !(a->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED) || t>=420) {
                if (ready(a)) a->mRotation.mAngleY = a->mFacing ? -0x3000 : 0x3000;
                f.victorySeats &= ~bit;
            }
        }
        if (t>=420) {
            gTimeRemainingGateFlags &= ~0x10;
            StartSoundId(SE_OBJ_SWITCH_APP,&winner->mPos);
            gFlags |= 1ull << ((f.param & 255)-1);
            f.phase = FinalBattle::Done;
        }
        return;
    }
    final_update_flames();
    for (int i=0; i<players(); ++i) {
        auto *a = GetObjectBySlot(i);
        if (!final_active(a)) continue;
        if (a->mPos.x < (f.left+8)*Unit) {
            a->mPos.x=(f.left+8)*Unit;
            if (a->mVelocity.x < 0) a->mVelocity.x = 0;
        }
        if (a->mPos.x > (final_right_edge()-8)*Unit) {
            a->mPos.x=(final_right_edge()-8)*Unit;
            if (a->mVelocity.x > 0) a->mVelocity.x = 0;
        }
        if (a->mInvulnerableTimer || (a->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
        final_contact(a);
    }
}
