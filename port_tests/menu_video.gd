extends Node
## Video del menú (xvfb, FIXTURE, WII_DIR, OUT=carpeta): guarda JPG a 30 fps para ffmpeg
var f := 0
var menu: Control
const STEPS := [
	[90, KEY_SPACE], [150, KEY_DOWN], [200, KEY_DOWN], [250, KEY_DOWN], [320, KEY_SPACE],
	[400, KEY_E], [460, KEY_E], [520, KEY_DOWN], [570, KEY_RIGHT], [640, KEY_ESCAPE],
	[680, KEY_UP], [710, KEY_UP], [740, KEY_UP], [790, KEY_SPACE],
	[870, KEY_RIGHT], [920, KEY_LEFT], [980, KEY_SPACE],
	[1060, KEY_DOWN], [1110, KEY_DOWN], [1160, KEY_UP], [1210, KEY_UP], [1270, KEY_RIGHT], [1330, KEY_LEFT],
	[1390, KEY_ESCAPE], [1430, KEY_ESCAPE], [1480, KEY_DOWN], [1530, KEY_SPACE],
	[1620, KEY_SPACE], [1720, KEY_ESCAPE], [1760, KEY_ESCAPE], [1800, KEY_UP], [1850, KEY_SPACE],
	[1920, KEY_SPACE], [1990, KEY_SPACE],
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
	if f % 100 == 0:
		print("f ", f)
	if f % 2 == 0:
		_grab.call_deferred(f / 2)
	for s in STEPS:
		if s[0] == f:
			if true:
				var ev := InputEventKey.new()
				ev.physical_keycode = s[1]
				ev.keycode = s[1]
				ev.pressed = true
				Input.parse_input_event(ev)
				var up := ev.duplicate()
				up.pressed = false
				Input.parse_input_event(up)
	if f > 2400:
		get_tree().quit()


func _grab(n: int) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img.get_size() != Vector2i(1280, 720):
		img.resize(1280, 720, Image.INTERPOLATE_NEAREST)
	img.save_jpg("%s/%05d.jpg" % [OS.get_environment("OUT"), n], 0.92)
