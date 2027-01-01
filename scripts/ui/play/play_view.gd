class_name PlayView
extends Control
## The running game: one or both pictures, the HUD, and touch by mouse, stick pointer or one button.
## One Screen: the HUD carries the bottom screen. When the bottom screen itself is needed (menus, minigames),
## both pictures are shown inside the same view.

const FOOT := 84.0            # units for the help bar below both pictures
const TAP := 0.06            # seconds one tap lasts, enough for the game to see it at any frame rate
const SHARP := "shader_type canvas_item;
// Whole-looking pixels at any size: each source pixel keeps a flat centre, only the last screen pixel at its edge is blended.
// With a whole number for the zoom nothing is blended and every dot is exact.
uniform float zoom = 1.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 at = UV * size;
	vec2 cell = floor(at) + 0.5;
	vec2 far = at - cell;
	float flat_part = 0.5 - 0.5 / zoom;
	vec2 edge = (far - clamp(far, -flat_part, flat_part)) * zoom;
	COLOR = texture(TEXTURE, (cell + edge) / size) * tint;
}"

## The lower screen over the wide picture (style Original Widescreen). Its brick wall is taken away where `clear` is 1: what lies on
## it stays, dot by dot. The wall is known from the ROM. `light`: how bright the game shows the screen right now.
const OVER := "shader_type canvas_item;
uniform sampler2D wall : source_color, filter_nearest;
uniform float zoom = 1.0;
uniform float clear = 0.0;
uniform float light = 1.0;
uniform float fade = 1.0;
uniform float see = 1.0;
uniform float from = 0.0;
uniform float to = 192.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
bool bare(vec3 sample_color, ivec2 p) {
	vec3 d = abs(sample_color - texelFetch(wall, p, 0).rgb * light);
	return max(d.r, max(d.g, d.b)) < 0.035;
}
void fragment() {
	vec2 at = vec2(UV.x * 256.0, from + UV.y * (to - from));
	vec2 cell = floor(at) + 0.5;
	vec2 far = at - cell;
	float flat_part = 0.5 - 0.5 / zoom;
	vec2 edge = (far - clamp(far, -flat_part, flat_part)) * zoom;
	vec4 all = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 side = vec2(float(i & 1), float(i >> 1));
		vec2 share = mix(1.0 - abs(edge), abs(edge), side);
		ivec2 p = ivec2(floor(cell + sign(edge) * side));
		float solid = 1.0;
		ivec2 pixel = clamp(p, ivec2(0), ivec2(255, 191));
		vec3 c = texelFetch(TEXTURE, pixel, 0).rgb;
		if (clear > 0.5 && bare(c, pixel)) {      // a dot of a letter that has the colour of the wall by chance stays
			int n = 0;
			for (int y = -1; y < 2; y++) for (int x = -1; x < 2; x++) {
				ivec2 q = clamp(p + ivec2(x, y), ivec2(0), ivec2(255, 191));
				if (bare(texelFetch(TEXTURE, q, 0).rgb, q)) n++;
			}
			if (n > 4) solid = 0.0;
		}
		all += vec4(c * solid, solid) * share.x * share.y;
	}
	COLOR = vec4(all.rgb / max(all.a, 0.001) / max(fade, 0.05), all.a * see) * tint;
}"
const BOTH_WIDE := 4         # "Screens": both of them in widescreen, see strip()
const CARD := 13              # scene number of the card before a level
## The lower screen as a strip: its upper part with the road or the map of the world, and beside it the rest. [part of it, place in the
## strip], in dots. Between the two parts the game has only the wall.
const HALVES := [[Rect2(0, 0, 256, 100), Vector2(0, 0)], [Rect2(0, 100, 256, 92), Vector2(256, 4)]]
const STRIP := Vector2(512, 100)
const PIPES := 36.0           # the page Select a Game without its head: only the pipes
const PIPES_END := 4.0        # empty lines below its last pipe

