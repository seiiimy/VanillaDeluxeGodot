// The campaign for several players: level start, who "the player" is for a thing, shared lives, the shared camera.
// The original already has two places for players in every part of the level code, used for Mario vs. Luigi. What is
// missing is here. See docs/COOP.md.
#include "coop.h"
#include "newer.h"
#include "newer_camera.h"
#include "visit.h"
#include "platform.h"
#include "types.h"
#include "autoload_2/approach_target_values.h"
#include "autoload_2/object_lists.h"
#include "autoload_2/process_kinds.h"
#include "autoload_3/course_and_remembered_game_state.h"
#include "main/display_and_geometry_init.h"
#include "main/halt_screen_text_dump.h"
#include "main/save_blocks.h"
#include "main/set_next_and_loaded_object_id.h"
#include "main/slot_players.h"
#include "main/wireless_connection_stages.h"
#include "ov000/camera_process.h"
#include "ov000/course_scene.h"
#include "ov000/reactive_object.h"
#include "ov000/tile_contact_find.h"
#include "ov000/tile_map_view_ov000.h"
#include "ov010/slot_player.h"
#include "ov010/slot_zoom.h"
#include "autoload_3/course_tables_rect_entries.h"
#include "main/rect_records.h"
#include "main/smoothed_value.h"

enum {
    PLAYER = 0x15,          // kind of the player object
    SCROLL_EDGE_MARKER = 0x115,
    SCROLL_ZONE_MARKER = 0x11a,
    PIXEL = 0x1000,
    CAMERA_STEP = 0x6000,   // the shared camera moves at most this much faster than the players
    CAMERA_FAR = 384 * PIXEL,
    EDGE = 24 * PIXEL,      // the leader stays this far from the border
    ZOOM_MOST = 0x1666,     // the picture goes back 1.4 times at most, for players who are far apart
    ZOOM_WIDE = 320 * PIXEL, ZOOM_HIGH = 192 * PIXEL,  // what is seen without it: nearly all of a wide picture
    ZOOM_BESIDE = 112 * PIXEL, ZOOM_ABOVE = 88 * PIXEL, // so much stays around them
    ZOOM_HOLD = 45,         // steps until it comes nearer again
    HOLD = 36 * PIXEL,      // the players stay within this distance beside the DS picture: just inside a wide one
    HOLD_GIVE = 16 * PIXEL, // farther out nobody is pulled back, he comes in his bubble (coop_after_player)
    ABOVE_MOST = 120,       // dots of free sky over a room that count
};

