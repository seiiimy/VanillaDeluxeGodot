#pragma once

// Included by coop_newer.cpp, within namespace newer. Snapshot state is in
// Level::motionBank. Re-resolve native process IDs after every rollback.
namespace motion {
struct Angles {
    int sin(int angle) const { return FX_SinIdx((u16)angle); }
};

static void load(Bank &bank) {
    bool loaded[300] = {};
    for (unsigned i = 0; i < bank.count; ++i) {
        Group &g = bank.groups[i];
        Vector origin(g.origin.x, g.origin.y, 0);
        g.room = GetContainingRectId(&origin);
        if (g.shape() >= 2) {
            // The high byte is a path ID, not the dimensions of the path.
            // Compute the activation bounds once, outside the per-seat loop.
            const auto rail = tracks();
            g.pathTime = follow(rail, g, 0, 0);
            for (int p = 0; p < rail.count; ++p) {
                if (rail.paths[p].mId != (g.command >> 24) || !rail.usable(p)) continue;
                int left = rail.point(p, 0).mX, right = left;
                int top = rail.point(p, 0).mY, bottom = top;
                for (int j = 1; j < rail.paths[p].mPointCount; ++j) {
                    const auto &pt = rail.point(p, j);
                    if (pt.mX < left) left = pt.mX;
                    if (pt.mX > right) right = pt.mX;
                    if (pt.mY < top) top = pt.mY;
                    if (pt.mY > bottom) bottom = pt.mY;
                }
                g.widthTiles = (right - left + 15) / 16;
                g.heightTiles = (bottom - top + 15) / 16;
                break;
            }
        } else {
            g.widthTiles = g.command >> 28;
            g.heightTiles = (g.command >> 24) & 15;
        }
        const unsigned kind = g.model.kind;
        if (kind == 299 || loaded[kind]) continue;
        loaded[kind] = true;
        // The placed actor list does not contain these children. Load their
        // meshes in the same file slots as directly placed actors.
        KindTableRecord *record = gKindRecordsByNumber[kind];
        if (record && record->mLoadFunc) record->mLoadFunc();
    }
}

static bool near(const Group &g) {
    if (g.room == 255) return false;
    const int range = g.model.drawDistance;
    const int extra = g.model.kind == 299 ? 0x100 : 0;
    const int limitX = (3 + g.widthTiles + range) * Tile + gViewWidth[0] / 2 + extra;
    const int limitY = (38 + g.heightTiles + range) * Tile + extra;
    for (int i = 0; i < players(); ++i) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (!p || !coop_player_plays(p) || p->mContainingRectId != g.room) continue;
        if (range >= 14) return true;
        const int dx = p->mPos.x - g.origin.x;
        const int dy = p->mPos.y - g.origin.y;
        if (dx > -limitX && dx < limitX && dy > -limitY && dy < limitY) return true;
    }
    return false;
}

static ReactiveObject *spawn(const Group &group, Member &member, Point at) {
    const auto &cfg = group.model;
    if (!gKindRecordsByNumber[cfg.kind]) return 0;
    // Point-value tests can mark the current entry. Use a separate byte for
    // each member, never the flag pointer left over by a previous actor.
    u8 *previousEntry = gLastEntryFlagsPointer;
    const auto oldHandles = gCreationFlagHandles;
    const u64 oldMask = gCreationFlagMask;
    gLastEntryFlagsPointer = &member.flags;
    gCreationFlagHandles.mFlagHandleBytes[0] = cfg.firstEvent;
    gCreationFlagHandles.mFlagHandleBytes[1] = cfg.secondEvent;
    gCreationFlagMask = course_objects::flag_mask(cfg.firstEvent) | course_objects::flag_mask(cfg.secondEvent);
    Vector start(at.x, at.y, cfg.depth * 10000);
    // G10's horizontal skewers follow their controller. Otherwise the
    // stock thrust cycle overwrites the controller's X before collision.
    unsigned item = cfg.item;
    if ((cfg.kind == 218 || cfg.kind == 219) && !(cfg.offsets & 8)) item |= 3u << 28;
    ReactiveObject *obj = (ReactiveObject *) CreateWithStartValues(cfg.kind, item, &start, 0, 0, 0);
    if (obj) {
        // A controlled fish (C04_2) must face along the group trajectory.
        // Its ordinary constructor faces whichever player was closest.
        if (cfg.kind == PROCESS_KIND_PUKUPUKU) {
            obj->mFacing = 0;
            obj->mRotation.mAngleY = -0x4000;
        }
        obj->mFlagHandles = gCreationFlagHandles.mFlagHandles;
        obj->mFlagMask = gCreationFlagMask;
        obj->mContainingRectId = group.room;
        const int range = cfg.drawDistance;
        const int lifetime = range >= 14 ? 0xffff : 2000 + range * 100;
        const int visible = range == 15 ? 0xffff : range == 14 ? 256 : lifetime / 11;
        obj->mEndBoundsSize.mX = obj->mEndBoundsSize.mY = lifetime;
        obj->mViewBoundsSize.mX = obj->mViewBoundsSize.mY = visible;
        member.id = obj->mId;
    }
    gLastEntryFlagsPointer = previousEntry;
    gCreationFlagHandles = oldHandles;
    gCreationFlagMask = oldMask;
    return obj;
}

