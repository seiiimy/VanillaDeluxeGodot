extends Control
## Menú principal: el concepto aprobado v17 (estilo New Super Mario Bros. Wii), dibujado igual que el
## concepto (mismas piezas, medidas y operaciones) con recursos del jugador, en tiempo de ejecución.
## Título (el del DS en panorámico) → Select a Game → Archivos → Choose a Player → juego.
## Desde Select a Game también: Mario Vs. Luigi, Minigames y Options.

const K := preload("res://scripts/port/menu/menu_kit.gd")
const P := preload("res://scripts/port/menu/menu_paint.gd")
const WorldScript := preload("res://scripts/port/world_1_1.gd")
const SAVE_PATH := "user://vd_saves.json"
const SETTINGS_PATH := "user://vd_settings_v2.json"

enum S { TITLE, GAME, FILES, PLAYER, MVL, OPTIONS, REMAP, SOUND }

const MODES := [["Mario Game", Color8(70, 180, 40)], ["Mario Vs. Luigi", Color8(30, 150, 110)],
	["Minigames", Color8(40, 150, 160)], ["Options", Color8(110, 90, 210)]]
const MODE_DESC := ["Play through 8 worlds!", "Race a friend to the Big Stars!",
	"Touch-screen fun for everyone!", "Video, audio, controls and more."]
const CATS := [["Video", Color8(40, 120, 220)], ["Audio", Color8(220, 120, 40)], ["Controls", Color8(40, 160, 90)],
	["Game", Color8(170, 60, 160)], ["Save Data", Color8(90, 90, 100)]]
const OPTS := VDGame.OPTS
## Skins: [nombre, desbloqueada, requisito]
const SKINS := [["Classic", true, ""], ["Fire", false, "Clear World 2"], ["Retro", false, "80 Star Coins"], ["Gold", false, "All Star Coins"]]
const RULES := [["Wins", ["2", "3", "5", "1"]], ["Big Stars", ["5", "3", "10", "1"]], ["Lives", ["Endless", "1", "3", "5"]], ["Course", ["Choose", "Random"]]]

static var character := "mario"   # elegido en Choose a Player (el juego aún usa siempre a Mario)
static var skin := 0

var state := S.TITLE
var sel := 0          # botón / archivo / personaje elegido
var cat := 0          # categoría de Options
var row := 0          # fila de Options
var skin_sel := 0
var mvl_ready := [false, false]
var mvl_skin := [0, 0]
var mvl_rule := 0     # regla que cambia el 1P con arriba/abajo
var rules := [0, 0, 0, 0]
var saves: Array = []
var settings := {}
var _view: TextureRect
var _toast: TextureRect
var _toast_t := 0.0
var _flowers := {}    # t1, t2 (título), b1 (fondo del menú): flores 3D renderizadas
var _chars := {}      # mario / luigi -> [imagen 1200×1200 recortada, caja]
var _prev := {}       # vistas previas de los modos
var _busy := true
var _layer: Control          # piezas animadas encima de la imagen fija
var _fade: ColorRect         # fundido entre pantallas
var _pending := []           # piezas de la pantalla que se está componiendo
var _born := {}              # clave -> momento en que apareció (para las que "saltan" al aparecer)
var _t := 0.0                # tiempo total
var _enter_t := 9.0          # tiempo desde que se entró en la pantalla
var _sel_t := 9.0            # tiempo desde el último cambio de selección
var _press_t := 9.0          # tiempo desde que se pulsó A
var _going := false
var _still := false          # MENU_STILL: animaciones continuas paradas (para comparar con el concepto)
var _flower_frames := {}     # s_hana1 / s_hana2 -> fotogramas ya escalados del título
var _live := {}              # mario / luigi -> personaje animado de Choose a Player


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
	_view = TextureRect.new()
	_view.size = Vector2(K.W, K.H)
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_layer = Control.new()
	_layer.size = Vector2(K.W, K.H)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_fade = ColorRect.new()
	_fade.size = Vector2(K.W, K.H)
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_still = OS.get_environment("MENU_STILL") != ""
	_load()
	_apply_settings()
	await _render_models()
	_busy = false
	var back: bool = _game().back_from_game
	_game().back_from_game = false
	_show(S.GAME if back else S.TITLE)
	_enter_t = 0.0
	create_tween().tween_property(_fade, "color:a", 0.0, 0.35)
	# el fondo común lleva un desenfoque lento: se prepara mientras se ve el título
	_bg_thread = Thread.new()
	_bg_thread.start(func(): K.base(_flowers); K.glow_image())


var _bg_thread: Thread


func _wait_bg() -> void:
	if _bg_thread and _bg_thread.is_started():
		_bg_thread.wait_to_finish()
		_bg_thread = null


func _exit_tree() -> void:
	_wait_bg()


# --- Modelos 3D de la ROM renderizados una vez (personajes y flores del título) -------------------

func _render_models() -> void:
	var jobs := []
	for who in ["mario", "luigi"]:
		var cv := _char_viewport(who, 1200)
		if cv.is_empty():
			continue
		_pose_char(cv, 0)
		jobs.append([cv.sv, "c", who])
	# Mario pequeño mirando a la derecha (vista previa del 1-1 hecha por el port)
	var mv := _char_viewport("mario", 512, 40.0)
	if not mv.is_empty():
		_pose_char(mv, 0)
		mv.pivot.rotation.y = deg_to_rad(90.0)
		jobs.append([mv.sv, "m", "mario_small"])
	# flor del fondo del menú: fotograma de h1_breeze medido en melonDS
	var fanim := RomStore.get_anim("/enemy/s_hana.nsbca")
	var fl := _flower_viewport("s_hana1")
	if not fl.is_empty():
		_pose_flower(fl, fanim, 41)
		jobs.append([fl.sv, "f", "b1"])
	# marcador de arriba y pantalla de abajo del 1-1 (los del juego), para la vista previa
	var hv := _viewport2d()
	var hud := PortHud.new()
	hv.add_child(hud)
	jobs.append([hv, "s", "hud"])
	var bv := _viewport2d()
	var wall := PortBottomScreen.wall_strip()
	if wall:
		wall.size = Vector2(256, 192)
		bv.add_child(wall)
	var bottom := PortBottomScreen.new()
	bv.add_child(bottom)
	jobs.append([bv, "s", "bottom"])
	await get_tree().process_frame
	hud.set_values(0, 396)
	bottom.set_level_label("A01")
	bottom.set_values(0, 5, 80.0)
	for _i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	for j in jobs:
		var im: Image = j[0].get_texture().get_image()
		im.convert(P.FMT)
		if j[1] == "s":
			_prev[j[2]] = im
		elif j[1] == "c":
			var bb := im.get_used_rect()
			_chars[j[2]] = [im.get_region(bb), bb]
		elif j[1] == "m":
			_prev[j[2]] = P.trim(im)
		else:
			_flowers[j[2]] = P.nearest(im, 64, 64)
		j[0].queue_free()
	await _render_flower_frames(fanim)


## Flores del título meciéndose (h1_breeze, 150 fotogramas; se guardan los pares, a 30 por segundo).
func _render_flower_frames(fanim: NitroAnim) -> void:
	if fanim == null:
		return
	const BATCH := 15
	for f in K.T_FLOWERS:
		var vps := []
		for _i in BATCH:
			var v := _flower_viewport(f[0])
			if v.is_empty():
				break
			vps.append(v)
		if vps.is_empty():
			continue
		var frames: Array[Texture2D] = []
		for start in range(0, 150, 2 * BATCH):
			for k in vps.size():
				_pose_flower(vps[k], fanim, start + 2 * k)
			for _i in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			for k in vps.size():
				if start + 2 * k >= 150:
					break
				var im: Image = vps[k].sv.get_texture().get_image()
				im.convert(P.FMT)
				frames.append(ImageTexture.create_from_image(K.t_flower(P.nearest(im, 64, 64))))
		for v in vps:
			v.sv.queue_free()
		_flower_frames[f[0]] = frames


func _flower_viewport(model: String) -> Dictionary:
	var m := RomStore.get_model("/enemy/%s.nsbmd" % model, 0)
	if m == null:
		return {}
	var sv := _viewport(Vector2i(512, 512), false, 64.0, Vector3(0, 0, 100), 1.0, false)
	var sk = m.build()
	sv.add_child(sk)
	var rests := []
	for b in m.bones:
		rests.append(b.rest)
	return {"sv": sv, "skel": sk, "rests": rests}


func _pose_flower(v: Dictionary, anim: NitroAnim, frame: int) -> void:
	if anim == null or not (v.skel is Skeleton3D):
		return
	var poses: Array = anim.sample("h1_breeze", frame, v.rests)
	for i in poses.size():
		(v.skel as Skeleton3D).set_bone_pose(i, poses[i])


