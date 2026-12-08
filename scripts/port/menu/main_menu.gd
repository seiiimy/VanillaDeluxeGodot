extends Control
## Menú principal estilo New Super Mario Bros. Wii (concepto aprobado: v17).
## Título (el original del DS en panorámico) → Select a Game → Archivos → Choose a Player → juego.
## Desde Select a Game también: Mario Vs. Luigi, Minigames y Options.
## Todo se dibuja en 1280×720 con recursos del jugador (ROM + archivos del Wii), en tiempo de ejecución.

const K := preload("res://scripts/port/menu/menu_kit.gd")
const WorldScript := preload("res://scripts/port/world_1_1.gd")
const SAVE_PATH := "user://vd_saves.json"
const SETTINGS_PATH := "user://vd_settings.json"

enum S { TITLE, GAME, FILES, PLAYER, MVL, OPTIONS }

const MODES := [["Mario Game", Color8(70, 180, 40)], ["Mario Vs. Luigi", Color8(30, 150, 110)],
	["Minigames", Color8(40, 150, 160)], ["Options", Color8(110, 90, 210)]]
const MODE_DESC := ["Play through 8 worlds!", "Race a friend to the Big Stars!",
	"Touch-screen fun for everyone!", "Video, audio, controls and more."]
const CATS := [["Video", Color8(40, 120, 220)], ["Audio", Color8(220, 120, 40)], ["Controls", Color8(40, 160, 90)],
	["Game", Color8(170, 60, 160)], ["Save Data", Color8(90, 90, 100)]]
## Ajustes: [clave, etiqueta, valores] (valores vacíos = acción "Open")
const OPTS := {
	"Video": [["screen", "Screen", ["16:9 Widescreen", "DS (2 screens)"]], ["fullscreen", "Fullscreen", ["Off", "On"]],
		["vsync", "V-Sync", ["On", "Off"]], ["fps", "Frame Rate", ["60 FPS", "30 FPS"]],
		["filter", "Filter", ["Pixel Perfect", "Smooth"]], ["winscale", "Window Size", ["x2", "x3", "x4"]]],
	"Audio": [["music", "Music Volume", ["10", "9", "8", "7", "6", "5", "4", "3", "2", "1", "0"]],
		["sfx", "Sound Effects", ["10", "9", "8", "7", "6", "5", "4", "3", "2", "1", "0"]],
		["mode", "Sound Mode", ["Stereo", "Surround", "Headphones"]], ["dsmusic", "Original DS Music", ["On", "Off"]],
		["mute", "Mute in Background", ["Off", "On"]], ["soundtest", "Sound Test", []]],
	"Controls": [["device", "Device", ["Keyboard", "Gamepad"]], ["remap", "Remap Buttons", []],
		["prompts", "Button Prompts", ["Nintendo", "Xbox", "PlayStation"]], ["runtoggle", "Run Toggle", ["Off", "On"]],
		["rumble", "Rumble", ["On", "Off"]], ["touch", "Touch Screen", ["Mouse", "Off"]]],
	"Game": [["lang", "Language", ["English"]], ["hud", "HUD Style", ["Wii", "DS"]],
		["bottom", "DS Bottom Screen", ["Side Panel", "Hidden"]], ["schud", "Star Coin HUD", ["On", "Off"]],
		["physics", "Original Physics", ["On"]], ["timer", "Show Timer", ["On", "Off"]]],
	"Save Data": [["autosave", "Auto Save", ["On", "Off"]], ["importds", "Import DS Save (.sav)", []],
		["export", "Export Save", []], ["import", "Import Save", []], ["folder", "Save Folder", []],
		["deleteall", "Delete All Data", []]],
}
const SKINS := [["Classic", ""], ["Fire", "Clear World 2"], ["Retro", "80 Star Coins"], ["Gold", "All Star Coins"]]

static var character := "mario"   # elegido en Choose a Player (el juego aún usa siempre a Mario)
static var skin := 0

var state := S.TITLE
var sel := 0          # botón / archivo / personaje elegido
var cat := 0          # categoría de Options
var row := 0          # fila de Options
var skin_sel := 0
var mvl_ready := [false, false]
var mvl_skin := [0, 0]
var saves: Array = []
var settings := {}
var _layer: Control
var _models := {}     # personaje -> [Skeleton3D, NitroAnim, rests, anim]
var _anim_t := 0.0
var _previews := {}
var _toast_t := 0.0
var _toast: Control


