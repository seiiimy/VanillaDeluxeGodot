extends Node
## Recorre todos los poderes (fire, ice, leaf, shell, hammer, propeller, mini) con su acción y
## guarda capturas en OUTDIR. FIXTURE=ROM, WII_DIR, MOD_ASSETS.
var POWERS: Array = Array(OS.get_environment("POWER").split(","))
var BLOCK := int(OS.get_environment("BLOCK")) if OS.get_environment("BLOCK") != "" else 260
var sc: Node
var m: PortMario
var f := 0
var out := "/tmp/pc"
var _hud_done := false
var _tj := 0       # saltos hechos en la demo de triple salto
var _tj_hold := 0  # fotogramas que queda pulsado el salto
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = OS.get_environment("LEVEL") if OS.get_environment("LEVEL") != "" else "A01"
	W.area = 1
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
	print("WIDE_HUD ", sc.wide_hud != null, " show_bottom ", W.show_bottom, " wii ", PortWiiAssets.available(), " mods ", PortModAssets.available())
func _snap(tag: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, tag])
func _physics_process(_d: float) -> void:
	f += 1
	if f < 40:
		return
	if m == null:
		m = sc.mario
	var i := (f - 40) / BLOCK
	var t := (f - 40) % BLOCK
	if i >= POWERS.size():
		get_tree().quit()
		return
	var k: String = POWERS[i]
	if k == "twirl":
		# Giro en el aire: salto con Mario grande y acción (correr) al empezar a caer.
		if t == 0:
			for a in ["move_right", "run", "jump", "move_down"]: Input.action_release(a)
			m.get_power("")
			m.get_power("big")
		# Tres saltos con giro al empezar a caer.
		for base in [70, 150, 230]:
			if t == base: Input.action_press("jump")
			elif t == base + 30: Input.action_release("jump")
			elif t == base + 34: Input.action_press("run")
			elif t == base + 36: Input.action_release("run")
		if t >= 100 and t <= 135 and t % 2 == 0:
			print("TW t", t, " twirl ", snappedf(m.twirl_t, 0.01), " vy ", snappedf(m.velocity.y / 32.0, 0.01), " yaw ", snappedf(m.view._mm_yaw, 1.0))
		if t == 320: get_tree().quit()
		return
	if k == "triple":
		# Triple salto: corriendo, se vuelve a saltar justo al tocar el suelo (tres veces).
		if t == 0:
			for a in ["move_right", "run", "jump", "move_down"]: Input.action_release(a)
			m.get_power("")
			m.get_power("big")
			_tj = 0
			print("== triple")
			if OS.get_environment("GROUNDSCAN") != "":
				var ss := m.get_world_2d().direct_space_state
				var line := ""
				for x in range(0, 6000, 16):
					var q := PhysicsRayQueryParameters2D.create(Vector2(x, 330), Vector2(x, 700), 1)
					var r := ss.intersect_ray(q)
					line += "%d:%d " % [x, int(r.position.y) if r else -1]
				print("GROUND ", line)
			elif OS.get_environment("TJX") != "":
				m.global_position = Vector2(float(OS.get_environment("TJX")), float(OS.get_environment("TJY")))
				sc.camera.snap_to_target()
		elif t == 60:
			Input.action_press("move_right")
			Input.action_press("run")
			if OS.get_environment("TJV") != "":
				m.velocity.x = float(OS.get_environment("TJV"))
		elif t > int(OS.get_environment("TJT") if OS.get_environment("TJT") != "" else "100"):
			if _tj_hold > 0:
				_tj_hold -= 1
				if _tj_hold == 0:
					Input.action_release("jump")
			elif _tj < 3 and m.is_on_floor():
				Input.action_press("jump")
				_tj += 1
				_tj_hold = 14 if _tj == 3 else 10
		if OS.get_environment("TJWJ") != "" and _tj >= 3 and _tj_hold == 0 and m.state == PortMario.State.WALL_SLIDE:
			Input.action_press("jump")  # salto de pared
			_tj += 1
			_tj_hold = 10
		if OS.get_environment("TJWJF") != "" and t == int(OS.get_environment("TJWJF")):
			m.walljump_n += 1
		if t == 250 and OS.get_environment("TJWJ") == "":
			for a in ["move_right", "run", "jump"]: Input.action_release(a)
		return
	match t:
		0:
			for a in ["move_right", "run", "jump", "move_down"]: Input.action_release(a)
			m.get_power("")
			m.get_power(k)
			print("== ", k, " power=", m.power(), " size=", m.size, " scale=", m.model_scale)
		70: _snap(k + "_a_idle")
		80: Input.action_press("move_right")
		120:
			match k:
				"fire", "ice", "hammer", "leaf": Input.action_press("run")
				"propeller": Input.action_press("jump")
				"shell": Input.action_press("move_down")
				"mini": Input.action_press("jump")
		122:
			if k in ["fire", "ice", "hammer", "leaf"]: Input.action_release("run")
		130:
			if k == "propeller": Input.action_press("run")
		132:
			if k == "propeller": Input.action_release("run")
		135: _snap(k + "_b_action1")
		150: _snap(k + "_c_action2")
		170:
			_snap(k + "_d_action3")
			if k in ["fire", "ice", "hammer"]:
				Input.action_press("run")
		172:
			if k in ["fire", "ice", "hammer"]: Input.action_release("run")
		190: _snap(k + "_e_after")
		200:
			for a in ["jump", "move_down"]: Input.action_release(a)
	if t in [70, 135, 150, 170, 190, 230]:
		print(k, " t", t, " pos ", m.global_position.round(), " vel ", m.velocity.round(), " st ", m.state, " fly ", m.prop_flying, " tail ", m.tail_t,
			" shots f/i/h ", get_tree().get_nodes_in_group("fireballs").size(), "/", get_tree().get_nodes_in_group("iceballs").size(), "/", get_tree().get_nodes_in_group("hammers").size(),
			" inshell ", m.in_shell, " crouch ", m.crouching)