## Personaje en su SubViewport (cámara del concepto: ortográfica de 34 unidades, centro a 14).
func _char_viewport(who: String, px: int, cam := 34.0, cam_y := 14.0) -> Dictionary:
	var body := RomStore.get_model("/player/%s_model_LZ.bin" % who, 1)
	var head := RomStore.get_model("/player/%s_head_cap_LZ.bin" % who, 1, {"@texmtx": 1})
	var anim := RomStore.get_anim("/player/pl_%s_LZ.bin" % who)
	if body == null or head == null or anim == null:
		return {}
	var sv := _viewport(Vector2i(px, px), true, cam, Vector3(0, cam_y, 100), 0.55, true)
	var pivot := Node3D.new()
	sv.add_child(pivot)
	var skel := body.build()
	pivot.add_child(skel)
	var att := BoneAttachment3D.new()
	skel.add_child(att)
	att.bone_name = "face_1"
	att.add_child(head.build())
	var rests := []
	for b in body.bones:
		rests.append(b.rest)
	var name := "wait" if who == "mario" else "L_wait"
	return {"sv": sv, "skel": skel, "anim": anim, "rests": rests, "name": name, "pivot": pivot,
		"frames": int(anim.anims[name].frames) if anim.anims.has(name) else 1}


func _pose_char(cv: Dictionary, frame: int) -> void:
	var poses: Array = cv.anim.sample(cv.name, frame % cv.frames, cv.rests)
	for i in poses.size():
		(cv.skel as Skeleton3D).set_bone_pose(i, poses[i])


func _viewport2d() -> SubViewport:
	var sv := SubViewport.new()
	sv.size = Vector2i(256, 192)
	sv.transparent_bg = true
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	return sv


func _viewport(sz: Vector2i, msaa: bool, cam_size: float, cam_pos: Vector3, ambient: float, light: bool) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.transparent_bg = true
	sv.own_world_3d = true
	if msaa:
		sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = cam_size
	cam.position = cam_pos
	sv.add_child(cam)
	cam.make_current()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = ambient
	sv.add_child(env)
	if light:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = Vector3(-35, 25, 0)
		l.light_energy = 0.9
		sv.add_child(l)
	return sv


# --- Datos -------------------------------------------------------------------------------------

func _game() -> VDGame:
	return get_node("/root/PortGame")


func _load() -> void:
	saves = _game().saves
	settings = _game().settings


func _save() -> void:
	_game().save_all()


func _opt(key: String) -> int:
	return _game().opt(key)


func _opt_value(key: String) -> String:
	return _game().value(key)


func _apply_settings() -> void:
	_game().apply()


func _star_total() -> int:
	return _game().star_total()


# --- Pantallas ---------------------------------------------------------------------------------

func _show(s: int) -> void:
	state = s
	if s != S.OPTIONS and s != S.REMAP and s != S.SOUND:
		row = 0
	if s == S.PLAYER:
		sel = 0 if character == "mario" else 1
		skin_sel = skin
	if s == S.MVL:
		mvl_ready = [false, false]
	_build()


func _build() -> void:
	_pending.clear()
	var C: Image
	match state:
		S.TITLE: C = _screen_title()
		S.GAME: C = _screen_game()
		S.FILES: C = _screen_files()
		S.PLAYER: C = _screen_player()
		S.MVL: C = _screen_mvl()
		S.OPTIONS: C = _screen_options()
		S.REMAP: C = _screen_list("Remap Buttons", 2, _remap_rows(), [["UD", "Action"], ["A", "Change"], ["B", "Back"]])
		S.SOUND: C = _screen_list("Sound Test", 1, _sound_rows(), [["UD", "Song"], ["A", "Play"], ["B", "Back"]])
	var out := C.duplicate()
	out.convert(Image.FORMAT_RGB8)   # como al guardar el concepto: se descarta el alfa
	_view.texture = ImageTexture.create_from_image(out)
	_make_sprites()
	_sel_t = 0.0


## Pieza animada: en vez de pintarse en la imagen fija va encima como nodo.
## g: entrada al llegar a la pantalla (0 nada, 1 desde la izquierda, 2 derecha, 3 abajo, 4 arriba).
## k: animación continua ("sel", "spin", "bob", "pop", "pulse", "scroll", "flower", "logo", "char").
func _spr(img: Variant, x: float, y: float, g := 0, k := "", extra := {}) -> void:
	var d := {"img": img, "x": x, "y": y, "g": g, "k": k}
	d.merge(extra)
	_pending.append(d)


const DIRS := [Vector2.ZERO, Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, -1)]


func _make_sprites() -> void:
	for c in _layer.get_children():
		_layer.remove_child(c)
		c.queue_free()
	var counts := {}
	var keys := {}
	for d in _pending:
		var tr := TextureRect.new()
		tr.texture = d.img if d.img is Texture2D else ImageTexture.create_from_image(d.img)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		tr.position = Vector2(d.x, d.y)
		if d.has("size"):
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.size = d.size
		else:
			tr.size = tr.texture.get_size()
		tr.pivot_offset = tr.size / 2.0 if not d.has("pivot") else d.pivot
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if d.has("mod"):
			tr.self_modulate = d.mod
		d.i = counts.get(d.g, 0) if not d.has("ii") else d.ii
		if not d.has("ii"):
			counts[d.g] = d.i + 1
		if d.has("key"):
			keys[d.key] = true
			if not _born.has(d.key):
				_born[d.key] = _t
		tr.set_meta("d", d)
		_layer.add_child(tr)
	for k in _born.keys():
		if not keys.has(k):
			_born.erase(k)


static func _back_out(x: float) -> float:
	const C1 := 1.70158
	return 1.0 + (C1 + 1.0) * pow(x - 1.0, 3) + C1 * pow(x - 1.0, 2)


static func _bounce_out(x: float) -> float:
	if x < 1 / 2.75:
		return 7.5625 * x * x
	elif x < 2 / 2.75:
		x -= 1.5 / 2.75
		return 7.5625 * x * x + 0.75
	elif x < 2.5 / 2.75:
		x -= 2.25 / 2.75
		return 7.5625 * x * x + 0.9375
	x -= 2.625 / 2.75
	return 7.5625 * x * x + 0.984375


## Mueve las piezas: entrada, selección que late, moneda que gira, flechas que suben y bajan, etc.
## Saltito del personaje elegido al llegar a él (el 1P sube con él).
func _hop() -> float:
	return 18.0 * sin(PI * _sel_t / 0.4) if _sel_t < 0.4 else 0.0


func _animate() -> void:
	var t := 0.0 if _still else _t
	for tr in _layer.get_children():
		var d: Dictionary = tr.get_meta("d")
		var pos := Vector2(d.x, d.y)
		var sc := Vector2.ONE
		var a := 1.0
		if _leave_t >= 0.0:
			var l := clampf(_leave_t / LEAVE, 0.0, 1.0)
			var dir: Vector2 = DIRS[d.g] if d.g != 0 else Vector2.ZERO
			pos += dir * 60.0 * l * l
			a = 1.0 - l
		elif d.g != 0 and _enter_t < 1.5:
			var e := clampf((_enter_t - 0.06 * d.i) / 0.38, 0.0, 1.0)
			pos += DIRS[d.g] * 60.0 * pow(1.0 - e, 3)
			a = clampf(e * 1.8, 0.0, 1.0)
		var light := 1.0   # brillo (>1 aclara); ninguna animación cambia el tamaño
		match d.k:
			"sel":
				# como en el Wii: el elegido brilla a pulsos, se eleva un poco al llegar y se hunde al pulsar A
				light = 1.0 + 0.08 * (0.5 + 0.5 * sin(t * 3.5))
				if _sel_t < 0.3:
					pos.y -= 4.0 * sin(PI * _sel_t / 0.3)
					light += 0.18 * (1.0 - _sel_t / 0.3)
				if _press_t < 0.16:
					pos.y += 4.0 * sin(PI * _press_t / 0.16)
			"spin":
				var ph := fmod(t, 3.2) / 0.8
				if ph < 1.0:
					sc.x = absf(cos(ph * PI))
			"bob":
				pos.y += sin(t * 5.0) * 3.0 * float(d.get("dir", 1))
			"pulse":
				light = 1.0 + 0.15 * (0.5 + 0.5 * sin(t * 3.2))
			"pop":
				# aparece cayendo un poco y destellando (sin cambiar de tamaño)
				var age := _t - float(_born.get(d.get("key", ""), _t))
				if age < 0.3:
					var e := age / 0.3
					pos.y -= 10.0 * pow(1.0 - e, 2)
					a = minf(a, clampf(e * 2.0, 0.0, 1.0))
					light = 1.0 + 0.35 * (1.0 - e)
			"scroll":
				pos.x = d.x - fmod(float(d.speed) * t * 60.0, 256.0) * K.T_KX
			"flower":
				var fr: Array = d.frames
				if not fr.is_empty():
					tr.texture = fr[(int(d.start) + int(t * 30.0)) % fr.size()]
			"logo":
				var lt := clampf(_enter_t / 1.1, 0.0, 1.0)
				pos.y -= 560.0 * (1.0 - _bounce_out(lt))
			"char":
				var cv: Dictionary = _live.get(d.who, {})
				if not cv.is_empty():
					_pose_char(cv, int(t * 60.0))
				if d.get("hop", false):
					pos.y -= _hop()
				if d.has("ready") and _born.has(d.ready):
					var ra := _t - float(_born[d.ready])   # salta al ponerse "Ready!"
					if ra < 0.4:
						pos.y -= 18.0 * sin(PI * ra / 0.4)
			"tag":
				pos.y -= _hop()
		tr.position = pos
		tr.scale = sc
		tr.modulate = Color(light, light, light, a)