func _ready() -> void:
	if not RomStore.is_ready():
		get_tree().change_scene_to_file.call_deferred("res://scenes/port/rom_loader.tscn")
		return
	var root := get_tree().root
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(K.W, K.H)
	if root.mode == Window.MODE_WINDOWED and not Engine.is_embedded_in_editor() and DisplayServer.get_name() != "headless":
		root.size = Vector2i(K.W, K.H)
	size = Vector2(K.W, K.H)
	_load()
	_apply_settings()
	_show(S.TITLE)


# --- Datos -------------------------------------------------------------------------------------

func _load() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH)) if FileAccess.file_exists(SAVE_PATH) else null
	saves = d if d is Array and d.size() == 3 else [{}, {}, {}]
	var st = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH)) if FileAccess.file_exists(SETTINGS_PATH) else null
	settings = st if st is Dictionary else {}


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(saves))
	f = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))


func _opt(key: String) -> int:
	return int(settings.get(key, 0))


func _opt_value(key: String) -> String:
	for c in OPTS:
		for o in OPTS[c]:
			if o[0] == key and o[2].size() > 0:
				return o[2][_opt(key) % o[2].size()]
	return ""


func _apply_settings() -> void:
	if OS.get_environment("SWEEP") != "" or DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if _opt("fullscreen") == 1 else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _opt("vsync") == 0 else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60 if _opt("fps") == 0 else 30
	WorldScript.show_bottom = _opt("screen") == 1
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, (10 - _opt("music")) / 10.0)))


func _star_total() -> int:
	var n := 0
	for s in saves:
		n += int(s.get("star_coins", 0))
	return n


# --- Pantallas ---------------------------------------------------------------------------------

func _show(s: int) -> void:
	state = s
	if s != S.OPTIONS:
		row = 0
	if s == S.PLAYER:
		sel = 0 if character == "mario" else 1
		skin_sel = skin
	if s == S.MVL:
		mvl_ready = [false, false]
	_build()


func _build() -> void:
	if _layer:
		_layer.queue_free()
	_layer = Control.new()
	_layer.size = Vector2(K.W, K.H)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	match state:
		S.TITLE: _build_title()
		S.GAME: _build_game()
		S.FILES: _build_files()
		S.PLAYER: _build_player()
		S.MVL: _build_mvl()
		S.OPTIONS: _build_options()


func _img(img: Image, rect: Rect2, filter := CanvasItem.TEXTURE_FILTER_NEAREST) -> TextureRect:
	var r := TextureRect.new()
	r.texture = ImageTexture.create_from_image(img)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.texture_filter = filter
	r.position = rect.position
	r.size = rect.size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(r)
	return r


func _build_title() -> void:
	var bg := K.title_background()
	_img(bg, Rect2(0, 0, K.W, K.H))
	var lg := K.logo()
	var sx := float(K.W) / bg.get_width()
	var sy := float(K.H) / bg.get_height()
	_img(lg, Rect2(43 * sx, 0, lg.get_width() * sx, lg.get_height() * sy))
	var ps := K.label("Press START", 34, K.WHITE)
	ps.name = "Blink"
	K.put(_layer, ps, Vector2((K.W - ps.size.x) / 2, 470))


