class_name MenuSkinWiiu
## The menus with the pictures and letters of the player's own New Super Mario Bros. U: cloud buttons, the yellow corners around the
## chosen one, blue windows, dark bands. Sizes and colours are those of its layout files, which use the same 1280 x 720 units.
## The pack is made by wiiu_menu_pack.gd when the player's files are read.

const Pack := preload("res://scripts/core/hd/wii/wiiu_menu_pack.gd")
const Distance := preload("res://scripts/core/hd/wii/wiiu_distance.gd")

const EDGE_BUTTON := Color8(100, 180, 200)
const LOW_BUTTON := Color8(213, 235, 243)
const EDGE_CARD := Color8(92, 166, 187)
const LOW_CARD := Color8(230, 250, 255)
const SHADE := Color8(20, 50, 100, 160)
const WINDOW := [Color8(0, 110, 220), Color8(0, 60, 172)]
const FRAME := [Color8(57, 156, 255), Color8(19, 110, 255)]
const GUIDE := Color8(60, 60, 60)
const YELLOW := Color8(255, 230, 0)

static var _folder := ""
static var _pics := {}
static var _fonts := {}          # name -> {tex, cell, size, letters, cap}


static func folder() -> String:
	var r := WiiUFiles.root()
	return r.path_join("menu") if r != "" else ""


## Are the menus of the chosen files there? Files that were read before 1.0.4 do not have them.
static func usable() -> bool:
	return FileAccess.file_exists(folder().path_join(Pack.INFO)) if folder() != "" else false


static func refresh() -> void:
	_pics.clear()
	_fonts.clear()


static func pic(n: String) -> Texture2D:
	if PlayerLook.MARK in n: return PlayerLook.texture(pic(PlayerLook.bare(n)), PlayerLook.look_in(n))
	if _folder != folder():
		refresh()
		_folder = folder()
	if not _pics.has(n):
		var path := _folder.path_join(n + ".png")
		var img := Image.load_from_file(path) if FileAccess.file_exists(path) else null
		if img: img.generate_mipmaps()
		_pics[n] = ImageTexture.create_from_image(img) if img else null
	return _pics[n]


static func _font(n: String) -> Dictionary:
	if _folder != folder(): pic("button")
	if not _fonts.has(n):
		var info = JSON.parse_string(FileAccess.get_file_as_string(_folder.path_join(Pack.INFO)))
		var f: Dictionary = info.fonts.get(n, {}) if info is Dictionary and info.has("fonts") else {}
		if not f.is_empty(): f.tex = pic("font_" + n)
		_fonts[n] = f
	return _fonts[n]


# --- Letters ------------------------------------------------------------------------------------

## Titles have the thick letters of the game, when they are all there.
static func font_for(s: String, scale: float) -> Dictionary:
	if scale >= 0.7:
		var f := _font("title")
		if not f.is_empty():
			var fine := true
			for i in s.length():
				if s[i] != " " and not f.letters.has(str(s.unicode_at(i))): fine = false
			if fine: return f
	return _font("text")


static func grow(f: Dictionary, scale: float) -> float:
	return MenuDraw.EM * MenuDraw.CAP * scale / (f.cap[1] - f.cap[0] + 1.0)


static func width(s: String, scale: float) -> float:
	var f := font_for(s, scale)
	if f.is_empty(): return 0.0
	var w := 0.0
	for i in s.length():
		var l: Array = f.letters.get(str(s.unicode_at(i)), [])
		w += l[3] if l.size() else f.cell[0] * 0.32
	return w * grow(f, scale)


## `at`: left edge and foot of the capital letters, in units.
static func write(d: MenuDraw, s: String, at: Vector2, scale: float, cols: Array, own := 0.0) -> void:
	var f := font_for(s, scale if own == 0.0 else own)
	if f.is_empty() or f.tex == null: return
	var g := grow(f, scale) * d.k * d.zoom
	var foot := d.at_px(at)
	var x := foot.x
	var y: float = foot.y - (f.cap[1] + 1.0) * g
	var col := d.c(cols[0] if cols.size() < 2 else (cols[0] as Color).lerp(cols[-1], 0.25))
	var pts := PackedVector2Array(); var uvs := PackedVector2Array(); var idx := PackedInt32Array(); var tint := PackedColorArray()
	var size := Vector2(f.size[0], f.size[1])
	for i in s.length():
		var l: Array = f.letters.get(str(s.unicode_at(i)), [])
		if l.is_empty():
			x += f.cell[0] * 0.32 * g
			continue
		var spot := Vector2(l[0] * (f.cell[0] + 1.0), l[1] * (f.cell[1] + 1.0))
		var n := pts.size()
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var part := q * Vector2(f.cell[0] + 1.0, f.cell[1] + 1.0)
			pts.append(Vector2(x + (l[2] - 1.0) * g, y - g) + part * g)
			uvs.append((spot + part) / size)
			tint.append(col)
		idx.append_array(PackedInt32Array([n, n + 1, n + 2, n, n + 2, n + 3]))
		x += l[3] * g
	if pts.size(): RenderingServer.canvas_item_add_triangle_array(d.ci.get_canvas_item(), idx, pts, tint, uvs, PackedInt32Array(), PackedFloat32Array(), (f.tex as Texture2D).get_rid())


