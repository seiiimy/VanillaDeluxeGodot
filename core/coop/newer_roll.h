// G06_3 is the special playable ending, separate from the two G06 story
// areas. Keep the rescue's map identity through the handoff to the save panel.
// All values below are native rollback state, including the position in the
// mounted command stream. No UI clock or host controller can advance it.
struct EndingRoll {
    unsigned start, end, cursor, wait, flat;
    int section, coins;
    unsigned posed, cheered, celebration;
    bool companionVisible;
    CharacterModel *companion;
    bool active, entering, finished, control, moon, facing, won, princess;
    struct Scene { u8 far, nearLayer, tiles; } scenes[10];
    int power[Capacity], reserve[Capacity], lives[Capacity];
    unsigned score[Capacity], purse[Capacity];
    ModelRenderAnimation *model;
};
static EndingRoll roll;

bool playing_roll() {
    return roll.active && !roll.entering && gCurrentFlatItemIndex == int(roll.flat);
}
unsigned roll_hash() {
    if (!roll.active && !roll.finished) return 0;
    unsigned h = 2166136261u;
    auto add = [&](unsigned v) { h = (h ^ v)*16777619u; };
    add(credits_frame); add(roll.cursor); add(roll.wait); add(roll.section); add(roll.coins);
    add(roll.finished);
    for (int i=0; i<players(); ++i) {
        add(roll.power[i]); add(roll.reserve[i]); add(roll.lives[i]);
        add(roll.score[i]); add(roll.purse[i]);
    }
    add(roll.entering); add(roll.control); add(roll.moon); add(roll.facing);
    add(roll.companionVisible); add(roll.celebration);
    add(roll.princess); add(roll.won); add(roll.posed); add(roll.cheered);
    return h;
}
static void restore_roll_party() {
    for (int i=0;i<Capacity;++i) {
        SetSlotPower(i,roll.power[i]);
        SetSlotStoredPower(i,roll.reserve[i]);
        SetLivesRemaining(i,roll.lives[i]);
        SetScore(i,roll.score[i]);
        SetCoinCount(i,roll.purse[i]);
    }
}
bool castle_roll() { return playing_roll() && roll.section==9; }
void roll_release(int requested) {
    if (!roll.active && !(roll.finished && requested==9)) return;
    if (requested==3 && roll.entering) {
        // The rescue has already committed its course bits. Reload from
        // the mounted copy before rebasing paths or swapping any tiles.
        if (gCurrentFlatItemIndex==int(roll.flat)) gCurrentFlatItemIndex = -1;
        return;
    }
    restore_roll_party();
    // CourseScene has already cached the temporary counters on a direct
    // map exit. Replace those values after the credits actors are gone.
    if (requested==9) CopyGameCountersToCache();
    roll = {};
    credits_frame = 0;
}
bool finish_roll() {
    bool done = roll.finished;
    // SlotPlayer destruction writes power again after the final fade.
    // Restore once the old actors have gone, before the save panel copies counters.
    if (done) restore_roll_party();
    roll = {};
    return done;
}
int roll_coins() { return roll.coins; }
bool roll_coin() {
    if (!playing_roll()) return false;
    if (roll.control && roll.coins < 999) ++roll.coins;
    return true;
}

static void roll_entrance(int entry) {
    ObjectArgumentWord request{};
    request.mFields.mFlatItemIndex = roll.flat;
    request.mFields.mEntryId = entry;
    roll.entering = true;
    roll.section = entry;
    roll.control = false;
    roll.model = nullptr;
    roll.companion = nullptr;
    RequestFadeOutAndEnableSubScreen(3,request.mWord);
}

