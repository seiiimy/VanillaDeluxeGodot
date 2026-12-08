extends Node
## Vídeo del mapa: Mario anda desde la salida al 1-1 y al 1-2 (CLEARED=A01). WIDE=1 vista ancha.
## Fotogramas a /tmp/mapv/%04d.png (×3, sin filtrar); luego ffmpeg.
var m: Node2D
var sv := SubViewport.new()
var f := 0
const K := 3
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var wide := OS.get_environment("WIDE") == "1"
	DirAccess.make_dir_recursive_absolute("/tmp/mapv")
	m = load("res://scripts/port/menu/world_map.gd").new()
	var c := {}
	for l in OS.get_environment("CLEARED").split(",", false):
		c[l] = [false, false, false]
	m.set("cleared", c)
	m.set("wide", wide)
	m.set("show_bottom", not wide)
	m.set("render_scale", K)
	m.scale = Vector2(K, K)
	m.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sv.size = (Vector2i(384, 216) if wide else Vector2i(256, 384)) * K
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	sv.add_child(m)
func _key(a: String) -> void:
	var e := InputEventAction.new(); e.action = a; e.pressed = true
	Input.parse_input_event(e)
	var u := InputEventAction.new(); u.action = a; u.pressed = false
	Input.parse_input_event(u)
func _physics_process(_d: float) -> void:
	f += 1
	if f == 60 or f == 200: _key("ui_right")
	if f > 2:
		sv.get_texture().get_image().save_png("/tmp/mapv/%04d.png" % f)
	if f == 360:
		get_tree().quit()