## Franjas del Wii: cielo arriba, nivel borroso con rayas en medio, suelo abajo.
func _base(title: String, right: Control = null) -> void:
	var sky := Gradient.new()
	sky.set_color(0, Color8(150, 226, 248))
	sky.set_color(1, Color8(190, 242, 248))
	var gt := GradientTexture2D.new()
	gt.gradient = sky
	gt.fill_to = Vector2(0, 1)
	var top := TextureRect.new()
	top.texture = gt
	top.size = Vector2(K.W, K.TOP)
	top.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_layer.add_child(top)
	if not _previews.has("blur"):
		var b := K.title_background().duplicate()
		b.resize(86, 48, Image.INTERPOLATE_BILINEAR)
		b.resize(342, 192, Image.INTERPOLATE_BILINEAR)
		b.adjust_bcs(0.6, 1.0, 1.0)
		_previews.blur = b
		var g := K.title_background().get_region(Rect2i(0, 160, 342, 32))
		_previews.ground = g
	var mid := _img(_previews.blur, Rect2(0, K.MID0, K.W, K.MID1 - K.MID0), CanvasItem.TEXTURE_FILTER_LINEAR)
	mid.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var lines := ColorRect.new()
	lines.color = Color(0, 0, 0, 0.0)
	_layer.add_child(lines)
	for y in range(K.MID0, K.MID1, 6):
		var l := ColorRect.new()
		l.color = Color(0, 0, 0, 0.16)
		l.position = Vector2(0, y)
		l.size = Vector2(K.W, 2)
		_layer.add_child(l)
	_img(_previews.ground, Rect2(0, K.MID1, K.W, K.H - K.MID1))
	for y0 in [K.TOP, K.MID1]:
		for e in [[0, 20, Color8(120, 116, 60)], [3, 14, Color8(214, 206, 96)], [8, 4, Color8(236, 230, 140)]]:
			var c := ColorRect.new()
			c.color = e[2]
			c.position = Vector2(0, y0 + e[0])
			c.size = Vector2(K.W, e[1])
			_layer.add_child(c)
	K.put(_layer, K.label(title, 62, K.ORANGE), Vector2(K.M, 40))
	if right:
		K.put(_layer, right, Vector2(K.W - K.M - right.size.x, (K.TOP - right.size.y) / 2))
	var back := K.bar(Vector2(200, 60), Color8(50, 50, 55))
	K.center(back, K.label("Back", 32), Rect2(Vector2.ZERO, back.size))
	K.put(_layer, back, Vector2(K.W - K.M - 200, K.H - 84))


## Franja de ayuda con los botones.
func _hint(parts: Array) -> void:
	var box := Control.new()
	var x := 16.0
	for p in parts:
		var key := K.bar(Vector2(50, 42), Color8(240, 240, 245), false)
		if p[0] == "<>" or p[0] == "^v":
			var poly := Polygon2D.new()   # flechas dibujadas: se entienden sin leer
			var tri := [PackedVector2Array([Vector2(10, 21), Vector2(22, 11), Vector2(22, 31)]),
				PackedVector2Array([Vector2(40, 21), Vector2(28, 11), Vector2(28, 31)])] if p[0] == "<>" else \
				[PackedVector2Array([Vector2(25, 5), Vector2(15, 18), Vector2(35, 18)]),
				PackedVector2Array([Vector2(25, 37), Vector2(15, 24), Vector2(35, 24)])]
			for pts in tri:
				var pg := Polygon2D.new()
				pg.polygon = pts
				pg.color = Color8(40, 40, 60)
				key.add_child(pg)
		else:
			var kl := K.label(p[0], 26, [Color8(40, 40, 60), Color8(20, 20, 40)], Color8(255, 255, 255))
			K.center(key, kl, Rect2(Vector2.ZERO, key.size))
		K.put(box, key, Vector2(x, 6))
		x += 58
		var t := K.label(p[1], 24, K.GOLD)
		K.put(box, t, Vector2(x, (54 - t.size.y) / 2))
		x += t.size.x + 28
	var bar := K.bar(Vector2(x, 54), Color8(20, 24, 40, 215), false)
	bar.add_child(box)
	K.put(_layer, bar, Vector2(K.M, K.H - 78))


func _button(label: String, col: Color, selected: bool, icon: Control, w := 470.0, h := 76.0, ts := 36.0) -> Control:
	var root := Control.new()
	root.size = Vector2(w + 16, h + 16)
	if selected:
		K.put(root, K.bar(root.size, Color8(255, 214, 20)), Vector2.ZERO)
	var b := K.put(root, K.bar(Vector2(w, h), col), Vector2(8, 8))
	var x0 := 0.0
	if icon:
		x0 = 146.0
		K.put(b, icon, Vector2(16 + (130 - icon.size.x) / 2, (h - icon.size.y) / 2))
	var t := K.label(label, ts, K.GOLD if selected else K.WHITE)
	K.put(b, t, Vector2(x0 + (w - x0 - t.size.x) / 2, (h - t.size.y) / 2))
	return root


func _star_counter() -> Control:
	var root := Control.new()
	var ic := K.icon("im_collectionCoin_01.tpl", 76)
	K.put(root, ic, Vector2.ZERO)
	var n := _star_total()
	if n >= 240:
		var t := K.label("MAX", 50, [Color8(255, 250, 150), Color8(255, 170, 0)])
		K.put(root, t, Vector2(ic.size.x + 10, (76 - t.size.y) / 2))
		root.size = Vector2(ic.size.x + 10 + t.size.x, 76)
	else:
		var t := K.label("x%03d" % n, 50, K.WHITE)
		var s := K.label("/240", 28, K.WHITE)
		K.put(root, t, Vector2(ic.size.x + 10, (76 - t.size.y) / 2))
		K.put(root, s, Vector2(ic.size.x + 16 + t.size.x, (76 - s.size.y) / 2 + 14))
		root.size = Vector2(ic.size.x + 16 + t.size.x + s.size.x, 76)
	return root


