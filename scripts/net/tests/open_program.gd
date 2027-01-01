extends Node
## Open games with whole programs on one PC: start it once for each player, with the same made-up address book
## (core/net/tests/book_server.cpp). Nothing leaves this PC.
##   VD_NAME=name of this copy  VD_OUT=its folder  VD_MEET=common folder  VD_BOOK=127.0.0.1:port  VD_ROM=path of the ROM  VD_SAVE=a .sav for file 1
##   VD_STEPS="file 0; join 2; company 1 40; play 20; shot a; leave"
## Steps: coderoom, closeroom, type room|closed|other (rooms with six letters: the answer the friend gets), version X (this copy says it is X), name X (what the others read) | options SECONDS (into the options and back), walks SECONDS (does the figure move?) | home SEAT and block SEAT (0 = first player) | own SECONDS (until he plays his own game) | file N [PLAYERS] (own game), deluxe N [PLAYERS] | join WHO [RIVALS] | quick | code (that of the file "code") | tell (writes it) | in SECONDS (until he plays along)
##   company N SECONDS | play SECONDS | leave | cut SECONDS | kill | menu SECONDS | page (who can join) | shot NAME | wait SECONDS | mark NAME | until NAME SECONDS
##   host SECONDS (until this PC keeps the game) | room N | enter | again (as at the start of the program) | closed SECONDS (until no game runs) | bad "30 5 0.02"

const Pad := preload("res://scripts/net/tests/net_program.gd").FakePad

var name_now := OS.get_environment("VD_NAME")
var out := OS.get_environment("VD_OUT")
var meet := OS.get_environment("VD_MEET")
var app: UiApp
var pad := Pad.new()
var failed := 0
var luck := RandomNumberGenerator.new()
var _toast := ""
var _mark := 0
var _bits := 0
var _seen := ""


func say(text: String) -> void: print("[%s %.1f] %s" % [name_now, Time.get_ticks_msec() / 1000.0, text])


func check(good: bool, what: String) -> bool:
	if not good: failed += 1
	say(("ok: " if good else "FAILED: ") + what)
	return good


func until(what: String, seconds: float, done: Callable) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() < end:
		if done.call(): return check(true, "%s after %.1f s" % [what, (Time.get_ticks_msec() - began) / 1000.0])
		await get_tree().process_frame
	return check(false, "%s. %s" % [what, visit()])


func visit() -> Dictionary: return app.open_play.seen


## The first time the game asks for a name: he goes on without one, and then the search has to begin
func no_name() -> void:
	if not app.top() is NameScreen: return
	print("[%s] the page for the name" % name_now)
	app.top().accept(app.top().item("back"))
	check(not app.top() is NameScreen, "without a name it goes on")


func _ready() -> void:
	luck.seed = hash(name_now)
	var offline := ConfigFile.new()
	offline.set_value("direct", "upnp", false)
	offline.set_value("direct", "stun", [])
	offline.set_value("discord", "app_id", "")
	offline.set_value("open", "space", "vd-test-program")
	offline.set_value("open", "book", OS.get_environment("VD_BOOK") if OS.get_environment("VD_BOOK") != "" else "127.0.0.1:9")
	NetConfig.use(offline)
	UiSettings.path = out + "/user/settings.json"
	OpenPlay.path = out + "/user/online.json"
	RomCheck.keep_path = OS.get_environment("VD_ROM")
	SaveVault.folder = out + "/user/saves"
	CoreProfile.folder = out + "/user/controls"
	CoreOptions.settings_file = out + "/user/core_options.cfg"
	DirAccess.make_dir_recursive_absolute(out + "/user/saves")
	if OS.get_environment("VD_SAVE") != "":
		DirAccess.make_dir_recursive_absolute(SaveVault.path("vanilla").get_base_dir())
		for mode in ["vanilla", "deluxe"]:
			DirAccess.make_dir_recursive_absolute(SaveVault.path(mode).get_base_dir())
			DirAccess.copy_absolute(OS.get_environment("VD_SAVE"), SaveVault.path(mode))
	CoreInput._shared = CoreInput.new()
	CoreInput._shared.start(pad, null)
	UiSettings.load_file()
	UiSettings.values.met = 1
	app = (load("res://scenes/ui/main.tscn") as PackedScene).instantiate()
	app.skip_start = true
	add_child(app)
	await get_tree().process_frame
	if OS.get_environment("VD_STYLE") != "": UiStyles.use(int(OS.get_environment("VD_STYLE")))
	if OS.get_environment("VD_STEPS").contains("again"): pass
	app.show_only(MainMenu.at_state(MainMenu.S.GAME))
	for s in OS.get_environment("VD_STEPS").split(";", false):
		var w := s.strip_edges().split(" ", false)
		say("- " + s.strip_edges())
		await _do(w)
	say("finished, %d failed" % failed)
	app.leave_game()
	get_tree().quit(1 if failed else 0)


