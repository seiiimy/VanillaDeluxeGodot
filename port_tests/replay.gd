extends Node
# Reproduce el mismo guion de entradas que el emulador (solo pruebas locales).
var world: Node
var f := -1
var _beat_log := 0
var ev := {}
var xy_log := []
const MAP := {"RIGHT": "move_right", "LEFT": "move_left", "Y": "run", "A": "jump", "DOWN": "move_down"}
static var _runs := 0

static var _f := -1
var _last_coins := -1
static var _log := []
static var _ev := {}


func _ready() -> void:
	_runs += 1
	var W = load("res://scripts/port/world_1_1.gd")
	if _runs > 1 and W.reload_reason != "pipe":
		# El nivel se ha recargado (meta o muerte): la grabación ya está escrita.
		get_tree().quit()
		return
	if _runs > 1:
		# Cambio de zona por una tubería: se sigue con la misma grabación.
		W.reload_reason = ""
		f = _f
		xy_log = _log
		ev = _ev
		process_physics_priority = 1000
		world = load("res://scenes/port/world_1_1.tscn").instantiate()
		add_child(world)
		return
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	if OS.get_environment("LEVEL") != "":
		var lv := OS.get_environment("LEVEL").split("_")
		W.level = lv[0]
		W.area = int(lv[1]) if lv.size() > 1 else 1
	for l in FileAccess.get_file_as_string(OS.get_environment("INPUTS") if OS.get_environment("INPUTS") != "" else "/home/claude/test/inputs.txt").split("\n"):
		var p := l.split(" ", false)
		if p.size() == 3:
			if not ev.has(int(p[0])): ev[int(p[0])] = []
			ev[int(p[0])].append([p[1], p[2]])
	# Corre después de Mario: registra la posición tras el fotograma y deja preparadas las
	# entradas del siguiente, como llegan las del teclado (antes del fotograma de física).
	process_physics_priority = 1000
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _physics_process(_d: float) -> void:
	if world == null or world.get("mario") == null:
		return
	f += 1
	if PortSound.bgm_beat != _beat_log:
		_beat_log = PortSound.bgm_beat
		print("BEAT ", f)
	if f == 0:
		if OS.get_environment("START_TIME") != "":
			world.time_left = float(OS.get_environment("START_TIME"))
		for e in ev.get(0, []):
			var a0 := InputEventAction.new()
			a0.action = MAP[e[1]]
			a0.pressed = e[0] == "press"
			Input.parse_input_event(a0)
		Input.flush_buffered_events()
		return
	for e in ev.get(f, []):
		var a := InputEventAction.new()
		a.action = MAP[e[1]]
		a.pressed = e[0] == "press"
		Input.parse_input_event(a)
		if not a.pressed:
			Input.action_release(a.action)
	Input.flush_buffered_events()
	var m: PortMario = world.mario
	if OS.get_environment("FORCE_MEGA") != "":
		var fm := OS.get_environment("FORCE_MEGA").split(" ")
		if f == int(fm[0]):
			m.global_position = Vector2(float(fm[1]), float(fm[2]))
			m.velocity = Vector2.ZERO
			m.size = PortMario.Size.SMALL
			m._apply_hitbox()
			for n in world.get_children():
				if n is PortItem:
					n.queue_free()
			m.mega()
	if m.state == PortMario.State.DEAD and not has_meta("dead_at"):
		set_meta("dead_at", f)
	if has_meta("dead_at") and f > int(get_meta("dead_at")) + 5 and OS.get_environment("NOQUIT") == "":
		FileAccess.open("/home/claude/test/port_xy.txt", FileAccess.WRITE).store_string("\n".join(xy_log))
		print("MUERTE en f ", get_meta("dead_at"))
		get_tree().quit()
		return
	if OS.get_environment("ENEMY_AT") != "" and abs(f - int(OS.get_environment("ENEMY_AT"))) < 200 and f % 20 == 0:
		for n in world.get_children():
			if n is PortWalker and absf(n.global_position.x - m.global_position.x) < 300:
				print("en f ", f, " ", n.species, " ", n.global_position, " act ", n.active, " dir ", n.dir, " mode ", n.mode)
	if OS.get_environment("SHELL_LOG") != "":
		for n in world.get_children():
			if n is PortWalker and n.active and n.species == "koopa":
				print("K ", f, " ", n.global_position, " ", n.mode, " floor ", n.is_on_floor(), " wall ", n.is_on_wall())
			elif n is PortWalker and f > 1150 and f < 1180:
				print("G ", f, " ", n.global_position, " ", n.mode)
	var gx := -1.0
	for n in world.get_children():
		if n is PortWalker and n.active and n.mode != PortWalker.Mode.DEAD and (gx < 0 or absf(n.global_position.x - m.global_position.x) < absf(gx - m.global_position.x)):
			gx = n.global_position.x
	_f = f
	_log = xy_log
	_ev = ev
	if OS.get_environment("PROBE") != "" and f == int(OS.get_environment("PROBE")):
		var q := PhysicsPointQueryParameters2D.new()
		for yy in range(244, 266):
			q.position = Vector2(224.5, yy + 0.5)
			var r := get_viewport().world_2d.direct_space_state.intersect_point(q, 4)
			print("PROBE ", yy, " ", r.map(func(e): return str(e.collider) + ":" + str(e.collider.get_class())))
	if OS.get_environment("COINLOG") != "" and world.coins != _last_coins:
		_last_coins = world.coins
		print("COIN ", f, " ", world.coins)
	if OS.get_environment("SMALL_AT") != "" and f == int(OS.get_environment("SMALL_AT")):
		m.size = PortMario.Size.SMALL
		m._apply_hitbox()
	xy_log.append("%d %.4f %.4f %.4f %d %.3f %d %.2f %.2f %d %d %d" % [f, m.global_position.x, m.global_position.y, gx, world.score, world.time_left, m.state, world.camera.ds_left(), world.camera.global_position.y, m.size, m.mega_meter, _mv_visible(world)])
	if f % 10 == 0:
		FileAccess.open("/home/claude/test/port_xy.txt", FileAccess.WRITE).store_string("\n".join(xy_log))
		print("f ", f, " t ", Time.get_ticks_msec())
	if OS.get_environment("STARS") != "":
		world.star_coins = [true, true, true]
	if str(f) in OS.get_environment("SHOTS").split(","):
		get_viewport().get_texture().get_image().save_png("/home/claude/test/rep_%d.png" % f)
	if f >= int(OS.get_environment("END") if OS.get_environment("END") != "" else "300"):
		FileAccess.open("/home/claude/test/port_xy.txt", FileAccess.WRITE).store_string("\n".join(xy_log))
		get_tree().quit()


func _mv_visible(world: Node) -> int:
	var v = world.mario.view
	if v:
		if OS.get_environment("INVLOG") != "" and world.mario.invulnerable > 0.0 and true:
			print("INV ", Engine.get_physics_frames(), " ", world.mario.invulnerable * 60.0, " ", v.visible)
		return 1 if v.visible else 0
	return -1
