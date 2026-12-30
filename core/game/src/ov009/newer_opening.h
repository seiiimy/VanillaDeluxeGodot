// Included inside the native title translation unit. Keep the actor lifetime,
// scene clock, camera and file slots owned by the existing opening scene.
#pragma once

#include "main/model_render.h"
#include "geometry_flush_and_node_opcodes.h"
#include "model_set_and_texture_getters.h"

namespace newer_opening {
enum { MessageFile = 2695 - 131, Pixel = 4096 };

static bool active() {
    return gTitleMenu && gTitleMenu->mCreationParam == 1 && newer::layout119();
}

static void runner(TitleCharacter *actor, int frame, int startX) {
    if (!actor) return;
    if (frame == 1 || frame == 121)
        actor->mModel.StartAnimation(frame == 1 ? 0 : 2, 0);
    actor->mRotation.mAngleY = 0x3000;
    actor->mPos.x = (startX + (frame > 120 ? 3 * (frame - 120) : 0)) * Pixel;
    actor->mModel.AdvanceAnimation();
}

static void advance(TitleSequence &scene) {
    // Leave the stock title handlers dormant. No state outside the native
    // snapshot is needed to replay the opening or restore a previous tick.
    if (scene.mStateFrames >= 790) return;
    const int t = ++scene.mStateFrames;
    auto &junior = *scene.mKoopajr;
    auto &peach = *scene.mPeach;
    auto &carry = junior.mKoopajrDemoNsbmdAndKoopajrTtlNsbca;
    auto &held = peach.mPeachNsbmdAndPeachTtlNsbca;
    if (t == 1) {
        scene.mScrollSpeed = 0;
        carry.StartAnimation(10, 0, Pixel, 0);
        held.StartAnimation(6, 0, Pixel, 0);
        junior.mRotation.mAngleY = peach.mRotation.mAngleY = 12000;
    }
    // Both skeletal clips share a root. Translate them together so Peach
    // stays in his arms during the crossing.
    junior.mPos.x = peach.mPos.x = (-144 + 3 * (t < 200 ? t : 200)) * Pixel;
    carry.mFrameIndexCounter.AdvanceFrame();
    held.mFrameIndexCounter.AdvanceFrame();
    if (t <= 250) {
        runner(scene.mFirstCharacter, t, 48);
        runner(scene.mSecondLuigiCharacter, t, 32);
    }
    if (t == 5) StartSoundId(SE_EMY_KPJR_LAUGH, &junior.mPos);
    if (t == 120) StartSoundId(SE_VOC_MA_OTOTO, &scene.mFirstCharacter->mPos);
    if (t == 140 && scene.mSecondLuigiCharacter)
        StartSoundId(SE_VOC_MA_WOOO, &scene.mSecondLuigiCharacter->mPos);
    if (t == 262) StartSoundId(SE_OBJ_COIN_SUBSTANT, NULL);
    if (t == 790) RequestObjectAndFadeOut(9, 0);
}

static void message(int alpha) {
    if (alpha <= 0) return;
    auto *file = FindSlotFileData(MessageFile);
    if (!file) return;
    auto *tex = NNS_G3dGetTex(file);
    u32 image, palette;
    if (!tex || !TryReadTextureImageParam(tex, 0, &image) ||
        !TryReadTexturePaletteBase(tex, 0, &palette)) return;
    // Center the complete 256x128 card in the single native title view.
    NNS_G3dGeFlushBuffer();
    G3_LoadMtx43(&gViewMatrix);
    reg_G3_MTX_TRANS = 0;
    reg_G3_MTX_TRANS = -160 * Pixel;
    reg_G3_MTX_TRANS = 0;
    reg_G3_MTX_SCALE = 256 * Pixel;
    reg_G3_MTX_SCALE = 128 * Pixel;
    reg_G3_MTX_SCALE = Pixel;
    reg_G3_POLYGON_ATTR = 0x38c0 | (alpha << 16);
    reg_G3_TEXIMAGE_PARAM = image;
    reg_G3_TEXPLTT_BASE = palette;
    reg_G3_COLOR = 0x7fff;
    reg_G3_BEGIN_VTXS = 1;
    for (int i = 0; i < 4; ++i) {
        const unsigned u = i == 0 || i == 3;
        const unsigned v = i >= 2;
        reg_G3_TEXCOORD = (u * 4096) | ((v * 2048) << 16);
        reg_G3_VTX_16 = (u * Pixel) | (((1 - v) * Pixel) << 16);
        reg_G3_VTX_16 = 0;
    }
    reg_G3_END_VTXS = 0;
}

static void draw(TitleSequence &scene) {
    const int t = scene.mStateFrames;
    if (t <= 0) return;
    if (t <= 250) {
        // Only the four story actors belong in this shot. Their normal
        // automatic title draws stay hidden, including the menu props.
        scene.mChildrenHidden = 0;
        scene.mPeach->DrawObject();
        scene.mKoopajr->DrawObject();
        scene.mFirstCharacter->DrawObject();
        if (scene.mSecondLuigiCharacter) scene.mSecondLuigiCharacter->DrawObject();
        scene.mChildrenHidden = 1;
    }
    if (t >= 260 && t < 790)
        message(t < 290 ? t - 259 : t < 760 ? 31 : 790 - t);
}
} // namespace newer_opening
