#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct w2c_host Console;
Console *console_new(void);
void console_destroy(Console *);
const char *console_error(Console *);
int console_boot(Console *, const void *rom, int size, const void *save, int bytes);
int console_start(Console *, int file, int character, int mode);
// Verification only, after a fresh start and before the first input.
int console_check_course(Console *c,int world,int course);
int console_step(Console *, int pad, int x, int y);
const char *console_state(Console *);
void console_image(Console *, void *rgba);
int console_audio(Console *, const int16_t **samples);
void console_save(Console *, void *save);
#ifdef __cplusplus
}
#endif
