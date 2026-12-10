extends Node
## Prueba de caminos nuevos: NODE, NORMAL=A01,A02, SECRET=A02, SEEN=0,1. Capturas cada 10 f en /tmp/rvp/.
var m: Node2D
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	m = load("res://scripts/port/menu/world_map.gd").new()
	m.set("node", int(OS.get_environment("NODE")))
	var c := {}
	var nor := []
	for l in OS.get_environment("NORMAL").split(",", false):
		c[l] = [false, false, false]
		nor.append(l)
	var sec := []
	for l in OS.get_environment("SECRET").split(",", false):
		c[l] = [false, false, false]
		sec.append(l)
	var seen := []
	for p in OS.get_environment("SEEN").split(",", false):
		seen.append(int(p))
	m.set("cleared", c)
	m.set("normal", nor)
	m.set("secrets", sec)
	m.set("seen_paths", seen)
	m.set("star_coins", int(OS.get_environment("STARS")))
	if OS.get_environment("ACTORS") != "":
		var ac := []
		for a in OS.get_environment("ACTORS").split(","):
			ac.append(int(a))
		m.set("actors", ac)
	m.set("move_actors", OS.get_environment("MOVE") == "1")
	m.set("game_done", OS.get_environment("GAMEDONE") == "1")
	m.set("wide", OS.get_environment("WIDE") == "1")
	m.set("ask_save", OS.get_environment("ASK") == "1")
	m.connect("paths_seen", func(l): print("VISTOS f ", f, " ", l))
	add_child(m)
	DirAccess.make_dir_recursive_absolute("/tmp/rvp")
func _physics_process(_d: float) -> void:
	f += 1
	for k in OS.get_environment("KEYS").split(",", false):   # "30:ui_up,80:ui_left"
		var kv := k.split(":")
		if f == int(kv[0]) or f == int(kv[0]) + 4:
			var e := InputEventAction.new(); e.action = kv[1]; e.pressed = f == int(kv[0])
			Input.parse_input_event(e)
	if f == int(OS.get_environment("FRAMES")) - 1:
		print("fin: casilla ", m.get("node"), " vistos ", m.get("seen_paths"), " monedas ", m.get("star_coins"))
	var ev := int(OS.get_environment("EVERY")) if OS.get_environment("EVERY") != "" else 10
	var f0 := int(OS.get_environment("FROM"))
	if f >= f0 and f % ev == 0:
		get_viewport().get_texture().get_image().save_png("/tmp/rvp/%03d.png" % ((f - f0) / ev))
	if f >= int(OS.get_environment("FRAMES")):
		get_tree().quit()