extern "C" {
extern CoopPad coop_pads[COOP_MAX_PLAYERS];
CoopRules coop_rules;
int coop_menu_player;
static struct {
    s32 x, y;
    s32 valid;
    u32 frames;  // steps in this part of the level: fewer than before means a new part
    newer::VerticalFocus vertical;
} sCamera;
static struct { s32 goal, speed, beside, rate, jumped, soft; } sGlide;  // the picture on its way to another middle, see glide
static s32 sHeld[COOP_MAX_PLAYERS], sHeldAt[COOP_MAX_PLAYERS];  // the edge of the picture has held him for so many steps, the last time in this one
static struct { s32 now, at; } sAhead;  // how far the shared picture looks ahead, and in which step
static struct { s32 want, hold, several, speed, fine; } sZoom = {0x1000, 0, 0, 0, 0x100000};  // how far back the shared picture wants to be. several: more than one plays

void coop_player_reset(void);
void coop_campaign_reset(void) {  // a new game
    sCamera = {};
    sZoom = {0x1000, 0, 0, 0, 0x100000};
    sGlide = {};
    sAhead = {};
    for (s32 i = 0; i < COOP_MAX_PLAYERS; i++) sHeld[i] = sHeldAt[i] = 0;
    coop_menu_player = 0;
    coop_player_reset();
}

// Three and four always share one picture: the level keeps two views at most.
int coop_campaign(void) { return coop_mode == COOP_CAMPAIGN && coop_players > 1; }

// In menus and on the map the first player's buttons are those of everyone, if the rules say so.
u32 coop_buttons(u32 player) {
    if (player >= (u32) coop_players) return 0;
    u32 bits = coop_pads[player].buttons;
    if (player == 0 && gCurrentKind != 3 && coop_rules.map_player_one == 0)
        for (s32 i = 1; i < coop_players; i++) if (visit_leads(i)) bits |= coop_pads[i].buttons;
    if (visit_guest(player)) bits &= ~0xc;  // a visitor opens no menu of the host
    return bits;
}

int coop_touch(u32 player, void *record) {
    if (player >= (u32) coop_players) return 0;
    SharedRecord *r = (SharedRecord *) record;
    const CoopPad *p = &coop_pads[player];
    if (player == 0 && gCurrentKind != 3 && coop_rules.map_player_one == 0)  // the map and its menus: as with the buttons
        for (s32 i = 1; i < coop_players && p->touch_x < 0; i++) if (visit_leads(i)) p = &coop_pads[i];
    r->mTouchDown = p->touch_x >= 0;
    r->mTouchX = p->touch_x >= 0 ? p->touch_x : 0;
    r->mTouchY = p->touch_x >= 0 ? p->touch_y : 0;
    return 1;
}

// ---------------------------------------------------------------- who is who
// The original knows Mario and Luigi. Players 3 and 4 are the Toads: the body of a brother with other shapes on it (coop_toad.cpp), chosen when
// he is drawn. So a Toad can be anybody at any moment, and a brother from the next level on, when the bodies are made.
u8 coop_who[COOP_MAX_PLAYERS], coop_who_asked[COOP_MAX_PLAYERS];
void coop_who_reset(void) { for (s32 i = 0; i < COOP_MAX_PLAYERS; i++) coop_who[i] = 0, coop_who_asked[i] = 0; }
static s32 in_line(s32 at) { return at < 2 ? (at ^ gCharacterIndex) & 1 : at; }     // the figures in their usual order
int coop_usual_figure(int slot) { return in_line(slot & 3); }
int coop_figure(int slot) {
    if ((u32) slot >= COOP_MAX_PLAYERS) return 0;
    return coop_campaign() && coop_who[slot] != 0 ? coop_who[slot] - 1 : in_line(slot);
}
int coop_look(int slot) { const s32 f = coop_figure(slot); return f < 2 ? 0 : f - 1; }
int coop_wanted_body(int slot) {
    const s32 f = coop_figure(slot);
    return f < 2 ? f : (slot ^ gCharacterIndex) & 1;   // a Toad keeps the body of his place: as always the yellow one that of the first brother
}
extern "C" int gfx2d_faces[2];
void coop_faces(void) {
    gfx2d_faces[0] = gfx2d_faces[1] = 0;
    if (gLinkSessionKind != 0) return;
    if (!coop_campaign()) {
        gfx2d_faces[gCharacterIndex & 1] = solo_look;
        return;
    }
    // The panel is the one of the player it is shown for. The faces on the road of the course are those of the first two
    for (s32 i = coop_players - 1; i >= 0; i--) if (visit_here(i) && (i < 2 || i == coop_own)) gfx2d_faces[coop_body(i)] = coop_look(i);
    gfx2d_faces[coop_body(coop_own)] = coop_look(coop_own);
}
int coop_body(int slot) { return (u32) slot < COOP_MAX_PLAYERS ? GetSlotCharacter(slot) & 1 : 0; }
void coop_who_wish(int slot, int further, uint32_t here) {
    if ((u32) slot >= COOP_MAX_PLAYERS) return;
    coop_who_asked[slot] = further & 3;
    const auto free = [&](s32 figure) {
        for (s32 i = 0; i < COOP_MAX_PLAYERS; i++)
            if (i != slot && (here >> i & 1) != 0 && coop_figure(i) == figure) return FALSE;
        return TRUE;
    };
    s32 figure = in_line((slot + further) & 3);
    if (!free(figure)) figure = in_line(slot);
    for (s32 k = 0; k < COOP_MAX_PLAYERS && !free(figure); k++) figure = in_line(k);
    // Nothing asked for and nothing in the way: nothing is noted, and everything is as it was before there were wishes
    coop_who[slot] = figure == in_line(slot) && coop_who[slot] == 0 ? 0 : figure + 1;
}

void coop_level_start(u8 *mask, u8 *first, u8 *second) {
    coop_music_reset();
    coop_trip_reset();
    if (!coop_campaign()) return;
    *mask = (1 << coop_players) - 1;
    *second = *first ^ 1;
    sCamera.valid = FALSE;
    coop_menu_player = 0;
}

// Camera limits set by a boss or a marker count for everyone in its part of the level.
int coop_limit_slots(int slot) {
    s32 mask = 1 << slot;
    if (!coop_campaign()) return mask;
    SlotPlayer *own = GetObjectBySlot(slot);
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p != NULL && own != NULL && (coop_rules.camera == COOP_CAMERA_SHARED || p->mContainingRectId == own->mContainingRectId))
            mask |= 1 << i;
    }
    return mask;
}

int coop_rules_slots(void) { return coop_campaign() ? 1 : GetSlotCount(); }
int coop_purse(int slot) { return coop_campaign() && !visit_guest(slot) && !coop_rules.separate_lives && (u32) slot < COOP_MAX_PLAYERS ? 0 : slot; }

// ---------------------------------------------------------------- who is in the game
static BOOL plays(SlotPlayer *p) { return coop_player_plays(p); }

