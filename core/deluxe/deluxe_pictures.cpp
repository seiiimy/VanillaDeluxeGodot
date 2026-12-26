// The pictures of the three new items in the DS picture: in the level, in the box on the lower screen and on the world map.
//
// Nothing here comes from another game. The Ice Flower is the game's own Fire Flower in ice colours, the Propeller Mushroom its Super
// Mushroom in orange with a propeller on top, both made out of the player's ROM while it runs. Propeller and Super Acorn are drawn here.
//
// They need no place in the sprite memory, which is full in some levels: a sprite with the mosaic bit (the game never uses it) takes its
// tiles and colours from here, see gfx2d_own_tiles in core/hw/gfx2d.h. So every way to draw a sprite shows them.
#include "deluxe.h"
#include "ov011/file_table_slot_oam_entries.h"
#include "main/common.h"
#include "main/sub_oam_entries.h"

extern "C" {
extern u8 hw_vram[], hw_pal[];
extern const u8 *gfx2d_own_tiles[2];
extern const u16 *gfx2d_own_colours[2];
}
extern OamSourceEntry *gStoredPowerSourceEntries[6];  // world_map_scene.cpp: the item in the box of the map, by power

enum {
    MAIN_OBJ = 0x400000, SUB_OBJ = 0x600000, OBJ_EXT = 0x890000,  // in hw_vram, see core/platform/sys_vram.cpp
    OWN = 0x3000,                                                 // 256 colours, mosaic
    // main screen, in tiles of 128 bytes
    ICE = 0, ACORN = 2, PROPELLER = 4, PROPELLER_2 = 12, MAP = 20, MAIN_TILES = 44,
    // lower screen, in tiles of 32 bytes: 64 x 64 dots each
    BOX = 128, SUB_TILES = 3 * BOX,
    MAP_COLOURS = 128,          // the first colour of the world map: its pictures can be made anew without touching those of the level
};

static struct Pictures {
    u8 main_tiles[MAIN_TILES * 128];
    u8 sub_tiles[SUB_TILES * 32];
    u16 main_colours[256], sub_colours[256];
    s32 main_used, sub_used, map_used;    // colours
    s32 level;                  // made
    u32 map;                    // made, out of what
} p;

// ---------------------------------------------------------------- drawing
static int red(int c) { return c & 31; }
static int green(int c) { return c >> 5 & 31; }
static int blue(int c) { return c >> 10 & 31; }
static int rgb(int r, int g, int b) { return (r > 31 ? 31 : r) | (g > 31 ? 31 : g) << 5 | (b > 31 ? 31 : b) << 10; }

struct Canvas {      // tiles of 8 x 8 dots, 256 colours, colour 0 is empty
    u8 *tiles;
    u16 *colours;
    s32 *used;
    s32 w, h, first, last;      // colours it may take
    void put(s32 x, s32 y, int c) {
        if (x < 0 || y < 0 || x >= w || y >= h) return;
        s32 i = first;
        while (i <= *used && colours[i] != c) i++;
        if (i > last) return;
        if (i > *used) colours[i] = (u16) c, *used = i;
        tiles[((y >> 3) * (w >> 3) + (x >> 3)) * 64 + (y & 7) * 8 + (x & 7)] = (u8) i;
    }
};

struct Source {      // a picture of the game
    const u8 *tiles;
    const u16 *colours;
    s32 w, h, deep;  // 1: 256 colours, 0: 16
    int at(s32 x, s32 y) const {  // -1 = empty
        if (x < 0 || y < 0 || x >= w || y >= h) return -1;
        const s32 tile = (y >> 3) * (w >> 3) + (x >> 3);
        const int c = deep ? tiles[tile * 64 + (y & 7) * 8 + (x & 7)] : tiles[tile * 32 + (y & 7) * 4 + (x >> 1 & 3)] >> (x & 1) * 4 & 15;
        return c != 0 ? colours[c] & 0x7fff : -1;
    }
    s32 top() const {
        for (s32 y = 0; y < h; y++)
            for (s32 x = 0; x < w; x++)
                if (at(x, y) >= 0) return y;
        return 0;
    }
};

// Red and yellow become blue and cyan. White, eyes and leaves stay what they are.
static int ice(int c) {
    const int r = red(c), g = green(c), b = blue(c);
    return r <= b + 3 || g > r ? c : rgb(g * 7 / 10, (3 * g + r) / 4 + 1, r);
}
// The red cap becomes orange, its white spots cream, and what lies between them something between. The face stays.
static int orange(int c) {
    const int r = red(c), g = green(c), b = blue(c);
    return g > b + 4 || b > g + 4 || r < 8 ? c : rgb(r, g + (r - g) * 3 / 8, b * 18 / 31);
}

