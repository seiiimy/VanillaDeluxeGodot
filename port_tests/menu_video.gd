extends Node
## Video del menú (xvfb, --fixed-fps 60; FIXTURE, WII_DIR, OUT=carpeta, MENU_TEST=1): pulsa teclas a
## tiempos fijos y guarda un JPG cada 2 fotogramas (30 por segundo) para montarlo con ffmpeg.
var menu: Control
var f := 0
var start := -1
var n := 0
# [fotograma desde que el menú está listo, tecla o "pad"]
const STEPS := [
	[200, KEY_SPACE], [300, KEY_DOWN], [360, KEY_DOWN], [420, KEY_DOWN], [500, KEY_UP], [560, KEY_UP], [620, KEY_UP],
	[700, KEY_SPACE], [790, KEY_RIGHT], [850, KEY_LEFT], [920, KEY_SPACE],
	[1020, KEY_DOWN], [1080, KEY_DOWN], [1140, KEY_UP], [1200, KEY_UP], [1270, KEY_RIGHT], [1380, KEY_LEFT],
	[1470, KEY_ESCAPE], [1530, KEY_ESCAPE], [1590, KEY_DOWN], [1650, KEY_SPACE],
	[1750, KEY_SPACE], [1850, "pad"], [2100, KEY_ESCAPE],
	[2260, KEY_DOWN], [2300, KEY_DOWN], [2360, KEY_SPACE],
	[2460, KEY_DOWN], [2510, KEY_DOWN], [2570, KEY_E], [2640, KEY_E], [2710, KEY_DOWN], [2740, KEY_SPACE], [2800, KEY_E], [2840, KEY_E],
	[2930, KEY_ESCAPE], [2990, KEY_UP], [3040, KEY_UP], [3090, KEY_UP], [3150, KEY_ESCAPE],
]
const END := 3330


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
	if start >= END:
		get_tree().quit()


func _grab(k: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%05d.jpg" % [OS.get_environment("OUT"), k], 0.92)