static BOOL in_zone(SlotPlayer *p, int zone) {
    s32 r[4];
    if (FindZoneRectById(zone, r) == NULL) return FALSE;
    return r[0] <= p->mPos.x && p->mPos.x <= r[0] + r[2] && r[1] >= p->mPos.y && p->mPos.y >= r[1] - r[3];
}
extern s32 wide_cull_left, wide_cull_right;
int coop_own_cameras(void) { return coop_campaign() && coop_rules.camera == COOP_CAMERA_OWN; }
// Some enemies note something about themselves only when they are drawn: the Blockhopper where its head is. With a camera each
// that must be the same on both consoles. What stands outside the own picture is cut off there.
int coop_draws_for_both(void) {
    return coop_own_cameras() && gLoopProcNumber == 5 && wide_cull_left == 0 && wide_cull_right == 0;
}
int coop_panel(int slot) { return slot == (coop_campaign() ? 0 : gCurrentSlot); }
int coop_view_of(int slot) { return coop_campaign() && coop_rules.camera == COOP_CAMERA_SHARED ? 0 : slot; }
int coop_together(void) { return coop_campaign() || visit_on; }
int coop_slots(void) { return coop_campaign() && coop_players > 2 ? coop_players : 2; }
int coop_nobody(void) { return coop_slots() > 3 ? 7 : 3; }

void *coop_zone_player(int which, int zone) {
    if (!coop_campaign() || coop_players <= 2) return GetObjectBySlot(which);
    SlotPlayer *first = NULL, *second = NULL;  // farthest to the right, where the levels lead, and farthest to the left
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p == NULL || !in_zone(p, zone)) continue;
        if (first == NULL || p->mPos.x > first->mPos.x) first = p;
        if (second == NULL || p->mPos.x < second->mPos.x) second = p;
    }
    if (first == NULL) return GetObjectBySlot(which);
    return which == 0 ? first : second != first ? second : GetObjectBySlot(first->mOwnerSlot == 0 ? 1 : 0);
}

int coop_in_rect(int rect) {
    for (s32 i = 0; i < GetSlotCount(); i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p != NULL && p->mContainingRectId == rect) return 1;
    }
    return 0;
}

int coop_others_play(int slot) {
    if (!coop_campaign() || gCurrentKind != 3) return 0;
    const BOOL last = visit_on && visit_leads(slot) && GetSlotLivesRemaining(slot) <= 1;  // the last life of the host: his game is over, with or without guests
    for (s32 i = 0; i < coop_players; i++)
        if (i != slot && !visit_rival(i) && !(last && visit_guest(i)) && plays(GetObjectBySlot(i))) return 1;
    return 0;
}

// The nearest player who plays, or the nearest of all when nobody does.
static s32 nearest(const Vector *pos, BOOL noRival = FALSE) {
    s32 best = 0;
    s64 distance = 0;
    BOOL bestPlays = FALSE, any = FALSE;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p == NULL || (noRival && !visit_joins(i))) continue;
        s64 dx = (p->mPos.x - pos->x) >> 12, dy = (p->mPos.y - pos->y) >> 12, d = dx * dx + dy * dy;
        BOOL in = plays(p);
        if (any && (in < bestPlays || (in == bestPlays && d >= distance))) continue;
        any = TRUE, bestPlays = in, distance = d, best = i;
    }
    return best;
}

// ---------------------------------------------------------------- water with a camera each
// The game knows one height of the water per player. With one picture for all it is the one of the first player. With a camera each they can be in different
// rooms: then each room has its own. Up to 1.0.98 there was one for all: a player in a dry room swam in the water of the other one's room, and when the
// first one left, the water was gone from the picture of the other, who still swam in it (2-3, report of 30 Dec).
static s32 sWaterTurn;  // the player whose turn it is, or the one whom the thing belongs to that has its turn: the same one on every console
int coop_water_now(void) { return coop_own_cameras() ? sWaterTurn : gCurrentSlot; }
int coop_water_slot(int rect) {
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p != NULL && p->mContainingRectId == rect) return i;
    }
    return 0;
}
void coop_water_spread(int rect, int liquid) {  // everybody in this room has the height of the first one there
    if (!coop_own_cameras()) return;
    const s32 from = coop_water_slot(rect);
    if (liquid >= 0) gSurfaceInitValueBySlot[from] = (u8) liquid;
    for (s32 i = from + 1; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p == NULL || p->mContainingRectId != rect) continue;
        gSurfaceInitValueBySlot[i] = gSurfaceInitValueBySlot[from];
        gSurfaceHeights[i] = gSurfaceHeights[from];
        gPrevSurfaceHeights[i] = gPrevSurfaceHeights[from];
    }
}
void coop_water_enter(int slot, int sea) {  // he comes into a room, and nothing is known about its water yet: under the sea it is everywhere, else somebody who is there knows it
    if (!coop_own_cameras()) return;
    const SlotPlayer *own = GetObjectBySlot(slot);
    if (sea) gSurfaceHeights[slot] = gPrevSurfaceHeights[slot] = 0;
    if (sea || own == NULL) return;
    BOOL here = FALSE;  // without this the height of the level before was handed to and fro when a new one began
    for (s32 kind = PROCESS_KIND_WATER_SURFACE; kind <= PROCESS_KIND_POISON_SURFACE; kind++)
        for (Process *w = FindNextObjectOfKind(kind, NULL); w != NULL; w = FindNextObjectOfKind(kind, w)) here |= ((ReactiveObject *) w)->mContainingRectId == own->mContainingRectId;
    if (!here) return;
    for (s32 i = 0; i < coop_players; i++) {
        const SlotPlayer *p = GetObjectBySlot(i);
        if (i == slot || p == NULL || p->mContainingRectId != own->mContainingRectId) continue;
        gSurfaceInitValueBySlot[slot] = gSurfaceInitValueBySlot[i];
        gSurfaceHeights[slot] = gSurfaceHeights[i];
        gPrevSurfaceHeights[slot] = gPrevSurfaceHeights[i];
        return;
    }
}
void coop_sea(int rect) {  // a room under the sea
    for (s32 i = 0; i < coop_players; i++) {
        const SlotPlayer *p = GetObjectBySlot(i);
        if (!coop_own_cameras()) { if (i == 0) gSurfaceHeights[0] = gPrevSurfaceHeights[0] = 0; }  // the height of player 1 counts for all
        else if (p != NULL && p->mContainingRectId == rect) gSurfaceHeights[i] = gPrevSurfaceHeights[i] = 0;
    }
}

