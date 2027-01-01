// Animated foreground tiles of the 1.19 tilesets. The stock game only animates
// the shared tiles. 1.19 calls one routine per frame from the theme tile step
// (0x02191BA4) and one per coin picture (0x02191A98) that copy 16x16 pictures
// over fixed blocks of the level's own tileset. Included by coop_newer.cpp.
struct TileCycle {
    u8 image[0x2400];
    unsigned set, picture, wait;
};
static TileCycle tiles;

struct TileSpot { u8 x, y; };
struct TileCycleRow {
    u16 set, file, bytes;
    u8 hold;  // frames per picture, 0: once per coin picture
    u8 count;
    TileSpot spots[8];
};
static const TileCycleRow tileCycles[] = {
    {4, 0x21, 0x1800, 4, 6, {{15, 0}, {14, 2}, {15, 5}, {10, 2}, {7, 6}, {0, 6}}},
    {7, 0x9c3, 0x2400, 3, 8, {{0, 0}, {1, 0}, {2, 0}, {0, 2}, {0, 1}, {1, 1}, {2, 1}, {1, 2}}},
    {16, 0x9c0, 0x2000, 4, 8, {{15, 2}, {14, 4}, {15, 4}, {14, 5}, {15, 5}, {15, 3}, {12, 5}, {12, 6}}},
    {18, 0x15, 0x1400, 0, 5, {{0, 6}, {9, 1}, {1, 6}, {9, 2}, {9, 3}}},
    {31, 0x9c9, 0x2000, 5, 8, {{9, 4}, {13, 4}, {10, 4}, {14, 4}, {11, 4}, {15, 4}, {12, 4}, {13, 5}}},
};

static const TileCycleRow *tile_cycle() {
    if (!tiles.set || playing_roll()) return NULL;
    for (const auto &row : tileCycles) if (row.set == tiles.set - 1) return &row;
    return NULL;
}

void load_tile_cycle(unsigned set) {
    tiles.set = tiles.picture = tiles.wait = 0;
    if (!layout119()) return;
    for (const auto &row : tileCycles) {
        if (row.set != set) continue;
        LoadCompressedFileInto(row.file, tiles.image);
        tiles.set = set + 1;
    }
}

static void show_tile_cycle(const TileCycleRow &row, u8 *chars) {
    const unsigned picture = tiles.picture & 3;
    for (unsigned i = 0; i < row.count; ++i) {
        const u8 *from = tiles.image + (i * 16 + picture * 2) * 64;
        u8 *to = chars + 0x3000 + (row.spots[i].y * 64 + row.spots[i].x * 2) * 64;
        MIi_CpuCopy16(from, to, 128);
        MIi_CpuCopy16(from + 8 * 64, to + 32 * 64, 128);
    }
}

void step_tile_cycle(u8 *chars, bool coinPicture) {
    const TileCycleRow *row = tile_cycle();
    if (!row || coinPicture != !row->hold) return;
    if (!coinPicture && ++tiles.wait < row->hold) {
        if (tiles.wait == 1) show_tile_cycle(*row, chars);
        return;
    }
    tiles.wait = 0;
    tiles.picture = (tiles.picture + 1) % 24;
    show_tile_cycle(*row, chars);
}
