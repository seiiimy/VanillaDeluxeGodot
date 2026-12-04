class_name PortMarioView
extends Node2D
## Dibuja a Mario con su modelo 3D y animaciones originales, extraídos del ROM del jugador,
## renderizado en un SubViewport y mostrado como sprite 2D (como hace NSMB DS).

const V := 128                 # resolución del render interno
const BIG_PX := 32.0           # altura de Mario grande medida en el original (px)
const SMALL_PX := 22.0         # Mario pequeño medido en el original (px)
const MARGIN := 0.04
const FIRE := 100
const ICE := 101
const LEAF := 102
var _last_throw := 0              # clave del modelo de fuego en _models

var mario: PortMario
var _viewport := SubViewport.new()
var _sprite := Sprite2D.new()
var _pivot := Node3D.new()
var _camera := Camera3D.new()
var _models := {}             # Size -> {root, skel, rests, height, min_y}
var _anims := []              # [NitroAnim]
var _anim_name := ""
var _frame := 0.0
var _ok := false


static func load_assets() -> Dictionary:
	# Cuerpo y cabeza tienen versión grande (índice 0) y pequeña (índice 1) en el ROM.
	# Cabezas: matriz de textura del material (los ojos usan escala 2 con espejo: sin ella sale un solo ojo).
	var T := {"@texmtx": 1}
	var big := RomStore.get_model("/player/mario_model_LZ.bin", 0)
	var small := RomStore.get_model("/player/mario_model_LZ.bin", 1)
	var head := RomStore.get_model("/player/mario_head_cap_LZ.bin", 0, T)
	var small_head := RomStore.get_model("/player/mario_head_cap_LZ.bin", 1, T)
	var anims := []
	for f in ["/player/pl_mario_LZ.bin", "/player/pl_LZ.bin", "/player/pl2_LZ.bin", "/player/plnovs_LZ.bin"]:
		var a := RomStore.get_anim(f)
		if a:
			anims.append(a)
	# Mario de fuego: misma malla con la segunda paleta (512 bytes después) de cuerpo y cabeza,
	# comprobado en la VRAM de texturas del original.
	var fire_body := RomStore.get_model("/player/mario_model_LZ.bin", 0, {"@n_mario_body": 512})
	var fire_head := RomStore.get_model("/player/mario_head_cap_LZ.bin", 0, {"@n_mario_head": 512, "@texmtx": 1})
	var dead_head := RomStore.get_model("/player/mario_deadhead_LZ.bin", 0, T)
	var small_dead_head := RomStore.get_model("/player/mario_deadhead_LZ.bin", 1, T)
	# Meta: cabeza sin gorra + gorra suelta animada (`cap_LZ`), como en el original.
	var caps := {}
	for i in 2:
		caps[i] = [RomStore.get_model("/player/mario_head_nocap_LZ.bin", i, T), RomStore.get_model("/player/cap_model_LZ.bin", i, T)]
	caps[2] = [RomStore.get_model("/player/mario_head_nocap_LZ.bin", 0, {"@n_mario_head": 512, "@texmtx": 1}), RomStore.get_model("/player/cap_model_LZ.bin", 0, {"@n_mario_head": 512, "@texmtx": 1})]
	# Mario de hielo (flor de hielo de Mario vs Luigi): mismas mallas con los colores de hielo.
	var I := {"~recolor": "ice", "@texmtx": 1}
	var ice_body := RomStore.get_model("/player/mario_model_LZ.bin", 0, {"~recolor": "ice"})
	var ice_head := RomStore.get_model("/player/mario_head_cap_LZ.bin", 0, I)
	caps[3] = [RomStore.get_model("/player/mario_head_nocap_LZ.bin", 0, I), RomStore.get_model("/player/cap_model_LZ.bin", 0, I)]
	# Super Hoja = traje de tanuki de MMIM: textura del traje sobre el mismo modelo.
	var K := {"~recolor": "tanooki", "@texmtx": 1}
	var leaf_body := RomStore.get_model("/player/mario_model_LZ.bin", 0, {"~recolor": "tanooki"})
	var leaf_head := RomStore.get_model("/player/mario_head_cap_LZ.bin", 0, K)
	caps[4] = [RomStore.get_model("/player/mario_head_nocap_LZ.bin", 0, K), RomStore.get_model("/player/cap_model_LZ.bin", 0, K)]
	var ok := big != null and small != null and head != null and small_head != null
	return {"ok": ok, "leaf_body": leaf_body, "leaf_head": leaf_head, "ice_body": ice_body, "ice_head": ice_head, "fire_body": fire_body, "fire_head": fire_head, "big": big, "small": small, "head": head, "small_head": small_head,
		"dead_head": dead_head, "small_dead_head": small_dead_head, "anims": anims, "caps": caps,
		"cap_anim": RomStore.get_anim("/player/cap_LZ.bin")}


