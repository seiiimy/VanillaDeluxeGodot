"""Build the native process and WorldObject subset without DS-only backup and heap code."""
from pathlib import Path
import re


def generate_actors(core: Path, folder: Path):
    def source(name):
        return (core / 'game/src' / (name + '.cpp')).read_text(encoding='utf8')

    def region(text, start, stop):
        if text.count('\n' + start) != 1 or text.count('\n' + stop) != 1:
            raise ValueError(f'Review native actor region {start} .. {stop}')
        return text[text.index('\n' + start):text.index('\n' + stop)]

    def replace(text, before, after):
        if text.count(before) != 1:
            raise ValueError(f'Review native actor dependency {before}')
        return text.replace(before, after)

    lists = source('autoload_2/object_lists')
    passes = source('itcm/process')
    create = source('autoload_2/process_create_delete')
    slots = source('main/slot_players')
    world = source('ov000/world_object')
    timer = source('ov010/countdown_timer')
    reactive = source('ov000/reactive_object')
    records = (core / 'game/include/ov000/reactive_object.h').read_text(encoding='utf8')

    # These list methods share source files with unrelated sound and save
    # routines. Import only the process lifecycle. Mobile currently has a
    # single camera and no wide pass between execute and draw.
    update = region(lists, 's32 ObjectLinks::ComputeIdListIndex()', 'ObjectTree gConnectTree(')
    for line in ('        if (coop_mode == COOP_CAMPAIGN) coop_focus(link->mOwner);  // PORT: coop',
                 '    if (coop_mode == COOP_CAMPAIGN) coop_unfocus();  // PORT: coop',
                 '    wide_draw_pass();  // PORT: wide picture'):
        update = replace(update, line, '')

    # The admitted process kinds never acquire a private DS heap. Use the
    # mobile pool for process storage. Keep the native tree unlink and
    # virtual destructor calls in their original order.
    lifetime = region(create, 'static inline void SetListAndNextPriority(', 'BOOL Process::TryCreateFittedHeap(')
    lifetime = replace(lifetime, 'DeleteHeapWrapper(mHeap);', 'abort();')
    lifetime = replace(lifetime, 'FreeToHeapOrCurrent(this, gProcessHeap);', 'Process::operator delete(this);')
    parts = [
        region(source('main/main_entry'), 'EmptyLinkList::EmptyLinkList()', '// Not called. Its destructor'),
        region(source('autoload_2/approach_target_values'), 'TreeLink *ClearTreeLinksAndReturnLink(',
               'static inline s32 ScaleFixed12Rounded('),
        region(lists, 'void EntrySequence::RunV3OnEntriesInReverse()', 's32 LookupLoopProcName('),
        update,
        region(passes, 's32 Process::RunGatedPass(', 's32 Process::RunExecutePass()'),
        lifetime,
        region(create, 'BOOL Process::TryCreateModelsOrLocateTexture()', 'void *Process::operator new('),
        region(create, 'void Process::RunCreateOrQueue()', 'void InitTick('),
        region(source('main/object_request_fade_out'), 'void EndOnFailedCreateProcess::ProcessCreateResult(',
               'Process *CreateChildOrNullIfEndRequested('),
        region(source('autoload_2/vector_arithmetic'), 'Vector ComputeVectorDifference(', 'Vector Vector::ComputeMultiplied('),
        region(world, 'static inline void CopyVector(', 'BOOL ReactiveObject::IsAnySlotObjectInSameRect('),
        region(world, 'WorldObject::WorldObject()', 's32 CountByRegisteredId('),
        region(world, 'void WorldObject::SetOwnerSlot(', 'void WorldObject::AdvancePosAlongAngle('),
        region(world, 'void WorldObject::ApproachTargetVelocityX()', 'void WorldObject::AdvancePosFromSpeed('),
        slots[slots.index('\nExecuteGatedObject::ExecuteGatedObject()'):],
        timer[timer.index('\nProcessKindRecord gCountdownTimerRecord'):],
    ]
    body = '\n'.join(parts)
    if re.search(r'\b(?:CARDi_|NNS_Snd|gAdvanceOnExecuteMethod|gProcessHeap)', body):
        raise ValueError('Unexpected DS-only dependency in native actor subset')
    # AddStrikeAtTile is called by both the ordinary brick and content-block
    # actors. Until the full scene exists, make its timer a root process.
    strike = region(reactive, 'u32 AddStrikeAtTile(', 'BOOL SlotPlayerState::ComputeStrikeSideFlag(')
    strike = replace(strike,
                     'CreateWithStartValues(PROCESS_KIND_COUNTDOWN_TIMER, 0, &startPos, NULL, NULL, NULL)->mId;',
                     'vd_countdown_create(0, 0, -1, startPos.x, startPos.y);\n'
                     '            if (!gTileStrikeEntries[i].mObjectId) return 0;')
    body += region(records, 'struct TileStrikeEntry {', 'class TileMapView;\nBOOL AddTransient')
    body += 'TileStrikeEntry gTileStrikeEntries[10] = {};\n'
    for name in ('gStrikeTileValuesKind1', 'gStrikeObjectCodesKind1'):
        table, = re.findall(rf'^const [su]\d+ {name}\[16\] = \{{.*?\}};', reactive, flags=re.M | re.S)
        body += table + '\n'
    body += strike
    (folder / 'actor_methods.inc').write_text(body, encoding='utf8')

    # Keep campaign pad routing and the game's typed participant accessors.
    # The mobile frame driver supplies local records in place of DS wireless.
    campaign = (core / 'coop/coop_campaign.cpp').read_text(encoding='utf8')
    routing = region(campaign, 'int coop_campaign(void)', 'void coop_level_start(')
    # The preview has no visitor session. Specialize the visit_on == 0
    # branch without exporting dummy visit_* symbols to the app linker.
    routing = replace(routing, 'if (visit_leads(i)) bits |=', 'bits |=')
    routing = replace(routing, 'if (visit_leads(i)) p =', 'p =')
    routing = replace(routing, '    if (visit_guest(player)) bits &= ~0xc;  // a visitor opens no menu of the host\n', '')
    routing += region(source('main/wireless_connection_stages'), 'u32 GetParticipantDownBits(',
                      'void SetOwnSyncBitWrapper(')
    (folder / 'party_input.inc').write_text(routing, encoding='utf8')

    # Isolate an ordinary jump from the animation, collision and sound
    # handlers which still require the full 32-bit SlotPlayer layout.
    player = source('ov010/slot_player')
    state = source('ov011/slot_player_state')
    data = region(player, 'const s32 gVerticalTargetTables[', 's32 gJumpKindEndAnimationTable[')
    data += region(player, 'const s32 gVerticalAccelerationTables[', 'const BurstCircle gTimerDigitBurstCircles6[')
    rows = region(player, 'const PowerRow gPowerTable[', 'const PowerBoundsSet gPowerBoundsSetRow3')
    power = re.findall(r'\{&(gPowerRecord\w+),', rows)
    if len(power) != 7:
        raise ValueError('Review jump power records')
    data += 'const PowerRecord *const powers[] = {&' + ', &'.join(power) + '};\n'
    data += region(state, 'BOOL SlotPlayerState::IsJumpMaskPressed()', 'BOOL SlotPlayerState::IsRunMaskPressed()')
    data += region(state, 'BOOL SlotPlayerState::IsJumpKeyPressed()', 's32 SlotPlayerState::GetHorizontalDownBits()')
    data += region(player, 'static inline BOOL IsGiantInJump(', 'void SlotPlayer::StartSoundAtAnimationFrameOne(')
    data += region(player, 's32 SlotPlayer::ComputeJumpSpeed()', 'void SlotPlayer::StartJumpAnimation(')
    data += region(player, 'static inline BOOL IsSameValueForMovement(', 'static inline BOOL IsNonZeroForInvincibleTimer(')
    data += region(player, 'void SlotPlayer::RefreshSpeedTables(', 'BOOL SlotPlayer::TryEnterStruggleState(')
    data += region(player, 'void SlotPlayer::UpdateGravityByRiseBands()', 'void SlotPlayer::UpdateGravityInAir()')
    # The ordinary jump path in UpdateGravityInAir is reached only after
    # swim, spin, scripted and other special handlers have been ruled out.
    gravity = region(player, 'void SlotPlayer::UpdateGravityInAir()', 'void SlotPlayer::UpdateGravityByFallLimit()')
    data += 'void SlotPlayer::UpdateGravityInAir() {' + region(
        gravity + '\n// end', '    if ((mStatusFlags & PLAYER_FLAG_IGNORE_JUMP_KEY) == 0 &&', '// end')
    step = region(player, 'void SlotPlayer::AdvanceVelocity()', 'static inline BOOL IsSameValueForAcceptVelocity(')
    data += '\nvoid SlotPlayer::AdvanceVerticalVelocity() {' + region(
        step, '        s32 nextVelocityY = mVerticalTarget;', '    u8 isVelocityXNegative = 0;')
    # Use the same character-specific 1.19 tables without importing the
    # desktop character registry or its host pointers into the mobile core.
    tables = region(player, '    static const AccelerationTable mario = {',
                    '    return GetSlotCharacter(slot) == 1 ? luigi : mario;')
    data += '\n' + tables + '\n'
    (folder / 'jump.inc').write_text(data, encoding='utf8')
