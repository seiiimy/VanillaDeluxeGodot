#include "../course_object_params.h"

int main() {
    using namespace course_objects;
    if (flag_mask(0) || flag_mask(1) != 1) return 1;
    if (flag_mask(64) != (uint64_t(1) << 63)) return 2;
    if (flag_mask(65) || flag_mask(68) || flag_mask(255)) return 3;
    if ((flag_mask(38) | flag_mask(68)) != (uint64_t(1) << 37)) return 4;
    for (unsigned i = 0; i < 16; ++i) {
        const SwitchOffset stock(i, false);
        if (stock.x != (i ? 0x8000 : 0) || stock.y) return 5;
        const SwitchOffset patched(i, true);
        const int yPixels[] = {0, 8, 10, 18, 12, 20, 22, 30};
        if (patched.x != int(i % 2) * 0x8000 || patched.y != yPixels[i / 2] * 0x1000) return 6;
    }
    return 0;
}