static func plain(s: String) -> String:
	return s.replace("\u00a0", " ").replace("\u2019", "'")


# --- Parts --------------------------------------------------------------------------------------

static func _quad(d: MenuDraw, t: Texture2D, r: Rect2, src: Rect2, top: Color, low: Color) -> void:
	var b := d.px(r)
	var size := t.get_size()
	var pts := PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)])
	var uvs := PackedVector2Array([src.position / size, Vector2(src.end.x, src.position.y) / size, src.end / size, Vector2(src.position.x, src.end.y) / size])
	RenderingServer.canvas_item_add_triangle_array(d.ci.get_canvas_item(), PackedInt32Array([0, 1, 2, 0, 2, 3]), pts, PackedColorArray([d.c(top), d.c(top), d.c(low), d.c(low)]), uvs, PackedInt32Array(), PackedFloat32Array(), t.get_rid())


## A strip from one picture of its left end: that end, its last column stretched, and the end again the other way round.
static func strip(d: MenuDraw, n: String, r: Rect2, top: Color, low: Color) -> void:
	var t := pic(n)
	if t == null or d.ci == null: return
	var s := t.get_size()
	var e := minf(s.x * r.size.y / s.y, r.size.x / 2.0)
	_quad(d, t, Rect2(r.position, Vector2(e, r.size.y)), Rect2(0, 0, s.x, s.y), top, low)
	_quad(d, t, Rect2(r.position.x + e, r.position.y, r.size.x - 2 * e, r.size.y), Rect2(s.x - 1.5, 0, 1, s.y), top, low)
	_quad(d, t, Rect2(r.end.x - e, r.position.y, e, r.size.y), Rect2(s.x, 0, -s.x, s.y), top, low)


## A frame from the pictures of its two left corners. grow: size of a corner against the picture.
static func frame(d: MenuDraw, up: String, down: String, r: Rect2, top: Color, low: Color, inner: Array, size := 1.0) -> void:
	var a := pic(up); var b := pic(down)
	if a == null or b == null or d.ci == null: return
	var e := a.get_size() * size
	e *= minf(1.0, minf(r.size.x / 2.0 / e.x, r.size.y / 2.0 / e.y))
	var s := a.get_size()
	var mid := Color(lerp(top, low, 0.5))
	for side in 2:
		var x := r.position.x if side == 0 else r.end.x - e.x
		var u := Rect2(0, 0, s.x, s.y) if side == 0 else Rect2(s.x, 0, -s.x, s.y)
		_quad(d, a, Rect2(x, r.position.y, e.x, e.y), u, top, top.lerp(low, e.y / r.size.y))
		_quad(d, b, Rect2(x, r.end.y - e.y, e.x, e.y), u, low.lerp(top, e.y / r.size.y), low)
		_quad(d, a, Rect2(x, r.position.y + e.y, e.x, r.size.y - 2 * e.y), Rect2(u.position.x, s.y - 1.5, u.size.x, 1), top.lerp(low, e.y / r.size.y), low.lerp(top, e.y / r.size.y))
	_quad(d, a, Rect2(r.position.x + e.x, r.position.y, r.size.x - 2 * e.x, e.y), Rect2(s.x - 1.5, 0, 1, s.y), top, mid if inner.is_empty() else top)
	_quad(d, b, Rect2(r.position.x + e.x, r.end.y - e.y, r.size.x - 2 * e.x, e.y), Rect2(s.x - 1.5, 0, 1, s.y), low, low)
	if inner.size(): d.grad(Rect2(r.position + e, r.size - e * 2.0), inner[0], inner[1])


static func button(d: MenuDraw, label: String, r: Rect2, on_it: bool, sc: float, picture: String, enabled: bool) -> void:
	if d.ci == null: return
	var big := Rect2(r.position - Vector2(6, r.size.y * 0.17), r.size + Vector2(12, r.size.y * 0.36))
	strip(d, "button_shade", Rect2(big.position + Vector2(-4, 9), big.size + Vector2(8, 0)), SHADE, SHADE)
	strip(d, "button", big, Color.WHITE if enabled else Color8(150, 160, 175), LOW_BUTTON if enabled else Color8(130, 140, 155))
	if on_it: cursor(d, r.grow(2))
	var x0 := 0.0
	if picture != "":
		x0 = r.size.y * 1.45
		if picture == "vs":
			d.icon("im_luijiIcon_01", r.position + Vector2(r.size.y * 1.3, r.size.y * 0.46), r.size.y * 0.78)
			d.icon("im_marioIcon_01", r.position + Vector2(r.size.y * 0.72, r.size.y * 0.52), r.size.y * 0.78)
			x0 = r.size.y * 1.7
		else: d.icon(picture, r.position + Vector2(r.size.y * 0.9, r.size.y / 2.0), r.size.y * 0.8)
	d.text(label, Vector2(r.position.x + x0 + (r.size.x - x0) / 2.0, r.get_center().y), sc, [Color.WHITE] if enabled else [Color8(190, 196, 205)], 1, 1, r.size.x - x0 - 34.0)


