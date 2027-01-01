class_name HudOver
extends Control
## What the DS game keeps at a fixed place of its upper screen while a level runs: the bar of Mega Mario, "Mario Clear", "Time Up" and
## others. In the 3D styles that screen is not shown, so these pictures are laid over the 3D scene, at their place and with clean
## outlines. Coins and time are left out, the HUD has them.
##
##     over.take(lists)       # HdFeed.lists of this step

const COUNTERS := 3            # class number of what draws coins and time
const ROOM := Vector2i(384, 224)      # the DS screen and what sticks out on its sides
const AT := Vector2i(64, 16)          # its corner in there
const LEAST := 2.0
const BANNER := 0x12          # class number of what slides "Mario Clear" in. "Time Up" is of the same class, but grows in the middle
const CLEAR := "COURSE CLEAR!"      # what the Wii U game says there, whoever it was

## Like hd_sprite.gdshader: the outline of a small picture is a clean curve at any size, its colours stay as they are.
const SMOOTH := "shader_type canvas_item;
uniform float fade = 0.0;
global uniform float hd_dots;
void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	vec2 at = UV * vec2(size) - 0.5;
	ivec2 c = ivec2(floor(at + 0.5));
	float cover = 0.0, all = 0.0, have = 0.0, deep = 0.0;
	vec3 sum = vec3(0.0);
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		ivec2 p = c + ivec2(x, y);
		vec4 s = p.x < 0 || p.y < 0 || p.x >= size.x || p.y >= size.y ? vec4(0.0) : texelFetch(TEXTURE, p, 0);
		vec2 d = vec2(c + ivec2(x, y)) - at;
		float r = dot(d, d), wide = exp(-r / 0.9), w = exp(-r * 2.6) * s.a;
		cover += wide * step(0.25, s.a); all += wide; deep += w * s.a;
		sum += s.rgb * w; have += w;
	}
	float a = cover / all, edge = max(fwidth(a), 0.002);
	vec4 own = c.x < 0 || c.y < 0 || c.x >= size.x || c.y >= size.y ? vec4(0.0) : texelFetch(TEXTURE, c, 0);
	if (hd_dots > 0.5) COLOR = own * vec4(1.0, 1.0, 1.0, COLOR.a);
	else COLOR = vec4(have > 0.0001 ? sum / have : vec3(0.0), clamp((a - 0.5) / edge + 0.5, 0.0, 1.0) * (have > 0.0001 ? deep / have : 0.0)) * vec4(1.0, 1.0, 1.0, COLOR.a);
	// Words come and go at the edges of the DS screen. In a wide window these are in the middle of the picture: there they fade
	if (fade > 0.0 && size.x == 384) COLOR.a *= smoothstep(0.0, fade, UV.x * 384.0 - 64.0) * smoothstep(0.0, fade, 320.0 - UV.x * 384.0);
}"

var on := false                # a 3D style draws the level now
var lower := 0.0               # what the DS has at the upper edge stands so many dots lower: there the HUD of the Wii U style has its score
var _pictures := {}            # key -> Image
var _sig := 0
var _cut := false              # words stand half out of the DS screen
var _still := 0                # so many steps nothing has moved
const GONE := 6                # then words that are on their way out are gone: the game leaves the last letters at the edge until the level closes
var _flat: ImageTexture        # all that is not turned or enlarged, as one picture: no seams between its parts
var _turned := []              # [texture, Transform2D, alpha]
var _canvas: Image
var _kept := {}                # key -> ImageTexture
var _said := 0                 # steps since the words of the Wii U game stand there, 0 = they do not
var _words := Control.new()    # without the outline of small pictures


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SMOOTH
	material = m
	resized.connect(queue_redraw)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_words.set_anchors_preset(Control.PRESET_FULL_RECT)
	_words.draw.connect(_draw_words)
	add_child(_words)


## True while there is something to show.
func busy() -> bool: return visible and (_flat != null or _said > 0 or not _turned.is_empty())


func clear() -> void:
	if _sig != 0: queue_redraw()
	_sig = 0
	_flat = null
	_turned.clear()
	_say(false)


func _say(there: bool) -> void:
	var now := mini(_said + 1, 14) if there else 0
	if now != _said: _words.queue_redraw()
	_said = now


func _draw_words() -> void:
	if _said == 0: return
	var d := MenuDraw.on(_words, UiScreen.scale_for(size))
	var v := size / d.k
	var t := _said / 14.0
	var grow := 1.0 + 0.9 * pow(1.0 - t, 3.0) - 0.16 * sin(t * PI)      # it comes from in front and settles
	d.alpha = minf(1.0, t * 2.5)
	HudWiiu.say(d, "title", CLEAR, Vector2(v.x / 2.0, v.y * 0.29), Vector2(92, 104) * grow, [Color("fff35a"), Color("ff9a14")], 1, 3.0, v.x - 80.0, [Vector2(0, 5), Color(0, 0, 0, 0.55)])


