extends Node
## Mario del mapa en la casilla NODE, mirando a ROT grados, con y sin Mario -> /tmp/mm_on.png, /tmp/mm_off.png
var m: Node2D
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	m = load("res://scripts/port/menu/world_map.gd").new()
	m.set("node", int(OS.get_environment("NODE")))
	if OS.get_environment("WHO") != "": m.set("who", OS.get_environment("WHO"))
	add_child(m)
func _physics_process(_d: float) -> void:
	f += 1
	if f == 5:
		(m.get("_body") as Node3D).rotation.y = deg_to_rad(float(OS.get_environment("ROT")))
	if f == 30:
		(m.get("_sv") as SubViewport).get_texture().get_image().save_png("/tmp/mm_on.png")
		(m.get("_mario") as Node3D).visible = false
	if f == 34:
		(m.get("_sv") as SubViewport).get_texture().get_image().save_png("/tmp/mm_off.png")
		get_tree().quit()
