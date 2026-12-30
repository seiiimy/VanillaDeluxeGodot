class_name HudWiiu
## The display of New Super Mario Bros. U during a level and on the world map, with the pictures and digits of the player's own game.
## Places, sizes and colours are those of its layout files GameScene and CourseSelectScene, in their 1280 x 720 units, measured from
## the nearer edge. What only the DS game has, the kept item and the Star Coins to spend, stands where that game has nothing.
##
##   level(d, v, hud)   map(d, v, hud)      d: units are set, v: size of the area in units, hud: its HudView

const W := 1280.0
const NUMBER := Vector2(36.8, 41.6)      # size of the digits
const TITLE := Vector2(55.2, 62.4)       # "World 1-1"
const LABEL := Vector2(30.6, 36.6)       # words on the blue bars
const GOLDEN := [Color.WHITE, Color8(255, 200, 0)]
const PLAIN := [Color.WHITE, Color.WHITE]
const BLACK := Color.BLACK
## The copy of the letters under them: where and which colour
const UNDER := [Vector2(0, 2), Color.BLACK]
const UNDER_MAP := [Vector2(1, 2), Color(0, 0, 0, 0.5)]
const UNDER_BAR := [Vector2(0, -3), Color(0, 0, 0, 0.39)]
const NONE := [Vector2.ZERO, Color(0, 0, 0, 0)]
## Letters: width and height the size stands for, height of the line's foot in a line and in a cell of the picture
const FONTS := {"number": [92.0, 104.0, 82.0, 82.0], "title": [92.0, 104.0, 84.0, 79.0], "text": [51.0, 61.0, 47.0, 46.0], "bare": [51.0, 61.0, 47.0, 46.0]}


static func usable() -> bool:
	return MenuDraw.skin == "wiiu" and MenuSkinWiiu.pic("hud_clock") != null and not MenuSkinWiiu._font("number").is_empty()


static func _wide(s: String, f: Dictionary, sx: float, space: float) -> float:
	var w := 0.0
	for i in s.length():
		var l: Array = f.letters.get(str(s.unicode_at(i)), [])
		w += (float(l[3]) if l.size() else f.cell[0] * 0.32) * sx + (space if i > 0 else 0.0)
	return w


## Hybrid adopts the imported HUD font only when the complete line can be
## drawn. Older or differently localised imports must not lose characters.
static func has_line(font: String, s: String) -> bool:
	var f := MenuSkinWiiu._font(font)
	if f.is_empty() or f.get("tex") == null or not f.get("letters") is Dictionary: return false
	for i in s.length():
		if s[i] != " " and not f.letters.has(str(s.unicode_at(i))): return false
	return true


## A native HUD cell scaled to the old New UI capital height. The number
## atlas has its own fixed digit metrics and no alphabetic cap-height entry.
static func hybrid_size(font: String, scale: float) -> Vector2:
	var m: Array = FONTS[font]
	var cap := 76.0
	if font != "number":
		var bounds: Array = MenuSkinWiiu._font(font).get("cap", [])
		cap = float(bounds[1] - bounds[0] + 1) if bounds.size() == 2 and bounds[1] >= bounds[0] else float(m[1]) * 0.65
	return Vector2(m[0], m[1]) * (MenuDraw.CAP * MenuDraw.EM * scale / maxf(1.0, cap))


