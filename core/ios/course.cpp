// Native campaign resource stage. Keep DS file layouts distinct from the
// host-width table pointers installed by the original game routines.
#include "components.h"
#include "../platform/platform.h"
#include "file_handle_setup.h"
#include "file_archive_access_6.h"
#include "file_archive_access_7.h"
#include "overlay_rom_loader.h"
#include "autoload_3/course_tables_rect_entries.h"
#include "main/file_slot.h"
#include "main/smoothed_value.h"
#include "main/rect_records.h"
#include "main/frame_counter.h"
#include "main/course_table.h"
#include "ov010/common.h"
#include "newer_cart_pose.h"
#include "cart_view.h"
#include <stdlib.h>
#include <string.h>

static_assert(sizeof(CourseFileTableEntry) == 8 && sizeof(CourseTableRecord) == 32);
static_assert(sizeof(CourseEntry) == 20 && sizeof(RectRecord) == 16);
static_assert(sizeof(ObjectEntry) == 12 && sizeof(VDCourseTile) == 10);

// Owned by CourseScene and the display layer in the desktop game.
u8 gUnreadEntranceSlotMask;
u32 gWrapMask = UINT32_MAX;
extern "C" s32 _u32_div_f(s32 a, s32 b) { return (u32)a / (u32)b; }
extern "C" s32 ClampZoom(s32 value) {
    return value < 0x800 ? 0x800 : value > 0x1800 ? 0x1800 : value;
}

namespace {
struct Resources {
    u8 *file, *tiles;
    u32 bytes, tileBytes, tileCount;
    s32 flat;
    u32 group, subgroup, area, players;
};
Resources current;

// The mobile loader leaves the object path indices relative to block 12.
// Desktop adds block 11's count to those indices and uses block 11 as
// the origin. Keeping the original base avoids crossing table boundaries.
static_assert(sizeof(Path) == 8 && sizeof(PathPoint) == 16);
newer::Rails<Path, PathPoint> tracks() {
    return {gCourseTables[10].mPaths, gCourseTables[12].mPathPoints,
            (int)gTableRecordCounts[10], (int)gTableRecordCounts[12]};
}
newer::Cart cart;
u32 lastStep;

unsigned jump_keys() {
    unsigned held = 0;
    VDSlotInput input;
    for (unsigned i = 0; i < PLAYER_SLOTS; ++i)
        if (vd_frame_input(i, &input) && (input.down & input.jump_mask)) held |= 1u << i;
    return held;
}

void pose(VDCartPose *out, newer::Motion motion) {
    static_assert((int)newer::Rolling == VD_ROLLING && (int)newer::Jumped == VD_JUMPED &&
                  (int)newer::Air == VD_AIR && (int)newer::Landed == VD_LANDED_ON_RAIL &&
                  (int)newer::OffRail == VD_OFF_RAIL);
    *out = {cart.x, cart.y, cart.vx, cart.vy, cart.path, cart.node, (u32)motion,
            cart.controls.owner, cart.controls.shortened};
}

void release(Resources &r) {
    free(r.file);
    free(r.tiles);
    r = {};
}

bool load(FSFileID id, u32 logical, u8 *&data, u32 &bytes) {
    // ComputeFileTableId uses the first non-overlay file as its origin.
    if (logical >= 0x8000 || logical > 65535 - id.mFileId) return false;
    id.mFileId += logical;
    FSFile file;
    FS_InitFile(&file);
    if (!FS_OpenFileFast(&file, id)) return false;
    bytes = file.mProp.p.mUnk_08 - file.mProp.p.mUnk_04;
    if (bytes && bytes <= 0x400000) data = (u8 *)malloc(bytes);
    bool ok = data && FS_ReadFile(&file, data, bytes) == (s32)bytes;
    return FS_CloseFile(&file) && ok;
}

bool prepare(Resources &r, s32 &entry) {
    FS_Init(2);
    FSFileID id;
    if (!FS_ConvertPathToFileID(&id, (const u8 *)"rom:/00DUMMY") ||
        !load(id, gCourseTableFileIds[r.flat], r.file, r.bytes) ||
        !load(id, gIndexedFileIds[r.flat], r.tiles, r.tileBytes)) return false;
    constexpr u32 header = 14 * sizeof(CourseFileTableEntry);
    if (r.bytes < header) return false;
    auto table = (const CourseFileTableEntry *)r.file;
    for (int i = 0; i < 14; ++i) {
        u32 at = table[i].mTableOffset, bytes = table[i].mTableSize;
        if ((at & 3) || at > r.bytes || bytes > r.bytes - at || (bytes && at < header)) return false;
    }
    // The engine truncates a possible trailing sentinel in the object list.
    if (table[0].mTableSize < sizeof(CourseTableRecord) ||
        table[5].mTableSize % sizeof(CourseEntry) || table[7].mTableSize % sizeof(RectRecord)) return false;
    auto record = (const CourseTableRecord *)(r.file + table[0].mTableOffset);
    auto entries = (const CourseEntry *)(r.file + table[5].mTableOffset);
    auto rects = (const RectRecord *)(r.file + table[7].mTableOffset);
    if (!table[5].mTableSize) return false;
    // GetEntryIndexById returns index zero when a default ID is absent.
    // Explicit transitions, however, must identify an actual entry.
    const CourseEntry *first = entry < 0 ? entries : nullptr;
    if (entry < 0) entry = record->mFirstEntryId;
    for (u32 i = 0; i < table[5].mTableSize / sizeof(CourseEntry); ++i) {
        if (entries[i].mEntryId == entry) { first = entries + i; break; }
    }
    // Negative narrowed entry IDs refer to previously initialized slots.
    if (!first || first->mEntryId >= 128 || first->mEntranceType >= 22 || first->mContainingRectId == 255)
        return false;
    entry = first->mEntryId;
    bool found = false;
    for (u32 i = 0; i < table[7].mTableSize / sizeof(RectRecord); ++i) {
        if (rects[i].mId != first->mContainingRectId) continue;
        found = rects[i].mWidth && rects[i].mHeight &&
                rects[i].mLeft + rects[i].mWidth <= 65535 &&
                rects[i].mTop + rects[i].mHeight <= 65535;
        break;
    }
    if (!found) return false;
    // Five halfwords per map placement. Stop at the optional end marker.
    r.tileCount = r.tileBytes / sizeof(VDCourseTile);
    auto tiles = (const VDCourseTile *)r.tiles;
    for (u32 i = 0; i < r.tileCount; ++i) {
        if (tiles[i].kind == 0xffff) { r.tileCount = i; break; }
    }
    return true;
}
}

