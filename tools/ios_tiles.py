"""Share the game's standalone tile writer without linking its Process base class."""
from pathlib import Path
import re


def unique(text, pattern):
    hits = re.findall(pattern, text, flags=re.M | re.S)
    if len(hits) != 1:
        raise ValueError(f'Expected one native tile source region for {pattern}, got {len(hits)}')
    return hits[0]


def generate(core: Path, folder: Path):
    src = core / 'game/src/ov000'
    view = (src / 'tile_map_view_ov000.cpp').read_text(encoding='utf-8')
    layers = (src / 'tile_map_view_display_layers.cpp').read_text(encoding='utf-8')
    header = (core / 'game/include/ov000/tile_map_view_ov000.h').read_text(encoding='utf-8')
    vector = (core / 'game/src/autoload_2/vector.cpp').read_text(encoding='utf-8')

    # Only take the record definitions, data and member functions used by
    # the decoder. The temporary translation unit has its own page allocator.
    parts = re.findall(r'^#define RECT_WRITER_[^\n]+', header, flags=re.M)
    player = (core / 'game/include/ov011/slot_player_state.h').read_text(encoding='utf-8')
    parts.append(unique(player, r'^#define SLOT_PLAYER_STATE_POWER_GIANT [^\n]+'))
    for record in ('TileEntryBlock', 'TileRectWriter'):
        parts.append(unique(header, rf'^struct {record} \{{.*?^\}};'))
    for name in ('gTileValueTable', 'gAttributePageIndicesByTileValue', 'gSixAndFourRandomTileValues',
                 'gThreeRandomTileValues', 'gSixAndHighRandomTileValues', 'gTileMapViewTileValueTable',
                 'gTileColumnBitMasks', 'gFlaggedTileValues', 'gFlaggedTileValueIndices',
                 'gQuadGridValuesTile300', 'gQuadGridValuesTile315', 'gQuadGridValuesTile5b0',
                 'gQuadGridValuesTile5f0', 'gQuadGridValuesTile70', 'gQuadGridValuesTilePairs',
                 'gQuadGridTileList', 'gQuadGridTileListValues',
                 'gBg1CharFileIds', 'gBg3CharFileIds', 'gBg1ScreenFileIds', 'gBg3ScreenFileIds',
                 'gFirstPaletteFileIds', 'gSecondPaletteFileIds', 'gParallaxFactors',
                 'gTileFlagsBelow100', 'gListedTileValues', 'gListedTileFlagValues', 'gTileFlagFileIds',
                 'gEntryDataFileIds', 'gEntryOffsetsFileIds', 'gBg2CharFileIds',
                 'gBg2ScreenFileIds', 'gCyclePaletteFileIds'):
        parts.append(unique(view + '\n' + layers, rf'^[su]\d+ {name}\[\d+\] = \{{.*?\}};'))
    parts.append(unique(vector, r'^u32 AdvanceRandomState\(u32 \*state\) \{.*?^\}'))
    selectors = [block for block in re.findall(r'^enum \{.*?^\};', view, flags=re.M | re.S)
                 if 'HANDLER_REPLACE_' in block]
    if len(selectors) != 4:
        raise ValueError('Review tile randomizer selectors')
    parts += selectors
    (folder / 'tile_data.inc').write_text('\n'.join(parts) + '\n', encoding='utf-8')

    methods = [unique(view, rf'^inline RandomTileValueFn TileMapView::HandlerForGroup{i}\(s32 use\) \{{.*?^\}}')
               for i in (2, 7, 8, 12)]
    # Initialize explicitly for freestanding builds which have no CRT startup.
    randomizers = unique(view, r'^RandomTileValueFn gRandomTileValueHandlers\[76\] = (\{.*?^\});')
    methods.append('void init_handlers() {\n    const RandomTileValueFn table[76] = ' + randomizers +
                   ';\n    memcpy(gRandomTileValueHandlers, table, sizeof table);\n}')
    body = unique(view, r'^void TileMapView::GetOrCreateTilePage\(.*?(?=^void TileMapView::LoadTileMapFiles\()')
    if body.count('void TileMapView::') != 15:
        raise ValueError('Review the native tile writer method set')
    # Keep the 3-byte opcodes aligned when a tile number contains FE or FF.
    # The original scans the final run and trailing rows one byte at a time.
    for before, after in (
        ('rowEnd++;\n        entryPointer++;', 'rowEnd += 3;\n        entryPointer += 3;'),
        ('entryCursor++;\n            entriesEnd++;',
         's32 step = *entryCursor == RECT_WRITER_ENTRY_ROW_END ? 1 : 3;\n'
         '            entryCursor += step;\n            entriesEnd += step;'),
        ('writer->mRowOffsetBuffers[0] + (s64) offset', 'writer->mRowOffsetBuffers[i]'),
    ):
        if body.count(before) != 1:
            raise ValueError('Review the tile script parser')
        body = body.replace(before, after)
    methods.append(body)
    methods.append(unique(view, r'^void TileMapView::CopyTilePageIndicesLeftToRight\(\) \{.*?^\}'))
    methods.append(unique(view, r'^u16 TileMapView::StoreQuadGridValueAndGetTile\(.*?^\}'))
    for name in ('ComputeRemappedTileFlags', 'ComputeAlternateTileFlags',
                 'ComputeTileFlagsForListedTiles', 'RefreshTileFlags'):
        methods.append(unique(view, rf'^(?:u32|void) TileMapView::{name}\(.*?^\}}'))
    (folder / 'tile_writer.inc').write_text('\n'.join(methods) + '\n', encoding='utf-8')
