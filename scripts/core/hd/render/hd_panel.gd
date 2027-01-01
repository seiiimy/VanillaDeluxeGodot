class_name HdPanel
extends CanvasLayer
## Questions of the game over the 3D world map ("Save?"): its own pictures, large, sharp and in the middle of the window. Only
## what belongs to the panel is drawn, counters are the HUD's.

const DS := Vector2(256.0, 192.0)
const PLATE := Rect2(14, 40, 228, 112)   # where the DS darkens the picture
const SHADER := preload("shaders/hd_panel.gdshader")

static var dress := Callable()   # (Control): draws the window of the style in place of the dark plate, set by the interface
static var write := Callable()   # (Control, lines of DsWords, corner of the DS picture in the window, size of a dot): the words in the letters of the style
var shown := false
const A_AT := Vector2(220, 135)      # the middle of the A of the DS in a box that only tells something
static var press := Callable()   # (Control, place of its middle in the window): the button of the style that closes a box
var _words := Control.new()
var _button := Vector2.INF       # where it stands, in dots of the DS
var _lines := []                 # what is written, [] = the pictures of the game are shown
var _answered := false           # Yes and No are among them
var _read := 0                   # which pictures were read
var _said := {}                  # hash of pictures -> [lines, with Yes and No]
var _pool: Array[TextureRect] = []
var _root := Control.new()
var _plate := Panel.new()       # the DS makes its dark plate with a window effect, not with pictures
var _box := StyleBoxFlat.new()


func _init() -> void:
	layer = -1            # over the 3D picture, under the HUD and every menu
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_box.bg_color = Color(0.04, 0.03, 0.05, 0.74)
	_box.border_color = Color(0.95, 0.95, 0.92, 0.95)
	_box.anti_aliasing = true
	_plate.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if dress.is_valid() else _box)
	_plate.draw.connect(func() -> void: if dress.is_valid(): dress.call(_plate))
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_plate)
	_words.set_anchors_preset(Control.PRESET_FULL_RECT)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # the letters come out of a picture: they had steps at their edges (reports of 28 and 30 Dec)
	_words.draw.connect(func() -> void: if write.is_valid() and not _lines.is_empty(): write.call(_words, _lines, Vector2((_words.size.x - DS.x * _words.size.y / DS.y) * 0.5, 0.0), _words.size.y / DS.y))
	_words.draw.connect(func() -> void: if press.is_valid() and _button != Vector2.INF: press.call(_words, Vector2((_words.size.x - DS.x * _words.size.y / DS.y) * 0.5, 0.0) + _button * _words.size.y / DS.y))
	_root.add_child(_words)
	visible = false


## The large sprites are pieces of what is written. Together they are one picture that can be read. The same words are read only once
func _look(s: PackedInt32Array, key: PackedInt64Array, sprites: HdSprites) -> void:
	var parts := [_pieces(s).keys()]
	parts.append_array(_answers(s))
	for p: Array in parts:
		for n in p.size(): p[n] = [key[p[n]], s[p[n] * HdSprites.Col.SIZE + HdSprites.Col.X], s[p[n] * HdSprites.Col.SIZE + HdSprites.Col.Y]] if sprites._pictures.has(key[p[n]]) else []
	var sig := hash([parts, _root.size])
	if sig == _read: return
	_read = sig
	if not _said.has(sig):
		if _said.size() > 60: _said.clear()
		var lines := _words_of(parts[0], sprites)
		var under := []                                     # Yes and No, each for itself: they stand side by side
		for i in range(1, parts.size()): under.append_array(_words_of(parts[i], sprites))
		var all := not lines.is_empty() and parts.size() > 1 and under.size() == parts.size() - 1
		_said[sig] = [lines + under if all else lines, all]
	_lines = _said[sig][0]
	_answered = _said[sig][1]
	_words.queue_redraw()


## all: [picture, x, y]
static func _words_of(all: Array, sprites: HdSprites) -> Array:
	var page := Image.create_empty(int(DS.x), int(DS.y), false, Image.FORMAT_RGBA8)
	for a: Array in all:
		if a.is_empty(): continue
		var t: Texture2D = (sprites._pictures[a[0]] as ShaderMaterial).get_shader_parameter("picture")
		var img := t.get_image()
		if img.is_compressed(): img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		page.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(roundi(a[1] / 4096.0), roundi(a[2] / 4096.0)))
	return DsWords.read(page)


## The sprites with the words: the wide ones, and the narrow ones that end a long line right beside them. index -> true
static func _pieces(s: PackedInt32Array) -> Dictionary:
	const C := HdSprites.Col
	var out := {}
	var ends := {}      # where a wide piece ends, as [x, y, height]
	for i in s.size() / C.SIZE:
		var o := i * C.SIZE
		if s[o + C.W] < 64 or s[o + C.H] < 32 or s[o + C.FLAGS] & HdSprites.Flag.AFFINE: continue
		out[i] = true
		ends[[s[o + C.X] + s[o + C.W] * 4096, s[o + C.Y], s[o + C.H]]] = true
	for i in s.size() / C.SIZE:
		var o := i * C.SIZE
		if s[o + C.W] == 32 and not s[o + C.FLAGS] & HdSprites.Flag.AFFINE and ends.has([s[o + C.X], s[o + C.Y], s[o + C.H]]): out[i] = true
	return out


