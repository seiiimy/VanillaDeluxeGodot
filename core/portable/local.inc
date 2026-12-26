// Local multiplayer for the portable guest. The co-op campaign shares a
// console. Linked modes keep one independent guest per seat and rendezvous
// on each radio exchange, or report a missed packet if a seat finishes first.
enum { MAX_EXCHANGES = 8 };
struct LocalGroup {
    Mutex lock;
    Condition change;
    Console *seat[COOP_MAX_PLAYERS];
    Thread thread[COOP_MAX_PLAYERS];
    int count, launched, stop;
    unsigned epoch, done, present[MAX_EXCHANGES];
    unsigned char packet[MAX_EXCHANGES][COOP_MAX_PLAYERS][64];
    CoopPad input[COOP_MAX_PLAYERS];
};

static void notify_all(Condition *ready) {
#ifdef _WIN32
    WakeAllConditionVariable(ready);
#else
    pthread_cond_broadcast(ready);
#endif
}

u32 w2c_host_exchange(Console *c, u32 own, u32 size, u32 all) {
    LocalGroup *g = c->group;
    if (!g || c->exchange >= MAX_EXCHANGES || size > 64) return 0;
    if (own > c->v.w2c_memory.size - size || all > c->v.w2c_memory.size - 256)
        wasm_rt_trap(WASM_RT_TRAP_UNREACHABLE);
    const int turn = c->exchange++;
    unsigned everyone = (1u << g->count) - 1;
    enter(&g->lock);
    memcpy(g->packet[turn][c->seat],memory(c)+own,size);
    g->present[turn] |= 1u << c->seat;
    notify_all(&g->change);
    while (!g->stop && (g->present[turn] | g->done) != everyone)
        wait_for(&g->change,&g->lock);
    int received = !g->stop && g->present[turn] == everyone;
    if (received) {
        memcpy(memory(c)+all,g->packet[turn],g->count*64);
        ++c->received;
    }
    leave(&g->lock);
    return received;
}

static int start_session(Console *c,int mode,int count,int deluxe,int file) {
    GUARD(c)
    CoopSession s = {0};
    s.mode=mode;
    s.players=count;
    s.view=c->seat;
    s.start=mode==COOP_VERSUS ? COOP_START_VERSUS :
            mode==COOP_CAMPAIGN ? COOP_START_MAP : COOP_START_TITLE;
    s.seed=1;
    s.save_slot=file;
    s.rules.deluxe=deluxe;
    if (mode==COOP_MINIGAMES && w2c_vd_core_start_minigames(&c->v)) return 0;
    memcpy(memory(c)+c->audio,&s,sizeof s);
    if (w2c_vd_coop_start(&c->v,c->audio)) return 0;
    c->players=count;
    memcpy(memory(c),memory(c)+*w2c_vd_hw_low_memory(&c->v),0x8040);
    return 1;
}

static int finish_frame(Console *c) {
    c->frames=w2c_vd_snd_ready(&c->v);
    if (c->frames<0 || c->frames>4096) { fail(c,"Invalid audio buffer length"); return 0; }
    w2c_vd_snd_mix(&c->v,c->audio,c->frames);
    return 1;
}

static int play_seat(Console *c,const CoopPad *pads) {
    GUARD(c)
    c->exchange=0;
    memcpy(memory(c)+c->audio,pads,c->players*sizeof *pads);
    w2c_vd_coop_step(&c->v,c->audio);
    return finish_frame(c);
}

static THREAD_ENTRY peer_worker(void *arg) {
    Console *c=(Console *)arg;
    LocalGroup *g=c->group;
    unsigned seen=0;
    wasm_rt_init_thread();
    enter(&g->lock);
    for (;;) {
        while (!g->stop && g->epoch==seen) wait_for(&g->change,&g->lock);
        if (g->stop) break;
        seen=g->epoch;
        leave(&g->lock);
        if (!play_seat(c,g->input)) fail(c,"Local player could not advance");
        enter(&g->lock);
        g->done|=1u << c->seat;
        notify_all(&g->change);
    }
    leave(&g->lock);
    wasm_rt_free_thread();
    return 0;
}

