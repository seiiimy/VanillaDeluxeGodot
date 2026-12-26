extends SceneTree
## Run from outside the staged project so this script and ROM never ship.
func _initialize() -> void:
	run.call_deferred()


func finger(i: int, point: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = point * root.get_visible_rect().size / Vector2(384, 216)
	e.pressed = down
	root.get_node("TrialPad")._input(e)


func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var store := root.get_node("RomStore")
	var game := root.get_node("PortGame")
	game.test = true
	game.saves = [{}, {}, {}]
	change_scene_to_file("res://scenes/port/rom_loader.tscn")
	await scene_changed
	store.load_rom_path(OS.get_cmdline_user_args()[0])
	if not store.is_ready():
		quit(1)
		return
	current_scene.start()
	await scene_changed
	for frame in 50:
		await physics_frame
	var actor = current_scene.mario
	if actor == null:
		quit(2)
		return
	var before: Vector2 = actor.position
	finger(1, Vector2(89, 155), true)
	finger(2, Vector2(300, 174), true)
	for frame in 16:
		await physics_frame
	finger(3, Vector2(346, 156), true)
	for frame in 12:
		await physics_frame
	var after: Vector2 = actor.position
	var chord := Input.is_action_pressed("move_right") and Input.is_action_pressed("run") and Input.is_action_pressed("jump")
	finger(3, Vector2.ZERO, false)
	root.get_node("TrialPad").clear()
	await physics_frame
	print("TRIAL motion ", before, " -> ", after, " chord ", chord)
	if not chord or after.x <= before.x or after.y >= before.y or Input.is_action_pressed("move_right") or Input.is_action_pressed("run"):
		quit(3)
		return
	finger(4, Vector2(350, 42), true)
	await process_frame
	await process_frame
	finger(4, Vector2.ZERO, false)
	if not paused:
		quit(4)
		return
	await process_frame
	finger(4, Vector2(350, 42), true)
	await process_frame
	await process_frame
	finger(4, Vector2.ZERO, false)
	if paused:
		quit(5)
		return
	unload_current_scene()
	await create_timer(0.5).timeout
	print("TRIAL PASS")
	quit()
