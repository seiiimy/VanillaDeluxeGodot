// Players 3 and 4 of the campaign are Yellow Toad and Blue Toad, as in the later games. The DS game only has the brothers: a Toad is
// drawn with the bones of Mario or Luigi and moves exactly like them, his shape is our own (toad_shape.py).
//
// The Toad of the later games is a body of 0.6 (small: 0.693) times the size of Mario's with a head as large as before, and his bones
// go the same way in that size. So the bones are asked for twice: once as ever, because the game looks where hands and feet are,
// and once in his size for the picture. Nothing of the rules changes with that.
//
// A player can have Toads of his own (scripts/core/hd/wii/own_toads.gd): then VD_TOADS names a file with their shape and pictures, and those are
// drawn here in place of ours. They go straight to the hardware, past the buffer in the game's memory: that has to be the same on all PCs online.
#include "coop.h"
#include "hw.h"
#include "types.h"
#include "ov011/character_model.h"
#include "ov011/slot_player_facing_power_acceleration.h"
#include "ov011/common.h"
#include "model_material_set.h"
#include "render_object_animation_objects.h"
#include "geometry_buffer_op_write.h"
#include "geometry_flush_and_node_opcodes.h"
#include "linked_list_ops.h"
#include "host_toads.h"

int coop_toad_in_shell;  // slot_player.cpp: he is inside his shell, nothing of himself is seen

