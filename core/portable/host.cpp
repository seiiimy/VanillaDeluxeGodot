#include "platform.h"
#include "state.h"
#include "group.h"
#include <stdarg.h>
#include <stdio.h>

extern "C" {
#define IMPORT(fn) __attribute__((import_module("host"), import_name(#fn)))
IMPORT(fiber_create) HostFiber *import_fiber_create(void (*entry)(void *), void *arg);
IMPORT(fiber_current) HostFiber *import_fiber_current();
IMPORT(fiber_delete) void import_fiber_delete(HostFiber *);
IMPORT(fiber_switch) void import_fiber_switch(HostFiber *);
IMPORT(exchange) int portable_exchange(const void *, uint32_t, uint8_t (*)[64]);
IMPORT(log) void portable_log(const char *, int fatal);
HostFiber *host_fiber_create(void (*entry)(void *), void *arg) { return import_fiber_create(entry,arg); }
HostFiber *host_fiber_current() { return import_fiber_current(); }
void host_fiber_delete(HostFiber *f) { if (f) import_fiber_delete(f); }
void host_fiber_switch(HostFiber *f) { import_fiber_switch(f); }
void fiber_entry(void (*entry)(void *), void *arg) { entry(arg); }
void host_fibers_begin() {}
void host_fibers_end() {}
void host_reserve_hardware_range() {} // The linker reserves the entire DS range.
void host_install_division_fix() {}
void host_clock(int out[7]) {
    int start[7] = {2006, 5, 15, 1, 12, 0, 0};
    for (int i = 0; i < 7; i++) out[i] = start[i];
}
void host_name_of(const void *address, char *out, int size) {
    snprintf(out, size, "fn_%u", (unsigned)address);
}
static void report(int fatal, const char *fmt, va_list args) {
    char message[2048];
    vsnprintf(message, sizeof message, fmt, args);
    portable_log(message, fatal);
}
void hw_log(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    report(0, fmt, args);
    va_end(args);
}
void hw_panic(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    report(1, fmt, args);
    va_end(args);
    __builtin_trap();
}
// The portable process runs each peer with its own guest memory. The
// native coordinator handles frame boundaries and radio rendezvous.
int deluxe_quiet;
int group_running() { return coop_mode == COOP_MINIGAMES || coop_mode == COOP_VERSUS; }
void group_before_step(const CoopPad *) {}
void group_after_step() {}
int group_exchange(const void *own, uint32_t size, uint8_t (*all)[64]) { return portable_exchange(own,size,all); }
uint64_t group_hash() { return 0; }
int state_is_open() { return 0; }
int state_try_begin() { return 0; }
int state_try_pages(const StateTry **list) { *list = nullptr; return 0; }
void state_skip(void *, size_t) {}
}

#include <stdlib.h>
void *operator new(size_t n) {
    if (void *p = malloc(n)) return p;
    hw_panic("out of memory allocating %u bytes", (unsigned)n);
    __builtin_trap();
}
