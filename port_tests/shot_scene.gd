extends Node
## Captura una escena: SCENE=res://… FRAMES=n OUT=/ruta.png [LEVEL=A02_1] [DEV=1]
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	if OS.get_environment("LEVEL") != "":
		var lv := OS.get_environment("LEVEL").split("_")
		W.level = lv[0]
		W.area = int(lv[1])
	W.allow_reload = OS.get_environment("MARIO") == ""
	PortDevOverlay.enabled = OS.get_environment("DEV") != ""
	var sc: Node = load(OS.get_environment("SCENE")).instantiate()
	add_child(sc)
	if OS.get_environment("MARIO") != "":
		# MARIO=x,y: coloca a Mario (píxeles del nivel) y lo mantiene ahí, para ver actores.
		var xy := OS.get_environment("MARIO").split(",")
		var p := Vector2(float(xy[0]), float(xy[1]))
		var held := 0
		for i in int(OS.get_environment("FRAMES")):
			var hold_n := int(OS.get_environment("MARIO_HOLD")) if OS.get_environment("MARIO_HOLD") != "" else 1 << 30
			if OS.get_environment("JUMP_AT") != "":
				if i == int(OS.get_environment("JUMP_AT")):
					Input.action_press("jump")
				elif i == int(OS.get_environment("JUMP_AT")) + (int(OS.get_environment("JUMP_LEN")) if OS.get_environment("JUMP_LEN") != "" else 2):
					Input.action_release("jump")
			if OS.get_environment("TP") != "" and sc.get("mario"):  # TP=fotograma:x,y
				var tp := OS.get_environment("TP").split(":")
				if i == int(tp[0]):
					var q := tp[1].split(",")
					sc.mario.position = Vector2(float(q[0]), float(q[1]))
					sc.mario.velocity = Vector2.ZERO
			if OS.get_environment("RUN_AT") != "":  # lista: RUN_AT=40,60,...
				for ra in OS.get_environment("RUN_AT").split(","):
					if i == int(ra):
						Input.action_press("run")
					elif i == int(ra) + 2:
						Input.action_release("run")
			if OS.get_environment("RIGHT") != "":  # RIGHT=desde-hasta
				var rr := OS.get_environment("RIGHT").split("-")
				if i == int(rr[0]):
					Input.action_press("move_right")
				elif i == int(rr[1]):
					Input.action_release("move_right")
			if OS.get_environment("RESERVE") != "" and sc and "reserve" in sc: sc.reserve = OS.get_environment("RESERVE")
			if held == 0 and sc.get("mario") and OS.get_environment("POWER") != "":
				sc.mario.size = PortMario.Size.BIG
				sc.mario._apply_hitbox()
				sc.mario.fire = OS.get_environment("POWER") == "fire"
				sc.mario.ice = OS.get_environment("POWER") == "ice"
				sc.mario.leaf = OS.get_environment("POWER") == "leaf"
			if OS.get_environment("FBLOG") != "":
				for fb in get_tree().get_nodes_in_group("fireballs"):
					print("FB ", i, " ", fb.global_position.x, " ", fb.global_position.y)
			if OS.get_environment("YLOG") != "" and sc.get("mario"):
				print("Y ", i, " ", sc.mario.global_position.y, " ", sc.mario.global_position.x, " ", sc.mario.input_enabled, " ", sc.mario.is_on_floor(), " ", sc.mario.state)
			if sc.get("mario") and held >= hold_n:
				pass
			elif sc.get("mario"):
				held += 1
				p.x += float(OS.get_environment("MARIO_DX")) if OS.get_environment("MARIO_DX") != "" else 0.0
				sc.mario.position = p
				sc.mario.velocity = Vector2.ZERO
				var cam := get_viewport().get_camera_2d()
				if held < 4 and cam and cam.has_method("snap_to_target"):
					cam.snap_to_target()
			await get_tree().physics_frame
			if i % 20 == 0 and OS.get_environment("ACTORS") != "" and sc.get("mario"):
				print(i, " mario ", sc.mario.position, " st ", sc.mario.state, " cam ", get_viewport().get_camera_2d().global_position)
	for i in (2 if OS.get_environment("MARIO") != "" else int(OS.get_environment("FRAMES"))):
		await get_tree().process_frame
	if OS.get_environment("NOHUD") != "" and sc.get("hud"):
		sc.hud.visible = false
		await get_tree().process_frame
		await get_tree().process_frame
	if OS.get_environment("ACTORS") != "":
		for c in sc.get_children():
			if c is PortWalker:
				print(c.get_class(), " ", c.get_script().get_global_name(), " ", c.position, " act=", c.active, " vis=", c.visible)
		print("mario ", sc.mario.position, " st ", sc.mario.state, " cam ", get_viewport().get_camera_2d().global_position)
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
	get_tree().quit()
