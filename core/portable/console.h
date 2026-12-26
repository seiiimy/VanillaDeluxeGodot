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
// Local co-op uses a single shared campaign. Linked games allocate peer consoles.
int console_local(Console *c,const void *rom,int size,int versus,int players);
int console_pads(Console *c,const void *packed,int length);
Console *console_peer(Console *c,int seat);
int console_packets(Console *c);
int console_wide(Console *c,int enable);
int console_panorama(Console *c,void *rgba,int fraction);
int console_step(Console *, int pad, int x, int y);
const char *console_state(Console *);
void console_image(Console *, void *rgba);
int console_audio(Console *, const int16_t **samples);
void console_save(Console *, void *save);
#ifdef __cplusplus
}
#endif