func _ready() -> void:
	var assets := load_assets()
	if not assets.ok:
		push_warning("No se pudo leer el modelo de Mario del ROM; se usa el dibujo provisional.")
		return
	_anims = assets.anims
	_viewport.size = Vector2i(V, V)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.55
	_viewport.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, 25, 0)
	light.light_energy = 0.9
	_viewport.add_child(light)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_viewport.add_child(_camera)
	_viewport.add_child(_pivot)
	_models[PortMario.Size.BIG] = _make(assets.big, assets.head, assets.dead_head, assets.caps[0])
	_models[PortMario.Size.SMALL] = _make(assets.small, assets.small_head, assets.small_dead_head, assets.caps[1])
	if assets.fire_body and assets.fire_head:
		_models[FIRE] = _make(assets.fire_body, assets.fire_head, assets.dead_head, assets.caps[2])
	if assets.ice_body and assets.ice_head:
		_models[ICE] = _make(assets.ice_body, assets.ice_head, assets.dead_head, assets.caps[3])

	if assets.leaf_body and assets.leaf_head and PortModAssets.available():
		_models[LEAF] = _make(assets.leaf_body, assets.leaf_head, assets.dead_head, assets.caps[4])

		_tail = _make_tail(_models[LEAF])
	_cap_anim = assets.cap_anim
	# Modelo base: el Mario de Mario vs Luigi (mallas, texturas y animaciones de la copia del jugador)
	# sobre los esqueletos de la DS. Sin esos recursos se queda el de la ROM.
	var mvl = PortModAssets.json("mvl_mario.json")
	if mvl != null:
		var forms := {PortMario.Size.BIG: "mvl_all.png", PortMario.Size.SMALL: "mvl_all.png", FIRE: "mvl_all_fireflower.png",
			ICE: "mvl_all_iceflower.png", LEAF: "mmim_tanooki.png"}
		for k in forms:
			if _models.has(k):
				if k != LEAF:
					_use_mvl(_models[k], mvl.models["small" if k == PortMario.Size.SMALL else "large"], forms[k], false, k == PortMario.Size.SMALL)
		# Super Hoja: el traje de tanuki de MMIM es otra malla entera (`mario_model`, con capucha y orejas)
		# con su textura; así lo hace el propio mod (tanookiMesh + mat_mario_tanooki).
		var tan = PortModAssets.json("tanooki.json")
		if tan != null and _models.has(LEAF):
			_use_mvl(_models[LEAF], {"body": tan}, "mmim_tanooki.png", true)
		_spin_yaw = mvl.anims.get("tail_spin_yaw", [])
		_mvl_anim = PortUnityAnim.new()
		_mvl_anim.setup(mvl.anims.large, _models[PortMario.Size.BIG].skel)
		# Mario pequeño con sus propios clips de MvL (small_model|…), en su esqueleto.
		_mvl_anim_small = PortUnityAnim.new()
		_mvl_anim_small.setup(mvl.anims.get("small", {}), _models[PortMario.Size.SMALL].skel)
		for a in _anims:
			for ua in [_mvl_anim, _mvl_anim_small]:
				for nm in ua._src:
					if a.has(nm) and not ua.rom_frames.has(nm):
						ua.rom_frames[nm] = a.frames(nm)
	# Las animaciones están hechas para el esqueleto grande: el pequeño conserva sus huesos.
	var big_m: Dictionary = _models[PortMario.Size.BIG]
	var small_m: Dictionary = _models[PortMario.Size.SMALL]
	for k in [FIRE, ICE, LEAF]:
		if _models.has(k):
			_models[k].refs = big_m.refs
	small_m.refs = big_m.rests
	var by: float = (big_m.rests[1] as Transform3D).origin.length()
	var sy: float = (small_m.rests[1] as Transform3D).origin.length()
	small_m.ratio = sy / by if by > 0.0 else 1.0
	_sprite.texture = _viewport.get_texture()
	# Al entrar al castillo la DS deja de dibujar a Mario a la derecha del borde de la puerta.
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float clip_x = 1e9;\nvarying float wx;\nvoid vertex() { wx = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x; }\nvoid fragment() { if (wx > clip_x) { discard; } }\n"
	_clip_mat = ShaderMaterial.new()
	_clip_mat.shader = sh
	_sprite.material = _clip_mat
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)
	_ok = true


func is_active() -> bool:
	return _ok


var _cap_anim: NitroAnim
var _goal_yaw := 0x3000
const IMMEDIATE := ["turn", "trned", "jump", "jump_b", "2jump1", "2jmp_b_1", "2jmp_c_1", "roll_jump", "firejmp", "fire_at", "dead_pose", "goal_puton_cap", "goal_jump_ed"]
var _pending := ""
var _prev_x := 0.0
var _was_dj := false
var _dj_anim := "2jmp_c_1"
var _last_phys := -1
var _last_speed := 1.0
var _xf := {}
var _shell_spin := 0.0
const SHELL_ANIMS := {"walk": "shell_walk", "run": "shell_run", "b_dash": "shell_b_dush", "b_dash2": "shell_b_dush2"}  # fundido en curso (animación anterior)


## Duración del fundido (s) según las transiciones del Animator de Mario en MMIM: caer → planear 0,1;
## doble salto → planear 0,26; triple → 0,46; con estrella → 0,16; planear → caer 0,14; al aterrizar, 0.
static func _xfade_time(from: String, to: String) -> float:
	if to == "tanookifly":
		if from == "roll_jump":
			return 0.46
		if from.begins_with("2jmp") or from.begins_with("2jump"):
			return 0.26
		if from.begins_with("star"):
			return 0.16
		return 0.1
	if from == "tanookifly" and to in ["jump2", "jump", "jump_b"]:
		return 0.14
	return 0.0
var _last_loop := true
var _clip_mat: ShaderMaterial
## Borde izquierdo de la puerta del castillo respecto al mástil (melonDS: a x = mástil + 198 Mario
## sale medio tapado; a +213 ya no se ve).
static var LEAD := float(OS.get_environment("LEAD")) if OS.get_environment("LEAD") != "" else 3.0  # medido en el triple salto contra melonDS
const DOOR_CLIP := 192.0  # borde derecho de la puerta: columnas oscuras 4203–4223 en melonDS
const SMALL_CAP_K := 1.0
const SMALL_CAP_Y := 1.15  # medido contra melonDS (Mario pequeño en la meta)
const SMALL_CAP_PITCH := -60.0  # giro en Y para que se vea de perfil, como en melonDS


static func _ds_angle(a: int) -> float:
	var v := a & 0xFFFF
	if v >= 0x8000:
		v -= 0x10000
	return v * TAU / 65536.0


static func _turn(cur: int, target: int) -> int:
	var r := (target - cur) & 0xFFFF
	if r >= 0x8000:
		r -= 0x10000
	var st := maxi(absi(r) / 10, 0x400)
	if absi(r) <= st:
		return target & 0xFFFF
	return (cur + signi(r) * st) & 0xFFFF