func _mode_icon(i: int) -> Control:
	match i:
		0: return K.icon("im_marioIcon_01.tpl", 56)
		1: return K.mvl_icon(56)
		2: return K.icon("im_star_02.tpl", 56, K.SI)
		_: return K.icon("im_kinoko_02.tpl", 56, K.SI)


func _build_game() -> void:
	_base("Select a Game", _star_counter())
	for i in MODES.size():
		K.put(_layer, _button(MODES[i][0], MODES[i][1], i == sel, _mode_icon(i)), Vector2(K.M - 8, 207 + i * 86))
	# vista previa del modo
	var fr := K.bar(Vector2(640, 276), Color.WHITE, false)
	K.put(_layer, fr, Vector2(K.W - K.M - 640, 211))
	var pv := _preview(sel)
	if pv:
		pv.position = Vector2(10, 10)
		pv.size = Vector2(620, 256)
		fr.add_child(pv)
	var ib := K.bar(Vector2(640, 60), Color8(20, 24, 40, 215), false)
	K.center(ib, K.label(MODE_DESC[sel], 26), Rect2(Vector2.ZERO, ib.size))
	K.put(_layer, ib, Vector2(K.W - K.M - 640, 501))
	_hint([["^v", "Select"], ["A", "OK"]])


func _preview(i: int) -> Control:
	match i:
		0, 1:
			var img := _level_view("A01_1" if i == 0 else "I01_1")
			var r := TextureRect.new()
			r.texture = ImageTexture.create_from_image(img)
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			r.clip_contents = true
			return r
		2:
			var c := Control.new()
			c.clip_contents = true
			var bg := ColorRect.new()
			bg.color = Color8(40, 150, 160)
			bg.size = Vector2(620, 256)
			c.add_child(bg)
			K.put(c, K.icon("im_star_02.tpl", 120, K.SI), Vector2(250, 40))
			var t := K.label("Coming soon", 40)
			K.put(c, t, Vector2((620 - t.size.x) / 2, 180))
			return c
		_:
			var c := Control.new()
			var bg := ColorRect.new()
			bg.color = Color8(100, 80, 200)
			bg.size = Vector2(620, 256)
			c.add_child(bg)
			var tiles := [["Video", _opt_value("screen") + " - " + _opt_value("fps")], ["Audio", "Music %s - SFX %s" % [_opt_value("music"), _opt_value("sfx")]],
				["Controls", _opt_value("device")], ["Game", _opt_value("lang") + " - HUD " + _opt_value("hud")]]
			for k in 4:
				var tw := 286.0
				var th := 104.0
				var tile := K.bar(Vector2(tw, th), Color(1, 1, 1, 0.92), false)
				var hd := K.bar(Vector2(tw, 40), CATS[k][1], false)
				K.center(hd, K.label(tiles[k][0], 26), Rect2(Vector2.ZERO, hd.size))
				tile.add_child(hd)
				K.center(tile, K.label(tiles[k][1], 22, [Color8(70, 70, 90), Color8(40, 40, 60)]), Rect2(0, 40, tw, th - 40))
				K.put(c, tile, Vector2(16 + (k % 2) * (tw + 16), 16 + (k / 2) * (th + 16)))
			return c


## Vista de un nivel hecha con el mismo constructor del juego (fondos + terreno junto a la entrada).
func _level_view(zone: String) -> Image:
	if _previews.has(zone):
		return _previews[zone]
	var data := NsmbLevelBuilder.new(RomStore.get_file).build(NsmbLevelBuilder.config_for(zone))
	var out := Image.create_empty(384, 192, false, Image.FORMAT_RGBA8)
	out.fill(Color8(24, 144, 255))
	var ent: Vector2 = data.entrances[0].pos if data.entrances.size() > 0 else Vector2(0, 0)
	var cx := maxi(0, int(ent.x) - 120)
	var cy := maxi(0, int(ent.y) - 130)
	for b in data.backgrounds:
		var bi: Image = b.image
		for x in 384:
			out.blend_rect(bi, Rect2i(posmod(int(cx * b.kx) + x, bi.get_width()), 288, 1, 192), Vector2i(x, 0))
	var t: Image = data.terrain
	if t:
		out.blend_rect(t, Rect2i(cx, cy, 384, 192), Vector2i.ZERO)
	_previews[zone] = out
	return out


