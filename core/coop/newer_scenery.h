#pragma once
#include "newer.h"

namespace newer {
// The 1.19 overlay stores scenery file IDs relative to the first data file.
// The five earliest BG3 sets reuse archive slots. The other three are in
// zb_backgrounds. Keep the stock table, including any link IDs, intact.
inline unsigned scenery_file(bool use119, unsigned layer, unsigned index, TilePart part, const unsigned *stock) {
#ifndef VD_MOBILE_CORE
    if (use119 && index == 0 && castle_roll() && part <= Screen)
        return (layer == 1 ? 2862u : 2865u) - 131 + unsigned(part);
#endif
    if (index >= 76) return 0x7a5;
    if (use119 && layer == 3 && index >= 67 && index <= 74) {
        static const unsigned palette[] = {135, 138, 143, 146, 149, 2098, 2092, 2095};
        unsigned base = palette[index - 67] - 131;
        if (part == Palette) return base;
        if (part == Image) return base + 1;
        if (part == Screen) return base + 2;
    }
    if (use119 && layer == 1) {
        if (index == 36 && part == Image) return 236 - 131;
        if (index == 51) {
            if (part == Image) return 357 - 131;
            if (part == Screen) return 650 - 131;
            if (part == Palette) return 519 - 131;
        }
    }
    return stock[index];
}
}
