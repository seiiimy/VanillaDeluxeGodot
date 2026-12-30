// Only the lane operations used by the DS 2D and wide-screen renderers.
// Clang lowers the vector arithmetic to AdvSIMD on arm64. VD_PORTABLE_SIMD
// selects the same implementation for differential tests on desktop.
#pragma once
#if defined(__aarch64__) && !defined(VD_PORTABLE_SIMD)
#define VD_PORTABLE_SIMD
#endif
#ifndef VD_PORTABLE_SIMD
#include <smmintrin.h>
#else
#include <stdint.h>
#if defined(__aarch64__)
#include <arm_neon.h>
#endif

using __m128i = uint8_t __attribute__((vector_size(16)));
namespace vd_vec {
using U8 = uint8_t __attribute__((vector_size(16)));
using I8 = int8_t __attribute__((vector_size(16)));
using U16 = uint16_t __attribute__((vector_size(16)));
using I16 = int16_t __attribute__((vector_size(16)));
using U32 = uint32_t __attribute__((vector_size(16)));
using I32 = int32_t __attribute__((vector_size(16)));

inline __m128i _mm_setzero_si128() { return {}; }
inline __m128i _mm_cvtsi32_si128(int x) { return (__m128i)(U32){(uint32_t)x, 0, 0, 0}; }
inline __m128i _mm_loadu_si128(const void *p) { __m128i v; __builtin_memcpy(&v, p, 16); return v; }
inline __m128i _mm_loadl_epi64(const void *p) { __m128i v{}; __builtin_memcpy(&v, p, 8); return v; }
inline void _mm_storeu_si128(void *p, __m128i v) { __builtin_memcpy(p, &v, 16); }
inline void _mm_storel_epi64(void *p, __m128i v) { __builtin_memcpy(p, &v, 8); }

inline __m128i _mm_and_si128(__m128i a, __m128i b) { return a & b; }
inline __m128i _mm_andnot_si128(__m128i a, __m128i b) { return ~a & b; }
inline __m128i _mm_or_si128(__m128i a, __m128i b) { return a | b; }
inline __m128i _mm_xor_si128(__m128i a, __m128i b) { return a ^ b; }
inline int _mm_testz_si128(__m128i a, __m128i b) { return !__builtin_reduce_or(a & b); }
inline __m128i _mm_blendv_epi8(__m128i a, __m128i b, __m128i mask) {
    __m128i m = (__m128i)((I8)mask >> 7);
    return (a & ~m) | (b & m);
}
inline int _mm_movemask_epi8(__m128i a) {
    const U8 weights = {1,2,4,8,16,32,64,128,1,2,4,8,16,32,64,128};
    U8 v = (__m128i)((I8)a >> 7) & weights;
    return __builtin_reduce_or(__builtin_shufflevector(v,v,0,1,2,3,4,5,6,7)) |
          (__builtin_reduce_or(__builtin_shufflevector(v,v,8,9,10,11,12,13,14,15)) << 8);
}
inline __m128i _mm_shuffle_epi8(__m128i a, __m128i index) {
    // PSHUFB ignores bits 4..6 and produces zero when bit 7 is set.
    index &= (uint8_t)0x8f;
#if defined(__aarch64__)
    return vqtbl1q_u8(a, index);
#else
    __m128i r{};
    for (unsigned i = 0; i < 16; i++) if (index[i] < 16) r[i] = a[index[i]];
    return r;
#endif
}
inline __m128i _mm_shuffle_epi32(__m128i a, unsigned mask) {
    U32 v = (U32)a;
    return (__m128i)(U32){v[mask&3], v[mask>>2&3], v[mask>>4&3], v[mask>>6&3]};
}
inline __m128i _mm_min_epi16(__m128i a, __m128i b) {
    return (__m128i)__builtin_elementwise_min((I16)a, (I16)b);
}
inline __m128i _mm_set_epi8(int v15, int v14, int v13, int v12, int v11, int v10, int v9, int v8, int v7, int v6, int v5, int v4, int v3, int v2, int v1, int v0) {
    return (__m128i)(U8){(uint8_t)v0, (uint8_t)v1, (uint8_t)v2, (uint8_t)v3, (uint8_t)v4, (uint8_t)v5, (uint8_t)v6, (uint8_t)v7, (uint8_t)v8, (uint8_t)v9, (uint8_t)v10, (uint8_t)v11, (uint8_t)v12, (uint8_t)v13, (uint8_t)v14, (uint8_t)v15};
}
inline __m128i _mm_setr_epi8(int v0, int v1, int v2, int v3, int v4, int v5, int v6, int v7, int v8, int v9, int v10, int v11, int v12, int v13, int v14, int v15) {
    return (__m128i)(U8){(uint8_t)v0, (uint8_t)v1, (uint8_t)v2, (uint8_t)v3, (uint8_t)v4, (uint8_t)v5, (uint8_t)v6, (uint8_t)v7, (uint8_t)v8, (uint8_t)v9, (uint8_t)v10, (uint8_t)v11, (uint8_t)v12, (uint8_t)v13, (uint8_t)v14, (uint8_t)v15};
}
inline __m128i _mm_set1_epi8(int v) { return (__m128i)(U8{} + (uint8_t)v); }
inline __m128i _mm_cmpeq_epi8(__m128i a, __m128i b) { return (__m128i)((I8)a == (I8)b); }
inline __m128i _mm_cmpgt_epi8(__m128i a, __m128i b) { return (__m128i)((I8)a > (I8)b); }
inline __m128i _mm_unpacklo_epi8(__m128i a, __m128i b) {
    return (__m128i)__builtin_shufflevector((U8)a, (U8)b, 0, 16, 1, 17, 2, 18, 3, 19, 4, 20, 5, 21, 6, 22, 7, 23);
}
inline __m128i _mm_unpackhi_epi8(__m128i a, __m128i b) {
    return (__m128i)__builtin_shufflevector((U8)a, (U8)b, 8, 24, 9, 25, 10, 26, 11, 27, 12, 28, 13, 29, 14, 30, 15, 31);
}
inline __m128i _mm_set_epi16(int v7, int v6, int v5, int v4, int v3, int v2, int v1, int v0) {
    return (__m128i)(U16){(uint16_t)v0, (uint16_t)v1, (uint16_t)v2, (uint16_t)v3, (uint16_t)v4, (uint16_t)v5, (uint16_t)v6, (uint16_t)v7};
}
inline __m128i _mm_set1_epi16(int v) { return (__m128i)(U16{} + (uint16_t)v); }
inline __m128i _mm_cmpeq_epi16(__m128i a, __m128i b) { return (__m128i)((I16)a == (I16)b); }
inline __m128i _mm_cmpgt_epi16(__m128i a, __m128i b) { return (__m128i)((I16)a > (I16)b); }
inline __m128i _mm_unpacklo_epi16(__m128i a, __m128i b) {
    return (__m128i)__builtin_shufflevector((U16)a, (U16)b, 0, 8, 1, 9, 2, 10, 3, 11);
}
inline __m128i _mm_unpackhi_epi16(__m128i a, __m128i b) {
    return (__m128i)__builtin_shufflevector((U16)a, (U16)b, 4, 12, 5, 13, 6, 14, 7, 15);
}
inline __m128i _mm_add_epi16(__m128i a, __m128i b) { return (__m128i)((U16)a + (U16)b); }
inline __m128i _mm_sub_epi16(__m128i a, __m128i b) { return (__m128i)((U16)a - (U16)b); }
inline __m128i _mm_mullo_epi16(__m128i a, __m128i b) { return (__m128i)((U16)a * (U16)b); }
inline __m128i _mm_slli_epi16(__m128i a, unsigned b) { return b < 16 ? (__m128i)((U16)a << b) : __m128i{}; }
inline __m128i _mm_srli_epi16(__m128i a, unsigned b) { return b < 16 ? (__m128i)((U16)a >> b) : __m128i{}; }
inline __m128i _mm_packs_epi16(__m128i a, __m128i b) {
    auto lanes = __builtin_shufflevector((I16)a, (I16)b, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15);
    lanes = __builtin_elementwise_max(lanes, decltype(lanes){} + (int16_t)-128);
    lanes = __builtin_elementwise_min(lanes, decltype(lanes){} + (int16_t)127);
    return (__m128i)__builtin_convertvector(lanes, I8);
}
inline __m128i _mm_packus_epi16(__m128i a, __m128i b) {
    auto lanes = __builtin_shufflevector((I16)a, (I16)b, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15);
    lanes = __builtin_elementwise_max(lanes, decltype(lanes){} + (int16_t)0);
    lanes = __builtin_elementwise_min(lanes, decltype(lanes){} + (int16_t)255);
    return (__m128i)__builtin_convertvector(lanes, U8);
}
inline __m128i _mm_set1_epi32(int v) { return (__m128i)(U32{} + (uint32_t)v); }
inline __m128i _mm_cmpeq_epi32(__m128i a, __m128i b) { return (__m128i)((I32)a == (I32)b); }
inline __m128i _mm_cmpgt_epi32(__m128i a, __m128i b) { return (__m128i)((I32)a > (I32)b); }
inline __m128i _mm_unpacklo_epi32(__m128i a, __m128i b) {
    return (__m128i)__builtin_shufflevector((U32)a, (U32)b, 0, 4, 1, 5);
}
inline __m128i _mm_unpackhi_epi32(__m128i a, __m128i b) {
    return (__m128i)__builtin_shufflevector((U32)a, (U32)b, 2, 6, 3, 7);
}
inline __m128i _mm_add_epi32(__m128i a, __m128i b) { return (__m128i)((U32)a + (U32)b); }
inline __m128i _mm_sub_epi32(__m128i a, __m128i b) { return (__m128i)((U32)a - (U32)b); }
inline __m128i _mm_mullo_epi32(__m128i a, __m128i b) { return (__m128i)((U32)a * (U32)b); }
inline __m128i _mm_slli_epi32(__m128i a, unsigned b) { return b < 32 ? (__m128i)((U32)a << b) : __m128i{}; }
inline __m128i _mm_srli_epi32(__m128i a, unsigned b) { return b < 32 ? (__m128i)((U32)a >> b) : __m128i{}; }
inline __m128i _mm_packs_epi32(__m128i a, __m128i b) {
    auto lanes = __builtin_shufflevector((I32)a, (I32)b, 0, 1, 2, 3, 4, 5, 6, 7);
    lanes = __builtin_elementwise_max(lanes, decltype(lanes){} + (int32_t)-32768);
    lanes = __builtin_elementwise_min(lanes, decltype(lanes){} + (int32_t)32767);
    return (__m128i)__builtin_convertvector(lanes, I16);
}
}  // namespace vd_vec
using namespace vd_vec;
#endif
