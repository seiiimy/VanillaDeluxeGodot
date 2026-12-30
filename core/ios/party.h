#pragma once
#include "components.h"

// Private, same-process state for one corrected controller frame.
// Never read these bytes from the network or a save file.
struct PartySnapshot {
    uint8_t history[768];
    uint8_t hardware[9];
};
void party_save(PartySnapshot &out);
void party_restore(const PartySnapshot &in);
void frame_save_pad(PartySnapshot &out);
void frame_restore_pad(const PartySnapshot &in);

void party_reset();
void party_latch(const VDPad *pads, unsigned players, unsigned layouts);
