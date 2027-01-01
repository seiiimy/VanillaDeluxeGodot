// Starts the game on the world map (an empty file with the opening, if asked), without the title and the file menu, and gives the screen back when the
// player leaves for the title. It calls the same game functions as the game's start-up screen and title menu.
#include "platform.h"
#include "story_resume.h"
#include "visit.h"
#include "coop.h"
#include "types.h"
#include "registers.h"
#include "wireless_system_commands.h"
#include "autoload_3/course_and_remembered_game_state.h"
#include "autoload_3/root_list_and_random_state.h"
#include "autoload_3/sleep_and_startup_state.h"
#include "main/common.h"
#include "main/connection_callback_queue.h"
#include "main/display_and_geometry_init.h"
#include "main/remembered_game_state.h"
#include "autoload_2/object_lists.h"
#include "main/halt_screen_and_irq_wait.h"
#include "main/save_blocks.h"
#include "main/screen_transition_process.h"
#include "main/sound_requests.h"
#include "main/wireless_connection_stages.h"
#include "ov000/camera_process.h"
#include "ov000/tile_contact_find.h"
#include "main/file_slot.h"
#include "main/set_next_and_loaded_object_id.h"
#include "ov000/course_scene.h"
#include "ov000/world_object.h"
#include "autoload_3/sound_request_state_and_build_time_text.h"
#include "sequence_archive_slot_control.h"
extern u8 gIsChoicePanelStarted, gIsMapPaused;  // ov008: saving is open on the map (after the last castle), the map stands still

enum { KIND_TITLE = 4, KIND_MAP = 9, KIND_SAVE_MESSAGE = 11 };
// The values the game itself leaves for main() when it resets: go to the title at once, without the logo screens, and the
// second program on the card, the minigames.
enum { RESET_TO_TITLE = 0x100, RESET_TO_MINIGAMES = 0x10101 };
enum { TITLE_IS_OPENING = 1 };  // the parameter of the title scene with which it plays the opening and goes on to the map

static BOOL sActive;   // this game was started by core_start
static BOOL sStoryResume;
static BOOL sPending;  // the first scene is still to come
static BOOL sLeft;
static s32 sFile, sCharacter, sNew, sOpening;
int solo_look;  // see coop.h. Part of the game's memory, so save states and going back keep it
static BOOL sOpeningRuns;  // the scene that was made last is the opening, also after the file menu of the original
static s32 sMinigames;  // 1 = started with the minigames, 2 = their list was shown

extern "C" {

void (*core_title_hook)(void);

static int start(u32 value) {
    if (hw_rom == NULL) return 2;
    if (hw_frame != 0 || !game_is_booted()) {
        hw_shutdown();
        int error = hw_boot(hw_rom, hw_rom_size);
        if (error != 0) return 0x100 + error;
    }
    SYSTEM_WORK_PTR->mUnk_020 = value;
    sStoryResume = FALSE;
    sActive = TRUE;
    sPending = value == RESET_TO_TITLE;
    sLeft = FALSE;
    sMinigames = 0;
    solo_look = 0;
    return 0;
}

int core_start(int file, int character, int mode) {
    const bool resume = (mode & CORE_START_STORY) != 0;
    if (resume && (file != 0 || (mode & CORE_START_NEW))) return 1;
    mode &= ~CORE_START_STORY;
    if (file < 0 || file > 2 || character < 0 || character > 3 || mode < 0 || mode > 3) return 1;
    int error = start(RESET_TO_TITLE);
    sStoryResume = !error && resume;
    sFile = file;
    sCharacter = character > 1 ? 0 : character;      // 2 and 3: the Toads have the movements of Mario
    solo_look = character > 1 ? character - 1 : 0;
    sNew = (mode & CORE_START_NEW) != 0;
    sOpening = (mode & CORE_START_OPENING) != 0;
    return error;
}

int core_start_minigames(void) {
    const int error = start(RESET_TO_MINIGAMES);
    sMinigames = 1;
    return error;
}

static void leave(void) {
    if (sLeft) return;
    sLeft = TRUE;
    if (core_title_hook != NULL) core_title_hook();
}

int start_takes_reset(void) {
    if (!sActive || (SYSTEM_WORK_PTR->mUnk_020 & 0xf) != 0) return FALSE;  // the last digit is main()'s choice of program
    leave();
    return TRUE;
}

int core_left(void) { return sLeft; }

int core_story_resume(void) { return sActive && !sLeft && sStoryResume; }

void start_reset(void) { sStoryResume = sActive = sPending = sLeft = sOpeningRuns = FALSE; }

int start_in_opening(void) { return sOpeningRuns; }

}  // extern "C"