static void copy(Canvas &to, const Source &from, s32 down, int (*colour)(int)) {
    for (s32 y = 0; y < to.h; y++)
        for (s32 x = 0; x < to.w; x++)
            if (const int c = from.at(x, y - down); c >= 0) to.put(x, y, colour(c));
}

// Our own colours, by letter: dark, middle and light of each
static int own(char q) {
    switch (q) {
        case 'o': return rgb(25, 10, 0);
        case 'O': return rgb(31, 17, 1);
        case 'P': return rgb(31, 24, 8);
        case 'c': return rgb(25, 20, 9);
        case 'C': return rgb(31, 28, 15);
        case 'r': return rgb(20, 1, 1);
        case 'R': return rgb(30, 5, 2);
        case 'Q': return rgb(31, 14, 9);
        case 'b': return rgb(15, 5, 2);
        case 'B': return rgb(21, 9, 4);
        case 'D': return rgb(26, 14, 7);
        case 'k': return rgb(4, 1, 1);
        case 'y': return rgb(21, 13, 1);
        case 'Y': return rgb(30, 22, 2);
        case 'Z': return rgb(31, 29, 14);
        default: return rgb(12, 4, 1);  // n
    }
}

static void pattern(Canvas &to, const char *const *rows, s32 count, s32 x0, s32 y0) {
    for (s32 y = 0; y < count; y++)
        for (s32 x = 0; rows[y][x] != 0; x++)
            if (rows[y][x] != '.') to.put(x0 + x, y0 + y, own(rows[y][x]));
}

static const char *const kAcorn[16] = {
    "......oOOo......",
    ".......OO.......",
    ".....oOOOOo.....",
    "...oOPPOOOOOo...",
    "..OOPOOOOOOOOo..",
    ".cCCCCCCCCCCCcc.",
    ".CCCCCCCCCCCCCc.",
    "rRQQRRRRRRRRRRRr",
    "rRQRRRRRRRRRRRRr",
    "cCCCCCCCCCCCCCCc",
    ".ccCCCCCCCCCCcc.",
    "..bBDkBBBBkBBb..",
    "..bBDkBBBBkBBb..",
    "..bBBBBBBBBBBb..",
    "...bBBBBBBBBb...",
    ".....bbbbbb.....",
};
static const char *const kPropeller[2][4] = {  // it turns: seen from the side and from the end
    {".......ZY.......", "YYYYYYyZYyYYYYYY", ".yyyyy.YY.yyyyy.", "......ynny......"},
    {".......ZY.......", "....YYyZYyYY....", "....yy.YY.yy....", "......ynny......"},
};

// The large Super Acorn, tall dots high in the middle of a square. Its places count from -1000 to 1000.
static char shaded(const char *dark_middle_light, s32 x, s32 y, s32 left, s32 up, s32 bright) {
    const s32 d = (x + left) * (x + left) / 1000 + (y + up) * (y + up) / 1000;  // how far from the bright spot
    return dark_middle_light[d < bright ? 2 : d < 1050 ? 1 : 0];
}
static void big_acorn(Canvas &to, s32 tall) {
    for (s32 py = 0; py < to.h; py++)
        for (s32 px = 0; px < to.w; px++) {
            const s32 x = (2 * px + 1 - to.w) * 1000 / tall, y = (2 * py + 1 - to.h) * 1000 / tall;
            char q = 0;
            const s32 bx = x * 1000 / 640, by = (y - 190) * 1000 / 800;          // the nut
            if (y > 100 && bx * bx + by * by < 1000000) {
                q = shaded("bBD", bx, by, 300, -150, 60);
                if (by > 880 || bx > 900 || bx < -900) q = 'b';
                const s32 side = x + 20 < 0 ? -x - 20 : x + 20, eye = side - 230, light = side - 250;
                if (eye * eye * 7 + (y - 450) * (y - 450) < 30000) q = 'k';
                if (light * light * 4 + (y - 380) * (y - 380) < 2600) q = 'C';
            }
            const s32 cx = x * 1000 / 980, cy = (y + 170) * 1000 / 620, rim = 290 - x * x / 4000;
            if (cx * cx + cy * cy < 1000000 && y < rim) {                         // the cap, orange, cream, red and cream
                const s32 band = y + x * x / 4600;
                q = shaded(band < -420 ? "oOP" : band < -240 ? "cCC" : band < 80 ? "rRQ" : "cCC", cx, cy, 380, 380, 90);
                if (band >= 80 && y > rim - 70) q = 'c';
            }
            const s32 stem = 100 + (-y - 740) * 110 / 260;
            if (y >= -1000 && y < -740 && x < stem && x > -stem) q = x < 40 ? 'O' : 'o';
            if (q != 0) to.put(px, py, own(q));
        }
}