func _screen_title() -> Image:
	var tp := K.title_parts()
	var C := P.img(K.W, K.H, Color8(150, 220, 250))
	for st in tp.strips:
		_spr(st.img, 0, st.y, 0, "scroll", {"speed": st.speed, "pivot": Vector2.ZERO})
	_spr(tp.front, 0, 0)
	for k in tp.flowers.size():
		var f: Dictionary = tp.flowers[k]
		var frames: Array = _flower_frames.get(f.model, [])
		var start: int = [41, 40][k]   # fotogramas 82 y 80 de h1_breeze (los del fotograma 400 del DS)
		if frames.is_empty():
			_spr(K.t_flower(_flowers.get("b1", P.img(64, 64))), f.x, f.y)
		else:
			_spr(frames[start % frames.size()], f.x, f.y, 0, "flower", {"frames": frames, "start": start})
	_spr(tp.small, 0, 0)
	_spr(tp.logo, 0, 0, 0, "logo")
	return C


func image() -> Image:
	return (_view.texture as ImageTexture).get_image() if _view and _view.texture else null


func _base(label: String, right: Image = null) -> Image:
	_wait_bg()
	var C := K.base(_flowers)
	var tt := K.shadow(K.text(label, 1.0), 6, 120)
	P.comp(C, tt, 44, 42)
	_hdr = Vector2(44 + tt.get_width() + 24, K.W - K.M)
	if right != null:
		P.comp(C, right, K.W - K.M - right.get_width(), (K.TOP - right.get_height()) / 2)
		_hdr.y = K.W - K.M - right.get_width() - 24
	return C


var _hdr := Vector2(600, 1232)   # hueco libre de la franja del título (para los avisos)


func _back(C: Image) -> void:
	var b := K.pill("Back", Color8(50, 50, 55), 200, 60, 0.55)
	P.comp(C, b, K.W - K.M - b.get_width(), K.H - 24 - b.get_height())


func _key_icon(k: String) -> Image:
	var kb := K.bar(50, 42, Color8(240, 240, 245))
	var c := Color8(40, 40, 60)
	if k == "LR":
		P.polygon(kb, [Vector2(10, 21), Vector2(22, 11), Vector2(22, 31)], c)
		P.polygon(kb, [Vector2(40, 21), Vector2(28, 11), Vector2(28, 31)], c)
	elif k == "UD":
		P.polygon(kb, [Vector2(25, 6), Vector2(15, 18), Vector2(35, 18)], c)
		P.polygon(kb, [Vector2(25, 36), Vector2(15, 24), Vector2(35, 24)], c)
	else:
		var t := K.text(k, 0.38, Color8(40, 40, 60), Color8(20, 20, 40), Color8(255, 255, 255))
		P.comp(kb, t, (50 - t.get_width()) / 2, (42 - t.get_height()) / 2)
	return kb


## Franja de ayuda con los botones: [["A", "OK"], ...]
func _hint(C: Image, parts: Array) -> void:
	var o := P.img(1000, 54)
	var x := 16
	for p in parts:
		P.comp(o, _key_icon(p[0]), x, 6)
		x += 58
		var t := K.text(p[1], 0.4)
		P.comp(o, t, x, (54 - t.get_height()) / 2)
		x += t.get_width() + 28
	var b := K.bar(x, 54, K.DARK, 215)
	P.comp(b, P.crop(o, 0, 0, x, 54), 0, 0)
	P.comp(C, b, K.M, K.H - 24 - 54)


func _button(label: String, col: Color, selected: bool, icon: Image = null, w := 470, h := 76, sc := 0.58) -> Image:
	var b := K.gloss(K.bar(w, h, col, 240))
	var t := K.textc(label, sc, K.GOLD if selected else K.WHITE2)
	var x0 := 16 + 130 if icon != null else 0
	if icon != null:
		P.comp(b, icon, 16 + (130 - icon.get_width()) / 2, (h - icon.get_height()) / 2)
	P.comp(b, t, x0 + (w - x0 - t.get_width()) / 2, (h - t.get_height()) / 2)
	var o := P.img(w + 16, h + 16)
	if selected:
		P.comp(o, K.bar(w + 16, h + 16, Color8(255, 214, 20)), 0, 0)
	P.comp(o, b, 8, 8)
	return o


var _coin_off := Vector2i.ZERO   # posición de la moneda dentro del contador (para animarla aparte)


func _star_counter(n: int, coin := true, total := 240) -> Image:
	var o := P.img(360, 90)
	var ic := K.wtex("im_collectionCoin_01", 1.2)
	if coin:
		P.comp(o, ic, 0, (90 - ic.get_height()) / 2)
	if n >= total:
		var t := K.text("MAX", 0.8, Color8(255, 250, 150), Color8(255, 170, 0))
		P.comp(o, K.shadow(t, 4, 120), ic.get_width() + 10, (90 - t.get_height()) / 2)
	else:
		var t := K.text("x%03d" % n, 0.8)
		P.comp(o, K.shadow(t, 4, 120), ic.get_width() + 10, (90 - t.get_height()) / 2)
		var s2 := K.text("/%d" % total, 0.45, Color8(255, 255, 255), Color8(230, 230, 230))
		P.comp(o, K.shadow(s2, 3, 120), ic.get_width() + 16 + t.get_width(), (90 - s2.get_height()) / 2 + 16)
	if coin:
		var r := o.get_used_rect()
		_coin_off = Vector2i(0, (90 - ic.get_height()) / 2) - r.position
		return o.get_region(r)
	# sin moneda: mismo recorte que con ella, para que lo demás quede en su sitio
	var withc := o.duplicate()
	P.comp(withc, ic, 0, (90 - ic.get_height()) / 2)
	return o.get_region(withc.get_used_rect())


func _fit_h(im: Image, h := 56) -> Image:
	im = P.trim(im)
	return P.lanczos(im, int(im.get_width() * float(h) / im.get_height()), h)


func _mvl_icon(h: float) -> Image:
	var m := K.wtex("im_marioIcon_01", h / 48.0)
	var l := K.wtex("im_luijiIcon_01", h / 55.0)
	var vs := K.text("VS", h / 105.0, Color8(255, 245, 120), Color8(255, 120, 0))
	var o := P.img(m.get_width() + l.get_width() + vs.get_width() - 6, maxi(m.get_height(), l.get_height()))
	P.comp(o, m, 0, (o.get_height() - m.get_height()) / 2)
	P.comp(o, l, o.get_width() - l.get_width(), (o.get_height() - l.get_height()) / 2)
	P.comp(o, vs, m.get_width() - 3, (o.get_height() - vs.get_height()) / 2 + 4)
	return o


func _mode_icon(i: int) -> Image:
	match i:
		0: return _fit_h(K.wtex("im_marioIcon_01", 2))
		1: return _fit_h(_mvl_icon(60))
		2: return _fit_h(K.wtex("im_star_02", 1))
		_: return _fit_h(K.wtex("im_kinoko_02", 1))


func _info_bar(w: int, txt: String, h := 60) -> Image:
	var t := K.text(txt, 0.42, Color8(255, 255, 255), Color8(235, 235, 235))
	var p := K.bar(w, h, K.DARK, 215)
	P.comp(p, t, (w - t.get_width()) / 2, (h - t.get_height()) / 2)
	return p


func _screen_game() -> Image:
	var C := _base("Select a Game", _star_counter(_star_total()))
	for i in MODES.size():
		var b := _button(MODES[i][0], MODES[i][1], i == sel, _mode_icon(i))
		_spr(K.shadow(b, 5, 90), K.M - 8, K.BAND_T - 8 + i * 86, 1, "sel" if i == sel else "", {"pivot": Vector2(b.get_width() / 2.0, b.get_height() / 2.0)})
	var img := _preview(sel)
	var fr := K.frame_img(img, 620, 256, 16, 10, Color8(255, 255, 255), float(img.get_width()) / img.get_height() > 2.6)
	var x := K.W - K.M - 640
	_spr(K.shadow(fr, 8, 100), x, K.BAND_T - 8 + 4, 2, "pop", {"key": "prev%d" % sel})
	_spr(_info_bar(640, MODE_DESC[sel]), x, K.BAND_T - 8 + 4 + fr.get_height() + 14, 2)
	_hint(C, [["UD", "Select"], ["A", "OK"]])
	_back(C)
	return C


