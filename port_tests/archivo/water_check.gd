extends Node
## Agua real del nivel: LEVEL/AREA (por defecto A06_2), nada a la derecha con brazadas. Capturas en OUT.
var sc: Node
var m: PortMario
var f := 0
var out := "/tmp/fork_b2"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = OS.get_environment("LEVEL") if OS.get_environment("LEVEL") != "" else "A06"
	W.area = int(OS.get_environment("AREA")) if OS.get_environment("AREA") != "" else 2
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
func _snap(tag: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, OS.get_environment("TAG"), tag])
func _st() -> String:
	var v = m.view
	return v._mmim_ctrl.state_name() if v and v._mmim_ctrl else "?"
func _physics_process(_d: float) -> void:
	f += 1
	if f < 40:
		return
	if m == null:
		m = sc.mario
		print("ZONES ", m.water_zones, " start ", m.global_position)
		if OS.get_environment("POWER") != "":
			m.get_power(OS.get_environment("POWER"))
	var t := f - 40
	var script_mode := OS.get_environment("MODE")
	if script_mode == "up":
		# Sube nadando sin parar (salir por la superficie).
		if t % 20 == 0: Input.action_press("jump")
		if t % 20 == 12: Input.action_release("jump")
		if t == 0:
			# Columna sin sólidos desde 48 px sobre la superficie hasta 80 px por debajo.
			var z: Rect2 = m.water_zones[0]
			var ss := m.get_world_2d().direct_space_state
			for x in range(int(z.position.x) + 64, int(z.end.x), 8):
				var free := true
				for y in range(int(z.position.y) - 48, int(z.position.y) + 80, 4):
					var q := PhysicsPointQueryParameters2D.new()
					q.position = Vector2(x, y)
					for dx in [-10, 0, 10]:
						q.position = Vector2(x + dx, y)
						if not ss.intersect_point(q, 1).is_empty():
							free = false
				if free:
					m.global_position = Vector2(x, z.position.y + 70)
					m.velocity = Vector2.ZERO
					print("COLUMNA ", x)
					break
	else:
		if t == 30: Input.action_press("move_right")
		if t >= 60 and t % 30 == 0 and (t < 195 or t > 265): Input.action_press("jump")
		if t >= 60 and t % 30 == 4 and (t < 195 or t > 265): Input.action_release("jump")
		if t == 200: Input.action_press("jump")  # mantener A (HoldPaddle)
		if t == 260: Input.action_release("jump")
	if t % 10 == 0:
		print("t", t, " pos ", m.global_position.round(), " v ", m.velocity.round(), " water ", m.in_water, " hold ", m.paddle_hold, " floor ", m.is_on_floor(), " st ", _st())
	if t in [20, 75, 120, 230, 300]:
		_snap("t%d" % t)
	if t == 360:
		get_tree().quit()