func _make(body: NitroModel, head_model: NitroModel, dead_model: NitroModel = null, cap_pair: Array = []) -> Dictionary:
	var skel := body.build()
	var root := Node3D.new()
	root.add_child(skel)
	var face := -1
	var head_node: Node3D
	var dead_node: Node3D
	var nocap_node: Node3D
	var cap_node: Node3D
	for i in body.bones.size():
		if body.bones[i].name == "face_1":
			face = i
	if face >= 0:
		var att := BoneAttachment3D.new()
		skel.add_child(att)
		att.bone_name = "face_1"
		head_node = head_model.build()
		att.add_child(head_node)
		if dead_model:
			dead_node = dead_model.build()
			dead_node.visible = false
			att.add_child(dead_node)
		if cap_pair.size() == 2 and cap_pair[0] and cap_pair[1]:
			nocap_node = cap_pair[0].build()
			if body == RomStore.get_model("/player/mario_model_LZ.bin", 1):
				# La cabeza sin gorra del pequeño (índice 1) es un 16 % más grande que su cabeza con
				# gorra, al revés que en el grande (sin gorra un 5 % menor): se iguala esa proporción.
				nocap_node.scale = Vector3.ONE * 0.817
			nocap_node.visible = false
			att.add_child(nocap_node)
			cap_node = cap_pair[1].build()
			cap_node.visible = false
			skel.add_child(cap_node)  # la animación de la gorra va en el espacio del modelo
	root.visible = false
	_pivot.add_child(root)
	# Altura en reposo (cuerpo + cabeza) para encuadrar la cámara.
	var aabb: AABB = (skel.get_child(0) as MeshInstance3D).get_aabb()
	var hb := head_model.surfaces
	if face >= 0 and not hb.is_empty():
		var fw := Transform3D.IDENTITY
		var b := face
		while b >= 0:
			fw = body.bones[b].rest * fw
			b = body.bones[b].parent
		for s in hb:
			for v in s.verts:
				aabb = aabb.expand(fw * v)
	var rests := []
	for bn in body.bones:
		rests.append(bn.rest)
	return {"root": root, "skel": skel, "rests": rests, "height": aabb.size.y, "min_y": aabb.position.y, "refs": [], "ratio": 1.0,
		"head": head_node, "dead_head": dead_node, "nocap": nocap_node, "cap": cap_node,
		"cap_rest": (cap_pair[1].bones[0].rest if cap_pair.size() == 2 and cap_pair[1] else Transform3D.IDENTITY)}


var _mvl_anim: PortUnityAnim
var _mvl_anim_small: PortUnityAnim
var _eye_mats: Array = []
var _blink_t := 240
var _spin_yaw: Array = []
var _cur_small := false


func _find(name: String):
	if OS.get_environment("ROM_ANIMS") == "":
		var ua: PortUnityAnim = _mvl_anim_small if _cur_small else _mvl_anim
		if ua and ua.has(name):
			return ua
	for a in _anims:
		if a.has(name):
			return a
	return null


var _was_floor := true
var _land_t := 0
var _land_anim := "jumped"
var _crouch_t := 0
var _pound_land_t := 0
var _was_pound := false


