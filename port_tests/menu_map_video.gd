extends Node
## Video menú → Select a Game → archivo → Choose a Player (alterna Mario/Luigi) → mapa hasta el castillo.
## (xvfb, --fixed-fps 60; FIXTURE, WII_DIR, OUT=carpeta, MENU_TEST=1, MENU_SAVE=json de la partida 1)
## tiempos fijos y guarda un JPG cada 2 fotogramas (30 por segundo) para montarlo con ffmpeg.
var menu: Control
var f := 0
var start := -1
var n := 0
# [fotograma desde que el menú está listo, tecla o "pad"]
const STEPS := [[150, KEY_SPACE], [260, KEY_SPACE], [380, KEY_SPACE], [470, KEY_RIGHT], [540, KEY_LEFT], [610, KEY_RIGHT], [680, KEY_LEFT], [760, KEY_SPACE]]
const END := 4000
var _idle := 0
var _done := 0


func _drive_map() -> void:
	var wm = _find(get_tree().root)
	if wm == null:
		return
	var walking: bool = not (wm.get("_walk") as Array).is_empty()
	var nd: int = wm.get("node")
	_idle = 0 if walking else _idle + 1
	if nd != 7 and _idle == 45:
		var e := InputEventAction.new(); e.action = "ui_down" if nd == 15 else "ui_right"; e.pressed = true
		wm._unhandled_input(e)
	if nd == 7 and _idle == 150:
		_done = 1


func _find(n: Node) -> Node:
	if n.get_script() and String(n.get_script().resource_path).ends_with("world_map.gd"):
		return n
	for c in n.get_children():
		var r := _find(c)
		if r:
			return r
	return null


func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	menu = load("res://scenes/port/main_menu.tscn").instantiate()
	get_tree().root.add_child.call_deferred(menu)
	(func(): get_tree().current_scene = menu).call_deferred()


func _process(_d: float) -> void:
	if start < 0:
		if is_instance_valid(menu) and menu.is_inside_tree() and not menu._busy:
			start = 0
		return
	start += 1
	for s in STEPS:
		if s[0] == start:
			if s[1] is String:
				var ev := InputEventJoypadButton.new()
				ev.device = 1
				ev.button_index = JOY_BUTTON_A
				ev.pressed = true
				Input.parse_input_event(ev)
			else:
				var ev := InputEventKey.new()
				ev.physical_keycode = s[1]
				ev.pressed = true
				Input.parse_input_event(ev)
				var up := ev.duplicate()
				up.pressed = false
				Input.parse_input_event(up)
	if start % 2 == 0:
		_grab.call_deferred(n)
		n += 1
	if start > 800:
		_drive_map()
	if start >= END or _done:
		get_tree().quit()


func _grab(k: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%05d.jpg" % [OS.get_environment("OUT"), k], 0.92)
