// ---------------------------------------------------------------- divider and square root units
// Results as described in GBATEK, "DS Maths". 64-bit values are used on the 64-bit registers as the mode says.
static void divide(s64 *quotient, s64 *remainder) {
    u32 mode = reg_CP_DIVCNT & 3;
    s64 numer = mode == 0 ? (s64) (s32) reg_CP_DIV_NUMER_L : (s64) reg_CP_DIV_NUMER;
    s64 denom = mode == 2 ? (s64) reg_CP_DIV_DENOM : (s64) (s32) reg_CP_DIV_DENOM;
    if (denom == 0) {
        *quotient = numer < 0 ? 1 : -1;
        *remainder = numer;
        if (mode == 0) *quotient ^= (s64) 0xffffffff00000000LL;  // the high word has the wrong sign
        return;
    }
    if (denom == -1 && numer == (mode == 0 ? (s64) (s32) 0x80000000 : (s64) 0x8000000000000000LL)) {
        *quotient = mode == 0 ? 0x80000000LL : numer;
        *remainder = 0;
        return;
    }
    *quotient = numer / denom;
    *remainder = numer % denom;
}

u64 hw_div_quotient(void) {
    s64 q, r;
    divide(&q, &r);
    return q;
}

u64 hw_div_remainder(void) {
    s64 q, r;
    divide(&q, &r);
    return r;
}

u32 hw_sqrt_root(void) {
    u64 value = (reg_CP_SQRTCNT & 1) ? reg_CP_SQRT_PARAM : (u32) reg_CP_SQRT_PARAM;
    u64 root = 0, bit = 1ULL << 62;
    while (bit > value) bit >>= 2;
    for (; bit; bit >>= 2) {
        if (value >= root + bit) {
            value -= root + bit;
            root = (root >> 1) + bit;
        } else {
            root >>= 1;
        }
    }
    return (u32) root;
}
