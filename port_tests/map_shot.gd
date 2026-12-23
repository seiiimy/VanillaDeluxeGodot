extends Node
## Prueba del mapa: anda a la derecha desde la salida; con CLEARED=A01 debe llegar al 1-2.
var m: Node2D
var f := 0
var got := ""
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	m = load("res://scripts/port/menu/world_map.gd").new()
	m.set("node", int(OS.get_environment("NODE")) if OS.get_environment("NODE") != "" else 0)
	var c := {}
	for l in OS.get_environment("CLEARED").split(",", false):
		c[l] = [false, false, false]
	m.set("cleared", c)
	add_child(m)
	m.connect("play_level", func(code): got = code)
func _key(a: String) -> void:
	var e := InputEventAction.new(); e.action = a; e.pressed = true
	Input.parse_input_event(e)
	var u := InputEventAction.new(); u.action = a; u.pressed = false
	Input.parse_input_event(u)
func _physics_process(_d: float) -> void:
	f += 1
	if f == 20 or f == 120 or f == 220: _key("ui_right")
	if f == 70: (m.get("_sv") as SubViewport).get_texture().get_image().save_png("/tmp/map_port.png")
	if f == 320:
		_key("ui_accept")
	if f == 330:
		print("MAPA casilla=", m.get("node"), " nivel=", got)
		get_tree().quit()