static void release_group(Console *leader) {
    LocalGroup *g=leader->group;
    if (!g || leader->seat) return;
    enter(&g->lock);
    g->stop=1;
    notify_all(&g->change);
    leave(&g->lock);
    for (int i=1;i<=g->launched;i++) {
#ifdef _WIN32
        WaitForSingleObject(g->thread[i],INFINITE);
        CloseHandle(g->thread[i]);
#else
        pthread_join(g->thread[i],NULL);
#endif
    }
    for (int i=1;i<g->count;i++) if (g->seat[i]) {
        g->seat[i]->group=NULL;
        console_destroy(g->seat[i]);
    }
    leader->group=NULL;
#ifdef _WIN32
    DeleteCriticalSection(&g->lock);
#else
    pthread_cond_destroy(&g->change);
    pthread_mutex_destroy(&g->lock);
#endif
    free(g);
}

int console_local(Console *c,const void *rom,int size,int versus,int players) {
    if (!c || c->group || !c->started || c->players || c->error[0] ||
        players<2 || players>COOP_MAX_PLAYERS || (versus && players!=2)) return 0;
    LocalGroup *g=calloc(1,sizeof *g);
    if (!g) { fail(c,"Not enough memory for local play"); return 0; }
    lock(&g->lock);
    init_cv(&g->change);
    c->group=g;
    g->count=players;
    g->seat[0]=c;
    for (int i=0;i<players;i++) {
        Console *peer=i ? (g->seat[i]=console_new()) : c;
        if (!peer || (i && !console_boot(peer,rom,size,NULL,0))) goto bad;
        peer->seat=i;
        peer->group=g;
        if (!start_session(peer,versus ? COOP_VERSUS : COOP_MINIGAMES,players,0,0)) goto bad;
    }
    for (int i=1;i<players;i++) {
#ifdef _WIN32
        g->thread[i]=CreateThread(NULL,2*STACK,peer_worker,g->seat[i],0,NULL);
        if (!g->thread[i]) goto bad;
#else
        pthread_attr_t attr;
        pthread_attr_init(&attr);
        pthread_attr_setstacksize(&attr,2*STACK);
        int err=pthread_create(&g->thread[i],&attr,peer_worker,g->seat[i]);
        pthread_attr_destroy(&attr);
        if (err) goto bad;
#endif
        g->launched=i;
    }
    return 1;
bad:
    fail(c,"Could not start every local player");
    release_group(c);
    return 0;
}

int console_pads(Console *c,const void *bytes,int length) {
    if (!c || c->seat || c->error[0] || c->players<2 || !bytes || length!=c->players*6) return 0;
    CoopPad pads[COOP_MAX_PLAYERS]={0};
    memcpy(pads,bytes,length);
    LocalGroup *g=c->group;
    if (!g) return play_seat(c,pads);
    enter(&g->lock);
    memcpy(g->input,pads,length);
    memset(g->present,0,sizeof g->present);
    g->done=0;
    ++g->epoch;
    notify_all(&g->change);
    leave(&g->lock);
    int ok=play_seat(c,g->input);
    enter(&g->lock);
    g->done|=1;
    notify_all(&g->change);
    while (g->done!=(1u << g->count)-1) wait_for(&g->change,&g->lock);
    leave(&g->lock);
    for(int i=1;i<g->count;i++) if(g->seat[i]->error[0]) {
        fail(c,g->seat[i]->error);
        return 0;
    }
    return ok;
}

Console *console_peer(Console *c,int seat) {
    if (seat==0) return c;
    return c && c->group && seat>0 && seat<c->group->count ? c->group->seat[seat] : NULL;
}
int console_packets(Console *c) { return c ? c->received : 0; }

int console_wide(Console *c,int enable) {
    if (!c || !c->started || c->group || c->error[0]) return 0;
    GUARD(c)
    if (enable && !c->wide) {
        c->wide=w2c_vd_malloc(&c->v,342*192*4+128);
        if (!c->wide) return 0;
    }
    u32 width=enable ? 342 : 0;
    memcpy(memory(c)+*w2c_vd_wide_wanted(&c->v),&width,4);
    c->is_wide=enable;
    return 1;
}

int console_panorama(Console *c,void *rgba,int fraction) {
    if (!c || !c->is_wide || !c->wide || c->error[0] || !rgba) return 0;
    GUARD(c)
    if (!w2c_vd_wide_frame(&c->v)) return 0;
    WideView view={342,1,fraction/1000.f,1,WIDE_SIDES_MIRROR,WIDE_HUD_EDGES,0};
    memcpy(memory(c)+c->wide,&view,sizeof view);
    w2c_vd_wide_compose(&c->v,c->wide+64,c->wide);
    memcpy(rgba,memory(c)+c->wide+64,342*192*4);
    return 1;
}
