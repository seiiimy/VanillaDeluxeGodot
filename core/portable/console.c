// Native console host. Only the scheduled thread can touch the guest.
// Each SDK thread keeps its own native call stack and its own linear C stack.
#include "console.h"
#include "../coop/coop.h"
#include "../hw/wide.h"
typedef struct LocalGroup LocalGroup;
_Static_assert(sizeof(CoopPad)==6 && sizeof(CoopSession)==148 && sizeof(WideView)==28, "Guest ABI mismatch");
#include "vd.h"
#include "wasm-rt-impl.h"
// The freestanding core has no Wasm exception tags. Use the runtime's trap
// target without enabling its optional exception unwinder.
#define VD_TRY() (WASM_RT_SAVE_STACK_DEPTH(), WASM_RT_SETJMP(g_wasm_rt_jmp_buf))
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
typedef HANDLE Thread;
typedef CONDITION_VARIABLE Condition;
typedef CRITICAL_SECTION Mutex;
#define lock InitializeCriticalSection
#define enter EnterCriticalSection
#define leave LeaveCriticalSection
#define wake WakeConditionVariable
#define wait_for(cv,m) SleepConditionVariableCS(cv,m,INFINITE)
#define init_cv InitializeConditionVariable
#define THREAD_ENTRY DWORD WINAPI
#else
#include <pthread.h>
typedef pthread_t Thread;
typedef pthread_cond_t Condition;
typedef pthread_mutex_t Mutex;
#define lock(m) pthread_mutex_init(m,NULL)
#define enter pthread_mutex_lock
#define leave pthread_mutex_unlock
#define wake pthread_cond_signal
#define wait_for pthread_cond_wait
#define init_cv(cv) pthread_cond_init(cv,NULL)
#define THREAD_ENTRY void *
#endif

enum { MAX_FIBERS = 66, STACK = 1024 * 1024, SCREEN_BYTES = 256 * 192 * 4 };
typedef struct {
    Console *owner;
    Thread thread;
    Condition ready;
    u32 entry, arg, ptr, sp;
    int live, stop;
} Fiber;
struct w2c_host {
    w2c_vd v;
    Mutex mutex;
    Fiber fibers[MAX_FIBERS];
    u32 current, audio;
    int started, frames, check_lead_in;
    LocalGroup *group;
    int seat, players, exchange, received, is_wide;
    u32 wide;
    char error[1024];
};
static u8 *memory(Console *c) { return w2c_vd_memory(&c->v)->data; }
static void fail(Console *c,const char *why) {
    if (!c->error[0]) snprintf(c->error,sizeof c->error,"%s",why);
}
static void relinquish(Console *c, u32 to) {
    u32 *sp = w2c_vd_0x5F_stack_pointer(&c->v);
    c->fibers[c->current].sp = *sp;
    c->current = to;
    *sp = c->fibers[to].sp;
    wake(&c->fibers[to].ready);
}
static void await_turn(Fiber *f) {
    Console *c = f->owner;
    while (!f->stop && &c->fibers[c->current] != f) wait_for(&f->ready,&c->mutex);
    if (f->stop) {
        leave(&c->mutex);
        wasm_rt_free_thread();
#ifdef _WIN32
        ExitThread(0);
#else
        pthread_exit(NULL);
#endif
    }
}
static THREAD_ENTRY worker(void *arg) {
    Fiber *f = arg;
    Console *c = f->owner;
    wasm_rt_init_thread();
    enter(&c->mutex);
    await_turn(f);
    leave(&c->mutex);
    wasm_rt_trap_t trap = VD_TRY();
    if (!trap) w2c_vd_fiber_entry(&c->v, f->entry, f->arg);
    fail(c, trap ? wasm_rt_strerror(trap) : "Unexpected end of game thread");
    enter(&c->mutex);
    relinquish(c, 0);
    leave(&c->mutex);
    wasm_rt_free_thread();
    return 0;
}