static void focus(Process *p);
// Things written for one player ask for the current player. In the campaign that is the nearest one, on every core.
// Players, banners and panels keep the player whose view is shown.
void coop_focus(void *process) {
    if (gCurrentKind != 3) return;
    focus((Process *) process);
    sWaterTurn = ((Process *) process)->mKindNumber == PLAYER ? ((SlotPlayer *) process)->mOwnerSlot : gCurrentSlot;
}
static void focus(Process *p) {
    if (p->mKindNumber >= PROCESS_KIND_WATER_SURFACE && p->mKindNumber <= PROCESS_KIND_POISON_SURFACE) {
        gCurrentSlot = 0;  // water, lava and poison note their height for one player: it is the same one for all
        if (coop_own_cameras()) gCurrentSlot = gLoopProcNumber == 5 ? coop_own : coop_water_slot(((ReactiveObject *) p)->mContainingRectId);  // or for all in the same room
        return;
    }
    if (visit_on && (p->mKindNumber == PROCESS_KIND_CHECKPOINT_FLAG_OFFSET_X || p->mKindNumber == PROCESS_KIND_CHECKPOINT_FLAG_OFFSET_X + 1)) {
        gCurrentSlot = nearest(&((WorldObject *) p)->mPos, TRUE);  // the flag in the middle of the level is for everybody but a rival
        return;
    }
    if (p->mKindNumber == PLAYER && !coop_own_cameras())
        for (s32 i = 1; i < PLAYER_SLOTS; i++) {
            gSurfaceInitValueBySlot[i] = gSurfaceInitValueBySlot[0];
            gSurfaceHeights[i] = gSurfaceHeights[0];
            gPrevSurfaceHeights[i] = gPrevSurfaceHeights[0];
        }
    if (gLoopProcNumber == 5 || p->mCategory != 2 || p->mKindNumber == PLAYER || p->mKindNumber == PROCESS_KIND_ROUND_BANNER)
        gCurrentSlot = coop_own;
    else if (coop_rules.camera == COOP_CAMERA_SHARED && (p->mKindNumber == SCROLL_EDGE_MARKER || p->mKindNumber == SCROLL_ZONE_MARKER))
        gCurrentSlot = 0;
    else gCurrentSlot = nearest(&((WorldObject *) p)->mPos);
}

void coop_unfocus(void) {
    if (gCurrentKind == 3) gCurrentSlot = coop_own;
}

// ---------------------------------------------------------------- the shared camera
// Follows one player exactly. With several it looks at the middle between them; when they are too far apart, the one
// who moves away stays in the picture and the others are held at the border (coop_player.cpp).
static s32 clamp(s32 v, s32 low, s32 high) { return v < low ? low : v > high ? high : v; }

// Dots of open sky over a room: there is no other room there, and the uppermost tiles of this one are empty, so nothing is cut off.
static s32 sky_above(u32 room) {
    const RectRecord *own = FindRectById(room, NULL);
    if (own == NULL) return 0;
    const auto answer = gTileMapView->mTileFlags;  // the game remembers the last tile it was asked for
    const s32 left = own->mLeft > (gViewLeft[0] >> 12) - 64 ? own->mLeft : (gViewLeft[0] >> 12) - 64;
    s32 free = own->mTop;
    for (s32 x = left + 8; x < own->mLeft + own->mWidth && x < ((gViewLeft[0] + gViewWidth[0]) >> 12) + 64 && free > 0; x += 16)
        if (GetTileValueAtFixedPos(x << 12, -(own->mTop + 8) << 12) != 0) free = 0;
    gTileMapView->mTileFlags = answer;
    for (u32 i = 0; i < gTableRecordCounts[7] && free > 0; i++) {
        const RectRecord *r = &gCourseTables[7].mRectRecords[i];
        const s32 end = r->mTop + r->mHeight;
        if (r == own || r->mLeft >= own->mLeft + own->mWidth || r->mLeft + r->mWidth <= own->mLeft || end > own->mTop) continue;
        if (own->mTop - end < free) free = own->mTop - end;
    }
    return free < 8 ? 0 : free > ABOVE_MOST ? ABOVE_MOST : free;
}