func _build_files() -> void:
	_base("Select a File")
	var cw := 340.0
	var ch := 320.0
	var gap := (K.W - 2 * K.M - 3 * (cw + 16)) / 2
	for i in 3:
		var s: Dictionary = saves[i]
		var selected := i == sel
		var fr := K.bar(Vector2(cw + 16, ch + 16), Color8(255, 214, 20) if selected else Color.WHITE, false)
		var card := K.bar(Vector2(cw, ch), Color8(40, 110, 220) if selected else Color8(120, 170, 220), false)
		K.put(fr, card, Vector2(8, 8))
		K.put(card, K.label(str(i + 1), 50, [Color8(255, 250, 170), Color8(250, 200, 40)]), Vector2(14, 8))
		if s.is_empty():
			K.center(card, K.label("NEW!!", 64, [Color8(210, 255, 90), Color8(60, 190, 20)]), Rect2(0, 20, cw, ch - 20))
		else:
			var w1 := K.label("World %d" % int(s.get("world", 1)), 30)
			K.put(card, w1, Vector2(cw - w1.size.x - 16, 16))
			var th := _level_view("A01_1")
			var r := TextureRect.new()
			r.texture = ImageTexture.create_from_image(th)
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			r.clip_contents = true
			r.position = Vector2(16, 60)
			r.size = Vector2(cw - 32, 170)
			card.add_child(r)
			K.put(card, K.icon("im_marioIcon_01.tpl", 36), Vector2(16, 244))
			K.put(card, K.label("x%02d" % int(s.get("lives", 5)), 26), Vector2(56, 248))
			K.put(card, K.icon("im_coin_01.tpl", 30), Vector2(126, 247))
			K.put(card, K.label(str(int(s.get("coins", 0))), 26), Vector2(160, 248))
			var sc := int(s.get("star_coins", 0))
			var scl := K.label("x%d" % sc, 26)
			K.put(card, K.icon("im_collectionCoin_01.tpl", 30), Vector2(cw - 70 - scl.size.x, 247))
			K.put(card, scl, Vector2(cw - 36 - scl.size.x, 248))
		K.put(_layer, fr, Vector2(K.M + i * (cw + 16 + gap), 207 + (350 - ch - 16) / 2))
	_hint([["<>", "File"], ["A", "Start"], ["-", "Erase"], ["+", "Copy"]])


func _build_player() -> void:
	_base("Choose a Player")
	var xs := [K.W / 2 - 250, K.W / 2 + 170]
	var names := ["Mario", "Luigi"]
	for i in 2:
		var s := i == sel
		_char_view(["mario", "luigi"][i], Vector2(xs[i], K.MID1 - 90), 1.0 if s else 0.85, not s)
		if s:
			var sk: Array = SKINS[skin_sel]
			var ok: bool = sk[1] == ""
			var pl := K.bar(Vector2(330, 70), Color8(20, 24, 40, 225), false)
			if ok:
				K.center(pl, K.label("%s - %s" % [names[i], sk[0]], 34, K.GOLD), Rect2(Vector2.ZERO, pl.size))
			else:
				var a := K.label("%s - %s" % [names[i], sk[0]], 32)
				var b := K.label("Locked: " + sk[1], 22)
				K.put(pl, a, Vector2((330 - a.size.x) / 2, 6))
				K.put(pl, b, Vector2((330 - b.size.x) / 2, 70 - b.size.y - 8))
			K.put(_layer, pl, Vector2(xs[i] - 165, K.MID1 - 78))
			_skin_column(["mario", "luigi"][i], Vector2(xs[i] + 215, 385), skin_sel)
			var tag := K.bar(Vector2(64, 46), Color8(220, 40, 40), false)
			K.center(tag, K.label("1P", 30), Rect2(Vector2.ZERO, tag.size))
			K.put(_layer, tag, Vector2(xs[i] - 32, 193))
		else:
			var pl := K.bar(Vector2(260, 56), Color8(20, 24, 40, 220), false)
			K.center(pl, K.label(names[i], 34), Rect2(Vector2.ZERO, pl.size))
			K.put(_layer, pl, Vector2(xs[i] - 130, K.MID1 - 70))
	_hint([["<>", "Character"], ["^v", "Skin"], ["A", "Start"]])