namespace {
#include "toad_shape.inl"

enum { NOTHING, BODY, HEAD, HEAD_DONE };
enum { OUTFIT_USUAL, OUTFIT_FIRE, FIXED = 8, IN_OUTFIT = 5, ALL = FIXED + 5 * IN_OUTFIT, HEAD_SCALE = 4 };  // the heads in toad_shape.inl are four times as small
const s32 kSize[2] = {0x99a, 0xb16};  // 0.6 and 0.693
const s32 kSizeMega = 0xb99, kHeadMega = 0xe3d;  // 0.725 and 0.89: as large as a house the usual one looks like a head without a body
const s32 kShell = 0xc00;                        // the shell of a brother hid the arms and reached into the ground

s32 grown(s32 scale) {      // 0 = as large as ever, 0x1000 = Mega. In between while he grows
    const s32 t = (scale - 0x1400) * 0x1000 / (0x3000 - 0x1400);
    return t < 0 ? 0 : t > 0x1000 ? 0x1000 : t;
}
s32 between(s32 a, s32 b, s32 t) { return a + ((b - a) * t >> 12); }

struct { s32 part, small, who, outfit, unscale; } sNow;

void op(u32 command, const void *words, u32 count) { NNS_G3dGeBufferOP_N(command, words, count); }
void op1(u32 command, u32 word) { op(command, &word, 1); }

void scale_by(s32 factor) {
    const s32 all[3] = {factor, factor, factor};
    op(0x1b, all, 3);
}

void send(const u32 *p, u32 count, bool on_bones) {
    const u32 *end = p + count;
    u32 colour = ~0u, bone = ~0u;
    if (hw_hidden) {  // a step that is only played again and never seen: his shape took most of the time of such a step, with four players the game stood still for a moment at every correction
        for (; on_bones && p < end; p += (*p >> 8) * 3 + 1) if (*p >> 8) bone = p[(*p >> 8) * 3 - 1] >> 16 & 31;
        op1(0x40, 2);
        op(0x41, 0, 0);
        if (bone != ~0u) op1(0x14, bone);   // as after the whole shape
        NNS_G3dGeFlushBuffer();
        return;
    }
    op1(0x2a, 0);  // no picture, but a colour of hw_solid
    NNS_G3dGeFlushBuffer();
    hw_solid = &COLOURS[0][0];
    hw_paint |= HW_SOLID;
    while (p < end) {
        const u32 c = *p & 255, corners = *p >> 8;
        p++;
        if (c != colour) op1(0x2b, sNow.who * ALL + (c < FIXED ? c : c + sNow.outfit * IN_OUTFIT));
        colour = c;
        op1(0x40, 2);
        for (u32 i = 0; i < corners; i++, p += 3) {
            if (on_bones && (p[1] >> 16 & 31) != bone) op1(0x14, bone = p[1] >> 16 & 31);  // every bone keeps its matrix under its own number
            op1(0x22, p[1] >> 24);     // his shadow, in the place of a picture's: hd_piece.gdshaderinc reads it
            op1(0x21, p[2]);
            const u32 place[2] = {p[0], p[1] & 0xffff};
            op(0x23, place, 2);
        }
        op(0x41, 0, 0);
    }
    NNS_G3dGeFlushBuffer();
    hw_paint &= ~HW_SOLID;
}

// ---------------------------------------------------------------- Toads of the player's own
int own_outfit() { return sNow.small && sNow.outfit > 2 ? 0 : sNow.outfit; }
const ToadShape &own_shape(const HostToads *toads, bool head) {
    if (sNow.small) return toads->shape[head ? TOAD_SMALL_HEAD : TOAD_SMALL_BODY];
    const int first = sNow.outfit == 3 ? TOAD_PROPELLER_BODY : sNow.outfit == 4 ? TOAD_ACORN_BODY : -1;
    return toads->shape[first < 0 ? head ? TOAD_BIG_HEAD : TOAD_BIG_BODY : first + head];
}

// His shoulders and legs are wider apart than those of the brothers: each joint sits on the one before where his own model has it
void own_joints(HostToads *toads, ModelRender *body) {
    static const s8 kParent[16] = {-1, -1, 1, 2, 3, 1, 5, 6, 1, 8, 9, 10, 8, 12, 13, 8};
    const s32 *joint = own_shape(toads, false).joint;
    float at[16][3], axis[16][3][3];
    for (int i = 1; i < 16; i++) {
        MtxFx43 m;
        for (int k = 0; k < 3; k++) toads->shift[i][k] = 0;
        if (!body->TryGetNodeMatrix(i, &m)) return;
        const s32 *v = (const s32 *) &m;
        for (int r = 0; r < 3; r++)
            for (int k = 0; k < 3; k++) axis[i][r][k] = (float) v[r * 3 + k] / 4096;
        for (int k = 0; k < 3; k++) at[i][k] = (float) v[9 + k] / 4096;
        const int p = kParent[i];
        if (p < 0) continue;
        float to[3];
        for (int k = 0; k < 3; k++) {
            const float was = at[i][k];
            at[i][k] = at[p][k];
            for (int r = 0; r < 3; r++) at[i][k] += axis[p][r][k] * (float) joint[i * 3 + r] / 4096;
            to[k] = at[i][k] - was;
        }
        for (int r = 0; r < 3; r++) {
            const float *a = axis[i][r], long2 = a[0] * a[0] + a[1] * a[1] + a[2] * a[2];
            if (long2 > 1e-6f) toads->shift[i][r] = (a[0] * to[0] + a[1] * to[1] + a[2] * to[2]) / long2;
        }
    }
}

void direct(u32 command, u32 word) { hw_g3_write(0x400 + command * 4, word); }
void own_shift(const HostToads *toads, u32 bone) {
    for (int k = 0; k < 3; k++) direct(0x1c, (u32) (s32) (toads->shift[bone][k] * 4096));
}

void send_own(const HostToads *toads, bool head) {
    const ToadShape &shape = own_shape(toads, head);
    const u32 *p = shape.words, *end = p + shape.count;
    u32 bone = ~0u;
    NNS_G3dGeFlushBuffer();
    if (hw_hidden) {  // as in send()
        for (; !head && p < end; p += 2 + p[1] * 4) if (p[1]) bone = p[2 + (p[1] - 1) * 4 + 1] >> 16;
        direct(0x40, 0);
        direct(0x41, 0);
        if (bone != ~0u) direct(0x14, bone), own_shift(toads, bone);
        return;
    }
    hw_paint |= HW_SOLID;
    while (p < end) {
        const u32 slot = p[0] & 255, turned = p[0] >> 8 & 3, corners = p[1];  // turned: 1 its picture goes on mirrored across, 2 down
        const u32 number = slot == 2 ? TOAD_EYES : (u32) (sNow.who * TOAD_OUTFITS + own_outfit()) * 2 + slot;
        const HwPicture &t = toads->picture[number];
        u32 wide = 0, high = 0;
        while (8 << wide < t.w) wide++;
        while (8 << high < t.h) high++;
        direct(0x2a, 0x30000 | turned << 18 | wide << 20 | high << 23);
        direct(0x2b, HW_PICTURE + number);
        direct(0x40, 0);
        p += 2;
        for (u32 i = 0; i < corners; i++, p += 4) {
            if (!head && p[1] >> 16 != bone) {
                direct(0x14, bone = p[1] >> 16);
                own_shift(toads, bone);
            }
            direct(0x22, p[3]);
            direct(0x21, p[2]);
            direct(0x23, p[0]);
            direct(0x23, p[1] & 0xffff);
        }
        direct(0x41, 0);
    }
    hw_paint &= ~HW_SOLID;
}
}  // namespace

