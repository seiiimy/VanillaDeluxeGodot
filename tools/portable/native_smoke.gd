extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, why: String) -> bool:
	if not ok:
		printerr("FAIL ",why)
		quit(1)
	return ok


func run() -> void:
	if not check(ClassDB.class_exists(&"VDConsole"), "extension missing"): return
	var args := OS.get_cmdline_user_args()
	var game: RefCounted = ClassDB.instantiate(&"VDConsole")
	var rom := FileAccess.get_file_as_bytes(args[0])
	if not check(game.boot(rom,PackedByteArray()), game.last_error()): return
	if not check(game.start(0,0,1), "new file"): return
	var count := 0
	var peak := 0.0
	var begin := Time.get_ticks_usec()
	for turn in 800:
		var pad := 0
		if (turn>=130 and turn<=140) or (turn>=200 and turn<=211) or (turn>=365 and turn<=385) or (turn>=700 and turn<=727):
			pad |= 1
		if turn>=300: pad |= 16
		if not game.step(pad,-1,-1):
			check(false,game.last_error())
			return
		var samples: PackedVector2Array = game.sound()
		count += samples.size()
		for v in samples:
			peak = maxf(peak,v.length())
		var pixels: PackedByteArray = game.image()
		if turn==799:
			var h := HashingContext.new()
			h.start(HashingContext.HASH_SHA256)
			h.update(pixels)
			print("VIDEO ",h.finish().hex_encode())
			print("STATE ", game.state())
	print("NATIVE frames 800 audio ",count," peak ",peak," ms/frame ",(Time.get_ticks_usec()-begin)/800000.0)
	var state: Dictionary = JSON.parse_string(game.state())
	if not check(state.kind==3 and state.players.size()==1 and state.players[0].x==1212400 and state.time==1624416,"level progress"): return
	if not check(count==437503 and peak>0.01,"sound output"): return
	var save: PackedByteArray = game.save_data()
	if not check(save.size()==8192 and save.count(255)<8192,"save"): return
	game.stop()
	if not check(game.boot(rom,save) and game.save_data()==save,"save reload"): return
	if not check(game.start(0,17,0),"Luigi and extra powers"): return
	for i in 120:
		if not check(game.step(0,-1,-1),"restart"): return
	state = JSON.parse_string(game.state())
	if not check(state.kind==9 and state.character==1,"map after restart"): return
	if not check(game.start(0,0,2),"minigames"): return
	for i in 180:
		if not game.step(0,-1,-1):
			check(false,game.last_error())
			return
	print("MINIGAMES ",game.state())
	game.stop()
	print("NATIVE PASS")
	quit()
