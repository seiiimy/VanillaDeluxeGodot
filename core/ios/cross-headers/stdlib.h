// Declaration-only cross-compilation check. Apple SDK builds use system headers.
#pragma once
#ifdef __cplusplus
extern "C" {
#endif
#include <stddef.h>
void *malloc(size_t);
void *calloc(size_t, size_t);
void *realloc(void *, size_t);
void free(void *);
int abs(int);
__attribute__((noreturn)) void abort(void);
void qsort(void *, size_t, size_t, int (*)(const void *, const void *));
#ifdef __cplusplus
}
#endif