# --- Vistas previas ----------------------------------------------------------------------------

## Las dos pantallas del DS una junto a otra (como las capturas del concepto).
func _dual(top: Image, bottom: Image) -> Image:
	var o := P.img(256 * 2 + 8, 192, Color8(255, 255, 255))
	P.comp(o, top, 0, 0)
	P.comp(o, bottom, 264, 0)
	return o


## Captura propia del jugador (dos pantallas del DS, 256×384) en user://menu_captures/, si la hay.
func _capture(name: String) -> Image:
	var path := "user://menu_captures/%s.png" % name
	if not FileAccess.file_exists(path):
		return null
	var im := Image.load_from_file(path)
	if im == null or im.get_width() != 256 or im.get_height() < 384:
		return null
	im.convert(P.FMT)
	return im


func _preview(i: int) -> Image:
	if i == 3:
		return _opt_summary()
	if _prev.has(i):
		return _prev[i]
	var cap := _capture(["mario_game", "mvl", "minigames"][i])
	var out: Image
	if cap != null:
		out = _dual(P.crop(cap, 0, 0, 256, 192), P.crop(cap, 0, 192, 256, 384))
	elif i == 0:
		var top := _level_top_1_1()
		if _prev.has("hud"):
			P.comp(top, _prev.hud, 0, 0)
		out = _dual(top, _prev.get("bottom", _bottom_wall()))
	else:
		out = _dual(K.ds_top(_flowers), _bottom_wall())
	_prev[i] = out
	return out


## Pantalla de arriba del 1-1 al empezar, hecha con el constructor del juego: fondos (con la
## posición de cada franja de nubes medida en melonDS) y terreno.
func _level_top_1_1() -> Image:
	var data := NsmbLevelBuilder.new(RomStore.get_file).build(NsmbLevelBuilder.config_for("A01_1"))
	var out := P.img(256, 192, Color8(24, 144, 255))
	var bgs: Array = data.backgrounds
	if bgs.size() >= 2:
		var b0: Image = bgs[0].image
		var b1: Image = bgs[1].image
		b0.convert(P.FMT)
		b1.convert(P.FMT)
		for x in 256:
			for band in [[0, 9, 81], [9, 56, 55], [56, 89, 30], [89, 192, 5]]:
				out.blit_rect(b0, Rect2i(posmod(x + band[2], b0.get_width()), 288 + band[0], 1, band[1] - band[0]), Vector2i(x, band[0]))
			out.blend_rect(b1, Rect2i(posmod(x + 11, b1.get_width()), 288, 1, 192), Vector2i(x, 0))
	var t: Image = data.terrain
	if t:
		t.convert(P.FMT)
		out.blend_rect(t, Rect2i(103, 304, 256, 192), Vector2i.ZERO)
	# Mario pequeño (22 px, la altura medida en el original) de pie en el suelo
	var m: Image = _prev.get("mario_small")
	if m != null and m.get_height() > 0:
		var ms := P.lanczos(m, maxi(1, roundi(m.get_width() * 22.0 / m.get_height())), 22)
		P.comp(out, ms, 108 - ms.get_width() / 2, 177 - 22)
	return out


func _bottom_wall() -> Image:
	var bs := PortBottomScreen.wall_strip()
	var out := P.img(256, 192, Color8(220, 216, 200))
	if bs and bs.texture:
		var im := bs.texture.get_image()
		im.convert(P.FMT)
		for y in range(0, 192, im.get_height()):
			for x in range(0, 256, im.get_width()):
				P.comp(out, im, x, y)
	return out


func _opt_summary(w := 620, h := 256) -> Image:
	var o := P.img(w, h)
	for yy in h:
		var t := float(yy) / h
		o.fill_rect(Rect2i(0, yy, w, 1), Color8(int(120 - 30 * t), int(100 - 30 * t), int(220 - 40 * t)))
	var tiles := [["Video", "%s  -  %s" % [_opt_value("screen").split(" ")[0], _opt_value("fps")], CATS[0][1]],
		["Audio", "Music %s  -  SFX %s" % [_opt_value("music").split(" ")[0], _opt_value("sfx").split(" ")[0]], CATS[1][1]],
		["Controls", "%s  -  %s" % [_opt_value("device"), _opt_value("prompts")], CATS[2][1]],
		["Game", "%s  -  HUD %s" % [_opt_value("lang"), _opt_value("hud")], CATS[3][1]]]
	var tw := (w - 3 * 16) / 2
	var th := (h - 3 * 16) / 2
	for i in tiles.size():
		var x := 16 + (i % 2) * (tw + 16)
		var y := 16 + (i / 2) * (th + 16)
		var t := P.img(tw, th)
		P.rrect(t, 0, 0, tw - 1, th - 1, 16, Color8(255, 255, 255, 235))
		P.rrect(t, 0, 0, tw - 1, 40, 16, tiles[i][2])
		P.rect(t, 0, 24, tw - 1, 40, tiles[i][2])
		var a := K.text(tiles[i][0], 0.42)
		P.comp(t, a, (tw - a.get_width()) / 2, (40 - a.get_height()) / 2 + 1)
		var b := K.text(tiles[i][1], 0.4, Color8(70, 70, 90), Color8(40, 40, 60), Color8(255, 255, 255))
		P.comp(t, b, (tw - b.get_width()) / 2, 40 + (th - 40 - b.get_height()) / 2)
		P.comp(o, t, x, y)
	return o


# --- Archivos ----------------------------------------------------------------------------------

func _file_card(i: int, s: Dictionary, selected: bool) -> Image:
	const CW := 340
	const CH := 320
	var card := P.img(CW, CH)
	var t0 := Color8(30, 80, 220) if selected else Color8(110, 160, 225)
	var t1 := Color8(30, 200, 160) if selected else Color8(150, 220, 150)
	for yy in CH:
		var t := float(yy) / CH
		card.fill_rect(Rect2i(0, yy, CW, 1), Color8(int(t0.r8 * (1 - t) + t1.r8 * t), int(t0.g8 * (1 - t) + t1.g8 * t), int(t0.b8 * (1 - t) + t1.b8 * t)))
	if not s.is_empty():
		var th := K.frame_img(_file_thumb(int(s.get("world", 1))), CW - 36, int((CW - 36) * 0.58), 8, 4)
		P.comp(card, th, 14, 54)
		# Nivel por el que va la partida (orden del mapa del mundo 1), o el mundo si es otro.
		var nx := _next_level(s)
		var w1 := K.text("World %s" % VDGame.LEVEL_NAMES.get(nx, str(int(s.get("world", 1)))), 0.5)
		P.comp(card, K.shadow(w1, 3, 140), CW - w1.get_width() - 16, 14)
		var yb := 54 + th.get_height() + 10
		var ic := K.wtex("im_marioIcon_01", 0.62)
		P.comp(card, ic, 14, yb)
		P.comp(card, K.text("x%02d" % int(s.get("lives", 5)), 0.42), 14 + ic.get_width() + 4, yb + 6)
		var co := K.wtex("im_coin_01", 0.7)
		var cx := CW / 2 - 50
		P.comp(card, co, cx, yb + 2)
		P.comp(card, K.text(str(int(s.get("coins", 0))), 0.42, Color8(255, 255, 255), Color8(230, 230, 230)), cx + co.get_width() + 4, yb + 6)
		var sc := int(s.get("last_star_coins", 0))   # Monedas Estrella del último nivel jugado
		for k in 3:
			var s_ := K.wtex("im_collectionCoin_01" if k < sc else "im_collectionOff_00", 0.42)
			P.comp(card, s_, CW - 106 + k * 30, yb + 4)
	else:
		var nw := K.text("NEW!!", 1.0, Color8(210, 255, 90), Color8(60, 190, 20), Color8(10, 60, 10))
		P.comp(card, nw, (CW - nw.get_width()) / 2, (CH - nw.get_height()) / 2 + 12)
	P.put_alpha(card, _and_alpha(card, P.rr_mask(CW, CH, 0, 0, CW - 1, CH - 1, 18)))
	var fr := P.img(CW + 16, CH + 16)
	P.rrect(fr, 0, 0, CW + 15, CH + 15, 24, Color8(255, 214, 20) if selected else Color8(255, 255, 255))
	P.comp(fr, card, 8, 8)
	var n := K.text(str(i + 1), 0.9, Color8(255, 250, 170), Color8(250, 200, 40))
	P.comp(fr, n, 22, 16)
	return fr


