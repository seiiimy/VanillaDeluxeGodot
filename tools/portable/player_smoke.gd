extends SceneTree

func _initialize() -> void:
	test.call_deferred()

func test() -> void:
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	var rom := OS.get_cmdline_user_args()[0]
	assert(scene._valid(FileAccess.get_file_as_bytes(rom)))
	assert(not scene._valid(PackedByteArray([0])))
	scene.active_file=rom
	scene.mobile=true
	scene._refresh()
	scene._start(1)
	assert(scene.running)
	scene._layout()
	scene._pointer(1,scene.pad+Vector2(scene.radius,0),true,true)
	scene._pointer(2,scene.controls[1024][0],true,true)
	scene._pointer(3,scene.controls[1][0],true,true)
	assert(scene._bits()==1041)
	scene._pointer(1,Vector2.ZERO,false,false)
	scene._pointer(2,Vector2.ZERO,false,false)
	scene._pointer(3,Vector2.ZERO,false,false)
	assert(scene._bits()==0)
	scene._pointer(5,scene.views[1].get_center(),true,true)
	assert(scene.touch.distance_to(Vector2i(128,96))<=2)
	scene._pointer(5,Vector2.ZERO,false,false)
	scene._pause(true)
	scene._process(0.3)
	assert(scene.tick==0)
	scene._pause(false)
	for i in 800:
		if (i>=130 and i<=140) or (i>=200 and i<=211) or (i>=365 and i<=385) or (i>=700 and i<=727):
			scene.tap|=1
		if i>=300: scene.tap|=16
		scene._process(scene.FRAME)
		if i%120==0: await process_frame
	assert(scene.texture.get_width()==256 and scene.texture.get_height()==384)
	var info: Dictionary = JSON.parse_string(scene.game.state())
	assert(info.kind==3 and info.players[0].x==1212400)
	assert(FileAccess.get_file_as_bytes(scene.SAVE)==scene.game.save_data())
	scene._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	assert(scene.paused)
	scene._stop()
	assert(not scene.running and scene.menu.visible)
	scene._start(0)
	assert(scene.running)
	for i in 120: scene._process(scene.FRAME)
	assert(scene.state.kind==9)
	scene._stop()
	if FileAccess.file_exists("user://w1.sav"):
		var console: RefCounted = ClassDB.instantiate(&"VDConsole")
		var data := FileAccess.get_file_as_bytes(rom)
		for world in range(1,9):
			var save := FileAccess.get_file_as_bytes("user://w%d.sav" % world)
			if not console.boot(data,save) or not console.start(0,0,0):
				printerr("BOOT FAILED ",world,console.last_error())
				return
			var visited := false
			for i in 1040:
				var bits := 1 if i%90<7 else 0
				if world==3:
					if i>=518 and i<525: bits|=16
					if i>=572 and i<577: bits|=64
					if i>=633 and i<639: bits|=1
				elif world==6:
					if i>=514 and i<522: bits|=16
					if i>=551 and i<559: bits|=64
					if i>=596 and i<602: bits|=1
				elif i>=521 and i<530: bits|=16
				if not console.step(bits,-1,-1):
					printerr("STEP FAILED ",world,console.last_error())
					return
				if i%60==59:
					var current: Dictionary=JSON.parse_string(console.state())
					if current.kind==3 and current.world==world-1 and current.players.size():
						print("PLAYING WORLD ",world," at ",i+1," time ",current.time)
						visited=true
						break
					await process_frame
			if not visited:
				printerr("MISSED WORLD ",world," ",console.state())
				return
			console.stop()
	print("PLAYER PASS")
	quit()