// The game is about to send a shape of a model, its material is set
extern "C" int coop_toad_shape(void) {
    if (sNow.part == NOTHING) return 0;
    if (sNow.part == BODY) {
        if (const HostToads *toads = host_toads()) send_own(toads, false);
        else if (sNow.small) send(SMALL_BODY, sizeof SMALL_BODY / 4, true);
        else send(BIG_BODY, sizeof BIG_BODY / 4, true);
    } else if (sNow.part == HEAD) {
        scale_by(HEAD_SCALE * sNow.unscale);  // the game has set the scale of its own corners already
        if (const HostToads *toads = host_toads()) send_own(toads, true);
        else if (sNow.small) send(SMALL_HEAD, sizeof SMALL_HEAD / 4, false);
        else send(BIG_HEAD, sizeof BIG_HEAD / 4, false);
        sNow.part = HEAD_DONE;  // a head of the game has several shapes
    }
    return 1;
}

// In place of the second half of CharacterModel::Draw: materials, colours and movements are set
void coop_toad_draw(CharacterModel *model, Vector *scale, u32 paletteRow, BOOL hidden, u32 diffuse, u32 ambient, BOOL shine) {
    ModelRender *body = model->mModelSets[model->mBodyIndex].mBodyModel;
    ModelRender *part = model->mModelSets[model->mBodyIndex].mPartModels[model->mPartIndex];
    const u32 flags = body->mRenderObject.mFlag;
    const s32 mega = grown(scale->x);
    const s32 size = between(kSize[model->mBodyIndex], kSizeMega, mega), back = (0x1000 << 12) / size;

    NNS_G3dGeFlushBuffer();
    hw_quiet = 1;
    body->mRenderObject.mFlag |= 4;
    body->DrawWithScale(scale);
    model->RefreshNodeMatrices();
    sNow.small = model->mBodyIndex;
    sNow.who = (hw_paint & 3) - 1;
    sNow.outfit = OUTFIT_USUAL;
    if (paletteRow == 1) sNow.outfit = OUTFIT_FIRE + (hw_paint >> 2 & 3);
    if (HostToads *toads = host_toads()) own_joints(toads, body);
    NNS_G3dGeFlushBuffer();
    hw_quiet = 0;
    body->mRenderObject.mFlag = flags;

    if (shine) {
        model->SetBodyPolygonModeTwo(body);
        model->SetPartPolygonModeTwo(part);
    }
    Vector own(MUL_FIXED12_ROUNDED(scale->x, size), MUL_FIXED12_ROUNDED(scale->y, size), MUL_FIXED12_ROUNDED(scale->z, size));
    sNow.part = BODY;
    body->DrawWithScale(&own);
    sNow.part = NOTHING;
    op1(0x14, 8), op1(0x13, 30);  // where the shell hangs
    op1(0x14, 0), op1(0x13, 29);

    // The head is as large as the brothers', and hangs on its bone without the place Luigi's has in his own model
    body->TryRestoreNodeMatrix(15);
    if (const HostToads *toads = host_toads()) {
        NNS_G3dGeFlushBuffer();
        own_shift(toads, 15);
    }
    scale_by(MUL_FIXED12_ROUNDED(back, between(0x1000, kHeadMega, mega)));
    const NNSG3dResDict *nodes = part->GetNodeDict();
    const NNSG3dResDictEntryHeader *entry = PTR_AT(NNSG3dResDictEntryHeader, nodes, nodes->mOfsEntry);
    const u16 *record = PTR_AT(u16, nodes, entry->mUnk_04);
    if ((*record & 1) == 0) {
        const s32 *place = (const s32 *) (record + 2);
        const s32 less[3] = {-place[0], -place[1], -place[2]};
        op(0x1c, less, 3);
    }
    sNow.unscale = part->mModelResource->mInfo.mInvPosScale;
    sNow.part = HEAD;
    if (!shine && model->mPartIndex < 2) {
        model->mPartAnimationObject->mFrame = model->mPartFrameCounter.mFramePosition;
        NNS_G3dRenderObjAddAnmObj(&part->mRenderObject, model->mPartAnimationObject);
        part->DrawWithoutTransformSetup();
        NNS_G3dRenderObjRemoveAnmObj(&part->mRenderObject, model->mPartAnimationObject);
    } else {
        part->DrawWithoutTransformSetup();
    }
    sNow.part = NOTHING;
    if (shine) {
        model->SetBodyPolygonModeZero(body);
        model->SetPartPolygonModeZero(part);
    }
    if ((u8) (model->mDrawFlags & CHARACTER_MODEL_DRAW_FLAG_SHELL) != 0) {
        op1(0x14, 30);
        scale_by(MUL_FIXED12_ROUNDED(back, coop_toad_in_shell ? 0x1000 : kShell));  // lying alone it is as large as the rules have it
        model->mShellModel.Draw(hidden, paletteRow, diffuse, ambient, shine);
    }
}