## putalpha(máscara): la tarjeta es opaca, así que el alfa final es la máscara.
func _and_alpha(_im: Image, mask: PackedByteArray) -> PackedByteArray:
	return mask


func _file_thumb(_world: int) -> Image:
	if not _prev.has("thumb"):
		var cap := _capture("map")
		_prev.thumb = P.crop(cap, 20, 24, 236, 150) if cap != null else P.crop(_level_top_1_1(), 20, 40, 236, 166)
	return _prev.thumb


func _screen_files() -> Image:
	var C := _base("Select a File")
	var gap := (K.W - 2 * K.M - 3 * 356) / 2
	for i in 3:
		var fr := _file_card(i, saves[i], i == sel)
		_spr(K.shadow(fr, 8, 90), K.M + i * (fr.get_width() + gap), K.BAND_T - 8 + (350 - fr.get_height()) / 2, 3,
			"sel" if i == sel else "", {"pivot": Vector2(fr.get_width() / 2.0, fr.get_height() / 2.0)})
	_hint(C, [["LR", "File"], ["A", "Start"], ["X", "Erase"], ["Y", "Copy"]])
	_back(C)
	return C


# --- Choose a Player ---------------------------------------------------------------------------

func _nameplate(txt: String, gold: bool, w := 260, h := 56, arrows := false) -> Image:
	var t := K.text(txt, 0.55, K.GOLD[0] if gold else Color8(255, 255, 255), K.GOLD[1] if gold else Color8(230, 230, 230))
	var p := K.bar(w, h, K.DARK, 220)
	P.comp(p, t, (w - t.get_width()) / 2, (h - t.get_height()) / 2)
	if arrows:
		var a := K.textc("<", 0.55, K.GOLD)
		P.comp(p, a, 14, (h - a.get_height()) / 2)
		var b := K.textc(">", 0.55, K.GOLD)
		P.comp(p, b, w - 14 - b.get_width(), (h - b.get_height()) / 2)
	return p


func _plate2(line1: String, line2: String, gold := true, w := 330) -> Image:
	var h := 70
	var p := K.bar(w, h, K.DARK, 225)
	var a := K.text(line1, 0.52, K.GOLD[0] if gold else Color8(255, 255, 255), K.GOLD[1] if gold else Color8(230, 230, 230))
	var b := K.text(line2, 0.36, Color8(255, 255, 255), Color8(225, 225, 225))
	P.comp(p, a, (w - a.get_width()) / 2, 6)
	P.comp(p, b, (w - b.get_width()) / 2, h - b.get_height() - 8)
	return p


func _dim(im: Image) -> Image:
	var d := im.get_data()
	for p in range(0, d.size(), 4):
		d[p] = int(d[p] * 0.55)
		d[p + 1] = int(d[p + 1] * 0.55)
		d[p + 2] = int(d[p + 2] * 0.6)
		d[p + 3] = int(d[p + 3] * 0.45)
	return Image.create_from_data(im.get_width(), im.get_height(), false, P.FMT, d)


## Personaje (render 1200×1200, suelo en la fila 1105, centro en x=600) con su sombra.
func _place(C: Image, who: String, k: float, cx: int, gy: int, dimmed: bool) -> void:
	if not _chars.has(who):
		return
	var src: Image = _chars[who][0]
	var bb: Rect2i = _chars[who][1]
	var sw := int(int(src.get_width() * k) * 0.85)
	var sh := P.img(sw, 36)
	P.ellipse(sh, 0, 0, sw - 1, 35, Color8(0, 0, 0, 80))
	sh = P.blur(sh, 6)
	P.comp(C, sh, int(cx - sw / 2.0), gy - 18)
	var px := roundi(1200 * k)
	var cv: Dictionary = _live.get(who, {})
	if cv.is_empty():
		cv = _char_viewport(who, px)
		if cv.is_empty():
			return
		_live[who] = cv
	cv.sv.size = Vector2i(px, px)
	_spr(cv.sv.get_texture(), roundi(cx - 600 * k), roundi(gy - 1105 * k), 0, "char",
		{"who": who, "hop": not dimmed, "size": Vector2(px, px), "mod": Color(0.55, 0.55, 0.6, 0.45) if dimmed else Color.WHITE})


## Fila más alta del personaje (cabeza) en pantalla, con margen para la animación de espera.
func _head_top(who: String, k: float, gy: int) -> int:
	if not _chars.has(who):
		return 9999
	var bb: Rect2i = _chars[who][1]
	return int(gy - (1105 - bb.position.y) * k) - 4


func _tri(up: bool) -> Image:
	var o := P.img(34, 22)
	var pts := [Vector2(17, 0), Vector2(0, 21), Vector2(33, 21)] if up else [Vector2(17, 21), Vector2(0, 0), Vector2(33, 0)]
	P.polygon(o, pts, Color8(255, 214, 20), Color8(80, 50, 0))
	return o


func _skin_column(C: Image, who: String, cx: int, cy: int, cur: int) -> void:
	var sz := 62
	var gap := 10
	var n := SKINS.size()
	var top := cy - (n * sz + (n - 1) * gap) / 2
	_spr(_tri(true), cx - 17, top - 30, 0, "bob", {"dir": -1})
	_spr(_tri(false), cx - 17, top + n * (sz + gap) - gap + 8, 0, "bob", {"dir": 1})
	for i in n:
		var s := P.img(sz, sz)
		P.rrect(s, 0, 0, sz - 1, sz - 1, 13, Color8(255, 214, 20) if i == cur else Color8(255, 255, 255, 220))
		P.rrect(s, 4, 4, sz - 5, sz - 5, 10, Color8(60, 90, 200) if SKINS[i][1] else Color8(60, 60, 70))
		if SKINS[i][1]:
			var ic := K.wtex("im_marioIcon_01" if who == "mario" else "im_luijiIcon_01", 1.0)
			P.comp(s, ic, (sz - ic.get_width()) / 2, (sz - ic.get_height()) / 2)
		else:
			var q := K.text("?", 0.62, Color8(200, 200, 210), Color8(150, 150, 160))
			P.comp(s, q, (sz - q.get_width()) / 2, (sz - q.get_height()) / 2)
		if i == cur:
			_spr(K.shadow(s, 3, 90), cx - sz / 2, top + i * (sz + gap), 0, "pop", {"key": "skin%d_%s" % [i, who]})
		else:
			P.comp(C, K.shadow(s, 3, 90), cx - sz / 2, top + i * (sz + gap))


func _screen_player() -> Image:
	var C := _base("Choose a Player")
	var xs := [K.W / 2 - 250, K.W / 2 + 170]
	var gy := K.MID1 - 90
	var names := ["Mario", "Luigi"]
	var whos := ["mario", "luigi"]
	for i in 2:
		var s := i == sel
		var cx: int = xs[i]
		if s:
			K.glow_at(C, cx, K.MID0 + 200)
		_place(C, whos[i], 0.36 if s else 0.32, cx, gy, not s)
		if s:
			var sk: Array = SKINS[skin_sel]
			var plate := _nameplate("%s  -  %s" % [names[i], sk[0]], true, 330, 70) if sk[1] \
				else _plate2("%s  -  %s" % [names[i], sk[0]], "Locked: " + sk[2], false)
			_spr(plate, cx - 165, K.MID1 - 78, 3, "pop", {"key": "plate%d_%d" % [i, skin_sel]})
			_skin_column(C, whos[i], cx + 215, K.MID0 + 215, skin_sel)
			var pm := K.text("1P", 0.5)
			var b := K.bar(pm.get_width() + 30, 46, Color8(220, 40, 40))
			P.comp(b, pm, 15, (46 - pm.get_height()) / 2)
			var head := _head_top(whos[i], 0.36, gy)
			_spr(b, cx - b.get_width() / 2, mini(K.BAND_T - 22, head - b.get_height() - 8), 4, "tag")
		else:
			_spr(_nameplate(names[i], false), cx - 130, K.MID1 - 70, 3)
	_hint(C, [["LR", "Character"], ["UD", "Skin"], ["A", "Start"]])
	_back(C)
	return C


# --- Mario Vs. Luigi ---------------------------------------------------------------------------

func _pcard(icon: String, c0: Color, c1: Color, frame: Color, pl: String) -> Image:
	const CW := 260
	const CH := 280
	var fr := P.img(CW + 22, CH + 22)
	P.rrect(fr, 0, 0, CW + 21, CH + 21, 22, frame)
	var card := P.img(CW, CH)
	for yy in CH:
		var t := float(yy) / CH
		card.fill_rect(Rect2i(0, yy, CW, 1), Color8(int(c0.r8 * (1 - t) + c1.r8 * t), int(c0.g8 * (1 - t) + c1.g8 * t), int(c0.b8 * (1 - t) + c1.b8 * t)))
	P.put_alpha(card, P.rr_mask(CW, CH, 0, 0, CW - 1, CH - 1, 14))
	var p := K.text(pl, 0.5)
	P.comp(card, K.shadow(p, 3, 140), 12, CH - p.get_height() - 10)
	P.comp(fr, card, 11, 11)
	return fr


