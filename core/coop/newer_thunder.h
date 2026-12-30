#pragma once

// Included inside namespace newer. In 1.19 overlay 118's profile at
// 0218fd88 replaces kind d7, mapped by overlay 0 to course entry 300.
// G04_1 and G08_2 each have two followers. G11_1 has eleven sentries.
static void textures(unsigned file, Texture *out, int count);

struct ThunderBank {
    struct Cloud {
        enum State { Dormant, Wait, Respawn, Follow, Strike, Gone } state;
        u32 param;
        int x, y, vx, timer;
        u8 room;

        bool fixed() const { return param & 1; }
        int rate() const { return (param >> 16) & 255; }
        void begin(State next) {
            state = next;
            timer = vx = 0;
        }

        // Only players in the same view can wake or steer this cloud.
        // The lowest slot wins ties in horizontal distance.
        int nearest() const {
            int seat = -1;
            int best = 0x7fffffff;
            for (int i=0; i<players(); ++i) {
                auto *p = GetObjectBySlot(i);
                if (!coop_player_plays(p) || p->mContainingRectId != room || p->mActionsBlocked)
                    continue;
                int d = p->mPos.x-x;
                if (d < 0) d = -d;
                if (d < best) { best = d; seat = i; }
            }
            return seat;
        }

        void disappear(int slot, bool byShell=false) {
            if (state != Dormant && state != Respawn) {
                Vector pos(x,y,0x200000);
                CreateEmitterAt(135,&pos);
                CreateEmitterAt(136,&pos);
                CreateEmitterAt(19,&pos);
                StartSoundId(SE_EMY_KAME_KERU,&pos);
                if (slot >= 0) AddScoreAtPositionUnlessTwoSlots(&pos,4,slot);
            }
            begin((slot >= 0 || byShell) && !fixed() ? Respawn : Gone);
        }