## A line as the game writes it. at: left end, middle or right end (align 0, 1, 2) at half height. Returns its width.
static func say(d: MenuDraw, font: String, s: String, at: Vector2, size: Vector2, cols: Array = PLAIN, align := 0, space := 0.0, max_w := 0.0, under := UNDER) -> float:
	var f := MenuSkinWiiu._font(font if font != "bare" else "text")
	if f.is_empty(): return 0.0
	var m: Array = FONTS[font]
	var g := Vector2(size.x / m[0], size.y / m[1])
	var w := _wide(s, f, g.x, space)
	if max_w > 0.0 and w > max_w:
		g *= max_w / w
		space *= max_w / w
		w = max_w
	if under[1].a > 0.0 and d.ci and not d.record: say(d, font, s, at + under[0], size, [under[1], under[1]], align, space, max_w, NONE)
	var x := at.x - w * align / 2.0
	if d.record: d.texts.append({"text": s, "px": d.px(Rect2(x, at.y - size.y * 0.32, w, size.y * 0.64)), "scale": size.y / MenuDraw.EM})
	var tex: Texture2D = f.tex if font != "bare" else _bare()
	if d.ci == null or tex == null: return w
	var top: float = at.y + (m[2] - m[3] - m[1] / 2.0) * g.y
	var cell := Vector2(f.cell[0] + 1.0, f.cell[1] + 1.0)
	var sheet := Vector2(f.size[0], f.size[1])
	var pts := PackedVector2Array(); var uvs := PackedVector2Array(); var idx := PackedInt32Array(); var tint := PackedColorArray()
	for i in s.length():
		var l: Array = f.letters.get(str(s.unicode_at(i)), [])
		if l.is_empty():
			x += f.cell[0] * 0.32 * g.x + space
			continue
		var spot := Vector2(l[0], l[1]) * cell
		var n := pts.size()
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			pts.append(d.at_px(Vector2(x + (l[2] - 1.0) * g.x, top - g.y) + q * cell * g))
			uvs.append((spot + q * cell) / sheet)
			tint.append(d.c(cols[0] if q.y < 0.5 else cols[1]))
		idx.append_array(PackedInt32Array([n, n + 1, n + 2, n, n + 2, n + 3]))
		x += l[3] * g.x + space
	if pts.size(): RenderingServer.canvas_item_add_triangle_array(d.ci.get_canvas_item(), idx, pts, tint, uvs, PackedInt32Array(), PackedFloat32Array(), tex.get_rid())
	return w


## The letters of the text without their black edge, for the words on buttons.
static func _bare() -> Texture2D:
	if MenuSkinWiiu._pics.get("bare") == null:
		var t := MenuSkinWiiu.pic("font_text")
		if t == null: return null
		_paint("bare", t, func(px: PackedByteArray) -> void:
			for i in range(0, px.size(), 4):
				px[i + 3] = px[i]
				px[i] = 255; px[i + 1] = 255; px[i + 2] = 255)
	return MenuSkinWiiu._pics["bare"]


## A copy of a picture with other colours, kept under a name.
static func _paint(n: String, t: Texture2D, how: Callable) -> void:
	var img := t.get_image()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var px := img.get_data()
	how.call(px)
	img = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, px)
	img.generate_mipmaps()
	MenuSkinWiiu._pics[n] = ImageTexture.create_from_image(img)


## A short word on the picture of a key, dark and without an edge. scale as in MenuDraw.text
static func on_key(d: MenuDraw, s: String, at: Vector2, scale: float, ink: Color, max_w: float) -> void:
	var g := MenuSkinWiiu.grow(MenuSkinWiiu._font("text"), scale)
	say(d, "bare", MenuSkinWiiu.plain(s), at, Vector2(51.0, 61.0) * g, [ink, ink], 1, 0.0, max_w, NONE)


## A picture around a point, `size` in units.
static func put(d: MenuDraw, what: String, at: Vector2, size: Vector2, mod := Color.WHITE) -> void:
	var t := MenuSkinWiiu.pic(what)
	if t and d.ci: d.ci.draw_texture_rect(t, d.px(Rect2(at - size / 2.0, size)), false, d.c(mod))


const FACE := [Vector2(57, 57), Vector2(50, 60)]


static func _face(d: MenuDraw, who: int, at: Vector2, look := 0, s := 1.0, mod := Color.WHITE) -> void:
	var n := PlayerLook.name_of("hud_face", who, look)
	if look > 0 and MenuSkinWiiu.pic(n) == null:      # files that were read before 1.0.7
		d.icon(PlayerLook.icon(who, look), at, 54.0 * s, mod)
		return
	put(d, n, at + Vector2(0, who), FACE[who] * s, mod)
	put(d, n, at + Vector2(0, who - 2), FACE[who] * s, mod)


# --- Level --------------------------------------------------------------------------------------