// A propeller on a mushroom whose cap begins in line top. wide: from the middle to the end of a blade
static void big_propeller(Canvas &to, s32 top, s32 wide) {
    const s32 cx = to.w / 2, high = wide / 5 < 2 ? 2 : wide / 5, neck = wide / 7 < 1 ? 1 : wide / 7, base = top + 1, y0 = base - 2 * high, hub = neck + 1;
    for (s32 y = base - high; y < top + 2; y++)
        for (s32 x = cx - neck; x < cx + neck; x++) to.put(x, y, own('n'));
    for (s32 i = neck; i < wide; i++) {
        const s32 t = (i - neck) * 1000 / (wide - neck);
        s32 thick = t < 800 ? high * (500 + t * (1000 - t) / 250) / 1500 : high * (1000 - t) * 5 / 1800;
        if (thick < 1) thick = 1;
        for (s32 j = -thick; j <= thick; j++) {
            const int c = own(j == -thick && thick > 1 ? 'Z' : j < (thick / 2 < 1 ? 1 : thick / 2) ? 'Y' : 'y');
            to.put(cx + i, y0 + j, c);
            to.put(cx - 1 - i, y0 + j, c);
        }
    }
    for (s32 y = y0 - hub - 1; y < y0 + high + 1; y++)
        for (s32 x = cx - hub; x < cx + hub; x++) {
            const s32 dx = 2 * (x - cx) + 1, dy = y < y0 ? 2 * (y - y0) + 1 : 0;
            if (dx * dx + dy * dy <= 4 * hub * hub + 2) to.put(x, y, own(dx < 0 && y < y0 ? 'Z' : dx < hub ? 'Y' : 'y'));
        }
}

// ---------------------------------------------------------------- making them
static Canvas main_canvas(s32 tile, s32 size) { return Canvas{p.main_tiles + tile * 128, p.main_colours, &p.main_used, size, size, 1, MAP_COLOURS - 1}; }
static Canvas map_canvas(s32 n) { return Canvas{p.main_tiles + (MAP + n * 8) * 128, p.main_colours, &p.map_used, 32, 32, MAP_COLOURS, 255}; }
static Canvas sub_canvas(s32 n) { return Canvas{p.sub_tiles + n * BOX * 32, p.sub_colours, &p.sub_used, 64, 64, 1, 255}; }
static const u16 *colours_at(const u8 *from) { return (const u16 *) (const void *) from; }

// Called in every step of a level: from the second one on they are there. The game never changes the pictures they are made of.
void deluxe_pictures_step(void) {
    if (p.level != 0) return;
    p.level = 1;
    const Source flower = {hw_vram + MAIN_OBJ + gFileTableSlot9Tables7Entry2.mT * 128, colours_at(hw_vram + OBJ_EXT + 1 * 512), 16, 16, 1};
    const Source mushroom = {hw_vram + MAIN_OBJ + gFileTableSlot9Tables7Entry0.mT * 128, colours_at(hw_vram + OBJ_EXT), 32, 32, 1};
    Canvas c = main_canvas(ICE, 16);
    copy(c, flower, 0, ice);
    c = main_canvas(ACORN, 16);
    pattern(c, kAcorn, 16, 0, 0);
    for (s32 i = 0; i < 2; i++) {
        c = main_canvas(i == 0 ? PROPELLER : PROPELLER_2, 32);
        copy(c, mushroom, 0, orange);
        pattern(c, kPropeller[i], 4, 8, mushroom.top() - 4);
    }
    // The box on the lower screen: gBoxContentEntries 1 and 2, 16 colours
    const u16 *rows = colours_at(hw_pal + 0x600);
    const Source big_flower = {hw_vram + SUB_OBJ + 0xc8 * 32, rows + 10 * 16, 64, 64, 0}, big_mushroom = {hw_vram + SUB_OBJ + 0x88 * 32, rows + 9 * 16, 64, 64, 0};
    c = sub_canvas(0);
    copy(c, big_flower, 0, ice);
    c = sub_canvas(1);
    const s32 top = big_mushroom.top();
    copy(c, big_mushroom, 5, orange);
    big_propeller(c, top + 5, 20);
    c = sub_canvas(2);
    big_acorn(c, 48);
}

