extends Node
## Prueba de casa Toad: LEVEL=I01…I04; capturas cada EVERY f en /tmp/hz/; HIT=f1,f2… golpea el
## bloque i-ésimo (en orden) en esos fotogramas llamando a hit_from_below.
var world
var f := 0
func _ready():
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.level = OS.get_environment("LEVEL")
	W.area = int(OS.get_environment("AREA")) if OS.get_environment("AREA") != "" else 1
	if OS.get_environment("ENTRY") != "":
		W.entry = int(OS.get_environment("ENTRY"))
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
	DirAccess.make_dir_recursive_absolute("/tmp/hz")
func _physics_process(_d):
	f += 1
	var hits := OS.get_environment("HIT").split(",", false)
	for k in hits.size():
		if f == int(hits[k]):
			var bl := get_tree().get_nodes_in_group("house_blocks")
			bl.sort_custom(func(a, b): return a.index < b.index)
			if k < bl.size():
				bl[k].hit_from_below(world.get("mario"))
				print("golpe ", k)
	if OS.get_environment("UPX") != "":   # UPX=f:x[:y] pone a Mario en x (e y) y pulsa arriba (puerta)
		var kv := OS.get_environment("UPX").split(":")
		var m = world.get("mario")
		if f == int(kv[0]):
			m.global_position.x = float(kv[1])
			if kv.size() > 2:
				m.global_position.y = float(kv[2])
			var cam = world.get("camera")
			if cam and cam.has_method("snap_to_target"):
				cam.snap_to_target()
		var act := OS.get_environment("UPKEY") if OS.get_environment("UPKEY") != "" else "move_up"
		var hold := int(OS.get_environment("UPHOLD")) if OS.get_environment("UPHOLD") != "" else 2
		if f == int(kv[0]) + 2 or f == int(kv[0]) + 2 + hold:
			var e := InputEventAction.new(); e.action = act; e.pressed = f == int(kv[0]) + 2
			Input.parse_input_event(e)
		if f > int(kv[0]) and f % 10 == 0:
			print("puerta f ", f, " mario ", m.global_position, " vis ", m.visible, " mod ", m.modulate.r, " cortinilla ", world.wipe.visible)
	if f % int(OS.get_environment("EVERY")) == 0:
		get_viewport().get_texture().get_image().save_png("/tmp/hz/%04d.png" % f)
	if f >= int(OS.get_environment("FRAMES")):
		var W = load("res://scripts/port/world_1_1.gd")
		print("vidas ", W.lives, " reserva ", W.reserve)
		for c in world.get_children():
			if c is PortBlock: print("bloque ", c.position, " ", c.visible, " icon ", c.get("_icon").texture if c.get("_icon") else null, " ", c.get("_icon").visible if c.get("_icon") else null, " items ", c.get("_items"))
			if c is PortToadHouse: print("casa ", c.type, " ", c.position)
		get_tree().quit()