// How far back the picture may go here
static s32 zoom_most(const SlotPlayer *one) {
    if (coop_rules.no_zoom || coop_rules.alone || (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP) != 0) return 0x1000;
    s32 room_x = GetRectWidth(one->mContainingRectId), room_y = GetRectHeight(one->mContainingRectId);
    // To the sides as far as the camera may go now. Upwards to the top of the room and into the open sky over it: the game holds the picture down
    // only while it is as high as the screen, and a higher one stands on the lower limit
    const s32 free_x = (gSlotRightBounds[0] - gSlotLeftBounds[0]) >> 12, free_y = (gTileMapView->mBottomBound[0] + gSlotRectTopBottomNegatedFixed[0][0]) >> 12;
    if (free_x < room_x) room_x = free_x;
    if (free_y < room_y) room_y = free_y;
    if (room_y < 192 * ZOOM_MOST / 0x1000 + 8) room_y += sky_above(one->mContainingRectId);
    s32 most = ZOOM_MOST;
    if ((room_x - 8) * 0x1000 / 256 < most) most = (room_x - 8) * 0x1000 / 256;
    if ((room_y - 8) * 0x1000 / 192 < most) most = (room_y - 8) * 0x1000 / 192;
    return most < 0x1080 ? 0x1000 : most;
}

// As in the newer games: players who go away from each other are both seen, the picture goes back as far as the room allows. The game has
// this zoom for its own scenes, the level around the picture is there then.
static void zoom_for(s32 apart_x, s32 apart_y, const SlotPlayer *one) {
    s32 want = (s32) ((s64) (apart_x + ZOOM_BESIDE) * 0x1000 / ZOOM_WIDE);
    const s32 high = (s32) ((s64) (apart_y + ZOOM_ABOVE) * 0x1000 / ZOOM_HIGH);
    if (high > want) want = high;
    const s32 most = zoom_most(one);
    // To the fraction: rounded to 1/128 the size changed in every second step only, by two dots, and the picture trembled while it went back or came nearer
    want = clamp(want, 0x1000, most);
    // It starts and ends gently: a sixth of the way in every step, and hardly more than in the step before. fine: 1/256 of the game's unit
    enum { MORE = 0x140 };
    s32 speed = 0;
    const s32 left = want * 0x100 - sZoom.fine;
    if (want >= sZoom.want) speed = left / 6 > 0x40 * 0x100 ? 0x40 * 0x100 : left / 6, sZoom.hold = ZOOM_HOLD;
    else if (sZoom.hold > 0 && sZoom.want <= most) speed = sZoom.speed * 3 / 4, sZoom.hold--;
    else speed = left / 6 < -0x10 * 0x100 ? -0x10 * 0x100 : left / 6;
    sZoom.speed = clamp(speed, (sZoom.speed < 0 ? sZoom.speed : 0) - MORE, (sZoom.speed > 0 ? sZoom.speed : 0) + MORE);
    sZoom.fine = clamp(sZoom.fine + sZoom.speed, 0x100000, sZoom.want > most ? sZoom.fine : most * 0x100);
    sZoom.want = sZoom.fine >> 8;
}

int coop_zoom(int slot) { return coop_campaign() && coop_rules.camera == COOP_CAMERA_SHARED && slot == 0 ? sZoom.want : 0x1000; }

// Where the picture of all stands while it is farther back. The game counts its middle, half its width, the look ahead and the border of a room in
// whole dots, each for itself: for a scene of a second nobody sees it, but here the picture went to and fro by a dot in every step (report of 29 Dec).
// The same with the fractions, never more than two dots from the game's own result.
int coop_view_nudge[2];

// Not the game's own zooms: a level opens out of half its size, and alone an open game is the original to the dot
static BOOL is_exact(int slot) {
    return slot == 0 && gZoom[slot] > 0x1000 && sZoom.several && coop_campaign() && coop_rules.camera == COOP_CAMERA_SHARED && !coop_rules.alone && gViewScrollMode == 0 &&
           (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP) == 0;
}

// Up and down the game works with the middle of the step before, in whole dots. Farther back that left the picture beside its place: a little in
// every step, and by 29 dots when it had to go far at once. Here the middle belongs to the step it is used in.
int coop_height_exact(int slot) { return is_exact(slot) && (gCourseGateFlags & COURSE_START_BANNER_ACTIVE) == 0; }