## The yellow corners.
static func cursor(d: MenuDraw, r: Rect2) -> void:
	var t := pic("cursor")
	if t == null or d.ci == null: return
	var s := t.get_size()
	var e := clampf(r.size.y * 0.62, 30.0, 80.0)
	for x in 2:
		for y in 2:
			_quad(d, t, Rect2(r.position.x - e * 0.3 if x == 0 else r.end.x - e * 0.7, r.position.y - e * 0.3 if y == 0 else r.end.y - e * 0.7, e, e),
				Rect2(0.0 if x == 0 else s.x, 0.0 if y == 0 else s.y, s.x if x == 0 else -s.x, s.y if y == 0 else -s.y), Color.WHITE, Color.WHITE)


static func card(d: MenuDraw, r: Rect2, on_it: bool) -> void:
	if d.ci == null: return
	d.soft(Rect2(r.position + Vector2(0, 10), r.size), 40, 24, Color(SHADE, 0.5))
	frame(d, "card_top", "card_low", r.grow(8), Color.WHITE, LOW_CARD, [Color.WHITE, LOW_CARD])
	if on_it: cursor(d, r.grow(4))


static func window(d: MenuDraw, b: Rect2) -> void:
	if d.ci == null: return
	d.soft(Rect2(b.position + Vector2(0, 16), b.size), 40, 40, Color(0, 0, 0, 0.45))
	d.fill(b, 34, [[0.0, WINDOW[0]], [1.0, WINDOW[1]]])
	frame(d, "window_top", "window_low", b.grow(10), FRAME[0], FRAME[1], [])


static func guide(d: MenuDraw, r: Rect2, a := 0.9) -> void:
	d.fill(r, minf(r.size.y / 2.0, 25.0), [[0.0, Color(GUIDE, a)], [1.0, Color(GUIDE, a * 0.8)]])


# --- Background ---------------------------------------------------------------------------------

## The grassland of the game behind every page, and the dark bands at the top and the bottom.
static func back(d: MenuDraw, v: Vector2, now: float, what: String, title: bool) -> void:
	var y0 := (v.y - MenuDraw.H) / 2.0
	match what:
		"low":
			d.ramp(Rect2(Vector2.ZERO, v), [[0.0, Color8(64, 160, 240)], [1.0, Color8(180, 230, 255)]])
			if d.ci is Node: _scene(d.ci as Node, d, v)
		"top":
			if title: return
			for part in [["head", y0 - 52.0, 164.0], ["foot", y0 + 720.0 - 71.0, 94.0]]:
				var t := pic(part[0])
				if t == null: continue
				var w: float = t.get_width() * part[2] / t.get_height()
				var x := 0.0
				while x < v.x:
					_quad(d, t, Rect2(x, part[1], w, part[2]), Rect2(Vector2.ZERO, t.get_size()), Color.WHITE, Color.WHITE)
					x += w


static var _far: Node3D
static var _home: Node

## One 3D scene for all pages. It belongs to the window and stays between them.
static func _scene(from: Node, d: MenuDraw, v: Vector2) -> void:
	var t := far_picture(from)
	if t: d.image(t, Rect2(Vector2.ZERO, v))


static func far_picture(from: Node) -> Texture2D:
	if from == null or not from.is_inside_tree(): return null
	if _far == null or not is_instance_valid(_far):
		var f := Distance.new()
		if not f.open(WiiUFiles.root().path_join("content/Common"), "Isiyama_3", Distance.TITLE) and not f.open(WiiUFiles.root().path_join("content/Common"), "Nohara", {"eye": Vector3(0, 230, 900), "lens": 32.0}):
			f.free()
			return null
		_far = f
		from.get_viewport().add_child.call_deferred(f)
		return null
	return _far.picture()


## Every drawn frame of a page: the scene glides past slowly.
static func glide(from: Node, now: float) -> void:
	if MenuDraw.skin != "wiiu" or far_picture(from) == null: return
	_far.glide(0.0, from.get_viewport().get_visible_rect().size)


static func rest() -> void:
	if _far and is_instance_valid(_far): _far.queue_free()
	_far = null
