extends Node
## Bowser (A08_3) frente a la medición de melonDS: Mario quieto e inmune en MX; imprime los cambios
## de acción, posición y llamaradas.
var world
var f := 0
var last := ""
func _ready():
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.level = "A08"
	W.area = 3
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _physics_process(_d):
	f += 1
	var m = world.get("mario")
	if m == null:
		return
	m.invulnerable = 999.0
	if f > 5 and f < 400:
		m.global_position.x = float(OS.get_environment("MX"))
	for c in world.get_children():
		if c is PortBowser:
			var s := "%d %d %s" % [c.get("_state"), c.get("_act"), c.view.anim_name if c.view else ""]
			if s != last:
				print("f ", f, " bowser ", s, " x ", snappedf(c.position.x, 0.01), " y ", snappedf(c.position.y, 0.1))
				last = s
		elif c is PortBowser.Fire and c.get("_t") == 1:
			print("f ", f, " fuego ", c.position)
	if f >= int(OS.get_environment("FRAMES")):
		get_tree().quit()