func _skin_column(who: String, c: Vector2, cur: int) -> void:
	var sz := 62.0
	var gap := 10.0
	var top := c.y - (SKINS.size() * sz + (SKINS.size() - 1) * gap) / 2
	for i in SKINS.size():
		var f := K.bar(Vector2(sz, sz), Color8(255, 214, 20) if i == cur else Color(1, 1, 1, 0.86), false)
		var inner := K.bar(Vector2(sz - 8, sz - 8), Color8(60, 90, 200) if SKINS[i][1] == "" else Color8(60, 60, 70), false)
		K.put(f, inner, Vector2(4, 4))
		if SKINS[i][1] == "":
			K.center(f, K.icon("im_marioIcon_01.tpl" if who == "mario" else "im_luijiIcon_01.tpl", 46), Rect2(Vector2.ZERO, f.size))
		else:
			K.center(f, K.label("?", 38, [Color8(200, 200, 210), Color8(150, 150, 160)]), Rect2(Vector2.ZERO, f.size))
		K.put(_layer, f, Vector2(c.x - sz / 2, top + i * (sz + gap)))
	for up in [true, false]:
		var a := K.label("^" if up else "v", 30, K.GOLD)
		K.put(_layer, a, Vector2(c.x - a.size.x / 2, top - 34 if up else top + SKINS.size() * (sz + gap)))


## Mario o Luigi pequeños en 3D (modelos de la ROM) con su animación de espera.
func _char_view(who: String, foot: Vector2, scale_k: float, dimmed: bool) -> void:
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.size = Vector2(420, 420) * scale_k
	cont.position = foot - Vector2(cont.size.x / 2, cont.size.y * 0.93)
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dimmed:
		cont.modulate = Color(0.55, 0.55, 0.62, 0.5)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	cont.add_child(vp)
	_layer.add_child(cont)
	var pre := "/player/%s_" % who
	var body := RomStore.get_model(pre + "model_LZ.bin", 1)
	var head := RomStore.get_model(pre + "head_cap_LZ.bin", 1, {"@texmtx": 1})
	if body == null or head == null:
		return
	var skel := body.build()
	vp.add_child(skel)
	var att := BoneAttachment3D.new()
	skel.add_child(att)
	att.bone_name = "face_1"
	att.add_child(head.build())
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 34.0
	cam.position = Vector3(0, 14, 100)
	vp.add_child(cam)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	vp.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, 25, 0)
	light.light_energy = 0.9
	vp.add_child(light)
	var anim := RomStore.get_anim("/player/pl_%s_LZ.bin" % who)
	var rests := []
	for b in body.bones:
		rests.append(b.rest)
	_models[cont] = [skel, anim, rests, "wait" if who == "mario" else "L_wait"]


func _build_mvl() -> void:
	_base("Mario Vs. Luigi")
	var xl := K.W / 2 - 190 - 282
	var xr := K.W / 2 + 190
	var cards := [["im_marioIcon_01.tpl", Color8(220, 40, 40), Color8(250, 170, 160), "1P"],
		["im_luijiIcon_01.tpl", Color8(40, 150, 50), Color8(170, 230, 160), "2P"]]
	for k in 2:
		var x: float = [xl, xr][k]
		var fr := K.bar(Vector2(282, 302), cards[k][1], false)
		var card := K.bar(Vector2(260, 280), cards[k][2], false)
		K.put(fr, card, Vector2(11, 11))
		K.center(card, K.icon(cards[k][0], 200), Rect2(0, -14, 260, 280))
		K.put(card, K.label(cards[k][3], 30), Vector2(12, 240))
		K.put(_layer, fr, Vector2(x, 199))
		if mvl_ready[k]:
			var rb := K.bar(Vector2(242, 64), Color8(20, 24, 40, 200), false)
			K.center(rb, K.label("Ready!", 46, [Color8(220, 255, 120), Color8(60, 200, 40)]), Rect2(Vector2.ZERO, rb.size))
			K.put(_layer, rb, Vector2(x + 20, 199 + 151 - 32))
		var pl := K.bar(Vector2(240, 48), Color8(20, 24, 40, 220), false)
		var t := K.label(("" if mvl_ready[k] else "<  ") + SKINS[mvl_skin[k]][0] + ("" if mvl_ready[k] else "  >"), 28, K.WHITE if mvl_ready[k] else K.GOLD)
		K.center(pl, t, Rect2(Vector2.ZERO, pl.size))
		K.put(_layer, pl, Vector2(x + 21, 509))
	var vs := K.label("VS", 74, K.ORANGE)
	K.put(_layer, vs, Vector2((K.W - vs.size.x) / 2, 193))
	var rules := [["Wins", "2"], ["Big Stars", "5"], ["Lives", "Endless"], ["Course", "Choose"]]
	for r in 4:
		var rb := K.bar(Vector2(330, 40), Color8(30, 36, 60, 225), false)
		var a := K.label(rules[r][0], 22)
		var v := K.label(rules[r][1], 22, K.GOLD)
		K.put(rb, a, Vector2(14, (40 - a.size.y) / 2))
		K.put(rb, v, Vector2(316 - v.size.x, (40 - v.size.y) / 2))
		K.put(_layer, rb, Vector2((K.W - 330) / 2, 277 + r * 46))
	var msg := "Get ready!" if mvl_ready[0] and mvl_ready[1] else "Waiting for %dP..." % (2 if mvl_ready[0] else 1)
	var m := K.label(msg, 26, K.GOLD)
	K.put(_layer, m, Vector2((K.W - m.size.x) / 2, 467))
	_hint([["<>", "Skin"], ["A", "Ready"], ["B", "Cancel"]])