func _screen_mvl() -> Image:
	var C := _base("Mario Vs. Luigi")
	var m := _pcard("im_marioIcon_01", Color8(255, 215, 205), Color8(240, 120, 110), Color8(220, 40, 40), "1P")
	var l := _pcard("im_luijiIcon_01", Color8(215, 250, 205), Color8(120, 210, 120), Color8(40, 150, 50), "2P")
	var xl := K.W / 2 - 190 - m.get_width()
	var xr := K.W / 2 + 190
	_spr(K.shadow(m), xl, K.BAND_T - 8, 1)
	_mvl_char("mario", xl, 1, 0)
	_spr(K.shadow(l), xr, K.BAND_T - 8, 2)
	_mvl_char("luigi", xr, 2, 1)
	for k in 2:
		var x: int = [xl, xr][k]
		var card: Image = [m, l][k]
		var nm: String = SKINS[mvl_skin[k]][0]
		if mvl_ready[k]:
			var rd := K.text("Ready!", 0.75, Color8(220, 255, 120), Color8(60, 200, 40), Color8(10, 60, 10))
			var rb := P.img(card.get_width(), 70)
			P.comp(rb, K.bar(card.get_width() - 40, 64, K.DARK, 200), 20, 3)
			P.comp(rb, rd, (card.get_width() - rd.get_width()) / 2, (70 - rd.get_height()) / 2)
			# abajo de la tarjeta, para no tapar la cara del personaje
			_spr(rb, x, K.BAND_T - 8 + card.get_height() - 70 - 44, 0, "pop", {"key": "ready%d" % k})
			_spr(_nameplate(nm, false, 240, 48), x + (card.get_width() - 240) / 2, K.BAND_T - 8 + card.get_height() + 8, 3)
		else:
			_spr(_nameplate(nm, true, 240, 48, true), x + (card.get_width() - 240) / 2, K.BAND_T - 8 + card.get_height() + 8, 3,
				"pop", {"key": "skinmvl%d_%d" % [k, mvl_skin[k]]})
	var vs := K.glow(K.text("VS", 1.2, Color8(255, 245, 120), Color8(255, 120, 0)), Color8(255, 255, 255), 10, 180)
	_spr(vs, (K.W - vs.get_width()) / 2, K.BAND_T - 14, 4, "pulse")
	for r in RULES.size():
		var rw := P.img(330, 40)
		P.comp(rw, K.bar(330, 40, Color8(30, 36, 60), 225), 0, 0)
		var a := K.text(RULES[r][0], 0.36)
		P.comp(rw, a, 14, (40 - a.get_height()) / 2)
		var v := K.textc(RULES[r][1][rules[r]], 0.36, K.GOLD)
		P.comp(rw, v, 330 - 14 - v.get_width(), (40 - v.get_height()) / 2)
		_spr(rw, (K.W - 330) / 2, K.BAND_T + 62 + r * 46, 3, "pop" if r == 1 else "", {"key": "rule%d_%d" % [r, rules[r]]})
	var both: bool = mvl_ready[0] and mvl_ready[1]
	if _mvl_msg != "":
		var mm := K.textc(_mvl_msg, 0.4, K.GOLD)
		_spr(K.shadow(mm, 3, 140), (K.W - mm.get_width()) / 2, K.BAND_T + 62 + 4 * 46 + 6, 0, "pop", {"key": "msg"})
	elif not both:
		var okw := K.text("Waiting for %dP..." % (2 if mvl_ready[0] else 1), 0.4)
		P.comp(C, K.shadow(okw, 3, 140), (K.W - okw.get_width()) / 2, K.BAND_T + 62 + 4 * 46 + 6)
	else:
		var st := K.textc("Get ready!  %d" % _countdown, 0.5, K.GOLD)
		_spr(K.shadow(st, 3, 140), (K.W - st.get_width()) / 2, K.BAND_T + 62 + 4 * 46 + 6, 0, "pop", {"key": "cd%d" % _countdown})
	_hint(C, [["LR", "Skin"], ["UD", "Rules (1P)"], ["A", "Ready"], ["B", "Cancel"]])
	_back(C)
	return C


## Personaje 3D (modelo de la ROM con su animación de espera) dentro de su tarjeta, nítido a cualquier tamaño.
func _mvl_char(who: String, x: int, g: int, k: int) -> void:
	const PX := 250
	var key := "mvl_" + who
	var cv: Dictionary = _live.get(key, {})
	if cv.is_empty():
		cv = _char_viewport(who, PX, 27.0, 12.5)
		if cv.is_empty():
			return
		_live[key] = cv
	_spr(cv.sv.get_texture(), x + 11 + (260 - PX) / 2, K.BAND_T - 8 + 11 + 2, g, "char",
		{"who": key, "hop": false, "ready": "ready%d" % k, "size": Vector2(PX, PX), "ii": 0})


var _countdown := 3
var _mvl_msg := ""
var _mvl_msg_t := 0.0
var _count_t := 0.0


# --- Options -----------------------------------------------------------------------------------

func _opt_row(label: String, val: String, selected: bool, w: int, arrows := true) -> Image:
	var h := 52
	var o := P.img(w, h + 8)
	if selected:
		P.comp(o, K.bar(w, h + 8, Color8(255, 214, 20)), 0, 0)
	P.comp(o, K.bar(w - 8, h, Color8(30, 36, 60), 235), 4, 4)
	var t := K.text(label, 0.42, Color8(255, 255, 255), Color8(232, 232, 232))
	P.comp(o, t, 26, 4 + (h - t.get_height()) / 2)
	var v := K.text(val, 0.4, K.GOLD[0] if selected else Color8(255, 255, 255), K.GOLD[1] if selected else Color8(230, 230, 230))
	var a1 := K.text("<", 0.45, Color8(255, 240, 60), Color8(255, 165, 0))
	var a2 := K.text(">", 0.45, Color8(255, 240, 60), Color8(255, 165, 0))
	var vw := 290
	var x0 := w - 26 - vw
	if v.get_width() > vw - 70:
		v = P.lanczos(v, vw - 70, int(v.get_height() * float(vw - 70) / v.get_width()))
	if val != "Open" and arrows:
		P.comp(o, a1, x0, 4 + (h - a1.get_height()) / 2)
	if arrows:
		P.comp(o, a2, x0 + vw - a2.get_width(), 4 + (h - a2.get_height()) / 2)
	P.comp(o, v, x0 + (vw - v.get_width()) / 2, 4 + (h - v.get_height()) / 2)
	return o


func _screen_options() -> Image:
	var C := _base("Options")
	for i in CATS.size():
		var b := _button(CATS[i][0], CATS[i][1], i == cat, null, 300, 58, 0.5)
		_spr(K.shadow(b, 4, 90), K.M - 8, K.BAND_T - 10 + i * 72, 1, "sel" if i == cat else "", {"pivot": Vector2(b.get_width() / 2.0, b.get_height() / 2.0)})
	var x := K.M + 300 + 40
	var w := K.W - K.M - x
	var panel := P.img(w, 350)
	P.rrect(panel, 0, 0, w - 1, 349, 24, Color8(255, 255, 255, 60))
	P.comp(C, panel, x, K.BAND_T - 8)
	var rows_: Array = OPTS[CATS[cat][0]]
	for r in rows_.size():
		var o: Array = rows_[r]
		var val: String = "Open" if o[2].is_empty() else o[2][_opt(o[0]) % o[2].size()]
		if r == row:
			_spr(_opt_row(o[1], val, true, w - 28), x + 14, K.BAND_T + 4 + r * 56, 2, "pop", {"key": "row%d_%d_%s" % [cat, r, val]})
		else:
			_spr(_opt_row(o[1], val, false, w - 28), x + 14, K.BAND_T + 4 + r * 56, 2)
	_hint(C, [["UD", "Setting"], ["LR", "Change"], ["L R", "Category"]])
	_back(C)
	return C


# --- Entrada -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	_enter_t += delta
	_sel_t += delta
	_press_t += delta
	if _leave_t >= 0.0:
		_leave_t += delta
	if _layer:
		_animate()
	_toast_step(delta)
	if _mvl_msg_t > 0.0:
		_mvl_msg_t -= delta
		if _mvl_msg_t <= 0.0:
			_mvl_msg = ""
			if state == S.MVL:
				_build()
	if state == S.MVL and mvl_ready[0] and mvl_ready[1]:
		_count_t += delta
		if _count_t >= 1.0:
			_count_t = 0.0
			_countdown -= 1
			if _countdown <= 0:
				mvl_ready = [false, false]
				_countdown = 3
				_mvl_msg = "Mario Vs. Luigi: coming soon!"
				_mvl_msg_t = 2.2
				_build()
			else:
				_build()


