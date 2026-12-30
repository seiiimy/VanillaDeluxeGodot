// Opt-in tooling extension. No registration as a gameplay backend.
#include "../ext/gd.h"
#include "preview.h"
#include <string.h>

namespace {
using namespace gd;
constexpr auto bytes = GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY;
constexpr auto integer = GDEXTENSION_VARIANT_TYPE_INT;
constexpr auto boolean = GDEXTENSION_VARIANT_TYPE_BOOL;
constexpr auto pads = GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY;

struct Course {
    MobilePreview preview;
    // View retains a Godot packed array reference so later writes in
    // GDScript detach from the read-only mounted storage.
    View *card = nullptr;
    void close() {
        preview.close();
        delete card;
        card = nullptr;
    }
};

void *create() { return new Course; }
void destroy(void *self) {
    auto course = static_cast<Course *>(self);
    course->close();
    delete course;
}

bool in_range(const void *arg, int min, int max) {
    if (type_of(arg) != integer) return false;
    int64_t value = to_int(arg);
    return value >= min && value <= max;
}

void open_course(void *self, const void *const *args, Var &result) {
    auto &course = *static_cast<Course *>(self);
    result = Var::boolean(false);
    if (course.card || type_of(args[0]) != bytes || !in_range(args[1], 0, 179) ||
        !in_range(args[2], -1, 127) || !in_range(args[3], 1, 4) || type_of(args[4]) != boolean)
        return;
    auto card = new View(args[0]);
    if (!card->data || card->size < 512 || card->size > 128 * 1024 * 1024 ||
        !course.preview.open((const uint8_t *)card->data, (uint32_t)card->size,
                             (int)to_int(args[1]), (int)to_int(args[2]), (int)to_int(args[3]), to_bool(args[4]))) {
        delete card;
        return;
    }
    course.card = card;
    result = Var::boolean(true);
}

// The host calls this only for a confirmed tick and after checking any
// scripted locks. Resolve again from the live feet rather than accepting
// a destination supplied by a remote peer.
void enter_requested(void *self, const void *const *args, Var &result) {
    auto &course = *static_cast<Course *>(self);
    auto &preview = course.preview;
    int row = in_range(args[0],0,3) ? preview.requested_link(unsigned(to_int(args[0]))) : -1;
    bool ok = row >= 0 && preview.follow(unsigned(row));
    if (!preview.active && course.card) course.close();
    result = Var::boolean(ok);
}

void follow_link(void *self, const void *const *args, Var &result) {
    auto &course = *static_cast<Course *>(self);
    bool ok = in_range(args[0],0,65535) && course.preview.follow(unsigned(to_int(args[0])));
    if (!course.preview.active && course.card) course.close();
    result = Var::boolean(ok);
}

void describe(void *self, const void *const *, Var &result) {
    const auto &preview = static_cast<Course *>(self)->preview;
    Dict info;
    if (preview.active) {
        const auto &s = preview.start;
        info.set("world", Var::integer(s.world));
        info.set("course", Var::integer(s.course));
        info.set("area", Var::integer(s.area));
        info.set("entry", Var::integer(s.entry));
        info.set("seconds", Var::integer(s.seconds));
        info.set("left", Var::integer(s.left));
        info.set("top", Var::integer(s.top));
        info.set("right", Var::integer(s.right));
        info.set("bottom", Var::integer(s.bottom));
        info.set("objects", Var::integer(s.records[6]));
        info.set("placements", Var::integer(s.tile_count));
        info.set("pages", Var::integer(preview.pages));
        info.set("layers", Var::integer(preview.layers));
        List links;
        for (unsigned n=0; n<s.records[5]; ++n) {
            VDCourseLink link{};
            if (!vd_course_link(n,&link)) continue;
            Dict row;
            row.set("index",Var::integer(n));
            row.set("id",Var::integer(link.id));
            row.set("x",Var::integer(link.x));
            row.set("y",Var::integer(link.y));
            row.set("room",Var::integer(link.rectangle));
            row.set("kind",Var::integer(link.kind));
            row.set("flags",Var::integer(link.flags));
            row.set("world",Var::integer(link.world));
            row.set("course",Var::integer(link.course));
            row.set("area",Var::integer(link.area));
            row.set("flat",Var::integer(link.flat));
            row.set("entry",Var::integer(link.entry));
            links.add(row.var());
        }
        info.set("links",links.var());
        List positions;
        for (unsigned i = 0; i < s.players; ++i) {
            Dict position;
            position.set("x", Var::real(s.x[i] / 4096.0));
            position.set("y", Var::real(s.y[i] / -4096.0));
            positions.add(position.var());
        }
        info.set("starts", positions.var());
        List carts;
        if (preview.cartArt) {
            for (uint32_t i=0; i<s.records[6]; ++i) {
                VDCourseObject item;
                if (vd_course_object(i,&item) && item.kind == 11) carts.add(Var::integer(i));
            }
        }
        info.set("carts", carts.var());
    }
    result = info.var();
}

void start_cart(void *self, const void *const *args, Var &result) {
    auto &preview = static_cast<Course *>(self)->preview;
    result = Var::boolean(in_range(args[0],0,65535) &&
                          preview.start_cart(uint32_t(to_int(args[0]))));
}

void board_cart(void *self, const void *const *args, Var &result) {
    result = Var::boolean(false);
    if (type_of(args[0]) != pads || !in_range(args[1],1,15)) return;
    View feet(args[0]);
    if (feet.size < 0 || feet.size > 12) return;
    auto &preview = static_cast<Course *>(self)->preview;
    result = Var::boolean(preview.board_cart(static_cast<const int32_t *>(feet.data),
                                             unsigned(feet.size),unsigned(to_int(args[1]))));
}

void step_cart(void *self, const void *const *args, Var &result) {
    result = Var::boolean(false);
    if (type_of(args[0]) != pads || !in_range(args[1],0,15) || !in_range(args[2],1,15)) return;
    View input(args[0]);
    if (input.size < 1 || input.size > 4) return;
    auto &preview = static_cast<Course *>(self)->preview;
    result = Var::boolean(preview.step_cart(static_cast<const int32_t *>(input.data),unsigned(input.size),
                                           unsigned(to_int(args[1])),unsigned(to_int(args[2]))));
}

void start_walk(void *self, const void *const *, Var &result) {
    result = Var::boolean(static_cast<Course *>(self)->preview.start_walk());
}

void step_course_pads(void *self, const void *const *args, Var &result, const int32_t *pens, unsigned seats) {
    result = Var::boolean(false);
    if (type_of(args[0]) != pads || !in_range(args[1],0,15)) return;
    View input(args[0]);
    if (input.size < 1 || input.size > 4 || (pens && unsigned(input.size) != seats)) return;
    auto &preview = static_cast<Course *>(self)->preview;
    const auto *buttons = static_cast<const int32_t *>(input.data);
    unsigned count = unsigned(input.size), layouts = unsigned(to_int(args[1]));
    result = Var::boolean(preview.ride.live ?
        preview.step_cart(buttons,count,layouts,preview.ride.occupied,pens) :
        preview.step_walk(buttons,count,layouts,pens));
}

void step_course(void *self, const void *const *args, Var &result) {
    step_course_pads(self,args,result,nullptr,0);
}

void step_course_input(void *self, const void *const *args, Var &result) {
    result = Var::boolean(false);
    if (type_of(args[2]) != pads) return;
    View pens(args[2]);
    if (!pens.data || pens.size < 2 || pens.size > 8 || pens.size % 2) return;
    step_course_pads(self,args,result,static_cast<const int32_t *>(pens.data),unsigned(pens.size/2));
}

void retry_checkpoint(void *self, const void *const *, Var &result) {
    result = Var::boolean(static_cast<Course *>(self)->preview.retry_checkpoint());
}

void rewind_cart(void *self, const void *const *args, Var &result) {
    auto &preview = static_cast<Course *>(self)->preview;
    result = Var::boolean(in_range(args[0],1,32) && preview.rewind_cart(unsigned(to_int(args[0]))));
}

void cart_info(void *self, const void *const *, Var &result) {
    const auto &preview = static_cast<Course *>(self)->preview;
    const auto &r = preview.ride;
    Dict state;
    if (preview.active && (r.live || r.walking || r.frames)) {
        state.set("live",Var::boolean(r.live));
        state.set("exit_zone",Var::integer(r.exitZone));
        state.set("released_mask",Var::integer(r.released));
        state.set("vx",Var::real(r.pose.vx/4096.0));
        state.set("vy",Var::real(r.pose.vy/-4096.0));
        state.set("can_retry",Var::boolean(r.checkpoint && !r.live && !r.walking && !r.pending));
        state.set("checkpoint_mask",Var::integer(r.encounter.activated));
        state.set("enemy_carts",Var::integer(r.encounter.count));
        state.set("stomps",Var::integer(r.encounter.stomps));
        state.set("hits",Var::integer(r.encounter.hits));
        state.set("damaged",Var::boolean(r.encounter.armor.damaged));
        state.set("blinking",Var::integer(r.encounter.armor.blinking));
        state.set("wrecked",Var::boolean(r.encounter.wrecked));
        state.set("frames",Var::integer(r.frames));
        state.set("rewindable",Var::integer(preview.rewindable));
        state.set("object",Var::integer(r.object));
        state.set("x",Var::real(r.pose.x/4096.0));
        state.set("y",Var::real(r.pose.y/-4096.0));
        state.set("left",Var::integer(r.left));
        state.set("top",Var::integer(r.top));
        state.set("path",Var::integer(r.pose.path));
        state.set("node",Var::integer(r.pose.node));
        state.set("motion",Var::integer(r.pose.motion));
        state.set("owner_mask",Var::integer(r.pose.owner_mask));
        state.set("shortened",Var::boolean(r.pose.shortened != 0));
        state.set("airborne",Var::boolean(r.view.airborne));
        state.set("direction",Var::integer(r.view.direction));
        state.set("occupied_mask",Var::integer(r.occupied));
        state.set("walking_mask",Var::integer(r.walking));
        state.set("fallen_mask",Var::integer(r.fallen));
        List bubbles;
        for (unsigned i=0;i<preview.start.players;++i) if (r.bubbles[i].ticks && (r.walking || r.live)) {
            const auto &b = r.bubbles[i];
            Dict seat;
            seat.set("slot",Var::integer(i));
            seat.set("x",Var::real(b.x/4096.0));
            seat.set("y",Var::real(b.y/-4096.0));
            seat.set("frames",Var::integer(b.ticks-1));
            bubbles.add(seat.var());
        }
        state.set("bubbles",bubbles.var());
        List walkers;
        for (unsigned i=0; i<preview.start.players; ++i) if (r.walking & (1u<<i)) {
            const auto &p = r.walkers[i];
            Dict seat;
            seat.set("slot",Var::integer(i));
            seat.set("x",Var::real(p.x/4096.0));
            seat.set("y",Var::real(p.jump.y/-4096.0));
            seat.set("vx",Var::real(p.jump.speed_x/4096.0));
            seat.set("vy",Var::real(p.jump.speed_y/-4096.0));
            seat.set("requested_link",Var::integer(preview.requested_link(i)));
            seat.set("protection_frames",Var::integer(r.protection[i]));
            seat.set("grounded",Var::boolean(p.grounded));
            walkers.add(seat.var());
        }
        state.set("walkers",walkers.var());
        List riders;
        for (unsigned i=0;i<preview.start.players;++i) if ((r.occupied | r.released) & (1u<<i)) {
            int x,y;
            preview.seat_position(i,x,y);
            Dict seat;
            seat.set("slot",Var::integer(i));
            seat.set("x",Var::real(x/4096.0));
            seat.set("y",Var::real(y/-4096.0));
            seat.set("duck",Var::boolean((r.duck & (1u<<i)) != 0));
            riders.add(seat.var());
        }
        if (r.released) {
            List empty;
            state.set("released",riders.var());
            state.set("riders",empty.var());
        } else {
            List empty;
            state.set("released",empty.var());
            state.set("riders",riders.var());
        }
    }
    result = state.var();
}

void draw(void *self, const void *const *args, Var &result) {
    auto &preview = static_cast<Course *>(self)->preview;
    result = Var::boolean(in_range(args[0], 0, 8191) && in_range(args[1], 0, 4095) &&
                          preview.draw((uint32_t)to_int(args[0]), (uint32_t)to_int(args[1])));
}

void image(void *self, const void *const *, Var &result) {
    Packed pixels(bytes);
    const auto &preview = static_cast<Course *>(self)->preview;
    if (preview.has_picture() && vd_frame_display(0)) {
        pixels.resize(VD_FRAME_BYTES);
        if (!vd_frame_copy(pixels.data(), VD_FRAME_BYTES)) pixels.resize(0);
        else preview.overlay_cart(static_cast<uint8_t *>(pixels.data()));
    }
    result = pixels.var();
}

void game_image(void *self, const void *const *, Var &result) {
    Packed pixels(bytes);
    const auto &preview = static_cast<Course *>(self)->preview;
    const auto *screen = preview.has_picture() ? vd_frame_display(0) : nullptr;
    if (screen) {
        constexpr int size = 256*192*4;
        pixels.resize(size);
        auto *data = static_cast<uint8_t *>(pixels.data());
        if (data) {
            memcpy(data,screen,size);
            preview.overlay_cart(data);
        } else pixels.resize(0);
    }
    result = pixels.var();
}

void stop(void *self, const void *const *, Var &) { static_cast<Course *>(self)->close(); }

const MethodDef methods[] = {
    {"open_course", open_course, 5, {bytes, integer, integer, integer, boolean}, boolean},
    {"enter_requested", enter_requested, 1, {integer}, boolean},
    {"follow_link", follow_link, 1, {integer}, boolean},
    {"course_info", describe, 0, {}, GDEXTENSION_VARIANT_TYPE_DICTIONARY},
    {"start_cart", start_cart, 1, {integer}, boolean},
    {"board_cart", board_cart, 2, {pads, integer}, boolean},
    {"step_cart", step_cart, 3, {pads, integer, integer}, boolean},
    {"retry_checkpoint", retry_checkpoint, 0, {}, boolean},
    {"start_walk", start_walk, 0, {}, boolean},
    {"step_course", step_course, 2, {pads, integer}, boolean},
    {"step_course_input", step_course_input, 3, {pads, integer, pads}, boolean},
    {"rewind_cart", rewind_cart, 1, {integer}, boolean},
    {"cart_info", cart_info, 0, {}, GDEXTENSION_VARIANT_TYPE_DICTIONARY},
    {"draw_map", draw, 2, {integer, integer}, boolean},
    {"image", image, 0, {}, bytes},
    {"game_image", game_image, 0, {}, bytes},
    {"stop", stop, 0, {}, GDEXTENSION_VARIANT_TYPE_NIL},
};
const ClassDef definition = {"VDMobileCourse", create, destroy, methods, sizeof methods / sizeof methods[0]};

void initialize(void *, GDExtensionInitializationLevel level) {
    if (level == GDEXTENSION_INITIALIZATION_SCENE) add_class(definition);
}
void deinitialize(void *, GDExtensionInitializationLevel level) {
    if (level == GDEXTENSION_INITIALIZATION_SCENE) remove_class(definition);
}
}

#ifdef _WIN32
#define VD_EXPORT __declspec(dllexport)
#else
#define VD_EXPORT __attribute__((visibility("default")))
#endif
extern "C" VD_EXPORT GDExtensionBool vd_mobile_course_init(GDExtensionInterfaceGetProcAddress get,
    GDExtensionClassLibraryPtr library, GDExtensionInitialization *init) {
    if (!gd::init(get, library)) return 0;
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->userdata = nullptr;
    init->initialize = initialize;
    init->deinitialize = deinitialize;
    return 1;
}
