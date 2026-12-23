extends Node
## Prueba de final de nivel: LEVEL, AREA. Meta: pone a Mario 48 px antes del mástil y anda a la
## derecha. Jefes: JEFE=jr (3 pisotones a Bowser Jr) o JEFE=bowser (pulsa el interruptor). Imprime
## "FIN OK" si el nivel termina (world.finished) antes de FRAMES.
var world
var f := 0
func _ready():
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.level = OS.get_environment("LEVEL")
	W.area = int(OS.get_environment("AREA"))
	W.allow_reload = false
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _physics_process(_d):
	f += 1
	var m = world.get("mario")
	var jefe := OS.get_environment("JEFE")
	if f == 30 and jefe == "":
		var g: Dictionary = world.get("_goals")[0]
		m.global_position = Vector2(g.x - float(OS.get_environment("DX")), g.ground - 1.0)
		world.camera.snap_to_target()
	if f > 30 and jefe == "":
		Input.action_press("move_right")
		if f % 40 == 0:
			Input.action_press("jump")
		elif f % 40 == 20:
			Input.action_release("jump")
	if jefe != "" and m:
		m.invulnerable = 999.0
	if jefe == "jr" and f >= 120 and f % 240 == 0:
		for n in get_tree().get_nodes_in_group("enemies"):
			if n is PortBowserJr and n.hits < 3:
				n._stomped(m)
				print("pisotón ", n.hits, " estado ", n._state, " ", n.debug_state())
				break
	if jefe == "bowser" and f == 60:
		for n in world.get_children():
			if n.has_method("_press") and n.get_script() and String(n.get_script().resource_path).ends_with("bowser.gd") == false and n.has_method("_find_bridge"):
				n._press(world)
				print("interruptor")
	if world.get("finished"):
		print("FIN OK ", OS.get_environment("LEVEL"), " f ", f)
		get_tree().quit()
	if f >= int(OS.get_environment("FRAMES")):
		print("FIN NO ", OS.get_environment("LEVEL"), " estado ", m.state, " ", m.global_position)
		get_tree().quit()
