extends Node
## Sushi de 1-A (A06_2) frente a la medición de melonDS: Mario va de 2452 a +2 px/f 150 f y luego
## +0,56 px/f a la altura MY (inmune); imprime cada Sushi al aparecer, al embestir y al irse.
var world
var f := 0
var x := 2452.0
var seen := {}
func _ready():
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.level = "A06"
	W.area = 2
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _physics_process(_d):
	f += 1
	var m = world.get("mario")
	if m == null:
		return
	if f < 60 and world.camera.ds_left() < 2000.0:   # como en la medición: la cámara (autoscroll) empieza en 2355
		for c in world.get_children():
			var sc = c.get("_scroll")
			if sc is Dictionary and not sc.is_empty():
				for k in sc.nodes.size() - 1:
					if sc.nodes[k + 1].pos.x > 2483.0:
						sc.i = k
						sc.x = 2483.0
						sc.on = true
						break
	x += 2.0 if f <= 150 else 0.56
	m.global_position = Vector2(x, float(OS.get_environment("MY")))
	m.velocity = Vector2.ZERO
	m.invulnerable = 999.0
	var cam = world.get("camera")
	var l: float = cam.ds_left() if cam else 0.0
	for c in world.get_children():
		if c is PortSushi and c.get("_launched"):
			var id: int = c.get_instance_id()
			if not seen.has(id):
				seen[id] = [f, c.position.x - l]
				print("sushi f ", f, " x-cam ", snappedf(c.position.x - l, 0.1), " y ", c.position.y, " dir ", c.dir, " top ", cam.ds_top())
			elif c.get("_lt") == c.t_dash:
				print("  embiste f ", f, " v ", c.get("_v"))
	if f % 300 == 0: print("cam ", l, " mario ", m.global_position)
	if f >= int(OS.get_environment("FRAMES")):
		get_tree().quit()
