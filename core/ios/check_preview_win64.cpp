// Host-only Godot smoke test. The ARM64 targets use switch_arm64.S.
#if !defined(_WIN64) || !defined(VD_PREVIEW_HOST_TEST)
#error Only build this in the isolated Windows x64 preview test
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include "../platform/platform.h"
#include <stdlib.h>

struct HostFiber {
    void *handle;
    void (*entry)(void *);
    void *arg;
};

static void *host;
static HostFiber *current;
static bool converted;

static VOID WINAPI enter(void *arg) {
    auto fiber = static_cast<HostFiber *>(arg);
    fiber->entry(fiber->arg);
    abort();
}

void host_fibers_begin() {
    converted = !IsThreadAFiber();
    host = converted ? ConvertThreadToFiber(nullptr) : GetCurrentFiber();
    if (!host) abort();
}

void host_fibers_end() {
    if (converted && !ConvertFiberToThread()) abort();
    host = nullptr;
}

HostFiber *host_fiber_create(void (*entry)(void *), void *arg) {
    auto fiber = new HostFiber{nullptr, entry, arg};
    fiber->handle = CreateFiber(1 << 20, enter, fiber);
    if (!fiber->handle) abort();
    return fiber;
}

void host_fiber_delete(HostFiber *fiber) {
    if (!fiber) return;
    DeleteFiber(fiber->handle);
    delete fiber;
}

HostFiber *host_fiber_current() { return current; }

void host_fiber_switch(HostFiber *next) {
    if (next == current) return;
    current = next;
    SwitchToFiber(next ? next->handle : host);
}
