#pragma once

// The patched archive reserves three file slots for a room's sequence,
// sample archive and instrument bank. Resolve the IDs from the current SDAT.
// Store offsets into the player's mount, never pointers to the source bytes.
struct RoomAudio {
    const NNSSndArc *archive;
    struct Part { unsigned id, start, length, capacity; } parts[3];
    int room, sequence, set;
    bool tempo;
};
static RoomAudio audio;

void leave_sound_room() { audio = {}; }

static bool sound_parts(RoomAudio &next) {
    next.archive = static_cast<const NNSSndArc *>(NNS_SndArcGetCurrent());
    if (!next.archive || !next.archive->mInfo || !next.archive->mFat) return false;
    const auto *seq = static_cast<const u16 *>(NNS_SndArcGetSeqInfo(next.sequence));
    if (!seq) return false;
    const auto *bank = static_cast<const u16 *>(NNS_SndArcGetBankInfo(seq[2]));
    if (!bank || bank[2] == 0xffff) return false;
    const auto *waves = static_cast<const u16 *>(NNS_SndArcGetWaveArcInfo(bank[2]));
    if (!waves) return false;
    const u16 *info[] = {seq,waves,bank};
    const unsigned magic[] = {0x51455353,0x52415753,0x4b4e4253};
    const unsigned fat = word(0x48), bytes = word(0x4c);
    if (bytes > hw_rom_size || fat > hw_rom_size - bytes) return false;
    for (int i=0; i<3; ++i) {
        auto &part = next.parts[i];
        part.id = info[i][0] | (unsigned(info[i][1] & 255)<<16);
        part.capacity = NNS_SndArcGetFileSize(part.id);
        const unsigned file = 2756 + 3*(next.set-1) + i;
        if (file >= bytes/8) return false;
        part.start = word(fat + 8*file);
        const unsigned end = word(fat + 8*file + 4);
        if (end > hw_rom_size || part.start >= end || end-part.start < 16) return false;
        part.length = end-part.start;
        if (word(part.start) != magic[i] || word(part.start+8) != part.length ||
            part.length > part.capacity) return false;
    }
    return true;
}

bool enter_sound_room(int room, int sequence) {
    RoomAudio next = {};
    if (room >= 0 && room < 255 && (sequence == 81 || sequence == 82 || sequence == 99)) {
        next.room = room;
        next.sequence = sequence;
        next.set = s.soundRooms[room].set;
        next.tempo = s.soundRooms[room].tempo;
        if (next.set && !sound_parts(next)) next = {};
    }
    const bool changed = next.set != audio.set || (next.set && next.sequence != audio.sequence);
    if (audio.tempo && !next.tempo && gTimeRemaining > 100*Unit) TrySetTempoRatio(0x100);
    audio = next;
    return changed;
}

extern "C" int newer_read_sound_file(u32 id, void *buffer, u32 bytes, u32 offset, u32 capacity) {
    if (!audio.set || !buffer || offset > capacity || bytes > capacity-offset ||
        NNS_SndArcGetCurrent() != audio.archive || !layout119()) return 0;
    for (const auto &part : audio.parts) {
        if (id != part.id || capacity != part.capacity) continue;
        if (part.start > hw_rom_size || part.length > hw_rom_size-part.start) return 0;
        auto *dst = static_cast<u8 *>(buffer);
        unsigned i=0;
        for (; i<bytes && offset+i<part.length; ++i) dst[i] = hw_rom[part.start+offset+i];
        for (; i<bytes; ++i) dst[i] = 0;
        return 1;
    }
    return 0;
}

// A room that follows its riders keeps its own tempo in a course that starts
// below the hurry-up limit. Otherwise the game and the room would replace each
// other's tempo on every step, and the restarted jingle would mute the music.
bool room_sets_tempo() {
    return audio.tempo && (gCourseTables[0].mRecord->mStartTime < 100 || gTimeRemaining > 100*Unit);
}

static void step_room_tempo() {
    if (!room_sets_tempo() || (gCourseEndFlags & COURSE_END_SLOT_BITS)) return;
    // Use the fastest active rider in the room, independent of whose view
    // the machine displays. Leave the game's hurry-up tempo in control.
    int speed = -1;
    for (int i=0; i<players(); ++i) {
        auto *p = GetObjectBySlot(i);
        if (!p || !coop_player_plays(p) || p->mContainingRectId != audio.room) continue;
        const int vx = p->mVelocity.x / 256;
        const int magnitude = vx < 0 ? -vx : vx;
        if (magnitude > speed) speed = magnitude;
    }
    if (speed >= 0) TrySetTempoRatio(0xf0 + speed);
}
