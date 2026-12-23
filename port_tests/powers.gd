extends Node
## Prueba de los poderes de MvL: POWER=propeller|hammer|mini. Imprime y, abajo, las trayectorias.
var world: Node
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	process_physics_priority = 1000
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
	if OS.get_environment("DEMO") != "":
		get_tree().root.size = Vector2i(1152, 648)
func _act(a: String, p: bool) -> void:
	var e := InputEventAction.new(); e.action = a; e.pressed = p
	Input.parse_input_event(e); Input.flush_buffered_events()
	if not p: Input.action_release(a)
func _physics_process(_d: float) -> void:
	if world == null or world.get("mario") == null: return
	f += 1
	var m: PortMario = world.mario
	var pw := OS.get_environment("POWER")
	if OS.get_environment("DEMO") != "":
		_demo(m); return
	if f == 5: m.get_power(pw)
	if f == 120: _act("jump", true)
	if f == 140: _act("run", true)
	if f == 141: _act("run", false)
	if pw == "hammer" and f in [150, 160, 170]: _act("run", true)
	if pw == "hammer" and f in [151, 161, 171]: _act("run", false)
	if f >= 120 and f % 10 == 0:
		print("F ", f, " y=", snappedf(m.global_position.y, 0.01), " vy=", snappedf(m.velocity.y, 0.01), " pow=", m.power(), " prop=", snappedf(m.prop_timer, 0.01), " hammers=", get_tree().get_nodes_in_group("hammers").size(), " st=", m.state)
	if f == 260: get_tree().quit()

## Demo: Hélice → Martillo → Mini → Hielo, con la reserva mostrando cada uno.
func _demo(m: PortMario) -> void:
	var seg := f % 240
	var idx := f / 240
	var order := ["propeller", "hammer", "mini", "ice"]
	if idx >= order.size():
		get_tree().quit(); return
	if seg == 2:
		m.get_power(order[idx]); world.reserve = order[idx]
	if idx == 0:
		if seg == 90: _act("move_right", true)
		if seg == 100: _act("run", true)       # lanzar la hélice desde el suelo
		if seg == 101: _act("run", false)
		if seg == 150: _act("run", true)       # mantener: giro (PropellerSpin) al caer
		if seg == 175: _act("run", false)
		if seg == 180: _act("move_down", true) # taladro
		if seg == 230: _act("move_down", false); _act("move_right", false)
	elif idx == 1:
		if seg == 60: _act("move_right", true)
		for t in [80, 90, 150, 160]:
			if seg == t: _act("run", true)
			if seg == t + 1: _act("run", false)
		if seg == 110: _act("jump", true)
		if seg == 125: _act("jump", false)
		if seg == 180: _act("move_right", false)
		if seg == 190: _act("move_down", true)  # agachado: se mete en el caparazón
		if seg == 235: _act("move_down", false)
	elif idx == 2:
		if seg == 60: _act("move_right", true)
		if seg == 90: _act("jump", true)
		if seg == 140: _act("jump", false)
		if seg == 150: _act("jump", true)
		if seg == 200: _act("jump", false)
		if seg == 230: _act("move_right", false)
	else:
		if seg == 40: _act("move_right", true)
		for t in [60, 70, 140, 150]:
			if seg == t: _act("run", true)
			if seg == t + 1: _act("run", false)
		if seg == 100: _act("jump", true)
		if seg == 115: _act("jump", false)
		if seg == 200: _act("move_right", false)
