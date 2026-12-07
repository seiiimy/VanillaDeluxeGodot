extends Node
## Prueba de los sprites de cámara, agua y lava (fork CÁMARA). LEVEL, AREA, POS ("x,y" opcional),
## RIGHT=1 para correr a la derecha, FRAMES, SNAPS ("f1,f2,..." capturas en /tmp/camara).
var world: Node
var f := 0
var snaps: Array = []
var out := "/tmp/camara"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = OS.get_environment("LEVEL") if OS.get_environment("LEVEL") != "" else "A01"
	W.area = int(OS.get_environment("AREA")) if OS.get_environment("AREA") != "" else 1
	W.entry = int(OS.get_environment("ENTRY")) if OS.get_environment("ENTRY") != "" else -1
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	world.reload_requested.connect(func(): print("RELOAD area ", W.area, " entry ", W.entry, " f ", f); get_tree().quit())
	add_child(world)
	for s in OS.get_environment("SNAPS").split(",", false):
		snaps.append(int(s))
func _physics_process(_d: float) -> void:
	f += 1
	var m = world.get("mario")
	if m == null:
		return
	if f == 30 and OS.get_environment("POS") != "":
		var p := OS.get_environment("POS").split(",")
		m.global_position = Vector2(float(p[0]), float(p[1]))
		world.camera.snap_to_target()
	if f == 40 and OS.get_environment("RIGHT") == "1":
		Input.action_press("move_right")
	if f == 40 and OS.get_environment("LEFT") == "1":
		Input.action_press("move_left")
	if OS.get_environment("SWIM") == "1" and f % 20 == 0:
		Input.action_press("jump")
	elif OS.get_environment("SWIM") == "1" and f % 20 == 3:
		Input.action_release("jump")
	if f % 60 == 0:
		print("cp ", world.checkpoint, " f ", f, " mario ", m.global_position.round(), " st ", m.state, " water ", m.in_water, " cam ", world.camera.global_position, " ds ", world.camera.ds_left())
	if f in snaps:
		get_viewport().get_texture().get_image().save_png("%s/%s_%d_%d.png" % [out, OS.get_environment("LEVEL"), int(OS.get_environment("AREA")), f])
	if f >= int(OS.get_environment("FRAMES")):
		get_tree().quit()