func _process(_d: float) -> void:
	if app == null: return
	if app._toast != _toast and app._toast_t > 0.0:
		_toast = app._toast
		say("line: " + _toast)
	pad.bits = _bits


func _file(n: String) -> String: return meet + "/" + n


func _do(w: PackedStringArray) -> void:
	var n := float(w[1]) if w.size() > 1 and w[1].is_valid_float() else 0.0
	match w[0]:
		"file", "deluxe":
			app.start_file("deluxe" if w[0] == "deluxe" else "vanilla", int(n), int(w[2]) if w.size() > 2 else 0)
			await until("the own game runs", 30.0, func() -> bool: return app.view.game != null and app.view.st.scene in ["map", "level"])
		"join":
			app.open_play.choose(int(n))
			if w.size() > 2: app.open_play.let_rivals(w[2] == "1")
			await until("the game is open", 10.0, func() -> bool: return app.open_play.role() == "host")
		"quick":
			QuickScreen.stand_in = Callable()
			app.quick_play()
			no_name()
			if n > 0 and app.top() is QuickScreen: (app.top() as QuickScreen).until = n
		"rival":
			app.quick_play()
			no_name()
			await get_tree().create_timer(1.0).timeout
			if check(app.top() is QuickScreen, "he looks for a game"): app.top().accept(app.top().item("rival"))
		"code", "again":
			var c := ""
			if w[0] == "code":
				await until("there is a code", 60.0, func() -> bool: return FileAccess.file_exists(_file("code")))
				c = FileAccess.get_file_as_string(_file("code"))
				var m := MainMenu.at_state(MainMenu.S.ONLINE)
				app.show_only(m)
				m.online.with_code.call_deferred(c)
			else:
				app.open_play.ask_again()
				check(app.top() is AskScreen, "he is asked whether he wants to go back")
				await shot("again")
				if app.top() is AskScreen: app.top().accept(app.top().items[0])
		"tell":
			await until("the code can be found", 40.0, func() -> bool: return visit().get("code_known", false) and visit().get("code", "") != "")
			var f := FileAccess.open(_file("code.new"), FileAccess.WRITE)
			f.store_string(visit().code)
			f.close()
			DirAccess.rename_absolute(_file("code.new"), _file("code"))
		"in": await until("he plays along", n, func() -> bool: return app.open_play.is_guest() and visit().get("state", "") == "playing" and app.stack.is_empty())
		"host": await until("this PC keeps the game", n, func() -> bool: return app.open_play.role() == "host")
		"company": await until("%s others are here" % w[1], float(w[2]), func() -> bool: return app.open_play.others().size() == int(n))
		"closed": await until("no game runs", n, func() -> bool: return app.view.game == null)
		"play": await _play(n)
		"mode": check(app.mode_now == w[1] and app.view.game.player.core.get_lists().has("deluxe") == (w[1] == "deluxe"), "the mode is " + app.mode_now)
		"like": UiSettings.put("crew", int(n))                     # who he likes to be: 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad
		"who":                        # who SECONDS A B C D: who has which place, - = nobody, * = any
			var is_so := func() -> bool:
				var now := ["-", "-", "-", "-"]
				for q: Variant in app.view.st.keys.get("players", []):
					if q is Dictionary and not q.get("away", false): now[clampi(int(q.get("slot", 0)), 0, 3)] = str(PlayerLook.figure_of(int(q.get("character", 0)), int(q.get("look", 0))))
				_seen = " ".join(now)
				return app.view.st.scene == "level" and range(w.size() - 2).all(func(i: int) -> bool: return w[i + 2] in ["*", now[i]])
			await until("who is who", n, is_so)
			say("who: %s" % _seen)
		"crew": check(app.view.st.together == int(n), "%d players are in the game" % app.view.st.together)
		"menu":
			app.open_menu()
			await get_tree().create_timer(n).timeout
			app.resume()
		"options":                    # with the buttons, as a player does it: menu, options, something else chosen, back into the game
			app.open_menu()
			var p: UiScreen = app.top()
			p.accept(p.item("options"))
			await get_tree().create_timer(n).timeout
			for i in 12:
				if app.stack.is_empty(): break
				app.top().nav(&"back", false)
				await get_tree().create_timer(0.2).timeout
			check(app.stack.is_empty(), "all menus are closed")
		"walks": await _walks(n)
		"page":
			app.open_menu()
			var p: UiScreen = app.top()
			if p.item("join"): p.accept(p.item("join"))
			check(app.top() is JoinScreen, "the page is open")
		"shut": app.resume()
		"home", "block": app.open_play.send_home(int(n), w[0] == "block")
		"own": await until("he plays his own game", n, func() -> bool: return app.view.game != null and app.online_with == null and app.view.st.scene in ["map", "level"])
		"leave":
			app.leave_game()
			await get_tree().create_timer(1.0).timeout
		"cut":
			app.open_play.link.command("visit cut 1")
			await get_tree().create_timer(n).timeout
			if app.open_play.link: app.open_play.link.command("visit cut 0")
		"bad": app.open_play.link.command("visit simulate " + " ".join(w.slice(1)))
		"kill": OS.kill(OS.get_process_id())
		"wait": await get_tree().create_timer(n).timeout
		"mark": FileAccess.open(_file(w[1]), FileAccess.WRITE).close()
		"until": await until("the sign " + w[1], float(w[2]), func() -> bool: return FileAccess.file_exists(_file(w[1])))
		"shot": await shot(w[1])
		"style": app.choose_style(int(n))
		"room", "enter": await _room(w[0] == "room", int(n), w.size() > 2, MenuOnline.GAMES.find(w[2]) if w.size() > 2 and w[2] in MenuOnline.GAMES else 1)      # own, versus or minigames
		"name": UiSettings.values.nick = w[1]
		"version": ProjectSettings.set_setting("application/config/version", w[1])
		"coderoom":                   # a room with six letters, not started. The letters lie in the file "rcode"
			var m := MainMenu.at_state(MainMenu.S.ONLINE)
			app.show_only(m)
			await get_tree().process_frame
			m.online.open()
			m.online._use(m.online.list.find_custom(func(q: NetProvider) -> bool: return q.id() == "code"))
			m.online.game = 1
			m.online._press(0)
			await until("the room can be found", 40.0, func() -> bool: return m.online.p.get("known") == true)
			var f := FileAccess.open(_file("rcode.new"), FileAccess.WRITE)
			f.store_string(m.online.p.code)
			f.close()
			DirAccess.rename_absolute(_file("rcode.new"), _file("rcode"))
		"closeroom":
			(app.top() as MainMenu).online.p.leave()
			await get_tree().create_timer(3.0).timeout
		"type":                       # types these letters: what does the game say?
			await until("there are letters", 60.0, func() -> bool: return FileAccess.file_exists(_file("rcode")))
			var m := MainMenu.at_state(MainMenu.S.ONLINE)
			app.show_only(m)
			m.online.with_code.call_deferred(FileAccess.get_file_as_string(_file("rcode")))
			var want := UiText.t("online.code." + w[1]) if w[1] != "room" else ""
			await until("the answer is " + w[1], 60.0, func() -> bool: return m.online.problem == want if want != "" else m.online.page == MenuOnline.Page.ROOM)
			say("said: " + m.online.problem)
		"goes": await until("the game goes on", 20.0, func() -> bool: return app.view.game != null and int(app.view.st.keys.get("frame", 0)) > _mark + 240)
		"here": _mark = int(app.view.st.keys.get("frame", 0))
		_: check(false, "unknown step " + w[0])