func take(lists: Dictionary) -> void:
	var s: PackedInt32Array = lists.get("w_sprite", PackedInt32Array())
	var key: PackedInt64Array = lists.get("w_sprite_key", PackedInt64Array())
	const C := HdSprites.Col
	for i in key.size():                       # new pictures come only once
		var o := i * C.SIZE
		if s[o + C.PIXELS] >= 0 and not _pictures.has(key[i]):
			var n := s[o + C.W] * s[o + C.H] * 4
			_pictures[key[i]] = Image.create_from_data(s[o + C.W], s[o + C.H], false, Image.FORMAT_RGBA8, (lists.w_sprite_pixels as PackedByteArray).slice(s[o + C.PIXELS], s[o + C.PIXELS] + n))
	if not on:
		clear()
		return
	var mine := []
	var sig := hash(lower)
	var own := HudWiiu.usable() and HudWiiu.has_line("title", CLEAR)
	var clear_now: bool = false
	for i in key.size():
		var o := i * C.SIZE
		var flags := s[o + C.FLAGS]
		if flags & HdSprites.Flag.SCREEN == 0 or flags & HdSprites.Flag.WINDOW or s[o + C.KIND] == COUNTERS or not _pictures.has(key[i]): continue
		if own and s[o + C.KIND] == BANNER and (flags & HdSprites.Flag.AFFINE == 0 or _said > 0):      # in between they swell once
			clear_now = clear_now or flags & HdSprites.Flag.AFFINE != 0 or s[o + C.X] > 0 and s[o + C.X] + (s[o + C.W] << 12) < 256 << 12
			continue
		mine.append(i)
		for c: int in [C.FLAGS, C.X, C.Y, C.PRIORITY, C.ALPHA, C.PA, C.PB, C.PC, C.PD]: sig = hash([sig, s[o + c]])
		sig = hash([sig, key[i]])
	if mine.is_empty() and not clear_now:
		clear()
		return
	_say(clear_now)
	if sig == _sig:
		_still += 1
		if _cut and _still == GONE:
			_flat = null
			queue_redraw()
		return
	_sig = sig
	_still = 0
	_cut = false
	queue_redraw()
	_turned.clear()
	mine.reverse()                             # the first of the DS's list lies on top
	mine.sort_custom(func(a: int, b: int) -> bool: return s[a * C.SIZE + C.PRIORITY] > s[b * C.SIZE + C.PRIORITY] or s[a * C.SIZE + C.PRIORITY] == s[b * C.SIZE + C.PRIORITY] and a > b)
	var flat := false
	if _canvas == null: _canvas = Image.create_empty(ROOM.x, ROOM.y, false, Image.FORMAT_RGBA8)
	_canvas.fill(Color(0, 0, 0, 0))
	for i: int in mine:
		var o := i * C.SIZE
		var flags := s[o + C.FLAGS]
		var image: Image = _pictures[key[i]]
		var at := Vector2(s[o + C.X], s[o + C.Y]) / 4096.0
		if at.y + s[o + C.BOX_H] <= 28.0: at.y += lower
		var alpha := (s[o + C.ALPHA] + 1) / 16.0 if s[o + C.ALPHA] else 0.6 if flags & HdSprites.Flag.BLEND else 1.0
		if flags & HdSprites.Flag.AFFINE and [s[o + C.PA], s[o + C.PB], s[o + C.PC], s[o + C.PD]] != [256, 0, 0, 256] or alpha < 1.0:
			var turn := Transform2D()
			if flags & HdSprites.Flag.AFFINE:  # the DS matrix goes from the screen to the picture
				turn = Transform2D(Vector2(s[o + C.PA], s[o + C.PC]) / 256.0, Vector2(s[o + C.PB], s[o + C.PD]) / 256.0, Vector2.ZERO)
				if absf(turn.determinant()) < 0.0001: continue
				turn = turn.affine_inverse()
			else: turn = Transform2D(Vector2(-1.0 if flags & HdSprites.Flag.HFLIP else 1.0, 0), Vector2(0, -1.0 if flags & HdSprites.Flag.VFLIP else 1.0), Vector2.ZERO)
			if not _kept.has(key[i]): _kept[key[i]] = ImageTexture.create_from_image(image)
			_turned.append([_kept[key[i]], turn, at + Vector2(s[o + C.BOX_W], s[o + C.BOX_H]) / 2.0, alpha])
			continue
		if flags & (HdSprites.Flag.HFLIP | HdSprites.Flag.VFLIP):
			image = image.duplicate()
			if flags & HdSprites.Flag.HFLIP: image.flip_x()
			if flags & HdSprites.Flag.VFLIP: image.flip_y()
		_canvas.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(at.round()) + AT)
		_cut = _cut or at.x < 0.0
		flat = true
	if not flat: _flat = null
	elif _flat == null: _flat = ImageTexture.create_from_image(_canvas)
	else: _flat.update(_canvas)


## Pixels of the window for one of the DS, and where its corner is: the middle of the DS screen stands in the middle of the window.
func dot() -> float: return maxf(minf(size.y / 192.0, size.x / 256.0), 0.1)


func _draw() -> void:
	var k := dot()
	var corner := Vector2(size.x / 2.0 - 128.0 * k, 0.0)
	(material as ShaderMaterial).set_shader_parameter("fade", 20.0 if corner.x > 8.0 * k else 0.0)
	if _flat: draw_texture_rect(_flat, Rect2(corner - Vector2(AT) * k, Vector2(ROOM) * k), false)
	for q: Array in _turned:
		var t: Transform2D = q[1]
		draw_set_transform_matrix(Transform2D(t.x * k, t.y * k, corner + q[2] * k))
		var s: Vector2 = q[0].get_size()
		draw_texture_rect(q[0], Rect2(-s / 2.0, s), false, Color(1, 1, 1, q[3]))
	draw_set_transform_matrix(Transform2D())
