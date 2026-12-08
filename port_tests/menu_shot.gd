extends Node
## Capturas del menú principal (xvfb): FIXTURE=rom WII_DIR=... OUT=carpeta
## Recorre pantallas con pulsaciones simuladas y guarda PNG.
var f := 0
var menu: Control
const STEPS := [
	[20, "shot", "titulo"], [24, "key", KEY_SPACE], [40, "shot", "menu_0"], [42, "key", KEY_DOWN], [60, "shot", "menu_1"],
	[62, "key", KEY_DOWN], [80, "shot", "menu_2"], [82, "key", KEY_DOWN], [110, "shot", "menu_3"],
	[112, "key", KEY_SPACE], [130, "shot", "opciones"], [132, "key", KEY_E], [150, "shot", "opciones_audio"],
	[152, "key", KEY_ESCAPE], [160, "key", KEY_UP], [162, "key", KEY_UP], [164, "key", KEY_UP], [170, "key", KEY_SPACE],
	[200, "shot", "archivos"], [202, "key", KEY_SPACE], [240, "shot", "personaje"], [242, "key", KEY_DOWN], [270, "shot", "personaje_skin"],
	[272, "key", KEY_ESCAPE], [276, "key", KEY_ESCAPE], [280, "key", KEY_DOWN], [282, "key", KEY_SPACE], [310, "shot", "mvl"],
	[312, "key", KEY_SPACE], [330, "shot", "mvl_listos"],
	[332, "key", KEY_ESCAPE], [336, "key", KEY_ESCAPE], [340, "key", KEY_UP], [344, "key", KEY_SPACE], [360, "key", KEY_SPACE],
	[380, "key", KEY_SPACE], [520, "shot", "juego"],
]
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	menu = load("res://scenes/port/main_menu.tscn").instantiate()
	_put.call_deferred()


func _put() -> void:
	# el menú es la escena actual (cambia a la del juego); esta prueba sigue viva aparte
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
func _process(_d: float) -> void:
	f += 1
	for s in STEPS:
		if s[0] == f:
			if s[1] == "shot":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("OUT"), s[2]])
			else:
				var ev := InputEventKey.new()
				ev.physical_keycode = s[2]
				ev.keycode = s[2]
				ev.pressed = true
				Input.parse_input_event(ev)
				var up := ev.duplicate()
				up.pressed = false
				Input.parse_input_event(up)
	if f > 540:
		get_tree().quit()
