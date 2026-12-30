// Mobile process runtime for native actor kinds that need neither model
// heaps nor entry archives. Objects live in aligned storage at host width.
#include "components.h"
#include "newer_strike.h"
#include "autoload_2/process_create_delete.h"
#include "autoload_2/process_kinds.h"
#include "autoload_2/vector_arithmetic.h"
#include "main/process_lists.h"
#include "main/second_startup_screen.h"
#include "main/course_table.h"
#include "main/slot_players.h"
#include "ov000/world_object.h"
#include "ov010/countdown_timer.h"
#include <stdlib.h>
#include <string.h>

void *hw_running_object;
s32 gLoopProcNumber;
extern s32 gNextProcessId;
ObjectLink *gCurrentObject;
u8 gUnwrittenExecuteGateFlag, gExecuteBlockedMask, gDrawBlockedMask;
Vector *gStartPosition;
Rotation *gStartRotation;
s8 *gStartOwnerSlot;
s32 *gStartScale;
KindTableRecord **gKindRecordsByNumber;

#include "actor_methods.inc"

// DS member function encodings in process_member_function_pointers.cpp
// depend on a 32-bit vtable stride. Let the target C++ ABI encode them.
s32 Process::RunExecutePass() {
    return RunGatedPass(&Process::AdvanceOnExecute, &Process::TryPassExecuteGate, &Process::ProcessExecuteResult);
}

s32 Process::RunDrawPass() {
    return RunGatedPass(&Process::DrawObject, &Process::TryPassDrawGate, &Process::ProcessDrawResult);
}

ObjectTree gConnectTree(&Process::AdvanceListMembership);
ObjectPassList gCreateList(&Process::RunCreatePass);
ObjectPassList gExecuteList(&Process::RunExecutePass);
ObjectPassList gDrawList(&Process::RunDrawPass);
ObjectPassList gDeleteList(&Process::RunDeletePass);
ObjectIdList gObjectIdLists[8];

namespace {
constexpr unsigned count = 16;
struct Cell {
    alignas(CountdownTimer) u8 data[sizeof(CountdownTimer)];
    bool occupied;
};
Cell pool[count];
unsigned live;
KindTableRecord timer;
KindTableRecord *records[PROCESS_KIND_COUNTDOWN_TIMER + 1];

void begin() {
    // Cross-check images have no CRT to invoke global constructors.
    gConnectTree = ObjectTree(&Process::AdvanceListMembership);
    gCreateList = ObjectPassList(&Process::RunCreatePass);
    gExecuteList = ObjectPassList(&Process::RunExecutePass);
    gDrawList = ObjectPassList(&Process::RunDrawPass);
    gDeleteList = ObjectPassList(&Process::RunDeletePass);
    timer.mKind = gCountdownTimerRecord.mKind;
    records[PROCESS_KIND_COUNTDOWN_TIMER] = &timer;
    gKindRecordsByNumber = records;
    gLoopProcNumber = 0;
    gExecuteBlockedMask = gDrawBlockedMask = gUnwrittenExecuteGateFlag = 0;
}
}

void *Process::operator new(__SIZE_TYPE__ size) {
    if (size <= sizeof(pool[0].data)) {
        for (Cell &cell : pool) {
            if (!cell.occupied) {
                cell.occupied = true;
                ++live;
                return memset(cell.data, 0, size);
            }
        }
    }
    // All admitted factories are checked before dispatch.
    abort();
}

void Process::operator delete(void *p) {
    for (Cell &cell : pool) {
        if (cell.data == p && cell.occupied) {
            cell.occupied = false;
            --live;
            return;
        }
    }
    abort();
}

// Models require the unported expandable and frame heaps.
BOOL Process::TryCreateExactHeap(u32, Heap *) { return FALSE; }
BOOL Process::TryCreateFittedHeap(u32, Heap *) { return FALSE; }

uint32_t vd_countdown_create(uint32_t parent, uint32_t parameter, int owner, int32_t x, int32_t y) {
    if (live == count || owner < -1 || owner > 3) return 0;
    if (!live) begin();
    Process *root = parent ? FindObjectById(parent) : nullptr;
    if (parent && (!root || root->mEndRequested || root->mLifecycleState == PROCESS_LIFECYCLE_STATE_IN_DELETE_LIST))
        return 0;
    Vector position(x, y, 0);
    s8 seat = owner;
    gStartPosition = &position;
    gStartOwnerSlot = &seat;
    Process *p = parent ? CreateChildProcessOfKind(PROCESS_KIND_COUNTDOWN_TIMER, root, parameter, 2)
                        : CreateRootProcessOfKind(PROCESS_KIND_COUNTDOWN_TIMER, parameter, 2);
    gStartPosition = nullptr;
    gStartOwnerSlot = nullptr;
    return p ? p->mId : 0;
}

int vd_countdown_read(uint32_t id, VDCountdown *out) {
    if (!id || !out || !live) return 0;
    auto p = FindObjectById<CountdownTimer>(id);
    if (!p || p->mKindNumber != PROCESS_KIND_COUNTDOWN_TIMER) return 0;
    Process *parent = p->GetParent();
    *out = {(u32)(parent ? parent->mId : 0), p->mCreationParam, p->mTimer,
            p->mLifecycleState, p->mOwnerSlot, p->mPos.x, p->mPos.y};
    return 1;
}

int vd_actor_end(uint32_t id) {
    Process *p = live && id ? FindObjectById(id) : nullptr;
    if (!p || p->mEndRequested || p->mLifecycleState == PROCESS_LIFECYCLE_STATE_IN_DELETE_LIST) return 0;
    p->RequestEnd();
    return 1;
}

uint32_t vd_actors_step(uint8_t block_execute, uint8_t block_draw) {
    if (!live) return 0;
    gExecuteBlockedMask = block_execute;
    gDrawBlockedMask = block_draw;
    UpdateObjectLists();
    return live;
}

void vd_actors_clear() {
    // End requests propagate to descendants in the connection pass. A
    // parent cannot finish deleting until its last child is unlinked.
    for (auto child = gConnectTree.mRootLink; child; child = child->mNextSibling)
        child->mOwner->RequestEnd();
    while (live) vd_actors_step(255, 255);
    memset(gTileStrikeEntries, 0, sizeof gTileStrikeEntries);
}

int vd_course_counted_strike(uint32_t column, uint32_t row, const VDTerrainState *state, uint32_t *result) {
    u32 flags;
    if (!result || !vd_course_tile_flags(vd_course_map_cell(column, row), state, &flags) ||
        !(flags & 0x100000)) return 0;
    u16 tile;
    u32 code;
    if (!newer::brick_strike(flags, gStrikeTileValuesKind1, gStrikeObjectCodesKind1, tile, &code) || code != 4)
        return 0;
    *result = AddStrikeAtTile(column << 16, -(s32)(row << 16));
    return 1;
}