CourseFileTableEntry *mobile_course_file(s32 flat) {
    return flat == current.flat ? (CourseFileTableEntry *)current.file : nullptr;
}

void mobile_tiles_reset();

void vd_course_close() {
    cart = {};
    vd_actors_clear();
    mobile_tiles_reset();
    memset(gCourseTables, 0, sizeof gCourseTables);
    memset(gTableRecordCounts, 0, sizeof gTableRecordCounts);
    memset(gTableSizes, 0, sizeof gTableSizes);
    memset(gSlotEntries, 0, PLAYER_PLACES * sizeof(*gSlotEntries));
    memset(gSlotEntryIds, 0, PLAYER_SLOTS);
    gWrapMask = UINT32_MAX;
    gUnreadEntranceSlotMask = 0;
    release(current);
}

static int open_area(uint32_t flat, uint32_t players, s32 entry, VDCourseStart *out,
                     const VDCourseLink *link = nullptr) {
    if (!out || flat >= 185 || !players || players > PLAYER_SLOTS || !hw_rom) return 0;
    s32 group, subgroup, area;
    if (link) {
        // 1.19 reuses resources under the originating course. Splitting
        // the physical index here would turn a boss room into link battle.
        group = link->world-1;
        subgroup = link->course-1;
        area = link->area-1;
    } else if (flat >= 180 || !SplitFlatItemIndex(flat, &group, &subgroup, &area)) return 0;
    if (ComputeFlatItemIndex(group, subgroup, area) != flat) return 0;
    Resources next = {};
    next.flat = flat;
    next.group = group;
    next.subgroup = subgroup;
    next.area = area;
    next.players = players;
    if (!prepare(next, entry)) { release(next); return 0; }
    vd_course_close();
    current = next;
    if (!TryLoadCourseTables(flat)) { vd_course_close(); return 0; }

    VDCourseStart start = {};
    start.world = group + 1;
    start.course = subgroup + 1;
    start.area = area + 1;
    start.players = players;
    memcpy(start.records, gTableRecordCounts, sizeof start.records);
    start.tile_count = current.tileCount;
    start.seconds = gCourseTables[0].mRecord->mStartTime;
    start.entry = entry;
    start.zoom = ComputeEntryZoom(start.entry);
    for (u32 i = 0; i < players; ++i) SetSlotEntryById(start.entry, i);
    start.rectangle = gSlotEntries[0]->mContainingRectId;
    start.left = GetSlotRectLeft(0);
    start.right = GetSlotRectRight(0);
    start.top = GetSlotRectTop(0);
    start.bottom = GetSlotRectBottom(0);
    if (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP)
        gWrapMask = ((u32)start.right << 12) - 1;

    // CourseScene::InitCourseSetup staggers the co-op players about a
    // shared entrance in this order. The game applies entrance-type offsets.
    Vector position = ComputeEntryPositionAndSetSlotBit(start.entry, 0);
    constexpr s32 stagger[] = {0, 0x10000, 0x8000, 0x14000};
    for (u32 i = 0; i < players; ++i) {
        start.x[i] = position.x - stagger[i];
        start.y[i] = position.y;
    }
    *out = start;
    return 1;
}

