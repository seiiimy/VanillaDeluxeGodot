// Shared by the C++98 game overlays and the standalone parameter tests.
#pragma once
#include <stdint.h>

namespace course_objects {
// The DS variable shifts used to build the two mask words produce zero
// for out-of-range handles. A shift by 64 or more is undefined in C++.
inline uint64_t flag_mask(unsigned handle) {
    return handle >= 1 && handle <= 64 ? uint64_t(1) << (handle - 1) : 0;
}

struct SwitchOffset {
    int x, y;
    SwitchOffset(unsigned shift, bool layout119) {
        x = (layout119 ? (shift & 1) != 0 : shift != 0) ? 0x8000 : 0;
        y = 0;
        if (layout119) {
            if (shift & 2) y += 0x8000;
            if (shift & 4) y += 0xa000;
            if (shift & 8) y += 0xc000;
        }
    }
};
}
