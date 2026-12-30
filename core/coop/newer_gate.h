// Included in namespace newer. The final castle gate is one shared
// sequence. Only simulation ticks can start it or request the next area.
static void step_gate() {
    auto &g = s.gate;
    if (gCourseEndFlags & COURSE_END_SLOT_BITS) return;
    if (!g.tick) {
        for (int i = 0; i < players(); ++i) {
            SlotPlayer *p = GetObjectBySlot(i);
            if (!can_board(p)) continue;
            const auto &box = p->mCollider.mParams;
            int dx = p->mPos.x + box.mOffsetX - (g.x + 120) * Unit;
            int dy = p->mPos.y + box.mOffsetY + (g.y - 112) * Unit;
            int w = box.mHalfWidth + 8 * Unit, h = box.mHalfHeight + 64 * Unit;
            if (dx < -w || dx > w || dy < -h || dy > h) continue;
            gTimeRemainingGateFlags |= 0x10;
            gCourseGateFlags |= 1;
            release_party();
            g.tick = 1;
            return;
        }
        return;
    }
    if (g.tick >= 578) return;
    int t = ++g.tick;
    Vector pos((g.x+120)*Unit, (112-g.y)*Unit, 0);
    if (t == 20) StartSoundId(139, &pos);
    if (t == 66) StopSeqAndClearRequest(127);
    if (t > 65 && t < 280) StartSoundIdUnlessRunning(137, &pos);
    if (t == 280) StartSoundId(138, &pos);
    if (t == 315) StartSoundId(130, &pos);
    if (t == 578) {
        gTimeRemainingGateFlags &= ~0x10;
        gCourseGateFlags &= ~1;
        gFlatItemIndex = gCurrentFlatItemIndex + (g.destination >> 4);
        gEntryId = g.destination & 15;
        StopSeqAndRequestEntryFadeOut();
    }
}

// Texture rectangles are in texels, geometry in sixteenths of a pixel,
// relative to the lower-left corner of the mounted gate artwork.
static void gate_layer(int image, int z, int alpha, int x, int y, int w, int h,
                       int u, int v, int du, int dv, int angle=0, int px=0, int py=0) {
    const auto &g = s.gate;
    Texture tex = g.art[image];
    if (alpha <= 0 || !tex.image) return;
    NNS_G3dGeFlushBuffer();
    G3_LoadMtx43(&gViewMatrix);
    reg_G3_MTX_TRANS = g.x * Unit; reg_G3_MTX_TRANS = -g.y * Unit; reg_G3_MTX_TRANS = 0x220000 + z * Unit;
    reg_G3_MTX_SCALE = 256 * Unit; reg_G3_MTX_SCALE = 256 * Unit; reg_G3_MTX_SCALE = Unit;
    reg_G3_DIF_AMB = 0xffff; reg_G3_SPE_EMI = 0;
    reg_G3_POLYGON_ATTR = 0x030000c0 | (alpha << 16);
    reg_G3_TEXIMAGE_PARAM = tex.image; reg_G3_TEXPLTT_BASE = tex.palette;
    int co = FX_CosIdx((u16)angle), si = FX_SinIdx((u16)angle);
    reg_G3_BEGIN_VTXS = 1;
    for (int i=0; i<4; ++i) {
        int right = i == 1 || i == 2, bottom = i >= 2;
        int a = x + right*w - px, b = y + (1-bottom)*h - py;
        unsigned vx = (u16)(px + (a*co-b*si)/Unit), vy = (u16)(py + (a*si+b*co)/Unit);
        reg_G3_TEXCOORD = ((u + right*du)*16) | ((v + bottom*dv) << 20);
        reg_G3_VTX_16 = vx | (vy << 16); reg_G3_VTX_16 = 0;
    }
    reg_G3_END_VTXS = 0;
}

static void draw_gate() {
    const auto &g = s.gate;
    int t = g.tick;
    if (g.x > (gViewLeft[0]+gViewWidth[0])/Unit || g.x+256 < gViewLeft[0]/Unit ||
        g.y < gViewTop[0]/Unit || g.y-256 > (gViewTop[0]+gViewHeight[0])/Unit) return;
    int jaw = 0;
    if (t > 20 && t < 29) jaw = -128 * (t < 25 ? t-20 : 29-t);
    if (t > 65) jaw = -16 * (t < 280 ? t-65 : 214);
    gate_layer(0,0,31,0,0,4096,4096,0,0,192,192);
    gate_layer(0,2,31,672,0,2048,2417,160,160,96,96,jaw,672+1515,2205);
    if (t < 320) return;
    if (t < 360) {
        gate_layer(0,2,(t-320)*4/5,0,2048,3413,1352,0,192,160,64);
        return;
    }
    int opacity = t > 440 ? 31 - (t-440)/2 : 31;
    gate_layer(1,1,31,0,2048,2731,2048,0,96,128,96);
    gate_layer(0,1,31,2731,2048,682,2048,192,0,32,96);
    gate_layer(1,2,opacity,0,2048,2731,2048,0,0,128,96);
    gate_layer(0,2,opacity,2731,2048,682,2048,160,0,32,96);
    if (t >= 440) return;
    int dt = t-360, side = 2048 + 16*dt;
    for (int i=0; i<4; ++i) {
        int right = i&1, top = i>>1;
        gate_layer(2,3,22-dt*22/80,1408-(1-right)*side,2880-(1-top)*side,side,side,
                   right*64,top*64,right?-64:64,top?-64:64,-2048+192*dt,1408,2880);
    }
}
