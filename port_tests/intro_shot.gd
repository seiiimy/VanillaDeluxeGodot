extends Node
## Capturas de la intro en los fotogramas de AT (separados por comas) → /tmp/intro/p_<f>.png
var it: Node2D
var at := []
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	for s in OS.get_environment("AT").split(","):
		at.append(int(s))
	it = load("res://scripts/port/menu/intro.gd").new()
	if OS.get_environment("RS") != "": it.set("render_scale", int(OS.get_environment("RS")))
	add_child(it)
func _physics_process(_d: float) -> void:
	if it == null: return
	if it.get("f") in at:
		var img: Image = it._sv.get_texture().get_image()
		img.save_png("/tmp/intro/p_%d.png" % it.f)
	if it.f > at.max():
		get_tree().quit()