## Aviso corto arriba (en la franja del título, sin tapar nada): baja, se queda un momento y sube.
func _say(msg: String) -> void:
	if _toast:
		_toast.queue_free()
	var t := K.textc(msg, 0.4, K.GOLD)
	var room := int(_hdr.y - _hdr.x)
	var w := mini(t.get_width() + 60, maxi(room, 200))
	if t.get_width() > w - 40:
		t = P.lanczos(t, w - 40, int(t.get_height() * float(w - 40) / t.get_width()))
	var b := K.bar(w, 50, K.DARK, 230)
	P.comp(b, t, (w - t.get_width()) / 2, (50 - t.get_height()) / 2)
	_toast = TextureRect.new()
	_toast.texture = ImageTexture.create_from_image(b)
	_toast.position = Vector2(int((_hdr.x + _hdr.y - w) / 2.0), -60)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)
	_toast_t = 0.0


func _toast_step(delta: float) -> void:
	if _toast == null:
		return
	_toast_t += delta
	var y0 := (K.TOP - 50) / 2.0
	var p := 1.0
	if _toast_t < 0.25:
		p = 1.0 - pow(1.0 - _toast_t / 0.25, 3)
	elif _toast_t > 2.0:
		p = 1.0 - clampf((_toast_t - 2.0) / 0.25, 0.0, 1.0)
	_toast.position.y = lerpf(-60.0, y0, p)
	_toast.modulate.a = p
	if _toast_t > 2.3:
		_toast.queue_free()
		_toast = null


func _unhandled_input(e: InputEvent) -> void:
	if _busy or _going:
		return
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion):
		return
	if not e.is_pressed():
		return
	var jb := e as InputEventJoypadButton
	var jm := e as InputEventJoypadMotion
	var ax := 0
	if jm and absf(jm.axis_value) > 0.6 and (jm.axis == JOY_AXIS_LEFT_X or jm.axis == JOY_AXIS_LEFT_Y):
		ax = (1 if jm.axis_value > 0 else -1) * (2 if jm.axis == JOY_AXIS_LEFT_Y else 1)
	var up: bool = e.is_action_pressed("move_up", true) or (jb != null and jb.button_index == JOY_BUTTON_DPAD_UP) or ax == -2
	var down: bool = e.is_action_pressed("move_down", true) or (jb != null and jb.button_index == JOY_BUTTON_DPAD_DOWN) or ax == 2
	var left: bool = e.is_action_pressed("move_left", true) or (jb != null and jb.button_index == JOY_BUTTON_DPAD_LEFT) or ax == -1
	var right: bool = e.is_action_pressed("move_right", true) or (jb != null and jb.button_index == JOY_BUTTON_DPAD_RIGHT) or ax == 1
	var a: bool = e.is_action_pressed("jump") or (e is InputEventKey and e.physical_keycode == KEY_ENTER) or (jb != null and jb.button_index == JOY_BUTTON_A)
	var b: bool = e.is_action_pressed("run") or (e is InputEventKey and e.physical_keycode == KEY_ESCAPE) or (jb != null and jb.button_index == JOY_BUTTON_B)
	var x_btn: bool = (e is InputEventKey and e.physical_keycode == KEY_C) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_X)
	var y_btn: bool = (e is InputEventKey and e.physical_keycode == KEY_V) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_Y)
	var start: bool = (e is InputEventKey and e.physical_keycode == KEY_ENTER) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_START)
	var lb: bool = (e is InputEventKey and e.physical_keycode == KEY_Q) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_LEFT_SHOULDER)
	var rb: bool = (e is InputEventKey and e.physical_keycode == KEY_E) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_RIGHT_SHOULDER)
	var pad2: bool = (e is InputEventJoypadButton or e is InputEventJoypadMotion) and e.device == 1
	if state == S.REMAP and _waiting:
		# la siguiente tecla o botón del mando es la nueva asignación (Esc cancela)
		if e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_ESCAPE:
			_waiting = false
		elif (e is InputEventKey and _game().value("device") != "Gamepad") or (e is InputEventJoypadButton and _game().value("device") != "Keyboard"):
			# solo del dispositivo elegido en Controls → Device
			_game().set_binding(VDGame.REMAP[row][0], e)
			_waiting = false
		else:
			return
		_build()
		return
	match state:
		S.REMAP:
			var n := VDGame.REMAP.size() + 1
			if up or down:
				row = posmod(row + (1 if down else -1), n)
				_build()
			elif a:
				if row == n - 1:
					_game().reset_bindings()
					_say("Controls reset")
				else:
					_waiting = true
				_build()
			elif b:
				row = 1
				_go(S.OPTIONS)
		S.SOUND:
			var songs := _songs()
			if up or down:
				row = posmod(row + (1 if down else -1), maxi(songs.size(), 1))
				_build()
			elif a and not songs.is_empty():
				if _snd == null:
					_snd = PortSound.new()
					add_child(_snd)
				_snd.play_bgm(songs[row])
				_playing = songs[row]
				_build()
			elif b:
				if _snd:
					_snd.stop_bgm(false)
				_playing = ""
				row = 5
				_go(S.OPTIONS)
		S.TITLE:
			if a or start:
				sel = 0
				_go(S.GAME)
		S.GAME:
			if up or down:
				sel = posmod(sel + (1 if down else -1), 4)
				_build()
			elif a:
				match sel:
					0: sel = 0; _go(S.FILES)
					1: _go(S.MVL)
					2: _say("Minigames: coming soon")
					3: cat = 0; _go(S.OPTIONS)
			elif b:
				_go(S.TITLE)
		S.FILES:
			if left or right:
				sel = posmod(sel + (1 if right else -1), 3)
				_build()
			elif a:
				if saves[sel].is_empty():
					saves[sel] = {"world": 1, "lives": 5, "coins": 0, "star_coins": 0}
					_save()
				_file = sel
				_go(S.PLAYER)
			elif x_btn and not saves[sel].is_empty():
				saves[sel] = {}
				_save()
				_build()
				_say("File %d erased" % (sel + 1))
			elif y_btn and not saves[sel].is_empty():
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
				_go(S.GAME)
		S.PLAYER:
			if left or right:
				sel = 1 - sel
				skin_sel = 0
				_build()
			elif up or down:
				skin_sel = posmod(skin_sel + (1 if down else -1), SKINS.size())
				_build()
			elif a:
				if not SKINS[skin_sel][1]:
					_say("Locked: " + SKINS[skin_sel][2])
					return
				character = ["mario", "luigi"][sel]
				skin = skin_sel
				PortMarioView.character = character
				_press_t = 0.0
				_start(_next_level(saves[_file]), 1)
			elif b:
				sel = _file
				_go(S.FILES)
		S.MVL:
			var p := 1 if pad2 else 0
			if (left or right) and not mvl_ready[p]:
				mvl_skin[p] = posmod(mvl_skin[p] + (1 if right else -1), SKINS.size())
				_build()
			elif (up or down) and p == 0 and not mvl_ready[0]:
				rules[1] = posmod(rules[1] + (1 if down else -1), RULES[1][1].size())
				_build()
			elif a:
				if not SKINS[mvl_skin[p]][1]:
					_say("Locked: " + SKINS[mvl_skin[p]][2])
					return
				mvl_ready[p] = true
				_countdown = 3
				_count_t = 0.0
				_build()
			elif b:
				if mvl_ready[p]:
					mvl_ready[p] = false
					_build()
				elif p == 0:
					sel = 1
					_go(S.GAME)
		S.OPTIONS:
			var rows_: Array = OPTS[CATS[cat][0]]
			if up or down:
				row = posmod(row + (1 if down else -1), rows_.size())
				_build()
			elif lb or rb:
				cat = posmod(cat + (1 if rb else -1), CATS.size())
				row = 0
				_build()
			elif left or right:
				var o: Array = rows_[row]
				if o[2].size() > 1:
					settings[o[0]] = posmod(_opt(o[0]) + (1 if right else -1), o[2].size())
					_save()
					_apply_settings()
					_build()
			elif a:
				var o: Array = rows_[row]
				if o[2].is_empty():
					if o[0] == "deleteall":
						for k in 3:
							saves[k] = {}
						_save()
						_say("All data deleted")
					elif o[0] == "remap":
						row = 0
						_waiting = false
						_go(S.REMAP)
					elif o[0] == "soundtest":
						row = 0
						_go(S.SOUND)
					elif o[0] == "folder":
						OS.shell_open(ProjectSettings.globalize_path("user://"))
					elif o[0] == "export" or o[0] == "import":
						_file_dialog(o[0] == "export")
					elif o[0] == "importds":
						_ds_dialog()
					else:
						_say(o[1] + ": coming soon")
			elif b:
				sel = 3
				_go(S.GAME)