static func level(d: MenuDraw, v: Vector2, hud: HudView) -> void:
	var st := hud.st
	var side := hud.how == "side"
	var x := -30.0 if side else 0.0                                 # beside a 4:3 picture there is less room
	var y := hud.taken / d.k if not hud.counters and not side else 0.0
	var both := 0.0
	if st.battle.is_empty():
		hud.part(d, "lives", Rect2(x + 46, y + 32, 140 + 44.0 * maxi(0, st.crew.size() - 1), 62))
		if st.crew.is_empty(): _face(d, st.character, Vector2(x + 76, y + 61 - hud._pop(hud.life_at) * 7.0), st.look)
		elif side and st.crew.size() > 2:                               # there the number stands below them
			for i in st.crew.size(): _face(d, st.crew[i].character, Vector2(x + 72 + i * 30.0, y + 58 - hud._pop(hud.life_at) * 7.0), st.crew[i].look, 0.62, hud._dim(i))
			both = -30.0
			y += 42.0
		else:
			both = 44.0 * (st.crew.size() - 1)                          # one supply of lives for all
			for i in st.crew.size(): _face(d, st.crew[i].character, Vector2(x + 76 + i * 44.0, y + 61 - hud._pop(hud.life_at) * 7.0), st.crew[i].look, 1.0, hud._dim(i))
		say(d, "title", "\u00d7", Vector2(x + 93 + both, y + 67), NUMBER)
		say(d, "number", "%02d" % st.lives, Vector2(x + 114 + both, y + 67), NUMBER)
	d.origin = hud.area.position
	if not st.battle.is_empty(): hud._battle(d, y + 61.0); hud.duel_course(d, v)
	elif hud._stars() > 0:
		hud.part(d, "stars", Rect2(x + 52, y + 96, 142, 50))
		for i in 3:
			var at := Vector2(x + 76 + i * 47, y + 120)
			put(d, "hud_star_off", at, Vector2(44.8, 44.8))
			if not st.star_coins[i]: continue
			var g := float(st.panel[i]) / 4096.0 if not st.panel.is_empty() else hud._star_scale(i)
			put(d, "im_collectionCoin_01", at + Vector2(0, 3), Vector2(44, 44) * g, BLACK)
			put(d, "im_collectionCoin_01", at, Vector2(44, 44) * g)
	if hud.counters and st.battle.is_empty():         # there the game says itself how many coins there are
		var row := 173.0
		hud.part(d, "coins", Rect2(x + 54, y + row - 22, 106, 46))
		put(d, "hud_coin", Vector2(x + 76, y + row + 3), Vector2(40, 40), BLACK)
		put(d, "hud_coin", Vector2(x + 76, y + row), Vector2(40, 40))
		say(d, "number", "%02d" % st.coins, Vector2(x + 99, y + row + 4), Vector2(36.8, 42.0) * 0.9, GOLDEN)
	if st.has_course() and st.battle.is_empty():
		var below := 212.0 if hud.counters else 162.0
		hud.part(d, "name", Rect2(x + 54, y + below - 16, 190, 32))
		say(d, "bare", hud.level_name(), Vector2(x + 58, y + below), NUMBER * 0.62, PLAIN, 0, 1.2, 240.0)
	if side and st.crew.size() > 2: y -= 42.0
	var right := v.x - W                                            # the right side keeps its distance to the right edge
	if hud.counters and st.battle.is_empty():
		var hurry := st.time < 100 and st.scene == "level" and st.knows("time") and fmod(hud.now, 0.8) < 0.4
		var more := 45.0 if side else 0.0
		hud.part(d, "time", Rect2(right + 1078 + more, y + 34, 130, 46))
		put(d, "hud_clock", Vector2(right + 1098 + more, y + 58), Vector2(36, 36), BLACK)
		put(d, "hud_clock", Vector2(right + 1098 + more, y + 56), Vector2(36, 36))
		say(d, "number", "%03d" % st.time, Vector2(right + 1205 + more, y + 56), NUMBER, [Color8(255, 120, 100), Color8(255, 60, 40)] if hurry else PLAIN, 2, 2.0)
	hud.part(d, "score", Rect2(right + (788 if hud.counters else 958), y + 34, 250, 46))
	if side: say(d, "number", "%09d" % st.score, Vector2(right + 1250, 106), NUMBER * 0.6, PLAIN, 2, 1.2, hud._room(d) - 8.0)
	else: say(d, "number", "%09d" % st.score, Vector2(right + (1035 if hud.counters else 1205), y + 56), NUMBER, PLAIN, 2, 2.0)
	d.origin = hud.area.position
	if st.challenge: d.info(UiText.t("hud.challenge"), Rect2(HudView.EDGE, v.y - 118, 150, 38), 0.3, MenuDraw.GOLD)
	hud._items(d, Vector2(v.x - HudView.EDGE, v.y - HudView.EDGE - 88.0))