var game: GameSource
var expansion_titles := preload("res://scripts/ui/play/expansion_titles.gd").new()
var st := GameState.new()
var hud := HudView.new()
var fixed := HudOver.new()         # below the HUD: what the DS keeps at a fixed place of its screen, in the 3D styles
var tags := NameTags.new(self)
var names := []                    # of the others, by their place in the game: see OpenPlay.chosen
var top := TextureRect.new()
var bottom := TextureRect.new()
var veil := Control.new()          # between them: what lies behind the lower screen when it is over the wide picture
var walters := Control.new()       # a secret (UiEgg): Walter in place of every Super Mushroom, over the Classic picture
var over := Control.new()          # pointer, on top of everything
var help := Control.new()          # help bar, above the pictures
var course_card := CourseCard.new()  # "World 1-1" before a level, in the 3D styles
var peek := false                  # bottom screen shown on request
var peek_wide := false             # in a 3D style: the DS picture alone and wide. The next press shows both screens, the one after that the 3D again
var pointer := Vector2(128, 96)    # on the bottom screen, 256 x 192
var pointer_seen := -9.0
var pointer_down := false
var mouse_down := false
var mouse_at := Vector2(-1, -1)    # on the bottom screen
var place := {}
var panels: Array[Rect2] = []  # Both local display rectangles when spanning a physical hinge.
var pipes := false                 # the lower screen shows Select a Game, see lies_over
var first_line := 0.0              # of the lower screen that is shown
var last_line := 192.0             # and the line after the last one
var light := 1.0
var see := 0.0
var _dressed := false
const DIM := 0.93                 # so bright is the lower screen of the DS at its brightest (BLDY 1)
const WALL_DOT := Vector2i(6, 60)  # shows the wall on the page with the pipes, whatever is chosen there
var paper := Control.new()         # the wallpaper of the lower screen, behind everything
var low := Control.new()           # the lower screen as a strip below the wide picture
var own := false                   # the game draws the whole window itself (Deluxe graphics)
var now := 0.0
var stick := Vector2.ZERO          # set by UiApp every frame
var many := ConsolesView.new()     # minigames for several players on this PC
var told := Control.new()          # online: "Waiting for Anna" where the HUD is not shown: minigames, and the menus of Mario vs. Luigi
var _told := ""
var hands: Array[Dictionary] = []  # for them: what each player's controller does, set by UiApp every frame
var _taps: Array[Vector3i] = []    # x, y, player
var _tap_t := 0.0
var _key := ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for t in [top, bottom]:
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = SHARP
		t.material = m
		add_child(t)
		if t == top:
			veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			veil.set_anchors_preset(Control.PRESET_FULL_RECT)
			veil.draw.connect(_draw_veil)
			add_child(veil)
	walters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	walters.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	walters.draw.connect(_draw_walters)
	top.clip_contents = true
	top.add_child(walters)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.show_behind_parent = true
	paper.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	paper.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var pm := ShaderMaterial.new()
	pm.shader = Shader.new()
	pm.shader.code = SHARP
	paper.material = pm
	paper.draw.connect(_draw_paper)
	add_child(paper)
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low.set_anchors_preset(Control.PRESET_FULL_RECT)
	var lm := ShaderMaterial.new()
	lm.shader = Shader.new()
	lm.shader.code = OVER
	lm.set_shader_parameter("clear", 1.0)
	low.material = lm
	low.draw.connect(_draw_low)
	add_child(low)
	hud.st = st
	course_card.hud = hud
	add_child(course_card)
	add_child(fixed)
	add_child(tags)
	add_child(hud)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	over.draw.connect(_draw_pointer)
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	help.draw.connect(_draw_help)
	add_child(help)
	add_child(expansion_titles)
	expansion_titles.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(over)
	add_child(many)
	told.mouse_filter = Control.MOUSE_FILTER_IGNORE
	told.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	told.draw.connect(_draw_told)
	add_child(told)
	resized.connect(arrange)
	process_priority = 10


# --- Placing ------------------------------------------------------------------------------------

## True when the bottom picture must be visible in one-screen play.
func wants_sub() -> bool:
	return peek and not peek_wide or st.sub in ["menu", "touch", "picture"]


## The 3D styles have a DS picture that is as wide as theirs, to compare or to play on with.
func can_peek_wide() -> bool:
	return game != null and UiStyles.now() in [UiStyles.WIIU, UiStyles.DELUXE] and st.scene in ["level", "map"] and st.sub not in ["touch", "picture", "menu"] and UiSettings.num("layout") == 0 \
		and CoreOptions.classic_wide() and ClassicDraw.available() and game.consoles() < 2


## The button for the DS picture was pressed.
func next_peek() -> void:
	if peek and peek_wide: peek_wide = false
	else:
		peek = not peek
		peek_wide = peek and can_peek_wide()
	refresh()


## Style Original Widescreen: the lower screen of the DS lies over the wide picture instead of beside it, wherever the game has a menu
## there, and on the map when another world is chosen.
func lies_over() -> bool:
	if not panels.is_empty(): return false
	return (UiStyles.is_wide() or strip()) and (st.sub == "menu" or peek or hud.picking >= 0) and st.sub not in ["touch", "picture"]


## Both screens in widescreen, in a level and on the map: the picture shows more at its sides, and the lower screen of the DS lies below it
## as a wide strip on its own wall. Very wide windows have room for both beside each other, and other pages need the whole lower screen.
func strip() -> bool:
	if not panels.is_empty(): return false
	return UiSettings.num("layout") == BOTH_WIDE and game != null and (st.scene in ["level", "map"] and st.sub not in ["touch", "picture"] and game.main_on_top() or card()) \
		and st.battle.is_empty() and size.x > size.y * 1.3 and size.x < size.y * 2.0


## A 3D style makes the next place ready: until then the window is black.
func is_dark() -> bool: return game != null and game.has_method("is_covered") and game.is_covered()


## "World 1-1" between the map and a level: on the upper screen, the lower one is black.
func card() -> bool: return game != null and int(game.state().get("kind", 0)) == CARD


## The part of the lower screen the strip shows right now. A menu of the game lies over the picture instead.
func in_strip() -> bool: return place.has("strip") and st.sub in ["panel", "map"] and not lies_over() and not card()


## The page Select a Game has its pipes in the lower right corner, below the title of the game. All other pages are shown whole, in the
## middle. at: the wide picture. Returns [place, its first line of the lower screen].
func over_place(at: Rect2) -> Array:
	var dot := at.size.y / 192.0
	if pipes:
		# Whole screen pixels for a dot make the pipes larger than 0.487 in most windows (3 for 2.7 at 1080 lines), and the top one then lay over the
		# trademark sign and the shadow of the title (Seimy, 29 Dec). The lines below the last pipe are empty: without them all four sit lower.
		var each := HudDs.whole(dot * 0.487) if UiStyles.is_wide() else dot * 0.487
		var last := 192.0 - (PIPES_END if each > dot * 0.487 else 0.0)
		var high := (last - PIPES) * each
		return [Rect2(at.end - Vector2(256.0 * each, high), Vector2(256.0 * each, high)), PIPES, last]
	var k := maxf(1.0, floorf(0.8 * dot)) if UiStyles.is_wide() else 0.8 * dot      # whole dots, not soft ones
	var size := Vector2(256, 192) * k
	return [Rect2((at.get_center() - size / 2.0).round(), size.round()), 0.0, 192.0]


