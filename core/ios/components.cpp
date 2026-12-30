#include "components.h"
#include "../coop/newer_cart.h"
#include "../coop/story_progress.h"
#include "../ext/campaign_archive.h"

uint32_t vd_apply_patch(const uint8_t *base, uint32_t base_size,
                        const uint8_t *patch, uint32_t patch_size,
                        uint8_t *out, uint32_t room) {
    if (!base || !base_size || base_size > vd_delta::Limit ||
        !patch || !patch_size || patch_size > vd_delta::Limit) return 0;
    vd_delta::Input blob{patch, patch_size};
    vd_archive::Offline archive;
    if (patch_size >= 2 && patch[0] == '7' && patch[1] == 'z' && !archive.open(blob)) return 0;
    if (!out || room > vd_delta::Limit) room = vd_delta::Limit;
    return vd_delta::unpack({base, base_size}, blob, out, room);
}

uint32_t vd_cart_tick(VDRiders *state, unsigned held, unsigned seats, unsigned flags) {
    if (!state) return 0;
    newer::Riders r{state->previous, state->owner, state->next, state->shortened != 0};
    if (flags & VD_LANDED) r.land();
    uint32_t action = r.press(held & 15, seats & 15, flags & VD_CAN_JUMP);
    if (r.released(held)) action |= VD_SHORT_JUMP;
    *state = {(uint8_t)r.previous, (uint8_t)r.owner, (uint8_t)r.next, (uint8_t)r.shortened};
    return action;
}

void vd_story_begin(uint8_t *save, uint32_t size) {
    if (save && size >= Story::BASE + Story::STRIDE) Story::begin(save);
}
void vd_story_credit(uint8_t *save, uint32_t size, unsigned world, unsigned course,
                     unsigned coins, unsigned secret) {
    if (save && size >= Story::BASE + Story::STRIDE)
        Story::earn(save, world, course, coins, secret != 0);
}
