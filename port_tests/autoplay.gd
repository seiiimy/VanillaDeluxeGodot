extends Node
## Autojuego reactivo para grabar: corre a la derecha, salta huecos, muros y enemigos. FIXTURE=ROM, FRAMES=n
var world: Node
var f := 0
var jump_left := 0
var cool := 0
var clear_f := 0
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.level = OS.get_environment("LEVEL") if OS.get_environment("LEVEL") != "" else "A01"
	W.area = int(OS.get_environment("AREA")) if OS.get_environment("AREA") != "" else 1
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
var last_x := 0.0
var down_t := 0
func _ray(a: Vector2, b: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, 1)
	return not world.get_world_2d().direct_space_state.intersect_ray(q).is_empty()
func _physics_process(_d: float) -> void:
	f += 1
	var m = world.get("mario")
	if m == null:
		return
	if OS.get_environment("STAR") != "" and f % 480 == 60 and m.state != 4:
		m.get_power("star")   # prueba de recorrido: invencible ante enemigos
	if f == 60 and OS.get_environment("POWER") != "":
		m.get_power(OS.get_environment("POWER"))
	if f == 85 and OS.get_environment("START") != "":   # START=x,y: prueba del final del nivel
		var sp := OS.get_environment("START").split(",")
		m.global_position = Vector2(float(sp[0]), float(sp[1]))
	if f == 90:
		Input.action_press("move_right")
		Input.action_press("run")
	if f % 120 == 0:
		print("f ", f, " x ", m.global_position, " st ", m.state)
	if f < 90:
		return
	if cool > 0: cool -= 1
	var p: Vector2 = m.global_position
	if jump_left > 0:
		jump_left -= 1
		if jump_left == 0: Input.action_release("jump")
	elif m.is_on_floor() and cool == 0:
		var need := false
		# hueco delante
		if not _ray(p + Vector2(22, -4), p + Vector2(22, 70)): need = true
		# muro delante
		if _ray(p + Vector2(0, -10), p + Vector2(22, -10)): need = true
		# atascado contra algo (tubería, bloque)
		if absf(m.velocity.x) < 90 and f > 100: need = true
		# enemigo cerca
		for e in get_tree().get_nodes_in_group("enemies"):
			var d: Vector2 = e.global_position - p
			if d.x > 0 and d.x < 58 and absf(d.y) < 40: need = true
		if need:
			Input.action_press("jump")
			jump_left = 34
			cool = 12
	if m.state == 4:
		print("MUERE f ", f, " x ", m.global_position, " zona ", world.get("area"))
		get_tree().quit()
		return
	# atascado: probar a bajar (tuberías hacia abajo)
	if f % 150 == 0:
		if absf(m.global_position.x - last_x) < 24.0:
			Input.action_press("move_down")
			down_t = 30
		last_x = m.global_position.x
	if down_t > 0:
		down_t -= 1
		if down_t == 0:
			Input.action_release("move_down")
	if m.state == 5:
		if clear_f == 0: print("META f ", f, " secreta ", world.get("_goal_secret"))
		clear_f += 1
	if clear_f > 420 or f >= int(OS.get_environment("FRAMES")):
		get_tree().quit()