## Minigames in which something goes from one screen of the DS to the other: Mario jumps up into the upper one, a shot flies there, a ball rolls
## down. Side by side it seemed to vanish at the top and come back on the left (report of 27 Dec). Numbers of their classes, core/game/src/ov128.
const ACROSS := [342, 343, 345, 346, 347, 348, 352, 355]
func across() -> bool: return int(st.keys.get("minigame", 0)) in ACROSS


## How the two screens are shown: 1 same size, 2 stacked, 3 large bottom screen
func touch_now() -> int:
	var chosen := UiSettings.num("touch")
	return chosen if chosen > 0 else 2 if across() else 3


## One Screen and the large picture follow the action: it is in the upper place, whichever screen of the DS it is on. Not where the stylus is
## used. The snowball of the first minigame rolls on the lower screen: it was shown above, and no touch reached it (report of 30 Dec).
func follows() -> bool: return UiSettings.num("layout") in [0, 3, BOTH_WIDE] and st.sub != "touch"


## The picture that matters more gets more room.
func sub_first() -> bool:
	return st.sub == "touch"


## Pure layout in pixels: returns {main, sub, hud, area, gap, unit}. `gap`: free width on each side of the picture.
static func plan(view: Vector2, main: Vector2, sub: Vector2, layout: int, scaling: int, touch: int, both: bool, sub_big: bool) -> Dictionary:
	var s := UiScreen.scale_for(view)
	var out := {"main": Rect2(), "sub": Rect2(), "hud": "none", "area": Rect2(Vector2.ZERO, view), "gap": 0.0, "unit": s}
	if layout == 0 and not both:
		var k := _fit(view, main, scaling if main.x <= 256.0 else 1)      # a wide picture always fills the window
		var size := (main * k).round()
		out.main = Rect2(((view - size) / 2.0).floor(), size)
		out.gap = out.main.position.x
		if out.gap >= view.y * 0.13:
			out.hud = "side"         # in the corners of the window, beside the picture
		else:
			out.hud = "over"         # over the picture, and never on the black bars around it
			out.area = out.main
		return out
	var room := view - Vector2(0, FOOT * s if both and layout == 0 else 0.0)
	var stacked := layout == 1 or (layout == 0 and touch == 2)
	var gap := 16.0 * s if not stacked else (0.0 if layout == 1 else 8.0 * s)
	var a := main
	var b := sub
	var ka := 1.0
	var kb := 1.0
	if stacked:
		ka = minf(room.x / maxf(a.x, b.x), (room.y - gap) / (a.y + b.y))
		if scaling == 0:
			ka = maxf(1.0, floorf(ka))
		kb = ka
	else:
		var ratio := 1.0 if layout == 2 or touch == 1 else 0.75       # smaller picture : bigger picture
		var big := b if sub_big else a
		var small := a if sub_big else b
		var w := room.x - gap * 3.0
		var k := minf(w / (big.x + small.x * ratio), (room.y - gap) / big.y)
		var kk := k * ratio
		if scaling == 0:
			k = maxf(1.0, floorf(k))
			kk = k
			if ratio < 1.0:
				while kk > 1.0 and big.x * k + small.x * kk > w:
					kk -= 1.0
			# Use what is left for whichever picture can still grow by a whole step.
			if ratio < 1.0 and big.x * (k + 1.0) + small.x * kk <= w and big.y * (k + 1.0) <= room.y - gap:
				k += 1.0
		ka = kk if sub_big else k
		kb = k if sub_big else kk
	var sa := (a * ka + Vector2(0.01, 0.01)).floor()
	var sb := (b * kb + Vector2(0.01, 0.01)).floor()
	if stacked:
		var y := floorf((room.y - sa.y - sb.y - gap) / 2.0)
		out.main = Rect2(Vector2(floorf((room.x - sa.x) / 2.0), y), sa)
		out.sub = Rect2(Vector2(floorf((room.x - sb.x) / 2.0), y + sa.y + gap), sb)
	else:
		var x := floorf((room.x - sa.x - sb.x - gap) / 2.0)
		out.main = Rect2(Vector2(x, floorf((room.y - sa.y) / 2.0)), sa)
		out.sub = Rect2(Vector2(x + sa.x + gap, floorf((room.y - sb.y) / 2.0)), sb)
	return out


## Layout of strip(): the picture at the top, as large as both have room, and the strip in the middle of what is left.
static func plan_strip(view: Vector2, main: Vector2, widest: float, scaling: int) -> Dictionary:
	var whole := func(k: float) -> float:            # whole dots, when that does not make it much smaller
		return floorf(k) if scaling == 0 and floorf(k) >= k * 0.8 else k
	var k: float = whole.call(minf(view.y / (main.y + 76.0), view.x / widest))
	var size := (main * k).round()
	var at := Vector2(floorf((view.x - size.x) / 2.0), 0.0)
	var rest := view.y - size.y
	var q: float = whole.call(minf(rest / STRIP.y, view.x / STRIP.x))
	var low := (STRIP * q).round()
	return {"main": Rect2(at, size), "sub": Rect2(), "hud": "top", "area": Rect2(at, size), "gap": 0.0, "unit": UiScreen.scale_for(view), "dot": q,
		"strip": Rect2(Vector2((view.x - low.x) / 2.0, size.y + (rest - low.y) / 2.0).floor(), low), "room": Vector2(widest * k, size.y)}