// As StartupScreen::RefreshResultMasks: reads all five parts of the save memory and creates the ones that were never
// written. Returns the argument for the message scene, 0 = everything is fine.
static u32 check_save(void) {
    u32 broken = 0, unreadable = 0, unwritable = 0;
    for (u32 i = 0; i < 5; i++) {
        s32 result = i < 3    ? StoreIndexAndReadSlotSaveBlock(i, &gSaveCache)
                     : i == 3 ? ReadValueTableBlock(&gSaveCache.mValueTableBlock)
                              : ReadSlotIndexBlock(&gSaveCache.mSlotIndexBlock);
        u32 bit = 0x100 << i;
        if (result == 0) continue;
        if (result == BACKUP_READ_RESULT_RESET_AND_WRITE) {
            u32 done = i < 3    ? TryResetAndWriteSlotSaveBlock(i, &gSaveCache)
                       : i == 3 ? TryResetAndWriteMarkedValueTable()
                                : TryResetAndWriteMarkedSlotIndex();
            if (done == 0) unwritable |= bit;
        } else if (result == 2) {
            broken |= bit;
        } else {
            unreadable |= bit;
        }
    }
    if (unreadable != 0) return 6;
    if (unwritable != 0) return 8;
    if (broken != 0) return broken | ((broken & 0x1000) != 0 ? 7 : 5);
    return 0;
}

// A new save memory gets its parts here when the game starts with the minigames.
extern "C" void start_make_save(void) {
    if (sActive) check_save();
}

// The first page of the minigames (one console or several) was already answered in the menu. 1 = go on to the list, 2 = the
// player came back from the list: the menu takes over, 0 = the page is shown as in the original.
extern "C" int start_minigames_page(void) {
    if (!sActive || sMinigames == 0) return 0;
    if (sMinigames++ == 1) return 1;
    leave();
    return 2;
}

static u32 sOptions;
static u32 sWish, sWishHeld, sWishFor;  // what our menu asks for: 1 back to the map, 2 save, 3 save by itself on the map. How long it has waited for its moment
static u32 sSaves;
static s32 sCalm;                       // so many steps the progress has not changed on the map
static u32 sWho, sWhoFor;               // another character for the one who plays alone: 1 + (0 Mario, 1 Luigi, 2 and 3 the Toads)
enum { WISH_WAITS = 180 };

void start_options(uint32_t pad_bits) {
    if ((pad_bits & 0x10000) != 0) sOptions = pad_bits;
    const u32 wish = pad_bits >> 20 & 3;
    if (wish != 0 && wish != sWishHeld) sWish = wish, sWishFor = 0, sCalm = 0;
    sWishHeld = wish;
    if (!visit_on && (pad_bits >> 22 & 1) != 0) sWho = 1 + (pad_bits >> 23 & 3), sWhoFor = 0;       // in an open game these bits are VISIT_WHO
}

// What the pause menu of a level and the menu of the map offer at this moment, by the rules of the game: 1 = back to the map (only
// from a finished level), 2 = saving (only after the last castle).
uint32_t start_menu_may(void) {
    if (gLinkSessionKind != 0) return 0;
    if (gCurrentKind == 3) return gMenuSecondRowEnabled != 0 ? 1 : 0;
    return gCurrentKind == KIND_MAP && gIsChoicePanelStarted != 0 ? 2 : 0;
}
uint32_t start_menu_saves(void) { return sSaves; }

