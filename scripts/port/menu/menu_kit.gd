class_name PortMenuKit
## Piezas del menú (estilo New Super Mario Bros. Wii) hechas en tiempo de ejecución con los archivos
## del jugador: letra y texturas del Wii (PortWiiAssets) y gráficos de la ROM (RomStore).
## Nada de esto se guarda en el proyecto. Coordenadas de diseño: 1280×720.

const W := 1280
const H := 720
const TOP := 150            # fin de la franja de arriba
const MID0 := 170           # franja central
const MID1 := 590
const M := 48               # margen izquierdo/derecho
const GS := "Layout/gameScene/gameScene.arc"
const SI := "Layout/stockItem/stockItem.arc"
const GOLD := [Color8(255, 240, 60), Color8(255, 165, 0)]
const WHITE := [Color8(255, 255, 255), Color8(232, 232, 232)]
const ORANGE := [Color8(255, 236, 60), Color8(255, 150, 0)]

static var _cache := {}


static func wii() -> bool:
	return PortWiiAssets.available()


static func tex(arc: String, tpl: String) -> Texture2D:
	return PortWiiAssets.texture(arc, tpl) if wii() else null


# --- Letra del Wii (mj2d01_marioFont): degradado de color y borde -------------------------------

static func _widths() -> Dictionary:
	if _cache.has("cwdh"):
		return _cache.cwdh
	var out := {}
	PortWiiAssets.glyph("A")  # carga los datos de la fuente
	var d: PackedByteArray = PortWiiAssets._font.get("_d", PackedByteArray())
	var j := 0
	while d.size() > 0:
		j = PortWiiAssets._find_from(d, "CWDH", j)
		if j < 0:
			break
		var a := PortWiiAssets._u16(d, j + 8)
		var b := PortWiiAssets._u16(d, j + 10)
		for i in range(b - a + 1):
			var o := j + 16 + i * 3
			out[a + i] = [d[o] if d[o] < 128 else d[o] - 256, d[o + 1], d[o + 2]]
		j += 4
	_cache.cwdh = out
	return out


## Texto con la letra del Wii. h = alto en px; colores arriba/abajo; borde oscuro.
static func text(s: String, h: float, cols: Array = ORANGE, outline := Color8(0, 0, 0)) -> Texture2D:
	var key := "t|%s|%d|%s|%s|%s" % [s, int(h), cols[0], cols[1], outline]
	if _cache.has(key):
		return _cache[key]
	var t: Texture2D = null
	if wii():
		var wd := _widths()
		var glyphs := []
		var wsum := 0
		for ch in s:
			var gi := PortWiiAssets._cmap(PortWiiAssets._font["_d"], ch.unicode_at(0))
			var g: Texture2D = PortWiiAssets.glyph(ch)
			var w3: Array = wd.get(gi, [0, 40, 40])
			glyphs.append([g, w3])
			wsum += int(w3[2])
		var gh := 63
		var img := Image.create_empty(maxi(wsum + 60, 1), gh, false, Image.FORMAT_RGBA8)
		var x := 0
		for e in glyphs:
			if e[0] != null:
				var gimg: Image = e[0].get_image()
				gimg.convert(Image.FORMAT_RGBA8)
				img.blend_rect(gimg, Rect2i(Vector2i.ZERO, gimg.get_size()), Vector2i(x + int(e[1][0]), 0))
			x += int(e[1][2])
		# color: intensidad alta = relleno con degradado, baja = borde
		for y in gh:
			var k := float(y) / gh
			var fill: Color = cols[0].lerp(cols[1], k)
			for xx in img.get_width():
				var c := img.get_pixel(xx, y)
				if c.a <= 0.0:
					continue
				var col := outline.lerp(fill, c.r)
				col.a = c.a
				img.set_pixel(xx, y, col)
		var used := img.get_used_rect()
		if used.size.x > 0:
			img = img.get_region(used)
		var sc := h / 63.0
		img.resize(maxi(1, int(img.get_width() * sc)), maxi(1, int(img.get_height() * sc)), Image.INTERPOLATE_LANCZOS)
		t = ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


## Nodo con texto: la letra del Wii si está, o una Label normal si no.
static func label(s: String, h: float, cols: Array = WHITE, outline := Color8(0, 0, 0)) -> Control:
	var t := text(s, h, cols, outline)
	if t != null:
		var r := TextureRect.new()
		r.texture = t
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size = t.get_size()
		return r
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", int(h * 0.8))
	l.add_theme_color_override("font_color", cols[0])
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", int(h * 0.15))
	return l


# --- Barras redondeadas del Wii (im_miniWindowBar), teñidas --------------------------------------

static func bar(size: Vector2, col: Color, gloss := true) -> Control:
	var root := Control.new()
	root.size = size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := tex(GS, "im_miniWindowBar_32_400_00.tpl")
	if t != null:
		var n := NinePatchRect.new()
		n.texture = t
		n.patch_margin_left = 14
		n.patch_margin_right = 14
		n.patch_margin_top = 14
		n.patch_margin_bottom = 14
		n.size = size
		n.self_modulate = col
		root.add_child(n)
		if gloss:
			var g := NinePatchRect.new()
			g.texture = t
			g.patch_margin_left = 14
			g.patch_margin_right = 14
			g.patch_margin_top = 14
			g.patch_margin_bottom = 4
			g.size = Vector2(size.x, size.y * 0.48)
			g.self_modulate = Color(1, 1, 1, 0.22)
			root.add_child(g)
	else:
		var p := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(size.y / 2.5))
		p.add_theme_stylebox_override("panel", sb)
		p.size = size
		root.add_child(p)
	return root


