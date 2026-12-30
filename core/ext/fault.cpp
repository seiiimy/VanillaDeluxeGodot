#include "fault.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <psapi.h>
#include <stdint.h>
#include <stdio.h>

static wchar_t place[1024];
static LPTOP_LEVEL_EXCEPTION_FILTER before;
static volatile LONG once;

// Nothing here may ask for memory: the heap can be what is broken.
static void name_of(const void *at, char *out, int size, uintptr_t *from) {
    HMODULE m = nullptr;
    char full[MAX_PATH];
    *from = 0;
    snprintf(out, (size_t) size, "?");
    if (!GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCSTR) at, &m) || m == nullptr) return;
    *from = (uintptr_t) m;
    const DWORD n = GetModuleFileNameA(m, full, sizeof full);
    if (n == 0 || n >= sizeof full) return;
    const char *name = full;
    for (const char *p = full; *p; p++)
        if (*p == '\\' || *p == '/') name = p + 1;
    snprintf(out, (size_t) size, "%s", name);
}

static LONG WINAPI on_fault(EXCEPTION_POINTERS *e) {
    if (InterlockedExchange(&once, 1) == 0) {
        static char text[2048];
        char name[128];
        uintptr_t from;
        const EXCEPTION_RECORD *r = e->ExceptionRecord;
        name_of(r->ExceptionAddress, name, sizeof name, &from);
        int n = snprintf(text, sizeof text, "the program stopped: error %08lx in %s at +%llx", r->ExceptionCode, name, (unsigned long long) ((uintptr_t) r->ExceptionAddress - from));
        if (r->ExceptionCode == EXCEPTION_ACCESS_VIOLATION && r->NumberParameters >= 2)
            n += snprintf(text + n, sizeof text - n, ", %s %llx", r->ExceptionInformation[0] == 1 ? "writes" : r->ExceptionInformation[0] == 8 ? "runs" : "reads", (unsigned long long) r->ExceptionInformation[1]);
        n += snprintf(text + n, sizeof text - n, "\r\nfrom:");
        void *calls[24];
        const int count = CaptureStackBackTrace(0, 24, calls, nullptr);
        for (int i = 0; i < count && n < (int) sizeof text - 160; i++) {
            name_of(calls[i], name, sizeof name, &from);
            n += snprintf(text + n, sizeof text - n, " %s+%llx", name, (unsigned long long) ((uintptr_t) calls[i] - from));
        }
        const HANDLE f = CreateFileW(place, GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (f != INVALID_HANDLE_VALUE) {
            DWORD done;
            WriteFile(f, text, (DWORD) n, &done, nullptr);
            FlushFileBuffers(f);
            CloseHandle(f);
        }
    }
    return before ? before(e) : EXCEPTION_CONTINUE_SEARCH;      // Windows goes on as it did
}

void fault_watch(const wchar_t *path) {
    lstrcpynW(place, path, sizeof place / sizeof *place);
    const LPTOP_LEVEL_EXCEPTION_FILTER was = SetUnhandledExceptionFilter(on_fault);
    if (was != on_fault) before = was;
}
