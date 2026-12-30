// Mounted 1.19 sun, moon and projectile records. Positions are the centers
// of the sprites in native world coordinates. No floating point in rollback.
static bool sky_event(unsigned event) {
    return event && event <= 64 && (gFlags & (1ull << (event - 1)));
}

static bool sky_near(int x, int y, int range) {
    for (int i = 0; i < players(); ++i) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (!p || !coop_player_plays(p)) continue;
        int dx = (p->mPos.x - x) / Unit, dy = (p->mPos.y - y) / Unit;
        if (dx >= -range && dx <= range && dy >= -range && dy <= range) return true;
    }
    return false;
}

static bool sky_contact(SlotPlayer *p, int x, int y, int radius) {
    if (!p || !coop_player_plays(p) || (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) return false;
    const auto &box = p->mCollider.mParams;
    int dx = x - p->mPos.x - box.mOffsetX, dy = y - p->mPos.y - box.mOffsetY;
    dx = ((dx < 0 ? -dx : dx) - box.mHalfWidth) / Unit;
    dy = ((dy < 0 ? -dy : dy) - box.mHalfHeight) / Unit;
    if (dx > radius || dy > radius) return false;
    return dx < 0 || dy < 0 || dx*dx + dy*dy <= radius*radius;
}

static void sky_fire(int x, int y, unsigned flags) {
    for (auto &b : s.sky.shots) if (!b.radius) {
        const int degrees = int((flags >> 8) & 4095) % 360;
        const int angle = (90 - degrees) * 65536 / 360;
        const int speed = (flags & 255) * 512;
        b = {x,y,product(speed,FX_CosIdx((u16)angle),Unit),product(speed,FX_SinIdx((u16)angle),Unit),
             angle,4*(1+int(flags >> 28)),0,bool(flags & 0x100000),bool(flags & 0xf000000),false};
        return;
    }
}

static void step_sky_shots() {
    // A volley can strike the floor on the same tick. Keep the particles
    // per impact, but don't consume a sound channel for every shot in it.
    bool brokeIce = false, brokeFire = false;
    for (int j = 0; j < s.sky.placed; ++j) {
        auto &src = s.sky.sources[j];
        if (!src.fired && sky_near(src.x, src.y, 192)) {
            sky_fire(src.x, src.y, src.param);
            src.fired = true;
        }
    }
    for (auto &b : s.sky.shots) if (b.radius) {
        b.age = (b.age + 1) & 15;
        b.x += b.vx;
        b.y += b.vy;
        if (!sky_near(b.x,b.y,256)) { b.radius = 0; continue; }
        u32 tile = GetTileValueAtFixedPos(b.x,b.y);
        if (tile && !(tile & 0x20000) && !(b.rebound && b.vy > 0 && (tile & 0x80000000u))) {
            Vector pos(b.x,b.y,0);
            if (!b.rebound || b.bounced) {
                // Use the same paired ice/fire bursts as Projectile::CreateEmittersAndRemove.
                if (b.ice) {
                    CreateEmitters121And122At(pos);
                    if (!brokeIce) StartSoundId(SE_OBJ_YUKIDAMA_BREAK,&pos);
                    brokeIce = true;
                } else {
                    CreateEmitterAt(172,&pos);
                    CreateEmitterAt(173,&pos);
                    if (!brokeFire) StartSoundId(SE_OBJ_FIREBALL_DISAPP,&pos);
                    brokeFire = true;
                }
                b.radius = 0;
                continue;
            }
            b.bounced = true;
            b.angle = -b.angle;
            b.vy = -b.vy;
            StartSoundId(SE_OBJ_FIREBALL_DISAPP,&pos);
        } else b.bounced = false;
        for (int i = 0; i < players(); ++i) {
            auto *p = GetObjectBySlot(i);
            if (sky_contact(p,b.x,b.y,b.radius) && !p->mInvulnerableTimer && !gInvincibleTimers[i])
                p->TryStartDamageReaction(NULL,0,0,SLOT_PLAYER_REACTION_KNOCK_BACK);
        }
    }
}

static void sky_defeat(SkyEnemy &a, int slot, bool shell) {
    Vector pos(a.x,a.y-3*Unit,0);
    StartSoundId(SE_PLY_STAR_ATTACK,&pos);
    CreateEmitterAt(122,&pos);
    CreateEmitterAt(73,&pos);
    CreateEmitterAt(65,&pos);
    if (slot < 0) { a.phase = SkyEnemy::Gone; return; }
    if (shell) {
        for (int n = -1; n <= 1; ++n) {
            Vector coin(a.x+(16*n-8)*Unit,a.y-(n ? 32 : 16)*Unit,0);
            CreateWithStartValues(PROCESS_KIND_COIN,5,&coin,NULL,NULL,NULL);
        }
    } else {
        StartSoundId(SE_EMY_KAME_KERU,&pos);
        AddScoreAtPositionUnlessTwoSlots(&pos,4,slot);
    }
    a.phase = SkyEnemy::Return;
    a.timer = 0;
}

static void sky_follow(SkyEnemy &a) {
    a.phase = SkyEnemy::Follow;
    a.timer = a.vx = 0;
    a.y = a.baseline;
}

static void sky_dive(SkyEnemy &a, SlotPlayer *p) {
    a.origin = a.x;
    a.pivotX = p->mPos.x;
    a.pivotY = p->mPos.y;
    a.phase = SkyEnemy::Dive;
    a.timer = 0;
}

static void step_sky_enemy(SkyEnemy &a) {
    if (a.phase == SkyEnemy::Gone) return;
    if (gCourseEndFlags & COURSE_END_SLOT_BITS || sky_event(a.param & 255)) {
        if (a.phase >= SkyEnemy::Follow && a.phase < SkyEnemy::Return) sky_defeat(a,-1,false);
        else a.phase = SkyEnemy::Gone;
        return;
    }
    if (a.phase == SkyEnemy::Dormant) {
        if (!sky_near(a.x,a.y,208)) return;
        a.phase = SkyEnemy::Waiting;
    }
    const unsigned start = (a.param >> 8) & 255;
    if (a.phase == SkyEnemy::Waiting) {
        if (start && !sky_event(start)) return;
        sky_follow(a);
    }
    // Keep an attack locked on its intended player. Fall back to the nearest
    // live seat when that player leaves or enters a bubble.
    SlotPlayer *p = NULL;
    int best = 0x7fffffff;
    for (int i = 0; i < players(); ++i) {
        auto *candidate = GetObjectBySlot(i);
        if (!candidate || !coop_player_plays(candidate) || candidate->mContainingRectId != a.room) continue;
        if (a.phase > SkyEnemy::Follow && i + 1 == a.target) { p = candidate; break; }
        int d = (candidate->mPos.x - a.x)/Unit;
        if (d < 0) d = -d;
        if (d < best) { best = d; p = candidate; }
    }
    if (!p) return;
    a.target = p->mOwnerSlot + 1;
    const bool ice = (a.param & 0x10000) != 0;
    const int t = a.timer++;
    if (a.phase == SkyEnemy::Return) {
        if (t > 550) { a.x = p->mPos.x + 288*Unit; sky_follow(a); }
        return;
    }
    const int dx = p->mPos.x - a.x;
    const bool far = dx > 256*Unit || dx < -256*Unit;
    if (a.phase == SkyEnemy::Follow) {
        a.shine = (a.shine+1)%158;
        if (t > 225 && !far) {
            a.sequence = 1664525u*a.sequence + 1013904223u;
            a.phase = a.sequence % 5 < 3 ? SkyEnemy::Spiral : SkyEnemy::Volley;
            a.origin = a.x;
            a.timer = 0;
        } else {
            if (t > 225) a.timer -= 55;
            int accel = ice ? 300 : 215;
            int sign = dx > 0 ? 1 : -1;
            a.vx += sign * accel;
            if (a.vx * sign < 0) a.vx += sign * (accel / 2);
            if (a.vx * sign < accel * 60) a.vx += sign * accel;
            a.x += a.vx;
        }
    } else if (a.phase == SkyEnemy::Spiral) {
        if (t > 100) {
            if (p->mPos.y > a.baseline - 52*Unit) sky_follow(a);
            else sky_dive(a,p);
        } else {
            int radius = t * (100-t) * 4096 / 125;
            a.x = a.origin + product(radius,FX_CosIdx((u16)(t*1490)),Unit);
            a.y = a.baseline + product(radius,FX_SinIdx((u16)(t*1490)),Unit);
        }
    } else if (a.phase == SkyEnemy::Dive) {
        const int span = ice ? 60 : 75;
        int k = span-2*(t+1);
        // Parametric parabola remains defined even directly above the target.
        a.x = a.pivotX + product(a.origin-a.pivotX,k,span);
        a.y = a.pivotY + product(a.baseline-a.pivotY,k*k,span*span);
        if (t+1 >= span) sky_follow(a);
    } else if (a.phase == SkyEnemy::Volley) {
        if (t == 60) {
            if (far) sky_dive(a,p);
            else {
                Vector pos(a.x,a.y+16*Unit,0);
                StartSoundId(SE_EMY_BUBBLE,&pos);
                const unsigned aim[] = {210,180,150,230,130};
                for (int i = 0; i < (ice ? 5 : 3); ++i)
                    sky_fire(pos.x,pos.y,(ice ? 0x100000u : 0) | (aim[i]<<8) | 48);
            }
        } else if (t >= 120) sky_follow(a);
    }
    for (int i = 0; i < players(); ++i) {
        auto *rider = GetObjectBySlot(i);
        if (!rider || rider->mContainingRectId != a.room || !sky_contact(rider,a.x,a.y,18)) continue;
        bool shell = (rider->mMotionFlags & PLAYER_FLAG_IN_BLUE_SHELL) != 0;
        if (shell || gInvincibleTimers[i] || rider->mPower == SLOT_PLAYER_STATE_POWER_GIANT) {
            sky_defeat(a,i,shell);
            break;
        }
        if (!rider->mInvulnerableTimer) rider->TryStartDamageReaction(NULL,0,0,SLOT_PLAYER_REACTION_KNOCK_BACK);
    }
}

static void step_sky() {
    if (gCourseEndFlags & COURSE_END_SLOT_BITS) {
        for (auto &b : s.sky.shots) b.radius = 0;
    } else step_sky_shots();
    for (int i=0; i<s.sky.count; ++i) step_sky_enemy(s.sky.enemies[i]);
}

unsigned sky_hash() {
    if (!s.sky.count && !s.sky.placed && !s.conductorCount && !s.lava.width &&
        !s.prizeCount && !bonuses.fingerprint) return s.thunder.hash();
    unsigned h = 2166136261u;
    auto mix = [&](unsigned v) { h = (h ^ v)*16777619u; };
    if (s.thunder.count) mix(s.thunder.hash());
    if (s.lava.width) { mix(s.lava.offset); mix(s.lava.frame); }
    if (bonuses.fingerprint) {
        mix(bonuses.fingerprint);
        for (auto n : bonuses.coins) mix(n);
    }
    for (unsigned i=0; i<s.prizeCount; ++i) {
        mix(s.prizes[i].owner); mix(s.prizes[i].age);
    }
    for (unsigned i=0; i<s.conductorCount; ++i) {
        const auto &c = s.conductors[i];
        mix(c.charge); mix(c.sound); mix(c.spark);
    }
    for (int i=0; i<s.sky.count; ++i) {
        const auto &a = s.sky.enemies[i];
        mix(a.phase); mix(a.sequence); mix(a.timer); mix(a.target); mix(a.x); mix(a.y); mix(a.room);
        mix(a.vx); mix(a.origin); mix(a.pivotX); mix(a.pivotY);
    }
    for (int i=0; i<s.sky.placed; ++i) mix(s.sky.sources[i].fired);
    for (const auto &b : s.sky.shots) {
        mix(b.radius);
        if (b.radius) { mix(b.x); mix(b.y); mix(b.vx); mix(b.vy); mix(b.rebound); mix(b.bounced); mix(b.ice); }
    }
    return h;
}