static func put(parent: Node, c: Control, pos: Vector2) -> Control:
	parent.add_child(c)
	c.position = pos
	return c


## Centra c dentro de la caja (x, y, w, h).
static func center(parent: Node, c: Control, box: Rect2) -> Control:
	return put(parent, c, box.position + (box.size - c.size) / 2.0)


static func icon(tpl: String, h: float, arc := GS) -> Control:
	var t := tex(arc, tpl)
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if t == null:
		r.size = Vector2(h, h)
		return r
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = Vector2(h * t.get_width() / t.get_height(), h)
	return r


## Icono doble de Mario Vs. Luigi: cara de Mario · VS · cara de Luigi.
static func mvl_icon(h: float) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := icon("im_marioIcon_01.tpl", h)
	var l := icon("im_luijiIcon_01.tpl", h)
	var vs := label("VS", h * 0.42, ORANGE)
	put(root, m, Vector2.ZERO)
	put(root, vs, Vector2(m.size.x - 3, (h - vs.size.y) / 2 + 3))
	put(root, l, Vector2(m.size.x + vs.size.x - 6, 0))
	root.size = Vector2(m.size.x + vs.size.x + l.size.x - 6, h)
	return root


# --- Fondos de la ROM ------------------------------------------------------------------------------

## Fondo de la pantalla de título del DS (capas d_2d_I_M_*_demo_castle) en panorámico:
## las capas miden 512 px de ancho y se repiten, así que se amplía la ventana a los lados.
static func title_background() -> Image:
	if _cache.has("title_bg"):
		return _cache.title_bg
	var bld := NsmbLevelBuilder.new(RomStore.get_file)
	# medido con melonDS: desplazamiento de cada capa en la pantalla de título
	var layers := [["back", 576, 10, 274], ["free", 256, 8, 0], ["tikei", 192, 2, 0]]
	const SIDE := 43
	var out := Image.create_empty(256 + 2 * SIDE, 192, false, Image.FORMAT_RGBA8)
	for L in layers:
		var img: Image = bld._render_background({"ncg": "/BG_ncg/d_2d_I_M_%s_demo_castle_ncg.bin" % L[0],
			"ncl": "/BG_ncl/d_2d_I_M_%s_demo_castle_ncl.bin" % L[0],
			"nsc": "/BG_nsc/d_2d_I_M_%s_demo_castle_nsc.bin" % L[0], "tile_offset": L[1], "palette_base": L[2]})
		if img == null:
			continue
		for x in out.get_width():
			var sx := posmod(int(L[3]) - SIDE + x, img.get_width())
			out.blend_rect(img, Rect2i(sx, 288, 1, 192), Vector2i(x, 0))
	_cache.title_bg = out
	return out


## Logo del título: piezas (OBJ 4 bpp) de UI_O_menu_title_logo; posiciones medidas en melonDS.
## [primer tile, ancho, alto (en tiles), paleta, x, y] en la pantalla de arriba del DS.
const LOGO_OBJS := [
	[472, 8, 8, 2, 83, 24], [536, 8, 8, 2, 147, 24], [408, 8, 8, 2, 19, 24], [640, 8, 4, 2, 83, 88],
	[672, 8, 4, 2, 147, 88], [8, 8, 4, 1, 31, 18], [608, 8, 4, 2, 19, 88], [704, 2, 4, 2, 211, 88],
	[390, 4, 4, 2, 219, 88], [600, 2, 4, 2, 211, 56], [83, 4, 1, 0, 120, 36], [205, 4, 1, 0, 98, 73],
	[213, 4, 1, 0, 98, 73], [712, 1, 4, 2, 227, 88], [0, 4, 2, 1, 63, 2], [101, 2, 2, 2, 136, 52],
	[220, 2, 1, 0, 90, 91], [271, 2, 1, 0, 111, 74], [279, 2, 1, 0, 111, 74],
]


static func logo() -> Image:
	if _cache.has("logo"):
		return _cache.logo
	var g := NdsRom.lz77(RomStore.get_file("/uiStudio/UI_O_menu_title_logo_o_u_ncg.bin"))
	var p := NdsRom.lz77(RomStore.get_file("/uiStudio/d_2d_UI_O_menu_title_logo_o_u_ncl.bin"))
	var img := Image.create_empty(256, 140, false, Image.FORMAT_RGBA8)
	if g.size() == 0 or p.size() == 0:
		_cache.logo = img
		return img
	var pal: Array[Color] = []
	for i in p.size() / 2:
		var v := p[i * 2] | (p[i * 2 + 1] << 8)
		pal.append(Color8(((v & 31) << 3) | ((v & 31) >> 2), (((v >> 5) & 31) << 3) | (((v >> 5) & 31) >> 2), (((v >> 10) & 31) << 3) | (((v >> 10) & 31) >> 2)))
	# primero la sombra (paleta 2), encima las letras
	var order := LOGO_OBJS.duplicate()
	order.sort_custom(func(a, b): return (a[3] == 2) and (b[3] != 2))
	for o in order:
		var s: int = o[0]
		var tw: int = o[1]
		var th: int = o[2]
		for k in tw * th:
			var t := s + k
			var X: int = o[4] + (k % tw) * 8
			var Y: int = o[5] + (k / tw) * 8
			for yy in 8:
				for xx in 8:
					var b := g[t * 32 + yy * 4 + xx / 2]
					var c := (b >> 4) if (xx & 1) else (b & 15)
					if c == 0:
						continue
					var px := X + xx
					var py := Y + yy
					if px >= 0 and px < 256 and py >= 0 and py < 140:
						img.set_pixel(px, py, pal[o[3] * 16 + c])
	_cache.logo = img
	return img

