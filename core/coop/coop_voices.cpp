// The voices of both brothers. The original loads those of the one who plays, and its sound memory has no room for more in many
// levels: the other one was silent in co-op. Here all four sets lie in a memory of their own and stay there from the first level on.
#include "coop.h"
#include "types.h"
#include "sound_archive_load.h"
#include "sound_archive_item_loading.h"
#include "main/sound_ids.h"
#include "main/sound_requests.h"
#include "main/frame_counter.h"
#include "autoload_3/sound_player_state_and_kind_records.h"

enum { MARIO = 47, LUIGI = 48, MARIO_COMMON = 51, LUIGI_COMMON = 52 };  // groups of the sound archive

static u32 sRoom[0x38000 / 4];
static NNSSndHeap *sVoices;

void coop_voices_reset(void) { sVoices = NULL; }

int coop_voices(void) {
    if (!coop_campaign()) return 0;
    if (sVoices == NULL) sVoices = NNS_SndHeapCreate(sRoom, sizeof sRoom);
    if (sVoices == NULL) return 0;
    static const s32 kSets[] = {MARIO_COMMON, LUIGI_COMMON, MARIO, LUIGI};
    BOOL all = TRUE;
    for (s32 set : kSets) all &= NNS_SndArcLoadGroup(set, sVoices) != 0;  // what is there already is only connected again
    return all;
}

// ---------------------------------------------------------------- the Toads
// Nobody recorded a Toad for this game. With the player's own Wii U files the display has their voices (scripts/core/suit_voice.gd),
// else a Toad has the voice of a brother, but higher.
int coop_voice_pitch;
int coop_voice_tracks = 0xffff, coop_voice_silent;

// Some sounds are a voice and something else together, each on tracks of its own: bells and "Here we go!" when a level is entered, the bang of the
// cannons, the growing of the Mega Mushroom. tracks: those of the voice, 0 = the whole sound is the voice
enum Voice { NONE, JUMP, JUMP_HIGH, WALL_JUMP, GOAL, SHOCK, BURNS, LETS_GO, CLIMBS, SLIPS, HOLDS, CANNON, ENTERS, EATEN, TEETERS, PIPE, GROWS, IN_SNOW };
static const struct { uint16_t mario, luigi; uint8_t voice, tracks; } kVoices[] = {
    {SE_VOC_MA_THROW, SE_VOC_LU_THROW, JUMP}, {SE_VOC_MA_THROW_1, SE_VOC_LU_THROW_1, JUMP}, {SE_VOC_MA_JUMP_03, SE_VOC_LU_JUMP_03, JUMP_HIGH},
    {SE_PLY_KABE_KICK, SE_PLY_KABE_KICK_L, WALL_JUMP}, {SE_PLY_KABE_KICK_1, SE_PLY_KABE_KICK_L_1, WALL_JUMP}, {SE_PLY_KABE_KICK_2, SE_PLY_KABE_KICK_L_2, WALL_JUMP},
    {SE_VOC_MA_WIN, SE_VOC_LU_WIN, GOAL}, {SE_VOC_BIRI, SE_VOC_BIRI_L, SHOCK}, {SE_PLY_BURN_DOWN, SE_PLY_BURN_DOWN_L, BURNS}, {SE_VOC_MA_WOOO, SE_VOC_LU_WOOO, LETS_GO},
    {SE_VOC_MA_CLIMB, SE_VOC_LU_CLIMB, CLIMBS}, {SE_VOC_MA_HOH, SE_VOC_LU_HOH, SLIPS}, {SE_VOC_MA_DANGLE, SE_VOC_LU_DANGLE, HOLDS},
    {SE_PLY_WDOKAN_SHOT, SE_PLY_WDOKAN_SHOT_L, PIPE, 1 << 1}, {SE_PLY_CANNON_SHOT, SE_PLY_CANNON_SHOT_L, CANNON, 1 << 1}, {SE_VOC_MA_OTOTO, SE_VOC_LU_OTOTO, TEETERS},
    {SE_PLY_CHANGE_BIGGEST, SE_PLY_CHANGE_BIGGEST_L, GROWS, 1 << 4}, {SE_VOC_MA_BURIED_IN_SNOW, SE_VOC_LU_BURIED_IN_SNOW, IN_SNOW},
    {SE_VOC_BAKU_EATEN, SE_VOC_BAKU_EATEN_L, EATEN}, {SE_SYS_COURSE_IN, SE_SYS_COURSE_IN_L, ENTERS, 1 << 2}};
enum { TOLD = 8, FRESH = 30 };
static struct { u32 steps; s32 next; struct { s32 what; u32 step; } told[TOLD]; } sTold;

static s32 toad_of(int slot) { return !coop_campaign() ? solo_look : coop_look(slot); }   // as the picture has it, see SlotPlayer::Draw

extern u16 gCurrentKind;
void coop_voices_card(void);
void coop_voice_step(void) {
    sTold.steps++;
    if (gCurrentKind == 13) coop_voices_card();
}

void coop_voice_over(void) { coop_voice_pitch = 0, coop_voice_tracks = 0xffff, coop_voice_silent = 0; }

// 1: nothing of this sound is to be played, the display has the Toad's own voice for it
int coop_voice(int slot, uint32_t sound) {
    coop_voice_over();
    const s32 toad = toad_of(slot);
    if (toad == 0) return 0;
    s32 voice = NONE, tracks = 0;
    for (auto &v : kVoices)
        if (v.mario == sound || v.luigi == sound) voice = v.voice, tracks = v.tracks;
    if (voice == NONE) return 0;
    sTold.told[sTold.next].what = voice | toad << 8 | slot << 16;
    sTold.told[sTold.next].step = sTold.steps;
    sTold.next = (sTold.next + 1) % TOLD;
    if (tracks != 0) coop_voice_tracks = tracks;
    if (toad_quiet) {
        coop_voice_silent = tracks;
        return tracks == 0;
    }
    coop_voice_pitch = toad == 1 ? 5 * 64 : 4 * 64;
    return 0;
}

void coop_voice_start(int slot, uint32_t sound, const void *position) {
    const s32 kept = gSoundCharacterIndex;
    if (coop_campaign()) gSoundCharacterIndex = coop_who[slot & 3] != 0 ? GetSlotCharacter(slot) & 1 : slot & 1;      // the body he has in this level
    if (!coop_voice(slot, sound)) StartSoundId(sound, (Vector *) position);
    gSoundCharacterIndex = kept, coop_voice_over();
}

// The first one says "Here we go!" when a level is entered. The others were silent: they answer as soon as the level is there, one after the other, once
// for each card of a level and not behind every door (two wishes of 1 Jan 2027)
static s32 sAnswers;
void coop_voices_card(void) { sAnswers = 1; }
void coop_voices_start(int slot, int frame, const void *position) {
    enum { FROM = 50, EACH = 24 };
    if (sAnswers == 0 || !coop_campaign() || frame < FROM) return;
    if (frame > FROM + EACH * COOP_MAX_PLAYERS) { sAnswers = 0; return; }
    if (slot > 0 && frame == FROM + EACH * (slot - 1)) coop_voice_start(slot, (coop_figure(slot) & 1) != 0 ? SE_VOC_LU_WOOO : SE_VOC_MA_WOOO, position);
}

int coop_voice_list(int32_t *out, int max) {
    int n = 0;
    for (auto &t : sTold.told)
        if (t.what != 0 && sTold.steps - t.step < FRESH && n < max) out[n * 2] = t.what, out[n * 2 + 1] = (s32) (sTold.steps - t.step), n++;
    return n;
}