## Keep each complete picture in one panel. Whole pixels apply only when
## an unscaled picture fits. Fractional downscaling avoids clipping on a fold.
static func plan_panels(view: Vector2, pair: Array[Rect2], main: Vector2, sub: Vector2, scaling: int) -> Dictionary:
	var pictures: Array[Rect2] = []
	for i in 2:
		var panel := pair[i]
		var dots := main if i == 0 else sub
		var zoom := minf(panel.size.x / maxf(1, dots.x), panel.size.y / maxf(1, dots.y))
		if zoom >= 1 and scaling == 0: zoom = floorf(zoom)
		var pixels := (dots * zoom).round().min(panel.size)
		pictures.append(Rect2(panel.position + ((panel.size - pixels) * 0.5).floor(), pixels))
	return {"main": pictures[0], "sub": pictures[1], "area": pair[0], "gap": 0.0, "hud": "none",
		"unit": UiScreen.scale_for(view), "room": Vector2.ZERO}


static func _fit(view: Vector2, size: Vector2, scaling: int) -> float:
	var k := minf(view.x / size.x, view.y / size.y)
	return maxf(1.0, floorf(k)) if scaling == 0 else k


## Everything new: the style of the menus changed.
func refresh_all() -> void:
	_key = ""
	if game: refresh()
	for c: CanvasItem in [self, hud, help, over, told, paper]: c.queue_redraw()


func arrange() -> void:
	var b := game.sub_picture() if game else null
	var sa := game.main_size() if game else Vector2(256, 192)
	var sb := b.get_size() if b else Vector2(256, 192)
	var layout := UiSettings.num("layout")
	var scaling := UiSettings.num("scale")
	var portrait := UiSettings.handheld() and size.y > size.x and layout == 0
	var over_it := lies_over() and not portrait
	var both_wide := layout == BOTH_WIDE
	if panels.size() == 2:
		var swap := layout in [1, 2] and game != null and not game.main_on_top()
		place = plan_panels(size, panels, sb if swap else sa, sa if swap else sb, scaling)
	elif strip(): place = plan_strip(size, sa, CoreView.WIDEST if CoreOptions.classic_wide() else CoreView.DS.x, scaling)
	else:
		var above := across() and UiSettings.num("touch") == 0
		var most := minf(size.x / 256.0, (size.y - 44.0 * UiScreen.scale_for(size)) / 384.0)
		if above and scaling == 0 and floorf(most) < most * 0.8: scaling = 1      # whole dots, when that does not make it much smaller
		place = plan(size, sa, sb, 1 if above and layout >= 3 else 3 if both_wide else layout, scaling, 2 if portrait else touch_now(), wants_sub() and not over_it, sub_first())
	first_line = 0.0
	last_line = 192.0
	if over_it:
		var spot := over_place(place.main)
		place.sub = spot[0]
		first_line = spot[1]
		last_line = spot[2]
	own = panels.is_empty() and game != null and game.draws_itself() and layout == 0 and not wants_sub()
	if game:
		game.need_pictures(not own)
		game.whole_dots(UiStyles.is_wide())
		var swapped := not follows() and not game.main_on_top()
		var room := size if layout == 0 and (over_it or not wants_sub()) else Vector2.ZERO
		if place.has("room"): room = place.room
		elif both_wide and size.x >= size.y * 2.0 and st.scene in ["level", "map"] and not wants_sub(): room = Vector2(size.y * 16.0 / 9.0, size.y)
		game.fit(room, place.sub.size if swapped else place.main.size)
	if own:
		place.merge({"main": Rect2(Vector2.ZERO, size), "hud": "over", "area": Rect2(Vector2.ZERO, size), "gap": 0.0}, true)
	for pair in [[top, place.main, sa], [bottom, place.sub, sb]]:
		var t: TextureRect = pair[0]
		var r: Rect2 = pair[1]
		t.position = r.position
		t.size = r.size
		t.visible = r.has_area() and not own
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if scaling > 0 else CanvasItem.TEXTURE_FILTER_NEAREST
		(t.material as ShaderMaterial).set_shader_parameter("zoom", 1.0 if scaling == 2 else maxf(1.0, r.size.x / maxf(1.0, pair[2].x)))
	_dress(over_it)
	if place.has("strip"): (low.material as ShaderMaterial).set_shader_parameter("zoom", maxf(1.0, place.dot))
	low.visible = place.has("strip")
	low.queue_redraw()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	help.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	help.queue_redraw()
	hud.how = place.hud
	hud.area = place.area
	hud.gap = place.gap
	hud.room = HudDs.free_place(size, place.main, place.sub, st.crew.size()) if place.hud == "none" and not own and st.crew.size() > 2 else Rect2()
	if panels.size() == 2 and hud.room.has_area():
		# The margin around both pictures can run across the hinge.
		var a := hud.room.intersection(panels[0])
		var b_room := hud.room.intersection(panels[1])
		hud.room = a if a.get_area() > b_room.get_area() else b_room
	if place.has("strip") and st.crew.size() > 2: hud.room = Rect2(place.main.end.x, 0, size.x - place.main.end.x, place.main.size.y)
	hud.below = place.sub if over_it and not pipes else Rect2()
	hud.taken = 18.0 * place.main.size.y / maxf(1.0, sa.y) if st.hud_in_picture and not own else 0.0
	hud.counters = own or not st.hud_in_picture
	hud._drawn = []
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not place.has("strip"): paper.modulate = Color.WHITE
	paper.queue_redraw()
	queue_redraw()


## The lower screen gets the shader that can take its wall away, or its usual one back.
func _dress(over_it: bool) -> void:
	if over_it != _dressed:
		_dressed = over_it
		var sh := Shader.new()
		sh.code = OVER if over_it else SHARP
		var fresh := ShaderMaterial.new()
		fresh.shader = sh
		fresh.set_shader_parameter("zoom", (bottom.material as ShaderMaterial).get_shader_parameter("zoom"))
		bottom.material = fresh
	var m := bottom.material as ShaderMaterial
	if over_it:
		bottom.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		m.set_shader_parameter("zoom", maxf(1.0, bottom.size.x / 256.0))
		m.set_shader_parameter("from", first_line)
		m.set_shader_parameter("to", last_line)
		m.set_shader_parameter("clear", 1.0 if pipes else 0.0)
		m.set_shader_parameter("wall", MenuSkinDs.menu_wall())
	veil.queue_redraw()


