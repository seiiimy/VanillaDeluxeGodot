extends Node
## Ítem estrella: sale de un bloque, rebota y al tocarla activa m.star(). Capturas en /tmp/fork_a2.
var sc: Node
var m: PortMario
var f := 0
var out := "/tmp/fork_a2"
var item: Node
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = "A01"
	W.area = 1
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
func _snap(tag: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, tag])
func _physics_process(_d: float) -> void:
	f += 1
	if f < 40:
		return
	if m == null:
		m = sc.mario
	var t := f - 40
	if t == 5:
		sc._spawn_item("star", m.global_position + Vector2(120, -40))
		for c in sc.get_children():
			if c is PortItem and c.kind == "star":
				item = c
				item.dir = -1
	if item and is_instance_valid(item) and t % 10 == 0:
		print("t", t, " star pos ", item.global_position.round(), " vel ", item.velocity.round(), " floor ", item.is_on_floor())
	if t == 60: _snap("a_star_out")
	if t == 75: _snap("b_star_bounce")
	if t == 90: _snap("c_star_bounce2")
	if t == 100:
		Input.action_press("move_right")
	if t % 10 == 0 and t >= 100:
		print("t", t, " mario star_t ", snappedf(m.star_t, 0.01), " item ", is_instance_valid(item))
	if t == 200:
		_snap("d_after_touch")
		Input.action_release("move_right")
	if t == 230: get_tree().quit()
