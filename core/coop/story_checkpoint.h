#pragma once
#include "story_progress.h"
#include "story_resume.h"
#include "main/save_blocks.h"
#include "platform.h"
#include "coop.h"
#include "deluxe.h"
#include "newer.h"
#include "visit.h"

namespace Story {
// Network rooms deliver the confirmed snapshot to every profile. A solo
// continuation uses the game's mirrored DS writer on its independent chip.
// In either case the host only receives writes after rollback confirmation.
inline void visit_map(const SlotSaveBlock &slot) {
    if (visit_on && visit_event()) visit_snapshot(&slot, newer::enabled() ? 3 : deluxe_on ? 2 : 1);
}
inline void checkpoint(SlotSaveBlock &slot) {
    visit_map(slot);
    if (core_story_resume()) {
        if (gSaveCache.mSlotIndexBlock.mSlotIndex != 0 || !(slot.mWrittenBits & 1)) return;
        TryWriteMarkedSlotSaveBlock(0, &slot);
    } else if (coop_campaign()) {
        publish(hw_save, hw_save_writes, &slot);
    }
}
}
