#pragma once
#include "newer.h"

namespace newer {
// Changes to the common interaction table in 1.19 overlay 0. Test the
// campaign stamp only for affected IDs, since this runs on every contact.
inline unsigned terrain_flags(unsigned tile, unsigned stock) {
    unsigned flags;
    switch (tile) {
        case 0x2a: flags = 0x10010007; break;
        // Kind-1 strike code 53 is resolved by newer::brick_strike.
        case 0x31: flags = 0x05500435; break;
        case 0xa2: flags = 0x0005000c; break;
        case 0xa3: flags = 0x10010000; break;
        case 0xa4: flags = 0x10010003; break;
        case 0xa5: flags = 0x10010001; break;
        case 0xa6: flags = 0x10010002; break;
        case 0xa7: flags = 0x00080001; break;
        case 0xa8:
        case 0xb8: flags = 0x00010000; break;
        case 0xe0: flags = 0x01000000; break;
        case 0xe1: flags = 0x01000001; break;
        default: return stock;
    }
    return layout119() ? flags : stock;
}
}
