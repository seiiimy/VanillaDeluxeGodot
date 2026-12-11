extends Node
## Capturas del menú (xvfb): FIXTURE=rom WII_DIR=... OUT=carpeta MENU_TEST=1 MENU_STILL=1
## Recorre las pantallas con pulsaciones simuladas y guarda la imagen de cada una con el nombre
## de su concepto (v17_*) para compararlas.
var menu: Control


func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	menu = load("res://scenes/port/main_menu.tscn").instantiate()
	_run.call_deferred()


func _key(k: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().create_timer(0.5).timeout


func _pad(device: int, button: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = button
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().create_timer(0.5).timeout


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("OUT"), name])
	print("SHOT ", name)


func _run() -> void:
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	while menu._busy:
		await _frames(1)
	var t := Time.get_ticks_msec()
	await _shot("v17_1_titulo")
	await _key(KEY_SPACE)
	print("base ms ", Time.get_ticks_msec() - t)
	await _shot("v17_2_menu_0")
	for k in 3:
		await _key(KEY_DOWN)
		await _shot("v17_2_menu_%d" % (k + 1))
	await _key(KEY_SPACE)
	await _shot("v17_6_opciones_video")
	await _key(KEY_E)
	await _shot("v17_7_opciones_audio")
	await _key(KEY_E)
	await _shot("v17_8_opciones_controles")
	await _key(KEY_E)
	await _key(KEY_DOWN)
	await _shot("v17_9_opciones_juego")
	await _key(KEY_E)
	await _key(KEY_DOWN)
	await _shot("v17_10_opciones_datos")
	await _key(KEY_ESCAPE)
	for k in 3:
		await _key(KEY_UP)
	await _key(KEY_SPACE)
	await _shot("v17_4_archivos")
	await _key(KEY_SPACE)
	await _shot("v17_5_personaje")
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _shot("v17_5_personaje_bloqueada")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _key(KEY_DOWN)
	await _key(KEY_SPACE)
	await _key(KEY_SPACE)
	await _shot("v17_3_mvl_esperando")
	await _pad(1, JOY_BUTTON_A)
	await _shot("v17_3_mvl_listos")
	menu.saves[0]["star_coins"] = 240
	menu.mvl_ready = [false, false]
	menu.sel = 0
	menu.state = menu.S.GAME
	menu._build()
	await _shot("v17_2_menu_max")
	print("total ms ", Time.get_ticks_msec() - t)
	get_tree().quit()
