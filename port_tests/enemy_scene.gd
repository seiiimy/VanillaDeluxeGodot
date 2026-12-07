extends Node
## Prueba de enemigos/jefes (agente ENEMIGOS). Carga LEVEL/AREA, pone a Mario en X,Y (opcional),
## aplica entradas INPUTS ("f:accion+|-" separadas por comas; acciones: R L J U D run) y POWER,
## guarda capturas en OUTDIR en los fotogramas SHOTS y registra el estado de los enemigos cada LOGN.
## FRAMES = fotogramas totales. GOD=1: Mario no recibe daño (para ver patrones de jefes).
var sc: Node
var m: PortMario
var f := 0
var out := OS.get_environment("OUTDIR") if OS.get_environment("OUTDIR") != "" else "/tmp/es"
var frames := int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 600
var shots := {}
var inputs := {}
var logn := int(OS.get_environment("LOGN")) if OS.get_environment("LOGN") != "" else 30
const ACT := {"R": "move_right", "L": "move_left", "J": "jump", "U": "move_up", "D": "move_down", "run": "run"}
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = OS.get_environment("LEVEL") if OS.get_environment("LEVEL") != "" else "A01"
	W.area = int(OS.get_environment("AREA")) if OS.get_environment("AREA") != "" else 1
	for s in OS.get_environment("SHOTS").split(",", false):
		shots[int(s)] = true
	for s in OS.get_environment("INPUTS").split(",", false):
		var p := s.split(":")
		inputs[int(p[0])] = inputs.get(int(p[0]), []) + [p[1]]
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
func _physics_process(_d: float) -> void:
	f += 1
	if sc.mario == null:
		return
	if m == null:
		m = sc.mario
		if sc.time_left <= 0.0:
			sc.time_left = 400.0  # algunas zonas (salas de jefe) traen tiempo 0 en sus datos
		if OS.get_environment("POWER") != "":
			m.get_power(OS.get_environment("POWER"))
		if OS.get_environment("X") != "":
			m.global_position = Vector2(float(OS.get_environment("X")), float(OS.get_environment("Y")))
			sc.camera.snap_to_target()
	if f == 5 and OS.get_environment("SCAN") != "":
		print("DATA solid ", sc.data.solid_rects, " size ", sc.data.size_tiles, " entr ", sc.data.entrances.map(func(e): return [e.id, e.pos]))
		var a := OS.get_environment("SCAN").split(",")
		var ss := m.get_world_2d().direct_space_state
		var line := ""
		for x in range(int(a[0]), int(a[1]), 8):
			var q := PhysicsRayQueryParameters2D.create(Vector2(x, float(a[2])), Vector2(x, float(a[2]) + 3000.0), 1)
			var r := ss.intersect_ray(q)
			line += "%d:%d " % [x, int(r.position.y) if r else -1]
		print("SCAN ", line)
	if OS.get_environment("GOD") != "":
		m.invulnerable = 999.0
	if OS.get_environment("BOT") == "stomp" and f > 60:
		_bot()
	if OS.get_environment("BOT") == "drop" and f > 60:
		_drop()
	if OS.get_environment("FIRETEST") != "" and f == int(OS.get_environment("FIRETEST")):
		# Una bola de fuego justo delante de cada enemigo/jefe activo (prueba de la integración).
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is PortEnemy and e.active:
				var fb := PortFireball.new()
				fb.dir = 1
				fb.vy = 0.0
				fb.position = e.global_position + Vector2(-12, -6)
				sc.add_child(fb)
				print("FUEGO a ", e.debug_state())
	if OS.get_environment("FIRETEST") != "" and f > int(OS.get_environment("FIRETEST")) and f < int(OS.get_environment("FIRETEST")) + 6:
		for fb in get_tree().get_nodes_in_group("fireballs"):
			print("  fb ", fb.global_position)
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is PortEnemy and e.active:
				print("  en ", e.global_position, " mode ", e.mode, " act ", e.active)
	for t in OS.get_environment("TP").split(",", false):
		var q := t.split(":")
		if int(q[0]) == f:
			m.global_position = Vector2(float(q[1]), float(q[2]))
	for a in inputs.get(f, []):
		var name: String = ACT[a.substr(0, a.length() - 1)]
		if a.ends_with("+"): Input.action_press(name)
		else: Input.action_release(name)
	if f % logn == 0:
		var line := "f %d mario %s v %s st %d |" % [f, m.global_position.round(), (m.velocity / 60.0).snapped(Vector2(0.01, 0.01)), m.state]
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.has_method("debug_state"):
				line += " " + e.debug_state()
		if OS.get_environment("WALKERS") != "":
			for e in get_tree().get_nodes_in_group("enemies"):
				if e is PortWalker and not (e is PortEnemy):
					line += " W%s%s" % [e.global_position.round(), "" if e.process_mode != Node.PROCESS_MODE_DISABLED else "(sale)"]
		for e in get_tree().get_nodes_in_group("boss"):
			if e.has_method("debug_state"):
				line += " " + e.debug_state()
		print(line)
	if shots.has(f):
		get_viewport().get_texture().get_image().save_png("%s/f%04d.png" % [out, f])
	if f >= frames:
		get_tree().quit()


var _jhold := 0
## Bot sencillo: salta sobre el jefe cuando está cerca y se aparta cuando está en el caparazón.
func _bot() -> void:
	var b: Node2D = null
	for e in get_tree().get_nodes_in_group("boss"):
		if e is PortEnemy:
			b = e
	if b == null:
		return
	var dx: float = b.global_position.x - m.global_position.x
	var shell: bool = b.get("_state") == 4
	for a in ["move_left", "move_right"]: Input.action_release(a)
	if m.is_on_floor():
		if _jhold == 0 and absf(dx) < 44.0 and absf(dx) > 20.0 and not shell:
			_jhold = 18
		elif shell and absf(dx) < 40.0:
			_jhold = 18
	if _jhold > 0:
		_jhold -= 1
		Input.action_press("jump")
		Input.action_press("move_right" if dx > 0 else "move_left")
	else:
		Input.action_release("jump")
		if not m.is_on_floor():
			Input.action_press("move_right" if dx > 0 else "move_left")


var _last_drop := 0
## Deja caer a Mario sobre el jefe (prueba del pisotón y de la secuencia del combate).
func _drop() -> void:
	for e in get_tree().get_nodes_in_group("boss"):
		if e is PortEnemy and e.get("_state") == 2 and m.is_on_floor() and f - _last_drop > 90:
			_last_drop = f
			m.global_position = e.global_position + Vector2(0, -60)
			m.velocity = Vector2(0, 60)
			print("DROP f", f)
