class_name PortWorldMap
extends Node2D
## Mapa del mundo 1 (pantalla de arriba): terreno 3D `map/w1.nsbmd`, caminos `map/w1_move.nsbca`
## (move00…move22: una animación por camino, como en el original) y Mario andando entre casillas.
## MEDIDO (RAM del original en el mapa, tabla de mundos en 0x20E79C4): casillas, sus conexiones
## [destino, camino, banderas] (bits 0-1 = dirección 0 arriba 1 derecha 2 abajo 3 izquierda;
## 0x40 = el camino se recorre al revés) y los caminos con cartel de Monedas Estrella (5).
## APROXIMADO: el seguimiento de la cámara (suavizado) y los desbloqueos
## (un camino hacia delante se abre al terminar el nivel de la casilla).

signal play_level(code: String)
signal back

const NODES := [
	[0, [[1, 0, 0x1]]],
	[1, [[0, 0, 0x43], [2, 1, 0x1], [17, 21, 0x2]]],
	[2, [[1, 1, 0x43], [3, 2, 0x1], [18, 10, 0x0]]],
	[3, [[2, 2, 0x43], [14, 3, 0x1], [8, 11, 0x2]]],
	[13, [[14, 4, 0x43], [5, 5, 0x1], [9, 12, 0x0]]],
	[4, [[4, 5, 0x43], [15, 6, 0x1], [10, 13, 0x2]]],
	[5, [[15, 7, 0x43], [16, 8, 0x1], [13, 17, 0x0]]],
	[14, [[16, 9, 0x43]]],
	[18, [[3, 11, 0x40]]],
	[16, [[4, 12, 0x43]]],
	[19, [[5, 13, 0x40]]],
	[17, [[12, 14, 0x41]]],
	[9, [[15, 15, 0x42], [11, 14, 0x3], [16, 16, 0x1]]],
	[18, [[6, 17, 0x43]]],
	[20, [[3, 3, 0x43], [4, 4, 0x1], [18, 22, 0x40]]],
	[20, [[5, 6, 0x43], [6, 7, 0x2], [12, 15, 0x0]]],
	[20, [[6, 8, 0x42], [12, 16, 0x40], [7, 9, 0x1]]],
	[23, [[1, 21, 0x40]]],
	[17, [[2, 10, 0x43], [14, 22, 0x1]]],
]
## Caminos con cartel de Monedas Estrella (en la tabla de caminos: 5 monedas, bandera 2).
const SIGN_PATHS := [11, 13, 15, 17]
const LEVELS := {1: "A01", 2: "A02", 3: "A03", 4: "A07", 5: "A04", 6: "A05", 7: "A08", 12: "A06"}
const DIRS := {"ui_up": 0, "ui_right": 1, "ui_down": 2, "ui_left": 3}

var node := 0
var cleared := {}
var star_coins := 0
var who := "mario"
var _sv := SubViewport.new()
var _cam := Camera3D.new()
var _mario := Node3D.new()
var _skel: Skeleton3D
var _rests := []
var _anim: NitroAnim
var _moves: NitroAnim
var _pos := {}          # casilla -> Vector3
var _walk: Array = []   # puntos del camino en curso
var _wi := 0
var _to := -1
var _f := 0
var _out := TextureRect.new()


func _ready() -> void:
	_sv.size = Vector2i(256, 192)
	_sv.own_world_3d = true
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sv)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color8(120, 200, 248)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.75
	_sv.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -20, 0)
	sun.light_energy = 0.5
	_sv.add_child(sun)
	var terrain := RomStore.get_model("/map/w1.nsbmd")
	if terrain:
		_sv.add_child(terrain.build())
	_moves = RomStore.get_anim("/map/w1_move.nsbca")
	_compute_nodes()
	_build_props()
	_build_mario()
	_cam.fov = 36.0
	_sv.add_child(_cam)
	_out.texture = _sv.get_texture()
	add_child(_out)
	_mario.position = _pos.get(node, Vector3.ZERO)
	_update_cam(true)


## Puntos de un camino (animación moveNN del original), en el sentido pedido.
func _path(i: int, reverse: bool) -> Array:
	var name := "move%02d" % i
	if _moves == null or not _moves.anims.has(name):
		return []
	var n := int(_moves.anims[name].frames)
	var pts := []
	for fr in n:
		var t: Array = _moves.sample(name, fr, [Transform3D()])
		pts.append((t[0] as Transform3D).origin)
	if reverse:
		pts.reverse()
	return pts


func _compute_nodes() -> void:
	_pos[0] = Vector3.ZERO
	var todo := [0]
	while not todo.is_empty():
		var a: int = todo.pop_front()
		for c in NODES[a][1]:
			var b: int = c[0]
			if _pos.has(b):
				continue
			var p := _path(c[1], (c[2] & 0x40) != 0)
			if p.is_empty():
				continue
			_pos[b] = p[p.size() - 1]
			if not _pos.has(a):
				_pos[a] = p[0]
			todo.append(b)
	# la casilla de salida es el principio del primer camino
	var p0 := _path(0, false)
	if not p0.is_empty():
		_pos[0] = p0[0]


