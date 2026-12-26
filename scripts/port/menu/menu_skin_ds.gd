class_name MenuSkinDs
## The menu drawn like the DS game: its brick wall, flat plates with rivets and its own letters, all in whole dots of the DS.
## Wall, colours and letters are read from the player's ROM. Only the pages the DS game does not have use this. Its own menus
## are shown by the game itself.

const DOT := 3.0                # units of one DS dot
const WALL_TILES := "/uiStudio/d_2d_UI_O_2P_game_boot_b_d_ncg.bin"
const WALL_COLOURS := "/uiStudio/d_2d_UI_O_2P_game_boot_b_d_ncl.bin"
const WALL_MAP := "/uiStudio/d_2d_UI_O_2P_game_boot_kabe_b_d_nsc.bin"
const DARK_ROWS := Rect2(0, 160, 256, 32)          # of the wall: its lower band
const LIGHT_ROWS := Rect2(0, 64, 256, 32)
const BLACK := Color8(0, 0, 0)
const YELLOW := Color8(251, 251, 0)
const QUIET := Color8(196, 196, 180)               # letters of a plate that is not chosen
const FIRST := 32
const LAST := 126

## A look into a world shows the two backgrounds of its first level, where the game has them.
const LEVELS := ["A01_1", "B01_1", "C01_1", "D01_1", "E01_1", "F01_1", "G01_1", "H01_1"]
const VIEW := Rect2(0, 288, 512, 192)      # the part of a background of 512 x 512 dots that is on the screen at the start

static var _views := {}
static var _wall: ImageTexture
static var _menu_wall: ImageTexture
static var _dots: Image
static var _atlas := {}         # size in dots -> {fill, edge: textures, cell}
static var _cap := 0            # height of a capital letter in dots, and where it begins
static var _cap_top := 0


static func refresh() -> void:
	_wall = null
	_menu_wall = null
	_views.clear()
	_atlas.clear()
	_cap = 0


static func usable() -> bool:
	return RomStore.is_ready() and NitroFont.shared() != null


## Screen pixels of one DS dot.
static func dot(k: float) -> float: return maxf(1.0, roundf(DOT * k))


# --- Wall ---------------------------------------------------------------------------------------

static func wall() -> Texture2D:
	if _wall == null:
		var img := MenuWall.compose(WALL_TILES, WALL_COLOURS, WALL_MAP)
		if img: _wall = ImageTexture.create_from_image(img)
	return _wall


## The wall of the game's own menus on the lower screen: Select a Game, the files, the options.
static func menu_wall() -> Texture2D:
	if _menu_wall == null:
		_dots = MenuWall.compose("/uiStudio/d_2d_UI_O_menu_common_b_d_ncg.bin", "/uiStudio/d_2d_UI_O_menu_common_b_d_ncl.bin", "/uiStudio/d_2d_UI_O_menu_common_kabe_b_d_nsc.bin", false, 13)
		if _dots: _menu_wall = ImageTexture.create_from_image(_dots)
	return _menu_wall


static func wall_dot(at: Vector2i) -> Color: return _dots.get_pixelv(at) if menu_wall() else Color.WHITE


static func _bricks(d: MenuDraw, r: Rect2, rows: Rect2) -> void:
	var t := wall()
	if d.ci == null or t == null: return
	var p := dot(d.k)
	var box := d.px(r)
	box = Rect2(box.position.round(), box.size.round())
	d.ci.draw_set_transform(Vector2.ZERO)
	var y := box.position.y
	while y < box.end.y:
		var x := box.position.x
		var h := minf(rows.size.y, (box.end.y - y) / p)
		while x < box.end.x:
			var w := minf(rows.size.x, (box.end.x - x) / p)
			d.ci.draw_texture_rect_region(t, Rect2(x, y, w * p, h * p), Rect2(rows.position, Vector2(w, h)), d.c(Color.WHITE), false, true)
			x += rows.size.x * p
		y += rows.size.y * p


static func back(d: MenuDraw, v: Vector2, what: String) -> void:
	if what != "low": return
	var y0 := (v.y - MenuDraw.H) / 2.0
	_bricks(d, Rect2(0, 0, v.x, v.y), LIGHT_ROWS)
	_bricks(d, Rect2(0, 0, v.x, y0 + 129.0), DARK_ROWS)
	_bricks(d, Rect2(0, y0 + 618.0, v.x, v.y - y0 - 618.0), DARK_ROWS)


static func view(d: MenuDraw, r: Rect2, world: int) -> void:
	if d.ci == null: return
	var t := scenery(world)
	if t == null: return
	var b := d.px(r)
	b = Rect2(b.position.round(), b.size.round())
	var p := maxf(1.0, roundf(b.size.y / VIEW.size.y * 1.2))
	var part := b.size / p
	d.ci.draw_texture_rect_region(t, b, Rect2(VIEW.position.x, VIEW.end.y - part.y, minf(part.x, 512.0), part.y), d.c(Color.WHITE), false, true)