func _build_options() -> void:
	_base("Options")
	for i in CATS.size():
		K.put(_layer, _button(CATS[i][0], CATS[i][1], i == cat, null, 300, 58, 30), Vector2(K.M - 8, 205 + i * 72))
	var x := K.M + 340.0
	var w := K.W - K.M - x
	var panel := K.bar(Vector2(w, 350), Color(1, 1, 1, 0.24), false)
	K.put(_layer, panel, Vector2(x, 207))
	var rows: Array = OPTS[CATS[cat][0]]
	for r in rows.size():
		var o: Array = rows[r]
		var s := r == row
		var rr := Control.new()
		rr.size = Vector2(w - 28, 60)
		if s:
			K.put(rr, K.bar(rr.size, Color8(255, 214, 20), false), Vector2.ZERO)
		K.put(rr, K.bar(Vector2(w - 36, 52), Color8(30, 36, 60, 235), false), Vector2(4, 4))
		var lab := K.label(o[1], 26)
		K.put(rr, lab, Vector2(26, 4 + (52 - lab.size.y) / 2))
		var val: String = "Open" if o[2].is_empty() else o[2][_opt(o[0]) % o[2].size()]
		var v := K.label(val, 24, K.GOLD if s else K.WHITE)
		var vx := w - 28 - 26 - 290
		if v.size.x > 220:
			v.scale = Vector2.ONE * 220.0 / v.size.x
		K.put(rr, v, Vector2(vx + (290 - v.size.x * v.scale.x) / 2, 4 + (52 - v.size.y * v.scale.y) / 2))
		if not o[2].is_empty():
			K.put(rr, K.label("<", 26, K.GOLD), Vector2(vx, 14))
		K.put(rr, K.label(">", 26, K.GOLD), Vector2(vx + 276, 14))
		K.put(_layer, rr, Vector2(x + 14, 219 + r * 56))
	_hint([["^v", "Setting"], ["<>", "Change"], ["L R", "Category"]])


# --- Entrada -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_anim_t += delta
	var b := _layer.get_node_or_null("Blink") if _layer else null
	if b:
		b.modulate.a = 0.55 + 0.45 * sin(_anim_t * 4.0)
	for c in _models:
		if not is_instance_valid(c):
			continue
		var m: Array = _models[c]
		if m[1] == null:
			continue
		var poses: Array = m[1].sample(m[3], _anim_t * 30.0, m[2])
		for i in poses.size():
			(m[0] as Skeleton3D).set_bone_pose(i, poses[i])
	if _toast and _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.queue_free()
			_toast = null