        void contact() {
            // Follow the port's actual moving shell colliders. A fireball
            // and an idle shelled enemy do not defeat the cloud.
            const int kinds[] = {PROCESS_KIND_KOOPA_TROOPA, PROCESS_KIND_MET, PROCESS_KIND_PARATROOPA};
            for (int kind : kinds) {
                Process *obj = nullptr;
                while ((obj = FindNextObjectOfKind(kind,obj))) {
                    if (obj->mEndRequested || obj->mLifecycleState != PROCESS_LIFECYCLE_STATE_IN_EXECUTE_LIST)
                        continue;
                    auto *actor = static_cast<ReactiveObject *>(obj);
                    auto &collider = actor->mCollider;
                    const auto &b = collider.mParams;
                    if (!collider.mInList || actor->mContainingRectId != room || actor->mDefeated ||
                        (collider.mDisabledBits & COLLIDER_DISABLED_ANY) ||
                        b.mSecondCategory != COLLIDER_SECOND_CATEGORY_CARRIED_SLIDING) continue;
                    int dx = actor->mPos.x+b.mOffsetX-x, dy = actor->mPos.y+b.mOffsetY-y;
                    int w = 12*Unit+b.mHalfWidth, h = 12*Unit+b.mHalfHeight;
                    if (dx > -w && dx < w && dy > -h && dy < h) {
                        disappear(-1,true);
                        return;
                    }
                }
            }
            // Resolve shell and giant attacks before damage so a helper
            // can clear a cloud for another player on the same tick.
            unsigned touched = 0;
            for (int i=0; i<players(); ++i) {
                auto *p = GetObjectBySlot(i);
                if (!coop_player_plays(p) || p->mContainingRectId != room || p->mActionsBlocked ||
                    (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
                const auto &b = p->mCollider.mParams;
                int dx = p->mPos.x+b.mOffsetX-x, dy = p->mPos.y+b.mOffsetY-y;
                const int w = 12*Unit+b.mHalfWidth, h = 12*Unit+b.mHalfHeight;
                if (dx <= -w || dx >= w || dy <= -h || dy >= h) continue;
                if (p->mPower == SLOT_PLAYER_STATE_POWER_GIANT ||
                    (p->mMotionFlags & PLAYER_FLAG_IN_BLUE_SHELL)) {
                    disappear(i);
                    return;
                }
                touched |= 1u << i;
            }
            for (int i=0; i<players(); ++i) if (touched & (1u<<i))
                GetObjectBySlot(i)->TryTakeDamage(nullptr,0,0x4000,0);
        }

        void step() {
            if (state == Gone) return;
            if (room == 255) return;
            const unsigned event = param>>24;
            if ((event && event<=64 && (gFlags & (1ull<<(event-1)))) ||
                (gCourseEndFlags & COURSE_END_SLOT_BITS)) {
                disappear(-1);
                return;
            }
            const int slot = nearest();
            if (slot < 0) return;
            auto *p = GetObjectBySlot(slot);
            const int dx = p->mPos.x-x;
            const int reach = gViewWidth[slot] + 64*Unit;
            if (state == Dormant) {
                if (dx < -reach || dx > reach) return;
                begin(fixed() ? Wait : Follow);
                if (fixed()) timer = (rate()-int((param>>8)&255))*60;
            }
            // The range check uses the right edge, steering uses the centre.
            int distance = dx-16*Unit;
            if (distance < 0) distance = -distance;
            switch (state) {
            case Wait:
                if (++timer > rate()*60)
                    begin(distance <= 128*Unit ? Strike : Wait);
                break;
            case Respawn:
                if (timer++ <= 550) return;
                x = p->mPos.x+272*Unit;
                begin(Follow);
                break;
            case Follow:
                if (timer > 240) {
                    if (distance <= 80*Unit) { begin(Strike); break; }
                    timer -= 120;
                }
                if (dx > 0) {
                    vx += 225;
                    if (vx < 0) vx += 112;
                    if (vx < 13500) vx += 225;
                } else {
                    vx -= 225;
                    if (vx > 0) vx -= 112;
                    if (vx > 13500) vx -= 225;
                }
                x += vx;
                timer += rate();
                break;
            case Strike:
                if (++timer == 30) {
                    Vector pos(x,y-16*Unit,0x200000);
                    // Kind 61 already owns bolt particles, growth, contact
                    // recording and shake. Param 1 selects a fixed origin.
                    CreateWithStartValues(PROCESS_KIND_THUNDER_JUGEM_LIGHTNING,1,&pos,0,0,0);
                }
                if (timer >= 90) begin(fixed() ? Wait : Follow);
                break;
            default:
                return;
            }
            if (dx >= -reach && dx <= reach) contact();
        }
    };

    Cloud clouds[12];
    int count;
    Texture art[2];
    u16 priorBrightness;
    bool flashing;

    bool collect(const ObjectEntry *entry) {
        if (entry->mKindIndex != 300 || count >= 12) return false;
        Cloud &c = clouds[count++];
        c.param = entry->mCreationParam;
        c.x = (int(entry->mTileX)*16 + ((c.param&16) ? 16 : 8))*Unit;
        c.y = -(int(entry->mTileY)*16 + ((c.param&32) ? 16 : 8))*Unit;
        return true;
    }
    void load() {
        if (!count) return;
        textures(2620,art,2);
        for (int i=0;i<count;++i) {
            auto &c = clouds[i];
            Vector pos(c.x,c.y,0);
            c.room = GetContainingRectId(&pos);
        }
    }
    void step() {
        if (!count) return;
        bool flash = false;
        for (int i=0; i<count; ++i) {
            auto &c = clouds[i];
            c.step();
            if (c.state == Cloud::Strike && !c.fixed() && c.timer > 30 && c.timer <= 40 && c.nearest() >= 0)
                flash = true;
        }
        // Overlapping strikes share one flash. Avoid overwriting a fade
        // started by another scene while the strike was visible.
        if (flash && !flashing) {
            priorBrightness = reg_GX_MASTER_BRIGHT;
            reg_GX_MASTER_BRIGHT = 0x4007;
        } else if (!flash && flashing && reg_GX_MASTER_BRIGHT == 0x4007) {
            reg_GX_MASTER_BRIGHT = priorBrightness;
        }
        flashing = flash;
    }
    unsigned hash() const {
        unsigned h = count;
        auto mix = [&](unsigned v) { h = (h^v)*16777619u; };
        for (int i=0;i<count;++i) {
            auto &c = clouds[i];
            mix(c.param); mix(c.state); mix(c.x); mix(c.y);
            mix(c.timer); mix(c.vx); mix(c.room);
        }
        return h;
    }
    template<class Quad> void draw(Quad quad) const {
        for (int i=0;i<count;++i) {
            auto &c = clouds[i];
            if (c.state == Cloud::Gone || c.state == Cloud::Dormant ||
                c.state == Cloud::Respawn || c.nearest() < 0) continue;
            int sx = 16*Unit, sy = 16*Unit, bob = 0;
            if (c.state == Cloud::Strike) {
                int t = c.timer < 30 ? c.timer : c.timer <= 60 ? 30 : c.timer-30;
                int pulse = (t-30)*37/10;
                sx = sy = 0x13000-pulse*pulse;
            } else {
                sx += 3000-3000*FX_CosIdx((u16)((c.timer%60)*65536/60))/Unit;
                sy += 2400-2400*FX_CosIdx((u16)((c.timer%40)*65536/40))/Unit;
                int period = c.fixed() ? 40 : 80;
                bob = 3*FX_SinIdx((u16)((c.timer%period)*65536/period));
            }
            quad(art[0],c.x,c.y,(2*sx+Unit/2)/Unit,(2*sy+Unit/2)/Unit,32,32,0,0x200000,0,false);
            quad(art[1],c.x,c.y+10*Unit+bob,16,32,16,32,0,0x200100,0,false);
        }
    }
};

// Called once on the native bolt's impact tick. Thunderstrike covers two
// columns and eight rows. Stone and red blocks survive the strike.
void thunder_impact(int x, int y, int slot) {
    if (slot < 0 || slot >= players()) slot = 0;
    for (int col=0; col<2; ++col) for (int row=0; row<8; ++row) {
        int tx = x/Unit - 8 + 16*col;
        int ty = (~y >> 12) + 16*row;
        if (tx < 0 || ty < 0) continue;
        u32 tile = GetTileValueAt(tx,ty);
        int particle;
        if (((tile>>16)&15) == 8) {
            particle = tile&15;
            if (particle == 1 || particle == 3) continue;
            if (!particle) particle = 4;
        } else if (((tile>>16)&15) == 5) particle = 3;
        else if (((tile>>20)&15) == 1) particle = 0;
        else continue;
        gTileMapView->ReplaceTileValue(tx,ty,0,slot);
        Vector pos(tx*Unit,~(ty*Unit)+16*Unit,0x200000);
        CreateWithStartValues(PROCESS_KIND_TIMED_BUMP,0x30|(particle<<20),&pos,0,0,0);
        StartSoundId(SE_OBJ_BLOCK_BREAK,&pos);
    }
}