// The look ahead goes on and off at the border of a room, step by step: the picture of all follows it softly, too
int coop_looks_ahead(int slot, s32 ahead) {
    if (!is_exact(slot)) return ahead;
    if (sAhead.at != gElapsedFrames) sAhead.now = sAhead.at == gElapsedFrames - 1 ? sAhead.now + (ahead - sAhead.now) / 4 : ahead, sAhead.at = gElapsedFrames;
    return sAhead.now;
}

void coop_view_exact(int slot, int *left, int *top) {
    coop_view_nudge[0] = coop_view_nudge[1] = 0;
    const s32 zoom = gZoom[slot];
    if (!is_exact(slot)) return;
    const s32 wide = (s32) (((s64) zoom * 0x100000) >> 12), high = (s32) (((s64) zoom * 0xc0000) >> 12);
    const s32 ahead = sAhead.at == gElapsedFrames ? sAhead.now : clamp(gTileMapView->mKeyScrollOffset[slot] + gTileMapView->mHorizontalLead[slot] + gTileMapView->mZoneOffset[slot], -0x80000, 0x80000);
    const s32 first = gLeftBoundOverrides[slot] != 0 ? gLeftBoundOverrides[slot] : gSlotLeftBounds[slot], last = gSlotRightBounds[slot] - wide;
    const s32 floor_at = (gBottomBoundOverrides[slot] != 0 ? gBottomBoundOverrides[slot] : gTileMapView->mBottomBound[slot]) - high, roof = gSlotTopBounds[slot];
    s32 x = gSlotViewCenterPos[slot].x + gHorizontalScrollOffset + (s32) (((s64) ahead * zoom) >> 12) - wide / 2;
    if (last >= first) x = clamp(x, first, last);
    s32 y = gVerticalScrolls[slot].mMainScroll + 0x60000 - high / 2;
    if (floor_at >= roof) y = clamp(y, roof, floor_at);
    enum { NEAR = 2 * PIXEL };
    coop_view_nudge[0] = clamp(x, *left - NEAR, *left + NEAR) - *left, coop_view_nudge[1] = clamp(y, *top - NEAR, *top + NEAR) - *top;
    *left += coop_view_nudge[0], *top += coop_view_nudge[1];
}

// The edges of the picture of all hold the players together, as in the newer games: nobody runs out of it and leaves the others behind. The host of an
// open game is not held by his visitors, they are fetched (coop_after_player).
int coop_edges(int slot, s32 x, s32 *edges) {
    if (!coop_campaign() || coop_rules.camera != COOP_CAMERA_SHARED || coop_rules.alone || !sZoom.several || gCurrentKind != 3 || slot < 0 || slot >= coop_players) return 0;
    if (gViewScrollMode != 0 || gPathScrollNextPointIndex[slot] != 0 || (gCourseTables[0].mRecord->mBits & COURSE_TABLE_FLAG_WRAP) != 0 || (gCourseEndFlags & COURSE_END_SLOT_BITS) != 0) return 0;
    edges[0] = gViewLeft[0] - HOLD, edges[1] = gViewLeft[0] + gViewWidth[0] + HOLD;
    const s32 out = x < edges[0] ? edges[0] - x : x - edges[1];
    if (out <= 0 || out > HOLD_GIVE || !visit_joins(slot) || !plays(GetObjectBySlot(slot))) return 0;
    for (s32 i = 0; i < coop_players; i++) {
        const SlotPlayer *q = GetObjectBySlot(i);
        if (i == slot || !visit_joins(i) || (visit_leads(slot) && !visit_leads(i)) || !plays(GetObjectBySlot(i)) || (x < edges[0] ? q->mPos.x <= x : q->mPos.x >= x)) continue;
        if (sHeldAt[slot] != gElapsedFrames) sHeld[slot] = sHeldAt[slot] == gElapsedFrames - 1 ? sHeld[slot] + 1 : 1, sHeldAt[slot] = gElapsedFrames;
        return 1;
    }
    return 0;
}

int coop_holds(int slot) { return sHeldAt[slot] == gElapsedFrames ? sHeld[slot] : 0; }

// The picture follows softly, a third of the way in every step: whoever bumps into something, is pushed or dragged along jerks, and the picture does not.
// The middle jumps when somebody comes, goes or is fetched. The picture goes on as it went, and then over there: gently at first, fast in between, gently at the end.
static s32 glide(s32 goal) {
    auto &g = sGlide;
    const s32 speed = goal - g.goal, jump = speed - g.speed;
    g.jumped = g.jumped == 0 && (jump > 2 * PIXEL || jump < -2 * PIXEL);
    if (g.jumped) g.beside -= jump;   // for this step it goes on as before
    else g.speed = speed;
    g.goal = goal;
    const s32 left = g.beside < 0 ? -g.beside : g.beside;
    g.rate = left == 0 ? 0 : g.rate + 0x600;
    if (g.rate > left / 6 + 0x100) g.rate = left / 6 + 0x100;
    if (g.rate > 5 * PIXEL) g.rate = 5 * PIXEL;
    g.beside = left <= g.rate ? 0 : g.beside < 0 ? g.beside + g.rate : g.beside - g.rate;
    return g.soft += (goal + g.beside - g.soft) / 3;
}