bool start_roll() {
    if (!layout119()) return false;
    if (roll.active) return true;
    unsigned fat = word(0x48), size = word(0x4c);
    if (size > hw_rom_size || fat > hw_rom_size-size || size/8 <= 2848) return false;
    EndingRoll next{};
    next.start = word(fat+2848*8);
    next.end = word(fat+2848*8+4);
    if (next.start >= next.end || next.end > hw_rom_size || next.end-next.start > 65536) return false;
    unsigned scenes = 0;
    for (unsigned at=next.start; ; ) {
        if (next.end-at < 4) return false;
        const u8 *cmd = hw_rom+at;
        if (cmd[0]<4 || cmd[0]>next.end-at) return false;
        if (cmd[1]==34) break;
        if (cmd[1]==2) {
            if (cmd[0]<10 || ++scenes>9 || cmd[4]!=scenes || cmd[5] ||
                cmd[6]>=76 || cmd[7]>=76 || cmd[8]>=70) return false;
            next.scenes[scenes] = {cmd[6],cmd[7],cmd[8]};
        }
        at += cmd[0];
    }
    if (scenes!=9) return false;
    next.cursor = next.start;
    next.flat = ComputeFlatItemIndex(6,5,2);
    next.active = true;
    for (int i=0;i<Capacity;++i) {
        next.power[i] = GetSlotPower(i);
        next.reserve[i] = GetSlotStoredPower(i);
        next.score[i] = GetScore(i);
        next.purse[i] = GetCoinCount(i);
        next.lives[i] = GetSlotLivesRemaining(i);
    }
    roll = next;
    credits_frame = 0;
    roll_entrance(0);
    return true;
}

// Run after loading fresh table records, before VRAM and tile collision setup.
static void roll_area() {
    if (!roll.active) return;
    if (gCurrentFlatItemIndex!=int(roll.flat)) {
        restore_roll_party();
        roll = {};
        credits_frame = 0;
        return;
    }
    roll.entering = false;
    gSceneStateFlags &= ~4;
    roll.model = nullptr;
    auto &c = *gCourseTables[0].mRecord;
    c.mStartTime = 400;
    if (!roll.section) return;
    auto scene = roll.scenes[roll.section];
    c.mFileAndHandlerTableIndex = scene.tiles;
    c.mBg1CharFileIndex = scene.far;
    c.mBg3CharFileIndex = scene.nearLayer;
    for (int i=2;i<=4;++i) {
        auto *bg = gCourseTables[i].mBackgroundEntries;
        if (gTableRecordCounts[i]) bg->mScreenIndex = bg->mPaletteIndex = i==2 ? scene.far : i==3 ? scene.tiles : scene.nearLayer;
    }
}

static void end_roll() {
    if (!roll.active) return;
    restore_roll_party();
    roll.active = false;
    roll.finished = true;
    roll.model = nullptr;
    roll.companion = nullptr;
    StopSeqAndClearRequest(30);
    RequestFadeOutAndEnableSubScreen(12,0);
}

static void advance_roll() {
    if (!playing_roll()) return;
    gTimeRemainingGateFlags |= 0x10;
    if (roll.control) {
        for (int i=0;i<players();++i) {
            auto *p = GetObjectBySlot(i);
            if (!coop_player_plays(p)) continue;
            const int ceiling = -gViewTop[i] + 16*Unit - 1;
            if (p->mPos.y > ceiling) p->mPos.y = ceiling;
        }
    }
    if (roll.model && roll.princess) roll.model->mFrameIndexCounter.AdvanceFrame();
    if (roll.companionVisible && roll.companion) roll.companion->UpdateAnimations();
    // Hold the script clock during the optional win. The UI reads the same
    // tick, so the score stays visible until the simulation resumes.
    if (roll.celebration) {
        if (--roll.celebration) return;
        roll.won = false;
        roll.posed = 0;
    }
    ++credits_frame;
    if (roll.wait) { --roll.wait; return; }
    const u8 *cmd = hw_rom+roll.cursor;
    roll.cursor += cmd[0];
    switch (cmd[1]) {
    case 1: roll.wait = cmd[2] | (unsigned(cmd[3])<<8); break;
    case 2: roll_entrance(cmd[4]); break;
    case 3: case 27: roll.wait=31; break;
    case 4: roll.wait=105; break;
    case 5: case 6: case 7: case 8: roll.wait=17; break;
    case 10: case 12: case 13: case 15: case 16: roll.wait=30; break;
    case 17: release_party(); roll.control=false; break;
    case 18: roll.control=true; break;
    case 19: case 20:
        roll.moon = cmd[1]==19;
        for (int i=0; i<players(); ++i)
            if (auto *p = GetObjectBySlot(i)) p->RefreshSpeedTables(roll.moon ? 1 : 0);
        break;
    case 21: roll.companionVisible = players()==1; break;
    case 22: roll.facing=true; break;
    case 23: roll.princess=true; break;
    case 24:
        if (roll.coins >= 300) {
            roll.won = true;
            roll.celebration = 99;
            StartSoundId(GetSlotCharacter(0) ? SE_VOC_LU_WIN : SE_VOC_MA_WIN,nullptr);
        }
        break;
    case 28: case 29: roll.wait=16; break;
    case 30: case 31: roll.wait=15; break;
    case 34: end_roll(); break;
    }
}