func _say(msg: String) -> void:
	if _toast:
		_toast.queue_free()
	_toast = K.bar(Vector2(640, 70), Color8(20, 24, 40, 235), false)
	K.center(_toast, K.label(msg, 30, K.GOLD), Rect2(Vector2.ZERO, _toast.size))
	K.put(self, _toast, Vector2((K.W - 640) / 2, K.H / 2 - 35))
	_toast_t = 1.6


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion):
		return
	if not e.is_pressed():
		return
	var up := e.is_action_pressed("move_up", true)
	var down := e.is_action_pressed("move_down", true)
	var left := e.is_action_pressed("move_left", true)
	var right := e.is_action_pressed("move_right", true)
	var a: bool = e.is_action_pressed("jump") or (e is InputEventKey and e.physical_keycode == KEY_ENTER)
	var b: bool = e.is_action_pressed("run") or (e is InputEventKey and e.physical_keycode == KEY_ESCAPE)
	var minus: bool = (e is InputEventKey and e.physical_keycode == KEY_C) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_BACK)
	var plus: bool = (e is InputEventKey and e.physical_keycode == KEY_V) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_START)
	var lb: bool = (e is InputEventKey and e.physical_keycode == KEY_Q) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_LEFT_SHOULDER)
	var rb: bool = (e is InputEventKey and e.physical_keycode == KEY_E) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_RIGHT_SHOULDER)
	match state:
		S.TITLE:
			if a or plus:
				sel = 0
				_show(S.GAME)
		S.GAME:
			if up or down:
				sel = posmod(sel + (1 if down else -1), 4)
				_build()
			elif a:
				match sel:
					0: sel = 0; _show(S.FILES)
					1: _show(S.MVL)
					2: _say("Minigames: coming soon")
					3: cat = 0; _show(S.OPTIONS)
			elif b:
				_show(S.TITLE)
		S.FILES:
			if left or right:
				sel = posmod(sel + (1 if right else -1), 3)
				_build()
			elif a:
				if saves[sel].is_empty():
					saves[sel] = {"world": 1, "lives": 5, "coins": 0, "star_coins": 0}
					_save()
				_show(S.PLAYER)
			elif minus and not saves[sel].is_empty():
				saves[sel] = {}
				_save()
				_build()
				_say("File %d erased" % (sel + 1))
			elif plus and not saves[sel].is_empty():
				for k in 3:
					if saves[k].is_empty():
						saves[k] = saves[sel].duplicate()
						_save()
						_build()
						_say("Copied to File %d" % (k + 1))
						return
				_say("No empty file")
			elif b:
				sel = 0
				_show(S.GAME)
		S.PLAYER:
			if left or right:
				sel = 1 - sel
				skin_sel = 0
				_build()
			elif up or down:
				skin_sel = posmod(skin_sel + (1 if down else -1), SKINS.size())
				_build()
			elif a:
				if SKINS[skin_sel][1] != "":
					_say("Locked: " + SKINS[skin_sel][1])
					return
				character = ["mario", "luigi"][sel]
				skin = skin_sel
				_start("A01", 1)
			elif b:
				_show(S.FILES)
		S.MVL:
			if left or right:
				mvl_skin[0] = posmod(mvl_skin[0] + (1 if right else -1), SKINS.size()) if not mvl_ready[0] else mvl_skin[0]
				_build()
			elif a:
				if SKINS[mvl_skin[0]][1] != "":
					_say("Locked: " + SKINS[mvl_skin[0]][1])
					return
				mvl_ready = [true, true]  # el 2P aún no tiene mando propio: se marca listo con el 1P
				_build()
				_say("2P: coming soon")
			elif b:
				if mvl_ready[0]:
					mvl_ready = [false, false]
					_build()
				else:
					sel = 1
					_show(S.GAME)
		S.OPTIONS:
			var rows: Array = OPTS[CATS[cat][0]]
			if up or down:
				row = posmod(row + (1 if down else -1), rows.size())
				_build()
			elif lb or rb:
				cat = posmod(cat + (1 if rb else -1), CATS.size())
				row = 0
				_build()
			elif left or right:
				var o: Array = rows[row]
				if o[2].size() > 1:
					settings[o[0]] = posmod(_opt(o[0]) + (1 if right else -1), o[2].size())
					_save()
					_apply_settings()
					_build()
			elif a:
				var o: Array = rows[row]
				if o[2].is_empty():
					if o[0] == "deleteall":
						saves = [{}, {}, {}]
						_save()
						_say("All data deleted")
					else:
						_say(o[1] + ": coming soon")
			elif b:
				sel = 3
				_show(S.GAME)


func _start(level: String, area: int) -> void:
	WorldScript.level = level
	WorldScript.area = area
	WorldScript.entry = -1
	WorldScript.checkpoint = Vector2.ZERO
	get_tree().change_scene_to_file("res://scenes/port/world_1_1.tscn")
