extends Node
# Recorre el nivel con la cámara y vigila si algún enemigo atraviesa el suelo.
var world: Node
var f := 0
var bad := {}
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _physics_process(_d: float) -> void:
	if world == null or world.get("mario") == null:
		return
	var m: PortMario = world.mario
	f += 1
	m.global_position = Vector2(100 + f * 2.0, 300)
	m.velocity = Vector2.ZERO
	m.invulnerable = 99.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.mode != PortWalker.Mode.DEAD and e.active and e.global_position.y > 485 and not bad.has(e):
			bad[e] = true
			print("ENEMIGO CAE frame ", f, " ", e.species, " pos ", e.global_position.round(), " vel ", e.velocity.round(), " on_floor ", e.is_on_floor())
	if f > 2000:
		print("FIN, caídas: ", bad.size())
		get_tree().quit()
