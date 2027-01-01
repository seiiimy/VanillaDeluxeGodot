// Campaign state lives with coop_*.cpp in the rollback snapshot.
#include "newer.h"
#include "newer_restart.h"
#include "newer_events.h"
#include "newer_audio.h"
#include "autoload_3/slot_and_material_texture_state.h"
#include "ov011/slot_player_state.h"
#include "ov028/koopa_jr.h"
#include "ov042/killer.h"
#include "ov042/bombhei.h"
#include "ov000/tile_map_view_ov000.h"
#include "newer_cart_pose.h"
#include "newer_motion.h"
#include "course_object_params.h"
#include "newer_enemy_cart.h"
#include "newer_dragon_coins.h"
#include "main/file_loading.h"
#include "cpu_copy_clear_16.h"
#include "main/sound_ids.h"
#include "coop.h"
#include "platform.h"
#include "types.h"
#include "ov010/slot_player_pch.h"
#include "main/slot_players.h"
#include "main/save_blocks.h"
#include "main/slot_input.h"
#include "ov010/slot_player.h"
#include "ov010/slot_player_value_tables.h"
#include "ov011/character_model.h"
#include "main/file_ids.h"
#include "animation_object_calc.h"
#include "main/second_startup_screen.h"
#include "parent_start_and_heap_forwarding.h"
#include "ov010/slot_zoom.h"
#include "main/text_reader_and_canvas.h"
#include "main/course_table.h"
#include "main/course_entries.h"
#include "main/frame_counter.h"
#include "main/smoothed_value.h"
#include "main/remembered_game_state.h"
#include "main/rect_records.h"
#include "main/display_and_geometry_init.h"
#include "main/file_slot_loading.h"
#include "main/model_render.h"
#include "main/sound_requests.h"
#include "sound_archive_load.h"
#include "sound_player_control.h"
#include "main/emitter_managers.h"
#include "main/file_slot.h"
#include "autoload_2/object_lists.h"
#include "autoload_2/process_kinds.h"
#include "autoload_2/vector.h"
#include "autoload_3/course_and_remembered_game_state.h"
#include "ov000/course_scene.h"
#include "ov000/tile_contact.h"
#include "ov010/slot_player_value_tables.h"
#include "ov000/reactive_object.h"
#include "ov011/slot_player_state.h"
#include "ov010/common.h"
#include "ov010/projectile.h"
#include "ov054/star_coin.h"
#include "ov024/karon.h"
#include "ov010/koopa_troopa.h"
#include "ov068/met.h"
#include "autoload_3/course_tables_rect_entries.h"
#include "autoload_3/transition_view_and_toon_state.h"
#include "autoload_3/sound_player_state_and_kind_records.h"
#include "ov000/tile_contact_find.h"
#include "itcm/tile_contact_itcm.h"
#include "model_set_and_texture_getters.h"
#include "geometry_flush_and_node_opcodes.h"
#include "matrix_4x3_basic_2.h"
#include "registers.h"
#include "background_pointer_getters.h"
#include "fixed12.h"
#include "file_references_touch_and_rotation_matrices.h"
#include "fixed_arctangent.h"

extern "C" int snprintf(char *out, __SIZE_TYPE__ size, const char *format, ...);