// A solo ending needs the other character's model only. A real extra
// SlotPlayer would affect camera bounds, buttons, collision and shared lives.
static void load_roll_companion() {
    const unsigned other = GetSlotCharacter(0) ? 0 : 1;
    const unsigned archive = other ? FILE_PLAYER_PL_LUIGI_LZ_BIN : FILE_PLAYER_PL_MARIO_LZ_BIN;
    if (!AcquireHeapFileInActiveSlots(archive,1)) return;
    if (other) LoadLuigiMatTextureParams();
    else LoadMarioMatTextureParams();
    const unsigned animation = gWaitAnimationFileEntries[other][1];
    auto *file = FindSlotFileData(animation);
    if (!file || !FindSlotFileData(gBodyModelFileIdByCharacter[other])) return;
    auto *idle = (AnimationResource *)GetFileEntryByIndex(file,gWaitAnimationFileEntries[other][0]);
    if (!idle) return;
    // Model internals and the wrapper share the course heap lifetime.
    void *storage = AllocBufferFromCurrentHeap(sizeof(CharacterModel));
    if (!storage) return;
    auto *model = new (storage) CharacterModel();
    if (!model || !model->TryInitModels(other,animation)) return;
    model->mDrawFlags = 0;
    model->StartBodyAnimation(idle,0,0,Unit,0);
    roll.companion = model;
}

static void load_roll() {
    if (!playing_roll() || roll.section!=9) return;
    if (players()==1) load_roll_companion();
    if (AcquireHeapFileInActiveSlots(1594-131,0) && AcquireHeapFileInActiveSlots(1593-131,0)) {
        auto *model = new ModelRenderAnimation();
        if (model && model->TryInitModelAndAnm(FindSlotFileData(1594-131),FindSlotFileData(1593-131),0,0,0)) {
            roll.model = model;
            model->StartAnimation(9,0,Unit,0);
        }
    }
}

static void draw_roll() {
    if (!castle_roll()) return;
    if (roll.companionVisible && roll.companion) {
        MtxFx43 pose;
        WriteTranslationMatrix(&pose,(0x1378-64)*Unit,-0x5d0*Unit,0x80000);
        if (!roll.facing) ConcatRotationMatrixY(&pose,0x3000);
        constexpr int size = SLOT_PLAYER_MODEL_SCALE_FACTOR;
        Vector scale(size,size,size);
        roll.companion->Draw(&pose,&scale,0,0,gMaterialDiffuse,gMaterialAmbient,0);
    }
    if (!roll.princess || !roll.model) return;
    auto *matrix = &roll.model->mDrawMatrix;
    WriteTranslationMatrix(matrix,(0x1378+64)*Unit,(-0x5d0+16)*Unit,0x80000);
    ConcatRotationMatrixY(matrix,0xd000);
    Vector scale(Unit,Unit,Unit);
    roll.model->DrawWithScale(&scale);
}