// The DS asks for the first time at the first tower, and who closed the window before it began anew each time (report of 30 Dec: "the sixth time").
// So the map saves by itself, exactly the same block as its own Save. After a level the progress goes on changing for three to four seconds, while the
// path opens: it is written when it has not changed for half a second. Into the save chip and not only into the file: after a Game Over the game
// reads it from there
enum { CALM = 30 };
static SlotSaveBlock sLast;
static void do_auto_save(void) {
    if (gCurrentKind != KIND_MAP || gLinkSessionKind != 0) {
        sWish = 0;
        return;
    }
    const SlotSaveBlock &now = gSaveCache;
    if (__builtin_memcmp(&sLast, &now, sizeof sLast) != 0) {
        __builtin_memcpy(&sLast, &now, sizeof sLast);
        sCalm = 0;
        return;
    }
    if (++sCalm != CALM) return;      // once for every change, and on as long as he is on the map
    TryWriteMarkedSlotSaveBlockWrapper(gSaveCache.mSlotIndexBlock.mSlotIndex, &gSaveCache);
    __builtin_memcpy(&sLast, &now, sizeof sLast);      // writing marks the block as written
}

static void do_wish(void) {
    if (sWish == 0) return;
    if (sWish == 3) {
        do_auto_save();
        return;
    }
    if (++sWishFor > WISH_WAITS || (sWish & start_menu_may()) == 0) {
        sWish = 0;
        return;
    }
    if (sWish == 1) {
        // The same moment in which the original opens its menu, and the same as its row does
        if (gCourseGateFlags != 0 || gFadeOutRequestedSlotBits != 0 || gMenuOpen != 0) return;
        gSoundRequestBlockFlags |= 2;
        gExecuteBlockedMask |= 0x80;
        SetCurrentSeqPaused(1);
        RequestFadeOutByFlags(4);
    } else {
        if (gIsMapPaused != 0) return;
        if (TryWriteMarkedSlotSaveBlockWrapper(gSaveCache.mSlotIndexBlock.mSlotIndex, &gSaveCache) != 0) sSaves++;
        else RequestSaveResetSceneAndClearFlag(0xf);
    }
    sWish = 0;
}

// Only on the map, where he turns into the other one as soon as he stands still: everything else asks who plays when it begins
static void do_who(void) {
    if (sWho == 0) return;
    if (++sWhoFor > WISH_WAITS || gLinkSessionKind != 0 || coop_campaign()) {
        sWho = 0;
        return;
    }
    if (gCurrentKind != KIND_MAP || gIsMapPaused != 0) return;
    const u32 who = sWho - 1;
    sWho = 0;
    gCharacterIndex = who == 1 ? 1 : 0;
    solo_look = who > 1 ? who - 1 : 0;
    SetSoundCharacterIndex(gCharacterIndex);
}

extern "C" void start_options_apply(void) {  // the game's side, main/sound_requests.cpp. The same as its own pages do
    do_wish();
    do_who();
    coop_faces();
    if (sOptions == 0) return;
    const u32 sound = sOptions >> 17 & 3, layout = sOptions >> 19 & 1;
    sOptions = 0;
    SlotIndexBlock *block = &gSaveCache.mSlotIndexBlock;
    if (sound > 2 || gLinkSessionKind != 0 || (block->mCaptureOutputLevel == sound && block->mButtonLayout == layout)) return;
    SetCaptureOutputLevel(sound);
    gButtonLayouts[0] = layout;
    block->mButtonLayout = layout;
    SetActionMasksByButtonLayout(layout, 0);
    TryWriteMarkedSlotIndexBlock(block);
}