# --- World map ----------------------------------------------------------------------------------

## The frame of the windows in the grey of the box: the layout gives a colour for black and one for white.
static func _grey(n: String) -> void:
	if MenuSkinWiiu._pics.get("grey_" + n) != null: return
	var t := MenuSkinWiiu.pic(n)
	if t == null: return
	_paint("grey_" + n, t, func(px: PackedByteArray) -> void:
		for i in range(0, px.size(), 4):
			for c in 3: px[i + c] = 40 + px[i + c] * 88 / 255)


## The blue bar with a word and the button for it. at: its middle, left: the button is on the left side.
static func bar(d: MenuDraw, word: String, what: String, at: Vector2, left: bool, hud: HudView) -> Rect2:
	MenuSkinWiiu.strip(d, "hud_bar", Rect2(at - Vector2(160, 32.5), Vector2(320, 65)), Color.WHITE, Color.WHITE)
	var s := -1.0 if left else 1.0
	say(d, "bare", word, at + Vector2(-20 * s, -2.5), LABEL, PLAIN, 1, 0.0, 190.0, UNDER_BAR)
	var h := 34.0
	var w := d.key_width(what) * h / 42.0
	var x := at.x + s * 126.0 - w / 2.0
	x = maxf(x, at.x - 143.0) if left else minf(x, at.x + 143.0 - w)
	hud._key(d, what, Vector2(x, at.y - 5.5 - h / 2.0 + 4.0), h)
	return Rect2(at - Vector2(152, 25), Vector2(304, 50))


## Only over the map made of the Wii U files: the map of the DS game has counters of its own in the picture.
static func map(d: MenuDraw, v: Vector2, hud: HudView) -> void:
	var st := hud.st
	say(d, "title", hud.level_name(), Vector2(50, 61), TITLE)
	if hud.stars_on_map():
		for i in 3:
			var at := Vector2(75 + i * 47, 134)
			put(d, "hud_star_off", at, Vector2(44.8, 44.8))
			if not st.star_coins[i]: continue
			put(d, "im_collectionCoin_01", at + Vector2(0, 3), Vector2(44, 44), BLACK)
			put(d, "im_collectionCoin_01", at, Vector2(44, 44))
	# the dark box with the lives, and in it the Star Coins the signs of the DS game take
	var coins := st.star_total >= 0
	var x := 124.0
	var top := 240.0
	var high := 75.0 + (55.0 if coins else 0.0)
	d.rect(Rect2(x - 71, top + 5, 142, high - 10), Color8(70, 70, 70, 128))
	_grey("window_top"); _grey("window_low")
	MenuSkinWiiu.frame(d, "grey_window_top", "grey_window_low", Rect2(x - 74.5, top, 153, high), Color.WHITE, Color.WHITE, [], 0.5)
	var who: String = PlayerLook.icon(st.character, st.look)
	put(d, who, Vector2(x - 35, top + 40), Vector2(50.4, 50.4), Color(0, 0, 0, 0.5))
	put(d, who, Vector2(x - 35, top + 38), Vector2(50.4, 50.4))
	say(d, "number", "\u00d7", Vector2(x - 4, top + 43), NUMBER, PLAIN, 1, 0.0, 0.0, UNDER_MAP)
	say(d, "number", "%02d" % st.lives, Vector2(x + 7, top + 43), NUMBER, PLAIN, 0, 0.0, 0.0, UNDER_MAP)
	if coins:
		put(d, "im_collectionCoin_01", Vector2(x - 35, top + 93), Vector2(44, 44), BLACK)
		put(d, "im_collectionCoin_01", Vector2(x - 35, top + 91), Vector2(44, 44))
		say(d, "number", "\u00d7", Vector2(x - 4, top + 96), NUMBER, PLAIN, 1, 0.0, 0.0, UNDER_MAP)
		say(d, "number", "%d" % st.star_total, Vector2(x + 7, top + 96), NUMBER, PLAIN, 0, 0.0, 56.0, UNDER_MAP)
	if hud.picking >= 0:
		hud._worlds(d, v)
		return
	hud.areas["worlds"] = d.px(bar(d, UiText.t("hud.worlds"), "touch", Vector2(200, v.y - 60), true, hud))
	hud.areas["menu"] = d.px(bar(d, UiText.t("hud.menu"), "menu", Vector2(v.x - 200, 60), false, hud))