## A co-op room with a long invitation in a file for each friend, from the menu to the running game
func _room(host: bool, pcs: int, own_camera := false, game := 1) -> void:
	var m := MainMenu.at_state(MainMenu.S.ONLINE)
	app.show_only(m)
	await get_tree().process_frame
	var o := m.online
	if host:
		o.open()
		var i := o.list.find_custom(func(q: NetProvider) -> bool: return q.id() == "direct")
		o._use(i)
		o.game = game
		o.own_camera = own_camera and game == 1
		o._press(0)
		await until("the room is open", 20.0, func() -> bool: return o.page == MenuOnline.Page.ROOM and o.p.invitation() != "")
		for k in range(1, pcs):
			var f := FileAccess.open(_file("way.new"), FileAccess.WRITE)
			f.store_string(o.p.invitation(k))
			f.close()
			DirAccess.rename_absolute(_file("way.new"), _file("way%d" % k))
	else:
		o.open()
		await until("there is an invitation", 60.0, func() -> bool: return FileAccess.file_exists(_file("way" + name_now.right(1))))
		o.quick_text(FileAccess.get_file_as_string(_file("way" + name_now.right(1))))
	await until("all are in the room", 40.0, func() -> bool: return o.page == MenuOnline.Page.ROOM and (o.p.members.size() == pcs if host else true))
	if o.p.members.is_empty() or host and o.p.members.size() < pcs: say("room: %s %s" % [o.problem, o.p.link.status()])
	await get_tree().create_timer(0.5).timeout
	if host:
		await until("all are ready", 40.0, func() -> bool: return o.all_ready())
		o.press_room()
	else: o._toggle()
	await until("the game runs", 60.0, func() -> bool: return app.view.game != null and (own_camera or app.open_play.on() or not host and app.open_play.link and not app.open_play.link.status().get("game", {}).is_empty()) and (host or own_camera or not app.open_play.on() or visit().get("state", "") == "playing"))


