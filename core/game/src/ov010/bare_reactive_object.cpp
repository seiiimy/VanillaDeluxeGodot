#include "ov010/model_projectile_fourth_kind_model.h"
#include "ov010/model_projectile_bone_0_kind_model.h"
#include "ov010/model_projectile.h"
#include "ov010/countdown_timer.h"
#include "ov010/bare_reactive_object.h"
#include "ov000/reactive_object.h"
#include "types.h"
#include "autoload_2/process_create_delete.h"
#include "main/sound_requests.h"
#include "ov010/slot_player.h"
#include "ov010/slot_zoom.h"
#include "ov010/path_progress_tracker.h"
#include "ov010/slot_shakes.h"
#include "ov000/common.h"
#include "ov011/slot_player_state.h"
#include "main/file_slot.h"
#include "main/sub_oam_entries.h"
#include "main/plane_vector.h"
#include "autoload_2/object_lists.h"
#include "autoload_2/approach_target_values.h"
#include "autoload_2/process_kinds.h"
#include "itcm/irq_wake.h"
#include "main/line_rider.h"
#include "main/slot_players.h"
#include "main/second_startup_screen.h"
#include "ov011/common.h"
#include "autoload_3/course_tables_rect_entries.h"
#include "main/smoothed_value.h"
#include "main/sound_ids.h"
#include "main/emitter_managers.h"
#include "newer.h"
#include "newer_events.h"
#include "main/course_table.h"
#include "autoload_3/sound_player_state_and_kind_records.h"

// Sprite 20 points past the sixteen sprite-set bytes at the start of block 14.
// Only instantiate classes actually used by the mounted campaign. Two of
// those IDs have different meanings in the base game's process table.
static const u8 *SpawnRecord(u32 param) {
    const u32 offset = 16 + ((param >> 16) & 255) * 16;
    if (!gCourseTables[13].mBytes || offset + 16 > gTableSizes[13] ||
        (param >> 24) > 64 || (!(param >> 24) && !(param & 0xfff))) return NULL;
    const u8 *r = gCourseTables[13].mBytes + offset;
    if ((r[1] & 15) || r[14] || r[15]) return NULL;
    switch (r[0]) {
    case 0: return (param & 0x1000) ? r : NULL;
    case 0x1b: case 0x23: case 0x28: case 0x2c: case 0x2d: case 0x36:
    case 0x42: case 0x43: case 0x4d: case 0xee: case 0xf1: case 0xfb: case 0xff:
        return r;
    case 0xd3:
        // Only rotating debris. Other bar types can seal the opened route.
        if (r[4] && r[4] <= 4 && ((r[6]&63)==1 || (r[6]&63)==2) && !(r[7]&~0x11)) return r;
        break;
    }
    return NULL;
}

static BOOL LoadSpawnedEnemies() {
    if (!newer::layout119()) return TRUE;
    bool loaded[256] = {};
    for (u32 i=0; i<gTableRecordCounts[6]; ++i) {
        const ObjectEntry &e = gCourseTables[6].mObjectEntries[i];
        if (e.mKindIndex != 20 || (e.mCreationParam & 0x1000)) continue;
        const u8 *r = SpawnRecord(e.mCreationParam);
        if (!r || loaded[r[0]] || r[0] == 0xfb || r[0] == 0xff) continue;
        loaded[r[0]] = true;
        KindTableRecord *record = gKindRecordsByNumber[r[0]];
        if (record && record->mLoadFunc) record->mLoadFunc();
    }
    return TRUE;
}

ProcessKindRecord gKindRecord22 = {{CreateKind22, 0x16, 0x1d}, LoadSpawnedEnemies};

class EventSpawner : public BareReactiveObject {
    u8 data[16];
    u16 timer;
    bool active;

    void emit() {
        Vector pos(mPos);
        pos.x += (s8)data[2] * 0x1000;
        pos.y += ((s8)data[3] - 16) * 0x1000;
        const u32 settings = data[4] | (u32(data[5])<<8) | (u32(data[6])<<16) | (u32(data[7])<<24);
        if (!(mCreationParam & 0x1000)) {
            if (data[0] == 0xfb) newer::spawn_event_shot(pos.x,pos.y,settings);
            else if (data[0] == 0xff) {
                if (!newer::spawn_cannonball(pos.x,pos.y,settings)) return;
            } else {
                Process *created = CreateWithStartValues(data[0],settings,&pos,NULL,NULL,NULL);
                if (!created) { RequestEnd(); return; }
                ReactiveObject *obj = static_cast<ReactiveObject *>(created);
                const int range = data[1] >> 4;
                const int distance = range == 15 ? 0x5000 : 1000 + range * 100;
                obj->mEndBoundsSize.mX = obj->mEndBoundsSize.mY = distance;
                obj->mViewBoundsSize.mX = obj->mViewBoundsSize.mY = distance;
            }
        }
        if (!(mCreationParam & 0x2000)) {
            pos.x += (s8)data[10] * 0x1000;
            pos.y += (s8)data[11] * 0x1000;
            CreateEmitterAt(data[8] | (data[9]<<8),&pos);
        }
        if (!(mCreationParam & 0x4000)) StartSoundId(data[12] | (data[13]<<8),&mPos);
    }

public:
    EventSpawner(const u8 *record) : timer(0), active(false) {
        for (int i=0; i<16; ++i) data[i] = record[i];
        mEndBoundsSize.mX = mEndBoundsSize.mY = 5000;
    }
    unsigned phase() const { return timer | (active ? 0x10000u : 0); }
    virtual BOOL AdvanceNormalState() {
        const unsigned event = mCreationParam >> 24;
        const unsigned delay = mCreationParam & 0xfff;
        if (event && !(gFlags & ((u64)1 << (event-1)))) {
            timer = 0;
            active = false;
            return TRUE;
        }
        if (!delay) {
            if (!active) emit();
        } else {
            if ((!active && !(mCreationParam & 0x8000)) || timer > delay) {
                emit();
                timer = 0;
            }
            ++timer;
        }
        active = true;
        return TRUE;
    }
};

unsigned newer::spawner_phase(const WorldObject *object) {
    // Use the same factory predicate before reading the derived actor state.
    if (!layout119() || !SpawnRecord(object->mCreationParam)) return 0;
    return static_cast<const EventSpawner *>(object)->phase();
}

Process *CreateKind22(void) {
    if (newer::layout119()) {
        const u8 *r = SpawnRecord(gPendingCreationParam);
        if (r) return new EventSpawner(r);
    }
    return new BareReactiveObject();
}