## Animación según el estado, con las reglas medidas en el juego original (campo de animación
## de Mario en RAM): quieto `wait`, caminar `walk`, correr `run` y `b_dash` (ver abajo), saltar `jump` y caer `jump2` (a 0,5 fotogramas por tick),
## aterrizar parado `jumped`, agacharse `squat_start` + `stoop`.
## Devuelve [nombre, fotogramas de animación por tick de 60 Hz, en bucle].
func _pick_animation() -> Array:
	var m := mario
	if m.state == PortMario.State.PIPE:
		return ["walk", 2.0, true] if m.pipe_walk else ["wait", 1.0, true]
	var on_floor := m.is_on_floor()
	var speed := absf(m.velocity.x) / PortMario.F
	# Al aterrizar el original solo pone `jumped` si Mario no avanza (medido: aterrizando con
	# velocidad sigue con andar/correr). La velocidad del cuerpo puede quedar a 0 en el fotograma
	# del choque con el suelo: se mira también lo que avanzó.
	var moved := absf(m.global_position.x - _prev_x)
	_prev_x = m.global_position.x
	if on_floor and not _was_floor and maxf(speed, moved) < 0.1 and (m.input_axis == 0.0 or (speed < 0.01 and m.is_on_wall() and signf(m.get_wall_normal().x) == -signf(m.input_axis))) and m.state == PortMario.State.NORMAL:
		_land_t = 12
		if OS.get_environment("ANIMLOG") != "": print("LAND ", Engine.get_physics_frames() - 9, " spd ", speed, " moved ", moved, " in ", m.input_axis, " wall ", m.is_on_wall())
		# Medido (campo de animación en RAM): pequeño `small_jumped`; tras un doble salto `2jumped`.
		_land_anim = "small_jumped" if m.size == PortMario.Size.SMALL else ("2jumped" if _was_dj else "jumped")
	if _was_pound and on_floor:
		_pound_land_t = 6
	_was_pound = m.state == PortMario.State.POUND_FALL
	_was_floor = on_floor
	if on_floor:
		_was_dj = false
	else:
		_land_t = 0  # un salto corta el aterrizaje (no queda pendiente para el siguiente)
	if m.crouching:
		_crouch_t += 1
	else:
		_crouch_t = 0
	if m.is_mega():
		if not on_floor:
			return ["big_jump_st", 1.0, false]
		if speed < 0.05:
			return ["big_wait", 1.0, true]
		return ["big_walk", maxf(1.0, 2.0 * speed), true]
	if m.throw_t > _last_throw:
		_anim_name = ""  # nuevo lanzamiento: la animación empieza de cero
	_last_throw = m.throw_t
	if m.throw_t > 0 and m.state == PortMario.State.NORMAL:
		return ["firejmp", 1.0, false] if m.throw_air else ["fire_at", 1.0, false]
	if m.in_shell and _mvl_anim and _mvl_anim.has("shell_run"):
		return ["shell_in", 1.0, false]  # metido en el caparazón (animación del DS)
	# Traje de tanuki: animaciones de Mario de MMIM (coletazo y vuelo/planeo).
	if m.leaf and m.state == PortMario.State.NORMAL and _mvl_anim:
		# Como su Animator: planeo `tanookifly` a ×1,3 (el coletazo solo gira el modelo: ver _process).
		if not m.is_on_floor() and _mvl_anim.has("tanookifly") and Input.is_action_pressed("jump") and m.velocity.y > 0.0:
			return ["tanookifly", 1.3, true]
	match m.state:
		PortMario.State.DEAD:
			# Original: `dead_pose` en bucle (1/tick) mientras está quieto, luego `dead` a 1,5/tick.
			return ["dead_pose", 1.0, true] if m._state_t * PortMario.F <= 30.5 else ["dead", 1.5, false]
		PortMario.State.POUND_SPIN: return ["hipsr", 1.0, false]
		PortMario.State.POUND_FALL: return ["hipat", 1.0, false]
		PortMario.State.WALL_SLIDE: return ["wsld", 1.0, true]
		PortMario.State.GOAL:
			match m.goal_phase:
				0: return ["tree_start", 1.0, false] if m.goal_t < 19 else (["tree_pose", 1.0, false] if m.goal_t < 32 else ["tree_wait", 0.5, true])
				1: return ["goal_jump", 0.5, false]  # medido: 0,5
				2: return ["goal_jump_ed", 1.0, false] if m.goal_t < 52 else ["goal_puton_cap", 1.0, false]
				3: return ["run", 2.25, true]  # medido: empieza en el fotograma 11 y avanza 2,25
				_: return ["wait", 1.0, true]
	if _pound_land_t > 0:
		_pound_land_t -= 1
		return ["hiped", 1.0, false]
	if m.crouching:
		return ["squat_start", 1.0, false] if _crouch_t <= 2 else ["stoop", 1.0, false]
	if not on_floor:
		if m.triple_jump:
			return ["roll_jump", 0.5, false]  # medido: el contador de animación avanza 0,5 por fotograma
		if m.double_jump:
			# El original elige al azar la animación del doble salto (en la partida 2 salen 2jmp_b_1, con
			# el puño, y 2jmp_c_1, girando de frente); dura todo el salto, sin pasar a otra al caer.
			if not _was_dj:
				_dj_anim = "2jmp_b_1" if randf() < 0.5 else "2jmp_c_1"
			_was_dj = true
			# Medido: al acabar `2jmp_x_1` sigue `2jmp_x_2` hasta aterrizar.
			var a1 = _find(_dj_anim)
			if _anim_name == _dj_anim.replace("_1", "_2") or (_anim_name == _dj_anim and a1 and _frame >= a1.frames(_dj_anim) - 1):
				return [_dj_anim.replace("_1", "_2"), 0.5, false]
			return [_dj_anim, 0.5, false]
		_was_dj = false
		if m.velocity.y < 0.0:
			return ["jump_b", 0.5, false] if m.bounced else ["jump", 0.5, false]  # medido: tras pisar, `jump_b`
		return ["jump2", 0.5, false]
	# Derrape (medido en melonDS): `turn` a 1 (se queda en su último fotograma) mientras frena y
	# está parado; `trned` a 4 mientras arranca hacia el otro lado.
	if m.skid_state == 1 or m.skid_state == 2:
		return ["turn", 1.0, false]
	if m.skid_state == 3:
		return ["trned", 4.0, false]
	if _land_t > 0:
		_land_t -= 1
		return [_land_anim, 1.0, false]
	if speed < 0.01:
		return ["wait", 1.0, true]  # comparado con melonDS: el pequeño quieto no usa small_wait (gira la cabeza)
	# Medido en el original: b_dash a velocidad máxima (3,0 px/f) a 4,5 fotogramas/tick;
	# run por encima de 1,5 px/f a 1,5·v; walk a máx(2; 2,5·v − 0,105).
	if speed >= 2.999:
		return ["b_dash2", 4.5, true]
	if speed > 1.5:
		return ["b_dash", 1.5 * speed - 0.045, true]
	return ["run", maxf(2.0, 2.5 * speed - 0.105), true]