## What is on the lower screen right now: nothing (black, or only the wall while pages change), the page with the pipes, or another
## one. Changes between the two are made while nothing is on it, so nothing jumps.
func _look_below() -> void:
	var dots := game.sub_dots()
	if dots.size() < 256 * 192 * 4: return
	var at := func(x: int, y: int) -> Color:
		var o := (y * 256 + x) * 4
		return Color8(dots[o], dots[o + 1], dots[o + 2])
	var wall := MenuSkinDs.wall_dot(WALL_DOT)
	var there: Color = at.call(WALL_DOT.x, WALL_DOT.y)
	light = clampf(there.g / maxf(wall.g, 0.01), 0.0, 1.0)
	var m := bottom.material as ShaderMaterial
	var head: Color = at.call(4, 4)
	var is_pipes := head.r > 0.8 * light and head.g > 0.65 * light and head.b < 0.2 * light and light > 0.05
	var dark := head.r + head.g + head.b + there.r + there.g + there.b < 0.06
	if is_pipes != pipes and not dark:
		pipes = is_pipes
		_key = ""
	see = move_toward(see, 0.0 if dark else 1.0, 0.2) if not dark else 0.0
	var fade := clampf(light / DIM, 0.0, 1.0)      # while the game fades a page in or out it becomes see-through instead of dark
	m.set_shader_parameter("light", light)
	m.set_shader_parameter("fade", fade if pipes else 1.0)
	m.set_shader_parameter("see", see * fade if pipes else see)
	veil.modulate.a = 0.0 if pipes else see


# --- Running ------------------------------------------------------------------------------------

func open(source: GameSource) -> void:
	game = source
	st = GameState.new()
	hud.st = st
	hud.hammer_reserve = source.hammer_reserve
	hud.picking = -1
	peek = false
	peek_wide = false
	many.open(source)
	game.collect()
	refresh()


## Start of a drawn frame, before the game steps. `input` is false while a menu is on top.
func step(delta: float, input: bool) -> void:
	now += delta
	if game == null:
		return
	_listen(delta, input)
	if many.visible:
		game.advance(delta, many.step(delta, hands, input), input)       # a tap on the item: see ConsolesView
		return
	_move_pointer(delta, input)
	var pens: Array[Vector2i] = [GameSource.NO_TOUCH, GameSource.NO_TOUCH, GameSource.NO_TOUCH, GameSource.NO_TOUCH]
	if input:
		var t := _touch(delta)
		pens[t.z] = Vector2i(t.x, t.y)
	game.advance(delta, pens, input and hud.picking < 0)


## On the way back to the map, after a level, a Toad house or another world. A visitor's file is not touched: the game belongs to the first player
static func saves_itself(ev: Array, st: GameState, first: int) -> bool:
	return ev.has("scene") and st.scene == "map" and st.battle.is_empty() and first == 0 and UiSettings.num("autosave") == 1


## The microphone, only while the game listens to it and the player has turned it on. With several players on this PC it is
## that of the one with the keyboard and the mouse, else player 1's.
func _listen(delta: float, input: bool) -> void:
	var on := UiSettings.num("mic") == 1
	var strength := CoreMic.shared().step(delta, on and st.mic and input, UiSettings.values.micname, UiSettings.num("micgain"))
	if on or strength > 0:
		var who := 0
		if many.visible and CoreInput.shared().keyboard_plays():
			for d in CoreInput.shared().devices:
				if d.kind == CoreNames.KEYBOARD: who = CoreInput.shared().seat(d)
		game.blow(who, strength)


## How to blow, with the button of the controller used last.
static func blow_words() -> String:
	return UiText.t("hud.blow.mic" if UiSettings.num("mic") == 1 else "hud.blow") % (preload("res://scripts/core/blow_hint.gd") as GDScript).button_name()


## Runs after the runner (see process_priority), so a new picture is shown in the same drawn frame.
func _process(_delta: float) -> void:
	if game:
		game.collect()
		if not _nothing_new(): refresh()
		tags.show_names(names if not many.visible and UiSettings.num("nametags") == 1 else [])


## Most drawn pictures lie between two steps of the game. Then everything refresh() looks at is as it was.
var _was := []

func _nothing_new() -> bool:
	var turn := game.turn()
	if turn < 0 or _key == "" or many.visible or walters.visible or UiEgg.walters or lies_over() or wants_sub() or bottom.visible:
		_was = []
		return false
	var now := [turn, size, peek, peek_wide, hud.picking, game.draws_itself(), game.main_size(), game.main_picture(), UiSettings.num("layout"), UiSettings.num("wall"), UiSettings.num("mic")]
	if now == _was: return true
	_was = now
	return false