## He holds one direction, then the other: the figure must move. On the map he goes into the course first.
func _walks(seconds: float) -> void:
	var end := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < end and (int(app.view.st.keys.get("kind", 0)) != 3 or app.view.st.scene != "level"):
		_bits = 1 if Time.get_ticks_msec() / 400 % 2 == 0 else 0
		await get_tree().process_frame
	_bits = 0
	await get_tree().create_timer(3.0).timeout
	var far := 0
	for way in [0x10, 0x20]:
		var from := _own_x()
		_bits = way | 0x800
		var until_then := Time.get_ticks_msec() + int(seconds * 500)
		while Time.get_ticks_msec() < until_then: 
			await get_tree().process_frame
			far = maxi(far, absi(_own_x() - from))
	_bits = 0
	check(far > 20, "he walks when a direction is held: %d dots" % far)
	check(not app.view.game.player._no_input, "keyboard, adapter and Xbox controller are read, too")      # they are read by the core, this test controller is not


func _own_x() -> int:
	var all: Array = app.view.st.keys.get("players", [])
	var me: Dictionary = all[app.view.st.character] if app.view.st.character < all.size() else {}
	return int(me.get("x", 0)) >> 12


## Walks and jumps, on the map into the course under him. The game must go on all the time.
func _play(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var last := -1
	var stood := Time.get_ticks_msec()
	var longest := 0
	var first := int(app.view.st.keys.get("frame", 0))
	var next := 0
	var places := {}
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		if app.view.game == null:
			check(false, "the game went on: %s" % (str(app.top().get("text")) if app.top() else ""))
			return
		var step := int(app.view.st.keys.get("frame", 0))
		places[app.view.st.scene] = true
		if step != last:
			longest = maxi(longest, Time.get_ticks_msec() - stood)
			stood = Time.get_ticks_msec()
			last = step
		if Time.get_ticks_msec() >= next:
			next = Time.get_ticks_msec() + luck.randi_range(80, 700)
			var kind := int(app.view.st.keys.get("kind", 0))
			_bits = (1 if luck.randf() < 0.5 else 0) | ([0x10, 0x10, 0x10, 0x20, 0][luck.randi_range(0, 4)]) | (0x800 if luck.randf() < 0.5 else 0) if kind == 3 else (1 if luck.randf() < 0.4 else 0x10 if luck.randf() < 0.4 else 0)
	_bits = 0
	var now := int(app.view.st.keys.get("frame", 0))
	check(now - first > seconds * 40.0, "played %d steps in %.0f s, the longest stop was %d ms, scenes %s, again %s" % [now - first, seconds, longest, ",".join(places.keys()), visit().get("again", 0)])


func shot(word: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, name_now, word])