// In the castles where a wrong way leads back, the game moves its one player and the picture. With one picture for all, all of them belong to it: only
// one of them went back, and the others stood outside.
void coop_go_back(int by) {
    const s32 left = gViewLeft[0] - 64 * PIXEL, right = gViewLeft[0] + gViewWidth[0] + 64 * PIXEL;
    for (s32 i = 0; i < coop_players; i++) {
        SlotPlayer *p = GetObjectBySlot(i);
        if (p != NULL && p->mPos.x > left && p->mPos.x < right) p->mPos.x -= by;
    }
    sCamera.x -= by, sGlide.goal -= by, sGlide.soft -= by;
    gViewLeft[0] -= by;
    coop_views_shared();
}

void coop_view_center(int slot) {
    if (slot == 0 && coop_campaign()) coop_trip_step();
    // Seats use one rail target. A returning player or a change in the
    // number of occupied seats should not jerk the view away from the track.
    if (newer::enabled() && newer::cart_view(gSlotViewCenterPos[slot].x, gSlotViewCenterPos[slot].y,
                                           gViewWidth[0], gViewHeight[0])) {
        if (slot == 0) {
            sCamera.valid = TRUE;
            sCamera.frames = gCourseFrames;
            sCamera.vertical = {};
            sCamera.x = gSlotViewCenterPos[0].x;
            sCamera.y = gSlotViewCenterPos[0].y;
        }
        return;
    }
    if (!coop_campaign()) return;
    if (coop_rules.camera != COOP_CAMERA_SHARED) {
        coop_watch(slot);
        return;
    }
    if (slot == 0) {
        SlotPlayer *in[COOP_MAX_PLAYERS];
        s32 n = 0;
        for (s32 i = 0; i < coop_players; i++)
            if (plays(GetObjectBySlot(i)) && visit_leads(i)) in[n++] = GetObjectBySlot(i);
        if (n > 0 && visit_on) {   // visitors belong to it, too, as long as all of them fit in
            const s32 most = zoom_most(in[0]), reach_x = most * 256 + 2 * HOLD + 8 * PIXEL, reach_y = most * 192;
            s32 left = in[0]->mPos.x, right = left, low = in[0]->mPos.y, high = low;
            const auto takes = [&](const SlotPlayer *p, BOOL always) {
                const s32 l = p->mPos.x < left ? p->mPos.x : left, r = p->mPos.x > right ? p->mPos.x : right, d = p->mPos.y < low ? p->mPos.y : low, u = p->mPos.y > high ? p->mPos.y : high;
                if (!always && (r - l > reach_x || u - d > reach_y)) return FALSE;
                left = l, right = r, low = d, high = u;
                return TRUE;
            };
            for (s32 i = 1; i < n; i++) takes(in[i], TRUE);
            for (s32 i = 0; i < coop_players; i++) if (visit_guest(i) && !visit_rival(i) && plays(GetObjectBySlot(i)) && takes(GetObjectBySlot(i), FALSE)) in[n++] = GetObjectBySlot(i);
        }
        for (s32 i = 0; i < coop_players && n == 0; i++)  // the picture belongs to the host. While he is away it goes with a friend
            if (plays(GetObjectBySlot(i)) && !visit_rival(i)) in[n++] = GetObjectBySlot(i);
        if (!sCamera.valid || (u32) gCourseFrames < sCamera.frames || n < 2 || (gCourseEndFlags & COURSE_END_SLOT_BITS))
            sCamera.vertical = {};
        if (n == 0) {
            if (!sCamera.valid) return;  // the level starts
        } else {
            sZoom.several = n > 1 || (sZoom.several && gZoom[0] > 0x1000);  // also when one drops out, until the picture is near again
            const s32 winner = (gCourseEndFlags & COURSE_END_SLOT_BITS) != 0 ? gSharedSlotIndex : -1;  // took the flag: the picture goes on with him
            if (winner >= 0 && winner < coop_players && n > 1 && plays(GetObjectBySlot(winner))) in[0] = GetObjectBySlot(winner), n = 1;
            // The view scrolls as seat zero. A dash-panel rider in another
            // seat can exceed the 4px bound step while seat zero is returning.
            if (newer::layout119()) {
                for (s32 i = 0; i < n; ++i) {
                    const s32 vx = in[i]->mVelocity.x;
                    if (vx > 4 * PIXEL && vx > gSlotViewVelocity[0].x) gSlotViewVelocity[0].x = vx;
                }
            }
            Vector goal = gSlotViewCenterPos[in[0]->mOwnerSlot];
            if (in[0]->mOwnerSlot != 0) goal = in[0]->mPos;
            if (n > 1) {
                SlotPlayer *a = in[0], *b = in[0], *low = in[0], *high = in[0];  // farthest left, right, down, up
                for (s32 i = 1; i < n; i++) {
                    if (in[i]->mPos.x < a->mPos.x) a = in[i];
                    if (in[i]->mPos.x > b->mPos.x || (b == a && in[i]->mPos.x == b->mPos.x)) b = in[i];
                    if (in[i]->mPos.y < low->mPos.y) low = in[i];
                    if (in[i]->mPos.y > high->mPos.y || (high == low && in[i]->mPos.y == high->mPos.y)) high = in[i];
                }
                s32 half = gViewWidth[0] / 2 - EDGE;
                goal.x = a->mPos.x / 2 + b->mPos.x / 2;
                if (coop_rules.alone && b->mPos.x - a->mPos.x > 2 * half) {
                    // Away from the other wins; both or none: to the right, where the levels lead.
                    BOOL left = a->mVelocity.x < 0 && b->mVelocity.x <= 0;
                    goal.x = left ? a->mPos.x + half : b->mPos.x - half;
                }
                goal.y = low->mPos.y / 2 + high->mPos.y / 2;
                const s32 spread = high->mPos.y - low->mPos.y;
                if (spread > gViewHeight[0] && newer::enabled() && winner < 0) {
                    newer::CameraRider riders[COOP_MAX_PLAYERS];
                    for (s32 i = 0; i < n; ++i) {
                        const SlotPlayer *p = in[i];
                        riders[i] = {p->mOwnerSlot, p->mPos.x, p->mPos.y,
                                     p->mCurrentFunc == &SlotPlayer::AdvanceShootFlight ||
                                     p->mActionFunc == &SlotPlayer::AdvanceShootFlightAction};
                    }
                    goal.y = sCamera.vertical.target(riders, n, goal.x, goal.y, gViewWidth[0], gViewHeight[0], spread);
                } else sCamera.vertical = {};
                zoom_for(b->mPos.x - a->mPos.x, high->mPos.y - low->mPos.y, in[0]);
            } else {
                zoom_for(0, 0, in[0]);
            }
            // Another part of the level, or a pipe to a place far away: there at once. Nothing wakes up before the camera sees it.
            s32 far_x = goal.x - sCamera.x, far_y = goal.y - sCamera.y;
            if ((u32) gCourseFrames < sCamera.frames || far_x > CAMERA_FAR || far_x < -CAMERA_FAR || far_y > CAMERA_FAR || far_y < -CAMERA_FAR) sCamera.valid = FALSE;
            sCamera.frames = gCourseFrames;
            if (!sCamera.valid) {
                sCamera.x = goal.x, sCamera.y = goal.y, sCamera.valid = TRUE, sGlide = {goal.x, 0, 0, 0, 0, goal.x};
            } else {
                // No jump when a player joins or leaves. While the goal is near the camera is exactly on it.
                sCamera.x = sZoom.several && !coop_rules.alone ? glide(goal.x) : clamp(goal.x, sCamera.x - CAMERA_STEP, sCamera.x + CAMERA_STEP);
                if (!sZoom.several || coop_rules.alone) sGlide = {sCamera.x, 0, 0, 0, 0, sCamera.x};
                sCamera.y = clamp(goal.y, sCamera.y - CAMERA_STEP - 0x2000, sCamera.y + CAMERA_STEP + 0x2000);
            }
        }
    }
    gSlotViewCenterPos[slot].x = sCamera.x;
    gSlotViewCenterPos[slot].y = sCamera.y;
}

// A vertical launch suspends the room's lower camera limit. The shared
// view scrolls as seat zero even when a different rider is in flight.
int coop_alternate_follow(int slot) {
    if (gIsAlternateFollowActive[slot]) return 1;
    if (slot || !coop_campaign() || coop_rules.camera != COOP_CAMERA_SHARED || !newer::enabled()) return 0;
    int focus = sCamera.vertical.seatPlusOne - 1;
    return focus > 0 && focus < coop_players && gIsAlternateFollowActive[focus];
}

void coop_views_shared(void) {
    if (!coop_campaign() || coop_rules.camera != COOP_CAMERA_SHARED) return;
    for (s32 i = 1; i < PLAYER_SLOTS; i++) {
        gViewLeft[i] = gViewLeft[0];
        gViewTop[i] = gViewTop[0];
        gViewWidth[i] = gViewWidth[0];
        gViewHeight[i] = gViewHeight[0];
        gZoom[i] = gZoom[0];
        gHorizontalScrolls[i] = gHorizontalScrolls[0];
        gVerticalScrolls[i] = gVerticalScrolls[0];
        gSlotViewVelocity[i] = gSlotViewVelocity[0];  // fish, crows and Lakitu go along with the picture: with the speed of an own one they raced away
    }
}
}