func refresh() -> void:
	hud.friend = game.connection()
	var old := st.reserve
	st.me = game.first_player()
	st.here = game.players_here()
	var current := game.state()
	var credits_tick := int(current.get("credits_tick", 0))
	if credits_tick > 0 and game is RunnerSource:
		expansion_titles.present(game.expansion_roll, credits_tick, (game as RunnerSource).roll_art, int(current.get("roll_coins", current.get("coins", 0))), current.has("roll_coins"))
	else:
		expansion_titles.present(game.expansion_roll, credits_tick)
	var ev := st.update(current)
	if saves_itself(ev, st, game.first_player()): CoreDsOptions.auto_save()
	var words: String = hud.friend.get("message", "") if many.visible or not hud.shown() else ""
	if words != _told:
		_told = words
		told.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		told.queue_redraw()
	if many.visible:
		many.blowing = st.mic
		many.refresh()
		return
	hud.happened(ev, old)
	if ev.has("saved") and game.on_note.is_valid(): game.on_note.call(UiText.t("pause.saved"))
	if ev.has("waits") and game.on_note.is_valid(): game.on_note.call(UiText.t("coop.waits"))
	course_card.show_now(card() and game.has_method("in_3d") and game.in_3d())
	fixed.on = game.draws_itself() and st.scene == "level"
	fixed.lower = 20.0 if HudWiiu.usable() else 0.0      # its score stands up there
	if not fixed.on: fixed.clear()
	hud.menu_here = st.paused and (fixed.on or hud.menu_here and st.page[0] > 3)
	# Messages in the words of the game. And beside the lower screen of the DS its upper one: the scene in 3D fills the window, it was black there
	game.show_over(fixed, hud.menu_here and st.page[0] > 3 or st.scene in ["level", "map"] and (peek or UiSettings.num("layout") != 0))
	if ev.has("scene"):
		if not peek_wide or not can_peek_wide(): peek = false; peek_wide = false      # who plays on in the wide DS picture keeps it in the next place
		hud.picking = -1
	var follow := follows() or game.main_on_top()
	if place.has("strip") and card(): follow = game.main_on_top()      # it does not change sides when the game prepares the level
	top.texture = game.main_picture() if follow else game.sub_picture()
	bottom.texture = game.sub_picture() if follow else game.main_picture()
	var covered := is_dark()
	var light_now := Color.BLACK if covered else Color.WHITE
	top.self_modulate = light_now
	bottom.self_modulate = light_now
	hud.modulate.a = 0.0 if covered and st.scene == "map" else 1.0        # a map comes all at once
	if lies_over(): _look_below()
	else: see = 0.0
	if place.has("strip"): _look_at_strip()
	var key := "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [across(), covered, card(), strip(), wall_behind(), lies_over(), game.draws_itself(), st.sub, st.mic, [peek, peek_wide], size, game.main_size(), st.hud_in_picture, game.main_on_top(), side_paper(), st.crew.size()]
	if key != _key:
		_key = key
		arrange()
	if wants_sub() or UiSettings.num("layout") != 0:
		over.queue_redraw()
	if UiEgg.walters or walters.visible:
		walters.visible = UiEgg.walters and not own and (follows() or game.main_on_top())
		walters.queue_redraw()


## 22 high over a mushroom of 16, so nothing of it looks out. He leans the way he walks.
func _draw_walters() -> void:
	var spots = game.state().get("mushrooms", []) if game else []
	var face := UiEgg.picture(true)
	if not spots is Array or face == null: return
	var k := top.size.y / maxf(game.main_size().y, 1.0)
	var s := Vector2(face.get_size()) * (22.0 * k / face.get_height())
	for i in range(0, spots.size() - 1, 2):
		var at := Vector2(float(spots[i]) / 4096.0 + game.ds_left(), float(spots[i + 1]) / 4096.0 - 8.5) * k
		walters.draw_set_transform(at, sin(now * 7.0 + i) * 0.12)
		walters.draw_texture_rect(face, Rect2(-s / 2.0, s), false)
	walters.draw_set_transform(Vector2.ZERO)


# --- Touch --------------------------------------------------------------------------------------

func tap(p: Vector2i, who := 0) -> void:
	_taps.append(Vector3i(p.x, p.y, who))


## x, y and whose touch it is.
func _touch(delta: float) -> Vector3i:
	const NONE := Vector3i(-1, -1, 0)
	if follows() and game and not game.main_on_top():
		_taps.clear()
		return NONE    # the action is on the lower screen, where the original has nothing to touch
	if not _taps.is_empty():
		_tap_t += minf(delta, TAP * 0.5)    # one slow picture must not swallow the whole tap
		var p := _taps[0]
		if _tap_t > TAP * 1.5:      # a short pause after each tap, so the next one counts as new
			_taps.pop_front()
			_tap_t = 0.0
		return p if _tap_t > 0.0 and _tap_t <= TAP else NONE
	if mouse_down and mouse_at.x >= 0:
		return Vector3i(int(mouse_at.x), int(mouse_at.y), 0)
	if pointer_down and place.get("sub", Rect2()).has_area():
		return Vector3i(int(pointer.x), int(pointer.y), 0)
	return NONE


func sub_visible() -> bool:
	return bottom.visible


func to_sub(px: Vector2) -> Vector2:
	if in_strip():
		for half: Array in HALVES:
			var part := Rect2(place.strip.position + half[1] * place.dot, half[0].size * place.dot)
			if part.has_point(px): return (half[0].position + (px - part.position) / place.dot).clamp(Vector2.ZERO, Vector2(255, 191))
		return Vector2(-1, -1)
	var r: Rect2 = place.get("sub", Rect2())
	if not r.has_area() or not r.has_point(px):
		return Vector2(-1, -1)
	return ((px - r.position) / r.size * Vector2(256, last_line - first_line) + Vector2(0, first_line)).clamp(Vector2.ZERO, Vector2(255, 191))


func _move_pointer(delta: float, input: bool) -> void:
	if not input or not sub_visible():
		pointer_down = false
		return
	push_pointer(stick, delta)