u32 w2c_host_fiber_create(Console *c, u32 entry, u32 arg) {
    u32 id = 1;
    while (id < MAX_FIBERS && c->fibers[id].live) ++id;
    if (id == MAX_FIBERS) wasm_rt_trap(WASM_RT_TRAP_EXHAUSTION);
    Fiber *f = &c->fibers[id];
    f->owner = c;
    f->entry = entry;
    f->arg = arg;
    f->ptr = w2c_vd_malloc(&c->v, STACK);
    if (!f->ptr) wasm_rt_trap(WASM_RT_TRAP_EXHAUSTION);
    f->sp = f->ptr + STACK;
    f->stop = 0;
#ifdef _WIN32
    f->thread = CreateThread(NULL, 2*STACK, worker, f, 0, NULL);
    int error = !f->thread;
#else
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setstacksize(&attr,2*STACK);
    int error = pthread_create(&f->thread,&attr,worker,f);
    pthread_attr_destroy(&attr);
#endif
    if (error) wasm_rt_trap(WASM_RT_TRAP_EXHAUSTION);
    f->live = 1;
    return id;
}
u32 w2c_host_fiber_current(Console *c) { return c->current; }
void w2c_host_fiber_switch(Console *c,u32 id) {
    if (id >= MAX_FIBERS || (id && !c->fibers[id].live)) wasm_rt_trap(WASM_RT_TRAP_UNREACHABLE);
    enter(&c->mutex);
    Fiber *from = &c->fibers[c->current];
    relinquish(c,id);
    await_turn(from);
    leave(&c->mutex);
    if (c->error[0]) wasm_rt_trap(WASM_RT_TRAP_UNREACHABLE);
}
static void join_fiber(Console *c, Fiber *f) {
    enter(&c->mutex);
    f->stop = 1;
    wake(&f->ready);
    leave(&c->mutex);
#ifdef _WIN32
    WaitForSingleObject(f->thread,INFINITE);
    CloseHandle(f->thread);
#else
    pthread_join(f->thread,NULL);
#endif
    f->live = 0;
}
void w2c_host_fiber_delete(Console *c, u32 id) {
    if (!id || id >= MAX_FIBERS || !c->fibers[id].live || id == c->current) wasm_rt_trap(WASM_RT_TRAP_UNREACHABLE);
    Fiber *f = &c->fibers[id];
    join_fiber(c,f);
    w2c_vd_free(&c->v,f->ptr);
}
void w2c_host_log(Console *c,u32 p,u32 fatal) {
    if (fatal && p < c->v.w2c_memory.size - sizeof c->error) fail(c,(char *)memory(c)+p);
}
u32 w2c_wasi__snapshot__preview1_poll_oneoff(struct w2c_wasi__snapshot__preview1 *w,u32 a,u32 b,u32 d,u32 e) {
    return 52; // NOSYS. The guest clock comes from hw_step.
}

#define GUARD(c) wasm_rt_trap_t trap = VD_TRY(); \
    if (trap) { fail(c,wasm_rt_strerror(trap)); return 0; }
