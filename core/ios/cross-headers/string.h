// Declaration-only cross-compilation check. Apple SDK builds use system headers.
#pragma once
#ifdef __cplusplus
extern "C" {
#endif
#include <stddef.h>
void *memcpy(void *, const void *, size_t);
void *memmove(void *, const void *, size_t);
int memcmp(const void *, const void *, size_t);
void *memset(void *, int, size_t);
size_t strlen(const char *);
int strncmp(const char *, const char *, size_t);
char *strncpy(char *, const char *, size_t);
#ifdef __cplusplus
}
#endif
