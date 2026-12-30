// Same simulation-thread interface as platform/host_fiber.cpp. Keep each
// mapping until shutdown so stack addresses survive local rewind and reuse.
#include "../platform/platform.h"
#include "../platform/host_fiber.h"
#include <stdlib.h>
#include <string.h>
#ifndef VD_FREESTANDING
#include <sys/mman.h>
#include <unistd.h>
#endif

extern "C" void vd_switch_stack(uint8_t **from, uint8_t *to);
struct alignas(16) Frame {
    uint64_t saved[10], fp;
    void (*lr)();
    uint64_t d[8], fpcr, fpsr;
};
static_assert(sizeof(Frame) == 176 && offsetof(Frame, lr) == 88 && offsetof(Frame, fpcr) == 160);
enum { StackSize = 1 << 20, Slots = 72 };

struct HostFiber {
    uint8_t *top, *sp;
    void (*entry)(void *);
    void *arg;
};
static HostFiber fibers[Slots];
static HostFiber *current;
static uint8_t *hostSP;
static size_t guard;

static void start() {
    current->entry(current->arg);
    hw_panic("a game thread returned");
    abort();
}

void host_fibers_begin() {
#ifndef VD_FREESTANDING
    long page = sysconf(_SC_PAGESIZE);
    if (page <= 0 || StackSize % page) abort();
    guard = (size_t) page;
#endif
}

static uint8_t *allocate_stack() {
#ifdef VD_FREESTANDING
    // Freestanding cross-check and instruction tests have no OS mappings.
    auto base = (uint8_t *) malloc(StackSize);
    if (!base || ((uintptr_t)base & 15)) abort();
#else
    auto base = (uint8_t *) mmap(nullptr, StackSize + guard, PROT_NONE,
                                  MAP_PRIVATE | MAP_ANON, -1, 0);
    if (!guard || base == MAP_FAILED || mprotect(base + guard, StackSize, PROT_READ | PROT_WRITE))
        abort();
#endif
    return base + guard + StackSize;
}

void host_fibers_end() {
    if (current) abort();
    for (auto &f : fibers) {
        if (!f.top) continue;
#ifdef VD_FREESTANDING
        free(f.top - StackSize);
#else
        munmap(f.top - StackSize - guard, StackSize + guard);
#endif
        f = {};
    }
    hostSP = nullptr;
}

HostFiber *host_fiber_create(void (*entry)(void *), void *arg) {
    for (auto &f : fibers) {
        if (f.entry) continue;
        if (!f.top) f.top = allocate_stack();
        f.entry = entry;
        f.arg = arg;
        f.sp = f.top - sizeof(Frame);
        Frame frame{};
        frame.lr = start;
        __asm__ volatile("mrs %0, fpcr" : "=r"(frame.fpcr));
        memcpy(f.sp, &frame, sizeof frame);
        return &f;
    }
    hw_panic("too many game threads");
    abort();
}

void host_fiber_delete(HostFiber *f) {
    if (f && f != current) f->entry = nullptr;
}

HostFiber *host_fiber_current() { return current; }

void host_fiber_switch(HostFiber *next) {
    if (next == current) return;
    if (next && !next->entry) abort();
    auto from = current;
    current = next;
    vd_switch_stack(from ? &from->sp : &hostSP, next ? next->sp : hostSP);
}

// These bytes contain native return addresses. Only restore trusted copies
// from the same host_fibers_begin/end session, never peer or disk data.
struct Record {
    uint32_t slot, size;
    void (*entry)(void *);
    void *arg;
};

static uint32_t depth(const HostFiber &f) {
    size_t n = (uintptr_t) f.top - (uintptr_t) f.sp;
    if (n < sizeof(Frame) || n > StackSize || (n & 15)) abort();
    return (uint32_t)n;
}

size_t host_fibers_size() {
    if (current) abort();
    size_t total = sizeof(uint32_t);
    for (auto &f : fibers)
        if (f.entry) total += sizeof(Record) + depth(f);
    return total;
}

size_t host_fibers_save(void *out) {
    if (current) abort();
    uint32_t count = 0;
    auto p = (uint8_t *)out + sizeof count;
    for (auto &f : fibers) {
        if (!f.entry) continue;
        Record record{(uint32_t)(&f - fibers), depth(f), f.entry, f.arg};
        memcpy(p, &record, sizeof record);
        memcpy(p + sizeof record, f.sp, record.size);
        p += sizeof record + record.size;
        ++count;
    }
    memcpy(out, &count, sizeof count);
    return p - (uint8_t *)out;
}

int host_fibers_fit(const void *) { return 0; }

void host_fibers_load(const void *in) {
    if (current) abort();
    uint32_t count;
    memcpy(&count, in, sizeof count);
    if (count > Slots) abort();
    auto p = (const uint8_t *)in + sizeof count;
    for (auto &f : fibers) f.entry = nullptr;
    while (count--) {
        Record record;
        memcpy(&record, p, sizeof record);
        if (record.slot >= Slots || !record.entry || record.size < sizeof(Frame) ||
            record.size > StackSize || (record.size & 15)) abort();
        HostFiber &f = fibers[record.slot];
        if (!f.top || f.entry) abort();
        f.entry = record.entry;
        f.arg = record.arg;
        f.sp = f.top - record.size;
        memcpy(f.sp, p + sizeof record, record.size);
        p += sizeof record + record.size;
    }
}

uint32_t host_fibers_sum() {
    if (current) abort();
    uint32_t h = 1;
    for (auto &f : fibers)
        if (f.entry) h = (h ^ depth(f) ^ (uint32_t)(&f - fibers)) * 0x9e3779b1;
    return h;
}