static func scenery(world: int) -> Texture2D:
	if not _views.has(world):
		var img := backgrounds(world)
		_views[world] = ImageTexture.create_from_image(img) if img else null
	return _views[world]


## Both pictures draw from the same store of tiles, as in the memory of the DS: 256 to 575 those of the near one, from 576 those of
## the far one, and the far one has its sky from the tiles of the other. Rows 8 and 9 are the colours of the near one, 10 and 11 of the far one.
static func backgrounds(world: int) -> Image:
	var cfg := NsmbLevelBuilder.config_for(LEVELS[clampi(world, 0, 7)])
	if cfg.is_empty(): return null
	var tiles := {}
	var colours := {}
	for b: Dictionary in cfg.backgrounds:
		tiles[int(b.tile_offset)] = NdsRom.lz77(RomStore.get_file(b.ncg))
		colours[int(b.palette_base)] = NdsRom.lz77(RomStore.get_file(b.ncl))
	var out := PackedByteArray()
	out.resize(512 * 512 * 4)
	for b: Dictionary in cfg.backgrounds:
		var m := NdsRom.lz77(RomStore.get_file(b.nsc))
		for k in range(int(VIEW.position.y) / 8 * 64, mini(m.size() / 2, 64 * 64)):
			var v := m.decode_u16(k * 2)
			var first := 576 if v & 1023 >= 576 else 256
			var base := 10 if v >> 12 >= 10 else 8
			var g: PackedByteArray = tiles.get(first, PackedByteArray())
			var c: PackedByteArray = colours.get(base, PackedByteArray())
			var from := ((v & 1023) - first) * 64
			var row := ((v >> 12) - base) * 512
			if from < 0 or from + 64 > g.size() or row < 0: continue
			for i in 64:
				var n := g[from + i]
				if n == 0 or row + n * 2 + 1 >= c.size(): continue
				var col := c.decode_u16(row + n * 2)
				var at := ((k / 64 * 8 + (7 - i / 8 if v & 0x800 else i / 8)) * 512 + k % 64 * 8 + (7 - i % 8 if v & 0x400 else i % 8)) * 4
				for part in 3:
					var x := col >> (5 * part) & 31
					out[at + part] = x << 3 | x >> 2
				out[at + 3] = 255
	return Image.create_from_data(512, 512, false, Image.FORMAT_RGBA8, out)


# --- Plates -------------------------------------------------------------------------------------

## The colour of a plate as the DS has it: full when chosen, dark when not.
static func face(col: Color, on_it: bool) -> Color:
	var h := col.h
	if col.s < 0.25: return Color8(150, 150, 150) if on_it else Color8(96, 96, 96)
	return Color.from_hsv(h, minf(1.0, col.s * 1.15 + 0.1), 0.98 if on_it else 0.46)


static func plate(d: MenuDraw, r: Rect2, col: Color, rivets := true) -> void:
	if d.ci == null: return
	var p := dot(d.k) * d.zoom
	var b := d.px(r)
	b = Rect2(b.position.round(), b.size.round())
	var ci := d.ci
	ci.draw_rect(Rect2(b.position + Vector2(p, p), b.size), d.c(BLACK))
	ci.draw_rect(b, d.c(BLACK))
	var q := b.grow(-p)
	ci.draw_rect(q, d.c(col))
	ci.draw_rect(Rect2(q.position, Vector2(q.size.x, p)), d.c(col.lightened(0.45)))
	ci.draw_rect(Rect2(q.position, Vector2(p, q.size.y)), d.c(col.lightened(0.45)))
	ci.draw_rect(Rect2(q.position.x, q.end.y - p, q.size.x, p), d.c(col.darkened(0.35)))
	ci.draw_rect(Rect2(q.end.x - p, q.position.y, p, q.size.y), d.c(col.darkened(0.35)))
	if rivets and b.size.x > p * 24.0 and b.size.y > p * 12.0:
		for at: Vector2 in [q.position + Vector2(p * 2, p * 2), Vector2(q.end.x - p * 3, q.position.y + p * 2), Vector2(q.position.x + p * 2, q.end.y - p * 3), q.end - Vector2(p * 3, p * 3)]:
			ci.draw_rect(Rect2(at + Vector2(p, p) * 0.0, Vector2(p, p)), d.c(col.lightened(0.6)))
			ci.draw_rect(Rect2(at + Vector2(0, p), Vector2(p, p)), d.c(col.darkened(0.5)))