namespace newer {
// Use the port's input capacity. When the shared player code is widened,
// the expansion follows it without creating its own players or packet format.
enum { Capacity = PLAYER_SLOTS };
static_assert(Capacity <= int(Seats) && Capacity <= sizeof(gSlotDownBits) / sizeof(gSlotDownBits[0]) && Capacity <= sizeof(gSlotActionMasks) / sizeof(gSlotActionMasks[0]),
              "Campaign input and cart capacity differ");
static int players() {
    if (!coop_campaign()) return 1;
    return coop_players < Capacity ? coop_players : Capacity;
}

struct Texture { u32 image, palette; };
struct Vehicle {
    Cart car;
    CartArmor armor;
    u32 settings;
    int fallLimit;
    bool used;
    u8 ducking;
    u8 turnTicks;
    int panX, panY;
    u32 cameraNode;
};
struct Throw {
    int x, y, width, height, travel, speed, angle;
};
struct Chase {
    enum Phase { Waiting, Intro, Pursuit, Charge, Defeat, Spin } phase;
    u32 param;
    int left, top, right, bottom, x, y, turn, scale, timer, stun, origin, limit;
    struct Shot { int x,y,vx,vy,angle,radius,age; bool bounced; } shots[3];
    Texture ice;
    ModelRenderAnimation *model;
};
struct FinalBattle {
    enum Phase { Wait, Intro, Duel, Barrage, ChaseIntro, Follow, Dive, Rise, Defeat, Done } phase;
    unsigned param;
    int startX, floorY, right, bottom, zone[4], left, scroll, speed;
    int room, cameraX, mixTicks, layerVolume, drumVolume, audioSlot;
    int x, y, angle, timer, junior, damage;
    bool bulletVolley;
    int vx, subX, action, actionTimer, actionDelay;
    int targetSeat, hitTimer;
    int followY, diveOrigin, diveSpeed, fractionX, fractionY;
    unsigned victorySeats;
    struct Flame { int x, y, vx, vy, life; } fire[12];
    Texture flame;
    ModelRenderAnimation *body, *copter;
};
struct SkyEnemy {
    enum Phase { Dormant, Waiting, Follow, Spiral, Dive, Volley, Return, Gone } phase;
    unsigned param, sequence;
    int x, y, baseline, origin, pivotX, pivotY, vx, timer, shine, target, room;
};
struct SkyShot {
    int x, y, vx, vy, angle, radius, age;
    bool ice, rebound, bounced;
};
struct Sky {
    SkyEnemy enemies[4];
    int count;
    struct Source { int x, y; unsigned param; bool fired; } sources[4];
    int placed;
    SkyShot shots[128]; // H12_1 has repeated four-tick volleys from multiple emitters.
    Texture body[3], ball[2];
};
#include "newer_thunder.h"
struct Level {
    struct SoundRoom { unsigned char set; bool tempo; } soundRooms[256];
    struct Lava {
        unsigned param;
        int left, right, bottom, width, height, room, offset, frame;
        Texture art[12];
    } lava;
    struct Conductor {
        int x, y, width, height;
        unsigned settings, charge, sound, spark;
    } conductors[22];
    unsigned conductorCount;
    Texture conductorArt[2];
    struct Midpoint {
        int x, y, angle, room, owner, shake, seat;
        unsigned event, entry, area;
    } flags[2];
    int flagCount;
    Texture flagArt[4];
    ThunderBank thunder;
    Sky sky;
    FinalBattle finalBattle;
    Chase chase;
    struct { int x, y, tick; unsigned destination; Texture art[3]; } gate;
    struct {
        int x, y, tick, lead, rank[Capacity];
        unsigned participants;
        ModelRenderAnimation *model;
        Texture art[2];
    } rescue;
    motion::Bank motionBank;
    struct TripleEntry { int x, y; u32 params, variant; } triples[8];
    Texture tripleTexture[4][2];
    Texture cannonball;
    bool hasCannons;
    unsigned tripleCount, tripleStarted, tripleHits;
    DragonCoins dragons;
    struct Prize { int x,y,depth,type,owner,age; } prizes[16];
    unsigned prizeCount, prizeTick;
    Texture prizeArt[5];
    Texture dragonTexture;
    EnemyCart enemies[8];
    unsigned enemyCount, enemyStarts, stomps, cartHits;
    u32 smokeSeed;
    u8 group, subgroup, flat;
    bool cartPickups, carryDamage;
    Texture enemyTexture[2];
    Vehicle vehicles[16];
    unsigned count, active, seats, jumps, last, held, thrown[Seats], collisions;
    Texture cart[4], hammer;
    struct { int x, y; } loops[8];
    unsigned loopCount;
    Texture loop[2];
    bool testingHammer;
    Throw shots[16];
    struct { unsigned char remaining; bool touching, coasting; } boosts[Seats];
};
static Level s;
bool final_arena() { return s.finalBattle.param != 0 && layout119(); }
bool rescue_complete() { return layout119() && s.rescue.tick >= 60 + 737; }
int credits_frame;
static DragonCollection collected;
static struct BonusRun {
    unsigned short taken[256];
    unsigned coins[Capacity];
    unsigned fingerprint;
} bonuses;

void reset_dragon_coins() { collected = DragonCollection{}; bonuses = {}; }

bool enabled() {
    return hw_rom && hw_rom_size >= 0x200 && hw_rom[0x1ac] == 'V' && hw_rom[0x1ad] == 'D'
        && hw_rom[0x1ae] == 'N' && hw_rom[0x1af] == '2';
}


// The supplied Windows 1.19 build added two complete six-file tilesets.
// Other revisions use their own original lookup tables.
bool layout119() {
    static const char expected[] = "85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6";
    if (!enabled()) return false;
    for (int i = 0; i < 64; ++i)
        if (hw_rom[0x1b0 + i] != expected[i]) return false;
    return true;
}

unsigned tile_file(unsigned index, unsigned part, unsigned fallback) {
    if ((index != 68 && index != 69) || !layout119()) return fallback;
    return 3137 - 131 + 6 * (index - 68) + part;
}

#include "newer_tiles.h"

static Rails<Path, PathPoint> tracks() {
    // The loader has rebased all object paths onto block 11's points.
    return {gCourseTables[10].mPaths, gCourseTables[11].mPathPoints,
            int(gTableRecordCounts[10]), int(gTableRecordCounts[11] + gTableRecordCounts[12])};
}

#include "newer_motion_native.h"

static void roll_area();
void begin_area() {
    roll_area();
    // A release zone can detach the party before the next area is loaded.
    // Preserve the outgoing damage for the next linked entrance cart only.
    // Restarting this room or entering another course starts a fresh ride.
    const bool carry = s.count && s.group == gCurrentGroup && s.subgroup == gCurrentSubgroup &&
                       s.flat != gCurrentFlatItemIndex &&
                       (s.active ? s.vehicles[s.active - 1].armor.damaged : s.carryDamage);
    s = Level{};
    s.group = gCurrentGroup;
    s.subgroup = gCurrentSubgroup;
    s.flat = gCurrentFlatItemIndex;
    s.carryDamage = carry;
}

bool collect(const ObjectEntry *entry) {
    if (entry->mKindIndex == 325 && layout119()) {
        // The last stock cloud graphic is a room audio marker in 1.19.
        const int x = entry->mTileX*16, y = entry->mTileY*16;
        const unsigned settings = entry->mCreationParam;
        for (unsigned i=0; i<gTableRecordCounts[7]; ++i) {
            const auto &r = gCourseTables[7].mRectRecords[i];
            if (x < r.mLeft || x >= r.mLeft+r.mWidth || y < r.mTop || y > r.mTop+r.mHeight) continue;
            auto &room = s.soundRooms[r.mId];
            if (settings & 0xf000) room.tempo = true;
            else if (settings & 0xf0000) room.set = 0;
            else if (settings <= 16) room.set = 1 + settings;
            break;
        }
        return true;
    }
    if (entry->mKindIndex == 5 && layout119()) {
        // Both authored waves fill a room. G08_2's marker is on its bottom edge.
        const int x = entry->mTileX * 16, y = entry->mTileY * 16;
        for (unsigned j = 0; j < gTableRecordCounts[7]; ++j) {
            const auto &r = gCourseTables[7].mRectRecords[j];
            if (x < r.mLeft || x >= r.mLeft + r.mWidth || y < r.mTop || y > r.mTop + r.mHeight) continue;
            auto &w = s.lava;
            const unsigned p = w.param = entry->mCreationParam;
            w.room = r.mId;
            w.left = r.mLeft * Unit;
            w.right = (r.mLeft + r.mWidth) * Unit;
            w.width = ((p & 15) + 1) * 16;
            w.height = (((p >> 4) & 15) + 1) * 16;
            w.bottom = -(y + 16) * Unit + ((p & 0x2000) ? 8 * Unit : 0) + ((p & 0x4000) ? 0x4500 : 0);
            break;
        }
        return true;
    }
    if (entry->mKindIndex == 297 && layout119() && s.conductorCount < 22) {
        auto &c = s.conductors[s.conductorCount++];
        const unsigned p = c.settings = entry->mCreationParam;
        c.width = (2 + (p & 15)) * 16;
        c.height = (2 + ((p >> 4) & 15)) * 16;
        c.x = entry->mTileX * 16 + ((p & 0x1000) ? 8 : 0);
        c.y = entry->mTileY * 16 - ((p & 0x2000) ? 8 : 0);
        return true;
    }
    if (entry->mKindIndex == 132 && layout119() && s.flagCount < 2) {
        const unsigned data = entry->mCreationParam;
        auto &flag = s.flags[s.flagCount++];
        flag.x = (entry->mTileX * 16 + ((data & 0x10000) ? 8 : 0)) * Unit;
        flag.y = (-int(entry->mTileY) * 16 - 44 + ((data & 0x20000) ? 8 : 0)) * Unit;
        flag.angle = -int((data >> 8) & 255) * 256;
        flag.event = data & 255;
        flag.entry = data >> 28;
        flag.area = (data >> 24) & 15;
        return true;
    }
    if (layout119() && s.thunder.collect(entry)) return true;
    if (entry->mKindIndex == 44 && layout119()) {
        // Sprite 44 maps to actor 46 in the mounted 1.19 profile table.
        auto &sky = s.sky;
        if (sky.count < 4) {
            auto &a = sky.enemies[sky.count++];
            a.param = entry->mCreationParam;
            a.x = (entry->mTileX * 16 + 8) * Unit;
            a.y = a.baseline = -(entry->mTileY * 16 + 8) * Unit;
            a.sequence = unsigned(a.x) ^ unsigned(a.y) ^ a.param ^ sky.count;
        }
        return true;
    }
    if (entry->mKindIndex == 143 && layout119()) {
        auto &sky = s.sky;
        if (sky.placed < 4)
            sky.sources[sky.placed++] = {int(entry->mTileX)*16*Unit, -int(entry->mTileY)*16*Unit,
                                         entry->mCreationParam, false};
        return true;
    }
    if (entry->mKindIndex == 10 && layout119() && !entry->mCreationParam) {
        s.rescue.x = (int(entry->mTileX) * 16 + 8) * Unit;
        s.rescue.y = -int(entry->mTileY) * 16 * Unit;
        return true;
    }
    if (entry->mKindIndex == 16 && entry->mCreationParam == 0x502 && layout119()) {
        auto &f = s.finalBattle;
        f.startX = int(entry->mTileX)*16;
        f.floorY = int(entry->mTileY)*16;
        f.param = entry->mCreationParam;
        return true;
    }
    if (entry->mKindIndex == 14 && layout119()) {
        s.gate.x = int(entry->mTileX) * 16 - 48;
        s.gate.y = int(entry->mTileY) * 16 + 80;
        s.gate.destination = entry->mCreationParam & 255;
        return true;
    }
    // The sole zero-speed sprite 169 sits below H11_1's camera. It
    // requests the cannonball texture, not a stock rotating platform.
    if (entry->mKindIndex == 169 && !entry->mCreationParam && layout119()) {
        s.hasCannons = true;
        return true;
    }
    if (entry->mKindIndex == 15 && layout119()) {
        const int event = entry->mCreationParam & 255;
        if (event > 0 && event <= 64) {
            s.chase.param = entry->mCreationParam;
            s.chase.x = int(entry->mTileX) * 16 * Unit;
            s.chase.y = -int(entry->mTileY) * 16 * Unit;
        }
        return true;
    }
    if (entry->mKindIndex == 324 && layout119()) {
        motion::Point origin{int(entry->mTileX) * motion::Tile, -(int(entry->mTileY) + 1) * motion::Tile};
        s.motionBank.add(entry->mCreationParam, origin, entry->mCreationFlagHandles >> 8,
                         gCourseTables[13].mBytes, gTableRecordCounts[13]);
        return true;
    }
    if (entry->mKindIndex == 6 && layout119()) {
        // Some entries in 1.19 preload a texture bank without placing a block.
        const u32 p = entry->mCreationParam;
        if (!(p & (1u << 28)) && s.tripleCount < 8) {
            const int x = int(entry->mTileX) * 16 + 24 + ((p & 0x10000) ? 8 : 0);
            const int y = int(entry->mTileY) * 16 + 16 - ((p & 0x20000) ? 8 : 0);
            s.triples[s.tripleCount++] = {x * Unit, -y * Unit, p, 0};
        }
        return true;
    }
    if (entry->mKindIndex == 12 && layout119()) {
        if (s.enemyCount < sizeof s.enemies / sizeof s.enemies[0]) {
            EnemyCart &e = s.enemies[s.enemyCount++];
            e.settings = entry->mCreationParam;
            e.tileX = entry->mTileX;
            e.tileY = entry->mTileY;
        }
        return true;
    }
    if (entry->mKindIndex == 18 && (entry->mCreationParam & 15) == 3 && layout119()) {
        s.dragons.add(entry->mTileX, entry->mTileY, entry->mCreationParam);
        return true;
    }
    if (entry->mKindIndex == 18 && layout119() && s.prizeCount < 16) {
        const unsigned p = entry->mCreationParam;
        auto &a = s.prizes[s.prizeCount++];
        a.type = (p & 15) <= 4 ? int(p & 15) : 0;
        a.x = (entry->mTileX*16 - 4 + ((p & 0x100) ? 8 : 0))*Unit;
        a.y = (-int(entry->mTileY)*16 - 16 + ((p & 0x200) ? 8 : 0))*Unit;
        a.depth = (p & 0x400) ? 0x200000 : 0;
        return true;
    }
    // The two layers of the loop straddle the moving cart. The sprite
    // origin is the lower left tile. A load-only entry emits no geometry.
    if (layout119() && entry->mKindIndex == 7 && !(entry->mCreationParam & 255)) {
        if (!(entry->mCreationParam & 0xf00) && s.loopCount < 8) {
            auto &loop = s.loops[s.loopCount++];
            loop.x = (int(entry->mTileX) * 16 + 64) * Unit;
            loop.y = (64 - int(entry->mTileY) * 16) * Unit;
        }
        return true;
    }
    // Newer 1.19 reuses stock player entries for custom objects. The campaign
    // already creates each player. Keep recognized objects above and let any
    // future native mapping through instead of spawning a duplicate player.
    if (entry->mKindIndex >= 1 && entry->mKindIndex <= 9 && layout119() &&
        GetProcessKindByKindIndex(entry->mKindIndex) == PROCESS_KIND_SLOT_PLAYER) return true;
    if (entry->mKindIndex != 11) return false;
    unsigned flags = entry->mCreationParam;
    if (flags & (1u << 21) && !IsRememberedCourseCurrent()) return true;
    if (s.count < 16) s.vehicles[s.count++].settings = flags;
    return true;
}

static u32 word(u32 pos) {
    return (u32)hw_rom[pos] | ((u32)hw_rom[pos+1] << 8) | ((u32)hw_rom[pos+2] << 16) | ((u32)hw_rom[pos+3] << 24);
}

static void textures(unsigned file, Texture *out, int count) {
    const u32 fat = word(0x48), size = word(0x4c);
    if (size > hw_rom_size || fat > hw_rom_size - size || file >= size / 8) return;
    const u32 a = word(fat + file * 8), b = word(fat + file * 8 + 4);
    if (b > hw_rom_size || a >= b || b - a < 64 || word(a + 8) > b - a) return;
    if (word(a) != 0x30585442 && word(a) != 0x30444d42) return;
    LoadedFile *loaded = AcquireHeapFileInActiveSlots(file - 131, 0);
    if (!loaded) return;
    NNSG3dResTex *tex = NNS_G3dGetTex((NNSG3dResFileHeader *) loaded);
    if (!tex) return;
    for (int i = 0; i < count; ++i) {
        u32 image, palette;
        // The underground triple block reuses the active palette after a hit.
        // In the daylight one the active picture has no palette (direct color),
        // so the only palette of the file belongs to the spent picture.
        const int pal = file == 2668 || file == 2669 ? 0 : i;
        if (TryReadTextureImageParam(tex, i, &image) && TryReadTexturePaletteBase(tex, pal, &palette))
            out[i] = {image, palette};
    }
}

#include "newer_room_audio.h"
static bool can_board(SlotPlayer *p);
static void release_party(int room = -1) {
    for (int i=0; i<players(); ++i) {
        auto *p = GetObjectBySlot(i);
        if (can_board(p) && p->mLinkedObject && (room < 0 || p->mContainingRectId == room))
            release_for_script(p);
    }
}
#include "newer_roll.h"

bool carry_locked(SlotPlayer *p) {
    if (riding(p->mOwnerSlot) || s.gate.tick || s.rescue.tick || (playing_roll() && !roll.control))
        return true;
    const auto &f = s.finalBattle;
    return f.param && f.room == p->mContainingRectId &&
           (f.phase == FinalBattle::Intro || f.phase == FinalBattle::Defeat);
}
static void start_triples();
static void start_conductors();
static bool ready(SlotPlayer *p);
#include "newer_sun.h"
void spawn_event_shot(int x, int y, unsigned param) {
    if (layout119() && sky_near(x,y,256)) sky_fire(x,y,param);
}
#include "newer_final.h"
#include "newer_chase.h"
#include "newer_gate.h"
static void load_rescue();
static void step_rescue();

void load() {
    load_roll();
    if (s.lava.width) {
        for (int i=0; i<12; ++i) textures(2654+i,&s.lava.art[i],1);
        LoadKaronFiles();
    }
    if (s.flagCount) {
        const bool country = s.group == 7 && s.subgroup > 4 && s.subgroup != 13 && s.subgroup != 14;
        textures(2672 + s.group + int(country), s.flagArt, 4);
        for (int i = 0; i < s.flagCount; ++i) {
            auto &flag = s.flags[i];
            Vector base(flag.x,flag.y,0);
            flag.room = GetContainingRectId(&base);
        }
    }
    if (s.sky.count) textures(2646, s.sky.body, 3);
    for (int i = 0; i < s.sky.count; ++i) {
        auto &a = s.sky.enemies[i];
        Vector pos(a.x,a.y,0);
        a.room = GetContainingRectId(&pos);
    }
    if (s.sky.count || s.sky.placed) {
        textures(2644, &s.sky.ball[0], 1);
        textures(2645, &s.sky.ball[1], 1);
    }
    if (s.rescue.x) load_rescue();
    if (s.gate.destination)
        for (int i = 0; i < 3; ++i) textures(2696+i, &s.gate.art[i], 1);
    if (s.hasCannons) textures(2631, &s.cannonball, 1);
    load_chase();
    load_final();
    s.thunder.load();
    if (s.motionBank.count) motion::load(s.motionBank);
    unsigned variants = 0;
    for (unsigned i = 0; i < s.tripleCount; ++i) {
        auto &b = s.triples[i];
        int x = b.x / Unit, y = -b.y / Unit - 8;
        for (unsigned j = 0; j < gTableRecordCounts[7]; ++j) {
            const auto &r = gCourseTables[7].mRectRecords[j];
            if (x < r.mLeft || x >= r.mLeft + r.mWidth || y < r.mTop || y >= r.mTop + r.mHeight) continue;
            if (r.mBg3BackgroundId < 4) b.variant = r.mBg3BackgroundId;
            break;
        }
        if (!(variants & (1u << b.variant))) textures(2668 + b.variant, s.tripleTexture[b.variant], 2);
        variants |= 1u << b.variant;
    }
    // The collider list is ready here. The first step can be delayed until
    // after the entrance animation, leaving visible blocks absent in pipes.
    if (s.tripleCount) start_triples();
    if (s.conductorCount) {
        textures(2666, s.conductorArt, 2);
        start_conductors();
    }
    if (s.dragons.count) textures(2651, &s.dragonTexture, 1);
    for (unsigned i=0; i<s.prizeCount; ++i) {
        auto &a = s.prizes[i];
        if (!s.prizeArt[a.type].image) textures(2648+a.type,&s.prizeArt[a.type],1);
        if (bonuses.taken[u8(gCurrentFlatItemIndex)] & (1u<<i)) a.owner = -1;
    }
    for (unsigned i = 0; i < s.count; ++i) {
        Vehicle &v = s.vehicles[i];
        if (!tracks().begin(v.car, v.settings) || !layout119()) continue;
        // The ride overrides normal player physics, including the out-of-view
        // fall check. Remember the starting room before leaving its bounds.
        const int x = v.car.x / Unit + 24, y = -v.car.y / Unit;
        for (unsigned j = 0; j < gTableRecordCounts[7]; ++j) {
            const auto &r = gCourseTables[7].mRectRecords[j];
            // An automatic ride can enter from just outside the view, as in
            // H10_2. Match the 48 px cart footprint, not just its midpoint.
            const int margin = v.settings & (1u << 22) ? 24 : 0;
            if (x + margin < r.mLeft || x - margin >= r.mLeft + r.mWidth || y < r.mTop || y >= r.mTop + r.mHeight) continue;
            v.fallLimit = -(r.mTop + r.mHeight + 48) * Unit;
            break;
        }
    }
    if (s.count) textures(2692, s.cart, 4);
    s.cartPickups = s.count && layout119();
    if (s.enemyCount) textures(2693, s.enemyTexture, 2);
    if (s.loopCount) textures(2694, s.loop, 2);
    textures(2629, &s.hammer, 1);
}

static bool can_board(SlotPlayer *p) {
    return coop_player_plays(p) && !p->mActionsBlocked
        && !(p->mMotionFlags & PLAYER_FLAG_GOAL_POLE_GRABBED)
        && p->mActionFunc == &SlotPlayer::AdvanceDefaultAction;
}
static bool ready(SlotPlayer *p) {
    return can_board(p) && !p->mLinkedObject;
}
static bool has_exit(const Vehicle &v) {
    return cart_exit_zone(v.car.x,v.car.y,v.settings,gCourseTables[8].mZoneRects,gTableRecordCounts[8]) != 0;
}

static void step_dragons() {
    if (gCourseEndFlags & COURSE_END_SLOT_BITS) return;
    s.dragons.tick = (s.dragons.tick + 1) % 31;
    for (unsigned i = 0; i < s.dragons.count; ++i) {
        DragonCoin &coin = s.dragons.coins[i];
        Vector pos;
        pos.x = coin.x;
        pos.y = coin.y;
        pos.z = coin.depth;
        if (coin.chimes && !(--coin.chimes % 3))
            StartSoundId(SE_OBJ_COIN_BOUND, &pos);
        if (collected.mask & coin.bit) continue;
        for (int slot = 0; slot < players(); ++slot) {
            SlotPlayer *p = GetObjectBySlot(slot);
            if (!p || !coop_player_plays(p) || p->mActionsBlocked || (p->mCollider.mDisabledBits & COLLIDER_DISABLED_ANY))
                continue;
            if (p->mCollider.mDepthFilter && p->mCollider.mDepthFilter != COLLIDER_DEPTH_FILTER_ANY) continue;
            const ColliderParams &box = p->mCollider.mParams;
            if (!coin.overlaps(p->mPos.x + box.mOffsetX, p->mPos.y + box.mOffsetY,
                               box.mHalfWidth, box.mHalfHeight)) continue;
            const int reward = collected.take(coin.bit);
            if (reward < 0) break;
            StartSoundId(SE_OBJ_COIN_BOUND, &pos);
            // The fifth coin awards a life. Latch its sound choice on pickup
            // so a teammate collecting another coin cannot change this cue.
            coin.chimes = collected.count ? 9 : 0;
            pos.x = coin.x + 0xb000;
            pos.y = coin.y + 0x28000;
            pos.z = 0;
            AddScoreAtPositionUnlessTwoSlots(&pos, reward, slot);
            pos.x = coin.x + 0x8000;
            pos.y = coin.y + 0x10000;
            CreateEmitters121And122At(pos);
            break;
        }
    }
}
static void align_cart(Cart &c, Motion motion) {
    align_rail(c, motion, tracks());
}

// The offset is simulation state. Advance only once, even when several
// viewports draw the ride, and keep the takeoff node during a jump.
static void pan_cart(Vehicle &v, Motion motion) {
    const Cart &c = v.car;
    if (motion == Rolling || motion == Landed)
        v.cameraNode = tracks().point(c.path, c.node).mSpeedPerCall;
    advance_cart_camera(c.rotation, c.direction, v.cameraNode, v.panX, v.panY);
}

bool cart_view(int &x, int &y, int width, int height) {
    if (!s.active || !s.seats || !layout119() || (gCourseEndFlags & COURSE_END_SLOT_BITS)) return false;
    const Vehicle &v = s.vehicles[s.active - 1];
    if (!v.car.valid) return false;
    // Keep the outer seats inside the picture on steep climbs and reversals.
    const int dx = width > 80 * Unit ? width / 2 - 40 * Unit : 0;
    const int dy = height > 88 * Unit ? height / 2 - 44 * Unit : 0;
    const int cx = 24 * Unit, cy = 12 * Unit;
    x = v.car.x + (v.panX < cx-dx ? cx-dx : v.panX > cx+dx ? cx+dx : v.panX);
    y = v.car.y + (v.panY < cy-dy ? cy-dy : v.panY > cy+dy ? cy+dy : v.panY);
    return true;
}

unsigned cart_hash() {
    if (!s.count && !s.carryDamage) return 0;
    unsigned h = 2166136261u;
    auto add = [&](unsigned n) { h = (h ^ n) * 16777619u; };
    auto rail = [&](const Cart &c) {
        add(c.valid); add(c.path); add(c.node); add(c.along);
        add(c.x); add(c.y); add(c.vx); add(c.vy); add(c.rotation); add(c.direction);
        add(c.airborne); add(c.jump); add(c.speed); add(c.speedSetting);
        add(c.brakes); add(c.bounce); add(c.wheel);
        add(c.controls.owner); add(c.controls.next); add(c.controls.previous);
        add(unsigned(c.controls.shortened) | (unsigned(c.ownerAway) << 1));
    };
    // A warp temporarily clears the active cart. The next boarding still
    // depends on the previous button sample, used carts and carried damage.
    add(s.count); add(s.active); add(s.seats); add(s.held); add(s.carryDamage);
    add(s.cartPickups);
    for (unsigned i = 0; i < s.count; ++i) {
        const Vehicle &v = s.vehicles[i];
        add(v.used); add(v.car.valid);
        if (s.active != i + 1) continue;
        rail(v.car);
        add(v.panX); add(v.panY); add(v.cameraNode); add(v.ducking); add(v.turnTicks);
        add(v.armor.damaged); add(v.armor.blinking); add(v.armor.checkpoint);
        add(v.armor.smokeTicks); add(s.smokeSeed); add(v.fallLimit);
    }
    // Enemy carts run outside the engine's ordinary object list. Their
    // rail progress and defeat phase must survive a rider changing rooms.
    add(s.enemyCount);
    for (unsigned i = 0; i < s.enemyCount; ++i) {
        const EnemyCart &e = s.enemies[i];
        add(e.phase);
        if (e.phase == EnemyCart::Moving || e.phase == EnemyCart::Defeated) rail(e.car);
    }
    return h ? h : 1;
}

static void step_cart_armor(Vehicle &riders, bool touchedFlag) {
    CartArmor &armor = riders.armor;
    const Cart &c = riders.car;
    Vector pos(c.x, c.y, 0x20000);
    // The course's remembered bit stays set after the first flag, including
    // when the party reaches a second, independently activated midpoint.
    if (armor.step(IsRememberedCourseCurrent()) || (touchedFlag && armor.repair()))
        StartSoundId(SE_PLY_CHANGE_BIG, &pos);
    // Removing the collider here prevents another seat from receiving the
    // same pickup through the normal power-up callback later this frame.
    Process *item = NULL;
    while ((item = FindNextObjectOfKind(PROCESS_KIND_CONTENT_OBJECT, item))) {
        if (item->mEndRequested || item->mLifecycleState != PROCESS_LIFECYCLE_STATE_IN_EXECUTE_LIST) continue;
        ReactiveObject *object = static_cast<ReactiveObject *>(item);
        Collider &collider = object->mCollider;
        if (!collider.mInList || (collider.mDisabledBits & COLLIDER_DISABLED_ANY)) continue;
        const ColliderParams &box = collider.mParams;
        if (!CartArmor::mushroom(object->mCreationParam, object->mPos.x + box.mOffsetX - c.x,
                                 object->mPos.y + box.mOffsetY - c.y, box.mHalfWidth, box.mHalfHeight)) continue;
        StartSoundId(armor.repair() ? SE_PLY_CHANGE_BIG : SE_SYS_STOCK_ITEM, &pos);
        CreateEmitterAt(62, &object->mPos);
        collider.RemoveFromColliderList();
        item->RequestEnd();
    }
    if (armor.smoke()) {
        // A rollback-tracked local stream keeps cosmetic smoke from moving
        // the gameplay random sequence.
        pos.x += AdvanceRandomState(&s.smokeSeed) >> 15;
        pos.y += AdvanceRandomState(&s.smokeSeed) >> 15;
        pos.z += 0x200000;
        CreateEmitterAt(22, &pos);
    }
}

static void apply_cart_contact(Vehicle &riders, CartContact contact) {
    if (contact == Clear) return;
    Vector pos(riders.car.x, riders.car.y, 0);
    if (contact == Stomp) {
        ++s.stomps;
        StartSoundId(327, &pos);
    } else if (contact == Hit) {
        ++s.cartHits;
        StartSoundId(362, &pos);
        StartSoundId(334, &pos);
    } else {
        ++s.cartHits;
        const unsigned passengers = s.seats;
        s.seats = s.active = 0;
        for (int slot = 0; slot < players(); ++slot) {
            if (passengers & (1u << slot))
                GetObjectBySlot(slot)->TryStartDamageReaction(NULL, 0, 0, SLOT_PLAYER_REACTION_DEATH);
        }
    }
}

static void step_cart_enemies(Vehicle &riders) {
    for (unsigned i = 0; i < s.enemyCount; ++i) {
        EnemyCart &enemy = s.enemies[i];
        if (enemy.phase == EnemyCart::Waiting) {
            for (int slot = 0; slot < players(); ++slot) {
                if (!(s.seats & (1u << slot))) continue;
                if (!enemy.in_view(gViewLeft[slot] >> 12, gViewTop[slot] >> 12,
                                   gViewWidth[slot] >> 12, gViewHeight[slot] >> 12)) continue;
                enemy.phase = tracks().begin(enemy.car, enemy.settings) ? EnemyCart::Moving : EnemyCart::Gone;
                if (enemy.phase == EnemyCart::Moving) ++s.enemyStarts;
                break;
            }
        }
        if (enemy.phase == EnemyCart::Waiting || enemy.phase == EnemyCart::Gone) continue;
        const Motion motion = enemy.advance(tracks());
        align_cart(enemy.car, motion);
        apply_cart_contact(riders, riders.armor.contact(riders.car, enemy));
        if (!s.active) return;
    }
    // Use the live collider for both flying and grounded enemies.
    // The two Fire Bros in H10_2 bridge a gap between separate rails.
    const int types[] = {PROCESS_KIND_PARATROOPA, PROCESS_KIND_FIRE_BROS};
    for (int type : types) {
        Process *actor = NULL;
        while ((actor = FindNextObjectOfKind(type, actor))) {
            if (actor->mEndRequested || actor->mLifecycleState != PROCESS_LIFECYCLE_STATE_IN_EXECUTE_LIST) continue;
            ReactiveObject *target = static_cast<ReactiveObject *>(actor);
            Collider &collider = target->mCollider;
            const ColliderParams &box = collider.mParams;
            if (!collider.mInList || (collider.mDisabledBits & COLLIDER_DISABLED_ANY) ||
                !(box.mSecondCategoryMask & COLLIDER_SECOND_BIT_CARRIED_SLIDING) ||
                target->mDefeated || (target->mPendingReactions & PENDING_REACTION_ENEMY_CONTACT)) continue;
            const CartContact contact = riders.armor.contact_box(riders.car, target->mPos.x + box.mOffsetX,
                target->mPos.y + box.mOffsetY, box.mHalfWidth, box.mHalfHeight);
            // The 1.19 stomp callback passes the struck collider as both
            // arguments to the native shell hit, including its defeat response.
            if (contact == Stomp) ResolveSlideOrThrownContact(&collider, &collider);
            apply_cart_contact(riders, contact);
            if (!s.active) return;
        }
    }
}

// Newer DS 1.19 BoosterTile. Keep each rider's speed in rollback state,
// leaving the shared PowerRecord unchanged for the other players.
int boosted_speed(SlotPlayer *p) {
    if (!layout119() || unsigned(p->mOwnerSlot) >= Seats) return 0;
    auto &boost = s.boosts[p->mOwnerSlot];
    if (!ready(p) || p->mAnimationIndex == PLAYER_ANIMATION_WSLD) {
        boost = {};
        return 0;
    }
    if ((p->mActionFlags & PLAYER_FLAG_SKIP_GRAVITY) || p->mAnimationIndex == PLAYER_ANIMATION_STOOP ||
        p->mAnimationIndex == PLAYER_ANIMATION_TURN || p->mAnimationIndex == PLAYER_ANIMATION_TRNED) return 0;
    const u32 tile = GetTileValueAt((p->mPos.x >> 12) & ~15, (-p->mPos.y >> 12) & ~15);
    const bool panel = (tile & 0xf0) == 0xf0;
    if (panel) {
        if (!boost.touching) {
            StartSoundId(SE_SYS_RED_RING, &p->mPos);
            CreateEmitterAt(67, &p->mPos);
            p->mFacing = 0;
        }
        boost.remaining = 80;
    }
    boost.touching = panel;
    if (boost.remaining >= 20) {
        boost.coasting = true;
        p->mMoveSpeed = 5 * Unit;
        return 5 * Unit;
    }
    // 1.19 reduces the run cap for 19 ticks, then holds its last value
    // until the rider falls back to normal running speed.
    if (boost.remaining && p->mMoveSpeed > 0) p->mMoveSpeed += 0x100;
    if (p->mMoveSpeed <= 3 * Unit) boost.coasting = false;
    if (!boost.coasting) return 0;
    return 5 * Unit - (boost.remaining ? 20 - boost.remaining : 19) * 0x100;
}

#include "newer_midpoint.h"
#include "newer_lava.h"
#include "newer_bonus.h"
void step() {
    advance_roll();
    step_room_tempo();
    if (s.prizeCount || bonuses.fingerprint) step_bonuses();
    if (s.lava.width) step_lava();
    bool touchedFlag = false;
    if (s.flagCount) {
        unsigned unclaimed = 0;
        for (int i = 0; i < s.flagCount; ++i)
            if (!s.flags[i].owner) unclaimed |= 1u << i;
        step_midpoints();
        // Flags restored from the saved midpoint do not start a shake.
        for (int i = 0; i < s.flagCount; ++i)
            if ((unclaimed & (1u << i)) && s.flags[i].shake) touchedFlag = true;
    }
    if (touchedFlag) s.carryDamage = false;
    if (s.sky.count || s.sky.placed) step_sky();
    if (s.rescue.x) step_rescue();
    if (s.gate.destination) step_gate();
    for (auto &boost : s.boosts) if (boost.remaining) --boost.remaining;
    if (s.chase.param) step_chase();
    if (s.finalBattle.param) step_final();
    s.thunder.step();
    if (s.motionBank.count) motion::step(s.motionBank);
    if (s.dragons.count) step_dragons();
    if (!s.count) return;
    unsigned live = 0, down = 0, carrying = 0;
    bool placing = false;
    const int count = players();
    for (int slot = 0; slot < count; ++slot) {
        if (gSlotDownBits[slot] & gSlotActionMasks[slot].mJumpMask) down |= 1u << slot;
        SlotPlayer *player = GetObjectBySlot(slot);
        if (player && player->mActionFunc == &SlotPlayer::AdvancePlaceAtEntrance) placing = true;
        if (can_board(player)) {
            live |= 1u << slot;
            if (player->mLinkedObject) carrying |= 1u << slot;
        }
    }
    unsigned old = s.held;
    s.held = down;
    if (gCourseEndFlags & COURSE_END_SLOT_BITS) {
        s.seats = s.active = 0;
        s.carryDamage = false;
        return;
    }
    // A same-area warp keeps the old object table alive. Detach once
    // and wait for every rider's placement before the automatic cart
    // at the destination boards them (H10_2 has three separate rides).
    if (placing) {
        if (s.active) s.carryDamage = !touchedFlag && s.vehicles[s.active - 1].armor.damaged;
        s.active = s.seats = 0;
        return;
    }
    if (!s.active) {
        if (!live) return;
        for (unsigned i = 0; i < s.count && !s.active; ++i) {
            Vehicle &v = s.vehicles[i];
            if (v.used || !v.car.valid) continue;
            for (int slot = 0; slot < count; ++slot) {
                if (!(live & (1u << slot))) continue;
                SlotPlayer *p = GetObjectBySlot(slot);
                if (!cart_boardable(v.car,v.settings,p->mPos.x,p->mPos.y,p->mVelocity.y)) continue;
                s.active = i + 1;
                v.used = true;
                v.panX = p->mPos.x - v.car.x;
                v.panY = p->mPos.y - v.car.y;
                v.cameraNode = tracks().point(v.car.path, v.car.node).mSpeedPerCall;
                // A cart boarded on foot accelerates over its first 100
                // grounded ticks. Entrance carts are already at speed.
                if (!(v.settings & (1u << 22))) v.car.brakes = 100;
                if (s.cartPickups) {
                    v.armor.checkpoint = IsRememberedCourseCurrent();
                    v.armor.damaged = s.carryDamage && (v.settings & (1u << 22));
                    s.carryDamage = false;
                }
                v.car.controls.previous = old;
                break;
            }
        }
    }
    if (!s.active) return;
    if (carrying) {
        // Do not drop anything while merely passing a parked cart.
        for (int i = 0; i < count; ++i)
            if (carrying & (1u << i)) release_for_script(GetObjectBySlot(i));
        live = 0;
        for (int i = 0; i < count; ++i)
            if (ready(GetObjectBySlot(i))) live |= 1u << i;
    }
    s.seats = live;
    Vehicle &v = s.vehicles[s.active-1];
    Cart &c = v.car;
    if (!live) {
        v.ducking = 0;
        c.pause(down);
        return;
    }
    const int oldDirection = c.direction;
    Motion motion = tracks().tick(c, down, live);
    align_cart(c, motion);
    if (motion != Invalid) pan_cart(v, motion);
    // Turn once per vehicle tick, independent of the number of riders.
    if (oldDirection != c.direction) v.turnTicks = 40;
    else if (v.turnTicks) --v.turnTicks;
    // Each rider can stay crouched through a shared jump, but cannot
    // start a new crouch in midair. Release affects only that rider.
    v.ducking &= live;
    for (int slot = 0; slot < count; ++slot) {
        const unsigned bit = 1u << slot;
        if (!(live & bit)) continue;
        if (!(gSlotDownBits[slot] & 0x80)) v.ducking &= ~bit;
        else if (!c.airborne && !(v.ducking & bit)) {
            v.ducking |= bit;
            StartSoundId(345, &GetObjectBySlot(slot)->mPos);
        }
    }
    if (motion == Jumped) {
        s.last = c.controls.owner;
        ++s.jumps;
        for (int slot = 0; slot < count; ++slot) if (s.last == (1u << slot)) {
            StartSoundId(327, &GetObjectBySlot(slot)->mPos);
            break;
        }
    }
    const bool exiting = has_exit(v);
    if (v.fallLimit && c.airborne && c.vy < 0 && c.y < v.fallLimit && !exiting) {
        // Release every remaining seat before normal death/return handling.
        // Otherwise a single rider can drag the camera through empty space.
        s.seats = s.active = 0;
        for (int i = 0; i < count; ++i) if (live & (1u << i))
            GetObjectBySlot(i)->TryStartDamageReaction(NULL, 0, 0, SLOT_PLAYER_REACTION_DEATH);
        return;
    }
    if (motion == Invalid || exiting || c.y < -8192 * Unit) {
        s.carryDamage = motion != Invalid && exiting && !touchedFlag && v.armor.damaged;
        for (int i = 0; i < count; ++i) if (live & (1u << i)) {
            SlotPlayer *p = GetObjectBySlot(i);
            p->mVelocity.x = p->mMoveSpeed = c.vx;
            p->mVelocity.y = c.airborne ? c.vy : 4 * Unit;
            p->SetAnimationSpeed(Unit);
            p->mContactFlags &= ~SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED;
        }
        s.seats = s.active = 0;
    } else {
        if (s.cartPickups) {
            step_cart_armor(v, touchedFlag);
            step_cart_enemies(v);
        }
    }
}

bool riding(int slot) { return slot >= 0 && slot < Capacity && s.active && (s.seats & (1u << slot)); }

bool rider_view(SlotPlayer *p, int &angle, int &scale) {
    if (!riding(p->mOwnerSlot) || p != GetObjectBySlot(p->mOwnerSlot) || !ready(p)) return false;
    angle = s.vehicles[s.active - 1].car.rotation;
    scale = rider_draw_scale(s.seats);
    return true;
}

bool ride(SlotPlayer *p) {
    if (playing_roll() && ready(p) && roll.moon && !p->mSpeedTableIndex)
        p->RefreshSpeedTables(1);
    if (playing_roll() && ready(p) && !roll.control) {
        p->mVelocity.x = p->mVelocity.y = p->mMoveSpeed = p->mTargetSpeed = 0;
        if (roll.facing) {
            unsigned bit = 1u << p->mOwnerSlot;
            p->mRotation.mAngleY = 0;
            p->mPos.x = (0x1378 + 12*(players()-1) - 24*p->mOwnerSlot)*Unit;
            p->mPos.y = -0x5d0*Unit;
            if (!(roll.posed & bit)) {
                p->StartAnm(0,1,0,Unit,0);
                roll.posed |= bit;
            }
            if (roll.won && !(roll.cheered & bit)) {
                p->StartAnm(0x63,0,0,Unit,0);
                roll.cheered |= bit;
            }
        }
        p->AdvanceAnimation();
        return true;
    }
    if (s.rescue.tick && ready(p)) {
        p->mVelocity.x = p->mVelocity.y = p->mMoveSpeed = p->mTargetSpeed = 0;
        p->AdvanceAnimation();
        return true;
    }
    if ((s.finalBattle.phase == FinalBattle::Intro ||
         (s.finalBattle.phase == FinalBattle::Defeat && s.finalBattle.timer > 0)) &&
        ready(p) && p->mContainingRectId == s.finalBattle.room) {
        // A player can cross the approach trigger while jumping. Keep
        // normal gravity and collision until that particular player lands.
        p->mVelocity.x = p->mMoveSpeed = p->mTargetSpeed = 0;
        if (!(p->mContactFlags & SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED)) return false;
        if (s.finalBattle.phase == FinalBattle::Defeat) {
            const int t = s.finalBattle.timer;
            const unsigned bit = 1u << p->mOwnerSlot;
            p->mVelocity.y = 0;
            p->mRotation.mAngleY = 0;
            if (!(s.finalBattle.victorySeats & bit) || t == 20 || t == 220) {
                // The party shares a single celebration clock. A late
                // landing joins the current pose without restarting it.
                const bool cheering = t >= 20 && t < 220;
                p->StartAnm(cheering ? 0x63 : 0,1,0,Unit,0);
                s.finalBattle.victorySeats |= bit;
            }
        }
        p->AdvanceAnimation();
        return true;
    }
    if (s.gate.tick && ready(p)) {
        p->mVelocity.x = p->mVelocity.y = p->mMoveSpeed = p->mTargetSpeed = 0;
        return true;
    }
    if (!riding(p->mOwnerSlot) || !ready(p)) return false;
    const Vehicle &v = s.vehicles[s.active - 1];
    const Cart &c = v.car;
    int offset = seat_offset(s.seats, p->mOwnerSlot);
    int height = !p->mPower ? 6 : p->mPower == 4 ? 8 : 0;
    int dx = offset * c.direction * Unit;
    int dy = 0x5800 + height * Unit;
    // The cart stores signed rotations. The lookup table covers one unsigned turn.
    int co = FX_CosIdx((u16)c.rotation), si = FX_SinIdx((u16)c.rotation);
    p->mPos.x = c.x + 24 * Unit + (dx * co - dy * si) / Unit;
    p->mPos.y = c.y + 12 * Unit + (dx * si + dy * co) / Unit;
    p->mVelocity.x = p->mVelocity.y = p->mMoveSpeed = p->mTargetSpeed = 0;
    p->mFacing = c.direction < 0;
    const int yaw = c.airborne ? (p->mFacing ? -0x3400 : 0x2800) : c.direction * 0x4000;
    const int arc = c.airborne ? 0x5c00 : 0x8000;
    p->mRotation.mAngleY = yaw - c.direction * v.turnTicks * arc / 40;
    const bool duck = (v.ducking & (1u << p->mOwnerSlot)) != 0;
    const int pose = duck ? PLAYER_ANIMATION_STOOP :
        !c.airborne ? PLAYER_ANIMATION_WAIT :
        c.vy > 0x200 ? PLAYER_ANIMATION_JUMP : PLAYER_ANIMATION_JUMP_TWO;
    const int speed = pose == PLAYER_ANIMATION_WAIT ? Unit : 0;
    // StartAnm rewinds to frame zero. Only restart when changing poses.
    if (p->mAnimationIndex != pose || p->mAnimationSpeed != speed)
        p->StartAnm(pose, pose == PLAYER_ANIMATION_JUMP_TWO, 0, speed, 0);
    if (!duck) p->AdvanceAnimation();
    // A high jump may leave the camera rectangle for a few frames.
    // The entry scanner only has buckets for the 32 defined region IDs.
    u8 region = GetContainingRectId(&p->mPos);
    if (region < 32) p->mContainingRectId = region;
    p->mContactFlags &= ~SLOT_PLAYER_CONTACT_NEGATIVE_Y_BLOCKED;
    return true;
}

// A rider skips the normal tile and object contact step, and with it every
// coin. Coins laid along a rail sit at the height of the cart's body, below
// all seats, so the cart itself picks them up for its first rider.
static void take_coins(SlotPlayer *p, int x, int y, int halfWidth, int halfHeight) {
    const auto kept = p->mCollider.mParams;
    auto &area = p->mCollider.mParams;
    area.mOffsetX = x - p->mPos.x;
    area.mOffsetY = y - p->mPos.y;
    area.mHalfWidth = halfWidth;
    area.mHalfHeight = halfHeight;
    p->mCollider.ProbeTilesInRect(0x100000, 0, p->mOwnerSlot, 0);
    p->mCollider.mParams = kept;
    // Placed coin objects between the tiles.
    x &= gWrapMask;
    for (Bounds *b = gBoundsListHead; b != NULL; b = b->mNext) {
        if (!(b->mTileValue & TILE_VALUE_COIN) || (b->mScanFlags & BOUNDS_SCAN_FLAGS_EXCLUDED)) continue;
        if (x + halfWidth < b->mTopLeft.mX || x - halfWidth > b->mBottomRight.mX ||
            y - halfHeight > b->mTopLeft.mY || y + halfHeight < b->mBottomRight.mY) continue;
        if (b->mTileValue != 0x20002) {
            Vector pos(b->mTopLeft.mX, b->mTopLeft.mY, 0);
            TryAddCoin(p->mOwnerSlot);
            AddScore(p->mOwnerSlot, 100);
            CreateCoinTileEmitter(pos, 0);
            StartSoundId(SE_OBJ_GET_COIN, &pos);
        }
        b->mContactFlags |= BOUNDS_CONTACT_FLAG_COIN_COLLECTED;
        b->mScanFlags |= BOUNDS_SCAN_FLAG_COIN_COLLECTED;
    }
}

void ride_coins(SlotPlayer *p) {
    if (!riding(p->mOwnerSlot) || !ready(p)) return;
    const auto body = p->mCollider.mParams;
    take_coins(p, p->mPos.x + body.mOffsetX, p->mPos.y + body.mOffsetY, body.mHalfWidth, body.mHalfHeight);
    if (s.seats & ((1u << p->mOwnerSlot) - 1)) return;
    const Cart &c = s.vehicles[s.active - 1].car;
    take_coins(p, c.x + 24 * Unit, c.y + 12 * Unit, 14 * Unit, 14 * Unit);
}

// Vertices use sixteenths of a pixel before applying the matrix scale.
static void quad(Texture t, int x, int y, int w, int h, int tw, int th, int angle, int depth,
                 int frameY = 0, bool mirror = false) {
    if (!t.image) return;
    NNS_G3dGeFlushBuffer();
    G3_LoadMtx43(&gViewMatrix);
    reg_G3_MTX_TRANS = x; reg_G3_MTX_TRANS = y; reg_G3_MTX_TRANS = depth;
    reg_G3_MTX_SCALE = 0x100000; reg_G3_MTX_SCALE = 0x100000; reg_G3_MTX_SCALE = Unit;
    reg_G3_DIF_AMB = 0xffff; reg_G3_SPE_EMI = 0;
    reg_G3_POLYGON_ATTR = 0x031f00c0;
    reg_G3_TEXIMAGE_PARAM = t.image; reg_G3_TEXPLTT_BASE = t.palette;
    int co = FX_CosIdx((u16)angle), si = FX_SinIdx((u16)angle);
    reg_G3_BEGIN_VTXS = 1;
    for (int i = 0; i < 4; ++i) {
        int u = i == 1 || i == 2, v = i >= 2;
        int a = u ? w : -w, b = v ? -h : h;
        unsigned vx = (u16)((a * co - b * si) / 512), vy = (u16)((a * si + b * co) / 512);
        reg_G3_TEXCOORD = ((mirror ? 1 - u : u) * tw * 16) | (((frameY + v * th) * 16) << 16);
        reg_G3_VTX_16 = vx | (vy << 16); reg_G3_VTX_16 = 0;
    }
    reg_G3_END_VTXS = 0;
}

#include "newer_triple_block.h"
#include "newer_conductor.h"
#include "newer_rescue.h"
#include "newer_cannonball.h"

static void draw_cart(const Cart &c, Texture body, Texture wheel, bool enemy) {
    int cx = c.x + 24 * Unit, cy = c.y + (enemy ? 0x1141d : 12 * Unit);
    const int depth = enemy ? 0 : 0x30000;
    quad(body, cx, cy, 48, enemy ? 29 : 24, 128, enemy ? 128 : 64,
         c.rotation, depth, 0, enemy && c.direction < 0);
    int co = FX_CosIdx((u16)c.rotation), si = FX_SinIdx((u16)c.rotation);
    for (int k = -1; k <= 1; k += 2) {
        int wx = cx + k * 10 * co + 13 * si;
        int wy = cy + k * 10 * si - 13 * co;
        quad(wheel, wx, wy, 13, 13, 32, 32, c.wheel + c.rotation, depth + 0x100);
    }
}

void draw() {
    draw_roll();
    for (unsigned i=0; i<s.prizeCount; ++i) {
        const auto &a = s.prizes[i];
        if (a.owner) continue;
        const int width = a.type == 4 ? 22 : 19, height = a.type ? 22 : 19;
        quad(s.prizeArt[a.type],a.x+width*Unit/2,a.y+height*Unit/2,width,height,
             32,32,0,a.depth,a.type ? (s.prizeTick/8)*32 : 0);
    }
    if (s.lava.width) {
        const auto &w = s.lava;
        const int frame = w.frame / 8, half = w.width / 2, centerY = w.bottom + w.height * Unit / 2;
        const int period = (w.width + int((w.param >> 16) & 15) * 16) * Unit;
        for (int x = w.left + w.offset; x < w.right; x += period) {
            if (!sky_near(x + half*Unit,centerY,640 + half)) continue;
            quad(w.art[frame],x+half*Unit/2,centerY,half,w.height,64,128,0,0x300000);
            quad(w.art[(12-frame)%12],x+3*half*Unit/2,centerY,half,w.height,64,128,0,0x300000,0,true);
        }
    }
    for (int i = 0; i < s.flagCount; ++i) {
        const auto &f = s.flags[i];
        int angle = f.angle + FX_CosIdx((u16)(f.shake * 65536 / 360)) * f.shake * 3 / Unit;
        const int co = FX_CosIdx((u16)angle), si = FX_SinIdx((u16)angle);
        quad(s.flagArt[0], f.x + 27*co - 32*si, f.y + 27*si + 32*co,
             54,64,48,64,angle,0x20000);
        quad(s.flagArt[f.owner ? f.owner : 3], f.x + 26*co - 99*si/2, f.y + 26*si + 99*co/2,
             34,19,32,16,angle,0x1fb00);
    }
    for (int i = 0; i < s.sky.count; ++i) {
        auto &a = s.sky.enemies[i];
        if (a.phase < SkyEnemy::Follow || a.phase >= SkyEnemy::Return) continue;
        const bool moon = (a.param & 0x10000) != 0;
        if (!moon)
            quad(s.sky.body[1], a.x, a.y, 64, 64, 64, 64,
                 FX_SinIdx((u16)(a.shine * 417)) * 2608 / Unit, 0xeff00);
        quad(s.sky.body[moon ? 2 : 0], a.x, a.y, 64, 64, 64, 64, 0, 0xf0000);
    }
    for (auto &b : s.sky.shots) if (b.radius)
        quad(s.sky.ball[b.ice], b.x, b.y, b.radius*4, b.radius*4, 16, 16,
             b.angle, 0x130000, 16*((b.age/4)%4));
    if (s.rescue.x) draw_rescue();
    if (s.gate.destination) draw_gate();
    draw_chase();
    s.thunder.draw(quad);
    if (s.finalBattle.param) {
        draw_final();
        for (auto &v : s.finalBattle.fire) if (v.life)
            quad(s.finalBattle.flame,v.x,v.y,32,32,32,32,0,0x220000);
    }
    for (auto &shot : s.chase.shots) {
        if (shot.radius) quad(s.chase.ice,shot.x,shot.y,2*shot.radius,2*shot.radius,
                              16,16,shot.angle,0x130000,16*((shot.age/4)%4));
    }
    for (unsigned i = 0; i < s.dragons.count; ++i) {
        const DragonCoin &coin = s.dragons.coins[i];
        if (!(collected.mask & coin.bit))
            quad(s.dragonTexture, coin.x + 11 * Unit, coin.y + 16 * Unit, 22, 32,
                 32, 32, 0, coin.depth, (s.dragons.tick / 8) * 32);
    }
    for (unsigned i = 0; i < s.loopCount; ++i) {
        const auto &loop = s.loops[i];
        quad(s.loop[0], loop.x, loop.y, 128, 160, 128, 128, 0, 0);
        quad(s.loop[1], loop.x, loop.y, 128, 160, 128, 128, 0, 0x300000);
    }
    for (unsigned i = 0; i < s.enemyCount; ++i) {
        const EnemyCart &e = s.enemies[i];
        if (e.phase == EnemyCart::Moving || e.phase == EnemyCart::Defeated)
            draw_cart(e.car, s.enemyTexture[0], s.enemyTexture[1], true);
    }
    for (unsigned i = 0; i < s.count; ++i) {
        const Vehicle &v = s.vehicles[i];
        if (!v.car.valid || (v.used && s.active != i + 1)) continue;
        if (v.armor.blinking && v.armor.blinking % 5 == 0) continue;
        draw_cart(v.car, s.cart[v.used ? 1 : 0], s.cart[3], false);
    }
}

void clear_shot(Projectile *p) { s.shots[p->mPoolIndex] = Throw{}; }

void projectile(Projectile *p) {
    Throw &t = s.shots[p->mPoolIndex];
    if (!BALL_IS_PLAYERS(p->mKind)) return;
    const int slot = BALL_SLOT(p->mKind);
    if (slot < 0 || slot >= players()) return;
    SlotPlayer *player = GetObjectBySlot(slot);
    if (!player || player->mPower != SLOT_PLAYER_STATE_POWER_BLUE_SHELL) return;
    int run = player->mMoveSpeed;
    if (run < 0) run = -run;
    if (run > 16 * Unit) run = 16 * Unit;
    bool high = (gSlotDownBits[slot] & 0x40) != 0;
    t.width = 56 * Unit + 15 * run;
    t.height = (high ? 24 : 16) * Unit;
    t.speed = 10000 + run / 2;
    t.x = p->mPos.x = player->mPos.x + (p->mDirection ? -9 : 9) * Unit;
    t.y = p->mPos.y = player->mPos.y + (high ? 27 : 19) * Unit;
    ++s.thrown[slot];
}

bool checking_throw() { return s.testingHammer; }
bool hammer(Projectile *p) { return s.shots[p->mPoolIndex].width != 0; }
bool fly(Projectile *p) {
    Throw &t = s.shots[p->mPoolIndex];
    if (!t.width) return false;
    int gradient = product(t.height * 4, 2 * t.travel - t.width, t.width);
    if (gradient < 0) gradient = -gradient;
    int dx = t.speed - product(gradient, 1500, t.width);
    if (dx < 10) dx = 10;
    t.travel += dx;
    int height = product(product(t.height * 4, t.travel, t.width), t.width - t.travel, t.width);
    int dir = p->mDirection ? -1 : 1;
    t.angle = (s16)(t.angle - dir * 0x1000);
    p->mVelocity.x = dir * dx;
    p->mVelocity.y = t.y + height - p->mPos.y;
    p->mPos.x = t.x + dir * t.travel;
    p->mPos.y = t.y + height;
    if (height < -512 * Unit || !GetObjectBySlot(BALL_SLOT(p->mKind))) p->RemoveFromPool();
    else {
        s.testingHammer = true;
        const bool hit = p->TryContactForSlot();
        s.testingHammer = false;
        if (hit) {
            ++s.collisions;
            p->RemoveFromPool();
        }
    }
    return true;
}

bool draw_hammer(Projectile *p) {
    if (!hammer(p) || !s.hammer.image) return false;
    quad(s.hammer, p->mPos.x, p->mPos.y, 16, 16, 32, 32, s.shots[p->mPoolIndex].angle, 0x31000);
    return true;
}

int describe(char *out, int space) {
    const Cart *c = s.active ? &s.vehicles[s.active-1].car : 0;
    return snprintf(out, space, "\"newer\":true,\"loops\":%u,\"loop_layers\":%u,\"carts\":%u,\"riders\":%u,\"cart_owner\":%u,\"cart_air\":%d,"
        "\"jumps\":%u,\"last_jump\":%u,\"throws\":[%u,%u,%u,%u],\"hammer_hits\":%u,"
        "\"motion_groups\":%u,\"motion_started\":%u,\"motion_live\":%u,\"motion_stars\":%u,"
        "\"event_flags\":\"%016llx\",\"dragon_mask\":%u,\"dragon_count\":%u,"
        "\"triple_blocks\":%u,\"triple_hits\":%u,\"enemy_carts\":%u,\"enemy_starts\":%u,\"cart_stomps\":%u,\"cart_hits\":%u,"
        "\"chase\":[%d,%d,%d,%d],\"final\":[%d,%d,%d,%d,%d,%d],",
        s.loopCount, unsigned(!!s.loop[0].image) + unsigned(!!s.loop[1].image),
        s.count, s.seats, c ? c->controls.owner : 0, c && c->airborne, s.jumps, s.last, s.thrown[0], s.thrown[1], s.thrown[2], s.thrown[3], s.collisions,
        s.motionBank.count, s.motionBank.started, s.motionBank.live, s.motionBank.stars,
        (unsigned long long) gFlags, collected.mask, s.dragons.count,
        s.tripleStarted, s.tripleHits, s.enemyCount, s.enemyStarts, s.stomps, s.cartHits, int(s.chase.phase), s.chase.timer, s.chase.x / Unit, !!s.chase.model,
        int(s.finalBattle.phase), s.finalBattle.timer, s.finalBattle.x, s.finalBattle.y, s.finalBattle.damage, s.finalBattle.junior);
}
} // namespace newer

extern "C" int hw_newer_campaign(void) { return newer::enabled(); }
