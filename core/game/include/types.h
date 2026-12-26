#pragma once

// PORT: coop. Places for players in a level. The original has two: Mario vs. Luigi. The campaign takes up to four.
#define PLAYER_SLOTS 4
#define PLAYER_PLACES 8  // of lists: things that nobody caused have a number behind the players, see coop_nobody()
// What only knows a first and a second one: all others count as the second one
#define SLOT_OF_TWO(slot) ((slot) > 1 ? 1 : (slot))


// Fixed-width integer types.
typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned int u32;
// PORT: the original compiler aligns 64-bit numbers to 4 bytes, so members after them lie 4 bytes lower than Clang's
// default would put them.
typedef unsigned long long u64 __attribute__((aligned(4)));
typedef signed char s8;
typedef signed short s16;
typedef signed int s32;
typedef signed long long s64 __attribute__((aligned(4)));

typedef volatile u8 vu8;
typedef volatile u16 vu16;
typedef volatile u32 vu32;
typedef volatile u64 vu64;

#ifndef NULL
    #define NULL 0
#endif

// A flag: TRUE (1) or FALSE (0); an s32.
typedef s32 BOOL;
#define TRUE 1
#define FALSE 0

// x, y and z as fixed-point numbers (12 fractional bits).
typedef struct Vec3 {
    /* 0 */ s32 x;
    /* 4 */ s32 y;
    /* 8 */ s32 z;
} Vec3;

// x, y, z and wComponent as fixed-point numbers (12 fractional bits): a quaternion or a matrix row.
typedef struct Vec4 {
    /* 0 */ s32 x;
    /* 4 */ s32 y;
    /* 8 */ s32 z;
    /* c */ s32 wComponent;
} Vec4;