## The black box of the DS menus, with its white line and cut corners.
static func box(d: MenuDraw, r: Rect2, a := 1.0) -> void:
	if d.ci == null: return
	var p := dot(d.k)
	var b := d.px(r)
	b = Rect2(b.position.round(), b.size.round())
	var black := d.c(Color(BLACK, a)); var white := d.c(Color.WHITE)
	d.ci.draw_rect(b.grow(-p), black)
	d.ci.draw_rect(Rect2(b.position.x + 2 * p, b.position.y, b.size.x - 4 * p, p), white)
	d.ci.draw_rect(Rect2(b.position.x + 2 * p, b.end.y - p, b.size.x - 4 * p, p), white)
	d.ci.draw_rect(Rect2(b.position.x, b.position.y + 2 * p, p, b.size.y - 4 * p), white)
	d.ci.draw_rect(Rect2(b.end.x - p, b.position.y + 2 * p, p, b.size.y - 4 * p), white)
	for c: Vector2 in [Vector2(p, p), Vector2(b.size.x - 2 * p, p), Vector2(p, b.size.y - 2 * p), Vector2(b.size.x - 2 * p, b.size.y - 2 * p)]:
		d.ci.draw_rect(Rect2(b.position + c, Vector2(p, p)), white)


static func button(d: MenuDraw, label: String, col: Color, r: Rect2, on_it: bool, sc: float, enabled: bool) -> void:
	plate(d, r, face(col, on_it) if enabled else Color8(84, 84, 84))
	d.text(label, r.get_center(), sc, [YELLOW] if on_it and enabled else [QUIET], 1, 1, r.size.x - 34.0)


# --- Letters ------------------------------------------------------------------------------------

static func _measure() -> void:
	if _cap: return
	var f := NitroFont.shared()
	var top := 99; var low := 0
	for y in f._ch:
		for x in f._cw:
			if f.dot(f._glyph("H".unicode_at(0)), x, y):
				top = mini(top, y); low = maxi(low, y)
	_cap = maxi(1, low - top + 1)
	_cap_top = top


## Whole screen pixels for one dot of the letters at a text size, never less than one.
static func grain(scale: float, k: float) -> int:
	_measure()
	return maxi(1, roundi(MenuDraw.EM * MenuDraw.CAP * scale * k * 0.96 / _cap + 0.12))


## Titles and the words on plates have thick letters.
static func is_thick(cols: Array, scale: float) -> bool:
	return cols == MenuDraw.ORANGE and scale >= 0.9 or cols[0] in [YELLOW, QUIET]


static func width(s: String, scale: float, k: float) -> float:
	return run(s, false) * grain(scale, k) / k


## In dots.
static func run(s: String, thick: bool) -> float:
	return NitroFont.shared().width(s) + (s.length() if thick else 0)


static func _sheet(m: int, thick: bool) -> Dictionary:
	var key := m * 2 + int(thick)
	if _atlas.has(key): return _atlas[key]
	var f := NitroFont.shared()
	var cell := Vector2i(f._cw + 3, f._ch + 2)
	var per := 16
	var n := LAST - FIRST + 1
	var size := Vector2i(per * cell.x, ceili(n / float(per)) * cell.y)
	var fill := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8); fill.fill(Color(1, 1, 1, 0))
	var edge := fill.duplicate() as Image
	for i in n:
		var g := f._glyph(FIRST + i)
		var at := Vector2i(i % per, i / per) * cell + Vector2i.ONE
		for y in f._ch:
			for x in f._cw:
				if not f.dot(g, x, y): continue
				fill.set_pixelv(at + Vector2i(x, y), Color.WHITE)
				if thick: fill.set_pixelv(at + Vector2i(x + 1, y), Color.WHITE)
				for ey in range(-1, 2):
					for ex in range(-1, 3 if thick else 2): edge.set_pixelv(at + Vector2i(x + ex, y + ey), Color.WHITE)
	for img: Image in [fill, edge]: img.resize(size.x * m, size.y * m, Image.INTERPOLATE_NEAREST)
	_atlas[key] = {"fill": ImageTexture.create_from_image(fill), "edge": ImageTexture.create_from_image(edge), "cell": cell * m, "per": per}
	return _atlas[key]


## `at`: left edge and foot of the capital letters in screen pixels.
static func write(d: MenuDraw, s: String, at: Vector2, m: int, col: Color, edge: Color, thick := false) -> void:
	var f := NitroFont.shared()
	var sheet := _sheet(m, thick)
	var cell: Vector2 = sheet.cell
	var y := at.y - (_cap_top + _cap + 1) * m
	for layer in (2 if edge.a > 0.0 else 1):
		var x := at.x
		var ink := edge if edge.a > 0.0 and layer == 0 else col
		var t: Texture2D = sheet.edge if edge.a > 0.0 and layer == 0 else sheet.fill
		for i in s.length():
			var code := s.unicode_at(i)
			var g := f._glyph(code)
			if code > FIRST and code <= LAST:
				var n := code - FIRST
				d.ci.draw_texture_rect_region(t, Rect2(Vector2(x + (f._left(g) - 1) * m, y), cell), Rect2(Vector2(n % sheet.per, n / sheet.per) * cell, cell), d.c(ink), false, true)
			x += (f._adv(g) + (2 if thick else 1)) * m


static func plain(s: String) -> String:
	return s.replace("\u00a0", " ").replace("\u2019", "'").replace("\u00a9", "(c)").replace("\u2122", "")