int vd_course_open(uint32_t flat, uint32_t players, VDCourseStart *out) {
    return open_area(flat, players, -1, out);
}

int vd_course_open_entry(uint32_t flat, uint32_t players, uint32_t entry, VDCourseStart *out) {
    return entry < 128 && open_area(flat, players, entry, out);
}

int vd_course_link(uint32_t index, VDCourseLink *out) {
    if (!out || !current.file || index >= gTableRecordCounts[5]) return 0;
    const auto &e = gCourseTables[5].mCourseEntries[index];
    // Path entries and deferred slot handles do not name another room.
    if ((e.mFlags & 8) || e.mUnreadSlotEntryHandle || e.mDestinationEntryId >= 128 ||
        e.mEntranceType >= 22) return 0;
    u32 group = current.group, subgroup = current.subgroup, area = current.area;
    if (e.mItemNumber) {
        if (e.mGroupNumber) group = e.mGroupNumber-1;
        if (e.mSubgroupNumber) subgroup = e.mSubgroupNumber-1;
        area = e.mItemNumber-1;
    }
    if (group >= 8 || subgroup >= u32(GetSubgroupCount(group))) return 0;
    u32 flat = ComputeFlatItemIndex(group,subgroup,area);
    if (flat >= 185) return 0;
    if (area >= u32(GetItemCount(group,subgroup))) {
        FSFileID base;
        u32 fatBytes;
        memcpy(&fatBytes,hw_rom+0x4c,4);
        if (fatBytes != 3149*8 || !FS_ConvertPathToFileID(&base,(const u8 *)"rom:/00DUMMY") ||
            base.mFileId != 131) return 0;
    }
    *out = {e.mEntryId,e.mPosX,e.mPosY,e.mContainingRectId,e.mEntranceType,e.mFlags,
            group+1,subgroup+1,area+1,flat,e.mDestinationEntryId};
    return 1;
}

int vd_course_follow(uint32_t index, VDCourseStart *out) {
    VDCourseLink link{};
    if (!vd_course_link(index,&link)) return 0;
    return open_area(link.flat,current.players,link.entry,out,&link);
}

int vd_course_object(uint32_t index, VDCourseObject *out) {
    if (!out || !current.file || index >= gTableRecordCounts[6]) return 0;
    auto &obj = gCourseTables[6].mObjectEntries[index];
    Vector point;
    point.SetComponents((u32)obj.mTileX << 16, 0u - ((u32)obj.mTileY << 16), 0);
    *out = {obj.mKindIndex, obj.mTileX, obj.mTileY, obj.mCreationFlagHandles,
            obj.mCreationParam, GetContainingRectId(&point)};
    return 1;
}

int vd_course_tile(uint32_t index, VDCourseTile *out) {
    if (!out || index >= current.tileCount) return 0;
    *out = ((const VDCourseTile *)current.tiles)[index];
    return 1;
}

unsigned mobile_cart_exit(unsigned settings) {
    return newer::cart_exit_zone(cart.x,cart.y,settings,gCourseTables[8].mZoneRects,gTableRecordCounts[8]);
}

bool mobile_cart_candidate(const VDCourseObject &obj, newer::Cart &out) {
    return obj.kind == 11 && !(gTableSizes[10] % sizeof(Path)) &&
           !(gTableSizes[12] % sizeof(PathPoint)) && tracks().begin(out, obj.parameter);
}

int vd_course_cart_begin(uint32_t index, VDCartPose *out) {
    VDCourseObject obj;
    newer::Cart next;
    if (!out || !vd_course_object(index, &obj) || !mobile_cart_candidate(obj,next)) return 0;
    // Only a cart boarded on foot accelerates from a standing start.
    if (!(obj.parameter & (1u << 22))) next.brakes = 100;
    next.controls.previous = jump_keys();
    cart = next;
    lastStep = hw_frame;
    pose(out, newer::Rolling);
    return 1;
}

