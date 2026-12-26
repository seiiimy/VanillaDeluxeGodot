// The same Godot 4.8 ABI as the desktop frontend, with the game in process.
#include "console.h"
#include "gd.h"
#include <stdlib.h>
#include <string.h>

namespace {
using namespace gd;
struct Game { Console *c; bool loaded; };
void *create() { return calloc(1,sizeof(Game)); }
void stop(Game *g) {
    console_destroy(g->c);
    g->c = nullptr;
    g->loaded = false;
}
void destroy(void *self) {
    stop((Game *)self);
    free(self);
}
void boot(void *self,const void *const *args,Var &ret) {
    auto *g = (Game *)self;
    stop(g);
    View rom(args[0]), save(args[1]);
    g->c = console_new();
    g->loaded = console_boot(g->c,rom.data,(int)rom.size,save.data,(int)save.size);
    ret = Var::boolean(g->loaded);
}
void start(void *self,const void *const *args,Var &ret) {
    ret = Var::boolean(console_start(((Game *)self)->c,to_int(args[0]),to_int(args[1]),to_int(args[2])));
}
void local_game(void *self,const void *const *args,Var &ret) {
    Game *g=(Game *)self;
    View rom(args[0]);
    ret=Var::boolean(g->loaded && console_local(g->c,rom.data,(int)rom.size,to_int(args[1]),to_int(args[2])));
}
void pads(void *self,const void *const *args,Var &ret) {
    View data(args[0]);
    ret=Var::boolean(console_pads(((Game *)self)->c,data.data,(int)data.size));
}
void peer_image(void *self,const void *const *args,Var &ret) {
    Console *peer=console_peer(((Game *)self)->c,to_int(args[0]));
    Packed p(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    if (peer && !*console_error(peer)) {
        p.resize(256*384*4);
        console_image(peer,p.data());
    }
    ret=p.var();
}
void peer_state(void *self,const void *const *args,Var &ret) {
    Console *peer=console_peer(((Game *)self)->c,to_int(args[0]));
    const char *state=console_state(peer);
    ret=Var::text(state ? state : "{}");
}
void exchanged(void *self,const void *const *args,Var &ret) {
    ret=Var::boolean(console_packets(console_peer(((Game *)self)->c,to_int(args[0])))>0);
}
void enable_wide(void *self,const void *const *args,Var &ret) {
    ret=Var::boolean(console_wide(((Game *)self)->c,to_int(args[0])));
}
void panorama(void *self,const void *const *args,Var &ret) {
    Packed p(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    p.resize(342*192*4);
    if (!console_panorama(((Game *)self)->c,p.data(),to_int(args[0]))) p.resize(0);
    ret=p.var();
}
void check_course(void *self,const void *const *args,Var &ret) {
    ret = Var::boolean(console_check_course(((Game *)self)->c,to_int(args[0]),to_int(args[1])));
}
void step(void *self,const void *const *args,Var &ret) {
    ret = Var::boolean(console_step(((Game *)self)->c,to_int(args[0]),to_int(args[1]),to_int(args[2])));
}
void image(void *self,const void *const *,Var &ret) {
    auto *g = (Game *)self;
    Packed p(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    if (g->loaded) {
        p.resize(256*384*4);
        console_image(g->c,p.data());
    }
    ret = p.var();
}
void save(void *self,const void *const *,Var &ret) {
    auto *g = (Game *)self;
    Packed p(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    if (g->loaded && !*console_error(g->c)) {
        p.resize(8192);
        console_save(g->c,p.data());
    }
    ret = p.var();
}
void sound(void *self,const void *const *,Var &ret) {
    auto *g = (Game *)self;
    Packed p(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY);
    if (g->loaded && !*console_error(g->c)) {
        const int16_t *samples;
        int frames = console_audio(g->c,&samples);
        if (frames > 0) {
            p.resize(frames);
            auto dst = (float *)p.data();
            for (int i=0;i<frames*2;i++) dst[i] = samples[i] / 32768.0f;
        }
    }
    ret = p.var();
}
void state(void *self,const void *const *,Var &ret) {
    const char *s = console_state(((Game *)self)->c);
    ret = Var::text(s ? s : "{}");
}
void last_error(void *self,const void *const *,Var &ret) {
    ret = Var::text(console_error(((Game *)self)->c));
}
void close_game(void *self,const void *const *,Var &) { stop((Game *)self); }
constexpr auto bytes = GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY;
constexpr auto integer = GDEXTENSION_VARIANT_TYPE_INT;
constexpr auto boolean = GDEXTENSION_VARIANT_TYPE_BOOL;
constexpr auto text = GDEXTENSION_VARIANT_TYPE_STRING;
const MethodDef methods[] = {
    {"boot",boot,2,{bytes,bytes},boolean},
    {"start",start,3,{integer,integer,integer},boolean},
    {"local_game",local_game,3,{bytes,integer,integer},boolean},
    {"pads",pads,1,{bytes},boolean},
    {"peer_image",peer_image,1,{integer},bytes},
    {"peer_state",peer_state,1,{integer},text},
    {"exchanged",exchanged,1,{integer},boolean},
    {"enable_wide",enable_wide,1,{integer},boolean},
    {"panorama",panorama,1,{integer},bytes},
    {"check_course",check_course,2,{integer,integer},boolean},
    {"step",step,3,{integer,integer,integer},boolean},
    {"image",image,0,{},bytes},
    {"sound",sound,0,{},GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY},
    {"save_data",save,0,{},bytes},
    {"state",state,0,{},text},
    {"last_error",last_error,0,{},text},
    {"stop",close_game,0,{},GDEXTENSION_VARIANT_TYPE_NIL},
};
const ClassDef game_class = {"VDConsole",create,destroy,methods,sizeof methods / sizeof methods[0]};
void initialize(void *,GDExtensionInitializationLevel level) {
    if (level==GDEXTENSION_INITIALIZATION_SCENE) add_class(game_class);
}
void deinitialize(void *,GDExtensionInitializationLevel level) {
    if (level==GDEXTENSION_INITIALIZATION_SCENE) remove_class(game_class);
}
}
#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif
extern "C" EXPORT GDExtensionBool vd_init(GDExtensionInterfaceGetProcAddress get,GDExtensionClassLibraryPtr lib,
                                              GDExtensionInitialization *init) {
    if (!gd::init(get,lib)) return 0;
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->userdata = nullptr;
    init->initialize = initialize;
    init->deinitialize = deinitialize;
    return 1;
}