func _process(delta: float) -> void:
	if not _ok or mario == null:
		return
	var size := mario.size
	if mario.state == PortMario.State.GROWING:
		size = PortMario.Size.BIG if int(mario._state_t * 12.0) % 2 == 0 else PortMario.Size.SMALL
	_cur_small = size == PortMario.Size.SMALL  # clips del esqueleto que se ve
	var key = size
	if mario.fire_flash >= 0:
		delta = 0.0  # pausa: pose quieta, solo parpadean los colores
	var pw := mario.shown_power()
	if size == PortMario.Size.BIG and pw == "fire" and _models.has(FIRE):
		key = FIRE
	elif size == PortMario.Size.BIG and pw == "ice" and _models.has(ICE):
		key = ICE
	elif size == PortMario.Size.BIG and pw == "leaf" and _models.has(LEAF):
		key = LEAF
	_blink()
	if _tail:
		_tail.visible = size == PortMario.Size.BIG and pw == "leaf"
		# Guantes: los de puño (A), como las manos del Mario de MvL en estas animaciones; los B son
		# manos abiertas enormes que no encajan en ellas.
		for h in _hands:
			_hands[h].visible = h.begins_with("handA") and not (OS.get_environment("NOHAND") != "" and h.ends_with(OS.get_environment("NOHAND")))

		_tail_pose()
	if OS.get_environment("TAILSHOT") != "" and str(Engine.get_physics_frames()) in OS.get_environment("TAILSHOT").split(","):
		_viewport.get_texture().get_image().save_png("/tmp/tailshot.png" if not "," in OS.get_environment("TAILSHOT") else "/tmp/tailshot_%d.png" % Engine.get_physics_frames())

	var model: Dictionary = _models[key]
	for k in _models:
		_models[k].root.visible = _models[k] == model
	if _clip_mat:
		var door := mario.state == PortMario.State.GOAL and mario.goal_phase >= 3
		_clip_mat.set_shader_parameter("clip_x", mario._goal_x + DOOR_CLIP if door else 1e9)
	# La animación avanza por fotogramas de física (60 por segundo, como la DS), no por tiempo de
	# pantalla: así va a la misma velocidad con cualquier tasa de refresco.
	var phys := Engine.get_physics_frames()
	var ticks := clampi(phys - _last_phys, 0, 4) if _last_phys >= 0 else 1
	_last_phys = phys
	var pick: Array = _pick_animation() if ticks > 0 or _anim_name == "" else [_anim_name, _last_speed, _last_loop]
	# Con el caparazón azul el DS corre con sus propias animaciones (shell_run de MvL, el resto de la ROM).
	if mario.blue and SHELL_ANIMS.has(pick[0]) and _find(SHELL_ANIMS[pick[0]]) != null:
		pick = [SHELL_ANIMS[pick[0]], pick[1], pick[2]]
	# Cambios de animación como en el original (contador en RAM 0x21B6CCC, partida 2 entera):
	# los saltos cambian en el mismo fotograma y muestran 0 primero; el resto (andar, correr,
	# aterrizar, quieto, caer…) cambia un fotograma después y el primer valor ya es la velocidad.
	if ticks > 0 and pick[0] != _anim_name and _anim_name != "" and not pick[0] in IMMEDIATE and _pending != pick[0]:
		_pending = pick[0]
		pick = [_anim_name, _last_speed, _last_loop]
	elif ticks > 0:
		_pending = ""
	var anim = _find(pick[0])
	if anim == null:
		anim = _find("wait")
	if pick[0] != _anim_name:
		# Traje de tanuki: fundido entre animaciones con los tiempos del Animator de MMIM.
		var xd := _xfade_time(_anim_name, pick[0]) if key == LEAF and _anim_name != "" else 0.0
		_xf = {"anim": _find(_anim_name), "name": _anim_name, "frame": _frame, "speed": _last_speed,
			"loop": _last_loop, "t": 0.0, "dur": xd} if xd > 0.0 else {}
		_anim_name = pick[0]
		_frame = -float(pick[1]) if pick[0] in IMMEDIATE and pick[0] != "trned" else 0.0
		if pick[0] == "run" and mario.state == PortMario.State.GOAL:
			_frame += 11.0
	_last_speed = pick[1]
	_last_loop = pick[2]
	_frame += pick[1] * ticks
	var total: int = anim.frames(_anim_name) if anim and anim.has(_anim_name) else 1
	# La imagen del modelo sale con retraso respecto a la física (pose → esqueleto → SubViewport →
	# pantalla): se muestra la pose de LEAD fotogramas después para que coincida con el original.
	var fr := _frame + float(pick[1]) * LEAD
	var f := int(fr) % total if pick[2] else mini(int(fr), total - 1)
	var skel: Skeleton3D = model.skel
	var an_name: String = _anim_name if anim and anim.has(_anim_name) else "wait"
	# Fotograma fraccionario: la animación se interpola entre muestras (como el original, sin saltos).
	var ff := fmod(fr, float(total)) if pick[2] else minf(fr, float(total - 1))
	if OS.get_environment("ANIMLOG") != "": print("ANIM ", Engine.get_physics_frames() - 9, " ", _anim_name, " ", _frame, " ", pick[1])
	var poses: Array = anim.sample(an_name, ff, model.rests, model.refs, model.ratio) if anim else model.rests
	if not _xf.is_empty() and key != LEAF:
		_xf = {}
	if not _xf.is_empty() and _xf.anim != null:
		_xf.frame += _xf.speed * ticks
		_xf.t += ticks / 60.0
		var w: float = clampf(_xf.t / _xf.dur, 0.0, 1.0)
		var ot: int = _xf.anim.frames(_xf.name)
		var of: float = fmod(_xf.frame, float(ot)) if _xf.loop else minf(_xf.frame, float(ot - 1))
		var old: Array = _xf.anim.sample(_xf.name, of, model.rests, model.refs, model.ratio)
		var mixed := []
		for i in poses.size():
			var a: Transform3D = old[i]
			var b: Transform3D = poses[i]
			var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), w)
			mixed.append(Transform3D(Basis(q).scaled(a.basis.get_scale().lerp(b.basis.get_scale(), w)), a.origin.lerp(b.origin, w)))
		poses = mixed
		if w >= 1.0:
			_xf = {}
	for i in poses.size():
		var t: Transform3D = poses[i]
		skel.set_bone_pose_position(i, t.origin)
		skel.set_bone_pose_rotation(i, t.basis.get_rotation_quaternion())
		skel.set_bone_pose_scale(i, t.basis.get_scale())
	var dead := mario.state == PortMario.State.DEAD
	# Gorra en la mano solo mientras la animación de la gorra la mueve: antes (transformación nula)
	# y al quedar quieta otra vez sobre la cabeza (fotograma 108) se ve la cabeza con gorra.
	var cap_off := false
	var cp: Array = []
	if _anim_name == "goal_puton_cap" and model.cap != null and _cap_anim != null and not dead and f < 108:
		var cname := "s_goal_puton_cap" if size == PortMario.Size.SMALL else "goal_puton_cap"
		cp = _cap_anim.sample(cname, f, [model.cap_rest])
		cap_off = (cp[0] as Transform3D).origin.length() > 0.01
	if model.dead_head:
		# Con el modelo de MvL no hay cabeza de muerte aparte: sus ojos pasan al estado de muerte.
		var mvl_head: bool = model.has("mvl_head")
		model.dead_head.visible = dead and not mvl_head
		model.head.visible = (not dead or mvl_head) and not cap_off
	if model.has("mvl_shell"):
		model.mvl_shell.visible = pw == "shell" and size == PortMario.Size.BIG
	if model.has("mvl_cap"):
		# Modelo de MvL: cabeza sin gorra y la gorra en la mano mientras está quitada.
		model.mvl_cap.visible = cap_off
		model.nocap.visible = cap_off
		if model.cap:
			model.cap.visible = false
	elif model.cap:
		model.nocap.visible = cap_off
		model.cap.visible = cap_off
		if cap_off:
			var ct: Transform3D = cp[0]
			if size == PortMario.Size.SMALL:
				# La gorra es el mismo modelo para los dos tamaños; en el pequeño (otra escala de
				# unidades) el original la dibuja más grande y más arriba: se escala todo su transform.
				var k := SMALL_CAP_K
				ct = Transform3D(ct.basis * Basis(Vector3.UP, deg_to_rad(SMALL_CAP_PITCH)).scaled(Vector3.ONE * k), ct.origin * Vector3(1.0, SMALL_CAP_Y, 1.0))
			(model.cap as Skeleton3D).set_bone_pose(0, ct)
	# Orientación: de perfil, algo girado hacia la cámara (0x3000 en la RAM del original); al morir
	# mira de frente. En la meta, giros medidos en melonDS (ángulo Y de Mario):
	# - agarrado al mástil, 29 fotogramas antes de saltar rodea el mástil hasta 0xC000;
	# - salta en 0x4000; ya en el suelo, al fotograma 31 gira de frente (0);
	# - al echar a andar: 0x2000 y luego 0x3000.
	# Los giros de la meta avanzan max(resto/10, 0x400) por fotograma.
	if dead:
		_pivot.rotation.y = 0.0
	elif mario.state == PortMario.State.GOAL:
		if delta > 0.0:
			match mario.goal_phase:
				0:
					if mario.goal_t >= PortMario.GOAL_HOLD - 29 and is_equal_approx(mario.global_position.y, mario._goal_bottom):
						_goal_yaw = _turn(_goal_yaw, 0xC000)
				1:
					_goal_yaw = 0x4000
				2:
					if mario.goal_t >= 31:
						_goal_yaw = _turn(_goal_yaw, 0)
				_:
					_goal_yaw = mini(_goal_yaw + 0x2000, 0x3000) if _goal_yaw < 0x3000 else 0x3000
		_pivot.rotation.y = _ds_angle(_goal_yaw)
	else:
		_goal_yaw = 0x3000
		var yaw := _ds_angle(0x3000) * mario.facing
		_pivot.rotation.y = lerp_angle(_pivot.rotation.y, yaw, clampf(delta * 18.0, 0.0, 1.0))
		if not (mario.leaf and mario.tail_t > 0) and _slash:
			_slash.visible = false
		if mario.leaf and mario.tail_t > 0:
			# Coletazo: el giro de `3dLand-tail_attack` de MMIM (×1,5); sin él, una vuelta lineal.
			var k := float(PortMario.TAIL_TIME - mario.tail_t) * 1.5
			var turn := TAU * k / (PortMario.TAIL_TIME * 1.5)
			if _spin_yaw.size() > 1:
				var i := clampi(int(k), 0, _spin_yaw.size() - 1)
				var j := mini(i + 1, _spin_yaw.size() - 1)
				turn = deg_to_rad(lerpf(float(_spin_yaw[i]), float(_spin_yaw[j]), k - float(i)))
			_pivot.rotation.y = yaw + turn * mario.facing
			_slash_update(turn)
		if mario.in_shell:
			_shell_spin += 0.5  # el caparazón gira mientras se desliza (velocidad a ojo)
			_pivot.rotation.y = yaw + _shell_spin * mario.facing
	# Encuadre: pies cerca del borde inferior.
	var h: float = model.height
	# Encuadre centrado en el modelo y con margen de sobra: en el triple salto (gira entero) o con
	# la gorra en la mano el modelo se salía del cuadro y salía recortado. El tamaño en pantalla no
	# cambia (lo compensa el factor de escala).
	var s := h * 2.2
	var cy: float = model.min_y + h * 0.5
	_camera.size = s
	_camera.position = Vector3(0, cy, 50)
	var target := (BIG_PX if size == PortMario.Size.BIG else SMALL_PX) * mario.mega_scale()
	var px_per_unit := float(V) / s
	var scale_f := target / (h * px_per_unit)
	# Se renderiza a la resolución final (como el 3D nativo de la DS): reducir 128 px con filtrado
	# lineal perdía detalle y los guantes salían como manchas blancas.
	# Con el zoom de la meta la DS dibuja a Mario más grande (más píxeles): igual aquí.
	var cam2d := get_viewport().get_camera_2d()
	var zk := cam2d.zoom.x if cam2d else 1.0
	# Vista ancha (CANVAS_ITEMS): se dibuja a la resolución real de la ventana (alta calidad);
	# en la vista DS, a la resolución de la DS.
	var win := get_window()
	var hq := 1.0
	if win and win.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and win.content_scale_size.y > 0:
		hq = maxf(1.0, float(win.size.y) / win.content_scale_size.y)
	if OS.get_environment("TAILSHOT") != "":  # pruebas: render grande del modelo
		hq = 6.0
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if hq > 1.0 else CanvasItem.TEXTURE_FILTER_NEAREST
	var px := clampi(roundi(V * scale_f * zk * hq), 8, V * 8)
	if _viewport.size.x != px:
		_viewport.size = Vector2i(px, px)
	_sprite.scale = Vector2.ONE * (scale_f * V / px)
	_sprite.position = Vector2(0, -(cy - model.min_y) * px_per_unit * scale_f)  # pies en el origen
	var blink := mario.invulnerable > 0.0 and int(mario.invulnerable * 20.0) % 2 == 0
	visible = not blink