int vd_course_cart_step(unsigned occupied, VDCartPose *out) {
    if (!out || !cart.valid || !occupied || occupied > 15 || hw_frame == lastStep) return 0;
    VDSlotInput input;
    for (unsigned i = 0; i < PLAYER_SLOTS; ++i)
        if ((occupied & (1u << i)) && (!gSlotEntries[i] || !vd_frame_input(i, &input))) return 0;
    lastStep = hw_frame;
    auto motion = tracks().tick(cart, jump_keys(), occupied);
    if (motion == newer::Invalid) return 0;
    newer::align_rail(cart, motion, tracks());
    pose(out, motion);
    return 1;
}

// Snapshot the encounter with the ride. Rails always reference the mounted
// area and are reacquired on each tick, including after a correction.
bool MobileCartEncounter::load(unsigned objects) {
    for (unsigned i = 0; i < objects; ++i) {
        VDCourseObject entry;
        if (!vd_course_object(i, &entry)) return false;
        if (entry.kind == 132 && stakeCount < 2) {
            auto &f = stakes[stakeCount++];
            auto param = entry.parameter;
            f.x = (int(entry.tile_x)*16 + ((param & 0x10000) ? 8 : 0))*newer::Unit;
            f.y = (-int(entry.tile_y)*16 - 44 + ((param & 0x20000) ? 8 : 0))*newer::Unit;
            f.angle = -int((param >> 8)&255)*256;
            Vector base(f.x,f.y,0);
            f.room = GetContainingRectId(&base);
        }
        if (entry.kind != 12) continue;
        if (count >= sizeof enemies / sizeof enemies[0]) return false;
        auto &enemy = enemies[count++];
        enemy.tileX = entry.tile_x;
        enemy.tileY = entry.tile_y;
        enemy.settings = entry.parameter;
    }
    return true;
}

void MobileCartEncounter::step(int left, int top, VDCartPose &rider) {
    auto rails = tracks();
    armor.step(activated != 0);
    for (unsigned i = 0; i < count; ++i) {
        auto &e = enemies[i];
        if (e.phase == newer::EnemyCart::Waiting) {
            if (!e.in_view(left, top, 256, 192)) continue;
            e.phase = rails.begin(e.car, e.settings) ? newer::EnemyCart::Moving : newer::EnemyCart::Gone;
        }
        if (e.phase == newer::EnemyCart::Gone) continue;
        auto motion = e.advance(rails);
        newer::align_rail(e.car, motion, rails);
        auto result = armor.contact(cart, e);
        if (result == newer::Stomp) {
            ++stomps;
            pose(&rider, newer::Air);
        } else if (result == newer::Hit || result == newer::Wreck) {
            ++hits;
            if (result == newer::Wreck) {
                wrecked = true;
                return;
            }
        }
    }
}

void mobile_cart_save(newer::Cart &out) { out = cart; }

void mobile_cart_restore(const newer::Cart &state) {
    cart = state;
    // Keep the hardware frame monotonic. The next latch consumes the
    // corrected held buttons, and Cart owns the jump edge history.
    lastStep = hw_frame;
}

bool mobile_cart_view(MobileCartView &out, uint32_t room) {
    auto rail = tracks();
    if (!current.file || !cart.valid || !rail.usable(cart.path) || cart.node < 0 ||
        cart.node >= rail.paths[cart.path].mPointCount) return false;
    const auto &node = rail.point(cart.path, cart.node);
    // Some automatic cart entrances are drawn across a view boundary.
    // Resolve those by the rail position if no object view was assigned.
    int x = cart.x/newer::Unit + 24, y = -cart.y/newer::Unit;
    for (unsigned i=0; i<gTableRecordCounts[7]; ++i) {
        const auto &r = gCourseTables[7].mRectRecords[i];
        if (room != 255 ? r.mId != room :
            x+24 < r.mLeft || x-24 >= r.mLeft+r.mWidth ||
            y < r.mTop || y >= r.mTop+r.mHeight) continue;
        out.room = r.mId;
        out.left = r.mLeft;
        out.top = r.mTop;
        out.right = r.mLeft+r.mWidth;
        out.bottom = r.mTop+r.mHeight;
        out.wheel = cart.wheel;
        out.direction = cart.direction;
        out.rotation = cart.rotation;
        out.airborne = cart.airborne;
        if (!cart.airborne) out.pan = node.mSpeedPerCall;
        return true;
    }
    return false;
}