## Objetos de cada casilla (modelos del ROM): punto de nivel, agujero del 1-2, torre, castillo y
## casas Toad (kinoko r/g/b/p según el tipo de casilla 16-19).
func _build_props() -> void:
	# la casa roja junto al 1-2 es la de tipo 17 (captura del original); el resto de colores, a ojo
	var by_type := {13: "/map/w1_tower.nsbmd", 14: "/map/w1_castle.nsbmd", 16: "/map/w1_kinoko_g.nsbmd",
		17: "/map/w1_kinoko_r.nsbmd", 18: "/map/w1_kinoko_b.nsbmd", 19: "/map/w1_kinoko_p.nsbmd"}
	for i in NODES.size():
		if not _pos.has(i):
			continue
		var t: int = NODES[i][0]
		var path := ""
		if by_type.has(t):
			path = by_type[t]
		elif LEVELS.has(i):   # la salida (casilla 0) no lleva punto (captura del original)
			path = "/map/map_point.nsbmd"
		if path == "":
			continue
		# punto de nivel: texturas del .nsbtp (inicio, sin terminar en rojo, terminado)
		var ov := {}
		if path == "/map/map_point.nsbmd":
			ov = {} if i == 0 or cleared.has(LEVELS.get(i, "")) else {"point_c5.1": "point_c5.3" if i == 2 else "point_c5.2"}   # rojo: sin terminar (el 1-2, agujero)
		var m := RomStore.get_model(path, 0, ov)
		if m == null:
			continue
		var n: Node3D = m.build()
		n.position = _pos[i]
		_sv.add_child(n)


func _build_mario() -> void:
	var pl := "luigi" if who == "luigi" else "mario"
	var body := RomStore.get_model("/player/%s_model_LZ.bin" % pl, 0)
	var head := RomStore.get_model("/player/%s_head_cap_LZ.bin" % pl, 0, {"@texmtx": 1})
	_anim = RomStore.get_anim("/player/pl_%s_LZ.bin" % pl)
	if body == null:
		return
	_sv.add_child(_mario)
	_skel = body.build()
	_mario.add_child(_skel)
	if head:
		var att := BoneAttachment3D.new()
		_skel.add_child(att)
		att.bone_name = "face_1"
		att.add_child(head.build())
	for b in body.bones:
		_rests.append(b.rest)
	_mario.scale = Vector3.ONE * MARIO_K


## MEDIDO (RAM): en el mapa Mario es el modelo grande con escala 1 (en la intro, 2).
const MARIO_K := 1.0
## MEDIDO (cámara del mapa, actor 322 en la RAM): mira a (x acotada, 9, z) desde 336 unidades,
## 49,2° por encima (posición = objetivo + (0; 254,46; 219,43)); x acotada a [-285, 544] en el mundo 1.
const CAM_OFF := Vector3(0, 254.46, 219.43)
const CAM_Y := 9.0
const CAM_X := Vector2(-285, 544)


func _update_cam(snap := false) -> void:
	var c := _mario.position
	c.x = clampf(c.x, CAM_X.x, CAM_X.y)
	c.y = CAM_Y
	var want := c + CAM_OFF
	_cam.position = want if snap else _cam.position.lerp(want, 0.15)
	_cam.look_at(_cam.position - CAM_OFF, Vector3.UP)


func _open(from: int, c: Array) -> bool:
	if c[1] in SIGN_PATHS:
		return star_coins >= 5
	if c[0] == 17:
		return false   # camino secreto (salida secreta): aún no
	if (c[2] & 0x40) != 0:
		return true    # volver atrás siempre
	var t: int = NODES[from][0]
	if t == 0 or t == 20:
		return true
	return cleared.has(LEVELS.get(from, "")) or not LEVELS.has(from)


func _physics_process(_d: float) -> void:
	_f += 1
	var name := "wait"
	if not _walk.is_empty():
		name = "walk"
		var target: Vector3 = _walk[_wi]
		_mario.look_at(Vector3(target.x, _mario.position.y, target.z), Vector3.UP, true) if target.distance_to(_mario.position) > 0.01 else null
		_mario.position = target
		_wi += 1
		if _wi >= _walk.size():
			_walk = []
			node = _to
	if _anim and _anim.anims.has(name) and _skel:
		var poses: Array = _anim.sample(name, _f % maxi(1, int(_anim.anims[name].frames)), _rests)
		for i in poses.size():
			_skel.set_bone_pose(i, poses[i])
	_update_cam()


func _unhandled_input(e: InputEvent) -> void:
	if not _walk.is_empty():
		return
	for a in DIRS:
		if e.is_action_pressed(a):
			for c in NODES[node][1]:
				if (c[2] & 3) == DIRS[a] and _open(node, c):
					_walk = _path(c[1], (c[2] & 0x40) != 0)
					_wi = 0
					_to = c[0]
					return
	if e.is_action_pressed("ui_accept") or e.is_action_pressed("jump"):
		if LEVELS.has(node):
			play_level.emit(LEVELS[node])
	elif e.is_action_pressed("ui_cancel"):
		back.emit()