// A picture of the map, 32 x 32 dots in 16 colours. Its place is not the same on every map: the game writes it into its table.
static Source map_source(const OamSourceEntry *q) {
    return Source{hw_vram + MAIN_OBJ + q->mT * 128, colours_at(hw_pal + 0x200) + q->mAddendField * 16, 32, 32, 0};
}
static u32 add_up(u32 sum, const Source &q) {
    for (s32 i = 0; i < 512; i++) sum = (sum ^ q.tiles[i]) * 0x1000193;
    for (s32 i = 0; i < 16; i++) sum = (sum ^ q.colours[i]) * 0x1000193;
    return sum;
}

// They can be asked for before the pictures of the map are in the memory: made again when what they are made of has changed.
static void make_map(void) {
    const Source mushroom = map_source(gStoredPowerSourceEntries[1]), flower = map_source(gStoredPowerSourceEntries[2]);
    const u32 sum = add_up(add_up(1, mushroom), flower);
    if (p.map == (sum | 1)) return;
    p.map = sum | 1;
    p.map_used = MAP_COLOURS - 1;
    for (s32 i = MAP * 128; i < MAIN_TILES * 128; i++) p.main_tiles[i] = 0;
    Canvas c = map_canvas(0);
    copy(c, flower, 0, ice);
    c = map_canvas(1);
    copy(c, mushroom, 2, orange);
    big_propeller(c, mushroom.top() + 2, 10);
    c = map_canvas(2);
    big_acorn(c, 25);
}

void deluxe_pictures_reset(int on) {
    p = Pictures();
    gfx2d_own_tiles[0] = on ? p.main_tiles : NULL, gfx2d_own_tiles[1] = on ? p.sub_tiles : NULL;
    gfx2d_own_colours[0] = on ? p.main_colours : NULL, gfx2d_own_colours[1] = on ? p.sub_colours : NULL;
}

// ---------------------------------------------------------------- what the game draws instead of the Fire Flower
static OamSourceEntry small_[2] = {{0x41f800f8 | OWN, 0xffff0000 | ICE}, {0x41f800f8 | OWN, 0xffff0000 | ACORN}};
static OamSourceEntry propeller_[2] = {{0x81f000f0 | OWN, 0xffff0000 | PROPELLER}, {0x81f000f0 | OWN, 0xffff0000 | PROPELLER_2}};
static OamSourceEntry box_[3] = {{0xc1e000e0 | OWN, 0xffff0000}, {0xc1e000e0 | OWN, 0xffff0000 | BOX}, {0xc1e000e0 | OWN, 0xffff0000 | 2 * BOX}};
static OamSourceEntry map_[3] = {{0x81f000f0 | OWN, 0xffff0000 | MAP}, {0x81f000f0 | OWN, 0xffff0000 | (MAP + 8)}, {0x81f000f0 | OWN, 0xffff0000 | (MAP + 16)}};

OamSourceEntry *deluxe_item_entries(const void *item, OamSourceEntry *ds) {
    if (!deluxe_on || p.level == 0) return ds;
    switch (deluxe_item(item)) {
        case EXTRA_ICE: return &small_[0];
        case EXTRA_PROPELLER: return &propeller_[deluxe_steps() >> 2 & 1];
        case EXTRA_ACORN: return &small_[1];
        default: return ds;
    }
}

OamSourceEntry *deluxe_box_entries(int slot, OamSourceEntry *ds) {
    const int kind = deluxe_box(slot);
    return kind == EXTRA_NONE || p.level == 0 ? ds : &box_[kind - 1];
}

int deluxe_box_pixels(uint32_t *out) {
    if (p.level == 0) return 0;
    for (s32 n = 0; n < 3; n++) {
        const Source q = {p.sub_tiles + n * BOX * 32, p.sub_colours, 64, 64, 1};
        for (s32 y = 0; y < 64; y++)
            for (s32 x = 0; x < 64; x++) {
                const int c = q.at(x, y);
                *out++ = c < 0 ? 0 : 0xff000000 | (red(c) * 33 >> 2) | (green(c) * 33 >> 2) << 8 | (blue(c) * 33 >> 2) << 16;
            }
    }
    return 1;
}

OamSourceEntry *deluxe_map_entries(int slot, OamSourceEntry *ds) {
    const int kind = deluxe_box(slot);
    if (kind == EXTRA_NONE) return ds;
    make_map();
    return &map_[kind - 1];
}