#include "local.inc"
Console *console_new(void) {
    Console *c = calloc(1,sizeof *c);
    if (!c) return NULL;
    lock(&c->mutex);
    for(int i=0;i<MAX_FIBERS;i++) {
        c->fibers[i].owner = c;
        init_cv(&c->fibers[i].ready);
    }
    wasm_rt_init();
    wasm_rt_trap_t trap = VD_TRY();
    if (!trap) wasm2c_vd_instantiate(&c->v,c,NULL);
    else fail(c,wasm_rt_strerror(trap));
    return c;
}
void console_destroy(Console *c) {
    if (!c) return;
    release_group(c);
    if (c->started && !c->error[0] && !VD_TRY()) w2c_vd_hw_shutdown(&c->v);
    for (int i=1; i<MAX_FIBERS; i++) if(c->fibers[i].live) join_fiber(c,&c->fibers[i]);
#ifdef _WIN32
    DeleteCriticalSection(&c->mutex);
#else
    for (int i=0; i<MAX_FIBERS; i++) pthread_cond_destroy(&c->fibers[i].ready);
    pthread_mutex_destroy(&c->mutex);
#endif
    wasm2c_vd_free(&c->v);
    wasm_rt_free();
    free(c);
}
const char *console_error(Console *c) { return c ? c->error : "Console allocation failed"; }
int console_boot(Console *c,const void *rom,int size,const void *save,int bytes) {
    if (!c || c->error[0] || c->started || !rom || (bytes && bytes!=8192)) return 0;
    // The tagged importer's normalized iQue cartridge has a VDX1 directory
    // appended to the original file. Keep allocations bounded on phones.
    if (size!=33554432 && (size<16777216 || size>100663296 ||
            memcmp((const char *)rom+0x1f8,"VDX1",4))) return 0;
    GUARD(c)
    // Advance RTC time from hardware ticks, using the same baseline as the
    // uninterrupted campaign recording. Avoid platform-dependent RNG seeds.
    memory(c)[*w2c_vd_hw_fixed_clock(&c->v)] = 1;
    u32 p = w2c_vd_malloc(&c->v,size);
    c->audio = w2c_vd_malloc(&c->v,4096*4);
    if (!p || !c->audio) { fail(c,"Not enough memory for game"); return 0; }
    memcpy(memory(c)+p,rom,size);
    if (bytes) memcpy(memory(c)+c->audio,save,bytes);
    if (w2c_vd_hw_save_set(&c->v,c->audio,bytes) || w2c_vd_hw_boot(&c->v,p,size)) {
        fail(c,"Invalid cartridge or save"); return 0;
    }
    c->started = 1;
    return 1;
}
int console_start(Console *c,int file,int character,int mode) {
    if (!c || !c->started || c->error[0]) return 0;
    GUARD(c)
    int status = mode == 2 ? w2c_vd_core_start_minigames(&c->v) : w2c_vd_core_start(&c->v,file,character & 1,mode);
    if (status) return 0;
    w2c_vd_deluxe_reset(&c->v,mode != 2 && (character & 16));
    if (mode!=2 && (character & 2)) return start_session(c,COOP_CAMPAIGN,2,!!(character & 16),file);
    memcpy(memory(c),memory(c)+*w2c_vd_hw_low_memory(&c->v),0x8040);
    return 1;
}
int console_check_course(Console *c,int world,int course) {
    static const int counts[8]={9,10,10,11,11,12,11,12};
    if (!c || !c->started || c->error[0] || world<0 || world>=8 || course<0 || course>=counts[world]) return 0;
    GUARD(c)
    if (w2c_vd_state_turn(&c->v)!=0) return 0;
    // Same course selector as the Windows offline test. The first stage
    // follows the normal map entry so the verifier checks both routes.
    if (world || course) {
        int32_t choice[5]={world,course,0,-1,-1};
        memcpy(memory(c)+*w2c_vd_hw_level_override(&c->v),choice,sizeof choice);
    }
    // Skip the same 554 raster passes as the independent sweep. Never
    // suppress captured displays, which the console itself reads back.
    c->check_lead_in=555;
    return 1;
}
int console_step(Console *c,int pad,int x,int y) {
    if (!c || !c->started || c->error[0]) return 0;
    GUARD(c)
    if (c->players) return 0;
    if (c->check_lead_in) memory(c)[*w2c_vd_hw_no_draw(&c->v)] = --c->check_lead_in != 0;
    w2c_vd_hw_step(&c->v,pad,x,y);
    return finish_frame(c);
}
const char *console_state(Console *c) {
    if (!c || !c->started || c->error[0]) return NULL;
    GUARD(c)
    return (const char *)memory(c) + w2c_vd_hw_state_json(&c->v);
}
int console_audio(Console *c,const int16_t **samples) {
    *samples = (const int16_t *)(memory(c)+c->audio);
    return c->frames;
}
void console_image(Console *c,void *rgba) {
    u8 *mem = memory(c), *src = mem + *w2c_vd_hw_screen(&c->v);
    int first = mem[*w2c_vd_hw_top_is_main(&c->v)] ? 0 : 1;
    memcpy(rgba,src+SCREEN_BYTES*first,SCREEN_BYTES);
    memcpy((u8 *)rgba+SCREEN_BYTES,src+SCREEN_BYTES*(1-first),SCREEN_BYTES);
}
void console_save(Console *c,void *save) {
    memcpy(save,memory(c)+w2c_vd_hw_save_get(&c->v,0),8192);
}
