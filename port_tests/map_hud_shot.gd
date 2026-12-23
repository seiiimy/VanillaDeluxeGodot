extends Node
## Captura del mapa con sus marcadores (arriba y abajo) -> /tmp/map_hud.png. WII=1 para el HUD del Wii.
var m: Node2D
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	load("res://scripts/port/world_1_1.gd").wii_hud = OS.get_environment("WII") == "1"
	if OS.get_environment("WHO") != "": PortMarioView.character = OS.get_environment("WHO")
	m = load("res://scripts/port/menu/world_map.gd").new()
	m.set("node", int(OS.get_environment("NODE")) if OS.get_environment("NODE") != "" else 0)
	m.set("who", PortMarioView.character)
	var cl := {}
	for l in OS.get_environment("CLEARED").split(",", false): cl[l] = [false, false, false]
	m.set("cleared", cl)
	m.set("show_bottom", OS.get_environment("WIDE") != "1")
	m.set("wide", OS.get_environment("WIDE") == "1")
	add_child(m)
	get_window().size = Vector2i(256, 384)
func _physics_process(_d: float) -> void:
	f += 1
	if f == 40:
		get_viewport().get_texture().get_image().save_png("/tmp/map_hud.png")
		get_tree().quit()