## The answers under a question, Yes at the left and No at the right: their sprites. [] without any
static func _answers(s: PackedInt32Array) -> Array:
	const C := HdSprites.Col
	var left := []; var right := []
	for i in s.size() / C.SIZE:
		var o := i * C.SIZE
		if s[o + C.W] != 32 or s[o + C.H] != 16 or s[o + C.FLAGS] & HdSprites.Flag.AFFINE: continue
		var middle := Vector2(s[o + C.X], s[o + C.Y]) / 4096.0 + Vector2(16, 8)
		if middle.y > 116.0 and PLATE.has_point(middle): (left if middle.x < 128.0 else right).append(i)
	return [left, right].filter(func(a: Array) -> bool: return not a.is_empty())


## The large sprites of the panel, together. Empty without one.
static func frame(s: PackedInt32Array) -> Rect2:
	var out := Rect2()
	for o in range(0, s.size() - HdSprites.Col.SIZE + 1, HdSprites.Col.SIZE):
		if s[o + HdSprites.Col.W] < 64 or s[o + HdSprites.Col.H] < 32: continue
		var r := Rect2(s[o + HdSprites.Col.X] / 4096.0, s[o + HdSprites.Col.Y] / 4096.0, s[o + HdSprites.Col.W], s[o + HdSprites.Col.H])
		out = r if out.size == Vector2.ZERO else out.merge(r)
	return out


func update(feed: HdFeed, sprites: HdSprites) -> void:
	var s: PackedInt32Array = feed.lists.get("w_sprite", PackedInt32Array())
	var key: PackedInt64Array = feed.lists.get("w_sprite_key", PackedInt64Array())
	var panel := frame(s)
	shown = panel.size != Vector2.ZERO
	visible = shown
	if not shown: return
	if write.is_valid(): _look(s, key, sprites)
	var written := write.is_valid() and not _lines.is_empty()
	# The pieces with the words reach far below the last line: around written words the window is as large as on the DS, and lies on nothing else
	panel = PLATE if written else panel.merge(PLATE)
	if written:
		for l: Dictionary in _lines: panel = panel.merge(Rect2(l.box).grow(6.0))
	var window := _root.get_viewport_rect().size if _root.is_inside_tree() else DS
	var k := window.y / DS.y
	var left := (window.x - DS.x * k) * 0.5
	_plate.position = Vector2(left, 0) + panel.position * k
	_plate.size = panel.size * k
	_box.set_corner_radius_all(int(5.0 * k))
	_box.set_border_width_all(maxi(1, int(1.2 * k)))
	panel = panel.grow(3.0)
	_words.visible = written
	var button := Vector2.INF
	var pieces := _pieces(s) if written else {}
	if written and _answered:
		for a: Array in _answers(s): for i: int in a: pieces[i] = true
	var n := 0
	for i in range(key.size() - 1, -1, -1):   # the list goes from front to back
		var o := i * HdSprites.Col.SIZE
		var at := Vector2(s[o + HdSprites.Col.X], s[o + HdSprites.Col.Y]) / 4096.0
		var size := Vector2(s[o + HdSprites.Col.W], s[o + HdSprites.Col.H])
		var box := Vector2(s[o + HdSprites.Col.BOX_W], s[o + HdSprites.Col.BOX_H])
		var middle := at + box * 0.5
		if not sprites._pictures.has(key[i]) or not panel.has_point(middle) or at.x + box.x > 241.0: continue   # that is the touch button
		if pieces.has(i): continue
		if written and size.x <= 32.0 and middle.distance_to(A_AT) < 8.0:      # the button that closes it: it gets the one of the style
			button = middle.round()
			continue
		if n == _pool.size():
			var t := TextureRect.new()
			t.material = ShaderMaterial.new()
			(t.material as ShaderMaterial).shader = SHADER
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.stretch_mode = TextureRect.STRETCH_SCALE
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_root.add_child(t)
			_pool.append(t)
		var r := _pool[n]
		n += 1
		r.visible = true
		r.texture = (sprites._pictures[key[i]] as ShaderMaterial).get_shader_parameter("picture")
		r.flip_h = s[o + HdSprites.Col.FLAGS] & HdSprites.Flag.HFLIP != 0
		r.flip_v = s[o + HdSprites.Col.FLAGS] & HdSprites.Flag.VFLIP != 0
		var grow := Vector2.ONE   # the arrows grow and shrink a little
		if s[o + HdSprites.Col.FLAGS] & HdSprites.Flag.AFFINE:
			var a := s[o + HdSprites.Col.PA] / 256.0
			var d := s[o + HdSprites.Col.PD] / 256.0
			if absf(a) > 0.05 and absf(d) > 0.05:
				grow = Vector2(1.0 / absf(a), 1.0 / absf(d))
				r.flip_h = a < 0.0
				r.flip_v = d < 0.0
		r.size = size * grow * k
		r.position = Vector2(left, 0) + (middle - size * grow * 0.5) * k
		var alpha := s[o + HdSprites.Col.ALPHA]
		(r.material as ShaderMaterial).set_shader_parameter("strength", ((alpha + 1.0) / 16.0 if alpha > 0 else 0.72) if s[o + HdSprites.Col.FLAGS] & HdSprites.Flag.BLEND else 1.0)
	if button != _button:
		_button = button
		_words.queue_redraw()
	for i in range(n, _pool.size()): _pool[i].visible = false