static BOOL may_create_scene(void) {
    int kind;
    uint32_t param;
    // An open game goes on, in place of the title. On the PC of a visitor the save memory is empty: there the game wants to talk about that
    if (sPending && (gRequestedKind == KIND_TITLE || gRequestedKind == KIND_SAVE_MESSAGE) && visit_fills(&kind, &param)) {
        sPending = FALSE;
        SYSTEM_WORK_PTR->mUnk_020 = 0;
        SetStartupScreenValue(0);
        gCurrentKind = KIND_TITLE;
        gLinkSessionKind = 0;
        gIsEndFadeBitsActionEnabled = 1;
        RegisterMessageScreenCallbacks();
        gZoom[0] = 0x1000;
        gViewLeft[0] = gViewTop[0] = 0;
        gViewWidth[0] = 0x100000;
        gViewHeight[0] = 0xc0000;
        gRequestedKind = kind;
        gRequestedKindParam = param;
        return TRUE;
    }
    if (!sPending) visit_takes_scene(gRequestedKind, gRequestedKindParam);
    if (!sActive || gRequestedKind != KIND_TITLE) {
        if (!sPending || gRequestedKind != KIND_SAVE_MESSAGE) return TRUE;
        // The settings part of the save memory was never written or is damaged: check_save decides.
        gIsEndFadeBitsActionEnabled = 1;
    }
    if (!sPending) {
        leave();
        return FALSE;
    }
    sPending = FALSE;
    SYSTEM_WORK_PTR->mUnk_020 = 0;
    SetStartupScreenValue(0);
    u32 message = check_save();
    if (message != 0) {  // the game's own message scene repairs the file and then leaves for the title
        gIsEndFadeBitsActionEnabled = 0;
        gRequestedKind = KIND_SAVE_MESSAGE;
        gRequestedKindParam = message;
        return TRUE;
    }
    gButtonLayouts[0] = gSaveCache.mSlotIndexBlock.mButtonLayout;
    SetCaptureOutputLevel(gSaveCache.mSlotIndexBlock.mCaptureOutputLevel);
    // What the title does when it is created
    gCurrentKind = KIND_TITLE;
    gLinkSessionKind = 0;
    gIsEndFadeBitsActionEnabled = 1;
    RegisterMessageScreenCallbacks();
    ShutDownConnection();
    // The random numbers come from the turns since the title. Here there were none, so every start would be the same.
    if (!hw_fixed_clock) {
        int clock[7];
        host_clock(clock);
        gByteExchangeSeed = (clock[5] * 60 + clock[6]) * 13;
        gParticleRandomState = gByteExchangeSeed * 0x10dcd + 1;
    }
    gZoom[0] = 0x1000;
    gViewLeft[0] = gViewTop[0] = 0;
    gViewWidth[0] = 0x100000;
    gViewHeight[0] = 0xc0000;
    // What its file menu does with the chosen file
    if (sNew) TryResetAndWriteSlotSaveBlock(sFile, &gSaveCache);
    gCharacterIndex = sCharacter;
    SetSoundCharacterIndex(sCharacter);
    if (TryReadSlotSaveBlockIntoCounters(sFile, 0, &gSaveCache) == 0) return TRUE;  // has asked for the message scene
    BOOL written = (gSaveCache.mWrittenBits & 1) != 0;
    gRequestedKind = KIND_MAP;
    gRequestedKindParam = written ? gSaveCache.mWorldIndex : 0;
    if (!written && sOpening) {  // as TitleMenu::AdvanceSlotListOpenSelected
        gRequestedKind = KIND_TITLE;
        gRequestedKindParam = TITLE_IS_OPENING;
    }
    visit_takes_scene(gRequestedKind, gRequestedKindParam);  // a room of friends: open from its first picture on
    return TRUE;
}

// Called by the game before it creates a scene. FALSE: it creates none, the screens stay black.
BOOL start_may_create_scene(void) {
    const BOOL may = may_create_scene();
    sOpeningRuns = may && gRequestedKind == KIND_TITLE && gRequestedKindParam == TITLE_IS_OPENING;
    return may;
}
