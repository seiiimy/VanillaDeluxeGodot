extends Node
## Prueba de entradas: para cada zona de los niveles LEVELS (p. ej. A01,A02) pone a Mario en cada
## entrada, espera 90 f sin tocar nada y dice si sigue vivo, en el suelo y fuera de paredes.
var world: Node
var f := 0
var todo: Array = []
var cur: Array = []
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	for lv in OS.get_environment("LEVELS").split(","):
		for z in range(1, 6):
			var d := RomStore.get_file("/course/%s_%d.bin" % [lv, z])
			if d.size() < 64:
				continue
			var off := d.decode_u32(5 * 8)
			var sz := d.decode_u32(5 * 8 + 4)
			for i in range(off, off + sz - 19, 20):
				if OS.get_environment("ONLY") == "" or OS.get_environment("ONLY") == "%s_%d:%d" % [lv, z, d[i + 8]]:
					todo.append([lv, z, d[i + 8], d.decode_u16(i), d.decode_u16(i + 2), d[i + 14]])
	_next()
func _next() -> void:
	if world:
		world.queue_free()
		world = null
	if todo.is_empty():
		get_tree().quit()
		return
	cur = todo.pop_front()
	var W = load("res://scripts/port/world_1_1.gd")
	W.level = cur[0]
	W.area = cur[1]
	W.entry = cur[2]
	W.checkpoint = Vector2.ZERO
	W.carry_time = 300.0   # como al venir de otra zona (las zonas secundarias pueden tener reloj 0)
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	world.set("allow_reload", false)
	add_child(world)
	f = 0
func _physics_process(_d: float) -> void:
	if world == null:
		return
	f += 1
	if OS.get_environment("TRACE") != "" and f % 6 == 0:
		var mm = world.get("mario")
		if mm: print("T ", f, " ", mm.global_position, " st ", mm.state, " enem ", get_tree().get_nodes_in_group("enemies").map(func(e): return e.global_position))
	if f == 150:
		var m = world.get("mario")
		var res := "sin Mario"
		if m:
			var stuck: bool = m.test_move(m.global_transform, Vector2(0, -1)) and m.test_move(m.global_transform, Vector2(1, 0)) and m.test_move(m.global_transform, Vector2(-1, 0))
			res = "estado %d suelo %s atrapado %s pos %s" % [m.state, m.is_on_floor(), stuck, m.global_position]
		print("E %s_%d entrada %d (tipo %d, %d,%d): %s" % [cur[0], cur[1], cur[2], cur[5], cur[3], cur[4], res])
		_next()