static s16 orientation(unsigned mode, int angle, s16 initial) {
    mode &= 3;
    return mode == 2 ? angle : mode == 3 ? -angle : initial;
}

static void move(const Group &group, Member &m, ReactiveObject &obj, Point at, bool first) {
    const auto &cfg = group.model;
    if (first || !(cfg.offsets & 8)) {
        obj.mPos.x = at.x;
        obj.mPos.y = at.y;
        obj.mPos.z = cfg.depth * 10000;
        if (first) obj.mPrevPos = obj.mPos;
        if (cfg.kind == 67) ((StarCoin &)obj).mHomePos = obj.mPos;
    }
    if (!first && (cfg.axes & 0xfc) && (at.x != m.previous.x || at.y != m.previous.y)) {
        int angle = FX_Atan2Idx(at.y - m.previous.y, at.x - m.previous.x) + 0x4000 - (cfg.offsets >> 4) * 4096;
        obj.mRotation.mAngleX = orientation(cfg.axes >> 6, angle, obj.mRotation.mAngleX);
        obj.mRotation.mAngleY = orientation(cfg.axes >> 4, angle, obj.mRotation.mAngleY);
        obj.mRotation.mAngleZ = orientation(cfg.axes >> 2, angle, obj.mRotation.mAngleZ);
    }
    m.previous = at;
}

static void step(Bank &bank) {
    bank.live = bank.stars = 0;
    for (unsigned i = 0; i < bank.count; ++i) {
        Group &g = bank.groups[i];
        if (g.parent) {
            const Member &parent = bank.members[g.parent - 1];
            if (!parent.id) continue;
            g.origin = parent.previous;
        }
        if (!g.running && !near(g)) continue;
        const bool first = !g.running;
        g.running = true;
        bool active = g.enabled(gFlags);
        for (unsigned j = 0; j < g.model.amount; ++j) {
            Member &m = bank.members[g.first + j];
            if (m.gone) continue;
            Point at = m.previous;
            if (active || first) {
                if (g.shape() < 2) at = g.point(j, Angles{});
                else {
                    if (g.pathTime <= 0) continue;
                    int elapsed = int64_t(g.pathTime) * g.position(j, Angles{}) / Turn;
                    follow(tracks(), g, elapsed, &at);
                }
            }
            if (g.model.kind == 299) {
                // Nested movement controllers are groups, not stock weather actors.
                m.id = 1;
                m.previous = at;
                continue;
            }
            ReactiveObject *obj = first ? spawn(g, m, at) : (ReactiveObject *) FindObjectById(m.id);
            if (!obj || obj->mKindNumber != g.model.kind || obj->mEndRequested ||
                obj->mLifecycleState == PROCESS_LIFECYCLE_STATE_IN_DELETE_LIST) {
                m.gone = true;
                continue;
            }
            if (first) ++bank.started;
            if (g.model.kind == 67) {
                // Native collection has its own upward spin and despawn. Let it
                // finish without repositioning or awarding a second copy.
                if (((StarCoin *)obj)->mIsNewlyCollected) {
                    m.gone = true;
                    continue;
                }
                ++bank.stars;
            }
            ++bank.live;
            move(g, m, *obj, at, first);
        }
        if (active) ++g.time;
    }
}
}
