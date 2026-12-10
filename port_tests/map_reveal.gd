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
	m.connect("paths_seen", func(l): print("VISTOS f ", f, " ", l))
	add_child(m)
	DirAccess.make_dir_recursive_absolute("/tmp/rvp")
func _physics_process(_d: float) -> void:
	f += 1
	if f % 10 == 0:
		(m.get("_sv") as SubViewport).get_texture().get_image().save_png("/tmp/rvp/%03d.png" % (f / 10))
	if f >= int(OS.get_environment("FRAMES")):
		get_tree().quit()