## Cambio de pantalla con fundido (la pantalla nueva se compone mientras está en negro).
## Cambio de pantalla al estilo del Wii. Entre pantallas del menú el fondo es el mismo: las piezas
## de la pantalla actual salen deslizándose mientras lo fijo (título, paneles, ayuda) se funde con el
## fondo limpio; luego entra lo de la nueva. Desde o hacia el título: fundido cruzado.
func _go(s: int) -> void:
	_going = true
	_press_t = 0.0
	await get_tree().create_timer(0.1).timeout   # que se vea el botón hundirse
	if state == S.TITLE or s == S.TITLE:
		await RenderingServer.frame_post_draw
		var snap := TextureRect.new()
		snap.texture = ImageTexture.create_from_image(get_viewport().get_texture().get_image())
		snap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		snap.stretch_mode = TextureRect.STRETCH_SCALE
		snap.size = Vector2(K.W, K.H)
		snap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(snap)
		move_child(snap, _fade.get_index())
		_show(s)
		_enter_t = 0.0
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		tw.tween_property(snap, "modulate:a", 0.0, 0.35)
		await tw.finished
		snap.queue_free()
	else:
		var clean := TextureRect.new()
		var bi := K.base(_flowers)
		bi.convert(Image.FORMAT_RGB8)
		clean.texture = ImageTexture.create_from_image(bi)
		clean.size = Vector2(K.W, K.H)
		clean.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clean.modulate.a = 0.0
		add_child(clean)
		move_child(clean, _view.get_index() + 1)   # encima de lo fijo, debajo de las piezas
		_leave_t = 0.0
		var tw := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(clean, "modulate:a", 1.0, LEAVE)
		await tw.finished
		_leave_t = -1.0
		_show(s)
		_enter_t = 0.0
		tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(clean, "modulate:a", 0.0, 0.28)
		await tw.finished
		clean.queue_free()
	_going = false


const LEAVE := 0.2
var _leave_t := -1.0   # >= 0 mientras salen las piezas de la pantalla actual


var _file := 0   # archivo elegido en Select a File
var _waiting := false   # Remap: esperando la tecla nueva
var _snd: PortSound     # Sound Test
var _playing := ""


func _remap_rows() -> Array:
	var rows := []
	for i in VDGame.REMAP.size():
		var r: Array = VDGame.REMAP[i]
		var v: String = ({"Keyboard": "Press a key...", "Gamepad": "Press a button..."}.get(_game().value("device"), "Press a key or button...")) if _waiting and i == row else _game().binding_text(r[0])
		rows.append([r[1], v])
	rows.append(["Reset to Default", "Open"])
	return rows


func _songs() -> Array:
	PortSound.ensure_loaded()
	var out := []
	for k in PortSound._seq_names:
		if String(k).begins_with("BGM_"):
			out.append(k)
	out.sort()
	return out


func _sound_rows() -> Array:
	var rows := []
	for nm in _songs():
		rows.append([nm.substr(4).capitalize(), "Playing" if nm == _playing else "Open"])
	return rows


## Pantalla de lista dentro de Options (reasignar botones, prueba de sonido): como Options, con la
## categoría marcada a la izquierda y 6 filas visibles que se desplazan con la selección.
func _screen_list(title: String, cat_i: int, rows: Array, hint: Array) -> Image:
	var C := _base(title)
	for i in CATS.size():
		var b := _button(CATS[i][0], CATS[i][1], i == cat_i, null, 300, 58, 0.5)
		_spr(K.shadow(b, 4, 90), K.M - 8, K.BAND_T - 10 + i * 72, 1, "sel" if i == cat_i else "", {"pivot": Vector2(b.get_width() / 2.0, b.get_height() / 2.0)})
	var x := K.M + 300 + 40
	var w := K.W - K.M - x
	var panel := P.img(w, 350)
	P.rrect(panel, 0, 0, w - 1, 349, 24, Color8(255, 255, 255, 60))
	P.comp(C, panel, x, K.BAND_T - 8)
	var top := clampi(row - 2, 0, maxi(0, rows.size() - 6))
	for k in mini(6, rows.size()):
		var r := top + k
		var sel_ := r == row
		var img := _opt_row(rows[r][0], rows[r][1], sel_, w - 28, false)
		if sel_:
			_spr(img, x + 14, K.BAND_T + 4 + k * 56, 2, "pop", {"key": "l%d_%s" % [r, rows[r][1]]})
		else:
			_spr(img, x + 14, K.BAND_T + 4 + k * 56, 2)
	_hint(C, hint)
	_back(C)
	return C


## Exportar o importar las partidas (archivo .json) con el diálogo del sistema.
func _file_dialog(export: bool) -> void:
	var fd := FileDialog.new()
	fd.use_native_dialog = true
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE if export else FileDialog.FILE_MODE_OPEN_FILE
	fd.filters = PackedStringArray(["*.json ; Vanilla Deluxe saves"])
	fd.current_file = "vanilla_deluxe_saves.json"
	add_child(fd)
	fd.file_selected.connect(func(path: String):
		if export:
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(saves))
				_say("Saves exported")
		else:
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Array and d.size() == 3:
				for k in 3:
					saves[k] = d[k] if d[k] is Dictionary else {}
				_save()
				_say("Saves imported")
			else:
				_say("Not a valid save file")
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered()


## Import DS Save: partidas de un .sav de la DS (vidas, monedas, puntos, Monedas Estrella, mundo).
func _ds_dialog() -> void:
	var fd := FileDialog.new()
	fd.use_native_dialog = true
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.filters = PackedStringArray(["*.sav, *.dsv ; DS save"])
	add_child(fd)
	fd.file_selected.connect(func(path: String):
		var n: int = _game().import_ds_save(path)
		if n > 0:
			saves = _game().saves
			_say("DS save imported (%d)" % n)
		else:
			_say("No NSMB DS save found")
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered()


## Primer nivel sin terminar del mundo 1 (orden del mapa); si están todos, el 1-1.
func _next_level(sv: Dictionary) -> String:
	var cleared: Dictionary = sv.get("cleared", {})
	for l in VDGame.WORLD1:
		if not cleared.has(l):
			return l
	return "A01"


## Intro a pantalla completa (escalada entera de 256×192 con bandas negras); A/Start la salta.
func _play_intro() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.size = get_viewport().get_visible_rect().size
	layer.add_child(bg)
	var it: Node2D = load("res://scripts/port/menu/intro.gd").new()
	it.set("who", PortMarioView.character)
	var vs := get_viewport().get_visible_rect().size
	var k := floorf(minf(vs.x / 256.0, vs.y / 192.0))
	# Vista ancha (sin pantalla inferior): la intro en 16:9 llenando la altura.
	var wide: bool = not load("res://scripts/port/world_1_1.gd").show_bottom
	var iw := 342.0 if wide else 256.0
	it.set("wide", wide)
	it.set("render_scale", clampi(int(ceilf(vs.y / 192.0)), 1, 4))   # 3D a la resolución de la ventana
	it.scale = Vector2.ONE * (vs.y / 192.0 if wide else maxf(1.0, k))
	it.position = ((vs - Vector2(iw, 192) * it.scale) / 2.0).floor()
	layer.add_child(it)
	_fade.color.a = 0.0
	await it.finished
	_fade.color.a = 1.0
	layer.queue_free()


func _start(level: String, area: int) -> void:
	_going = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.3)
	await tw.finished
	# Partida nueva: la intro del original (Bowser Jr. se lleva a Peach) antes del 1-1.
	var sv0: Dictionary = saves[_file] if _file >= 0 and _file < saves.size() else {}
	if not bool(sv0.get("intro_seen", false)) and (sv0.get("cleared", {}) as Dictionary).is_empty() and OS.get_environment("NO_INTRO") == "":
		await _play_intro()
		sv0["intro_seen"] = true
		saves[_file] = sv0
		_save()
	WorldScript.level = level
	WorldScript.area = area
	WorldScript.entry = -1
	WorldScript.checkpoint = Vector2.ZERO
	# partida del archivo elegido
	var g := _game()
	g.slot = _file
	var sv: Dictionary = saves[_file]
	WorldScript.lives = int(sv.get("lives", 5))
	WorldScript.carry_big = bool(sv.get("big", false))   # poder guardado en el archivo
	WorldScript.carry_power = str(sv.get("power", ""))
	WorldScript.coins = int(sv.get("coins", 0))
	WorldScript.score = int(sv.get("score", 0))
	WorldScript.star_coins = [false, false, false]
	g.back_from_game = true
	# Al mapa del mundo (como el original); NOMAP=1 entra directo en el nivel.
	get_tree().change_scene_to_file("res://scenes/port/world_1_1.tscn" if OS.get_environment("NOMAP") != "" else "res://scenes/port/world_map.tscn")