## Stick to pointer: slow near the centre for aiming, fast at the edge.
static func pushed(at: Vector2, v: Vector2, delta: float) -> Vector2:
	var n := v.length()
	var k := clampf((n - 0.18) / 0.8, 0.0, 1.0)
	var speed := (0.4 + 0.12 * UiSettings.num("pointer")) * 300.0 * k * k
	return (at + v / maxf(n, 0.001) * speed * delta).clamp(Vector2.ZERO, Vector2(255, 191))


func push_pointer(v: Vector2, delta: float) -> void:
	if v.length() < 0.18:
		return
	pointer = pushed(pointer, v, delta)
	pointer_seen = now
	UiNav.device = "xbox" if UiNav.device in ["mouse", "keys"] else UiNav.device


## The one Touch button: uses the item in a level, opens the world list on the map, presses the pointer elsewhere.
## who: the player whose controller it was, when several play on this PC, 0 to 3.
func touch_button(down: bool, who := 0) -> void:
	if not down:
		pointer_down = false
		return
	if sub_visible() and not (st.scene == "level" and st.sub == "panel" and (who > 0 or st.crew.size() > 2)):      # there is one pointer, but everybody has an item
		pointer_down = true
		pointer_seen = now
	elif st.scene == "level":
		tap(HudView.ITEM_SPOT, who)
	elif st.scene == "map":
		pick(hud.picking < 0)


func pick(on: bool) -> void:
	hud.picking = st.world - 1 if on else -1
	UiSound.play("open" if on else "back")


## Menu steps for the world list. True when used.
func nav(a: StringName) -> bool:
	if hud.picking < 0:
		return false
	match a:
		&"left", &"up", &"right", &"down":
			var d := 1 if a in [&"right", &"down"] else -1
			var i := hud.picking
			for n in 8:
				i = posmod(i + d, 8)
				if st.worlds[i]:
					break
			if i != hud.picking:
				hud.picking = i
				UiSound.play("cursor")
		&"accept":
			choose_world(hud.picking)
		&"back", &"alt":
			pick(false)
	return true


func choose_world(i: int) -> void:
	if not st.worlds[i]:
		UiSound.play("no")
		return
	hud.picking = -1
	tap(HudView.WORLD_SPOTS[i])


func set_mouse(px: Vector2) -> void:
	if many.visible:
		many.mouse(px)
		return
	mouse_at = to_sub(px)
	if hud.picking >= 0:
		var a := hud.area_at(px)
		if a.begins_with("world") and a != "worlds" and st.worlds[int(a[5])]:
			hud.picking = int(a[5])


func click(px: Vector2, down: bool) -> void:
	if many.visible:
		many.click(px, down)
		return
	set_mouse(px)
	if not down:
		mouse_down = false
		return
	if mouse_at.x >= 0:
		mouse_down = true
		return
	var a := hud.area_at(px)
	if a.begins_with("item"):               # "item", "item2" ...: of the players in st.crew
		var n := maxi(int(a.trim_prefix("item")) - 1, 0)
		var who: int = st.crew[n].mine if n < st.crew.size() else 0
		if who >= 0: tap(HudView.ITEM_SPOT, who)
	elif a == "worlds":
		pick(hud.picking < 0)
	elif a.begins_with("world"):
		choose_world(int(a[5]))
	elif hud.picking >= 0:
		pick(false)


# --- Drawing ------------------------------------------------------------------------------------

## The wallpaper beside the pictures, -1 when something else is shown there. A match of Mario vs. Luigi has none on the DS.
func side_paper() -> int:
	return st.wallpaper if UiSettings.num("wall") == 0 and st.wallpaper > 0 and st.battle.is_empty() and MenuWall.image(st.wallpaper) else -1


## The wall of the DS game around its two screens, in its own styles: 0 to 4 the one of the lower screen, 5 the one of the menus. -1: something
## else is there.
func wall_behind() -> int:
	if own or place.is_empty() or game == null or not st.battle.is_empty(): return -1
	if place.has("strip"): return st.wallpaper if MenuWall.image(st.wallpaper) else -1
	if not UiStyles.is_ds(UiStyles.now()) or UiSettings.num("wall") != 0 or not place.get("sub", Rect2()).has_area() or lies_over(): return -1
	if st.sub in ["panel", "map"]: return st.wallpaper if MenuWall.image(st.wallpaper) else -1
	return 5 if MenuSkinDs.menu_wall() else -1


static func _wall(which: int) -> Texture2D: return MenuSkinDs.menu_wall() if which == 5 else MenuWall.texture(which)


## How bright the game shows the lower screen right now: it goes dark at the start and the end of a level. Measured where there is only wall.
func _look_at_strip() -> void:
	var dots := game.sub_dots()
	var wall := MenuWall.image(st.wallpaper)
	if dots.size() < 256 * 192 * 4 or wall == null: return
	var best := Vector2i(4, 189)
	for x in range(4, 256, 21):
		for y in [100, 189]:
			if wall.get_pixel(x, y).v > wall.get_pixelv(best).v: best = Vector2i(x, y)
	var o := (best.y * 256 + best.x) * 4
	light = clampf(maxf(dots[o], maxf(dots[o + 1], dots[o + 2])) / 255.0 / maxf(wall.get_pixelv(best).v, 0.05), 0.0, 1.0)
	if card(): light = 0.0
	var m := low.material as ShaderMaterial
	m.set_shader_parameter("light", light)
	m.set_shader_parameter("wall", MenuWall.texture(st.wallpaper))
	paper.modulate = Color.WHITE * clampf(light / DIM, 0.0, 1.0)
	paper.modulate.a = 1.0


func _draw_low() -> void:
	if not in_strip() or game.sub_picture() == null: return
	for half: Array in HALVES:
		low.draw_texture_rect_region(game.sub_picture(), Rect2(place.strip.position + half[1] * place.dot, half[0].size * place.dot), half[0])