## Super Hoja: traje de tanuki de MiiBumm's Mega Item Mod (capucha en la cabeza y cola en `spin`, con
## las animaciones de cola del mod). El giro del coletazo hace girar a todo Mario.
var _tail: Node3D
var _tail_mesh: MeshInstance3D


func _make_tail(m: Dictionary) -> Node3D:
	var skel: Skeleton3D = m.skel
	# Cola del traje de tanuki de MMIM, colocada por el importador respecto a su hueso.
	_mod_mesh("scarf", skel)  # pañuelo de Mario del mod
	# Guantes del traje (MMIM): puños (A) y manos abiertas (B); el mod cambia entre ellos por script.
	for h in ["handA_l", "handA_r", "handB_l", "handB_r"]:
		var n := _mod_mesh(h, skel)
		if n:
			_hands[h] = n
	var tail := _mod_mesh("tail", skel)
	if tail:
		_tail_mesh = tail.get_child(0)
		_tail_data = PortModAssets.json("tail.json")
	return tail


## Malla de MMIM (`<name>.json` + `<name>.png`, vértices en el espacio del modelo de la DS relativos al
## hueso) colgada de ese hueso: se deshace el giro de reposo del hueso para que los ejes sean los del modelo.
func _mod_mesh(name: String, skel: Skeleton3D, tex_name := "") -> Node3D:
	var d = PortModAssets.json(name + ".json")
	if d == null or skel.find_bone(String(d.bone)) < 0:
		return null
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = PortModAssets.tex(tex_name if tex_name != "" else name + ".png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var mi := MeshInstance3D.new()
	mi.mesh = _mod_arrays(d, d.v)
	mi.material_override = mat
	var holder := Node3D.new()
	holder.add_child(mi)
	var bi := skel.find_bone(String(d.bone))
	if d.get("space", "") == "model":  # vértices en el espacio del modelo en reposo
		holder.transform = skel.get_bone_global_rest(bi).affine_inverse()
	else:
		holder.basis = skel.get_bone_global_rest(bi).basis.orthonormalized().inverse()
	var att := BoneAttachment3D.new()
	att.bone_name = String(d.bone)
	skel.add_child(att)
	att.add_child(holder)
	return holder


static func _mod_arrays(d: Dictionary, verts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in d.f:
		for k in [0, 2, 1]:
			var i: int = f[k]
			var uv: Array = d.uv[i] if i < d.uv.size() else [0, 0]
			st.set_uv(Vector2(uv[0], 1.0 - uv[1]))
			var v: Array = verts[i]
			st.add_vertex(Vector3(v[0], v[1], v[2]))
	st.generate_normals()
	return st.commit()


var _tail_data = null
var _hands := {}
var _tail_anim := ""
var _tail_f := 0


## Cola: animaciones del propio mod (`tailwait` en reposo, `tailattack` en el coletazo, `tailfly` al
## planear o volar), a 60 fotogramas por segundo como en el mod.
var _tail_xf := {}


func _tail_pose() -> void:
	if not _tail or not _tail.visible or _tail_data == null or not _tail_data.has("anims"):
		return
	var name := "tailwait"
	if mario.tail_t > 0:
		name = "tailattack"
	elif not mario.is_on_floor() and Input.is_action_pressed("jump") and mario.velocity.y > 0.0:
		name = "tailfly"
	if not _tail_data.anims.has(name):
		return
	if name != _tail_anim:
		# Fundidos de la capa de la cola en MMIM: → planear 0,1 s; planear → caer 0,21; coletazo → 0,1.
		var dur: float = {"tailfly": 0.1}.get(name, 0.21 if _tail_anim == "tailfly" else (0.1 if _tail_anim == "tailattack" else 0.0))
		_tail_xf = {"name": _tail_anim, "f": _tail_f, "t": 0.0, "dur": dur} if dur > 0.0 and _tail_anim != "" else {}
		_tail_anim = name
		_tail_f = 0
	var frames: Array = _tail_data.anims[name]
	var verts: Array = frames[_tail_f % frames.size()]
	if not _tail_xf.is_empty():
		_tail_xf.t += 1.0 / 60.0
		var w: float = clampf(_tail_xf.t / _tail_xf.dur, 0.0, 1.0)
		var of: Array = _tail_data.anims[_tail_xf.name]
		var ov: Array = of[_tail_xf.f % of.size()]
		_tail_xf.f += 1
		var mix := []
		for i in verts.size():
			var a: Array = ov[i]
			var b: Array = verts[i]
			mix.append([lerpf(a[0], b[0], w), lerpf(a[1], b[1], w), lerpf(a[2], b[2], w)])
		verts = mix
		if w >= 1.0:
			_tail_xf = {}
	_tail_mesh.mesh = _mod_arrays(_tail_data, verts)
	_tail_f += 1



## Mario de Mario vs Luigi: cuerpo, cabeza con gorra y cabeza sin gorra, con los pesos de sus huesos
## sobre el esqueleto de la DS (sus poses de enlace son el reposo de la DS). `atlas` es la textura de la
## forma (normal, fuego, hielo o el traje de tanuki de MMIM, que usa el mismo mapa de texturas).
func _use_mvl(m: Dictionary, parts: Dictionary, atlas: String, hood := false, small := false) -> void:
	var skel: Skeleton3D = m.skel
	var made := {}
	for part in ["body", "head_cap", "head_nocap"]:
		if not parts.has(part):
			continue
		var d: Dictionary = parts[part]
		var skin := Skin.new()
		for b in d.bones:
			skin.add_named_bind(String(b), skel.get_bone_global_rest(maxi(skel.find_bone(String(b)), 0)).affine_inverse())
		var mesh := ArrayMesh.new()
		for si in d.subs.size():
			var st := SurfaceTool.new()
			st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for t in d.subs[si]:
				for k in [0, 2, 1]:
					var i: int = t[k]
					var uv: Array = d.uv[i]
					st.set_uv(Vector2(uv[0], 1.0 - uv[1]))
					st.set_bones(PackedInt32Array([int(d.i[i][0]), int(d.i[i][1]), int(d.i[i][2]), int(d.i[i][3])]))
					st.set_weights(PackedFloat32Array([d.w[i][0], d.w[i][1], d.w[i][2], d.w[i][3]]))
					var v: Array = d.v[i]
					st.add_vertex(Vector3(v[0], v[1], v[2]))
			st.generate_normals()
			st.commit(mesh)
			var mname := String(d.mats[si][0]) if d.has("mats") else ("mat_mario_eyes" if si == 0 and d.subs.size() > 1 else "body")
			var tex: Texture2D = PortModAssets.tex(atlas)
			if mname == "mat_mario_eyes":
				tex = PortModAssets.tex("mvl_eyes.png")
			elif mname == "mat_mario_eyes_nocap":
				tex = PortModAssets.tex("mvl_eyes_nocap.png")
			elif mname == "mat_mario_head_nocap":
				tex = PortModAssets.tex("mvl_head.png")
			if mname.begins_with("mat_mario_eyes"):
				# Ojos de MvL: 4 estados apilados (abiertos, entornados, cerrados, enfadados) y repetición
				# en espejo en horizontal: se muestran los abiertos.
				var sm := ShaderMaterial.new()
				sm.shader = _eyes_shader()
				sm.set_shader_parameter("tex", tex)
				mesh.surface_set_material(si, sm)
				_eye_mats.append(sm)
				continue
			if mname == "mat_mario_head_nocap":
				# La cabeza sin gorra repite su textura en espejo (como la DS): sus UV van de 0,6 a 4,4.
				var hm := ShaderMaterial.new()
				hm.shader = _mirror_shader()
				hm.set_shader_parameter("tex", tex)
				mesh.surface_set_material(si, hm)
				continue
			var mat := StandardMaterial3D.new()
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.albedo_texture = tex
			mesh.surface_set_material(si, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.skin = skin
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		made[part] = mi
	if not made.has("body"):
		return
	m["mvl_head"] = true
	# Fuera la malla y las cabezas de la ROM (la cabeza al morir y la gorra suelta de la meta se quedan).
	(skel.get_child(0) as MeshInstance3D).visible = false
	if m.head:
		m.head.visible = false
	if hood:
		# Malla entera con cabeza (traje de tanuki): sin cabezas aparte; la de morir sigue siendo la de la ROM.
		var dummy := Node3D.new()
		skel.add_child(dummy)
		m.head = dummy
		if m.nocap:
			m.nocap.visible = false
			m.nocap = Node3D.new()
			skel.add_child(m.nocap)
		return
	# Gorra en la mano de MvL para la meta (con la textura de gorra de cada forma).
	var capn := _mod_mesh("mvl_cap_in_hand", skel, atlas.replace("_all", "_cap")) if not small else null
	if capn:
		capn.visible = false
		m["mvl_cap"] = capn
	# Caparazón azul de MvL (hueso `spin`): solo con el Mario grande normal.
	var shn := _mod_mesh("mvl_blue_shell", skel, "blue_shell.png") if not small and not hood and atlas == "mvl_all.png" else null
	if shn:
		shn.visible = false
		m["mvl_shell"] = shn
	if made.has("head_cap"):
		m.head = made.head_cap
	if m.nocap and made.has("head_nocap"):
		m.nocap.visible = false
		m.nocap = made.head_nocap
		m.nocap.visible = false


static var _eyes_sh: Shader


static func _eyes_shader() -> Shader:
	if _eyes_sh == null:
		_eyes_sh = Shader.new()
		_eyes_sh.code = """shader_type spatial;
render_mode cull_disabled, vertex_lighting;
uniform sampler2D tex : filter_nearest, repeat_disable;
uniform float state = 0.0;
void fragment() {
	float u = UV.x;
	u = mod(u, 2.0);
	if (u > 1.0) { u = 2.0 - u; }
	vec4 c = texture(tex, vec2(u, (clamp(UV.y, 0.0, 1.0) + state) * 0.25));
	if (c.a < 0.5) { discard; }
	ALBEDO = c.rgb;
}
"""
	return _eyes_sh


## Parpadeo como en MvL (MarioPlayerAnimator): cada 3–9 s, entornados, cerrados y entornados 0,1 s
## (6 fotogramas) cada uno. Muerto o golpeado: ojos de muerte (cuarto estado).
func _blink() -> void:
	if _eye_mats.is_empty() or Engine.get_physics_frames() == _last_blink_frame:
		return
	_last_blink_frame = Engine.get_physics_frames()
	_blink_t -= 1
	var st := 0.0
	if _blink_t <= 18 and _blink_t > 0:
		st = 1.0 if (_blink_t > 12 or _blink_t <= 6) else 2.0
	elif _blink_t <= 0:
		_blinks += 1
		_blink_t = 180 + (_blinks * 157) % 360  # 3–9 s, sin azar: las repeticiones salen iguales
	if mario.state == PortMario.State.DEAD:
		st = 3.0
	for sm in _eye_mats:
		(sm as ShaderMaterial).set_shader_parameter("state", st)


var _last_blink_frame := -1
var _blinks := 0


static var _mirror_sh: Shader


static func _mirror_shader() -> Shader:
	if _mirror_sh == null:
		_mirror_sh = Shader.new()
		_mirror_sh.code = """shader_type spatial;
render_mode cull_disabled, vertex_lighting;
uniform sampler2D tex : filter_nearest, repeat_disable;
vec2 mirror(vec2 uv) {
	vec2 m = mod(uv, 2.0);
	return vec2(m.x > 1.0 ? 2.0 - m.x : m.x, m.y > 1.0 ? 2.0 - m.y : m.y);
}
void fragment() {
	vec4 c = texture(tex, mirror(UV));
	if (c.a < 0.5) { discard; }
	ALBEDO = c.rgb;
}
"""
	return _mirror_sh


## Destello del coletazo (`tailslash` de MMIM): un arco en un anillo aplanado a la altura de la cintura
## que sigue a la cola mientras Mario gira (la cola va detrás: ángulo del giro + 180°).
var _slash: Node2D
var _slash_spr: Sprite2D


func _slash_update(turn: float) -> void:
	if _slash == null:
		var t := PortModAssets.tex("tailslash.png")
		if t == null:
			return
		_slash = Node2D.new()
		_slash.scale = Vector2(1.0, 0.35)
		_slash_spr = Sprite2D.new()
		_slash_spr.texture = t
		_slash_spr.scale = Vector2(0.6, 0.6)
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); COLOR = vec4(vec3(1.0), c.a * smoothstep(0.2, 0.9, max(c.r, max(c.g, c.b))) * COLOR.a); }\n"
		var mat := ShaderMaterial.new()
		mat.shader = sh
		_slash_spr.material = mat
		_slash.add_child(_slash_spr)
		_slash.z_index = 1
		add_child(_slash)
	_slash.visible = true
	_slash.position = Vector2(0, -10)
	# Cola detrás de Mario: en pantalla x = −facing·cos(giro), profundidad = sin(giro).
	var a := atan2(sin(turn), -cos(turn) * mario.facing)
	_slash_spr.rotation = a + PI / 2.0
	_slash.modulate.a = clampf(float(mario.tail_t) / 6.0, 0.0, 1.0)
