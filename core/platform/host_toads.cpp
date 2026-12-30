#include "host_toads.h"
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>

// The clothes in the player's own colours, hw.h. Here for the same reason: going back in time and save states must not bring older ones back
int hw_cloth[2][3] = {{-1, -1, -1}, {-1, -1, -1}}, hw_cloth_turn;
extern "C" int hw_dressed(int who, int part) {
    const int *c = hw_cloth[who & 1];
    return (part == HW_HEAD ? c[0] >= 0 : c[1] >= 0 || c[2] >= 0) ? part | (who & 1 ? HW_LUIGI : 0) : 0;
}

namespace {
enum { FIRST = 8 + TOAD_PICTURES * 3 + TOAD_SHAPES * 3, LARGEST = 1 << 22, MAGIC = 0x31544456 };
HostToads g_toads;

bool side(uint32_t n) { return n >= 8 && n <= 1024 && !(n & (n - 1)); }

// The file is only used when every number in it is in its place
bool take(const uint32_t *w, uint32_t n) {
    if (n < FIRST || w[0] != MAGIC || w[1] != n || w[2] != TOAD_PICTURES || w[3] != TOAD_SHAPES) return false;
    for (uint32_t i = 0; i < TOAD_PICTURES; i++) {
        const uint32_t *t = w + 8 + i * 3;
        if (!side(t[0]) || !side(t[1]) || t[2] > n || t[0] * t[1] > n - t[2]) return false;
        g_toads.picture[i] = {(int32_t) t[0], (int32_t) t[1], w + t[2]};
    }
    for (uint32_t i = 0; i < TOAD_SHAPES; i++) {
        const uint32_t *t = w + 8 + TOAD_PICTURES * 3 + i * 3;
        if (t[0] > n || t[1] > n - t[0] || t[2] > n || n - t[2] < 48) return false;
        const uint32_t *p = w + t[0], *end = p + t[1];
        while (p < end) {
            if (end - p < 2 || (p[0] & 255) > 2 || p[0] >> 10 || p[1] % 3 || p[1] > (uint32_t) (end - p - 2) / 4) return false;
            const uint32_t corners = p[1];
            p += 2;
            for (uint32_t k = 0; k < corners; k++, p += 4)
                if (p[1] >> 16 > 15) return false;
        }
        g_toads.shape[i] = {w + t[0], t[1], (const int32_t *) w + t[2]};
    }
    return true;
}

bool read() {
#ifdef _WIN32
    const wchar_t *name = _wgetenv(L"VD_TOADS");
    FILE *f = name && *name ? _wfopen(name, L"rb") : nullptr;
#else
    const char *name = getenv("VD_TOADS");
    FILE *f = name && *name ? fopen(name, "rb") : nullptr;
#endif
    if (!f) return false;
    fseek(f, 0, SEEK_END);
    const long size = ftell(f);
    fseek(f, 0, SEEK_SET);
    uint32_t *words = size > 32 && size < LARGEST && size % 4 == 0 ? (uint32_t *) malloc((size_t) size) : nullptr;
    const bool ok = words && fread(words, 4, (size_t) size / 4, f) == (size_t) size / 4 && take(words, (uint32_t) size / 4);
    fclose(f);
    if (!ok) free(words);
    return ok;
}
}  // namespace

extern "C" HostToads *host_toads(void) {
    static bool tried, there;
    if (!tried) {
        tried = true;
        there = read();
        hw_pictures = g_toads.picture;
        hw_picture_count = there ? TOAD_PICTURES : 0;
    }
    return there ? &g_toads : nullptr;
}