## The wall, with dots as large as those of the screen it belongs to, and the pictures on it like in a frame.
func _draw_wall(which: int) -> void:
	var t := _wall(which)
	var q: float = place.dot if place.has("strip") else maxf(1.0, place.sub.size.y / 192.0)
	var from: Vector2 = place.strip.position if place.has("strip") else place.sub.position
	var list := [[Rect2(Vector2.ZERO, size), Rect2(-from / q, size / q)]]
	if which in [MenuWall.BIG_FACE, MenuWall.FIRST_COURSE]: list = MenuWall.pieces(which, size, place.main, 0.0)      # pictures, no patterns
	(paper.material as ShaderMaterial).set_shader_parameter("zoom", maxf(1.0, list[0][0].size.x / list[0][1].size.x))
	for one: Array in list: paper.draw_texture_rect_region(t, one[0], one[1], MenuWall.SHADE, false, false)
	for r: Rect2 in [place.main, place.sub]:
		if not r.has_area(): continue
		for i in 4: paper.draw_rect(r.grow(q * (4 - i)), Color(0, 0, 0, 0.10 + 0.08 * i))
		paper.draw_rect(r.grow(q), Color.BLACK)


func _draw_paper() -> void:
	if wall_behind() >= 0:
		_draw_wall(wall_behind())
		return
	var which := side_paper()
	if own or which < 0 or place.is_empty():
		return
	var list := MenuWall.pieces(which, size, place.main, 0.0 if place.sub.has_area() else place.main.position.x)
	(paper.material as ShaderMaterial).set_shader_parameter("zoom", maxf(1.0, list[0][0].size.x / list[0][1].size.x))
	for one: Array in list:
		paper.draw_texture_rect_region(MenuWall.texture(which), one[0], one[1], MenuWall.SHADE, false, false)


## Behind a page that lies over the picture: the picture darker, and the frame of the DS around the page.
func _draw_veil() -> void:
	if not lies_over() or pipes or not place.sub.has_area(): return
	veil.draw_rect(place.main, Color(0, 0, 0, 0.45))
	var dot := maxf(1.0, roundf(place.sub.size.y / 192.0))
	veil.draw_rect(place.sub.grow(dot * 3.0), Color.BLACK)
	veil.draw_rect(place.sub.grow(dot * 2.0), Color.WHITE)
	veil.draw_rect(place.sub.grow(dot), Color.BLACK)


## Beside the pictures: the wallpaper, the scene of the menu out of focus and dark, or black.
func _draw() -> void:
	var over_all: bool = place.get("hud", "none") == "over" and place.main.size.x >= size.x - 2.0 and place.main.size.y >= size.y - 2.0
	if over_all or own or wall_behind() >= 0:
		return
	var d := MenuDraw.on(self, UiScreen.scale_for(size))
	if UiSettings.num("wall") == 1 or is_dark() or card() and game.has_method("in_3d") and game.in_3d():      # the card belongs to the black
		d.rect(Rect2(Vector2.ZERO, size / d.k), Color.BLACK)
		return
	if side_paper() < 0:
		MenuBack.prepare(d.k)
		MenuBack.draw_side(d, size / d.k, now)
	for r: Rect2 in [place.get("main", Rect2()), place.get("sub", Rect2())]:
		if r.has_area():
			var u := Rect2(r.position / d.k, r.size / d.k)
			d.soft(u, 0, 40, Color(0, 0.02, 0.08, 0.7))
			if MenuDraw.skin != "ds": d.rrect(u.grow(3), 3, Color8(12, 16, 34))


func foot() -> Array:
	var f := []
	if st.sub == "touch" or (peek and st.scene in ["level", "map"]):
		f.append(["touch", "hud.point"])
	if peek or st.sub == "touch":
		f.append(["peek", "hud.both" if peek and peek_wide else "back" if peek else "hud.swap"])
	f.append(["menu", "hud.menu"])
	return f


## Help bar below both pictures.
func _draw_told() -> void:
	if _told == "":
		return
	var d := MenuDraw.on(told, UiScreen.scale_for(size))
	var w := minf(MenuDraw.text_w(_told, 0.46) + 80.0, size.x / d.k - 20.0)
	d.info(_told, Rect2((size.x / d.k - w) / 2.0, size.y / d.k / 2.0 - 32, w, 64), 0.46)


func _draw_help() -> void:
	if panels.is_empty() and wants_sub() and UiSettings.num("layout") == 0 and not lies_over():
		var d := MenuDraw.on(help, UiScreen.scale_for(size))
		if st.mic:
			var words := blow_words()
			var w := MenuDraw.text_w(words, 0.36) + 50.0
			d.info(words, Rect2(size.x / d.k - MenuDraw.M - w, size.y / d.k - 70, w, 46), 0.36, MenuDraw.GOLD)
		d.hint(foot().map(func(f): return [f[0], UiText.t(f[1])]), Vector2(MenuDraw.M, size.y / d.k - 70))


func _draw_pointer() -> void:
	if not sub_visible() or (now - pointer_seen > 4.0 and not pointer_down) or UiNav.device == "mouse":
		return
	var r: Rect2 = place.sub
	var d := MenuDraw.on(over, UiScreen.scale_for(size))
	var at := (r.position + (pointer - Vector2(0, first_line)) / Vector2(256, last_line - first_line) * r.size) / d.k
	d.snap = false
	if pointer_down:
		d.line(Rect2(at - Vector2(17, 17), Vector2(34, 34)), 17, 3.5, Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9))
	d.icon("hand", at + Vector2(6.3, 22.0 + (2.0 if pointer_down else 0.0)), 50)
