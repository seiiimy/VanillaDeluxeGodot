extends Node
## Headless tests of the whole UI: every screen, at every size, with keyboard, controller and mouse.
## Run: engine --headless --path . res://scenes/ui/tests.tscn     (VD_ROM=path of the ROM, VD_OUT=scratch folder)
## Exit code 0 when everything passed.

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(1024, 768), Vector2i(1366, 768), Vector2i(1280, 800), Vector2i(2670, 1878), Vector2i(2034, 1398)]

var passed := 0
var failed := 0
var port: SubViewport
var app: UiApp
var game: FakeGame
var quits := 0
var picked: Array[String] = []
var next_file := ""
var part := ""
var fake: FakePads


func ok(cond: bool, what: String) -> bool:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL [%s] %s" % [part, what])
	return cond


func eq(a: Variant, b: Variant, what: String) -> bool:
	return ok(a == b, "%s: got %s, expected %s" % [what, a, b])


const STYLE := UiStyles.NEW_UI        # most tests are about the menus of this project
var style := int(OS.get_environment("VD_STYLE")) if OS.get_environment("VD_STYLE") != "" else -1      # the layout tests can wear another skin


func _ready() -> void:
	var base := OS.get_environment("VD_OUT") + "/test_user" if OS.get_environment("VD_OUT") != "" else "user://ui_test"
	UiSettings.path = base + "/settings.json"
	RomCheck.keep_path = base + "/rom/nsmb.nds"
	SaveVault.folder = base + "/saves"
	CampaignPack.folder = base + "/campaigns/newer_ds"
	OpenPlay.path = base + "/online.json"
	QuickScreen.stand_in = func() -> NetProviderVisit: return FakeVisit.new()      # no test looks for real games
	DirAccess.make_dir_recursive_absolute(base)
	for f in [UiSettings.path, RomCheck.keep_path, SaveVault.path("vanilla"), SaveVault.path("vanilla") + ".old", SaveVault.path("deluxe"), SaveVault.path("deluxe") + ".old"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	CoreOptions.reset()                    # nothing of an earlier run
	_fake_input()
	ok(Cheevos.is_open(), "achievements are open for players")
	Cheevos.open = false                   # no test talks to the real site
	if not RomStore.is_ready() and OS.get_environment("VD_ROM") != "":
		RomStore.load_rom_path(OS.get_environment("VD_ROM"))
	if not RomStore.is_ready():
		print("Set VD_ROM to run these tests")
		get_tree().quit(2)
		return
	for t in [_texts, _settings, _rom_icon, _rom_files, _rom_versions, _chinese, _spanish, _fixed_pictures, _wide_both, _saves, _state, _nav_repeat, _plans, _gate, _bottom_screen, _new_version]:
		part = t.get_method()
		t.call()
	for t in [_mobile_controls, _walk, _layout, _campaign_menu, _hud_layout, _memory, _first_start_flow, _play_flow, _map_flow, _wallpapers, _touch_flow, _menu_flow, _options_flow, _pick_flow, _secret_flow, _gamecube_pad, _save_flow, _online_flow, _online_texts, _online_paste, _online_seats, _online_who, _clothes, _display_parts, _controls_still, _options_few, _look_flow, _wiiu_flow, _close_flow, _controls, _pads, _two_players, _four_players, _hud_together, _hybrid_portraits, _hybrid_fonts, _hybrid_counters, _hybrid_reserves, _hybrid_objects, _hybrid_render_resolution, _hybrid_course_bar, _consoles, _versus_here, _microphone, _styles_flow, _own_cameras, _stop_menu, _one_menu, _states, _pause_shapes, _quick_flow, _join_flow, _updater, _own_toads]:
		part = t.get_method()
		if OS.get_environment("VD_ONLY") == "" or part in OS.get_environment("VD_ONLY").split(",") or OS.get_environment("VD_ONLY").begins_with("-") and not part in OS.get_environment("VD_ONLY").trim_prefix("-").split(","):
			await t.call()
	print("%d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed else 0)


# --- Tools --------------------------------------------------------------------------------------

func _make(size: Vector2i, scene := "", wide := false) -> void:
	if port:
		port.queue_free()
		await get_tree().process_frame
	UiSettings.values = UiSettings.DEFAULTS.duplicate(true)
	UiSettings.values.more = 1              # every row, see _options_few
	UiSettings.values.met = 1               # the sentence about playing with strangers, see _quick_flow
	UiSettings.values.look = STYLE
	if style >= 0: UiStyles.use(style)
	UiStyles.dress()
	UiNav.device = "xbox"
	port = SubViewport.new()
	port.size = size
	port.handle_input_locally = true
	add_child(port)
	app = UiApp.new()
	app.skip_start = true
	app.quit_call = func(): quits += 1
	app.picker = func(kind: String, done: Callable):
		picked.append(kind)
		if next_file != "":
			done.call(next_file)
	port.add_child(app)
	if scene != "":
		game = FakeGame.new(scene, wide)
		game.auto = false
		app.make_source = func(): return game
		app.play_mode("vanilla")
	await frames(2)


## Every state of the main menu, and the screens around it.
const SCREENS := ["title", "game", "files", "player", "who", "online", "options0", "options1", "options2", "options3", "options4", "options5", "remap", "sound", "look",
	"first_start", "wrong_file", "changed_file", "ask", "tell", "blocked", "scanner", "alone", "crash", "pause", "style", "quick", "quick_found", "quick_code", "quick_address", "quick_return", "wait_join", "wait_menu", "wait_long", "wait_again", "join_nobody", "join_friends", "join_anyone", "join_guest", "pause_company"]


func _open(name: String) -> UiScreen:
	var states := {"title": MainMenu.S.TITLE, "game": MainMenu.S.GAME, "files": MainMenu.S.FILES, "player": MainMenu.S.PLAYER, "who": MainMenu.S.WHO, "online": MainMenu.S.ONLINE, "look": MainMenu.S.LOOK, "remap": MainMenu.S.REMAP, "sound": MainMenu.S.SOUND}
	match name:
		"first_start":
			app.show_only(FirstStart.new())
		"wrong_file":
			app.show_only(FirstStart.new())
			(app.top() as FirstStart)._done({"key": "rom.region", "args": ["New Super Mario Bros. (Europe) (En,Fr,De,Es,It).nds", "Europe"], "bytes": PackedByteArray()})
		"changed_file":
			app.show_only(FirstStart.new())
			(app.top() as FirstStart)._done({"key": "rom.changed", "args": ["a rather long file name for a changed game.nds"], "bytes": PackedByteArray()})
		"ask":
			app.show_only(MainMenu.at_state(MainMenu.S.GAME))
			app.push(AskScreen.ask(UiText.t("save.import.sure") % "Vanilla" + "\n" + UiText.t("save.restart"), func(): pass))
		"tell":
			app.show_only(MainMenu.at_state(MainMenu.S.GAME))
			app.push(AskScreen.tell(UiText.t("opt.wii.bad")))
		"blocked":
			app.show_only(MainMenu.at_state(MainMenu.S.GAME))
			app.push(AskScreen.nostart("The game program could not be started (Windows error 4551)."))
		"scanner":
			app.show_only(MainMenu.at_state(MainMenu.S.GAME))
			app.push(AskScreen.nostart("nsmb_core.exe is missing."))
		"alone":
			app.show_only(MainMenu.at_state(MainMenu.S.GAME))
			AskScreen.test_alone = true
			app.push(AskScreen.nostart("nsmb_core.exe is missing."))
			AskScreen.test_alone = false
		"crash":
			app.show_only(AskScreen.choose("The game ended by itself (0xc0000005).\n" + UiText.t("crash.saved"), [[UiText.t("crash.again"), Color.GREEN, Callable()], [UiText.t("crash.menu"), Color.BLUE, Callable()]], 0, UiText.t("crash.head")))
		"pause":
			app.show_only(PauseScreen.new())
		"style":
			app.show_only(StyleScreen.make())
		"quick", "quick_found", "quick_code":
			app.show_only(QuickScreen.make("K7QX9M" if name == "quick_code" else ""))
			(app.top() as QuickScreen).provider.set("answer", {"found": 12 if name == "quick_found" else 0})
			(app.top() as QuickScreen)._tell()
			(app.top() as QuickScreen).until = 1.0e9
		"quick_address":
			app.show_only(MainMenu.at_state(MainMenu.S.GAME))
			UiSettings.values.met = 0
			OpenPlay.ask_first(app, Callable())
		"quick_return":
			app.show_only(MainMenu.at_state(MainMenu.S.GAME))
			OpenPlay.kept().again = {"code": "K7QX9M", "at": Time.get_unix_time_from_system()}
			app.open_play.ask_again()
		"wait_join", "wait_menu", "wait_long", "wait_again":
			_open_seen({"role": "guest", "state": {"wait_join": "catching_up", "wait_menu": "waiting", "wait_long": "too_long", "wait_again": "again"}[name], "was_in": name == "wait_again", "behind": 700, "stands": true,
				"names": ["Annabel the 16th", "", "", ""], "seat": 1, "count": 1, "ping": 30}, 0)
			app.show_only(WaitScreen.for_game(app.open_play))
		"join_nobody", "join_friends", "join_anyone", "join_guest", "pause_company":
			var here := [{"seat": 1, "count": 1, "name": "Annabel the 16th", "ping": 30, "rival": false, "who": "a"}, {"seat": 2, "count": 1, "name": "Player", "ping": 30, "rival": false, "who": "b"}, {"seat": 3, "count": 1, "name": "W W W W W W W W", "ping": 30, "rival": true, "who": "c"}]
			var n: int = {"join_nobody": 0, "join_friends": 1}.get(name, 2)
			_open_seen({"role": "host" if n > 0 else "off", "open": n, "code": "WWWWWW", "visitors": here if n == 2 else [], "names": ["", "", "", ""]}, n)
			app.show_only(PauseScreen.new() if name == "pause_company" else JoinScreen.new())
			if name == "join_guest": (app.top() as JoinScreen)._ask(0)
		_:
			app.show_only(MainMenu.at_state(states.get(name, MainMenu.S.OPTIONS)))
			if name.begins_with("options"):
				_menu()._choose_cat(int(name.right(1)))
	return app.top()


func _open_seen(seen: Dictionary, who: int) -> void:
	app.open_play.set_process(false)
	app.open_play.seen = seen
	app.open_play.who = who


func _menu() -> MainMenu:
	return app.top() as MainMenu


## The option row with this name gets the focus.
func _row(id: String) -> Dictionary:
	var m := _menu()
	var rows := m._rows_of(m.cat)
	for n in rows.size():
		if rows[n].id == id:
			m.row = n
			m._build()
			return rows[n]
	ok(false, "no row " + id)
	return {}


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func send(e: InputEvent) -> void:
	port.push_input(e, true)


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		send(e)


func pad(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		send(e)


func trigger(axis: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = v
	send(e)


func mouse_to(px: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = px
	e.relative = Vector2(5, 5)
	send(e)


func click(px: Vector2, both := true) -> void:
	mouse_to(px)
	for down in ([true, false] if both else [true]):
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = px
		send(e)


func centre(i: UiItem) -> Vector2:
	return i.rect.get_center() * app.top().k


# --- Data ---------------------------------------------------------------------------------------

func _texts() -> void:
	var used := {}
	var rx := RegEx.create_from_string("UiText\\.t\\(\"([a-z0-9.A-Z]+)\"\\)")
	var any := RegEx.create_from_string("\"((?:opt|save|mode|pause|hud|start|rom|region|ctl|menu|crash|title|online|look|wiiu)\\.[a-z0-9.A-Z]+)\"")
	for f in Array(_scripts("res://scripts/ui")) + ["main_menu", "menu_draw", "menu_back", "menu_icons", "menu_logo", "menu_trace", "menu_online", "menu_look"].map(func(n): return "res://scripts/port/menu/%s.gd" % n):
		var s := FileAccess.get_file_as_string(f)
		ok(not s.contains(char(0x2014)) and not s.contains(char(0x2013)), "no long dashes in " + f)
		if f.contains("ui_text") or f.contains("/tests/"):
			continue
		for m in rx.search_all(s) + any.search_all(s):
			if not m.get_string(1).ends_with("."):     # the first half of a key that is put together
				used[m.get_string(1)] = f
	for k: String in used:
		ok(UiText.has(k), "text for %s (%s)" % [k, used[k]])
	for k: String in UiText.TABLES.en:
		if k == "opt.lang.zh": continue      # the name of the language in its own letters
		if k.begins_with("opt.") and UiText.TABLES.en.has(k + ".help"):
			ok(UiText.t(k) != "", k)
		for i in UiText.t(k).length():
			var c := UiText.t(k).unicode_at(i)
			ok(c == 10 or MenuDraw.font().has_char(c), "the menu font has '%s' (%s)" % [char(c), k])


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	return out


func _settings() -> void:
	UiSettings.load_file()
	eq(UiSettings.num("layout"), 0, "one screen is the first choice")
	UiSettings.put("fps", 1)
	UiSettings.put("mode", "vanilla")
	UiSettings.put("newer_who", CorePlayer.OWN_CAMERAS)
	UiSettings.put("newer_crew", 3)
	UiSettings.put("newer_file", 2)
	ok(UiSettings.save_file(), "settings are written")
	UiSettings.load_file()
	eq([UiSettings.num("newer_who"), UiSettings.num("newer_crew"), UiSettings.num("newer_file")], [CorePlayer.OWN_CAMERAS, 3, 2], "Newer remembers two separate cameras, first character and file")
	eq([UiSettings.num("who"), UiSettings.num("crew"), UiSettings.num("file")], [0, 0, 0], "Newer selection leaves original settings alone")
	eq(UiSettings.num("fps"), 1, "settings come back")
	eq(UiSettings.mode(), "vanilla", "last game comes back")
	for bad in ["", "{", "[1,2]", "{\"fps\": \"x\", \"music\": 900, \"wall\": -4, \"mode\": \"what\"}"]:
		var f := FileAccess.open(UiSettings.path, FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		UiSettings.load_file()
		ok(UiSettings.num("music") == 10 and UiSettings.num("wall") == 0 and UiSettings.mode() == "", "damaged settings are survived: " + bad)
	eq(UiSettings.FPS[-1], 360, "frame rate list end")
	UiSettings.put("fps", 1)
	eq(CoreOptions.fps_mode(), CoreOptions.Fps.UNLIMITED, "unlimited means no cap")
	UiSettings.put("fps", 5)
	eq(CoreOptions.fps_cap(), 120, "120 FPS cap")
	for row: String in ["music", "effects"]:
		UiSettings.put(row, 3)
		eq(CoreOptions.music() if row == "music" else CoreOptions.effects(), 3, "%s has its own loudness" % row)
		UiSettings.put(row, 10)
	ok(UiSettings.SPLIT_SOUND, "music and effects can be set")
	_ds_options()
	_look_guard()
	_cheevos_closed()
	_cheats()
	_driver_guard()
	_room_codes()
	_discord()
	UiSettings.values = UiSettings.DEFAULTS.duplicate(true)
	UiSettings.values.more = 1              # every row, see _options_few
	UiSettings.values.look = STYLE


## A core that must never be asked, see _cheevos_closed.
class NoSite extends RefCounted:
	var asked := 0
	func achieve(_what: int, _number: int, _status: int, _data: PackedByteArray) -> int:
		asked += 1
		return 0

## A graphics driver that died while the wide DS picture was drawn: the next start goes without that way of drawing.
func _driver_guard() -> void:
	var before := [ClassicGuard.file, ClassicGuard.log_file, ClassicGuard.test_card, ClassicGuard._d, ClassicGuard._off]
	var me := OS.get_process_id()
	ClassicGuard.file = "user://guard_test_%d.json" % me
	ClassicGuard.log_file = "user://guard_test_%d.txt" % me
	var write := func(text: String) -> void:
		var f := FileAccess.open(ClassicGuard.log_file, FileAccess.WRITE); f.store_string(text); f.close()
	var died := "    9.48  ERROR: Vulkan device was lost. This could be due to a driver issue (command_queue_execute_and_present)"
	ClassicGuard.test_card = "Some Card, 1.3"
	write.call("closed normally")
	eq([ClassicGuard.at_start(), ClassicGuard.allowed(), ClassicGuard.news(), ClassicGuard.why_narrow()], [false, true, "", ""], "a normal PC draws the wide picture")
	ok(not FileAccess.file_exists(ClassicGuard.file), "and nothing is written for it")
	ClassicGuard.begins()
	eq([ClassicGuard.at_start(), ClassicGuard.allowed(), ClassicGuard.news()], [false, true, ""], "a program that was ended in the middle for another reason changes nothing")
	ClassicGuard.begins(); write.call(died)
	eq([ClassicGuard.at_start(), ClassicGuard.allowed(), ClassicGuard.news(), ClassicGuard.news()], [false, false, "guard.wide", ""], "the driver died in it: without the wide picture, said once")
	write.call("closed normally")
	eq([ClassicGuard.at_start(), ClassicGuard.allowed(), ClassicGuard.why_narrow(), ClassicGuard.why_narrow()], [false, false, "guard.narrow", ""], "that stays, and the game says once why the picture is 4:3")
	ClassicGuard.test_card = "Some Card, 1.4"
	eq([ClassicGuard.at_start(), ClassicGuard.allowed()], [false, true], "a new driver gets a new try")
	ClassicGuard.begins(); ClassicGuard.ends(); write.call(died)
	eq([ClassicGuard.at_start(), ClassicGuard.allowed(), ClassicGuard.news()], [false, true, ""], "the driver died in a 3D style: once can happen")
	eq([ClassicGuard.at_start(), ClassicGuard.allowed(), ClassicGuard.news()], [true, true, "guard.style"], "twice in a row: the Original style")
	write.call("closed normally")
	eq([ClassicGuard.at_start(), ClassicGuard.news()], [false, ""], "and only then")
	ClassicGuard.test_card = "Intel(R) Iris(R) Xe Graphics, 1.4.323"
	eq([ClassicGuard.at_start(), ClassicGuard.allowed()], [false, false], "Iris Xe starts without it")
	for k in ["guard.wide", "guard.style", "guard.narrow"]: ok(UiText.t(k) != k, "words for " + k)
	for p in [ClassicGuard.file, ClassicGuard.log_file]: if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	ClassicGuard.file = before[0]; ClassicGuard.log_file = before[1]; ClassicGuard.test_card = before[2]; ClassicGuard._d = before[3]; ClassicGuard._off = before[4]


## Room codes: the letters, the locks of the notes and their signatures. Nothing here goes out to the network.
func _room_codes() -> void:
	var codes := {}
	for i in 200: codes[NetNotes.new_code()] = true
	eq(codes.size(), 200, "every room has a code of its own")
	ok(codes.keys().all(func(c: String) -> bool: return c.length() == 6 and NetNotes.find_code(c) == c), "six letters each")
	for bad: String in ["", "K7QX9", "K7QX9MM", "K7QX90", "K7QX9I", "VDhPQ9n9zmCptwDmRLHLfaIZ"]: eq(NetNotes.find_code(bad), "", "no code: " + bad)
	for good: String in ["k7qx9m", " K7Q X9M ", "K7Q-X9M"]: eq(NetNotes.find_code(good), "K7QX9M", "typed as " + good)
	var key := "0123456789abcdef0123456789abcdef".to_ascii_buffer()
	var text := "VDDYOkQ972ygcGuso0UMuVm7 \u00e9 " + "x".repeat(300)
	var shut := NetNotes.close(text, key)
	eq(NetNotes.unlock(shut, key), text, "a note can be read with its key")
	ok(NetNotes.close(text, key) != shut, "and never looks the same twice")
	eq(NetNotes.unlock(shut, "another key".to_ascii_buffer()), "", "not with another one")
	shut[40] ^= 1
	eq(NetNotes.unlock(shut, key), "", "and not when a letter was changed")
	eq(NetNotes.unlock(PackedByteArray(), key), "", "nothing is no note")
	# RFC 8032, 7.1, test 3
	var seed := "c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7".hex_decode()
	var public := NetSign.public_key(seed)
	eq(public.hex_encode(), "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025", "public key of the standard")
	eq(NetSign.sign(seed, public, PackedByteArray([0xaf, 0x82])).hex_encode().left(64), "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac", "signature of the standard")
	var words := {"t": PackedByteArray([1, 2]), "y": "q", "a": {"id": "abc", "seq": 1234567890123, "v": PackedByteArray([0, 255, 58])}}
	var at := [0]
	var back = NetNotes._read(NetNotes._pack(words), at)
	eq([back.a.seq, back.a.v, back.t], [1234567890123, PackedByteArray([0, 255, 58]), PackedByteArray([1, 2])], "the words of the book are read as they were written")
	for junk: PackedByteArray in [PackedByteArray([100]), PackedByteArray([105, 45, 101]), "99999:abc".to_ascii_buffer(), "d1:a".to_ascii_buffer(), _noise(200)]: NetNotes._read(junk, [0])
	ok(true, "junk from the network does no harm")
	var net := NetPlay.new(null, "x")
	eq(net.providers().map(func(q: NetProvider) -> String: return q.id()).slice(1, 3), ["code", "direct"], "codes come first, the long invitation is still there")


## The status on Discord, with a stand-in for the Discord program. Nothing real is asked.
class FakeDiscord extends RefCounted:
	var said: Array[Dictionary] = []          # {op, m}
	var answers := PackedByteArray()
	var there := true
	func open(_first: int) -> bool: return there
	func close() -> void: answers.clear()
	func register(_id: PackedByteArray) -> bool: return true
	func write(d: PackedByteArray) -> bool:
		said.append({"op": d.decode_u32(0), "m": JSON.parse_string(d.slice(8).get_string_from_utf8())})
		return there
	func read() -> PackedByteArray:
		var out := answers; answers = PackedByteArray()
		return out
	func say(op: int, m: Variant) -> void:
		var b := JSON.stringify(m).to_utf8_buffer(); var h := PackedByteArray(); h.resize(8); h.encode_u32(0, op); h.encode_u32(4, b.size())
		answers += h + b

func _discord() -> void:
	var Config = load("res://scripts/net/net_config.gd")
	var none := ConfigFile.new(); var some := ConfigFile.new(); some.set_value("discord", "app_id", "123456789012345678")
	Config.use(none)
	eq([DiscordStatus.app_id(), DiscordStatus.can()], ["", false], "without a number of the application there is no status")
	Config.use(some)
	var s := DiscordStatus.new(); var d := FakeDiscord.new()
	var a := UiApp.new(); a.skip_start = true
	s.app = a; s.pipe = d
	UiSettings.values.discord = 0
	s._process(20.0)
	eq(d.said.size(), 0, "switched off nothing is said")
	UiSettings.values.discord = 1
	d.there = false
	s._process(20.0)
	eq([s.open, d.said.size()], [false, 0], "and nothing without Discord")
	d.there = true
	s._process(20.0)
	eq([s.open, d.said[0].op, d.said[0].m.client_id], [true, DiscordStatus.Op.HELLO, "123456789012345678"], "it says who it is")
	d.say(DiscordStatus.Op.FRAME, {"evt": "READY"}); d.say(DiscordStatus.Op.PING, {"n": 1})
	s._process(1.0); s._process(5.0)
	eq(d.said.map(func(q: Dictionary) -> String: return str(q.m.get("cmd", q.op))), ["0", "SUBSCRIBE", str(DiscordStatus.Op.PONG), "SET_ACTIVITY"], "asks for invitations, answers, and tells the status")
	eq(d.said[-1].m.args.activity.details, "In the menus", "in the menus")
	var many := d.said.size()
	for i in 20: s._process(1.0)
	eq(d.said.size(), many, "the same is not sent again")
	var st := GameState.new()
	eq(DiscordStatus.players(st), ["Mario"] as Array[String], "alone")
	st.together = 4
	eq(DiscordStatus.players(st), ["Mario", "Luigi", "Yellow Toad", "Blue Toad"] as Array[String], "four players")
	var p := FakeProvider.new()
	p.members.assign([{"id": "0", "name": "Me", "ready": true, "host": true, "me": true, "way": ""}])
	p.code = "K7QX9M"; p.state = NetProvider.State.IN_ROOM
	a.online_with = p
	eq(s.activity().get("state"), "Waiting for friends", "a room without friends")
	p.members.append({"id": "1", "name": "Hero88go", "ready": true, "host": false, "me": false, "way": "direct"})
	eq(s.activity().get("state"), "Online with Hero88go", "one friend")
	p.members.append({"id": "2", "name": "Seimy", "ready": true, "host": false, "me": false, "way": "direct"})
	eq(s.activity().get("state"), "Online with Hero88go and Seimy", "two friends")
	ok(not JSON.stringify(s.activity()).contains("K7QX9M"), "the code is not shown to everybody")
	a.online_with = null
	d.say(DiscordStatus.Op.FRAME, {"evt": "ACTIVITY_JOIN", "data": {"secret": "../../x"}}); d.say(DiscordStatus.Op.FRAME, {"evt": "ACTIVITY_JOIN", "data": null})
	s._process(1.0)
	ok(true, "strange invitations do no harm")
	d.say(DiscordStatus.Op.CLOSE, {"code": 4000, "message": "Invalid Client ID"})
	s._process(1.0)
	eq([s.open, s.trouble], [false, "Invalid Client ID"], "when Discord refuses it is left alone")
	many = d.said.size()
	s._process(100.0)
	eq(d.said.size(), many, "for some minutes")
	UiSettings.values.discord = 0
	s._process(1.0)
	s.free(); a.free()
	Config.use(null)


## The picture for the task bar comes out of the ROM, and no file or a damaged one does no harm.
func _rom_icon() -> void:
	var was := RomCheck.keep_path
	RomCheck.keep_path = UiSettings.path.get_base_dir() + "/icon.nds"
	if FileAccess.file_exists(RomCheck.keep_path): DirAccess.remove_absolute(RomCheck.keep_path)
	ok(RomCheck.icon() == null, "no ROM, no icon")
	var rom := PackedByteArray()
	rom.resize(0x400)
	rom.encode_u32(0x68, 0x4000)
	var write := func() -> void:
		var f := FileAccess.open(RomCheck.keep_path, FileAccess.WRITE)
		f.store_buffer(rom)
		f.close()
	write.call()
	ok(RomCheck.icon() == null, "nor when it would lie behind the end")
	rom.encode_u32(0x68, 0x100)
	rom[0x120 + 64 * 5 / 2 + 4 * 3] = 0x10          # second row of pieces, second piece, its fourth row: the second dot has colour 1
	rom.encode_u16(0x320 + 2, 31)
	write.call()
	var icon := RomCheck.icon()
	eq(icon.get_size(), Vector2i(256, 256), "large enough for the task bar")
	eq(icon.get_pixel(9 * 8 + 4, 11 * 8 + 4), Color.RED, "every dot is at its place")
	eq(icon.get_pixel(0, 0).a, 0.0, "the first colour is clear")
	DirAccess.remove_absolute(RomCheck.keep_path)
	RomCheck.keep_path = was


## Drawing on the picture of a report and cutting a part out, with the mouse and with keys.
func _mark_a_picture() -> void:
	var img := Image.create_empty(800, 400, false, Image.FORMAT_RGB8)
	app.push(ReportScreen.make(img, "here"))
	_check_screen(app.top(), "report with a picture")
	app.top().focus_id("mark")
	key(KEY_ENTER)
	var m := app.top() as MarkScreen
	if not ok(m != null, "Draw or Cut opens the picture"): return
	_check_screen(m, "marking a picture")
	var r := Rect2(m.items[0].rect.position * m.k, m.items[0].rect.size * m.k)
	m.mouse_down(r.position + r.size * 0.25); m.mouse_move(r.position + r.size * 0.5); m.mouse_up()
	ok(m.picture.get_pixel(300, 150).is_equal_approx(MarkScreen.RED) and m.picture.get_pixel(700, 50) == Color.BLACK, "the mouse draws a red line")
	ok(img.get_pixel(300, 150) == Color.BLACK, "not into the picture of the page yet")
	m.accept(m.item("cut"))
	m.mouse_down(r.position + r.size * 0.25); m.mouse_move(r.position + r.size * 0.75); m.mouse_up()
	eq(m.picture.get_size(), Vector2i(400, 200), "a frame cuts out this part")
	m.mouse_down(r.get_center()); m.mouse_up()
	eq(m.picture.get_size(), Vector2i(400, 200), "a click cuts nothing")
	m.accept(m.item("undo"))
	eq(m.picture.get_size(), Vector2i(800, 400), "Undo brings the whole picture back")
	m.accept(m.item("draw"))
	m.focus_id("paper")
	key(KEY_ENTER); key(KEY_ENTER)
	for i in 6: key(KEY_RIGHT)
	key(KEY_ENTER)
	ok(m.picture.get_pixel(430, 200).is_equal_approx(MarkScreen.RED), "with keys, too")
	key(KEY_ESCAPE)
	ok(app.top() == m, "Esc puts the cross away first")
	m.accept(m.item("done"))
	ok(app.top() is ReportScreen and (app.top() as ReportScreen).shot.get_pixel(430, 200).is_equal_approx(MarkScreen.RED), "the report has the marked picture")
	key(KEY_ESCAPE)


## The bits of the cheats go to the running game at once, and to none that is played with a friend.
func _cheats() -> void:
	var was := UiSettings.values.duplicate(true)
	UiSettings.values = UiSettings.DEFAULTS.duplicate(true)
	eq(UiSettings.cheats(), 0, "no cheat is on at first")
	for i in UiSettings.CHEATS.size():
		UiSettings.values = UiSettings.DEFAULTS.duplicate(true)
		UiSettings.values[UiSettings.CHEATS[i]] = 1
		eq(UiSettings.cheats(), 1 << i, UiSettings.CHEATS[i])
		for k in ["opt.%s", "opt.%s.help"]: ok(UiText.t(k % UiSettings.CHEATS[i]) != k % UiSettings.CHEATS[i], "words for " + k % UiSettings.CHEATS[i])
	UiSettings.values = was


func _cheevos_closed() -> void:
	if OS.get_environment("VD_RA_HOST") != "": return
	var before := Cheevos.path
	Cheevos.path = "user://cheevos_closed_test_%d.json" % OS.get_process_id()
	var c := Cheevos.new()
	add_child(c)
	c.user = "somebody"; c._token = "token"; c.on = true          # signed in with 1.0.7
	var core := NoSite.new()
	c.begin(core)
	eq([core.asked, c.connected(), c.trouble], [0, false, "cheevo.refused"], "a game is not connected to the real site, also not for somebody who signed in with 1.0.7")
	c.user = ""; c._token = ""; c.on = false; c.trouble = ""
	c.ask_site()
	eq([c.site, c.trouble], [Cheevos.Site.REFUSES, "cheevo.refused"], "the page says so at once")
	c.sign_in("somebody", "password")
	eq([c.busy, c.get_child_count()], [false, 0], "and no password leaves this PC")
	c.free()
	Cheevos.path = before


## What GitHub answers, and which version is newer than which.
func _new_version() -> void:
	for c: Array in [["v1.0.94", "1.0.93", true], ["1.0.91", "1.0.9", true], ["1.0.9", "1.0.91", false], ["1.1", "1.0.99", true], ["1.0.93", "1.0.93", false],
			["1.0", "1.0.93", false], ["nightly", "1.0.93", false], ["", "1.0.93", false], ["2", "1.9.9", true]]:
		eq(NewVersion.newer(c[0], c[1]), c[2], "%s is newer than %s" % [c[0], c[1]])
	var own := NewVersion.here()
	ProjectSettings.set_setting("application/config/version", "1.0.93 (abcdef12)")
	var n := NewVersion.new(); var got := []
	n.said = func(v: String) -> void: got.append(v)
	for text: String in ["", "<html>", "[]", "{}", '{"tag_name": "v0.9"}', '{"tag_name": "v9.9.2", "prerelease": true}', '{"tag_name": "v9.9.2", "draft": true}', '{"tag_name": 5}', '{"tag_name": "v9.9.9.9.9.9.9.9"}']: n.answer(text)
	eq([NewVersion.found, got], ["", []], "an answer without a newer version says nothing")
	n.answer('{"tag_name": "v9.9.1"}')
	eq([NewVersion.found, got], ["9.9.1", ["9.9.1"]], "a newer version is said")
	NewVersion.found = ""
	ProjectSettings.set_setting("application/config/version", own)
	n.free()


## A new version is loaded, checked and put in the place of the old one. And everything that can go wrong on the way: afterwards all is as it was.
## A .zip with Toads of the player's own: only the right files are taken, and a damaged one changes nothing
func _own_toads() -> void:
	var here := ProjectSettings.globalize_path("user://toads_test.zip")
	var pack := func(files: Dictionary) -> void:
		var z := ZIPPacker.new(); z.open(here)
		for n: String in files: z.start_file(n); z.write_file(files[n]); z.close_file()
		z.close()
	var was: String = OwnToads._zip
	ok(not OwnToads.is_toads("user://no_such_file.zip"), "own Toads: a file that is not there")
	pack.call({"Toads/README.txt": "x".to_utf8_buffer()})
	ok(not OwnToads.is_toads(here), "own Toads: a zip with something else")
	var all := {}
	for n: String in OwnToads.NEEDS: all["Toads/" + n] = "<COLLADA><library".to_utf8_buffer()
	pack.call(all)
	ok(OwnToads.is_toads(here), "own Toads: the names are right")
	OwnToads._zip = here
	ok(OwnToads.shape_file() == "", "own Toads: broken models give no shape")
	var lib = load("res://scripts/core/hd/wii/library.gd").new()
	ok(lib.available("toads"), "own Toads: the library looks into the zip")
	lib._read("mario_model%0")
	ok(lib._models.get("mario_model%0") == null or lib._models["mario_model%0"].data.source != "wiiu", "own Toads: and draws ours when it cannot read them")
	OwnToads._zip = ""
	ok(OwnToads.shape_file() == "" and not load("res://scripts/core/hd/wii/library.gd").new()._roots.has("toads"), "own Toads: without a zip nothing changes")
	DirAccess.remove_absolute(here)
	ok(OwnToads.picture_names().size() == 21, "own Toads: as many pictures as core/platform/host_toads.h has")
	OwnToads._zip = was


func _updater() -> void:
	await _make(Vector2i(1280, 720))
	var page = preload("release_page.gd").new()
	add_child(page)
	var port: int = page.start()
	var here := ProjectSettings.globalize_path("user://update_test")
	Updater.home = "http://127.0.0.1:%d/" % port
	Updater.place = here
	var own := NewVersion.here()
	ProjectSettings.set_setting("application/config/version", "1.0.93 (abcdef12)")
	var fresh := {"Vanilla Deluxe.exe": "new program", "nsmb_core.exe": "new core", "nsmb_core.windows.x86_64.dll": "new library", "Licenses/New.txt": "new", "Read me.txt": "new words"}
	var pack := func(what: Dictionary, top := "VanillaDeluxe-9.9.1-Windows-x64/") -> PackedByteArray:
		var z := ZIPPacker.new(); z.open(here + ".zip")
		for n: String in what:
			z.start_file(top + n); z.write_file(str(what[n]).to_utf8_buffer() if not what[n] is PackedByteArray else what[n]); z.close_file()
		z.close()
		return FileAccess.get_file_as_bytes(here + ".zip")
	var sum := func(d: PackedByteArray) -> String:
		var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(d); return h.finish().hex_encode()
	var put := func(what: Dictionary) -> void:
		for n: String in what:
			DirAccess.make_dir_recursive_absolute(here.path_join(n).get_base_dir())
			var f := FileAccess.open(here.path_join(n), FileAccess.WRITE); f.store_string(what[n]); f.close()
	var there := func() -> Dictionary:
		var out := {}
		var walk := func(me: Callable, at: String) -> void:
			for n in DirAccess.get_files_at(here.path_join(at)): out[at.path_join(n) if at != "" else n] = FileAccess.get_file_as_string(here.path_join(at).path_join(n))
			for n in DirAccess.get_directories_at(here.path_join(at)): me.call(me, at.path_join(n) if at != "" else n)
		walk.call(walk, "")
		return out
	var old := {"Vanilla Deluxe.exe": "old program", "nsmb_core.exe": "old core", "nsmb_core.windows.x86_64.dll": "old library", "Read me.txt": "old words", "Licenses/Old.txt": "old", "my game.nds": "the player's own"}
	var clean := func() -> void:
		for n: String in there.call(): DirAccess.remove_absolute(here.path_join(n))
		for n in ["update/new/Licenses", "update/new", "update", "previous version/Licenses", "previous version", "Licenses", "other"]: DirAccess.remove_absolute(here.path_join(n))
	var release := func(zip: PackedByteArray, name := "VanillaDeluxe-9.9.1-Windows-x64.zip") -> Dictionary:
		page.files["/v9.9.1/" + name] = zip
		return {"tag_name": "v9.9.1", "assets": [{"name": name, "size": zip.size(), "digest": "sha256:" + sum.call(zip), "browser_download_url": Updater.home + "v9.9.1/" + name}]}
	var run := func(r: Dictionary) -> Updater:
		var u := Updater.new(); add_child(u); u.begin(r)
		return u
	var ends := func(u: Updater) -> void:
		for i in 1200:
			if u.state in [Updater.READY, Updater.FAILED]: return
			await get_tree().process_frame
	clean.call(); put.call(old)
	# The way it should be. GitHub sends one on to another server
	var zip: PackedByteArray = pack.call(fresh)
	page.on["/v9.9.1/VanillaDeluxe-9.9.1-Windows-x64.zip"] = "http://127.0.0.1:%d/there.zip" % port
	page.files["/there.zip"] = zip
	var channel_key := "application/config/custom_user_dir_name"
	var original_channel: Variant = ProjectSettings.get_setting(channel_key, "")
	ProjectSettings.set_setting(channel_key, "VanillaDeluxe-CampaignBeta")
	eq(Updater.folder(), "", "campaign beta has no stable update destination")
	eq(Updater.why_not(), "not here", "campaign beta rejects stable updates")
	var probe := NewVersion.new()
	probe.ask()
	eq(probe.get_child_count(), 0, "no stable release request from campaign beta")
	probe.free()
	ProjectSettings.set_setting(channel_key, original_channel)
	eq(Updater.why_not(), "", "a folder that can be written")
	var u: Updater = run.call(release.call(zip))
	eq(u.state, Updater.LOADING, "it is being loaded")
	await ends.call(u)
	eq([u.state, u.problem, u.progress()], [Updater.READY, "", 1.0], "loaded, checked and unpacked")
	eq(there.call().get("nsmb_core.exe"), "old core", "nothing has changed so far")
	eq(u.swap(), "", "the files are changed")
	var now: Dictionary = there.call()
	for n: String in fresh: eq(now.get(n), fresh[n], "%s is the new one" % n)
	eq([now.get("my game.nds"), now.get("Licenses/Old.txt")], ["the player's own", "old"], "files that do not belong to the new version stay")
	for n: String in ["Vanilla Deluxe.exe", "nsmb_core.exe", "nsmb_core.windows.x86_64.dll", "Read me.txt"]: eq(now.get("previous version/" + n), old[n], "the version before is complete: %s" % n)
	ok(not DirAccess.dir_exists_absolute(here.path_join("update")), "the folder of the download is gone")
	ok(Updater.is_fresh(), "the next start knows that it is a new version")
	put.call({"previous version/something.txt": "not ours"})
	ok(Updater.tidy() and not Updater.is_fresh(), "the version before goes away")
	eq(there.call().get("previous version/something.txt"), "not ours", "but nothing that is not on its list")
	u.free()
	# Again over it, with a folder in the way that is not ours
	u = run.call(release.call(zip)); await ends.call(u)
	eq([u.state, u.swap()], [Updater.READY, ""], "a second time, too")
	Updater.tidy(); u.free(); clean.call()
	# What must not happen
	var whole: Dictionary
	for bad: Array in [["another file than the one of the page", "update.broken"], ["cut off", "update.net"], ["not there", "update.net"], ["sent on for ever", "update.net"], ["no program in it", "update.broken"], ["a way out of the folder", "update.broken"], ["no zip", "update.broken"], ["stopped", ""], ["shorter than said", "update.net"], ["longer than said", "update.broken"]]:
		clean.call(); put.call(old); whole = there.call()
		var r: Dictionary = release.call(zip)
		page.cut = -1; page.slow = 1 << 20; page.on = {}
		match bad[0]:
			"another file than the one of the page": r.assets[0].digest = "sha256:" + "0".repeat(64)
			"cut off": page.cut = 300
			"not there": page.files.erase("/v9.9.1/VanillaDeluxe-9.9.1-Windows-x64.zip")
			"no program in it": r = release.call(pack.call({"Read me.txt": "words"}))
			"a way out of the folder": r = release.call(pack.call(fresh.merged({"../outside.txt": "bad"}), ""))
			"no zip": r = release.call("this is not a zip at all".to_utf8_buffer())
			"stopped": page.slow = 20
			"shorter than said": r.assets[0].size += 5
			"longer than said": r.assets[0].size -= 5
			"sent on for ever": page.on["/v9.9.1/VanillaDeluxe-9.9.1-Windows-x64.zip"] = "/v9.9.1/VanillaDeluxe-9.9.1-Windows-x64.zip"
		u = run.call(r)
		if bad[0] == "stopped":
			await frames(5)
			u.stop()
		await ends.call(u)
		eq([u.state, u.problem], [Updater.FAILED, bad[1]], bad[0])
		eq(there.call(), whole, "%s: nothing has changed" % bad[0])
		ok(not FileAccess.file_exists(here.get_base_dir().path_join("outside.txt")), "nothing is written outside")
		u.free()
	page.cut = -1; page.slow = 1 << 20; page.on = {}
	# A file that Windows does not give: everything goes back
	if OS.get_name() == "Windows":
		clean.call(); put.call(old); whole = there.call()
		u = run.call(release.call(zip)); await ends.call(u)
		var held := FileAccess.open(here.path_join("Read me.txt"), FileAccess.READ)
		eq(u.swap(), "Read me.txt", "the file that is in use is named")
		held.close()
		eq(there.call(), whole, "and all is as it was")
		u.free()
	# Which download: only from the own page, only with a checksum, and the kind the player has
	var both := {"assets": [{"name": "VanillaDeluxe-9.9.1-Windows-x64-DLSS5.zip", "size": 2, "digest": "sha256:" + "a".repeat(64), "browser_download_url": Updater.home + "b"}, {"name": "VanillaDeluxe-9.9.1-Windows-x64.zip", "size": 1, "digest": "sha256:" + "b".repeat(64), "browser_download_url": Updater.home + "a"}]}
	eq(Updater.pick(both).get("size"), 1, "the normal one")
	put.call({"nvngx_dlssnr.dll": "large"})
	eq(Updater.pick(both).get("size"), 2, "the one with DLSS 5 for who has it")
	DirAccess.remove_absolute(here.path_join("nvngx_dlssnr.dll"))
	for r: Array in [["browser_download_url", "https://example.com/x.zip"], ["digest", ""], ["digest", null], ["digest", "sha256:12"], ["name", "../VanillaDeluxe-9.9.1-Windows-x64.zip"], ["name", "Source.zip"]]:
		var q: Dictionary = both.duplicate(true)
		q.assets.remove_at(0); q.assets[0][r[0]] = r[1]
		eq(Updater.pick(q), {}, "not taken: %s" % [r])
	for q: Variant in [{}, {"assets": 5}, {"assets": [1, null]}]: eq(Updater.pick(q), {}, "an odd answer")
	# In the menu: asked once, and the whole way
	clean.call(); put.call(old)
	UiSettings.values.told = ""
	NewVersion.release = release.call(zip); NewVersion.found = "9.9.1"
	app.show_only(MainMenu.new())
	app._new_version("9.9.1")
	ok(app.top() is AskScreen and app.top().text.contains("9.9.1") and app.top().text.contains("1.0.93"), "the menu asks")
	for lang in ["en", "es", "zh"]:
		UiText.choose({"en": 1, "es": 3, "zh": 2}.get(lang, 1))
		app.pop(); app.ask_update(); app.top().now = 99.0
		_check_screen(app.top(), "question about the update, %s" % lang)
	UiText.choose(1)
	pad(JOY_BUTTON_B)
	ok(app.top() is MainMenu, "Not Now")
	app._new_version("9.9.1")
	ok(app.top() is MainMenu, "it is not asked twice")
	app.ask_update()
	ok(app.top() is AskScreen, "but the button asks again")
	var again := [0]
	app.restart_call = func() -> void: again[0] += 1
	page.slow = 40
	pad(JOY_BUTTON_A)
	ok(app.top() is UpdateScreen, "Update Now")
	await frames(3)
	app.top().now = 99.0
	_check_screen(app.top(), "the update is loaded")
	page.slow = 1 << 20
	await _until(func(): return again[0] > 0)
	eq([again[0], there.call().get("nsmb_core.exe")], [1, "new core"], "the files are changed, the game starts again")
	app.restart_call = Callable()
	Updater.tidy(); clean.call(); put.call(old)
	page.files.clear()
	app.show_only(MainMenu.new()); app.ask_update()
	pad(JOY_BUTTON_A)
	await _until(func(): return not app.top() is UpdateScreen)
	ok(app.top() is AskScreen and app.top().text.contains(UiText.t("update.nothing")), "what went wrong is said")
	app.show_only(MainMenu.new())
	clean.call(); DirAccess.remove_absolute(here); DirAccess.remove_absolute(here + ".zip")
	NewVersion.release = {}; NewVersion.found = ""
	Updater.place = ""; Updater.home = Updater.HOME
	ProjectSettings.set_setting("application/config/version", own)
	page.stop(); page.queue_free()


## A look that closes the program is taken back at the next start, see LookGuard.
func _look_guard() -> void:
	var before := [LookGuard.file, CoreOptions.deluxe_style(), LookGuard._trying, LookGuard._good.duplicate()]
	LookGuard.file = "user://look_guard_test_%d.txt" % OS.get_process_id()       # several test programs run at once; LookGuard._trying = ""; LookGuard._good.clear()
	CoreOptions.set_deluxe_style("K_storybook")
	LookGuard.trying("K_storybook")
	ok(FileAccess.file_exists(LookGuard.file), "a look is written down before its shaders are made")
	LookGuard.at_start()                              # as if the program had ended here
	eq([CoreOptions.deluxe_style(), LookGuard.news(), LookGuard.news()], ["clean", "K_storybook", ""], "after a crash the look is Clean, and that is said once")
	ok(not FileAccess.file_exists(LookGuard.file), "and the start after that is a normal one")
	CoreOptions.set_deluxe_style("L_wool")
	LookGuard.trying("L_wool")
	for i in LookGuard.ENOUGH: LookGuard.drawn("L_wool")
	ok(not FileAccess.file_exists(LookGuard.file), "a look that was drawn is good")
	LookGuard.trying("clean"); LookGuard.trying("L_wool")
	ok(not FileAccess.file_exists(LookGuard.file), "and is not written down again")
	LookGuard.trying("J_paper")
	LookGuard.at_end()
	LookGuard.at_start()
	eq([CoreOptions.deluxe_style(), LookGuard.news()], ["L_wool", ""], "closing the program while a look gets ready changes nothing")
	LookGuard.trying("J_paper"); LookGuard._trying = ""; LookGuard.trying("J_paper")
	LookGuard.at_start()
	eq([CoreOptions.deluxe_style(), LookGuard.news()], ["L_wool", ""], "a look that is not the chosen one any more is left alone")
	LookGuard.at_end()
	LookGuard.file = before[0]; CoreOptions.set_deluxe_style(before[1]); LookGuard._trying = before[2]; LookGuard._good = before[3]


## Sound Mode and Button Layout are kept in the block of the DS save where the game keeps them.
func _ds_options() -> void:
	var before := {}
	for m: String in CoreDsOptions.MODES:
		before[m] = SaveVault.load_save(m)
		SaveVault.store(m, SaveVault.blank())
	eq([UiSettings.num("dssound"), UiSettings.num("dsbuttons")], [0, 0], "a new save has Surround and the first layout")
	UiSettings.put("dssound", 2)
	UiSettings.put("dsbuttons", 1)
	for m: String in CoreDsOptions.MODES:
		var d := SaveVault.block(SaveVault.load_save(m), 17, 20)
		ok(d.size() == 20 and d.decode_u32(8) == 1 and d.decode_u32(12) == 0, "Headphones and the second layout are in the %s save" % m)
	eq([UiSettings.num("dssound"), UiSettings.num("dsbuttons")], [2, 1], "they are read back from the save")
	var b := SaveVault.load_save("vanilla")          # the original's own page has changed it
	var d := SaveVault.block(b, 17, 20)
	d.encode_u32(8, 2)
	SaveVault.put_block(b, 17, d)
	SaveVault.store("vanilla", b)
	eq(UiSettings.num("dssound"), 1, "Stereo from the original's page shows in ours")
	for m: String in before:
		if before[m].is_empty():
			DirAccess.remove_absolute(SaveVault.path(m))
		else:
			SaveVault.store(m, before[m])


func _header(code: String, size: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(size)
	for i in 4:
		b[0x0C + i] = code.unicode_at(i)
	b.encode_u16(0x15C, 0xCF56)
	return b


func _write(name: String, b: PackedByteArray) -> String:
	var p := UiSettings.path.get_base_dir() + "/" + name
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()
	return p


func _rom_files() -> void:
	eq(RomCheck.check("Z:/nothing here.nds").key, "rom.missing", "missing file")
	eq(RomCheck.check(_write("small.nds", "hello".to_utf8_buffer())).key, "rom.small", "tiny file")
	eq(RomCheck.check(_write("photo.nds", _noise(4096))).key, "rom.not_ds", "not a DS game")
	eq(RomCheck.check(_write("game.7z", _noise(4096))).key, "rom.archive", "packed file")
	eq(RomCheck.check(_write("empty.zip", _noise(4096))).key, "rom.archive", "zip without a game")
	var packed := OS.get_environment("VD_ROM_ZIP")
	if packed != "":
		eq(RomCheck.check(packed).key, "", "the game in a zip")
		eq(RomCheck.check(packed.get_base_dir()).key, "", "a folder with the zip in it")
		ok(not FirstStart._looks_like_wiiu(packed), "a zip with the DS game goes to step 1")
	eq(RomCheck.check_bytes(_header("ADME", 4096), "x").key, "rom.other", "another DS game")
	var eu := RomCheck.check_bytes(_header("A2DP", 4096), "x")
	ok(eu.key == "rom.region" and RomCheck.message(eu).contains("Europe"), "European version is named")
	eq(RomCheck.check_bytes(_header("A2DE", 4096), "x").key, "rom.small", "cut off USA version")
	var rom := OS.get_environment("VD_ROM")
	if rom != "":
		ok(RomCheck.check(rom).ok, "the real ROM is accepted")
		var b := FileAccess.get_file_as_bytes(rom)
		var z := ZIPPacker.new()
		z.open(UiSettings.path.get_base_dir() + "/game.zip")
		z.start_file("folder/game.nds")
		z.write_file(b)
		z.close_file()
		z.close()
		ok(RomCheck.check(UiSettings.path.get_base_dir() + "/game.zip").ok, "the real ROM inside a zip is accepted")
		DirAccess.remove_absolute(UiSettings.path.get_base_dir() + "/game.zip")
		b[0x1000000] = b[0x1000000] ^ 1
		eq(RomCheck.check_bytes(b, "x").key, "rom.changed", "one changed byte is noticed")
	for k: String in UiText.TABLES.en:
		if k.begins_with("rom."):
			ok(RomCheck.message({"key": k, "args": ["a", "b"].slice(0, UiText.t(k).count("%s"))}) != "", k)


func _noise(n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(n)
	for i in n:
		b[i] = (i * 37 + 11) & 255
	return b


## Another version of the DS game is put into the order of the USA version. Tried with the USA version itself under the other name: then
## everything has to be found, and to come out as it was.
func _rom_versions() -> void:
	eq(RomVersions.number("/ARCHIVE/menu/title/CHN/vs.bmg"), RomVersions.number("ARCHIVE/menu/title/USA/vs.bmg"), "the region folder does not count")
	ok(RomVersions.number("/BG_ncl/a.bin") != RomVersions.number("/BG_ncg/a.bin"), "other names have other numbers")
	var bytes := FileAccess.get_file_as_bytes(OS.get_environment("VD_ROM"))
	if bytes.is_empty(): return
	var usa := NdsRom.new()
	usa.open(bytes)
	var other := bytes.duplicate()
	other[0x0f] = 67                     # A2DC
	RomCheck.notes_path = UiSettings.path.get_base_dir() + "/rom.txt"
	var r := RomCheck.check_bytes(other, "ique.nds")
	ok(r.ok and r.get("from") == "A2DC" and FileAccess.file_exists(RomCheck.notes_path), "the Chinese version is taken, and what was found is written down")
	var got := NdsRom.new()
	eq(got.open(r.bytes), "", "the result is a DS game")
	ok(got.game_code == "A2DE" and RomVersions.is_made(r.bytes), "in the order of the USA version")
	other[0x0f] = 74                     # A2DJ, GitHub #34
	var j := RomCheck.check_bytes(other, "japan.nds")
	ok(j.ok and j.get("from") == "A2DJ" and j.from in RomVersions.UNTRIED and j.bytes.size() == r.bytes.size(), "the Japanese version is taken the same way, and the player hears that it is new")
	eq(RomVersions.number("/ARCHIVE/menu/title/JPN/vs.bmg"), RomVersions.number("/ARCHIVE/menu/title/USA/vs.bmg"), "its folders have the name of its region")
	eq(RomVersions.missing(bytes), 0, "the game has all its files")
	# The same game, copied by another program: without filler, with the start of the program in cipher, or both
	var bare := bytes.slice(0, 0x13a5720 + 0x88)
	var closed := bytes.duplicate()
	for i in range(0x4000, 0x4800): closed[i] = i * 31 & 255
	var both := closed.slice(0, 0x13a5720)
	for w: Array in [[bare, "without filler"], [closed, "in cipher"], [both, "without filler and in cipher"]]:
		var c := RomCheck.check_bytes(w[0], "x.nds")
		ok(c.ok and c.key == "" and c.bytes.size() == bytes.size(), "the game %s is the USA version" % w[1])
		ok(c.bytes.slice(0x4800, 0x13a5720) == bytes.slice(0x4800, 0x13a5720), "every part has its place")
		eq(RomVersions.same_game(c.bytes), RomVersions.same_game(bytes), "and may play with the others")
	var changed := bytes.duplicate()
	changed[0x1000000] ^= 1
	ok(RomVersions.same_game(changed) != RomVersions.same_game(bytes), "another game may not")
	# Co-op of two versions: texts may be others, a level may not
	var plays := RomVersions.same_play(bytes)
	eq(RomVersions.same_play(j.bytes), plays, "a Japanese game with the same levels may play along")
	ok(RomVersions.same_game(j.bytes) != RomVersions.same_game(bytes), "although it is another file")
	for w: Array in [["bmg", true], ["/course/A01_1.bin", false], ["/enemy/", false]]:
		var mod := bytes.duplicate()
		for p: String in usa._paths:
			if not (p.ends_with(w[0]) or p.contains(w[0])) or usa.get_file(p).size() < 64: continue
			mod[NdsRom.u32(mod, NdsRom.u32(mod, 0x48) + usa._paths[p] * 8) + 40] ^= 1
			break
		ok(mod != bytes and (RomVersions.same_play(mod) == plays) == w[1], "a change in %s: %s" % [w[0], "the same game" if w[1] else "another game"])
	eq(RomVersions.play_parts(bytes), RomVersions.USA_PLAY, "the numbers of the USA version are the known ones")
	# The real Japanese game was never here. A small difference in an enemy must not keep anybody out, other levels must
	for w: Array in [["/enemy/", true], ["/course/A01_1.bin", false]]:
		var japan: PackedByteArray = j.bytes.duplicate(); var inside := NdsRom.new(); inside.open(japan)
		for p: String in inside._paths:
			if not p.contains(w[0]) or inside.get_file(p).size() < 64: continue
			japan[NdsRom.u32(japan, NdsRom.u32(japan, 0x48) + inside._paths[p] * 8) + 40] ^= 1
			break
		ok(japan != j.bytes and (RomVersions.same_play(japan) == plays) == w[1], "a Japanese game with a change in %s: %s" % [w[0], "plays along" if w[1] else "does not"])
	# Another paint on a model is no other game
	for p: String in usa._paths:
		var model := usa.get_file(p)
		if not p.begins_with("/enemy/") or not p.ends_with(".nsbmd") or model.size() < 0x40 or model.decode_u16(0xe) < 2: continue
		var painted := bytes.duplicate()
		painted[NdsRom.u32(painted, NdsRom.u32(painted, 0x48) + usa._paths[p] * 8) + model.size() - 2] ^= 1
		eq(RomVersions.same_play(painted), plays, "another paint on %s is the same game" % p)
		break
	var long := other.duplicate(); var cut := other.slice(0, 0x13a5720)
	ok(RomCheck.check_bytes(long, "j.nds").bytes == RomCheck.check_bytes(cut, "j.nds").bytes, "the Japanese version comes out the same, however it was copied")
	# A copy that 1.0.97 kept in another form is put right once
	var kept_was := RomCheck.keep_path
	RomCheck.keep_path = UiSettings.path.get_base_dir() + "/kept2.nds"
	var old_way: PackedByteArray = RomVersions.to_usa(both).bytes
	var list_at := old_way.decode_u32(RomVersions.MARK + 4)
	eq(old_way.decode_u32(list_at + 4), RomVersions.MADE_ROW, "the first row says how it was made")
	old_way.encode_u32(list_at + 8, 2)
	var out_old := FileAccess.open(RomCheck.keep_path, FileAccess.WRITE)
	out_old.store_buffer(old_way)
	out_old.close()
	eq(RomVersions.made(RomCheck.keep_path), 2, "made by an older version")
	ok(RomCheck.mend(), "it is made once more")
	eq(RomVersions.same_game(FileAccess.get_file_as_bytes(RomCheck.keep_path)), RomVersions.USA_GAME, "and is the USA version now")
	ok(RomVersions.made(RomCheck.keep_path) == RomVersions.MADE and not RomCheck.mend(), "only once")
	DirAccess.remove_absolute(RomCheck.keep_path)
	RomCheck.keep_path = kept_was
	var mod := bytes.duplicate()         # some files have other names now, as in a mod with levels of its own
	var from := mod.decode_u32(0x40); var gone := 0
	for i in range(from + 64, from + mod.decode_u32(0x44) - 12):
		if mod.slice(i, i + 9).get_string_from_ascii() == "staffroll": mod[i] = 88; gone += 1
	ok(gone > 100 and RomVersions.missing(mod) == gone, "%d files are missed" % gone)
	var refused := RomCheck.check_bytes(mod, "mod.nds")
	ok(not refused.ok and refused.key == "rom.mod" and refused.bytes.is_empty(), "a mod with other files is not started, with words")
	var few := bytes.duplicate(); few[0x13a5000] ^= 1
	eq(RomCheck.check_bytes(few, "translated.nds").key, "rom.changed", "one that only has other contents can still be tried")
	other[0x0f] = 80                     # A2DP
	ok(not RomCheck.check_bytes(other, "europe.nds").ok, "the European one is not")
	other[0x0f] = 67
	ok(usa._paths.keys().all(func(p: String) -> bool: return got._paths.get(p, -1) == usa._paths[p] and got.get_file(p) == usa.get_file(p)), "all %d files have their number and content" % usa._paths.size())
	eq(RomStore._level_tables(got), RomStore._level_tables(usa), "the tables of level pictures say the same")
	eq(got.get_font(), usa.get_font(), "the font is found")
	var places: int = r.bytes.decode_u32(RomVersions.MARK + 4)
	eq(r.bytes.decode_u32(places), 47, "three archives, 42 pictures and the pieces of the title logo are found in the program, and it says which state made it")
	# The pieces of the title logo, out of the program: in this version they are those that were measured
	var kit := preload("res://scripts/port/menu/menu_kit.gd")
	var logo_kept: Dictionary = RomStore.files.duplicate()
	ok(not MenuLogo.in_stripes(kit._objs_image(range(6, kit.pieces().size()))), "the logo of the game is whole")
	var stripes := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	for y in 32: for x in 64: if x % 8 < 3: stripes.set_pixel(x, y, Color.WHITE)
	ok(MenuLogo.in_stripes(stripes) and not MenuLogo.in_stripes(Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)), "one in stripes is found, and nothing is no logo")
	RomStore.files = logo_kept
	eq(RomVersions.logo_objs(usa), kit.TITLE_OBJS, "the pieces of the title logo")
	eq(RomVersions.logo_objs(got), kit.TITLE_OBJS, "also in the new order")
	var pieces := RomVersions.logo(usa)
	var told := RomVersions._logo_row(pieces)
	for i in 9:
		var from_row := told.slice(told.decode_u32(i * 8), told.decode_u32(i * 8) + pieces[i][2].size())
		ok(from_row == pieces[i][2] and from_row.decode_u16(from_row.size() - 2) == 0xffff and [told.decode_s16(i * 8 + 4), told.decode_s16(i * 8 + 6)] == [pieces[i][0], pieces[i][1]], "the core gets them, %d" % i)
	var kept: Dictionary = RomStore.files
	RomStore.files = {}
	eq(kit.pieces(), kit.TITLE_OBJS, "without a word about it the logo is that of the USA")
	var others := kit.TITLE_OBJS.map(func(o: Array) -> Array: return [o[0] + 1] + o.slice(1))
	RomStore.files = {RomStore.LOGO_FILE: JSON.stringify(others).to_utf8_buffer()}
	eq(kit.pieces(), others, "another version says how its logo is cut")
	RomStore.files = kept
	other.resize(0x1000000)
	ok(not RomCheck.check_bytes(other, "cut.nds").ok, "a cut off one is not taken")
	# Texts and fonts in a folder with any name, and a font that is called otherwise
	var want := RomVersions.number("message/common/USA/font_a.NFTR")
	for folder in ["CHN", "china", "zh_cn", "IQUE"]: ok(want in RomVersions._elsewhere("message/common/%s/font_a.NFTR" % folder), "found in the folder " + folder)
	var order := PackedInt32Array([0, 1, -1, -1, -1, 5])
	RomVersions._same_kind(order, PackedStringArray(["a.bin", "b.bin", "x/words.bmg", "x/font_2.NFTR", "x/font_1.NFTR", "c.bin"]), RomVersions.KINDS.message, PackedStringArray(), "message")
	eq(order, PackedInt32Array([0, 1, 2, 4, 3, 5]), "texts and fonts are known by their kind")
	var folder := UiSettings.path.get_base_dir()
	FileAccess.open(folder + "/whole.nds", FileAccess.WRITE).store_buffer(r.bytes)
	ok(RomVersions.is_whole(folder + "/whole.nds") and RomVersions.fits(folder + "/whole.nds"), "a complete one is complete")
	var short: PackedByteArray = bytes.duplicate(); short.encode_u32(0x4c, short.decode_u32(0x4c) + 1061 * 8)
	FileAccess.open(folder + "/kept.nds", FileAccess.WRITE).store_buffer(short)
	ok(RomVersions.fits(OS.get_environment("VD_ROM")) and not RomVersions.fits(folder + "/kept.nds"), "a mod that an older version kept is asked about again")
	var broken: PackedByteArray = r.bytes.duplicate()
	for i in broken.decode_u32(places):
		if broken.decode_u32(places + 4 + i * 12) == 1:
			var pack := broken.decode_u32(places + 8 + i * 12)
			var row: int = pack + RomVersions._archive_names(broken.slice(pack, pack + broken.decode_u32(places + 12 + i * 12)))[1] + 3 * 8
			broken.encode_u32(row, 0); broken.encode_u32(row + 4, 0)
	FileAccess.open(folder + "/broken.nds", FileAccess.WRITE).store_buffer(broken)
	ok(not RomVersions.is_whole(folder + "/broken.nds"), "one without its font is not")
	_rom_archives(bytes, folder)


## The archives of the minigames call the folder of their region US, not USA. In the Japanese version 25 of their pictures were not found: cards and
## numbers of wrong tiles (reports of 30 Dec, GitHub #34). A copy that 1.0.95 has made repairs itself.
func _rom_archives(usa: PackedByteArray, folder: String) -> void:
	var archives := func(rom: PackedByteArray) -> Array:
		var fat := rom.decode_u32(0x48)
		return range(rom.decode_u32(0x4c) / 8).map(func(i: int) -> int: return rom.decode_u32(fat + i * 8)).filter(func(a: int) -> bool: return rom.slice(a, a + 4).get_string_from_ascii() == "NARC")
	var japan := usa.duplicate(); var renamed := 0
	for a: int in archives.call(japan):
		var names: int = a + 16 + japan.decode_u32(a + 20)
		var at := japan.find(0x82, names)
		while at >= 0 and at < names + japan.decode_u32(names + 4):
			if japan[at + 1] == 85 and japan[at + 2] == 83: japan[at + 1] = 74; japan[at + 2] = 80; renamed += 1
			at = japan.find(0x82, at + 1)
	ok(renamed > 10, "%d archives have a folder JP" % renamed)
	japan[0x0f] = 74
	var r := RomCheck.check_bytes(japan, "japan.nds")
	ok(r.ok and not "is not there" in FileAccess.get_file_as_string(RomCheck.notes_path), "nothing is missing in its archives")
	var was := RomVersions.restored(r.bytes)
	was[0x0f] = 74
	ok(was.slice(0, 0x13a5720) == japan.slice(0, 0x13a5720), "the game as it was can be made again from the copy")
	ok(RomVersions.restored(usa).is_empty() and RomVersions.restored(PackedByteArray()).is_empty(), "nothing is done with one that was not made")
	var old: PackedByteArray = r.bytes.duplicate()
	var places := old.decode_u32(RomVersions.MARK + 4)
	eq(old.decode_u32(places + 4), RomVersions.MADE_ROW, "the state is in the first row")
	old.encode_u32(places + 8, 1)
	var keep := RomCheck.keep_path
	RomCheck.keep_path = folder + "/old.nds"
	FileAccess.open(RomCheck.keep_path, FileAccess.WRITE).store_buffer(old)
	ok(RomVersions.is_whole(RomCheck.keep_path) and RomCheck.mend() and FileAccess.get_file_as_bytes(RomCheck.keep_path) == r.bytes, "an older copy with all pictures only gets the form that all have")
	for i in old.decode_u32(0x4c) / 8:   # it wrote them behind the game, one picture of each is empty
		var row := old.decode_u32(0x48) + i * 8; var a := old.decode_u32(row)
		if old.slice(a, a + 4).get_string_from_ascii() != "NARC": continue
		var pack := old.slice(a, old.decode_u32(row + 4))
		pack.encode_u32(32, pack.decode_u32(28))
		old.encode_u32(row, old.size()); old.encode_u32(row + 4, old.size() + pack.size()); old.append_array(pack)
	FileAccess.open(RomCheck.keep_path, FileAccess.WRITE).store_buffer(old)
	ok(not RomVersions.is_whole(RomCheck.keep_path), "one with empty pictures does not")
	ok(RomCheck.mend(), "it repairs itself")
	ok(FileAccess.get_file_as_bytes(RomCheck.keep_path) == r.bytes, "and is the same as a new one")
	RomCheck.keep_path = keep


## Every word is there in Chinese, too, with the same places for numbers and names, and long lines are broken between the signs.
func _chinese() -> void:
	var rx := RegEx.create_from_string("%[sd%]")
	for k: String in UiText.TABLES.en:
		ok(UiTextZh.TABLE.has(k), "Chinese for " + k)
		var a := rx.search_all(UiText.TABLES.en[k]).map(func(m: RegExMatch) -> String: return m.get_string())
		eq(rx.search_all(UiTextZh.TABLE.get(k, "")).map(func(m: RegExMatch) -> String: return m.get_string()), a, "the same places in " + k)
	for k: String in UiTextZh.TABLE: ok(UiText.TABLES.en.has(k), "no Chinese word is left over: " + k)
	UiText.choose(2)
	MenuDraw.other_language()
	eq([UiText.t("yes"), UiText.language], ["是", "zh"], "Chinese can be chosen")
	for k in ["start.wiiu.body", "opt.mic.help", "online.clip.host", "start.control"]:
		for line in MenuDraw.lines_of(UiText.t(k), 0.42, 700.0):
			ok(MenuDraw.text_w(line, 0.42) <= 730.0, "a line fits (%s)" % k)
			ok(line == "" or not line[0] in "，。！？、：；）”", "no line begins with a comma (%s)" % k)
		eq("".join(MenuDraw.lines_of(UiText.t(k), 0.42, 700.0)).replace(" ", ""), UiText.t(k).replace("\n", "").replace(" ", ""), "nothing is lost (%s)" % k)
	UiText.choose(1)
	MenuDraw.other_language()
	eq(UiText.t("yes"), "Yes", "and English again")


## The same for Spanish, whose letters all lie in the fonts of the menus.
func _spanish() -> void:
	var rx := RegEx.create_from_string("%[sd%]")
	for k: String in UiText.TABLES.en:
		ok(UiTextEs.TABLE.has(k), "Spanish for " + k)
		var a := rx.search_all(UiText.TABLES.en[k]).map(func(m: RegExMatch) -> String: return m.get_string())
		var s: String = UiTextEs.TABLE.get(k, "")
		eq(rx.search_all(s).map(func(m: RegExMatch) -> String: return m.get_string()), a, "the same places in " + k)
		if k == "opt.lang.zh": continue
		for i in s.length(): ok(s.unicode_at(i) == 10 or MenuDraw.font().has_char(s.unicode_at(i)), "the menu font has '%s' (%s)" % [s[i], k])
	for k: String in UiTextEs.TABLE: ok(UiText.TABLES.en.has(k), "no Spanish word is left over: " + k)
	for k: String in UiTextZh.CORE: ok(UiTextEs.CORE.has(k), "Spanish for the line: " + k)
	UiText.choose(3)
	MenuDraw.other_language()
	eq([UiText.t("yes"), UiText.language, tr("Later")], ["Sí", "es", "Más tarde"], "Spanish can be chosen")
	UiText.choose(1)
	MenuDraw.other_language()
	eq([UiText.t("yes"), tr("Later")], ["Yes", "Later"], "and English again")


## What the DS keeps at a fixed place of its screen, in the 3D styles.
func _fixed_pictures() -> void:
	const C := HdSprites.Col
	var s := PackedInt32Array(); s.resize(C.SIZE * 3)
	for i in 3:
		var o := i * C.SIZE
		s[o + C.KIND] = [3, 18, 40][i]; s[o + C.FLAGS] = [1, 1, 0][i]; s[o + C.W] = 8; s[o + C.H] = 8; s[o + C.BOX_W] = 8; s[o + C.BOX_H] = 8
		s[o + C.X] = 100 * 4096; s[o + C.Y] = 40 * 4096; s[o + C.PIXELS] = 0
	var dots := PackedByteArray(); dots.resize(256); dots.fill(255)
	var over := HudOver.new()
	over.size = Vector2(1920, 1080)
	over.on = true
	over.take({"w_sprite": s, "w_sprite_key": PackedInt64Array([1, 2, 3]), "w_sprite_pixels": dots})
	ok(over.busy(), "the goal text is shown")
	var used: Rect2i = over._canvas.get_used_rect()
	eq(used, Rect2i(Vector2i(100, 40) + HudOver.AT, Vector2i(8, 8)), "only that one, in its place: no coins and time, nothing of the level")
	over.take({"w_sprite": s.slice(0, C.SIZE), "w_sprite_key": PackedInt64Array([1])})
	ok(not over.busy(), "and it goes away again")
	over.take({"w_sprite": s, "w_sprite_key": PackedInt64Array([1, 2, 3]), "w_sprite_pixels": dots})
	over.on = false
	over.take({})
	ok(not over.busy(), "nothing in the DS styles")
	over.free()


## Original in widescreen with both screens: nothing overlaps, nothing sticks out, whole dots where they fit.
func _wide_both() -> void:
	for v in [Vector2(1280, 720), Vector2(1280, 800), Vector2(1920, 1080), Vector2(1920, 1200), Vector2(2560, 1440), Vector2(3840, 2160), Vector2(1024, 768), Vector2(800, 600), Vector2(3440, 1440)]:
		for scaling in 3:
			var p := PlayView.plan_strip(v, Vector2(342, 192), 342.0, scaling)
			var all := Rect2(Vector2.ZERO, v)
			ok(all.encloses(p.main) and all.grow(1.0).encloses(p.strip), "both are on the screen, %s" % v)
			ok(p.strip.position.y >= p.main.end.y - 1.0, "the lower one is below the upper one, %s" % v)
			ok(p.main.size.y >= v.y * 0.6, "the level is large, %s: %s" % [v, p.main])
			ok(absf(p.main.size.x / p.main.size.y - 342.0 / 192.0) < 0.02, "and not stretched")


func _own_cameras() -> void:
	_fake_input()
	fake.names = ["Xbox Controller"]
	await _make(Vector2i(1920, 1080), "level")
	app.leave_game()
	UiSettings.put("who", 2)
	app.show_only(MainMenu.at_state(MainMenu.S.PLAYER))
	await frames(2)
	_menu().sel = 1; _menu().own_cameras = false; _menu()._build()
	key(KEY_DOWN)
	ok(_menu().own_cameras and _menu().sel == 1, "down: a camera for each of two")
	key(KEY_ENTER)
	key(KEY_ENTER)
	key(KEY_ENTER)
	await _hold_frames()
	eq([game.opened, UiSettings.num("who")], [[UiSettings.num("file"), CorePlayer.OWN_CAMERAS], CorePlayer.OWN_CAMERAS], "the file starts with two cameras")
	app.leave_game()
	app.show_only(MainMenu.at_state(MainMenu.S.PLAYER))
	await frames(2)
	eq([_menu().sel, _menu().own_cameras], [1, true], "and the page remembers it")
	key(KEY_DOWN)
	ok(not _menu().own_cameras, "once more: one picture for both")
	UiSettings.put("who", 0)


## The game's own pause menu in the 3D styles.
func _stop_menu() -> void:
	await _make(Vector2i(1920, 1080), "level")
	var hud: HudView = app.view.hud
	var said := func(page: Array) -> Array:
		hud.st.page = page
		var d := MenuDraw.recorder(1.0)
		hud._pause(d, Vector2(1280, 720))
		return d.texts.map(func(t: Dictionary) -> String: return t.text)
	eq(said.call([0, 0, 1, 0]), ["Continue", "Return to Map", "Options", "Quit"], "the list")
	eq(said.call([1, 1, 1, 1]), ["Return to the map?", "Yes", "No"], "the question for the map")
	eq(said.call([3, 3, 1, 1]), ["Quit the game?", "Yes", "No"], "and the one for leaving")
	eq(said.call([2, 2, 1, 1]), [], "the options are on the lower screen")


func _saves() -> void:
	var b := UiTestSaves.sample()
	var s := SaveVault.summary(b)
	ok(s[0].used and s[0].world == 3 and s[0].stars == 14 and s[0].lives == 5, "file 1 is read")
	ok(not s[2].used, "an unwritten file counts as new")
	eq(SaveVault.block(b, 2, 584).size(), 584, "block found")
	b[0x100 + 40] ^= 0xFF       # first half damaged, the second must take over, as in the game
	ok(SaveVault.summary(b)[0].used, "the second copy is used when the first is damaged")
	b[SaveVault.HALF + 0x100 + 40] ^= 0xFF
	ok(not SaveVault.summary(b)[0].used, "both copies damaged")
	var good := UiTestSaves.sample()
	var padded := good.duplicate()
	padded.resize(0x80000)
	var tail := good.duplicate()
	tail.append_array("|<-- extra -->|".to_ascii_buffer())
	for f in [good, padded, tail]:
		eq(SaveVault.import_from("vanilla", _write("in.sav", f)), "save.imported", "import of %d bytes" % f.size())
		eq(SaveVault.load_save("vanilla"), good, "the 8 KB save is kept exactly")
	# what other programs put around it: DeSmuME and DraStic 122 bytes behind, RetroArch nothing or up to 1 MB, Action Replay 500 bytes before
	var desmume := padded.duplicate(); desmume.append_array("|<--Snip above here to create a raw sav by excluding this DeSmuME savedata footer:".to_ascii_buffer()); desmume.append_array(_noise(24)); desmume.append_array("|-DESMUME SAVE-|".to_ascii_buffer())
	var retro := good.duplicate(); retro.resize(0x100000)
	var replay := "ARDS000000000001".to_ascii_buffer(); replay.append_array(_noise(484)); replay.append_array(padded)
	for one: Array in [["a.dsv", desmume], ["a.srm", retro], ["a.duc", replay], ["a.SAV", good]]:
		eq(SaveVault.erase("vanilla"), "save.erased", "empty before " + one[0])
		eq(SaveVault.import_from("vanilla", _write(one[0], one[1])), "save.imported", "import of " + one[0])
		eq(SaveVault.load_save("vanilla"), good, one[0] + " is the same save")
		ok(one[0].get_extension().to_lower() in SaveVault.ENDS, "the file window shows " + one[0])
	eq(SaveVault.import_from("vanilla", _write("bad.sav", _noise(8192))), "save.bad", "a strange file is refused")
	var broken := good.duplicate()
	for n in [2, 7, 12]:
		for half in [0, SaveVault.HALF]:
			broken[half + n * 0x80 + 60] ^= 1
	eq(SaveVault.import_from("vanilla", _write("broken.sav", broken)), "save.broken", "a damaged save is refused")
	eq(SaveVault.load_save("vanilla"), good, "refused files change nothing")
	eq(SaveVault.erase("vanilla"), "save.erased", "erase")
	ok(SaveVault.is_blank(SaveVault.load_save("vanilla")), "erased")
	eq(SaveVault.undo("vanilla"), "save.undone", "undo")
	eq(SaveVault.load_save("vanilla"), good, "undo brings it back")
	eq(SaveVault.export_to("deluxe", "x.sav"), "save.empty", "nothing to export in the other mode")
	var out := UiSettings.path.get_base_dir() + "/out"
	eq(SaveVault.export_to("vanilla", out), "save.exported", "export")
	eq(FileAccess.get_file_as_bytes(out + ".sav"), good, "exported file is the same save")
	ok(SaveVault.load_save("deluxe").is_empty(), "Vanilla and Deluxe saves are separate")


func _state() -> void:
	var s := GameState.new()
	s.update({})
	ok(s.scene == "none" and s.lives == 0, "an empty dictionary is fine")
	s.update({"scene": 5, "lives": "x", "coins": null, "star_coins": 3, "players": [], "worlds": {}, "progress": "a"})
	ok(s.lives == 0 and s.progress == 0.0, "wrong types are ignored")
	var d := {"scene": "level", "world": 3, "level": "3-A", "lives": 250, "coins": 7, "score": 123, "time": 1200, "star_coins": [false, true, false],
		"players": [{"reserve": 0, "alive": true}], "progress": 1.7}
	s.update(d)
	ok(s.world == 3 and s.node == 9 and s.lives == 99 and s.time == 999 and s.progress == 1.0, "values are read and limited")
	for n in [["1-4", 4], ["tower", 13], ["8-castle2", 22], ["B", 10]]:
		d.level = n[0]
		s.update(d)
		eq(s.node, n[1], "course name " + n[0])
	var raw := GameState.new()
	raw.update({"scene": "level", "kind": 3, "turn": 100, "world": 0, "level": 1, "time": 1228800, "players": [{"x": 0}]})
	ok(raw.world == 1 and raw.time == 300 and raw.node == -1 and not raw.knows("reserve"), "the core's own numbers are understood")
	var peer := GameState.new()
	peer.me = 2
	var race := {"scene": "level", "together": 4, "progress": 0.1,
		"players": [{"slot": 0, "progress": 0.1}, {"slot": 2, "progress": 0.7}, {"slot": 3, "progress": 0.5}]}
	peer.update(race)
	eq(peer.progress, 0.7, "player three tracks their own marker even when player two is absent")
	race.players[1].progress = -1
	peer.update(race)
	eq(peer.progress, 0.7, "off the path, keep the local player's last place")
	race.players[1].erase("progress")
	peer.update(race)
	eq(peer.progress, 0.1, "older cores still supply the shared progress value")
	d.players[0].reserve = 3
	d.star_coins = [true, true, false]
	d.lives = 251
	var ev := s.update(d)
	ok(ev.has("star0") and ev.has("item_new") and not ev.has("star1"), "changes are reported once: %s" % [ev])
	d.players[0].reserve = 0
	eq(s.update(d), ["item_used"] as Array[String], "item used")
	eq(s.update(d), [] as Array[String], "nothing changed")
	# Mario vs. Luigi: tries and the line of the lower screen (GitHub #56)
	s.update(d.merged({"battle": [3, 7, 10], "tries": [2, 3], "track": [1024, 2048, -1, 4096]}))
	eq([Array(s.tries), Array(s.track)], [[2, 3], [0.25, 0.5, -1.0, 1.0]], "tries and places of both, no Big Star, one that lies around")
	s.update(d.merged({"battle": [3, 7, 10], "tries": [99, 99], "track": [-1, 9000, 0]}))
	eq([Array(s.tries), Array(s.track)], [[], [0.25, 1.0, 0.0]], "tries without end are not shown, and who is off the course keeps his place")
	s.update(d.merged({"tries": [2, 3], "track": [1, 2, 3]}))
	ok(s.tries.is_empty() and s.track.is_empty(), "nothing of it in a course")


func _nav_repeat() -> void:
	for fps in [30, 60, 144, 1000]:
		var n := UiNav.new()
		var e := InputEventJoypadButton.new()
		e.button_index = JOY_BUTTON_DPAD_DOWN
		e.pressed = true
		var count := n.event(e).size()
		for i in fps:
			count += n.tick(1.0 / fps).size()
		ok(count >= 8 and count <= 9, "held for a second at %d FPS gives %d steps" % [fps, count])
		e = e.duplicate()
		e.pressed = false
		n.event(e)
		ok(n.tick(1.0).is_empty() and not n.anything_held(), "stops when let go")
	var n := UiNav.new()
	eq(n.feed_bits(1), [&"accept"] as Array[StringName], "DS button bits work as menu input")
	eq(n.feed_bits(1), [] as Array[StringName], "held bits do not repeat accept")
	n.feed_bits(0)
	ok(not n.anything_held(), "bits released")
	var m := InputEventJoypadMotion.new()
	m.axis = JOY_AXIS_LEFT_Y
	m.axis_value = 0.9
	eq(n.event(m), [&"down"] as Array[StringName], "stick works")
	m = m.duplicate()
	m.axis_value = 0.45
	eq(n.event(m), [] as Array[StringName], "stick wobble does not repeat")
	for k in [["Nintendo Switch Pro Controller", "nintendo"], ["DualSense Wireless Controller", "playstation"], ["Xbox Series Controller", "xbox"], ["mayflash GameCube Adapter", "nintendo"]]:
		eq(UiNav.pad_kind(k[0]), k[1], k[0])


## Placing of the two pictures, for every size, layout and option.
func _plans() -> void:
	for v: Vector2i in SIZES:
		for layout in 4:
			for scaling in 3:
				for touch in 4:
					for both in [false, true]:
						for main in [Vector2(256, 192), Vector2(342, 192), Vector2(426, 240)]:
							var p := PlayView.plan(v, main, Vector2(256, 192), layout, scaling, touch, both, both)
							var n := "%s layout %d scale %d touch %d both %s main %s" % [v, layout, scaling, touch, both, main]
							var all := Rect2(Vector2.ZERO, v)
							ok(all.encloses(p.main), "main inside: %s %s" % [n, p.main])
							ok(p.main.has_area(), "main visible: " + n)
							if both or layout > 0:
								ok(all.encloses(p.sub) and p.sub.has_area(), "bottom inside: %s %s" % [n, p.sub])
								ok(not p.main.intersects(p.sub), "pictures apart: " + n)
							if scaling == 0 and (main.x <= 256.0 or layout > 0 or both):
								ok(is_equal_approx(fmod(p.main.size.x / main.x, 1.0), 0.0), "whole pixels: " + n)
							ok(absf(p.main.size.x / p.main.size.y - main.x / main.y) < 0.02, "shape kept: " + n)
							if p.hud == "side":
								ok(p.main.position.x >= HudView.SIDE * HudView.unit(p.area.size, "side", p.gap) - 1.0, "room beside the picture: " + n)
							elif p.hud == "over":
								eq(p.area, p.main, "the HUD stays on the picture: " + n)


# --- Screens ------------------------------------------------------------------------------------

## Everything can be reached with the keyboard, a controller and the mouse, and there is always something chosen.
func _walk() -> void:
	await _make(Vector2i(1280, 720))
	SaveVault.store("vanilla", UiTestSaves.sample())
	for name: String in ["first_start", "wrong_file", "changed_file", "ask", "tell", "blocked", "scanner", "alone", "crash", "pause"]:
		for with_pad in [true, false]:
			var s := _open(name)
			await frames(1)
			ok(s.focused() != null and s.can_focus(s.focused()), name + " starts with a focus")
			var seen := {s.focused().id: true}
			var steps := [[JOY_BUTTON_DPAD_DOWN, KEY_DOWN], [JOY_BUTTON_DPAD_UP, KEY_UP], [JOY_BUTTON_DPAD_LEFT, KEY_LEFT], [JOY_BUTTON_DPAD_RIGHT, KEY_RIGHT]]
			var r := 12345
			for n in 200:
				r = (r * 1103515245 + 12345) & 0x7fffffff
				var d: Array = steps[(r >> 16) % 4]
				if with_pad:
					pad(d[0])
				else:
					key(d[1])
				if not ok(s.focused() != null and s.can_focus(s.focused()), "%s keeps its focus" % name):
					break
				seen[s.focused().id] = true
			for i in s.items:
				if s.can_focus(i):
					ok(seen.has(i.id), "%s: %s reached with %s" % [name, i.id, "the controller" if with_pad else "the keyboard"])
		var s := _open(name)
		await frames(1)
		for i in s.items.size():
			if s.can_focus(s.items[i]):
				mouse_to(centre(s.items[i]) + Vector2(1, 1))
				eq(s.focus, i, "%s: mouse focuses %s" % [name, s.items[i].id])
		mouse_to(Vector2(2, 700))
		ok(s.focused() != null, "leaving all buttons with the mouse keeps the focus")
	# The main menu: a round trip with the controller alone
	_open("title")
	pad(JOY_BUTTON_A)
	eq(_menu().state, MainMenu.S.GAME, "any press on the title opens Select a Game")
	for n in MainMenu.MODES.size():
		eq(_menu().sel, n, "down goes through the modes")
		pad(JOY_BUTTON_DPAD_DOWN)
	eq(_menu().sel, 0, "and around")
	pad(JOY_BUTTON_A)
	eq(_menu().state, MainMenu.S.FILES, "Mario Game opens the files")
	pad(JOY_BUTTON_DPAD_LEFT)
	eq(_menu().sel, 2, "files go around too")
	pad(JOY_BUTTON_DPAD_RIGHT)
	pad(JOY_BUTTON_A)
	eq(_menu().state, MainMenu.S.PLAYER, "a file asks how many play")
	pad(JOY_BUTTON_A)
	eq([_menu().state, _menu().crew()], [MainMenu.S.WHO, 1], "one: then who he is")
	pad(JOY_BUTTON_DPAD_RIGHT)
	eq(_menu().sel, 1, "Luigi")
	pad(JOY_BUTTON_DPAD_RIGHT)
	eq(_menu().sel, 2, "alone as the Yellow Toad, too")
	for i in 2: pad(JOY_BUTTON_DPAD_RIGHT)
	eq(_menu().sel, 0, "four of them, and around")
	pad(JOY_BUTTON_B)
	for i in 2: pad(JOY_BUTTON_DPAD_RIGHT)
	pad(JOY_BUTTON_A)
	eq(_menu().crew(), 3, "three")
	for i in 2: pad(JOY_BUTTON_DPAD_RIGHT)
	pad(JOY_BUTTON_A)
	eq([_menu().picked, _menu().sel], [[2] as Array[int], 0], "the first one is the Yellow Toad, the next one chooses")
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_A)
	eq(_menu().picked.size(), 1, "nobody can take what is taken")
	pad(JOY_BUTTON_B)
	eq([_menu().state, _menu().picked.size(), _menu().sel], [MainMenu.S.WHO, 0, 2], "back: the first one chooses again")
	pad(JOY_BUTTON_B)
	eq(_menu().state, MainMenu.S.PLAYER, "and back to the number")
	pad(JOY_BUTTON_B)
	eq(_menu().state, MainMenu.S.FILES, "Back to the files")
	pad(JOY_BUTTON_B)
	eq(_menu().state, MainMenu.S.GAME, "Back to the modes")
	pad(JOY_BUTTON_B)
	eq(_menu().state, MainMenu.S.TITLE, "Back to the title")
	pad(JOY_BUTTON_B)
	ok(app.top() is AskScreen, "Back on the title asks before quitting")
	eq(app.top().focused().id, "choice1", "with No chosen")
	for t in MainMenu.CATS.size():
		var m := _open("options%d" % t) as MainMenu
		var ids := {}
		var count := m._rows_of(t).size()
		for n in count:
			ids[m.row] = true
			key(KEY_DOWN)
		eq(ids.size(), count, "all rows of %s with down" % MainMenu.CATS[t][0])
		eq(m.row, 0, "and around")
		pad(JOY_BUTTON_RIGHT_SHOULDER)
		eq(m.cat, (t + 1) % MainMenu.CATS.size(), "the shoulder button opens the next category")
	# The mouse on every moving part of every state: hovering chooses, and nothing breaks
	for name: String in SCREENS.slice(0, SCREENS.find("look") + 1):
		var m := _open(name) as MainMenu
		await frames(1)
		for n in m.pieces.size():
			if n >= m.pieces.size() or not (m.pieces[n].hover as Callable).is_valid():
				continue
			mouse_to((m.pieces[n].r as Rect2).get_center() * m.k)
			ok(app.top() == m, name + ": hovering stays on the screen")
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_DOWN
		e.pressed = true
		send(e)
	# The list of the options stands still under the pointer, only the wheel and the arrows move it
	var more := UiSettings.num("more")
	UiSettings.put("more", 1)
	var o := _open("options0") as MainMenu
	await frames(1)
	var count_o := o._rows_of(o.cat).size()
	var line := func(n: int) -> Vector2: return Vector2(o._list_x() + 80.0, MainMenu.BAND + 4 + n * 56 + 30) * o.k
	ok(count_o > MainMenu.ROWS + 4, "a long list")
	for n in [0, 5, 4, 5, 3, 5]:
		mouse_to(line.call(n))
		await frames(1)
		eq([o._top_row(count_o), o.row], [0, n], "the pointer on line %d chooses it, the list stays" % n)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	for n in 2: send(wheel)
	eq([o._top_row(count_o), o.row], [2, 7], "the wheel moves the list, the line under the pointer is chosen")
	mouse_to(line.call(0))
	await frames(1)
	eq([o._top_row(count_o), o.row], [2, 2], "and it stands there")
	for n in 40: send(wheel)
	eq(o._top_row(count_o), count_o - MainMenu.ROWS, "down to its end")
	key(KEY_UP)
	eq(o._top_row(count_o), clampi(o.row - 2, 0, count_o - MainMenu.ROWS), "with keys it follows the chosen row")
	UiSettings.put("more", more)
	var g := _open("game") as MainMenu
	click((g.pieces[4].r as Rect2).get_center() * g.k)
	eq(_menu().state, MainMenu.S.OPTIONS, "one click on Options opens it")
	click((_menu().pieces[-1].r as Rect2).get_center() * _menu().k)
	eq(_menu().state, MainMenu.S.GAME, "a click on Back goes back")


## No text or button leaves the screen, nothing overlaps, and no text is too small to read.
func _mobile_controls() -> void:
	var problems := preload("res://scripts/ui/tests/handheld_checks.gd").check()
	ok(problems.is_empty(), "split display and touch controls " + str(problems))
	var pad := UiApp.TouchControls.new()
	var devices := [Vector2(2670, 1878), Vector2(2034, 1398), Vector2(2556, 1179), Vector2(2340, 1080), Vector2(2048, 1536)]
	for device: Vector2 in devices:
		for screen in [device, Vector2(device.y, device.x)]:
			var size := Vector2(screen) / 2.0
			var usable := Rect2(Vector2(73, 90), Vector2(screen) - Vector2(132, 148))
			var area := UiApp.TouchControls.safe_bounds(screen, size, usable)
			eq(area, Rect2(usable.position * 0.5, usable.size * 0.5), "safe area scales to viewport")
			pad.size = area.size
			pad.reflow()
			pad.set_active(true)
			var p := pad.points
			for key in p:
				if key == "r": continue
				var radius := pad.radius * (2.6 if key == "stick" else 0.94)
				ok(Rect2(Vector2.ZERO, area.size).grow(-radius).has_point(p[key]), "safe " + key)
			pad.feed(0, p.stick + Vector2.RIGHT * pad.radius, true, false)
			pad.feed(2, p.Y, true, false)
			pad.feed(4, p.A, true, false)
			eq(CoreInput.shared().touch_bits, 16 | 2048 | 1, "touch run, right, jump")
			pad.feed(0, p.stick + Vector2(-1, -1) * pad.radius, true, true)
			pad.feed(4, p.A, false, false)
			eq(CoreInput.shared().touch_bits, 32 | 64 | 2048, "drag diagonal and release jump")
			pad.reflow()
			eq(CoreInput.shared().touch_bits, 0, "rotation clears touch")
			for key in UiApp.TouchControls.BUTTONS:
				pad.feed(9, p[key], true, false)
				eq(pad.bits, UiApp.TouchControls.BUTTONS[key], "touch button " + key)
				pad.feed(9, p[key], false, false)
			pad.set_active(false)
			for layout in [0, 1, 2]:
				var plan := PlayView.plan(area.size, Vector2(256,192), Vector2(256,192), layout, 1, 2 if size.y > size.x else 1, true, false)
				var inside := Rect2(Vector2.ZERO, area.size).grow(1)
				ok(inside.encloses(plan.main) and inside.encloses(plan.sub) and not plan.main.intersects(plan.sub), "both screens fit %s" % str(size))
	pad.free()
	for row in [["Lossless Adapter", CoreNames.GC_PAD, "nintendo"], ["MAYFLASH Adapter", CoreNames.GC_PAD, "nintendo"],
		["Nintendo Switch 2 Pro Controller", CoreNames.SWITCH, "nintendo"], ["Joy-Con 2 (L)", CoreNames.SWITCH, "nintendo"],
		["DualShock 4", CoreNames.PLAYSTATION, "playstation"], ["DualSense Wireless Controller", CoreNames.PLAYSTATION, "playstation"],
		["Xbox Wireless Controller", CoreNames.XBOX, "xbox"], ["8BitDo XInput", CoreNames.XBOX, "xbox"],
		["8BitDo Ultimate Wireless Controller", CoreNames.GENERIC, "xbox"], ["8BitDo Switch", CoreNames.SWITCH, "nintendo"]]:
		eq([CoreNames.kind_of(row[0], 0, 0), UiNav.pad_kind(row[0])], [row[1], row[2]], row[0])
	eq(CoreNames.kind_of("Adapter", 0x057e, 0x0337), CoreNames.GC_PAD, "native GameCube adapter")
	eq(CoreNames.kind_of("Controller", 0x0079, 0x1844), CoreNames.GC_PAD, "Mayflash PC mode")
	await frames(1)


func _layout() -> void:
	for v: Vector2i in SIZES:
		await _make(v)
		SaveVault.store("vanilla", UiTestSaves.sample())
		for own in [false, true]:
			var keep := RomStore.files
			if own:
				RomStore.files = {}
			for name: String in (["first_start", "wrong_file", "changed_file"] if own else SCREENS):
				var s := _open(name)
				s.now = 99.0
				var n := "%s %s%s" % [name, v, " without ROM" if own else ""]
				ok(s.V.x >= 1279.9 and s.V.y >= 719.9, "%s has %s units" % [n, s.V])
				if s is MainMenu:
					for i in {"game": 5, "files": 3, "player": 4, "who": 2, "online": 4, "look": 6}.get(name, 1):
						s._hover(i)
						s.now += 9.0
						_check_screen(s, "%s, choice %d" % [n, i])
					if name.begins_with("options") or name == "remap":
						for i in (s.controls_page.rows() if name == "remap" else s._rows_of(s.cat)).size():
							s.row = i
							s._build()
							s.now += 9.0
							_check_screen(s, "%s, row %d" % [n, i])
				else:
					_check_screen(s, n)
			RomStore.files = keep


func _campaign_menu() -> void:
	var original := CampaignPack.folder
	var installed := original + "_menu"
	var icon := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	HudView.LocalItems._tex["newer/hammer"] = icon
	eq(HudView.hammer_for(3, true, UiStyles.DELUXE), icon, "optional Hammer reserve in enhanced Newer")
	for style_id in [UiStyles.ORIGINAL, UiStyles.WIDE, UiStyles.NEW_UI, UiStyles.HYBRID, UiStyles.WIIU, UiStyles.DELUXE]:
		eq(HudView.hammer_for(3, false, style_id), null, "original shell unchanged")
		eq(HudView.hammer_for(2, true, style_id), null, "flower unchanged")
		if style_id != UiStyles.DELUXE: eq(HudView.hammer_for(3, true, style_id), null, "use campaign graphics")
	HudView.LocalItems._tex.erase("newer/hammer")
	var blob := OS.get_environment("VD_CAMPAIGN")
	if blob != "":
		CampaignPack.folder = installed
		var base := RomCheck.keep_path
		RomCheck.keep_path = OS.get_environment("VD_ROM")
		var staged := CampaignPack.stage(blob)
		RomCheck.keep_path = base
		ok(staged.ok, staged.message)
	eq(UiText.t("mode.vanilla"), "Original", "default uses original rules")
	eq(UiText.t("mode.deluxe"), "Extra Power-Ups", "rules and graphics have distinct names")
	eq(UiText.t("style.deluxe"), "Deluxe", "the name of the renderer stays")
	for has_pack in ([false, true] if blob != "" else [false]):
		CampaignPack.folder = installed if has_pack else original
		for v: Vector2i in SIZES:
			await _make(v)
			var f := FakeProvider.new()
			app.make_providers = func(): return [f]
			var m := _open("files") as MainMenu
			var n := 3 if has_pack else 2
			var current := UiStyles.now()
			eq(m.game, 0, "install does not change the default")
			for i in n:
				m._choose_game(i)
				m.now += 10
				_check_screen(m, "file selector %s %d %s" % [v, i, has_pack])
				var display := MenuDraw.recorder(m.k)
				m.draw_with(display)
				var labels := display.texts.map(func(t): return t.text)
				for j in MainMenu.GAMES.size():
					eq(labels.count(UiText.t("mode." + MainMenu.GAMES[j])), int(j < n), "one tab per installed choice")
				ok(not labels.has("Deluxe"), "a graphics name never appears as a save mode")
				eq(UiStyles.now(), current, "selecting a save never changes graphics")
			m.nav(&"tab_next")
			eq(m.game, 0, "tab wraps to original")
			m = _open("online") as MainMenu
			var o := m.online
			o._press(2)
			for i in n:
				o._set_option(1, i)
				o._set_option(2, 2)
				o._set_option(3, 1)
				m.now += 10
				_check_screen(m, "online settings %s %d %s" % [v, i, has_pack])
				eq(CampaignPack.mode_of(o._settings()), MainMenu.GAMES[i], "host campaign")
				eq(o.file, 2, "camera leaves save alone")
			o.back()
			eq([o._campaign(), o.file, o.own_camera], ["vanilla", 0, false], "cancel restores choices")
			o._press(2)
			o.nav(&"down")
			o.nav(&"left")
			o.nav(&"accept")
			o.nav(&"right")
			o.nav(&"accept")
			o.nav(&"right")
			o.nav(&"accept")
			o.nav(&"accept")
			eq([o.page, o._campaign(), o.file, o.own_camera], [MenuOnline.Page.HOME, MainMenu.GAMES[n - 1], 1, true], "controller commits independent choices")
			m.now += 10
			_check_screen(m, "host overview %s %s" % [v, has_pack])
			if has_pack:
				app._launch_campaign(false)
				eq([_menu().game, _menu().state], [2, MainMenu.S.FILES], "install to play")
				app._launch_campaign(true)
				eq(_menu().online._campaign(), "newer_ds", "install to online")
	CampaignPack.folder = original


func _check_screen(s: UiScreen, n: String) -> void:
	var all := Rect2(Vector2.ZERO, s.V)
	var list := s.items.filter(func(i: UiItem) -> bool: return i.rect.has_area())
	for a in list.size():
		ok(all.encloses(list[a].rect), "%s: %s inside the screen %s" % [n, list[a].id, list[a].rect])
		for b in range(a + 1, list.size()):
			ok(not list[a].rect.intersects(list[b].rect), "%s: %s and %s overlap" % [n, list[a].id, list[b].id])
	var d := MenuDraw.recorder(s.k)
	s.draw_with(d)
	ok(d.texts.size() > 0, n + " has text")
	var room := (9.0 if MenuDraw.skin == "wiiu" else 5.0) * s.k      # between two buttons one always sees what is behind them
	for a in d.buttons.size():
		for b in range(a + 1, d.buttons.size()): ok(not d.buttons[a].grow(room).intersects(d.buttons[b]), "%s: room between the buttons %s and %s" % [n, d.buttons[a], d.buttons[b]])
	_check_texts(d, Rect2(Vector2.ZERO, s.size), n)


func _check_texts(d: MenuDraw, all: Rect2, n: String) -> void:
	for t in d.texts:
		ok(all.grow(1).encloses(t.px), "%s: text '%s' leaves the screen %s" % [n, t.text, t.px])
		ok(t.scale >= 0.21, "%s: text '%s' is too small, %.2f" % [n, t.text, t.scale])
	for a in d.texts.size():
		for b in range(a + 1, d.texts.size()):
			ok(not (d.texts[a].px as Rect2).grow(-1).intersects((d.texts[b].px as Rect2).grow(-1)), "%s: '%s' and '%s' overlap" % [n, d.texts[a].text, d.texts[b].text])


func _hud_layout() -> void:
	for v: Vector2i in SIZES:
		for wide in [false, true]:
			for scene in ["level", "map"]:
				await _make(v, scene, wide)
				for pick in ([-1, 3] if scene == "map" else [-1]):
					var h := app.view.hud
					h.picking = pick
					h.now += 9.0
					var d := MenuDraw.recorder(1.0)
					h.draw_with(d)
					var n := "%s %s%s %s" % [v, scene, " wide" if wide else "", h.how]
					ok(h.areas.size() > 0, n + " has clickable places")
					if scene == "level":
						ok(d.texts.any(func(t): return t.text == "287") == wide, n + ": time is shown once, by the picture or by the HUD")
					if not wide and float(v.x) / v.y > 1.65:
						eq(h.how, "side", n + ": a DS picture on a wide screen has the HUD beside it")
					_check_texts(d, h.area, n)
					var main: Rect2 = app.view.place.main
					if h.how == "side" and pick < 0:
						for t in d.texts:
							ok(not main.grow(HudView.AIR * h.d_unit() * 0.9).intersects(t.px), "%s: '%s' covers the picture %s" % [n, t.text, t.px])
						for name in h.areas:
							ok(not main.grow(-1).intersects(h.areas[name]), "%s: %s covers the picture" % [n, name])
					for name in h.areas:
						ok(Rect2(Vector2.ZERO, v).encloses(h.areas[name]), "%s: place %s inside %s" % [n, name, h.areas[name]])


## Players of the campaign together, as the core tells them (core/platform/sys_state.cpp).
static func _players(n: int) -> Array:
	return range(n).map(func(i: int) -> Dictionary: return {"slot": i, "x": i * 65536, "y": 0, "power": i, "reserve": i + 1, "character": i & 1, "box_kind": 0, "ready": true,
		"look": maxi(0, i - 1), "facing": 0, "animation": 0, "plays": i != 2, "returns": i == 2})


## Two, three and four in one picture: lives once with everybody's face, a box for each with his item, and nothing on top of anything.
func _hud_together() -> void:
	_fake_input()
	fake.names = ["Xbox Controller", "PS5 Controller", "Xbox Controller"]
	for v: Vector2i in SIZES:
		for wide in [false, true]:
			await _make(v, "level", wide)
			for n in [2, 3, 4]:
				CoreInput.shared().party = n
				game.d.players = _players(n)
				game.d.together = n
				await frames(2)
				var h := app.view.hud
				h.now += 9.0
				var what := "%s%s %s, %d players" % [v, " wide" if wide else "", h.how, n]
				eq(app.view.st.crew.map(func(q: Dictionary) -> Array: return [q.slot, q.character, q.look, q.reserve, q.mine]), range(n).map(func(i: int) -> Array: return [i, i & 1, maxi(0, i - 1), i + 1, i]), what + ": who is shown")
				var d := MenuDraw.recorder(1.0)
				h.draw_with(d)
				_check_texts(d, h.area, what)
				eq(d.texts.filter(func(t: Dictionary) -> bool: return t.text in ["x05", "05"]).size(), 1, what + ": the lives stand there once")
				_check_boxes(h, n, Rect2(Vector2.ZERO, v), what)
				if h.how == "side":
					for a: String in h.areas: ok(not (app.view.place.main as Rect2).grow(-1).intersects(h.areas[a]), "%s: %s covers the picture" % [what, a])
				for t: Dictionary in d.texts:          # the names of the buttons stand below the boxes, everything else beside them
					for a: String in h.areas: ok(not (h.areas[a] as Rect2).grow(-2).intersects((t.px as Rect2).grow(-2)), "%s: '%s' lies on %s" % [what, t.text, a])
				# The display of the style Original Widescreen: at least 256 dots wide, as wide as the window allows
				var p := v.y / 192.0
				var area := Rect2(Vector2.ZERO, Vector2(clampf(v.x, 256.0 * p, 448.0 * p), v.y))
				h.areas.clear()
				HudDs.level(MenuDraw.recorder(1.0), area, p, h)
				_check_boxes(h, n, area, what + ", DS")
				if n > 2:
					ok(h.areas["item"].position.x / p > 58.0 + (n - 1) * HudDs._face_step(area, p, n), what + ", DS: the boxes are right of the lives")
					ok(h.areas["item%d" % n].end.x < area.end.x - 66.0 * p, what + ", DS: and left of the Star Coins")
					if wide: continue
					for layout in [1, 2, 3]:                # both screens: the boxes stand beside them
						UiSettings.put("layout", layout)
						await frames(2)
						h.draw_with(MenuDraw.recorder(1.0))
						_check_boxes(h, n, Rect2(Vector2.ZERO, v), "%s, screens %d" % [what, layout])
						for a: String in h.areas: ok(not (h.areas[a] as Rect2).intersects(app.view.place.main) and not (h.areas[a] as Rect2).intersects(app.view.place.sub), "%s, screens %d: %s covers a screen" % [what, layout, a])
					UiSettings.put("layout", 0)
	CoreInput.shared().party = 1


func _check_boxes(h: HudView, n: int, all: Rect2, what: String) -> void:
	var boxes: Array = range(n).map(func(i: int) -> Rect2: return h.areas.get("item" if i == 0 else "item%d" % (i + 1), Rect2()))
	for i in n:
		ok(boxes[i].has_area() and all.encloses(boxes[i]), "%s: box %d inside: %s" % [what, i + 1, boxes[i]])
		for k in i: ok(not boxes[i].intersects(boxes[k]), "%s: boxes %d and %d overlap" % [what, i + 1, k + 1])


# --- Flows --------------------------------------------------------------------------------------

## Record just the two drawing paths and their geometry; the ordinary text/layout recorder
## is still used so the two styles can be compared without a window or game assets.
class PortraitTrace extends MenuDraw:
	var imported: Array[Dictionary] = []
	var normal: Array[Dictionary] = []
	func image(t: Texture2D, r: Rect2, mod := Color.WHITE) -> void:
		imported.append({"texture": t, "rect": r, "mod": mod})
	func icon(name: String, at: Vector2, h: float, mod := Color.WHITE, squeeze := 1.0) -> void:
		normal.append({"name": name, "at": at, "height": h, "mod": mod})
		super(name, at, h, mod, squeeze)


func _hybrid_portraits() -> void:
	await _make(Vector2i(1280, 720), "level", true)
	var before := WiiUFiles.root()
	var root := UiSettings.path.get_base_dir().path_join("synthetic_portraits")
	DirAccess.make_dir_recursive_absolute(root.path_join(WiiUFiles.ACTORS))
	DirAccess.make_dir_recursive_absolute(root.path_join("menu"))
	var names := ["hud_face0", "hud_face1", "hud_face_toad1", "hud_face_toad2"]
	for i in names.size():
		var img := Image.create_empty(8 + i, 9, false, Image.FORMAT_RGBA8)
		img.fill(Color.from_hsv(float(i) / 4.0, 0.9, 0.8))
		eq(img.save_png(root.path_join("menu").path_join(names[i] + ".png")), OK, "synthetic portrait written")
	WiiUFiles.use(root)
	MenuSkinWiiu.refresh()
	UiStyles.use(UiStyles.NEW_UI)
	for i in names.size():
		ok(HudView.hybrid_face(i & 1, maxi(0, i - 1)) == null, "New UI never uses the imported portrait path")
	CoreInput.shared().party = 4
	game.d.players = _players(4)
	game.d.together = 4
	await frames(2)
	var h := app.view.hud
	h.now += 9.0
	var normal := PortraitTrace.new()
	normal.record = true
	h.draw_with(normal)
	var areas := h.areas.duplicate()
	var face_names := [PlayerLook.FACES[0], PlayerLook.FACES[1], PlayerLook.TOADS[0], PlayerLook.TOADS[1]]
	var old_faces := normal.normal.filter(func(v: Dictionary) -> bool: return v.name in face_names)
	eq(old_faces.size(), 9, "four lives, the course marker and four reserve portraits use existing face icons")
	UiStyles.use(UiStyles.HYBRID)
	for i in names.size():
		var t := HudView.hybrid_face(i & 1, maxi(0, i - 1))
		ok(t != null and t == MenuSkinWiiu.pic(names[i]), "Hybrid uses the correct imported character portrait")
	var hybrid := PortraitTrace.new()
	hybrid.record = true
	h.draw_with(hybrid)
	eq(h.areas.keys(), areas.keys(), "Hybrid keeps a clickable area for each reserve")
	var stable := func(t: Dictionary) -> bool: return t.text in ["x05", "287", "00000000"]
	var original_text := normal.texts.filter(stable)
	var new_text := hybrid.texts.filter(stable)
	eq(new_text.map(func(t): return t.text), original_text.map(func(t): return t.text), "lives, timer and score values are unchanged")
	for i in mini(new_text.size(), original_text.size()):
		var prev: Rect2 = original_text[i].px
		var next: Rect2 = new_text[i].px
		ok(absf(next.position.y - prev.position.y + (16.0-HudView.HYBRID_TOP)*hybrid.k)<0.01, "Hybrid top-aligned text moves up only")
		eq(next.position.x,prev.position.x,"counter horizontal placement unchanged")
		eq(next.size,prev.size,"counter text size unchanged")
	eq(hybrid.imported.size(), old_faces.size(), "every player portrait is replaced")
	# Life portraits retain exactly their old position, size and dimming. The four reserve
	# portraits are compact badges, and the progress marker stays in its own place.
	for i in mini(4, hybrid.imported.size()):
		var pic: Dictionary = hybrid.imported[i]
		var old: Dictionary = old_faces[i]
		eq(pic.rect.get_center(), old.at - Vector2(0,16.0-HudView.HYBRID_TOP), "life portrait stays aligned with the raised timer")
		eq(pic.rect.size.y, old.height, "life portrait height unchanged")
		eq(pic.mod, old.mod, "portrait tint and dimming unchanged")
		eq(pic.texture, MenuSkinWiiu.pic(names[i]), "portrait remains attached to the right player")
	if hybrid.imported.size() == 9:
		for i in 4:
			eq(hybrid.imported[4 + i].texture, MenuSkinWiiu.pic(names[i]), "reserve badge belongs to its player")
		eq(hybrid.imported[8].rect.get_center(), old_faces[4].at, "progress marker stays in place")
	# Missing only one face leaves that character's usual icon, without affecting the others.
	DirAccess.remove_absolute(root.path_join("menu/hud_face_toad2.png"))
	MenuSkinWiiu.refresh()
	var missing := PortraitTrace.new()
	missing.record = true
	h.draw_with(missing)
	ok(missing.normal.any(func(v): return v.name == PlayerLook.TOADS[1]), "missing Blue Toad portrait falls back")
	ok(missing.imported.size() < hybrid.imported.size() and missing.imported.size() > 0, "only the missing portrait falls back")
	# The other visual modes retain the regular icon logic.
	for mode in [UiStyles.ORIGINAL, UiStyles.WIDE, UiStyles.WIIU, UiStyles.DELUXE, UiStyles.NEW_UI]:
		UiSettings.values.look = mode
		ok(HudView.hybrid_face(0, 0) == null, UiStyles.IDS[mode] + " does not enter the Hybrid portrait path")
	UiSettings.values.look = UiStyles.NEW_UI
	UiStyles.dress()
	if before != "": WiiUFiles.use(before)
	else: WiiUFiles._no_note()
	MenuSkinWiiu.refresh()
	CoreInput.shared().party = 1


## Optional real import smoke test: use the same existing menu atlas and
## metadata as Wii U mode, and keep the UI/clickable places unmodified.
func _hybrid_fonts() -> void:
	await _make(Vector2i(1280, 720), "level", true)
	var before := WiiUFiles.root()
	var root := UiSettings.path.get_base_dir().path_join("hud_fonts")
	var menu := root.path_join("menu")
	DirAccess.make_dir_recursive_absolute(root.path_join(WiiUFiles.ACTORS))
	DirAccess.make_dir_recursive_absolute(menu)
	var provided := OS.get_environment("VD_WIIU_MENU")
	var files := ["menu.json", "font_number.png", "font_title.png", "font_text.png"]
	for file in files:
		if FileAccess.file_exists(menu.path_join(file)): DirAccess.remove_absolute(menu.path_join(file))
	WiiUFiles.use(root)
	MenuSkinWiiu.refresh()
	UiStyles.use(UiStyles.HYBRID)
	await frames(2)
	var h := app.view.hud
	h.now += 9.0
	var old := PortraitTrace.new()
	old.record = true
	h.draw_with(old)
	var geometry := h.parts.duplicate()
	var hits := h.areas.duplicate()
	eq(HudView.hybrid_font("287", "number"), "", "an old import falls back safely")
	if provided.is_empty():
		# Minimal test-only atlases use distinct widths and intentionally omit
		# characters that are not supported by the Western game fonts.
		var fonts := {}
		for font in ["number", "title", "text"]:
			var letters := {}
			var chars := "\u00d70123456789" if font == "number" else "World-0123456789" if font == "title" else "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-\u00d7 "
			for c in chars: letters[str(c.unicode_at(0))] = [0, 0, 0, 24]
			fonts[font] = {"letters": letters, "cell": [92, 104] if font == "number" else [48, 60], "size": [128, 128], "cap": [999, 0] if font == "number" else [16, 45]}
			var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
			img.fill(Color.WHITE)
			eq(img.save_png(menu.path_join("font_" + font + ".png")), OK, "write a test font")
		var out := FileAccess.open(menu.path_join("menu.json"), FileAccess.WRITE)
		out.store_string(JSON.stringify({"fonts": fonts}))
		out.close()
	else:
		for file in files: eq(DirAccess.copy_absolute(provided.path_join(file), menu.path_join(file)), OK, "use the supplied imported font")
	MenuSkinWiiu.refresh()
	eq(HudView.hybrid_font("\u00d705", "number"), "number", "the genuine multiplication sign is present in the HUD number face")
	eq(HudView.hybrid_font("287", "number"), "number", "timer uses the number face")
	eq(HudView.hybrid_font("World 1-1", "title"), "title", "world name uses the title face")
	eq(HudView.hybrid_font("X", "title"), "text", "alternate imported face handles letters the title lacks")
	eq(HudView.hybrid_font("\u4e16\u754c", "title"), "", "unsupported characters retain their normal font")
	var trace := PortraitTrace.new()
	trace.record = true
	h.draw_with(trace)
	for label in ["x05", "x27", "287", "00041350", "World 1-1"]:
		var first := old.texts.filter(func(q): return q.text == label)
		var next := trace.texts.filter(func(q): return q.text == label.replace("x", "\u00d7"))
		if not ok(first.size() == 1 and next.size() == 1, label + " remains visible exactly once"): continue
		var a: Rect2 = first[0].px
		var b: Rect2 = next[0].px
		ok(absf(a.get_center().y - b.get_center().y) < 0.01, label + " retains its baseline")
		ok(b.size.x > 0 and b.size.x <= a.size.x + 0.01, label + " fits its existing space")
		if label in ["287", "00041350"]: ok(absf(a.end.x - b.end.x) < 0.01, label + " remains right aligned")
		else: ok(absf(a.position.x - b.position.x) < 0.01, label + " remains left aligned")
	eq(h.parts, geometry, "all movable HUD positions preserved")
	eq(h.areas, hits, "all reserve hitboxes preserved")
	var fallback := PortraitTrace.new()
	fallback.record = true
	h._hud_text(fallback, "\u4e16\u754c", Vector2(40, 40), 0.4, MenuDraw.WHITE2, 0, 100.0, "title")
	eq(fallback.texts[0].text, "\u4e16\u754c", "unsupported localised label is still drawn, not blank")
	# The normal renderer for the other visual modes must never enter this
	# path. Pause/menu hints call MenuDraw directly even when Hybrid is active.
	for mode in [UiStyles.ORIGINAL, UiStyles.WIDE, UiStyles.WIIU, UiStyles.DELUXE, UiStyles.NEW_UI]:
		UiSettings.values.look = mode
		eq(HudView.hybrid_font("287", "number"), "", "only Hybrid substitutes the font")
	UiStyles.use(UiStyles.HYBRID)
	game.show_scene("map")
	await frames(2)
	trace = PortraitTrace.new()
	trace.record = true
	h.draw_with(trace)
	ok(trace.texts.any(func(q): return q.text == "\u00d705"), "world map lives use Wii U multiplication glyph")
	ok(trace.texts.any(func(q): return q.text == "\u00d714"), "world map Star Coin count uses Wii U number face")
	ok(trace.texts.any(func(q): return q.text.begins_with("World")), "world map name remains visible")
	UiStyles.use(UiStyles.NEW_UI)
	if before != "": WiiUFiles.use(before)
	else: WiiUFiles._no_note()
	MenuSkinWiiu.refresh()


## Imported coin and timer assets are a texture-only change. Keep all numeric
## text, HUD part placements, and clickable reserves exactly as before.
func _hybrid_counters() -> void:
	await _make(Vector2i(1280, 720), "level", true)
	var before := WiiUFiles.root()
	var root := UiSettings.path.get_base_dir().path_join("counter_icons")
	var menu := root.path_join("menu")
	DirAccess.make_dir_recursive_absolute(root.path_join(WiiUFiles.ACTORS))
	DirAccess.make_dir_recursive_absolute(menu)
	var names := ["hud_coin", "hud_clock"]
	var originals := ["im_coin_01", "im_timer_00"]
	for name in names:
		if FileAccess.file_exists(menu.path_join(name + ".png")): DirAccess.remove_absolute(menu.path_join(name + ".png"))
	WiiUFiles.use(root)
	MenuSkinWiiu.refresh()
	UiStyles.use(UiStyles.HYBRID)
	await frames(2)
	var h := app.view.hud
	h.now += 9.0
	var old := PortraitTrace.new()
	old.record = true
	h.draw_with(old)
	var geometry := h.parts.duplicate()
	var hits := h.areas.duplicate()
	var tags: Array[Dictionary] = []
	for name in originals:
		var matching := old.normal.filter(func(q): return q.name == name)
		if not ok(matching.size() == 1, name + " retains its existing fallback"): continue
		tags.append(matching[0])
	if tags.size() == 2:
		# Run with synthetic, distinct assets by default. Optionally verify the very
		# same draw path using a player's own extracted menu PNGs.
		var provided := OS.get_environment("VD_WIIU_MENU")
		for ix in names.size():
			var file := menu.path_join(names[ix] + ".png")
			if provided != "":
				eq(DirAccess.copy_absolute(provided.path_join(names[ix] + ".png"), file), OK, "copy a supplied imported HUD asset into the fixture")
			else:
				var img := Image.create_empty(36 + 4 * ix, 36 + 4 * ix, false, Image.FORMAT_RGBA8)
				img.fill(Color.GOLD if ix == 0 else Color.SKY_BLUE)
				eq(img.save_png(file), OK, "make a synthetic counter icon")
			MenuSkinWiiu.refresh()
			var trace := PortraitTrace.new()
			trace.record = true
			h.draw_with(trace)
			for j in names.size():
				var tex := MenuSkinWiiu.pic(names[j])
				var matching := trace.imported.filter(func(q): return q.texture == tex)
				if j <= ix:
					ok(tex != null and matching.size() == 1, names[j] + " uses the imported texture, once")
					if matching.size() == 1:
						eq(matching[0].rect.get_center(), tags[j].at, "counter centre is unchanged")
						eq(matching[0].rect.size, Vector2.ONE * tags[j].height, "counter dimensions stay square")
					ok(not trace.normal.any(func(q): return q.name == originals[j]), "no second copy of the fallback icon")
				else:
					ok(trace.normal.any(func(q): return q.name == originals[j]), "missing texture falls back independently")
			eq(trace.texts, old.texts, "counter text and its geometry are unchanged")
			eq(h.parts, geometry, "movable HUD positions are unchanged")
			eq(h.areas, hits, "reserve hitboxes are unchanged")
		UiStyles.use(UiStyles.NEW_UI)
		var normal := PortraitTrace.new()
		h.draw_with(normal)
		for j in names.size():
			ok(normal.normal.any(func(q): return q.name == originals[j]), "New UI does not use the Hybrid counter substitution")
			ok(not normal.imported.any(func(q): return q.texture == MenuSkinWiiu.pic(names[j])), "New UI does not draw the Hybrid texture")
	UiStyles.use(UiStyles.NEW_UI)
	if before != "": WiiUFiles.use(before)
	else: WiiUFiles._no_note()
	MenuSkinWiiu.refresh()


func _hybrid_course_bar() -> void:
	_fake_input()
	await _make(Vector2i(1280, 720), "level", true)
	UiStyles.use(UiStyles.HYBRID)
	await frames(3)
	var h := app.view.hud
	h.draw_with(MenuDraw.recorder(1.0))
	ok(h.parts.has("road") and h.areas.has("item"), "Hybrid starts with its course bar and usable item")
	fake.down["0 a3"] = 0.70
	await frames(3)
	eq(UiSettings.num("hudshow"),0,"small downward movement does not toggle")
	fake.down["0 a3"] = 0.9
	await frames(3)
	h.draw_with(MenuDraw.recorder(1.0))
	eq(UiSettings.num("hudshow"),1,"one downward engagement hides only the course bar")
	ok(not h.parts.has("road") and h.areas.has("item") and h.parts.has("coins"), "only the bar leaves the HUD")
	eq(game.touches.size(),0,"tilting down does not use a stored item")
	var kept := FileAccess.get_file_as_string(UiSettings.path)
	UiSettings.load_file()
	eq(UiSettings.num("hudshow"),1,"shortcut immediately persists to settings and survives reload")
	await frames(8)
	eq(UiSettings.num("hudshow"),1,"holding the stick cannot repeat")
	fake.down["0 a3"] = 0.50
	await frames(2)
	fake.down["0 a3"] = 0.9
	await frames(2)
	eq(UiSettings.num("hudshow"),1,"hysteresis resists drift between thresholds")
	eq(FileAccess.get_file_as_string(UiSettings.path),kept,"held stick does not rewrite the settings")
	fake.down.clear()
	await frames(2)
	fake.down["0 a3"] = 0.9
	await frames(3)
	h.draw_with(MenuDraw.recorder(1.0))
	ok(UiSettings.num("hudshow") == 0 and h.parts.has("road"),"release and tilt again restores the course bar")
	fake.down.clear()
	await frames(2)
	app.open_menu()
	fake.down["0 a3"] = 0.9
	await frames(3)
	eq(UiSettings.num("hudshow"),0,"the shortcut does nothing in a menu")
	app.resume()
	await frames(4)
	eq(UiSettings.num("hudshow"),0,"holding the stick when the menu closes never toggles")
	fake.down.clear()
	await frames(3)
	var device: CoreDevice = CoreInput.shared().devices[1]
	device.profile.bind("r", 1,"a3+")
	fake.down["0 a3"] = 0.9
	await frames(3)
	eq(UiSettings.num("hudshow"),0,"tilt bound to another action is not stolen by the HUD")
	ok(device.action_pressed("r"),"the custom gameplay binding still works")
	device.profile.reset()
	device.profile.save()
	fake.down.clear()
	await frames(2)
	UiSettings.put("hudshow",2)
	fake.down["0 a3"] = 0.9
	await frames(3)
	eq(UiSettings.num("hudshow"),2,"Only the Picture remains a deliberate setting")
	fake.down.clear()
	await frames(2)
	UiSettings.put("hudshow",0)
	game.show_scene("map")
	await frames(3)
	fake.down["0 a3"] = 0.9
	await frames(3)
	eq(UiSettings.num("hudshow"),0,"map navigation never changes the course bar setting")
	game.show_scene("level")
	await frames(3)
	eq(UiSettings.num("hudshow"),0,"a held direction entering a course never toggles")
	fake.down.clear()
	await frames(2)
	await extra(JOY_BUTTON_RIGHT_STICK)
	ok(game.touches.has(HudView.ITEM_SPOT),"right-stick click still uses the stored item")
	eq(UiSettings.num("hudshow"),0,"right-stick click never changes the course bar")
	UiStyles.use(UiStyles.NEW_UI)
	await frames(2)
	fake.down["0 a3"] = 0.9
	await frames(3)
	eq(UiSettings.num("hudshow"),0,"the shortcut is Hybrid-only")
	fake.down.clear()
	await frames(2)


func _hybrid_render_resolution() -> void:
	await _make(Vector2i(1280, 720), "level")
	var old_render := UiSettings.num("render")
	var old_dlss := CoreOptions.upscale()
	UiStyles.use(UiStyles.DELUXE)
	CoreOptions.set_upscale(2)  # a remembered Deluxe DLSS setting must not grey out Hybrid
	CoreOptions.set_deluxe_share(60)
	UiStyles.use(UiStyles.HYBRID)
	app.open_menu()
	app.push(MainMenu.options())
	var r := _row("render")
	ok(r.on, "Hybrid can change the normal Render Resolution row even with remembered Deluxe DLSS")
	eq(r.words.size(), UiSettings.SHARES.size(), "Hybrid exposes all current resolution presets")
	eq(UiSettings.SHARES[r.value], 60, "Hybrid inherits the Deluxe resolution already selected")
	eq(_menu()._all_rows(0).filter(func(item: Dictionary): return item.id == "render").size(), 1, "one common Render Resolution row")
	for i in UiSettings.SHARES.size():
		key(KEY_RIGHT)
		var index: int = posmod(int(r.value) + i + 1, UiSettings.SHARES.size())
		eq(UiSettings.num("render"), index, "the options row selects %d percent (0 = auto)" % UiSettings.SHARES[index])
		if index == 0:
			ok(CoreOptions.fits_itself(), "Automatic shares Deluxe's fit setting")
		else:
			eq(CoreOptions.deluxe_share(), UiSettings.SHARES[index], "Hybrid writes the existing renderer percentage")
			eq(HybridView.model_target_size(Vector2i(1280,720)), Vector2i(Vector2(1280,720) * (UiSettings.SHARES[index] / 100.0)), "the model layer uses the selected shared percentage")
	_menu().back()
	app.resume()
	UiSettings.put("render", UiSettings.SHARES.find(150))
	CoreOptions.read_file()
	eq(CoreOptions.deluxe_share(), 150, "Hybrid supersampling survives reloading the shared options file")
	eq(CoreOptions.upscale(), 2, "Hybrid did not alter the DLSS preference")
	UiStyles.use(UiStyles.DELUXE)
	app.open_menu()
	app.push(MainMenu.options())
	var deluxe_row := _row("render")
	eq(UiSettings.SHARES[deluxe_row.value], 150, "Deluxe reads the Hybrid choice")
	ok(not deluxe_row.on, "Deluxe still disables the row with actual DLSS")
	CoreOptions.set_upscale(0)
	ok(_row("render").on,"Deluxe can change resolution when DLSS is off")
	UiSettings.put("render", UiSettings.SHARES.find(75))
	_menu().back()
	app.resume()
	UiStyles.use(UiStyles.HYBRID)
	eq(HybridView.model_target_size(Vector2i(1280,720)), Vector2i(960,540), "the new Deluxe value takes effect in Hybrid")
	UiSettings.put("render", 0)
	var quality := CoreOptions.deluxe_quality()
	var fit := GfxFit.new()
	CoreOptions.fit({"deluxe_share": 100})
	fit._easier(30.0, true)
	eq(CoreOptions.deluxe_share(), 60, "Hybrid Automatic adapts the actual shared percentage")
	fit._easier(60.0, true)
	eq(CoreOptions.deluxe_share(), GfxFit.LEAST, "Hybrid Automatic never goes lower than the shared minimum")
	fit._easier(60.0, true)
	eq([CoreOptions.graphics(), UiStyles.now(), CoreOptions.deluxe_quality(), CoreOptions.fits_itself()], [CoreOptions.Graphics.CLASSIC, UiStyles.HYBRID, quality, true], "Hybrid Automatic preserves style, lighting quality and the automatic setting at minimum")
	UiStyles.use(UiStyles.NEW_UI)
	app.open_menu()
	app.push(MainMenu.options())
	ok(not _row("render").on, "Original + New UI still disables Render Resolution")
	app.resume()
	CoreOptions.set_upscale(old_dlss)
	UiSettings.put("render", old_render)


## The exact native group is hidden only if the corresponding replacement was made.
func _hybrid_objects() -> void:
	for id in [34,35,41,45,104,105,106]:
		ok(HybridView.is_coin_tile(id),"normal collectible tile is a coin")
	for id in [0,1,24,48,64,80]:
		ok(not HybridView.is_coin_tile(id),"unrelated or unsupported tile stays DS")
	eq(HybridView.is_coin_tile(HdFeed._switched(80,1)),true,"P-switch brick becomes a coin")
	eq(HybridView.is_coin_tile(HdFeed._switched(34,1)),false,"P-switch coin becomes a brick")
	eq(HybridView.coin_tile(HdFeed._switched(36,1)),"x:coin_blue","blue switch coin uses its real model")
	eq(HybridView.coin_tile(HdFeed._switched(36,0)),"","unactivated blue coin stays native")
	eq(HybridView.coin_tile(1),"","collected/empty tile never leaves a model or mask")
	eq(HybridView.coin_sprite(["coin",16,0,0,Color(0.79,0.62,0.11),16,16,"green"]),"x:coin","gold OAM coin is not mistaken for green")
	eq(HybridView.coin_sprite(["coin",16,0,0,Color(0.75,0.15,0.15),16,16,"red"]),"x:coin_red","red coin uses its real model")
	eq(HybridView.coin_sprite(["coin",16,0,0,Color(0.10,0.40,0.80),16,16,"green"]),"x:coin_blue","blue coin sprite uses its real model")
	eq(HybridView.coin_sprite(["item",0,0,0,Color.RED,16,16,"red"]),"","red mushroom never matches a coin")
	var lib := preload("res://scripts/core/hd/wii/library.gd")
	for key: String in lib.Table.HYBRID_MODELS:
		var extra: Dictionary = lib.entry("h:"+key)
		ok(extra.get("hybrid_strict",false) and extra.get("ds","")==key,"exact imported Hybrid model uses original DS geometry")
		ok(not lib.entry(key).has("hybrid_strict"),"original model table unaffected")
	eq(HybridView.prop_sprite(0xf2,Rect2i(0,0,16,16),0.9),"h:switch_question","unpressed switch uses its actual model")
	eq(HybridView.prop_sprite(0xf4,Rect2i(0,0,16,6),1.0),"h:switch_p","pressed switch keeps native height")
	eq(HybridView.prop_sprite(0xf6,Rect2i(0,0,16,16),0.9),"h:switch_mark","mark switch has its own model")
	eq(HybridView.prop_sprite(0xf3,Rect2i(0,0,16,16),1.0),"","hidden full brick is not replaced by a switch")
	eq(HybridView.prop_sprite(0x79,Rect2i(0,0,24,24),0.8),"h:W_yougan","native Lava Bubble uses its exact model")
	eq(HybridView.prop_sprite(0x79,Rect2i(0,0,8,8),0.8),"","tiny effect never gets a Lava Bubble model")
	var data := PackedByteArray()
	data.resize(256+96)
	data.encode_u32(36,1); data.encode_u32(40,256)
	var offset := 256
	data.encode_s32(offset+8,16); data.encode_s32(offset+12,16)
	data.encode_s32(offset+16,42*4096); data.encode_s32(offset+20,55*4096)
	data.encode_s32(offset+32,32); data.encode_s32(offset+36,32)
	data.encode_u32(offset+40,2); data.encode_u32(offset+44,1)
	data.encode_u32(offset+84,19)
	var raw := PackedInt32Array()
	raw.resize(HdSprites.Col.SIZE)
	raw[HdSprites.Col.OBJECT] = 19; raw[HdSprites.Col.FLAGS] = HdSprites.Flag.AFFINE
	raw[HdSprites.Col.X] = 42*4096; raw[HdSprites.Col.Y] = 55*4096
	raw[HdSprites.Col.W] = 16; raw[HdSprites.Col.H] = 16
	raw[HdSprites.Col.BOX_W] = 32; raw[HdSprites.Col.BOX_H] = 32
	raw[HdSprites.Col.PRIORITY] = 1
	eq(HybridView.sprite_group(data,raw,0),offset,"an actual affine bounce resolves to its Classic quad")
	data.encode_u32(offset+84,0); raw[HdSprites.Col.OBJECT] = 0
	eq(HybridView.sprite_group(data,raw,0),offset,"unowned but exact native coin/brick quad is safe")
	data.encode_s32(offset+8,32)
	eq(HybridView.sprite_group(data,raw,0),-1,"merged quad stays untouched")
	data.encode_s32(offset+8,16); raw[HdSprites.Col.FLAGS] |= HdSprites.Flag.SCREEN
	eq(HybridView.sprite_group(data,raw,0),-1,"screen/HUD sprite cannot be hidden")
	var card := Image.create_empty(256,192,false,Image.FORMAT_RGBA8)
	card.fill(Color.BLACK)
	card.fill_rect(Rect2i(97,106,18,20),Color(0.7,0.2,0.1))
	card.fill_rect(Rect2i(119,110,8,8),Color(0.5,0.5,0.5))
	card.fill_rect(Rect2i(49,65,150,12),Color.YELLOW)
	var face := Image.create_empty(48,48,false,Image.FORMAT_RGBA8)
	face.fill(Color.GREEN)
	var made := RunnerSource.hybrid_card_image(card,face)
	ok(made != null,"life card accepts an imported portrait")
	if made:
		eq(made.get_size(),Vector2i(512,384),"crisp 2x card")
		eq(made.get_pixel(100,135),card.get_pixel(50,67),"title stays unchanged")
		eq(made.get_pixel(240,224),card.get_pixel(120,112),"multiplication glyph stays unchanged")
		ok(absf(made.get_pixel(212,232).g-0.5)<0.01,"imported portrait follows card fade")
		ok(card.get_pixel(106,116).r > 0.6 and card.get_pixel(106,116).g < 0.3,"native card image never modified")
	ok(RunnerSource.hybrid_card_image(card,null)==null,"missing imported portrait falls back")
	card.set_pixel(94,104,Color.BLUE)
	ok(RunnerSource.hybrid_card_image(card,face)==null,"unrecognized/nonblack card edge falls back")


class ReserveTrace extends PortraitTrace:
	var keys: Array[String] = []
	func one_key(w: String, at: Vector2, pad: bool) -> float:
		keys.append(w)
		return super(w, at, pad)


func _hybrid_reserves() -> void:
	_fake_input()
	fake.names = ["Xbox Controller", "PS5 Controller", "Xbox Controller", "Xbox Controller"]
	for v: Vector2i in SIZES:
		for wide in [false, true]:
			await _make(v, "level", wide)
			UiStyles.use(UiStyles.HYBRID)
			for n in [1, 2, 3, 4]:
				CoreInput.shared().party = n
				game.d.players = _players(n)
				game.d.together = n
				await frames(2)
				var h := app.view.hud
				h.now += 9.0
				var d := ReserveTrace.new()
				d.record = true
				h.draw_with(d)
				var what := "%s, %s, %d players, Hybrid reserve" % [v, h.how, n]
				eq(h.areas.size(), n, what + ": exactly one reserve per player")
				_check_boxes(h, n, Rect2(Vector2.ZERO, v), what)
				_check_texts(d, h.area, what)
				var coin_icons := d.normal.filter(func(q): return q.name == "im_coin_01")
				var clocks := d.normal.filter(func(q): return q.name == "im_timer_00")
				if not coin_icons.is_empty():
					var co: Dictionary = coin_icons[0]
					var icon_rect := d.px(Rect2(co.at-Vector2.ONE*co.height/2.0,Vector2.ONE*co.height))
					for box: Rect2 in h.areas.values():
						ok(not box.intersects(icon_rect),what + ": coin row clears the reserves")
				if not clocks.is_empty() and not d.imported.is_empty():
					ok(absf(clocks[0].at.y-d.imported[0].rect.get_center().y)<0.01,what+": life and timer share top baseline")
				# Default layout only: saved drag offsets intentionally override this ordering.
				var rows: Array[String] = ["lives"]
				if h.counters: rows.append("coins")
				rows.append_array(["stars", "name", "item"])
				for ix in range(1, rows.size()):
					var above: Rect2 = h.parts[rows[ix - 1]]
					var below_box: Rect2 = h.parts[rows[ix]]
					ok(above.end.y <= below_box.position.y + 0.01, what + ": " + rows[ix - 1] + " above " + rows[ix])
				for box: Rect2 in h.areas.values():
					ok((h.parts["name"] as Rect2).end.y < box.position.y, what + ": every item's hit area is below the world")
				if h.how == "side":
					for r: Rect2 in h.areas.values(): ok(not r.intersects((app.view.place.main as Rect2).grow(-1.0)), what + ": no reserve covers the DS picture")
				for i in n:
					var key := "item" if i == 0 else "item%d" % (i + 1)
					var hit: Rect2 = h.areas[key]
					eq(h.area_at(hit.get_center()), key, "ring is clickable for the same player")
					ok(hit.size.x < 80 * d.k and hit.size.y < 80 * d.k, "compact reserve area")
	# The same input path is used by mouse/touch and by the configured controller binding.
	await _make(Vector2i(1280, 720), "level", true)
	UiStyles.use(UiStyles.HYBRID)
	CoreInput.shared().party = 2
	game.d.players = _players(2)
	game.d.together = 2
	await frames(2)
	var h := app.view.hud
	h.now += 9.0
	var d := ReserveTrace.new()
	d.record = true
	h.draw_with(d)
	var actual := UiPads.item_word(1)
	ok(actual == "" or d.keys.has(actual), "hint uses the assigned controller's actual item binding")
	game.touches.clear()
	click((h.areas["item2"] as Rect2).get_center())
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT + Vector2i(256, 0)] as Array[Vector2i], "clicking the compact second reserve uses player 2's item")
	game.touches.clear()
	fake.down["1 b8"] = true
	await frames(2)
	fake.down.clear()
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT + Vector2i(256, 0)] as Array[Vector2i], "controller still uses player 2's reserve")
	game.d.players[1].reserve = 0
	game.d.players[1].ready = false
	await frames(2)
	d = ReserveTrace.new(); d.record = true
	h.draw_with(d)
	ok(h.areas.has("item2"), "empty reserve retains its ring")
	ok(actual == "" or not d.keys.has(actual) or UiPads.item_word(0) == actual, "empty reserve has no hint of its own")
	var original_hit: Rect2 = h.areas["item"]
	var original_name: Rect2 = h.parts["name"]
	UiSettings.values.hudmove[UiStyles.IDS[UiStyles.HYBRID]] = {"item": [0.08, 0.05]}
	h.draw_with(MenuDraw.recorder(1.0))
	var shifted: Rect2 = h.areas["item"]
	eq(shifted.position - original_hit.position, (Vector2(0.08, 0.05) * h.area.size.y).round(), "custom Hybrid item offset moves its hit area")
	eq(h.parts["name"], original_name, "moving the reserve does not move the world label")
	eq(h.area_at(shifted.get_center()), "item", "moved reserve is clickable at its new position")
	UiSettings.values.hudmove.erase(UiStyles.IDS[UiStyles.HYBRID])
	h.st.bonus = true
	h.draw_with(MenuDraw.recorder(1.0))
	ok(not h.parts.has("stars") and (h.parts["name"] as Rect2).end.y < (h.areas["item"] as Rect2).position.y, "bonus stage without stars keeps its name above the reserve")
	h.st.bonus = false
	UiStyles.use(UiStyles.NEW_UI)
	h.draw_with(MenuDraw.recorder(1.0))
	ok((h.areas["item"] as Rect2).position.y > 360.0, "New UI still has its original lower reserve box")
	CoreInput.shared().party = 1


## The six styles: what each one starts with, what is kept, and where the game begins.
func _styles_flow() -> void:
	await _make(Vector2i(1280, 720))
	var runs := [0]
	app.make_source = func(): game = FakeGame.new(); runs[0] += 1; return game
	UiSettings.values = UiSettings.DEFAULTS.duplicate(true)
	UiSettings.values.more = 1              # every row, see _options_few
	CoreOptions.set_graphics(CoreOptions.Graphics.CLASSIC)
	app.first_screen()
	ok(app.top() is StyleScreen and (app.top() as StyleScreen).first, "the first time the player chooses a style")
	eq([app.top().focus, app.top().items.size()], [0, 6], "six are offered, Original first")
	for i in UiStyles.ORDER.size(): eq(app.top().items[i].id, UiStyles.IDS[UiStyles.ORDER[i]], "in their order")
	eq(MenuDraw.skin, "ds", "in the look of the DS game")
	pad(JOY_BUTTON_B)
	ok(app.top() is StyleScreen, "there is nothing to go back to")
	pad(JOY_BUTTON_A)
	eq(UiStyles.now(), UiStyles.ORIGINAL, "one press takes it")
	ok(app.game_running() and app.stack.is_empty() and game.opened.is_empty(), "the DS game starts at its own title")
	eq([UiSettings.num("layout"), UiSettings.num("picture"), UiSettings.num("graphics"), UiSettings.num("classic"), UiSettings.num("wall")], [4, 0, 0, 0, 0], "both screens, the upper one wide, with whole dots")
	game.auto = false
	await frames(2)
	eq([app.view.top.visible, app.view.strip(), app.view.place.hud], [true, true, "top"], "the level and the strip under it")
	eq(app.view.place.strip.end.y <= 720.0 and app.view.place.main.position.y == 0.0, true, "from the upper edge to the lower one")
	# The menu over it
	game.show_scene("title")
	await frames(2)
	app.open_menu()
	ok(app.top().item("modes") != null and app.top().item("front") != null, "the menu leads to what the DS game does not have, and to its title")
	app.top().focus_id("modes")
	pad(JOY_BUTTON_A)
	ok(app.top() is MainMenu and _menu().state == MainMenu.S.GAME, "More Modes opens the pages of the PC version")
	pad(JOY_BUTTON_B)
	ok(app.top() is PauseScreen, "Back leaves them again")
	app.resume()
	# Looking for another DS
	game.d.kind = 6
	game.d.search = true
	await _until(func(): return not app.stack.is_empty(), 8000)
	ok(app.top() is MainMenu and _menu().state == MainMenu.S.WITH, "while the DS menu looks for somebody, the ways to play together are offered")
	pad(JOY_BUTTON_B)
	ok(app.stack.is_empty(), "Back returns to the DS menu")
	await _hold_frames(1.6)
	ok(app.stack.is_empty(), "it is offered once for each search")
	game.d.search = false
	game.show_scene("title")
	# What a player changes stays with the style
	UiSettings.put("layout", 1)
	app.choose_style(UiStyles.NEW_UI)
	ok(app.top() is MainMenu and not app.game_running(), "from the DS title the New UI begins with its own")
	eq([UiSettings.num("layout"), UiSettings.num("picture"), MenuDraw.skin], [0, 0, ""], "with one wide screen and the menus of this project")
	app.choose_style(UiStyles.DELUXE)
	eq([UiSettings.num("graphics"), CoreOptions.deluxe_style()], [1, "clean"], "Deluxe begins with the clean scenery")
	CoreOptions.set_deluxe_style("meadow")
	UiSettings.load_file()
	eq(UiStyles.now(), UiStyles.DELUXE, "the style is in the settings file")
	app.choose_style(UiStyles.NEW_UI)
	app.choose_style(UiStyles.DELUXE)
	eq(CoreOptions.deluxe_style(), "meadow", "the scenery a player chose comes back")
	var before: int = runs[0]
	app.choose_style(UiStyles.ORIGINAL)
	eq([UiSettings.num("layout"), runs[0]], [1, before + 1], "so do the screens of Original, and the DS title is there again")
	# The same DS game on one wide screen, and back, without leaving it
	before = runs[0]
	game.show_scene("title")
	await frames(2)
	app.choose_style(UiStyles.WIDE)
	ok(app.game_running() and runs[0] == before and app.stack.is_empty(), "from both screens to the wide one the game goes on, at its title too")
	eq([UiSettings.num("layout"), UiSettings.num("picture"), UiSettings.num("graphics"), MenuDraw.skin], [0, 0, 0, "ds"], "one wide screen, the DS picture and the menus of the DS")
	await frames(2)
	ok(app.view.lies_over() and app.view.bottom.visible and app.view.place.main.encloses(app.view.place.sub), "the menu of the lower screen lies over the picture")
	for at: Vector2 in [Vector2(20, 60), Vector2(128, 100), Vector2(250, 185)]:
		var r: Rect2 = app.view.place.sub
		var px := r.position + (at - Vector2(0, app.view.first_line)) / Vector2(256, 192 - app.view.first_line) * r.size
		ok(app.view.to_sub(px).distance_to(at) < 1.01, "a click there meets the dot %s of the lower screen" % at)
	game.show_scene("level")
	await frames(2)
	ok(not app.view.lies_over() and not app.view.bottom.visible and app.view.hud.shown(), "in a level only its symbols are there")
	ok(app.view.hud.areas.has("item") or DisplayServer.get_name() == "headless", "the item can be clicked")
	game.show_scene("map")
	await frames(2)
	app.view.pick(true)
	await frames(2)
	ok(app.view.lies_over() and app.view.bottom.visible, "another world is chosen on the lower screen of the DS")
	app.view.pick(false)
	game.show_scene("title")
	await frames(2)
	app.choose_style(UiStyles.ORIGINAL)
	await frames(2)
	ok(not app.view.lies_over() and runs[0] == before, "and back to both screens")
	# In a level nothing stops
	app.choose_style(UiStyles.NEW_UI)
	app.start_file("vanilla", 0, 0)
	game.show_scene("level")
	await frames(2)
	var now := game
	for n in UiStyles.ORDER.size(): key(KEY_F8)
	ok(app.game_running() and game == now and app.stack.is_empty(), "F8 goes through the styles without stopping a level")
	if UiStyles.why_not(UiStyles.WIIU) != "":
		var was := UiStyles.now()
		app.open_menu()
		app.push(StyleScreen.make())
		app.top().set_focus(UiStyles.ORDER.find(UiStyles.WIIU))
		pad(JOY_BUTTON_A)
		ok(app.top() is AskScreen and UiStyles.now() == was, "the Wii U style asks for the player's files first")
		app.resume()
	# Hybrid appends its ID; the old saved integers, the default DS picture and menus are unchanged.
	eq(UiStyles.IDS, ["original", "new", "wiiu", "deluxe", "wide", "hybrid"], "saved style IDs stay stable")
	eq(UiStyles.FIRST[UiStyles.HYBRID], UiStyles.FIRST[UiStyles.NEW_UI], "Hybrid has the New UI defaults")
	eq(UiStyles.SKINS[UiStyles.HYBRID], UiStyles.SKINS[UiStyles.NEW_UI], "Hybrid has the New UI menus")
	eq([HybridView.block_face(24), HybridView.block_face(48), HybridView.block_face(79), HybridView.block_face(80), HybridView.block_face(95), HybridView.block_face(96), HybridView.block_face(1)], ["used", "hatena_anime", "hatena_anime", "block_anime", "block_anime", "", ""], "only matching interactive blocks get replacement faces")
	var previous := WiiUFiles.root()
	# A missing import must not force Hybrid into the game, and its selection asks for the files.
	WiiUFiles.use(UiSettings.path.get_base_dir().path_join("absent_hybrid_files"))
	ok(UiStyles.why_not(UiStyles.HYBRID) != "", "Hybrid asks for the player's assets")
	eq(UiStyles.next(UiStyles.NEW_UI), UiStyles.DELUXE, "F8 skips missing Wii U and Hybrid files")
	# A model-only import is enough for Hybrid; the Wii U scenery style stays unavailable.
	var model_only := UiSettings.path.get_base_dir().path_join("hybrid_models")
	DirAccess.make_dir_recursive_absolute(model_only.path_join(WiiUFiles.ACTORS))
	WiiUFiles.use(model_only)
	eq(UiStyles.why_not(UiStyles.HYBRID), "", "Hybrid accepts an import containing just the actor folder")
	ok(UiStyles.why_not(UiStyles.WIIU) != "", "Wii U scenery still needs the rest of the import")
	eq(UiStyles.next(UiStyles.NEW_UI), UiStyles.HYBRID, "F8 finds Hybrid when its assets exist")
	app.choose_style(UiStyles.HYBRID)
	UiSettings.load_file()
	eq([UiStyles.chosen(), MenuDraw.skin], [UiStyles.HYBRID, ""], "Hybrid setting survives reload")
	app.choose_style(UiStyles.NEW_UI)
	ok(game == now and app.game_running(), "moving to or from Hybrid does not restart the game")
	if previous != "": WiiUFiles.use(previous)
	else: WiiUFiles._no_note()
	# Before 1.0.4 there was no such setting: nothing of it breaks, and the player is asked once
	var f := FileAccess.open(UiSettings.path, FileAccess.WRITE)
	f.store_string('{"mode": "vanilla", "music": 4, "kept": 7, "look": "x"}')
	f.close()
	UiSettings.load_file()
	eq([UiStyles.chosen(), UiSettings.values.kept, UiSettings.num("music")], [-1, {}, CoreOptions.music()], "an older or damaged file only asks again")
	UiSettings.values.look = STYLE
	UiStyles.use(STYLE)


func _first_start_flow() -> void:
	for l: Dictionary in [UiText.TABLES.en, UiTextEs.TABLE, UiTextZh.TABLE]:
		for k in ["start.body", "start.ready", "start.wiiu.body", "start.wiiu.kept"]:
			if not l.has(k): continue
			var fit := FirstStart.body_fit(l[k])
			var low: float = 92.0 + MenuDraw.lines_of(l[k], fit.x, FirstStart.CARD.x - 56).size() * fit.y
			ok(low <= FirstStart.CARD.y - 74.0 - 8.0, "%s ends above the buttons: %s, %s" % [k, low, l[k].left(12)])
	await _make(Vector2i(1280, 720))
	RomStore.forget_rom()
	app.first_screen()
	ok(app.top() is FirstStart, "without a ROM the first screen asks for it")
	next_file = UiSettings.path.get_base_dir() + "/photo.nds"
	pad(JOY_BUTTON_A)
	eq(picked.back(), "rom", "A opens the file picker")
	await _until(func(): return (app.top() as FirstStart).state == FirstStart.WRONG)
	ok((app.top() as FirstStart).message.contains("photo.nds"), "a wrong file is named in the message")
	eq(app.top().focused().id, "choose", "the focus is on choosing again")
	next_file = ""
	app._dropped(PackedStringArray([OS.get_environment("VD_ROM")]))
	eq((app.top() as FirstStart).state, FirstStart.CHECK, "a dropped file is taken")
	var before := picked.size()
	for n in 3: pad(JOY_BUTTON_A)
	ok(app.top() is FirstStart and picked.size() == before, "OK while the game file is read opens nothing")
	var t := Time.get_ticks_msec()
	var worst := 0
	while (app.top() as FirstStart).state == FirstStart.CHECK and Time.get_ticks_msec() - t < 60000:
		var f := Time.get_ticks_msec()
		await get_tree().process_frame
		worst = maxi(worst, Time.get_ticks_msec() - f)
	print("  first start took %d ms, longest frame %d ms" % [Time.get_ticks_msec() - t, worst])
	eq(app.top().focused().id, "play", "after the right ROM the focus is on Play")
	pad(JOY_BUTTON_A)
	ok(app.top() is MainMenu and _menu().state == MainMenu.S.TITLE, "Play opens the title")
	ok(RomCheck.remembered(), "the ROM is remembered")
	app.make_source = func(): game = FakeGame.new(); return game
	app.first_screen()
	ok(app.top() is MainMenu, "second start: the title")
	for n in 5:
		pad(JOY_BUTTON_A)
	ok(app.game_running() and app.stack.is_empty(), "five presses of A from the title to the game")
	eq(game.started_with.mode, "vanilla", "mode is handed over")
	eq(game.opened, [0, 0], "file and player are handed over")
	app.leave_game()
	eq(_menu().state, MainMenu.S.GAME, "leaving the game shows Select a Game")
	UiSettings.put("boot", 1)
	app.first_screen()
	ok(app.game_running() and app.stack.is_empty(), "the player can choose to start straight in the last file")
	app.leave_game()
	var m := _open("files") as MainMenu
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	eq(m.game, 1, "the shoulder button shows the Deluxe files")
	for n in 3: pad(JOY_BUTTON_A)
	ok(app.game_running(), "a Deluxe file starts")
	eq(game.started_with.mode, "deluxe", "in the Deluxe mode")
	eq([app._toast, UiSettings.num("deluxe_told")], [UiText.t("mode.deluxe.first"), 1], "the first time a note says that some Fire Flowers are something else")
	app.leave_game()
	app.toast("")
	app.start_file("deluxe", 0, 0)
	eq(app._toast, "", "and never again")
	app.leave_game()
	UiSettings.put("deluxe_told", 0)
	UiSettings.put("powers", 0)
	app.start_file("deluxe", 0, 0)
	eq(app._toast, "", "without the new power-ups there is nothing to say about them")
	app.leave_game()
	UiSettings.put("powers", 1)
	UiSettings.put("deluxe_told", 1)
	eq([0, 1, 2, 3].map(func(k: int) -> String: return HudView.item_pic(2, k)), ["im_fireFlower_02", "im_iceFlower_02", "im_propeller_02", "im_acorn_02"], "each flower of the Deluxe mode has a picture of its own")
	eq(HudView.item_pic(1, 3), "im_kinoko_02", "all other items stay what they are")
	for n: String in ["im_iceFlower_02", "im_propeller_02", "im_acorn_02"]: ok(MenuIcons.image(n, 64) != null, n + " can be drawn without files of the player")


func _until(done: Callable, ms := 60000) -> void:
	var t := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - t < ms:
		await get_tree().process_frame


func _hold_frames(seconds := 0.25) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < seconds * 1000:
		await get_tree().process_frame


## One of the extra buttons, read through scripts/core: 8 Touch, 7 Screens, 4 Select.
func extra(button: int, hold := 2) -> void:
	fake.down["0 b%d" % button] = true
	await frames(hold)
	fake.down.clear()
	await frames(2)


## The wallpapers bought with Star Coins: beside a 4:3 picture and behind the world list.
func _wallpapers() -> void:
	for i in 4:
		var img := MenuWall.image(i)
		ok(img != null and img.get_size() == Vector2i(256, 192), "wallpaper %d is read from the ROM" % i)
		for j in i:
			ok(img.get_data() != MenuWall.image(j).get_data(), "wallpapers %d and %d differ" % [i, j])
	for v: Vector2 in SIZES.map(func(s): return Vector2(s)):
		for both in [false, true]:
			var p := PlayView.plan(v, Vector2(256, 192), Vector2(256, 192), 0, 1, 0, both, false)
			var gap: float = 0.0 if both else p.main.position.x
			for i in range(1, 5):
				var seen := 0.0
				for one: Array in MenuWall.pieces(i, v, p.main, gap):
					var to: Rect2 = one[0]
					ok(Rect2(Vector2.ZERO, v).grow(0.5).encloses(to) and absf(to.size.x / one[1].size.x - to.size.y / one[1].size.y) < 0.05, "wallpaper %d at %s stays in the window and in shape" % [i, v])
					seen += to.get_area()
				ok(seen >= v.x * v.y - p.main.get_area() * (0.0 if both else 1.0) - 4.0, "wallpaper %d at %s fills the free space" % [i, v])
	await _make(Vector2i(1920, 1080), "level")
	await frames(3)
	eq(app.view.side_paper(), -1, "no wallpaper chosen in the game: the scenery")
	game.d.wallpaper = 3
	await frames(3)
	eq(app.view.side_paper(), 3, "the one chosen in the game is shown at once")
	for v in [1, 2]:
		UiSettings.put("wall", v)
		eq(app.view.side_paper(), -1, "Black and Scenery stay what they are")
	UiSettings.put("wall", 0)
	game.d.battle = [0, 0, 5]
	await frames(3)
	eq(app.view.side_paper(), -1, "a match of Mario vs. Luigi has no wallpaper, as on the DS")
	# What the display of the match shows, in the styles with pictures of their own and in the one with those of the DS (GitHub #56)
	game.d.merge({"battle": [3, 1, 5], "tries": [2, 4], "track": [1024, 2048, 3072, 512], "coins": 5}, true)
	for style: int in [UiStyles.NEW_UI, UiStyles.DELUXE]:
		app.choose_style(style)
		await frames(3)
		var h: HudView = app.view.hud
		var rec := MenuDraw.recorder(1.0)
		h.draw_with(rec)
		var words := rec.texts.map(func(e: Dictionary) -> String: return str(e.text))
		ok("x02" in words and "x04" in words, "both have their tries, style %d: %s" % [style, words])
		ok(not "x05" in words, "the coins are counted by the game's own sign, style %d" % style)
	app.choose_style(UiStyles.NEW_UI)
	if RomStore.is_ready():
		eq([MenuDsParts.image("duelroad").get_size(), MenuDsParts.image("duelroad").get_used_rect().size.x > 200], [Vector2i(224, 16), true], "the line of the original")
		for n in ["duel0", "duel1", "bigstar"]: ok(MenuDsParts.image(n).get_used_rect().get_area() > 100, "the original's picture " + n)


## A made-up microphone. The real one is never opened in tests.
class MadeUpMic extends RefCounted:
	var log: Array[String] = []
	var loud := true
	func names() -> PackedStringArray: return PackedStringArray(["Default", "Headset"])
	func open(name: String) -> bool:
		log.append("open " + name)
		return true
	func close() -> void: log.append("close")
	func rate() -> float: return 48000.0
	func take() -> PackedVector2Array:
		var out := PackedVector2Array()
		var low := 0.0
		for i in 800:
			low += (randfn(0.0, 1.0) - low) * 0.04
			out.append(Vector2.ONE * (clampf(low * 5.0, -0.9, 0.9) if loud else 0.0))
		return out


## The microphone: off at first, open only while a minigame listens, its strength goes into the buttons of the step.
func _microphone() -> void:
	await _make(Vector2i(1920, 1080), "minigame")
	var m := MadeUpMic.new()
	CoreMic.shared().source = m
	eq(UiSettings.num("mic"), 0, "off until the player turns it on")
	game.d.blow = true
	await _hold_frames()
	ok(m.log.is_empty() and app.view.st.mic, "not opened while it is off, although the game listens")
	game.d.blow = false
	await _hold_frames()
	UiSettings.put("mic", 1)
	await _hold_frames()
	ok(m.log.is_empty(), "not opened in a game that does not listen")
	game.d.blow = true
	await _until(func(): return game.blown.size() == 2 and game.blown[1] > 0, 6000)
	eq(m.log, ["open "] as Array[String], "opened once")
	ok(game.blown.size() == 2 and game.blown[0] == 0 and game.blown[1] > 0, "a breath reaches player 1")
	m.loud = false
	await _until(func(): return game.blown[1] == 0, 6000)
	eq(game.blown, [0, 0], "and ends")
	app.open_menu()
	await frames(3)
	eq(m.log[-1], "close", "closed while the menu is open")
	app.resume()
	await _hold_frames()
	eq(m.log[-1], "open ", "open again")
	app.leave_game()
	eq(m.log[-1], "close", "closed when the game ends")
	app.show_only(MainMenu.at_state(MainMenu.S.OPTIONS))
	_menu()._choose_cat(1)
	UiSettings.put("micdev", 1)
	eq(UiSettings.values.micname, "Headset", "another microphone is kept by its name")
	var rows := _menu()._rows_of(1)
	var at := rows.find_custom(func(r: Dictionary) -> bool: return r.id == "mictest")
	rows[at].act.call()
	await frames(4)
	eq(m.log[-1], "open Headset", "the test opens the chosen one")
	_menu()._choose_cat(0)
	await frames(3)
	eq(m.log[-1], "close", "leaving the page closes it")
	var gate := RunnerSource.Gate.new()
	gate.blow[2] = 5
	var pads := PackedInt32Array([1, 0, 8, 0])
	gate.core = GateCore.new()
	gate.send_input(pads, GameSource.NO_TOUCH)
	eq(gate.core.got, PackedInt32Array([1, 0, 8 | 5 << 12, 0]), "bits 12 to 14 of the buttons")
	gate.blocked = true
	gate.send_input(pads, GameSource.NO_TOUCH)
	eq(gate.core.got, PackedInt32Array([0, 0, 0, 0]), "nothing while a menu is open")
	CoreMic.shared().source = null


class GateCore extends RefCounted:
	var got := PackedInt32Array()
	func send_input(pads: PackedInt32Array, _touch: Vector2i) -> void: got = pads.duplicate()
	func set_pens(_list: PackedInt32Array) -> void: pass
	func set_controls(_list: PackedInt32Array, _on: bool) -> void: pass


## Play Together, and Mario vs. Luigi for two on this PC: two views, the buttons go to the game, each has a button for his item.
func _versus_here() -> void:
	for split in 2:
		for v: Vector2 in SIZES.map(func(s): return Vector2(s)):
			var p := ConsolesView.plan_two(v, split)
			var parts: Array[Rect2] = [p[0].top, p[0].bottom, p[1].top, p[1].bottom]
			for i in 4:
				ok(Rect2(Vector2.ZERO, v).encloses(parts[i]), "view %d of split %d at %s fits" % [i, split, v])
				for j in i:
					ok(not parts[i].intersects(parts[j]), "nothing covers anything")
			ok(p[0].top.size == p[1].top.size and p[0].top.size.x >= v.x * 0.24, "both views are equally large at %s: %s" % [v, p[0].top.size])
	_fake_input()
	fake.names = ["Xbox Controller", "PS5 Controller"]
	await _make(Vector2i(1920, 1080), "level")
	app.leave_game()
	app.show_only(MainMenu.at_state(MainMenu.S.GAME))
	_menu()._hover(2)
	_menu()._accept()
	eq(_menu().state, MainMenu.S.WITH, "Play Together asks where")
	for i in 4:
		eq(_menu().sel, i, "four ways")
		key(KEY_DOWN)
	key(KEY_DOWN)
	key(KEY_ENTER)
	await _hold_frames()
	eq([game.versus, app.view.many.visible, app.view.many.versus, CoreInput.shared().party], [true, true, true, 2], "two views")
	game.touches.clear()
	fake.down["1 b0"] = true
	await frames(3)
	eq(game.pens[1], GameSource.NO_TOUCH, "a jump is no touch")
	fake.down = {"1 b8": true}
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT + Vector2i(256, 0)] as Array[Vector2i], "the Touch button of the second controller is one tap on Luigi's item")
	fake.down.clear()
	await frames(3)
	app.leave_game()
	CoreInput.shared().party = 1


## Minigames for several players on this PC: a console each, a pointer each, also with one mouse for all.
func _consoles() -> void:
	for n in [2, 3, 4]:
		for v: Vector2 in SIZES.map(func(s): return Vector2(s)):
			var last := Rect2()
			for p in ConsolesView.plan(v, n, 0.0) + ConsolesView.plan(v, n, 66.0):
				var all := (p.head as Rect2).merge(p.bottom)
				ok(Rect2(Vector2.ZERO, v).encloses(all) and p.top.size.x >= 110.0 and absf(p.top.size.x / p.top.size.y - 4.0 / 3.0) < 0.02, "%d consoles at %s fit" % [n, v])
				ok(p.bottom.position == p.top.position + Vector2(0, p.top.size.y) and not all.intersects(last), "the lower screen is below the upper one, consoles side by side")
				last = all if p != ConsolesView.plan(v, n, 0.0)[-1] else Rect2()
	_fake_input()
	fake.names = ["Xbox Controller", "PS5 Controller", "Xbox Controller"]
	await _make(Vector2i(1920, 1080), "level")
	app.leave_game()
	app.show_only(MainMenu.at_state(MainMenu.S.MINI))
	await frames(2)
	for i in 4:
		eq(_menu().sel, i, "four choices")
		ok(MenuDraw.text_w(UiText.t(MainMenu.MINI_INFO[i]), 0.24) < 1200.0, "short words")
		key(KEY_DOWN)
	for i in 3:
		key(KEY_DOWN)
	key(KEY_ENTER)
	await _hold_frames()
	eq([game.minigames, app.view.many.visible, app.view.many.players(), CoreInput.shared().party], [4, true, 4, 4], "4 Players starts four consoles")
	var many := app.view.many
	game.touches.clear()
	fake.down["1 b0"] = true
	fake.down["2 b0"] = true
	await frames(3)
	eq(game.pens, [GameSource.NO_TOUCH, Vector2i(128, 96), Vector2i(128, 96), GameSource.NO_TOUCH] as Array[Vector2i], "the second and the third controller touch at the same time")
	fake.down.clear()
	fake.down["1 a0"] = 1.0
	await _until(func(): return many.pointer[1].x > 140.0, 8000)      # a busy PC draws only a few pictures in the time
	ok(many.pointer[1].x > 140.0 and many.pointer[0] == Vector2(128, 96) and many.pointer[2] == Vector2(128, 96), "a stick moves only the pointer of its player")
	fake.down.clear()
	await frames(3)
	eq(game.pens[1], GameSource.NO_TOUCH, "let go")
	for i in 4:
		var r: Rect2 = many.places[i].bottom
		many.click(r.position + r.size * 0.25, true)
		await frames(2)
		eq(game.pens[i], Vector2i(64, 48), "the mouse touches the console it is on")
		many.mouse(r.end + Vector2(500, 500))
		await frames(2)
		eq(game.pens[i], Vector2i(255, 191), "and stays there while the button is held")
		many.click(r.end, false)
		await frames(2)
	app.open_menu()
	await frames(2)
	eq(game.pens, [GameSource.NO_TOUCH, GameSource.NO_TOUCH, GameSource.NO_TOUCH, GameSource.NO_TOUCH] as Array[Vector2i], "nobody touches while the menu is open")
	app.leave_game()
	CoreInput.shared().party = 1


## Two on this PC: two item boxes, each with the button of its own controller. A controller that is pulled out stops the game.
func _two_players() -> void:
	_fake_input()
	fake.names = ["Xbox Controller", "PS5 Controller"]
	await _make(Vector2i(1920, 1080), "level")
	CoreInput.shared().party = 2
	game.d.players = [{"slot": 0, "x": 0, "y": 0, "power": 0, "reserve": 1, "character": 0, "ready": true}, {"slot": 1, "x": 0, "y": 0, "power": 0, "reserve": 2, "character": 1, "ready": true}]
	await frames(3)
	eq([app.view.st.character, app.view.st.reserve, app.view.st.crew.map(func(q: Dictionary) -> Array: return [q.character, q.reserve])], [0, 1, [[0, 1], [1, 2]]], "the HUD knows the item of each player")
	var h := app.view.hud
	h.draw_with(MenuDraw.recorder(1.0))
	ok(h.areas.has("item") and h.areas.has("item2") and not h.areas["item"].intersects(h.areas["item2"]), "two boxes side by side")
	game.touches.clear()
	fake.down["1 b8"] = true
	await frames(2)
	fake.down.clear()
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT + Vector2i(256, 0)] as Array[Vector2i], "the button of the second controller uses the item of player 2")
	game.touches.clear()
	fake.down["0 b8"] = true
	await frames(2)
	fake.down.clear()
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT] as Array[Vector2i], "and the first one that of player 1")
	game.touches.clear()
	click((h.areas["item2"] as Rect2).get_center())
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT + Vector2i(256, 0)] as Array[Vector2i], "a click on the second box, too")
	# Online: the guest sees himself, and only one box
	CoreInput.shared().party = 1
	app.view.st.here = 1
	app.view.st.me = 1
	game.d.players[1].reserve = 2
	app.view.st.update(game.state())
	eq([app.view.st.character, app.view.st.reserve, app.view.st.crew.is_empty()], [1, 2, true], "the guest's HUD shows Luigi and his item")
	await frames(2)
	ok(app.stack.is_empty(), "the game runs")
	fake.names = ["Xbox Controller"]
	await frames(3)
	ok(app.top() is PauseScreen, "a used controller that is pulled out opens the menu")
	app.resume()
	await frames(2)
	fake.names = ["Xbox Controller", "PS5 Controller"]
	await frames(3)
	ok(app.stack.is_empty(), "plugging it in again changes nothing")
	fake.names = ["Xbox Controller"]
	await frames(3)
	ok(app.stack.is_empty(), "one that nobody used may go")
	fake.names = []
	app.leave_game()


func _play_flow() -> void:
	await _make(Vector2i(1920, 1080), "level")
	ok(not app.view.bottom.visible and app.view.top.visible, "one screen: only the main picture")
	await extra(8)
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT] as Array[Vector2i], "the Touch button uses the item, once")
	eq(app.view.st.reserve, 0, "the item is gone from the HUD")
	game.touches.clear()
	game.d.players[0].reserve = 1
	await frames(2)
	var h := app.view.hud
	h.draw_with(MenuDraw.recorder(1.0))
	click((h.areas["item"] as Rect2).get_center())
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT] as Array[Vector2i], "a mouse click on the item uses it")
	game.touches.clear()
	app.view.tap(HudView.ITEM_SPOT)
	for n in 5:
		app.view.step(0.5, true)
	eq(game.touches, [HudView.ITEM_SPOT] as Array[Vector2i], "a tap arrives once, also when every picture takes half a second")
	game.touches.clear()
	click(app.view.place.main.get_center())
	await _hold_frames(0.1)
	ok(game.touches.is_empty(), "a click on the main picture does nothing")
	# Looking at the original bottom screen
	await extra(7)
	ok(app.view.bottom.visible, "the bottom screen can be shown on request")
	await extra(7)
	ok(not app.view.bottom.visible, "and hidden again")
	# Tap length at different frame rates: the game must see at least three of its 60 steps per second
	for fps in [30.0, 60.0, 240.0, 1000.0]:
		var v := PlayView.new()
		v.tap(Vector2i(5, 5))
		var down := 0.0
		for i in int(fps):
			if v._touch(1.0 / fps).x >= 0:
				down += 1.0 / fps
		ok(down >= 0.03 and down < 0.08, "a tap at %d FPS lasts %.3f s" % [fps, down])
		v.free()
	for layout in [1, 2]:
		UiSettings.put("layout", layout)
		await frames(1)
		ok(app.view.bottom.visible and app.view.hud.how == "none", "DS layout %d shows both screens and no extra HUD" % layout)
	UiSettings.put("layout", 0)
	# The game draws the whole window itself (Deluxe graphics)
	game.own = true
	await frames(2)
	ok(not app.view.top.visible and h.how == "over" and h.counters, "Deluxe graphics: no DS picture on top, and the HUD shows coins and time")
	game.own = false
	await frames(2)
	ok(app.view.top.visible, "and back")
	# The game's own way out, and a crash
	game.d["left"] = 1
	await frames(2)
	ok(not app.game_running() and app.top() is MainMenu, "a game that left for the title brings the menu")
	app.play_mode("vanilla")
	game.d.erase("left")
	game.on_crash.call("The game ended by itself.")
	await frames(2)
	ok(app.top() is AskScreen and (app.top() as AskScreen).text.contains("ended by itself"), "a crash is explained")
	eq(app.top().focused().id, "choice0", "Start Again is chosen")
	pad(JOY_BUTTON_A)
	ok(app.game_running() and app.stack.is_empty(), "Start Again starts it")
	game.on_crash.call("")
	await frames(2)
	pad(JOY_BUTTON_DPAD_RIGHT)
	pad(JOY_BUTTON_A)
	ok(not app.game_running() and app.top() is MainMenu, "Back to Menu leaves it")
	# Windows or a virus scanner did not let the game program start
	for one: Array in [["The game program could not be started (Windows error 4551).", 2, "Smart App Control"], ["The game program could not be started (Windows error 225).", 1, "virus scanner"],
			["nsmb_core.exe is missing.", 1, "virus scanner"], ["The game could not start (result 7).", 1, "result 7"],
			[CoreNative.refused("Can't open dynamic library: C:/a b/x.dll. Error: Error 4551: An Application Control policy has blocked this file.", 1), 2, CoreNative.LIBRARY],
			[CoreNative.refused("Can't open dynamic library: C:/a/x.dll. Error: Error 5: Access is denied..", 1), 1, "virus scanner"],
			[CoreNative.refused("Can't open dynamic library: C:/a/x.dll. Error: Error 193: %1 is not a valid Win32 application..", 1), 1, "Download the zip again"],
			[CoreNative.refused("Can't open dynamic library: C:/a/x.dll. Missing dependencies: HID.DLL. Error: Error 126: The specified module could not be found..", 1), 1, "HID.DLL"],
			[CoreNative.refused("", 1), 1, "status 1"]]:
		var s := AskScreen.nostart(one[0])
		app.push(s)
		await frames(2)
		ok(s.choices.size() == one[1] and s.text.contains(one[2]), "a blocked start is explained: " + one[0])
		ok(not s.choices[s.safe][2].is_valid(), "and OK is chosen, not the way to Windows")
		app.pop()
	AskScreen.test_alone = true
	ok(AskScreen.nostart("nsmb_core.exe is missing.").text.contains("whole zip"), "nothing is beside the program: that is said, and no virus scanner is blamed")
	ok(AskScreen.nostart("The game program could not be started (Windows error 225).").text.contains("virus scanner"), "but what Windows says counts more")
	AskScreen.test_alone = false


func _map_flow() -> void:
	await _make(Vector2i(1920, 1080), "map")
	var h := app.view.hud
	var st := app.view.st
	var was := st.node
	var own := h.counters
	ok(not h.stars_on_map(), "not over the picture of the DS, that has its own")
	h.counters = true
	for n in range(0, 24):
		st.node = n
		eq(h.stars_on_map(), n in range(1, 15) or n in [21, 22], "Star Coins of the level on the map, place %d" % n)
	st.node = 1
	var on_map := MenuDraw.recorder(1.0)
	h.draw_with(on_map)
	st.bonus = true
	ok(not h.stars_on_map(), "not in front of a Toad House")
	st.bonus = false
	st.node = was
	h.counters = own
	await extra(8)
	eq(h.picking, 0, "the Touch button opens the world list")
	ok(not h.stars_on_map(), "nor while a world is chosen")
	var seen := game.inputs
	await frames(5)
	eq(game.inputs, seen, "the game gets no buttons while choosing")
	pad(JOY_BUTTON_DPAD_RIGHT)
	pad(JOY_BUTTON_DPAD_RIGHT)
	eq(h.picking, 3, "closed worlds are skipped")
	pad(JOY_BUTTON_DPAD_RIGHT)
	eq(h.picking, 0, "the list goes around")
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_A)
	await _hold_frames()
	eq(game.touches, [HudView.WORLD_SPOTS[3]] as Array[Vector2i], "the world is touched on the bottom screen")
	eq(app.view.st.world, 4, "and the game goes there")
	eq(h.picking, -1, "the list closes")
	h.draw_with(MenuDraw.recorder(1.0))
	click((h.areas["worlds"] as Rect2).get_center())
	eq(h.picking, 3, "a click on Worlds opens the list")
	h.now += 9.0
	h.draw_with(MenuDraw.recorder(1.0))
	click((h.areas["world1"] as Rect2).get_center())
	await _hold_frames()
	eq(app.view.st.world, 2, "a world can be clicked")
	game.touches.clear()
	app.view.pick(true)
	h.now += 9.0
	h.draw_with(MenuDraw.recorder(1.0))
	click((h.areas["world5"] as Rect2).get_center())
	await _hold_frames(0.15)
	ok(game.touches.is_empty(), "a closed world does nothing")
	key(KEY_ESCAPE)
	eq(h.picking, -1, "Back closes the list")
	ok(app.stack.is_empty(), "and does not open the menu")


func _touch_flow() -> void:
	for touch in 3:
		await _make(Vector2i(1920, 1080), "minigame")
		UiSettings.put("touch", touch)
		await frames(2)
		var r: Rect2 = app.view.place.sub
		ok(app.view.bottom.visible, "minigames show the bottom screen")
		for p in [Vector2(3, 3), Vector2(128, 96), Vector2(250, 188)]:
			game.touches.clear()
			click(r.position + (p + Vector2(0.5, 0.5)) / Vector2(256, 192) * r.size, false)
			await frames(3)
			ok(game.touches.size() == 1 and Vector2(game.touches[0]).distance_to(p) < 1.1, "mouse at %s touches %s" % [p, game.touches])
			ok(app.view.mouse_down, "and holds, for dragging")
			var up := InputEventMouseButton.new()
			up.button_index = MOUSE_BUTTON_LEFT
			up.position = r.get_center()
			send(up)
			await frames(2)
			ok(not game._down, "letting go ends the touch")
	# Stick pointer
	game.touches.clear()
	app.view.pointer = Vector2(128, 96)
	for i in 60:
		app.view.push_pointer(Vector2(1, 0), 1.0 / 60.0)
	eq(app.view.pointer, Vector2(255, 96), "a full push crosses half the screen within a second and stops at the edge")
	app.view.pointer = Vector2(128, 96)
	for i in 60:
		app.view.push_pointer(Vector2(0.4, 0), 1.0 / 60.0)
	ok(app.view.pointer.x > 130 and app.view.pointer.x < 170, "a light push aims slowly: %s" % app.view.pointer)
	app.view.push_pointer(Vector2(0.1, 0.1), 1.0)
	fake.down["0 b8"] = true
	await frames(3)
	ok(game.touches.size() == 1 and game._down, "the Touch button presses at the pointer and holds")
	fake.down.clear()
	await frames(3)
	ok(not game._down, "and lets go")
	UiSettings.put("touch", 0)
	for next: int in [1, 2, 3, 1]:
		await extra(7)
		eq(UiSettings.num("touch"), next, "screen sizes change with one button")
	UiSettings.put("touch", 0)
	game.d.minigame = 353                # Wigglers: only the lower screen is for playing
	await frames(3)
	ok(app.view.place.sub.position.x > app.view.place.main.end.x and app.view.place.sub.size.y > app.view.place.main.size.y, "beside each other, the lower one larger")
	game.d.minigame = 346                # Mario jumps from the lower screen into the upper one
	await frames(3)
	ok(app.view.place.sub.position.y >= app.view.place.main.end.y and is_equal_approx(app.view.place.sub.get_center().x, app.view.place.main.get_center().x), "one below the other, as on the DS")
	for layout: int in [3, 4]:
		UiSettings.put("layout", layout)
		await frames(3)
		ok(app.view.place.sub.position.y >= app.view.place.main.end.y, "also with a large and a small screen, layout %d" % layout)
	UiSettings.put("layout", 0)
	await extra(7)
	eq(UiSettings.num("touch"), 3, "and from there the button leads to the large lower screen")
	# The snowball rolls on the lower screen: that one stays below, and the mouse reaches it
	game.d.minigame = 347
	game.swapped = true
	for layout: int in [0, 1, 2, 3, 4]:
		UiSettings.put("layout", layout)
		await frames(3)
		ok(app.view.bottom.texture == game.main_picture() and app.view.top.texture == game.sub_picture(), "the screens are where they are on the DS, layout %d" % layout)
		game.touches.clear()
		var low: Rect2 = app.view.place.sub
		click(low.get_center(), false)
		await frames(3)
		eq(game.touches.size(), 1, "a touch arrives there")
		var done := InputEventMouseButton.new()
		done.button_index = MOUSE_BUTTON_LEFT
		done.position = low.get_center()
		send(done)
		await frames(2)
	UiSettings.put("layout", 0)
	UiSettings.put("touch", 0)
	game.swapped = false
	game.d.erase("minigame")


func _menu_flow() -> void:
	await _make(Vector2i(1920, 1080), "level")
	key(KEY_ENTER)
	pad(JOY_BUTTON_START)
	ok(app.stack.is_empty(), "Start is left to the original pause menu")
	await extra(4)
	ok(app.top() is PauseScreen and game.paused, "Select opens the menu and the core stops")
	ok(not app.view.hud.visible, "the HUD makes room for the menu")
	var seen := game.inputs
	await frames(3)
	eq(game.inputs, seen, "no game frames while the menu is open")
	key(KEY_ESCAPE)
	await frames(1)
	ok(app.stack.is_empty() and not game.paused, "Back continues")
	# The button that closed the menu must not act in the game
	app.open_menu()
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_A
	e.pressed = true
	send(e)
	seen = game.inputs
	await frames(4)
	eq(game.inputs, seen, "A closed the menu and is still held: the game sees no buttons")
	e = e.duplicate()
	e.pressed = false
	send(e)
	await frames(3)
	ok(game.inputs > seen, "after letting go the game gets buttons again")
	# Everything inside the menu
	app.open_menu()
	app.top().focus_id("look")
	key(KEY_ENTER)
	ok(app.top() is StyleScreen, "Style opens the page with the styles")
	eq(app.top().focus, UiStyles.ORDER.find(UiStyles.now()), "the one in use is chosen")
	app.top().set_focus(UiStyles.ORDER.find(UiStyles.DELUXE))
	key(KEY_ENTER)
	eq([UiStyles.now(), UiSettings.num("graphics")], [UiStyles.DELUXE, 1], "Deluxe is one of them")
	ok(app.top() is PauseScreen and app.top().item("look").label.ends_with("Deluxe"), "and the button says so")
	ok(app.game_running(), "the game goes on")
	key(KEY_F8)
	eq([UiStyles.now(), UiSettings.num("graphics"), UiSettings.num("layout")], [UiStyles.ORIGINAL, 0, PlayView.BOTH_WIDE], "F8 goes to the next one at any time")
	app.choose_style(STYLE)
	for page in [["options", MainMenu.S.OPTIONS], ["controls", MainMenu.S.REMAP]]:
		app.top().focus_id(page[0])
		key(KEY_ENTER)
		ok(app.top() is MainMenu and _menu().state == page[1], page[0] + " opens from the menu")
		key(KEY_ESCAPE)
		ok(app.top() is PauseScreen, "Back returns to the menu")
		eq(app.top().focused().id, page[0], "with the focus where it was")
	# The HUD moves its Star Coins and the stored item as the game does (Seimy, first demo)
	var coins_seen := GameState.new()
	coins_seen.update({"scene": "level", "star_coins": [true, false, true], "panel": [0, 4096, 4096, 4096, 0, 0]})
	eq(coins_seen.star_coins, [false, false, true] as Array[bool], "a Star Coin that still flies is not in the HUD yet")
	var came := coins_seen.update({"scene": "level", "star_coins": [true, false, true], "panel": [4300, 4096, 4096, 4096, 0, 0]})
	ok(coins_seen.star_coins[0] and came.has("star0"), "and appears when the game puts it there")
	eq(CoreNames.default_bindings(CoreNames.ADAPTER).swap_screens, ["", ""], "the C-stick opens no second screen")
	eq(CoreNames.default_bindings(CoreNames.KEYBOARD).graphics, ["", ""], "no letter changes the graphics")
	eq(CoreOptions.DEFAULTS.graphics, CoreOptions.Graphics.CLASSIC, "a new player starts with Classic")
	# Report a bug: from the menu and with F1, typed like in every text field
	var got: Array[String] = []
	app.bug.post = func(body: String) -> bool: got.append(body); return got.size() > 1
	app.top().focus_id("bug")
	key(KEY_ENTER)
	ok(app.top() is ReportScreen, "Report a Bug opens")
	for letter in "w a!":
		var typed := InputEventKey.new()
		typed.pressed = true
		typed.unicode = letter.unicode_at(0)
		typed.keycode = letter.to_upper().unicode_at(0) as Key
		typed.physical_keycode = typed.keycode
		send(typed)
		typed = typed.duplicate()
		typed.pressed = false
		send(typed)
	eq((app.top() as ReportScreen).text, "w a!", "letters that also move Mario are text here")
	eq([ReportScreen.worded("lag", 3), ReportScreen.worded("lag", 0), ReportScreen.worded("", 1)], ["[slow] lag", "lag", "[picture]"], "the kind of a report goes before its words")
	eq([UiStyles.other(UiStyles.DELUXE, UiStyles.NEW_UI), UiStyles.other(UiStyles.DELUXE, -1), UiStyles.other(UiStyles.DELUXE, UiStyles.DELUXE)], [UiStyles.NEW_UI, UiStyles.ORIGINAL, UiStyles.ORIGINAL], "the style key goes between two")
	key(KEY_BACKSPACE)
	key(KEY_ENTER)
	ok(app.top() is PauseScreen, "Enter sends it and goes back")
	await frames(3)
	eq(got.size(), 1, "the report was sent at once")
	eq(app.bug.waiting().size(), 1, "without a connection it is kept")
	app.bug._wait = 0.0
	await frames(3)
	eq([got.size(), app.bug.waiting().size()], [2, 0], "and sent again later, once")
	var sent: Dictionary = JSON.parse_string(got[1])
	ok(sent.text == "w a" and "World" in sent.place, "with the words and the place: " + str(sent.place))
	key(KEY_F1)
	ok(app.top() is ReportScreen, "F1 opens it at any time")
	key(KEY_F1)
	key(KEY_ESCAPE)
	ok(app.top() is PauseScreen and got.size() == 2, "Esc closes it, nothing is sent")
	_mark_a_picture()
	app.top().focus_id("menu")
	key(KEY_ENTER)
	ok(app.top() is AskScreen, "leaving asks first")
	eq(app.top().focused().id, "choice1", "with the safe answer chosen")
	key(KEY_ENTER)
	ok(app.top() is PauseScreen and app.game_running(), "No goes back")
	key(KEY_ENTER)
	key(KEY_LEFT)
	key(KEY_ENTER)
	ok(app.top() is MainMenu and not app.game_running(), "Yes leaves the game")
	quits = 0
	_open("title")
	key(KEY_ESCAPE)
	key(KEY_LEFT)
	key(KEY_ENTER)
	eq(quits, 1, "Back on the title and Yes quits")
	# Confirm button follows the setting
	UiSettings.put("confirm", 2)
	_open("files")
	pad(JOY_BUTTON_A)
	eq(_menu().state, MainMenu.S.GAME, "with the right button as confirm, the bottom one is Back")
	pad(JOY_BUTTON_B)
	eq(_menu().state, MainMenu.S.FILES, "and the right one confirms")


func _options_flow() -> void:
	await _make(Vector2i(1920, 1080), "level")
	app.open_menu()
	app.push(MainMenu.options())
	var m := _menu()
	# Each row changes its setting with left, right and the mouse, and comes back after a full round
	for t in MainMenu.CATS.size():
		m._choose_cat(t)
		for r in m._rows_of(t):
			if r.act.is_valid() or r.id in ["lang", "monitor"]:
				continue
			_row(r.id)
			# The save selector changes the menu's target without changing the active campaign.
			var current := func() -> int: return m.game if r.id == "which" else UiSettings.num(r.id)
			var was: int = current.call()
			if not r.on:
				key(KEY_RIGHT)
				eq(UiSettings.num(r.id), was, "%s is switched off and does not change" % r.id)
				eq(UiSound.last, "no", "%s says so" % r.id)
				continue
			if r.id in MainMenu.LEVELS:
				for n in 12:
					key(KEY_LEFT)
				eq(UiSettings.num(r.id), 0, "%s stops at the end" % r.id)
				for n in was:
					key(KEY_RIGHT)
				eq(UiSettings.num(r.id), was, "%s goes up again" % r.id)
				continue
			for n in r.words.size():
				key(KEY_RIGHT)
			eq(current.call(), was, "%s goes around" % r.id)
			key(KEY_LEFT)
			eq(current.call(), posmod(was - 1, r.words.size()), "%s takes the previous choice" % r.id)
			for p in m.pieces:
				if (p.key as String).begins_with("row%d_%d_" % [t, m.row]):
					click(Vector2(p.r.end.x - 40.0, p.r.get_center().y) * m.k)
					break
			eq(current.call(), was, "%s: click on the right arrow" % r.id)
			if r.id in UiSettings.CHEATS:
				key(KEY_RIGHT)
				eq(game.cheats, 1 << UiSettings.CHEATS.find(r.id), "%s: the running game knows at once" % r.id)
				key(KEY_RIGHT)
				eq(game.cheats, 0, "%s: and when it is off again" % r.id)
	m._choose_cat(0)
	UiSettings.put("window", 0)
	ok(not _row("size").on, "window size is off in fullscreen")
	_row("window")
	key(KEY_LEFT)
	ok(_row("size").on, "and on in a window")
	key(KEY_ESCAPE)
	UiSettings.load_file()
	eq(UiSettings.num("window"), 2, "closing the options writes them to disk")


func _save_flow() -> void:
	await _make(Vector2i(1920, 1080), "level")
	app.make_source = func(): game = FakeGame.new(); return game
	SaveVault.store("vanilla", UiTestSaves.sample())
	_open("options5")
	next_file = UiSettings.path.get_base_dir() + "/exported.sav"
	_row("export")
	key(KEY_ENTER)
	ok(FileAccess.file_exists(next_file) and app._toast == UiText.t("save.exported"), "export writes a file and says so")
	_row("erase")
	key(KEY_ENTER)
	ok(app.top() is AskScreen, "erase asks first")
	key(KEY_LEFT)
	var first := game
	key(KEY_ENTER)
	ok(SaveVault.is_blank(SaveVault.load_save("vanilla")), "erase after Yes")
	ok(game != first and app.game_running(), "the running game starts again with the new save")
	eq(first.stopped, "dropped", "and the old game does not write over it")
	_open("options5")
	ok(not _row("erase").on and not _row("export").on and _row("undo").on, "only what is possible is on")
	_row("import")
	key(KEY_ENTER)
	ok(app.top() is AskScreen, "import asks first")
	key(KEY_LEFT)
	key(KEY_ENTER)
	eq(SaveVault.load_save("vanilla"), UiTestSaves.sample(), "import brings the save in")
	app.leave_game()
	_open("options5")
	_row("which")
	key(KEY_RIGHT)
	ok(_menu().game == 1 and not _row("export").on, "Deluxe has its own, empty save")
	next_file = ""
	# One file at a time, on the file screen
	var m := _open("files") as MainMenu
	pad(JOY_BUTTON_Y)
	ok(m.files[2].used, "Copy fills the empty file")
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_X)
	key(KEY_LEFT)
	key(KEY_ENTER)
	ok(not m.files[2].used and m.files[0].used, "Erase empties only the chosen file")


# --- With scripts/core ---------------------------------------------------------------------------

## Stand-in for the engine's input, so bindings can be tested without a real controller.
class FakePads extends RefCounted:
	var down := {}
	var names := ["Xbox Wireless Controller"]
	var away := []                # numbers that are not plugged in now
	func pads() -> Array[int]:
		var out: Array[int] = []
		out.assign(range(names.size()).filter(func(i: int) -> bool: return not i in away))
		return out
	func pad_name(i: int) -> String: return names[i]
	var same := false             # all of one kind, so the engine gives them the same id
	func pad_guid(i: int) -> String: return "test" if same else "test%d" % i
	func pad_info(_i: int) -> Dictionary: return {"vendor_id": 0x045e}
	func key(code: int) -> bool: return down.get("k%d" % code, false)
	func button(i: int, n: int) -> bool: return down.get("%d b%d" % [i, n], false)
	func axis(i: int, n: int) -> float: return down.get("%d a%d" % [i, n], 0.0)
	func rumble(_i: int, _strength: float, _seconds: float) -> void: pass


func _fake_input() -> void:
	CoreProfile.folder = UiSettings.path.get_base_dir() + "/controls"
	CoreOptions.settings_file = UiSettings.path.get_base_dir() + "/core_options.cfg"
	for f in DirAccess.get_files_at(CoreProfile.folder) if DirAccess.dir_exists_absolute(CoreProfile.folder) else PackedStringArray():
		DirAccess.remove_absolute(CoreProfile.folder + "/" + f)
	fake = FakePads.new()
	CoreInput._shared = CoreInput.new()
	CoreInput._shared.start(fake, null)


func _controls() -> void:
	_fake_input()
	await _make(Vector2i(1920, 1080))
	_open("remap")
	var m := _menu()
	var c := m.controls_page
	eq(c.dev.kind, CoreNames.XBOX, "the controller is shown first")
	var go := func(id: String, slot: int):
		m.row = c.rows().find(id)
		c.col = slot
		m._build()
	key(KEY_RIGHT)
	eq(c.col, 1, "right goes to the second button")
	# Run gets a button that Look Right had: the conflict is shown and swapped with one press
	go.call("y", 0)
	var old := c.dev.profile.binding("y", 0)
	key(KEY_ENTER)
	ok(c.capture.active, "Enter starts waiting for a button")
	fake.down["0 b10"] = true
	await frames(2)
	fake.down.clear()
	await frames(2)
	eq(c.dev.profile.binding("y", 0), "b10", "the pressed button is stored")
	ok(c.dev.profile.binding("r", 0) == "" and c.note().contains("R: Look Right"), "what lost it is named: " + c.note())
	pad(JOY_BUTTON_X)
	eq(c.dev.profile.binding("r", 0), old, "one press swaps")
	ok(c.swap.is_empty() and c.preset_of(c.dev.profile) == 2, "then it is done, and the layout is the player's own")
	pad(JOY_BUTTON_X)
	eq(c.dev.profile.binding("y", 0), old, "Reset brings one action back")
	pad(JOY_BUTTON_X)
	eq(c.dev.profile.binding("y", 0), "", "and Clear empties a normal one")
	pad(JOY_BUTTON_X)
	# From the picture
	c.pick("b9")
	ok(c.note().contains("LB") and m.row == c.rows().find("l"), "a button on the picture is named and its action is chosen")
	go.call("use_item", 0)
	pad(JOY_BUTTON_A)
	eq(c.dev.profile.binding("use_item", 0), "b9", "the action gets that button")
	# Waiting ignores menu input, Esc stops it
	key(KEY_ENTER)
	var row := m.row
	pad(JOY_BUTTON_DPAD_DOWN)
	eq(m.row, row, "the focus does not move while waiting")
	key(KEY_ESCAPE)
	ok(not c.capture.active and app.top() == m and m.state == MainMenu.S.REMAP, "Esc only stops waiting")
	# Settings
	pad(JOY_BUTTON_Y)
	eq(c.tab, MenuControls.Tab.SETTINGS, "Y opens the settings")
	go.call("preset", 0)
	key(KEY_RIGHT)
	ok(c.preset_of(c.dev.profile) == 1 and c.dev.profile.binding("y", 1) == "a5+", "preset Modern: Run on the trigger")
	key(KEY_RIGHT)
	eq(c.preset_of(c.dev.profile), 0, "preset Original")
	go.call("deadzone", 0)
	var zone := c.dev.profile.deadzone
	key(KEY_RIGHT)
	ok(c.dev.profile.deadzone > zone and CoreProfile.open(c.dev.profile.id, c.dev.kind).deadzone > zone, "the dead zone is stored for this controller")
	for kind in [CoreNames.KEYBOARD, CoreNames.XBOX, CoreNames.PLAYSTATION, CoreNames.SWITCH, CoreNames.ADAPTER, CoreNames.GC_PAD, CoreNames.GENERIC]:
		var p := MenuControls.preset(kind, true)
		var used := {}
		for a in p:
			for code: String in p[a]:
				if code != "":
					ok(CoreNames.is_code(kind, code) and not used.has(code), "Modern for %s: %s once" % [kind, code])
					used[code] = true
	# Players
	pad(JOY_BUTTON_Y)
	eq(c.tab, MenuControls.Tab.PLAYERS, "Y opens the players")
	c._card = 1
	var was: int = MenuControls.devices()[1].player
	pad(JOY_BUTTON_DPAD_UP)
	ok(MenuControls.devices()[1].player != was, "up changes the player")
	CoreOptions.set_device_player(MenuControls.devices()[1].id, 0)
	pad(JOY_BUTTON_Y)
	# Another device takes the page when it is used, but not the one that only moves through the menu
	pad(JOY_BUTTON_LEFT_SHOULDER)
	eq(c.dev.kind, CoreNames.KEYBOARD, "the shoulder button changes the device")
	await frames(2)
	fake.down["0 b12"] = true
	await frames(2)
	fake.down.clear()
	await frames(2)
	eq(c.dev.kind, CoreNames.KEYBOARD, "the pad that chose it does not take the page back")
	c._pinned = ""
	fake.down["0 b0"] = true
	await frames(2)
	fake.down.clear()
	eq(c.dev.kind, CoreNames.XBOX, "a used controller shows itself")
	c.choose(MenuControls.devices()[0])
	go.call("a", 1)
	key(KEY_ENTER)
	key(KEY_J)
	eq(c.dev.profile.binding("a", 1), "k%d" % KEY_J, "a key is stored")
	pad(JOY_BUTTON_Y)
	go.call("reset", 0)
	key(KEY_ENTER)
	ok(app.top() is AskScreen, "reset for all asks first")
	key(KEY_LEFT)
	key(KEY_ENTER)
	eq(c.dev.profile.binding("a", 1), "", "and brings the normal keys back")
	for kind in ["Xbox", "DualSense", "Nintendo Switch Pro Controller", "GameCube", "Thing"]:
		fake.names = [kind]
		CoreInput.shared().poll()
		c.dev = MenuControls.devices()[-1]
		for v in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(3440, 1440)]:
			port.size = v
			for t in 3:
				c.show_tab(t)
				await frames(1)
				m.now += 9.0
				_check_screen(m, "controls %s tab %d %s" % [kind, t, v])
	fake.names = []
	CoreInput.shared().poll()
	await frames(1)
	ok(c.dev != null and m.pieces.size() > 0, "unplugging the controller is survived")
	key(KEY_ESCAPE)
	eq(m.state, MainMenu.S.OPTIONS, "Back closes the page")
	_fake_input()


## Play a Friend against the made-up service: create, code, room, ready, start, and everything that can go wrong.
func _online_flow() -> void:
	await _make(Vector2i(1920, 1080))
	var f := FakeProvider.new()
	var other := FakeProvider.new()
	other.problem = "Not here."
	app.make_providers = func(): return [other, f]
	app.make_source = func(): game = FakeGame.new(); return game
	var m := _open("game") as MainMenu
	for i in 2: pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	eq(m.state, MainMenu.S.WITH, "the third entry asks how to play together")
	pad(JOY_BUTTON_A)
	eq(m.state, MainMenu.S.ONLINE, "Online opens Play a Friend")
	ok(m.online.p == f, "the first service that can be used is chosen")
	pad(JOY_BUTTON_DPAD_UP)
	pad(JOY_BUTTON_DPAD_RIGHT)
	ok(m.online.p == other, "another service can be chosen")
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	ok(not other.ways.has("create") and m.online.problem == "Not here.", "a service that cannot be used says why and is not called")
	m.online._use(1)
	eq(m.online.game, 1, "co-op is offered first")
	m.online.game = 0
	pad(JOY_BUTTON_A)
	eq(f.ways.get("create"), [{"mode": "versus"}, false], "a private room is asked for, never a public one")
	f.breaks("No answer.")
	ok(m.online.page == MenuOnline.Page.HOME and m.online.problem == "No answer.", "a failure is shown in the service's own words")
	pad(JOY_BUTTON_A)
	f.opened()
	eq(m.online.page, MenuOnline.Page.ROOM, "the room opens when it is there")
	await _room_check(m, "alone")
	pad(JOY_BUTTON_X)
	eq(m._say_text, UiText.t("online.copied"), "the code can be copied")
	f.arrive("A Very Long Player Name 123")
	await _room_check(m, "with a friend")
	pad(JOY_BUTTON_DPAD_DOWN)
	eq([m.online.game, f.settings.get("mode"), f.settings.has("file")], [1, "coop", true], "the host changes what is played while the room is open, and the friend is told")
	ok(m.online.choice().contains(UiText.t("online.world") % 3), "the file says how far it is: " + m.online.choice())
	m.online.file = 2
	ok(m.online.choice().contains(UiText.t("online.new")), "an unused one says New: " + m.online.choice())
	m.online.file = 0
	await _room_check(m, "with another game")
	pad(JOY_BUTTON_DPAD_UP)
	eq(m.online.game, 0, "and back")
	pad(JOY_BUTTON_A)
	ok(not m.online._can_start() and UiSound.last == "no", "the host cannot start before the friend is ready")
	f.friend(true)
	await _room_check(m, "all ready")
	f.gone()
	ok(m._say_text.contains("left") and not m.online._can_start(), "a friend who leaves is named, and the game cannot start")
	f.arrive()
	f.friend(true)
	pad(JOY_BUTTON_A)
	ok(app.game_running() and game.online == f and app.stack.is_empty(), "the host starts the game, and the game gets the service")
	game.friend = {"name": "Anna", "ping": 40.0, "loss": 0.0, "message": "Waiting for Anna"}
	await frames(2)
	var d := MenuDraw.recorder(1.0)
	app.view.hud.draw_with(d)
	ok(d.texts.any(func(t): return t.text == "Anna") and d.texts.any(func(t): return t.text == "Waiting for Anna"), "the HUD shows the friend and the waiting message")
	eq(app.view._told, "", "and nobody else does")
	game.show_scene("other")
	await frames(2)
	eq(app.view._told, "Waiting for Anna", "without a HUD, in the minigames, it is shown, too")
	game.show_scene("level")
	await frames(2)
	f.ways.clear()
	app.leave_game()
	ok(f.ways.has("leave") and app.online_with == null, "leaving the game leaves the room")
	eq([MenuOnline.quality(0, 0), MenuOnline.quality(40, 0), MenuOnline.quality(120, 0), MenuOnline.quality(200, 0), MenuOnline.quality(60, 0.2)], [0, 4, 3, 2, 1], "signal bars")
	# Joining with a code
	m = _open("online") as MainMenu
	m.online._use(1)
	m.sel = 1
	pad(JOY_BUTTON_A)
	eq(m.online.page, MenuOnline.Page.CODE, "Join asks for the code")
	pad(JOY_BUTTON_A)
	eq(m.online.typed, "a", "the pad types")
	for c in [KEY_B, KEY_7, KEY_W, KEY_X]:
		var e := InputEventKey.new()
		e.keycode = c
		e.physical_keycode = c
		e.unicode = char(c).to_lower().unicode_at(0)
		e.pressed = true
		send(e)
		e = e.duplicate()
		e.pressed = false
		send(e)
	eq(m.online.typed, "ab7wx", "so does the keyboard, and no letter is taken for a menu key")
	await _room_check(m, "code")
	pad(JOY_BUTTON_X)
	eq(m.online.typed, "ab7w", "X deletes")
	pad(JOY_BUTTON_Y)
	eq(f.ways.get("join"), "ab7w", "Y joins")
	f.opened(false)
	eq(m.online.page, MenuOnline.Page.ROOM, "and the room opens")
	f.friend(true)
	f.set_ready(true)
	ok(not m.online._can_start(), "only the host can start")
	pad(JOY_BUTTON_B)
	ok(app.top() is AskScreen, "leaving a room asks first")
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_A)
	ok(m.online.page == MenuOnline.Page.HOME and f.state == NetProvider.State.OFF, "Yes leaves it")
	m.sel = 1
	pad(JOY_BUTTON_A)
	m.online.paste("VD1" + "x".repeat(200))
	eq((f.ways.join as String).length(), 203, "a whole invitation is used at once")
	pad(JOY_BUTTON_B)
	pad(JOY_BUTTON_B)
	eq(m.state, MainMenu.S.WITH, "Back to Play Together")
	pad(JOY_BUTTON_A)
	m.sel = 2
	pad(JOY_BUTTON_A)
	eq(m.online.page, MenuOnline.Page.SETUP, "one page for the host's choices")
	eq(m.online._options()[1][1], ["Original", "Extra Power-Ups"], "no uninstalled expansion")
	for k in 12:
		m.online._set_option(1, int(k % 6 >= 3))
		m.online._set_option(2, k % 3)
		m.online._set_option(3, int(k >= 6))
		var opts: Dictionary = m.online._settings()
		eq([opts.mode, m.online.file, opts.get("deluxe", false), opts.get("own_camera", false)], ["coop", k % 3, k % 6 >= 3, k >= 6], "co-op camera and file %d" % k)
	m.online._set_option(0, 2)
	m.online._finish_setup(true)
	eq(m.online._settings().has("own_camera"), false, "camera setting stays in campaign")
	var was_deluxe: bool = m.online.deluxe
	var was_game: int = m.online.game
	m.online.game = 1
	m.online.deluxe = true
	eq([m.online._settings().get("deluxe", false), m.online._settings().get("files", "")], [true, "deluxe"], "a room with a Deluxe file has the new power-ups")
	UiSettings.put("powers", 0)
	eq([m.online._settings().has("deluxe"), m.online._settings().get("files", "")], [false, "deluxe"], "switched off it is still the Deluxe file")
	UiSettings.put("powers", 1)
	m.online.deluxe = false
	eq(m.online._settings().has("files"), false, "a Vanilla file needs neither")
	m.online.deluxe = was_deluxe
	m.online.game = was_game
	m.online._change(2, 1)
	m.online._change(2, -1)
	eq([m.online.game, m.online._settings().mode, m.online._settings().has("luck")], [2, "minigames", true], "the minigames can be chosen for a room")
	m.sel = 0
	pad(JOY_BUTTON_A)
	f.opened()
	await _room_check(m, "minigames alone")
	for i in 3:
		f.members.append({"id": "x%d" % i, "name": "Friend %d" % i, "ready": true, "host": false, "me": false, "way": "direct"})
		f.changed.emit()
		await _room_check(m, "minigames with %d friends" % (i + 1))
	ok(m.online._can_start(), "and started with four")
	pad(JOY_BUTTON_B)
	key(KEY_LEFT)
	key(KEY_ENTER)
	pad(JOY_BUTTON_B)
	pad(JOY_BUTTON_B)
	eq(m.state, MainMenu.S.GAME, "Back to Select a Game")


## Friends without a service: what each of them has to do next, with a made-up clipboard.
func _online_texts() -> void:
	const INVITE := "VD3JdkqWn2mVx7Qp4RtYb81LsZc6Ua"
	const ANSWER := "VD9fKw3LmPq5XzT2bN"
	var f := FakeDirect.new()
	app.make_providers = func() -> Array[NetProvider]: return [f]
	# The friend
	var m := _open("online") as MainMenu
	var o: MenuOnline = m.online
	o.board = ["something private"]
	m.sel = 1
	pad(JOY_BUTTON_A)
	ok(app.top() is AskScreen and o.page == MenuOnline.Page.TEXT and o.clip == -1, "Join asks before it looks into the clipboard")
	m.now += 9.0
	o.poll()
	ok(not f.ways.has("join") and o._taken == "", "and does not look before somebody says Yes")
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_A)
	eq(o.clip, 1, "Yes")
	await _room_check(m, "text get")
	o.poll()
	ok(not f.ways.has("join"), "another text in the clipboard is left alone")
	o.board[0] = "Max: here it is " + INVITE + " come in!"
	m.now += 1.0
	o.poll()
	eq(f.ways.get("join"), INVITE, "the invitation is taken out of the message by itself")
	eq(o.step(), MenuOnline.Step.WAIT, "a moment without anything to do")
	f.text = ANSWER
	m.now += 3.0
	o.poll()
	ok(o.board[0] == ANSWER and o.step() == MenuOnline.Step.SENT, "the answer is copied by itself")
	await _room_check(m, "text sent")
	f.now.own = "hard"
	f.now.friend = "hard"
	m.now += 21.0
	o.poll()
	ok(o.ways_out().contains("Both") and o.ways_out().contains("47653") and o.ways_out().contains("192.168.0.5"), "two difficult routers: says what one of them can do")
	await _room_check(m, "text ways out")
	f.opened(false)
	eq(o.page, MenuOnline.Page.ROOM, "the room opens")
	f.leave()
	# The host
	f = FakeDirect.new()
	app.make_providers = func() -> Array[NetProvider]: return [f]
	m = _open("online") as MainMenu
	o = m.online
	o.board = ["something private"]
	pad(JOY_BUTTON_A)
	f.opened()
	eq(o._status(), UiText.t("online.host.0"), "the host waits for the invitation")
	pad(JOY_BUTTON_A)
	eq(o.board[0], "something private", "and cannot copy one that is not complete")
	f.text = INVITE
	o.poll()
	ok(o.board[0] == INVITE and app.top() is AskScreen, "then it is copied by itself, and the game asks about the clipboard")
	eq(o._status(), UiText.t("online.host.2b" if o._copied != "" else "online.host.1"), "and says what comes next")
	pad(JOY_BUTTON_A)
	eq(o.clip, -1, "No is the safe answer")
	o.board[0] = ANSWER
	m.now += 9.0
	o.poll()
	ok(not f.answered and o._status() == UiText.t("online.host.2b"), "after No the clipboard is left alone")
	await _room_check(m, "room answer")
	pad(JOY_BUTTON_A)
	ok(f.answered and f.ways.answer == ANSWER, "a press takes the answer")
	f.now.friend = "hard"
	m.now += 60.0
	o.poll()
	ok(app.top() is AskScreen and (app.top() as AskScreen).text.contains("friend's router"), "no way yet: says which router is the difficult one")
	pad(JOY_BUTTON_A)
	f.arrive()
	ok(not o._can_start(), "the friend is there")
	f.leave()


## The short way: an invitation that is already copied, with the button Paste or with Ctrl + V on any page.
func _online_paste() -> void:
	const INVITE := "VD3JdkqWn2mVx7Qp4RtYb81LsZc6Ua"
	const ANSWER := "VD9fKw3LmPq5XzT2bN"
	if app == null: await _make(Vector2i(1280, 720))
	for way in ["button", "key", "nothing"]:
		var f := FakeDirect.new()
		app.make_providers = func() -> Array[NetProvider]: return [f]
		var m := _open("online" if way == "button" else "game") as MainMenu
		var o: MenuOnline = m.online
		o.board = ["Seimy: join me " + INVITE if way != "nothing" else "VD but no invitation"]
		if way == "button":
			m.sel = 1
			pad(JOY_BUTTON_A)
		else:
			var e := InputEventKey.new()
			e.keycode = KEY_V; e.ctrl_pressed = true; e.pressed = true
			eq(m.grab(e), way == "key", "Ctrl + V is used only for an invitation")
		if way == "nothing":
			ok(m.state == MainMenu.S.GAME and not f.ways.has("join"), "anything else in the clipboard changes nothing")
			continue
		ok(m.state == MainMenu.S.ONLINE and o.page == MenuOnline.Page.TEXT and f.ways.get("join") == INVITE and app.top() == m, "%s: joins at once, without a question" % way)
		f.text = ANSWER
		m.now += 3.0
		o.poll()
		ok(o.board[0] == ANSWER and o.step() == MenuOnline.Step.SENT, "%s: the answer is copied by itself" % way)
		f.leave()


## The option pages show a few rows, and all with the last one.
func _options_few() -> void:
	if app == null: await _make(Vector2i(1280, 720))
	var greeted := app._greeted
	# The graphics driver stopped last time: asked in every style, once, and a No changes nothing
	var style_before := UiStyles.now()
	CoreOptions.reset()
	UiStyles.use(UiStyles.ORIGINAL)
	app._greeted = false; app.driver_stopped = true
	_open("game")
	app._greet()
	if ok(app.top() is AskScreen and app.top().text == UiText.t("opt.driver.ask"), "the driver stopped: Direct3D 12 is offered"):
		_check_screen(app.top(), "driver question")
		app.top().accept(app.top().items[1])
	ok(not CoreOptions.d3d12() and app._greeted, "No is kept")
	app.driver_stopped = false
	# A screen in HDR mode: the game asks once, in a 3D style only
	GfxHdr.test_screen = 2
	CoreOptions.reset()
	app._greeted = false
	UiStyles.use(UiStyles.ORIGINAL)
	_open("game")
	ok(app.top() is MainMenu, "HDR screen, original graphics: nothing is asked")
	UiStyles.use(UiStyles.DELUXE)
	_open("game")
	app._greet()
	if ok(app.top() is AskScreen and app.top().text == UiText.t("opt.hdr.ask"), "in a 3D style the game asks for HDR"):
		_check_screen(app.top(), "HDR question")
		app.top().accept(app.top().items[1])
	ok(CoreOptions.hdr_asked() and not CoreOptions.hdr(), "No is kept")
	app._greeted = false
	_open("game")
	ok(app.top() is MainMenu, "and it does not ask again")
	for look: int in UiStyles.ORDER:
		UiStyles.use(look); UiSettings.put("more", 0)
		var page := _open("options") as MainMenu
		ok(page._rows_of(0).size() <= MainMenu.ROWS + 1, "%s: the video page is short: %d" % [UiStyles.IDS[look], page._rows_of(0).size()])
		ok(page._rows_of(0).any(func(r: Dictionary) -> bool: return r.id == "render") == (UiSettings.num("graphics") == 1 or look == UiStyles.HYBRID), "the resolution is on it in the 3D styles")
	GfxHdr.test_screen = -1
	app._greeted = greeted
	UiStyles.use(style_before)
	UiSettings.put("more", 0)
	var m := _open("options") as MainMenu
	for c in MainMenu.CATS.size():
		var rows := m._rows_of(c)
		ok(rows.size() <= MainMenu.ROWS + 1 or not MainMenu.FEW.has(MainMenu.CATS[c][0]), "%s is short" % MainMenu.CATS[c][0])
		ok(rows.all(func(r: Dictionary) -> bool: return r.on) or not MainMenu.FEW.has(MainMenu.CATS[c][0]), "%s: every row can be used" % MainMenu.CATS[c][0])
	m.cat = 0
	m.row = m._rows_of(0).size() - 1
	pad(JOY_BUTTON_A)
	ok(UiSettings.num("more") == 1 and m._rows_of(0).size() == m._all_rows(0).size() + 1, "More Options shows everything")
	m.row = m._rows_of(0).size() - 1
	pad(JOY_BUTTON_A)
	ok(UiSettings.num("more") == 0 and m.row == m._rows_of(0).size() - 1, "and hides it again")
	UiSettings.put("more", 1)


## Three and four on this PC: the page Choose a Player, everybody's own item button, and controllers that go and come back.
func _four_players() -> void:
	_fake_input()
	fake.names = ["Xbox Controller"]
	await _make(Vector2i(1920, 1080), "level")
	app.leave_game()
	app.show_only(MainMenu.at_state(MainMenu.S.WITH))
	await frames(2)
	_menu()._hover(2)
	_menu()._accept()
	_menu()._accept()
	eq([_menu().state, _menu().sel], [MainMenu.S.PLAYER, 1], "Co-op leads to the number of players, with two chosen")
	var said := func() -> Array:
		var d := MenuDraw.recorder(1.0)
		_menu().now += 9.0
		_menu().draw_with(d)
		return d.texts.map(func(t: Dictionary) -> String: return t.text)
	var nobody := UiText.t("menu.nopad")
	for n in [2, 3, 4]:
		eq(_menu().sel, n - 1, "one step to the right for each player more")
		var words: Array = said.call()
		for p in n: ok(("%dP" % (p + 1)) in words, "%d players: the number of player %d" % [n, p + 1])
		ok(not ("%dP" % (n + 1)) in words, "and no more than that")
		eq([words.count(CoreInput.shared().devices[-1].name), words.count(UiText.t("menu.keys")), words.count(nobody)], [1, 1, n - 2], "%d players: the controller, the keyboard, and who still needs one" % n)
		if n < 4: key(KEY_RIGHT)
	fake.names = ["Xbox Controller", "PS5 Controller", "Xbox Controller"]
	await frames(3)
	eq((said.call() as Array).count(nobody), 0, "with three controllers and the keyboard everybody can play")
	key(KEY_ENTER)
	for i in 4: key(KEY_ENTER)              # everybody takes the next one who is free
	await _hold_frames()
	eq([game.opened, UiSettings.num("who")], [[UiSettings.num("file"), 4], 4], "4 Players starts the file with four")
	eq(CoreInput.shared().places, [0, 1, 2, 3] as Array[int], "each has the character he chose")
	CoreInput.shared().party = 4            # CorePlayer.start_file does these two
	CoreInput.shared().keep_seats(true)
	game.show_scene("level")
	game.d.players = _players(4)
	game.d.together = 4
	await frames(3)
	eq(app.view.st.crew.map(func(q: Dictionary) -> int: return q.mine), [0, 1, 2, 3], "all four sit here")
	for i in 3:
		game.touches.clear()
		fake.down["%d b8" % i] = true
		await frames(2)
		fake.down.clear()
		await _hold_frames()
		eq(game.touches, [HudView.ITEM_SPOT + Vector2i(256 * i, 0)] as Array[Vector2i], "the button of controller %d uses the item of player %d" % [i + 1, i + 1])
	var h := app.view.hud
	h.draw_with(MenuDraw.recorder(1.0))
	for i in 4:
		game.d.players = _players(4)
		game.touches.clear()
		click((h.areas["item" if i == 0 else "item%d" % (i + 1)] as Rect2).get_center())
		await _hold_frames()
		eq(game.touches, [HudView.ITEM_SPOT + Vector2i(256 * i, 0)] as Array[Vector2i], "a click on box %d is a touch of player %d" % [i + 1, i + 1])
	# Somebody is gone between two places of a level for a moment
	game.d.players = [_players(4)[0], _players(4)[1], _players(4)[3]]
	await frames(2)
	eq(app.view.st.crew.map(func(q: Dictionary) -> int: return q.slot), [0, 1, 2, 3], "his box stays")
	# Controllers go and come: nobody gets another figure
	var input := CoreInput.shared()
	var who := func() -> Array: input.poll(); return input.devices.map(func(d: CoreDevice) -> Array: return [d.index, input.seat(d)])
	eq(who.call(), [[-1, 3], [0, 0], [1, 1], [2, 2]], "three controllers and the keyboard")
	input.places = [2, 0, 3, 1] as Array[int]
	eq(who.call(), [[-1, 1], [0, 2], [1, 0], [2, 3]], "player 1 chose the Yellow Toad, player 2 Mario, player 3 the Blue Toad, player 4 Luigi: their controllers move them")
	input.places = [] as Array[int]
	fake.names = ["Xbox Controller", "PS5 Controller"]
	eq(who.call(), [[-1, 3], [0, 0], [1, 1]], "the third one is gone, the others keep their figures")
	await frames(3)
	ok(app.top() is PauseScreen, "and the game waits")
	app.resume()
	fake.names = ["Xbox Controller", "PS5 Controller", "Switch Pro Controller"]
	eq(who.call(), [[-1, 3], [0, 0], [1, 1], [2, 2]], "another controller takes the empty place")
	input.keep_seats(false)
	input.party = 1
	# Online: 2 players at the first PC, 2 at this one. Everybody sees all four, and only the own ones have a button here
	app.view.st.me = 2
	app.view.st.here = 2
	game.d.players = _players(4)
	app.view.st.update(game.state())
	eq([app.view.st.character, app.view.st.look, app.view.st.reserve], [0, 1, 3], "the second PC begins with player 3")
	eq(app.view.st.crew.map(func(q: Dictionary) -> int: return q.mine), [-1, -1, 0, 1], "players 3 and 4 sit here")
	app.view.st.me = 1
	app.view.st.here = 1
	game.d.players = _players(3)
	game.d.together = 3
	app.view.st.update(game.state())
	eq(app.view.st.crew.map(func(q: Dictionary) -> int: return q.mine), [-1, 0, -1], "three PCs: also there everybody is shown")
	app.leave_game()


## Minigames with several players at one PC: seats, who sits where, whose controller, and a match that goes on without one.
## Co-op online: everybody chooses who he is. Nobody gets a figure that somebody else has, and the host's settings tell everybody.
func _online_who() -> void:
	_fake_input()
	UiSettings.put("crew", 0)
	var f := FakeDirect.new()
	f.share = true
	app.make_providers = func() -> Array[NetProvider]: return [f]
	app.make_source = func(): game = FakeGame.new(); return game
	var m := _open("online") as MainMenu
	var o: MenuOnline = m.online
	o.game = 1
	o.board = ["nothing"]
	o.clip = -1
	pad(JOY_BUTTON_A)
	f.text = "VD3JdkqWn2mVx7Qp4RtYb81LsZc6Ua"
	f.opened()
	f.members[0].seats = 1
	f.members[0].id = "0"
	f.settings = o._settings()
	eq(f.ways.get("pick"), 0, "the room hears who he likes to be: the one he played alone the last time")
	ok(not f.settings.has("who"), "nobody chose anything else: the settings are as they always were")
	f.members.append({"id": "1", "name": "Anna", "ready": false, "host": false, "me": false, "way": "direct", "seats": 1, "pick": 0})
	f.changed.emit()
	eq(o.seated().map(func(q: Dictionary) -> int: return q.figure), [0, 1], "both like Mario: the host has him, the friend is Luigi, as before")
	ok(not f.settings.has("who"), "and nothing is said")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	eq([f.ways.pick, UiSettings.num("crew"), o.seated().map(func(q: Dictionary) -> int: return q.figure)], [2, 2, [2, 0]], "next: Luigi belongs to the friend, so the Yellow Toad. And Mario is free for her")
	eq(f.settings.get("who"), [[2], [0], [], []], "the settings say it, for each place")
	await _room_check(m, "who yellow and Mario")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	eq([f.ways.pick, o.seated().map(func(q: Dictionary) -> int: return q.figure)], [3, [3, 0]], "Blue Toad")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	eq(f.ways.pick, 1, "Mario is taken now: Luigi")
	pad(JOY_BUTTON_LEFT_SHOULDER)
	eq(f.ways.pick, 3, "and back")
	f.members[1].pick = 3
	f.changed.emit()
	eq(o.seated().map(func(q: Dictionary) -> int: return q.figure), [3, 0], "she asks for the same one: the host is first, she gets the first free one")
	f.members[1].seats = 2
	f.members[1].pick = 1
	f.changed.emit()
	eq([o.seated().map(func(q: Dictionary) -> int: return q.figure), f.settings.get("who")], [[3, 1, 0], [[3], [1, 0], [], []]], "two at her PC: the second one is whoever is free")
	await _room_check(m, "who 1 + 2")
	# A friend shows what the host has decided, also before she has worked it out herself
	for q in f.members: q.me = not q.me; q.host = not q.me
	f.settings = {"mode": "coop", "who": [[2], [3, 0], [], []]}
	f.changed.emit()
	eq(o.seated().map(func(q: Dictionary) -> int: return q.figure), [2, 3, 0], "the friend sees the host's word")
	f.settings = {"mode": "versus"}
	f.changed.emit()
	f.ways.erase("pick")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(not f.ways.has("pick") and not o.seated()[0].has("figure"), "Mario vs. Luigi has its own figures")
	UiSettings.put("crew", 0)
	f.leave()


## Options, Game, Clothes: six colours, the figures beside them, and nothing but cloth changes.
## The list of the buttons stands still under the pointer, as that of the options (HOPETOONS, 29 Dec).
func _controls_still() -> void:
	_fake_input()
	await _make(Vector2i(1920, 1080))
	_open("remap")
	var m := _menu()
	await frames(1)
	var c := m.controls_page
	var count: int = c.rows().size()
	var seen := MenuControls.ROWS
	ok(count > seen + 3, "a long list")
	var line := func(i: int) -> Vector2: return Vector2(m.V.x - m.M - MenuControls.LIST_W + 60.0, MenuControls.BAND + 22 + i * MenuControls.ROW + MenuControls.ROW / 2.0 + m.y0()) * m.k
	for i in [0, 6, 5, 6, 2, 6]:
		mouse_to(line.call(i))
		await frames(1)
		eq([m._top_row(count, seen, 3), m.row], [0, i], "the pointer on line %d chooses it, the list stays" % i)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	for i in 2: send(wheel)
	eq([m._top_row(count, seen, 3), m.row], [2, 8], "the wheel moves the list, the line under the pointer is chosen")
	key(KEY_DOWN)
	eq([m._top_row(count, seen, 3), m.row], [clampi(6, 0, count - seen), 9], "with keys it follows the chosen row")


## A warning before the memory runs out, not in the styles that need little
func _memory() -> void:
	ok(UiApp.memory_short(389, true) and not UiApp.memory_short(1349, true) and not UiApp.memory_short(389, false) and not UiApp.memory_short(0, true), "only when it is short, and only in 3D")
	for l: Dictionary in [UiText.TABLES.en, UiTextEs.TABLE, UiTextZh.TABLE]: ok((l["guard.memory"] % 389).contains("389"), "the number is in the text")


## Parts of the display can be hidden, and the name of the course is there in every style.
func _display_parts() -> void:
	await _make(Vector2i(1920, 1080))
	UiSettings.values.hudgone = UiSettings.DEFAULTS.hudgone.duplicate(true)
	UiSettings.values.hudmove = {}
	for style in [UiStyles.WIDE, UiStyles.NEW_UI, UiStyles.HYBRID, UiStyles.DELUXE, UiStyles.WIIU]:
		UiStyles.use(style)
		if UiStyles.now() != style: continue
		app.show_only(HudMoveScreen.new())
		var h := app.top() as HudMoveScreen
		await frames(2)
		var id: String = UiStyles.IDS[style]
		ok((h.item("name").rect as Rect2).has_area(), "%s: the name of the course is there" % id)
		eq(HudView.gone("name"), style == UiStyles.WIIU, "%s: shown at first, but not where that game has none" % id)
		h.focus_id("coins")
		eq(h._last, "coins", "%s: the coins are chosen" % id)
		var hud := HudView.new()
		hud.st = h._hud.st; hud.counters = true; hud.how = "over"
		hud.size = Vector2(1920, 1080); hud.area = Rect2(Vector2.ZERO, hud.size)
		hud.measure = style == UiStyles.WIDE                      # a recorder has no pictures of the DS
		hud.draw_with(MenuDraw.recorder(1.0))
		var lives: Rect2 = hud.parts.lives
		ok(hud.parts.has("coins"), "%s: there are coins" % id)
		if style == UiStyles.NEW_UI:                       # the map in a tall window: the DS writes the name of the world into its picture itself
			var there: String = hud.st.scene
			hud.st.scene = "map"; hud.counters = false
			var name_of: String = UiText.t("mode.world") % hud.st.world
			var tall := MenuDraw.recorder(1.0)
			hud.draw_with(tall)
			ok(not tall.texts.any(func(t: Dictionary) -> bool: return t.text == name_of), "%s: no second name over that of the DS" % id)
			ok(tall.texts.all(func(t: Dictionary) -> bool: return t.text.length() < 2 or not t.text.begins_with("x") or t.px.position.y >= 1080.0 * 22.0 / 192.0), "%s: and the lives stand below it" % id)
			hud.how = "side"; hud.gap = 300.0
			var beside := MenuDraw.recorder(1.0)
			hud.draw_with(beside)
			ok(beside.texts.any(func(t: Dictionary) -> bool: return t.text == name_of), "%s: beside the picture there is ours" % id)
			hud.st.scene = there; hud.counters = true; hud.how = "over"; hud.gap = 0.0
		key(KEY_C)
		ok(HudView.gone("coins") and not HudView.gone("lives"), "%s: one press hides them, and only them" % id)
		hud.measure = false
		eq(hud.moved("coins", Rect2(10, 10, 20, 20)), HudView.NOWHERE, "%s: they are drawn nowhere" % id)
		hud.measure = style == UiStyles.WIDE
		hud.draw_with(MenuDraw.recorder(1.0))
		eq(hud.parts.lives, lives, "%s: the others stay where they are" % id)
		ok((h.item("coins").rect as Rect2).has_area(), "%s: here they can still be chosen" % id)
		UiSettings.save_file()
		UiSettings.values.hudgone = {}
		UiSettings.load_file()
		ok("coins" in UiSettings.values.hudgone.get(id, []), "%s: it is kept" % id)
		click((h.item("hide").rect as Rect2).get_center() * h.k)
		ok(not HudView.gone("coins"), "%s: the button shows them again" % id)
		h._reset()
		eq(HudView.gone("name"), style == UiStyles.WIIU, "%s: all as at first" % id)
		hud.free()
		for v in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(3440, 1440)]:
			port.size = v
			await frames(1)
			for b: String in ["again", "hide", "done"]:
				var q: Rect2 = h.item(b).rect
				ok(q.position.x >= 0.0 and q.end.x <= h.V.x, "%s %s: the button %s is in the picture" % [id, v, b])
		port.size = Vector2i(1920, 1080)
		await frames(1)


func _clothes() -> void:
	await _make(Vector2i(1920, 1080))
	for l: Array in OwnColours.KEYS:
		for k: String in l: UiSettings.put(k, 0)
	eq(OwnColours.line(), "dress -1 -1 -1 -1 -1 -1", "nothing chosen: the game hears that")
	var a: Color = OwnColours.PALETTE[9]
	var b: Color = OwnColours.PALETTE[5]
	for c: Array in [[Color8(248, 24, 24), "his cap"], [Color8(150, 12, 14), "a fold of it"], [Color8(40, 170, 60), "Luigi's cap"]]:
		var out := OwnColours.dye(c[0], a, b)
		ok(out.b > out.r and out.b > out.g, "%s becomes purple" % c[1])
	for c: Array in [[Color8(248, 184, 136), "skin"], [Color8(104, 56, 24), "hair"], [Color8(120, 64, 24), "shoes"], [Color8(250, 250, 250), "gloves"], [Color8(16, 16, 16), "his moustache"], [Color8(248, 208, 40), "a button"]]:
		var out := OwnColours.dye(c[0], a, b)
		ok(absf(out.r - c[0].r) + absf(out.g - c[0].g) + absf(out.b - c[0].b) < 0.06, "%s stays" % c[1])
	var legs := OwnColours.dye(Color8(32, 72, 216), a, b)
	ok(legs.g > legs.b and legs.g > legs.r, "the overalls become green")
	ok(OwnColours.dye(Color8(248, 24, 24), a, b).get_luminance() > OwnColours.dye(Color8(150, 12, 14), a, b).get_luminance() + 0.05, "folds stay darker")
	app.show_only(MainMenu.options())
	var m := app.top() as MainMenu
	m._go(MainMenu.S.CLOTHES, 0)
	await frames(2)
	for v in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(3440, 1440)]:
		port.size = v
		await frames(1)
		m.now += 9.0
		_check_screen(m, "clothes %s" % v)
	port.size = Vector2i(1920, 1080)
	await frames(1)
	m.nav(&"down")
	m.nav(&"right")
	eq([UiSettings.num("cl_m_cap"), OwnColours.any(0), OwnColours.any(1)], [1, true, false], "right: the next colour")
	m.nav(&"left"); m.nav(&"left")
	eq(UiSettings.num("cl_m_cap"), OwnColours.PALETTE.size() - 1, "left of the first one is the last one")
	m.nav(&"up"); m.nav(&"right")
	eq(m.clothes.who, 1, "the first line turns the page to the other brother")
	for i in 3: m.nav(&"down")
	m.nav(&"right")
	eq(UiSettings.num("cl_l_legs"), 1, "the last row: Luigi's overalls")
	var tag := OwnColours.tag()
	eq(tag.length(), 7, "the colours go in front of the name")
	var told := {"game": {"players": [{"name": tag + "Jay", "place": 1}]}, "visit": {"names": [tag + "Ana", "Bo", "", ""]}, "error": tag + "Jay is not ready."}
	NetLink.undress(told)
	eq([told.game.players[0].name, told.game.players[0].dress, told.visit.names, told.visit.dresses, told.error], ["Jay", tag.substr(1), ["Ana", "Bo", "", ""], [tag.substr(1), "", "", ""], "Jay is not ready."], "and are taken off again")
	ok(OwnColours.meet([], 0, 1, {0: "", 1: "aaabcd"}) and not OwnColours.meet([], 0, 1, {0: "", 1: "aaabcd"}), "somebody else's colours are taken once")
	eq([OwnColours.number(1, 0), OwnColours.number(1, 1), OwnColours.number(1, 2), OwnColours.number(0, 0)], [1, 2, 3, OwnColours.own(0, 0)], "Luigi wears those of the one who plays him, Mario the own ones")
	eq(OwnColours.own(1, 2), 1, "the own setting stays")
	OwnColours.meet([1, 1, 2, 3], 0, 1, {1: "aaabcd"})
	eq(OwnColours.number(1, 2), 1, "whoever plays the same brother here sees the own colours")
	OwnColours.meet([2, 1, 0, 3], 0, 1, {0: "", 1: "", 2: "bcdaaa"})
	eq([OwnColours.number(0, 0), OwnColours.number(1, 2)], [1, 0], "the third player is Mario; Luigi of somebody without own colours is as he always was")
	OwnColours.theirs = {}
	eq(OwnColours.line().split(" ").size(), 7, "six numbers for the game")
	m.nav(&"alt")
	ok(not OwnColours.any(1) and OwnColours.any(0), "reset: this brother as he always was")
	for i in 3: m.nav(&"up")
	m.nav(&"left"); m.nav(&"alt")
	ok(not OwnColours.any(0) and OwnColours.tag() == "", "and the other one, then nothing goes with the name")
	m.nav(&"back")
	ok(m.state == MainMenu.S.OPTIONS and m._rows_of(3)[m.row].id == "clothes", "back is the row it was opened from")
	m._crew = 1; m.picked.clear(); m._go(MainMenu.S.WHO, 1)
	m.nav(&"alt")
	eq([m.state, m.clothes.who], [MainMenu.S.CLOTHES, 1], "from Choose a Character to the clothes of the one who is chosen")
	m.nav(&"back")
	eq([m.state, m.sel], [MainMenu.S.WHO, 1], "and back to him")


func _online_seats() -> void:
	_fake_input()
	fake.names = ["Xbox Controller", "Xbox Controller"]
	fake.same = true
	CoreInput.shared().poll()
	var f := FakeDirect.new()
	f.share = true
	app.make_providers = func() -> Array[NetProvider]: return [f]
	app.make_source = func(): game = FakeGame.new(); return game
	var m := _open("online") as MainMenu
	var o: MenuOnline = m.online
	o.game = 2
	o.board = ["nothing"]
	o.clip = -1                             # asked already
	pad(JOY_BUTTON_A)
	f.text = "VD3JdkqWn2mVx7Qp4RtYb81LsZc6Ua"
	f.opened()
	f.members[0].seats = 1
	f.members[0].id = "0"
	eq(o.seated().map(func(q: Dictionary) -> String: return q.pad), ["Xbox Controller"], "one player at this PC")
	await _room_check(m, "seats alone")
	pad(JOY_BUTTON_DPAD_LEFT)
	ok(not f.ways.has("seats"), "never less than one")
	pad(JOY_BUTTON_DPAD_RIGHT)
	eq([f.ways.get("seats"), o.seated().size(), CoreInput.shared().party], [2, 2, 2], "right: one more player here")
	pad(JOY_BUTTON_DPAD_RIGHT)
	eq(o.seated().map(func(q: Dictionary) -> String: return "%s, %s" % [q.name, q.pad]), ["Max, Xbox Controller", "Max (2), Xbox Controller", "Max (3), Keyboard and Mouse"], "everybody has a name and a controller")
	await _room_check(m, "seats three")
	f.ways.erase("seats")
	pad(JOY_BUTTON_DPAD_RIGHT)
	ok(not f.ways.has("seats") and UiSound.last == "no", "three at most: a friend has to fit in")
	f.members.append({"id": "2", "name": "Anna", "ready": true, "host": false, "me": false, "way": "direct", "seats": 1})
	f.changed.emit()
	eq([f.players(), f.own_first(), o._free(), o.all_ready()], [4, 0, false, true], "3 + 1")
	await _room_check(m, "seats 3 + 1")
	pad(JOY_BUTTON_DPAD_LEFT)
	eq([f.players(), o._free()], [3, true], "left: one less, and the seat is free again")
	eq(o._invitation(), f.text, "the next friend gets the first free place")
	f.members[1].seats = 2
	f.changed.emit()
	f.ways.erase("seats")
	pad(JOY_BUTTON_DPAD_RIGHT)
	ok(not f.ways.has("seats") and m._say_text == UiText.t("online.full"), "a fifth player is refused, with words")
	o.board[0] = "mine"
	o.copy()
	ok(o.board[0] == "mine", "and nobody else is invited")
	await _room_check(m, "seats 2 + 2")
	# Co-op has the same room: 2 + 1 + 1, everybody with his figure. Mario vs. Luigi stays with two
	f.settings = {"mode": "coop"}
	f.members[0].seats = 2
	f.members[1].seats = 1
	f.changed.emit()
	eq([o.for_four(), f.players(), o._free()], [true, 3, true], "co-op: a place is free for one more friend")
	await _room_check(m, "co-op 2 + 1")
	f.members.append({"id": "3", "name": "Cora", "ready": false, "host": false, "me": false, "way": "", "seats": 1})
	f.changed.emit()
	eq([f.players(), o._free(), o.seated().size(), o.all_ready()], [4, false, 4, false], "co-op 2 + 1 + 1: full, and one is not ready")
	await _room_check(m, "co-op 2 + 1 + 1")
	f.members.pop_back()
	f.settings = {"mode": "versus"}
	f.members[0].seats = 1
	f.changed.emit()
	eq([o.for_four(), o._free()], [false, false], "Mario vs. Luigi is full with two")
	f.settings = {}
	f.members[0].seats = 2
	f.members[1].seats = 2
	f.changed.emit()
	# In the match: two controllers of one kind, one is pulled out
	CoreInput.shared().keep_seats(true)
	var input := CoreInput.shared()
	var who := func() -> Array: input.poll(); return input.devices.map(func(d: CoreDevice) -> Array: return [d.index, input.seat(d)])
	eq(who.call(), [[-1, 0], [0, 0], [1, 1]], "both have a place, the keyboard helps player 1")
	fake.away = [0]
	eq(who.call(), [[-1, 0], [1, 1]], "without the first one the second stays player 2, and the keyboard plays for player 1")
	fake.away = []
	eq(who.call(), [[-1, 0], [0, 0], [1, 1]], "it comes back to its place")
	fake.away = [1]
	eq(who.call(), [[-1, 1], [0, 0]], "without the second one the keyboard is player 2")
	fake.names.append("PS5 Controller")
	eq(who.call(), [[-1, 0], [0, 0], [2, 1]], "another controller takes the empty place")
	input.keep_seats(false)
	fake.away = []
	fake.names.resize(2)
	input.party = 1
	input.poll()
	f.leave()


func _room_check(m: MainMenu, what: String) -> void:
	for v in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(3440, 1440)]:
		port.size = v
		await frames(1)
		m.now += 9.0
		_check_screen(m, "online %s %s" % [what, v])
	port.size = Vector2i(1920, 1080)
	await frames(1)


## The page Deluxe Look: every style, every part, and what is stored.
func _look_flow() -> void:
	await _make(Vector2i(1920, 1080))
	CoreOptions.set_deluxe_style("golden")
	ok(MenuLook.styles().size() >= 10 and MenuLook.title("golden") == "Golden Evening" and MenuLook.title("I_clay") == "Clay", "styles have proper names")
	eq(MenuLook.styles()[0], "meadow", "in a fixed order")
	ok(MenuLook.is_whole("J_paper") and not MenuLook.is_whole("mist"), "styles with a builder of their own are whole")
	eq(MenuLook.write(MenuLook.read("golden, sky=meadow, hills=golden")), "golden, sky=meadow", "a mix is written as short as possible")
	var m := _open("look") as MainMenu
	var seen := {}
	for n in MenuLook.styles().size():
		seen[CoreOptions.deluxe_style()] = true
		pad(JOY_BUTTON_DPAD_RIGHT)
	eq(seen.size(), MenuLook.styles().size(), "right goes through every style")
	eq(CoreOptions.deluxe_style(), "golden", "and around")
	pad(JOY_BUTTON_DPAD_UP)
	pad(JOY_BUTTON_DPAD_RIGHT)
	ok(CoreOptions.deluxe_style().begins_with("golden, sky="), "a part can be changed: " + CoreOptions.deluxe_style())
	pad(JOY_BUTTON_X)
	eq(CoreOptions.deluxe_style(), "golden", "Reset brings the style back")
	CoreOptions.set_deluxe_style("I_clay")
	m._build()
	pad(JOY_BUTTON_DPAD_RIGHT)
	ok(CoreOptions.deluxe_style() == "I_clay" and UiSound.last == "no", "a whole style cannot be mixed")
	pad(JOY_BUTTON_B)
	eq(m.state, MainMenu.S.OPTIONS, "Back to the options")
	CoreOptions.set_deluxe_style("golden")


func _bottom_screen() -> void:
	eq(RunnerSource.told({"scene": "other", "sub": "none"}, false).sub, "touch", "a scene without a name shows both screens")
	eq(RunnerSource.told({"scene": "other", "sub": "none"}, true).sub, "none", "but never a black one")
	eq(RunnerSource.told({"scene": "level", "sub": "panel"}, true).sub, "panel", "levels keep what the core says")
	eq(RunnerSource.told({"scene": "other", "kind": 385.0, "sub": "none"}, true).sub, "touch", "a minigame keeps both screens while one is black")
	eq(RunnerSource.told({"scene": "title"}, true).sub, "none", "older cores: black is not shown")
	eq(RunnerSource.told({"scene": "other", "kind": 13, "sub": "touch"}, false).sub, "none", "the card World 1-1 is one picture from its start on")


func _wiiu_wait() -> void:
	await _until(func(): return not app.top() is WiiUImport)


## Own Wii U files, with made-up folders in the test folder.
func _wiiu_flow() -> void:
	await _make(Vector2i(1920, 1080))
	var before := FileAccess.get_file_as_string(WiiUFiles.NOTE) if FileAccess.file_exists(WiiUFiles.NOTE) else ""
	WiiUFiles.forget()
	var base := UiSettings.path.get_base_dir().replace("\\", "/") + "/wiiu"
	var actors := base + "/game/" + WiiUFiles.ACTORS
	DirAccess.make_dir_recursive_absolute(actors)
	DirAccess.make_dir_recursive_absolute(base + "/empty")
	var put := func(path: String, tag: String):
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(tag + "xxxxxxxx")
	for d in [actors, base + "/empty"]:
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d + "/" + f)
	eq(WiiUFiles.check(base + "/empty").key, "none", "an empty folder")
	put.call(base + "/empty/00000001.app", "????")
	eq(WiiUFiles.check(base + "/empty").key, "locked", "a folder with encrypted files")
	put.call(actors + "/MarioMdl.szs", "????")
	eq(WiiUFiles.check(base + "/game").key, "locked", "files that cannot be read")
	put.call(actors + "/MarioMdl.szs", "Yaz0xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx")
	var r := WiiUFiles.check(base + "/game/content/Common")
	ok(r.root == base + "/game" and r.key == "some" and r.ready > 0 and r.ready < r.all, "a folder further inside is understood: %s" % r)
	eq(WiiUFiles.check(base).root, base + "/game", "and one above it")
	_open("options3")
	next_file = base + "/empty"
	_row("wiiu")
	key(KEY_ENTER)
	ok(app.top() is AskScreen, "Options asks: folder or zip")
	_check_screen(app.top(), "Wii U folder or zip")
	key(KEY_ENTER)
	await _wiiu_wait()
	ok(app.top() is AskScreen and app.top().text.contains("still packed") and WiiUFiles.root() == "", "an encrypted dump is explained and not kept")
	_check_screen(app.top(), "Wii U files refused")
	key(KEY_ENTER)
	next_file = base + "/game"
	key(KEY_ENTER)
	key(KEY_ENTER)
	await _wiiu_wait()
	ok(app.top() is AskScreen and WiiUFiles.root() == "", "files that cannot be read are not kept")
	key(KEY_ENTER)
	# The letters of the menus lie in a folder with the name of the region (issue 55: with a European copy the style could not be chosen)
	var letters := "US/font/redpro_MessageFontOutline_42.szs"
	for at: String in ["EU/font", "EU/English/font", "JP/font"]:
		var copy := base + "/region_" + at.replace("/", "_")
		DirAccess.make_dir_recursive_absolute(copy + "/" + WiiUFiles.ACTORS)
		DirAccess.make_dir_recursive_absolute(copy + "/content/" + at)
		put.call(copy + "/" + WiiUFiles.ACTORS + "/MarioMdl.szs", "Yaz0xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx")
		put.call(copy + "/content/" + at + "/" + letters.get_file(), "Yaz0")
		eq(WiiUFiles._where(WiiUFiles._source(copy), letters), copy + "/content/" + at + "/" + letters.get_file(), "letters in " + at)
		eq(WiiUFiles._where({"zip": "a.zip", "names": {(at + "/" + letters.get_file()).to_lower(): "x/content/" + at}}, letters), "x/content/" + at, "in a zip, too: " + at)
	var part := WiiUFiles._source(base + "/region_EU_font")
	ok(not letters in WiiUFiles.lacks(part) and "Common/layout/Common.szs" in WiiUFiles.lacks(part) and "Common/course_res_pack/1-1.szs" in WiiUFiles.lacks(part), "what a copy does not have is known: %s" % WiiUFiles.lacks(part))
	ok(letters in WiiUFiles.lacks(WiiUFiles._source(base + "/game")), "letters that are nowhere are missing")
	# Files that 1.0.4 read: the style works, and the game asks for them once more, one time
	var old := base + "/old"
	for d in [WiiUFiles.ACTORS, "menu", "scenery"]: DirAccess.make_dir_recursive_absolute(old + "/" + d)
	for f in ["menu/menu.json", "scenery/1-1_1.bin"]: put.call(old + "/" + f, "{}")
	if FileAccess.file_exists(old + "/" + WiiUFiles.MADE_BY): DirAccess.remove_absolute(old + "/" + WiiUFiles.MADE_BY)
	WiiUFiles.use(old)
	ok(WiiUFiles.has_style() and WiiUFiles.is_older(), "files of an older version are known")
	app.show_only(MainMenu.new())
	UiSettings.values.wiiu_asked = 0
	StyleScreen.ask_again(app)
	ok(app.top() is AskScreen and app.top().items.size() == 3, "the Wii U style asks for them once more")
	_check_screen(app.top(), "Wii U files once more")
	pad(JOY_BUTTON_B)
	ok(app.top() is MainMenu and WiiUFiles.root() == old, "Not Now goes on with the ones that are there")
	StyleScreen.ask_again(app)
	ok(app.top() is MainMenu, "it is asked once")
	UiSettings.values.wiiu_asked = 0
	put.call(old + "/" + WiiUFiles.MADE_BY, "2\n/somewhere\n")
	ok(WiiUFiles.is_older(), "files that 1.0.5 and 1.0.6 read have no faces of the Toads")
	put.call(old + "/" + WiiUFiles.MADE_BY, "%d\n/somewhere\n" % WiiUFiles.MADE_NOW)
	StyleScreen.ask_again(app)
	ok(app.top() is MainMenu and not WiiUFiles.is_older(), "files of this version are fine")
	WiiUFiles.forget()
	for path in OS.get_environment("VD_WIIU").split("|", false):      # real ones of whoever runs the tests
		next_file = path
		WiiUFiles.forget()
		_open("options3")
		_row("wiiu")
		key(KEY_ENTER)
		if path.get_extension() == "zip":
			key(KEY_RIGHT)
		key(KEY_ENTER)
		var t := Time.get_ticks_msec()
		await _wiiu_wait()
		print("  %s: %d ms, %s" % [path.get_file(), Time.get_ticks_msec() - t, app.top().text])
		eq(WiiUFiles.root(), WiiUFiles.COPY, "%s is copied and kept" % path.get_file())
		_check_screen(app.top(), "Wii U files found")
		key(KEY_ENTER)
		app.show_only(FirstStart.new())
		WiiUFiles.forget()
		app._dropped(PackedStringArray([path]))
		var s := app.top() as FirstStart
		eq(s.wiiu, FirstStart.CHECK, "dropped on the first screen it goes to step 2")
		await _until(func(): return s.wiiu != FirstStart.CHECK)
		eq(s.wiiu, FirstStart.READY, "and is ready there")
		WiiUFiles.forget()                         # stopped on the way, then again: it goes on
		s.take_wiiu(path)
		while WiiUFiles.busy() and WiiUFiles.progress() < 0.3:
			OS.delay_msec(1)
		WiiUFiles.cancel()
		await _until(func(): return s.wiiu != FirstStart.CHECK)
		ok(WiiUFiles.result().key == "cancelled" and WiiUFiles.root() == "", "Cancel stops it and nothing is used: %s" % WiiUFiles.result().key)
		var had := DirAccess.get_files_at(WiiUFiles.PART + "/" + WiiUFiles.ACTORS).size()
		s.take_wiiu(path)
		await _until(func(): return s.wiiu != FirstStart.CHECK)
		ok(had > 0 and s.wiiu == FirstStart.READY and not DirAccess.dir_exists_absolute(WiiUFiles.PART), "the second try goes on (%d files were there) and cleans up" % had)
		WiiUFiles.forget()
		var spare := WiiUFiles.spare
		WiiUFiles.spare = 1 << 60
		s.take_wiiu(path)
		await _until(func(): return s.wiiu != FirstStart.CHECK)
		ok(s.wiiu == FirstStart.WRONG and s.wiiu_message.contains("disk space"), "a full disk is explained")
		WiiUFiles.spare = spare
		_check_screen(s, "first start with Wii U files")
	WiiUFiles.use(base + "/game")
	_open("options3")
	_row("wiiu")
	key(KEY_ENTER)
	_check_screen(app.top(), "Wii U files again")
	key(KEY_RIGHT)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	eq(WiiUFiles.root(), "", "Do Not Use forgets them")
	next_file = ""
	if before != "":
		WiiUFiles.use(before)


## Closing right after the start must not leave a thread behind that waits for ever.
## A GameCube controller in PC mode is no Switch controller: A is OK, wherever it lies.
func _gamecube_pad() -> void:
	ok(UiNav.is_gamecube("Nintendo GameCube Controller") and UiNav.is_gamecube("MAYFLASH Adapter") and not UiNav.is_gamecube("Nintendo Switch Pro Controller"), "GameCube names")
	eq([UiNav.GAMECUBE[JOY_BUTTON_A], UiNav.GAMECUBE[JOY_BUTTON_X]], [&"accept", &"back"], "A is OK, B is back")


## A file chosen with a controller only.
func _pick_flow() -> void:
	await _make(Vector2i(1280, 720))
	var home := OS.get_user_data_dir().path_join("pick_test")
	for n in 12: DirAccess.make_dir_recursive_absolute(home.path_join("a folder/part %d" % n))
	for f in ["game.nds", "Other.ZIP", "picture.png"]: FileAccess.open(home.path_join(f), FileAccess.WRITE).store_string("x")
	PickScreen.start_places = [["Home", home]]
	PickScreen.last.clear()
	app.show_only(FirstStart.new())
	await frames(1)
	var got := []
	UiNav.device = "xbox"
	var own: Callable = app.picker
	app.picker = Callable()
	app.pick_file("rom", func(p: String): got.append(p))
	await frames(1)
	var s := app.top() as PickScreen
	ok(s != null and s.item("row0").label == "Home" and not s.can_focus(s.items[1]), "controller: own list with the places")
	s.nav(&"accept")
	ok([0, 1, 2].map(func(n: int) -> String: return s.items[n].label) == ["a folder", "game.nds", "Other.ZIP"] and not s.can_focus(s.items[3]), "folders first, then only files that fit")
	s.nav(&"accept")
	for n in 11: s.nav(&"down")
	ok(s.focused().label == "part 11" and s._top == 4, "the list moves on, %s %d" % [s.focused().label, s._top])
	s.nav(&"back")
	ok(s.focused().label == "a folder", "back: on the folder that was left")
	s.nav(&"down")
	s.nav(&"accept")
	ok(got == [home.path_join("game.nds")] and app.top() is FirstStart, "the file is given to who asked: %s" % str(got))
	app.pick_file("rom", func(p: String): got.append(p))
	await frames(1)
	s = app.top()
	s.folder = home.path_join("a folder/part 3")
	s._read()
	for n in 3: s.nav(&"accept")
	s._take(0)
	ok(app.top() == s and got.size() == 1 and s._names.is_empty(), "OK in a folder without a fitting file does nothing")
	s.nav(&"back")
	ok(s.focused().label == "part 3", "back leaves the empty folder")
	s._finish("")
	PickScreen.last["rom"] = home
	got.pop_back()
	app.pick_file("save_out", func(p: String): got.append(p))
	await frames(1)
	s = app.top()
	s.nav(&"accept")
	s._here()
	ok(got[-1] == home.path_join("New Super Mario Bros.sav"), "a folder for the save file: %s" % got[-1])
	app.pick_file("rom", func(p: String): got.append(p))
	await frames(1)
	s = app.top()
	s.back()
	s.back()
	ok(app.top() is FirstStart and got.size() == 2, "back leaves without a choice")
	app.picker = own
	PickScreen.start_places = []


## Up Up Down Down Left Right Left Right, B A or A B in the main menu.
func _secret_flow() -> void:
	await _make(Vector2i(1280, 720))
	app.show_only(MainMenu.new())
	await frames(2)
	var code: Array[StringName] = [&"up", &"up", &"down", &"down", &"left", &"right", &"left", &"right"]
	var enter := func(last: Array) -> void:
		for a: StringName in code: app._steps([a] as Array[StringName], false)
		for a: StringName in last: app._steps([a] as Array[StringName], false)
	enter.call([&"back", &"accept"])
	ok(app.egg.faces.size() == 1 and not app.egg.faces[0].walter and _menu().state == MainMenu.S.TITLE, "the code with B A brings Bailey, the menu stays where it is")
	enter.call([&"accept", &"back"])
	ok(app.egg.faces.size() == 2 and app.egg.faces[1].walter, "with A B Walter comes, too")
	app._steps([&"up", &"up", &"down", &"left", &"right", &"left", &"right", &"back"] as Array[StringName], false)
	eq(app.egg.faces.size(), 2, "a wrong code brings nobody")
	for n in 400: app.egg._process(0.05)
	ok(app.egg.faces.all(func(f: Dictionary) -> bool: return Rect2(Vector2.ZERO, app.size).has_point(f.at)), "the faces stay in the picture")
	ok(app.egg.click(app.egg.faces[1].at) and app.egg.faces[1].v.length() > app.size.y, "a click slings one away")
	var seen := UiEgg.new()
	add_child(seen)
	var done := 0
	for name: String in ["up", "up", "down", "down", "left", "right", "left", "right", "b", "a"]:
		done += int(seen.watch(1 << CoreNames.ACTIONS.find(name)))
		seen.watch(0)
	eq(done, 1, "the code in the game, with held buttons")
	seen.queue_free()
	app.show_only(FirstStart.new())
	await frames(2)
	ok(app.egg.faces.is_empty(), "outside the main menu they are gone")


func _close_flow() -> void:
	for i in 6:
		await _make(Vector2i(1920 + i, 1080))        # another size: nothing is ready from the last time
		MenuDraw.refresh()
		MenuBack.refresh()
		_open("title")
		await frames(i)
		var t := Time.get_ticks_msec()
		port.queue_free()
		port = null
		await frames(1)
		ok(UiWork._tasks.is_empty() and Time.get_ticks_msec() - t < 3000, "closed after %d frames, no work left" % i)
		UiWork.stop = false


## Everything the runner may ask the core for also goes through the UI's gate.
func _gate() -> void:
	if not CoreNative.available():
		print("  no native core here: gate not checked")
		return
	for m in ClassDB.class_get_method_list(&"NsmbCore", true):
		ok(RunnerSource.Gate.new().has_method(m.name), "RunnerSource.Gate passes on %s()" % m.name)


## One menu for everything: Start opens ours, and what only the menu of the DS had is in it. The Original styles keep both.
func _one_menu() -> void:
	_fake_input()
	for style_now: int in [UiStyles.NEW_UI, UiStyles.DELUXE, UiStyles.ORIGINAL]:
		await _make(Vector2i(1920, 1080), "level")
		UiStyles.use(style_now)
		await frames(3)
		var one := style_now != UiStyles.ORIGINAL
		ok(CoreInput.start_is_menu == one, "%s: Start is %s" % [UiStyles.IDS[style_now], "ours" if one else "the game's"])
		for may: int in [0, 1, 2]:
			game.d["may"] = may
			await frames(2)
			app.open_menu()
			await frames(2)
			ok((app.top().item("map") != null) == (one and may == 1) and (app.top().item("save") != null) == (one and may == 2), "%s, the game offers %d: exactly that is in the menu" % [UiStyles.IDS[style_now], may])
			for i in app.top().items: ok(i.rect.end.y < 660.0, "above the line of the buttons")
			app.resume()
			await frames(2)
		fake.down["0 b6"] = true
		await frames(3)
		ok((app.top() is PauseScreen) == one, "%s: Start pressed" % UiStyles.IDS[style_now])
		ok(CoreInput.shared().read_pads()[0] & CoreInput.START == (0 if one else CoreInput.START) or app.top() != null, "and the game %s it" % ["does not see" if one else "sees"])
		fake.down.clear()
	CoreInput.start_is_menu = false


## The menu over the game in every shape of window: its buttons stay above the help bar.
func _pause_shapes() -> void:
	var before := UiStyles.now()
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1200), Vector2i(1024, 768), Vector2i(2560, 1080)]:
		for look: int in [UiStyles.ORIGINAL, UiStyles.WIIU, UiStyles.DELUXE]:
			await _make(size, "level")
			UiStyles.use(look)
			game.d["may"] = 3
			await frames(2)
			app.open_menu()
			await frames(2)
			var s: PauseScreen = app.top()
			ok(s._top() + s.high() <= s.V.y - s.y0() - 78.0 and s.items[0].rect.position.y >= 60.0, "%s, %s: %s to %s" % [size, UiStyles.IDS[look], s.items[0].rect.position.y, s.items[-1].rect.end.y])
			for i in s.items.size():
				for j in i: ok(not s.items[i].rect.grow(5.0).intersects(s.items[j].rect), "%s: room between %s and %s" % [size, s.items[i].id, s.items[j].id])
			var seen := {0: true}; var next := [0]
			while not next.is_empty():
				var from: int = next.pop_back()
				for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					s.focus = from
					var to := s.neighbour(way)
					if not seen.has(to): seen[to] = true; next.append(to)
			ok(seen.size() == s.items.size(), "every button can be reached: %d of %d" % [seen.size(), s.items.size()])
			app.resume()
			await frames(1)
	UiStyles.use(before)


## Save states: the page with the eight places, F5 and F7, and what is said when it does not work.
func _states() -> void:
	SaveStates.folder = "user://test_states"
	var newer_slot := SaveStates.path(NativeCampaign.MODE, 1)
	ok(newer_slot != SaveStates.path("vanilla", 1) and newer_slot != SaveStates.path("deluxe", 1), "Newer has separate save states")
	for n in SaveStates.PLACES: SaveStates.remove("vanilla", n + 1)
	var bytes := PackedByteArray(); bytes.resize(70000); bytes.fill(7)
	for look: int in [UiStyles.ORIGINAL, UiStyles.WIIU]:
		await _make(Vector2i(1920, 1080), "level")
		UiStyles.use(look)
		var press := func(code: Key) -> void:
			var e := InputEventKey.new(); e.physical_keycode = code; e.pressed = true
			app._input(e)
		await frames(2)
		press.call(KEY_F7)
		ok(game.loaded.is_empty() and app._toast == UiText.t("state.none"), "F7 with nothing kept says so")
		press.call(KEY_F5)
		ok(app._toast == UiText.t("state.busy") and SaveStates.look("vanilla", 1).is_empty(), "the game is saving: said, and nothing is kept")
		game.kept = bytes
		press.call(KEY_F5)
		eq(app._toast, UiText.t("state.kept"), "F5 keeps it")
		press.call(KEY_F7)
		ok(game.loaded == [bytes], "F7 gives the same bytes back")
		app.open_menu(); await frames(2)
		var row: UiItem = app.top().item("states")
		if not ok(row != null, "it is in the menu"): return
		app.top().accept(row); await frames(2)
		if not ok(app.top() is StateScreen and app.top().items.size() == 8, "eight places"): return
		app.top().take(3); await frames(1)
		ok(app.top() is StateScreen and not SaveStates.look("vanilla", 3).is_empty(), "an empty place takes the game at once")
		app.top().take(3); await frames(1)
		ok(app.top() is AskScreen and app.top().items.size() == 4, "a used one asks: load, save, delete, back")
		game.takes = 5
		app.top().accept(app.top().items[0]); await frames(1)
		ok(app.top() is AskScreen and app.top().text == UiText.t("state.version"), "another version: said, and the menu stays")
		app.top().accept(app.top().items[0]); await frames(1)
		game.takes = 0
		app.top().take(3); await frames(1)
		app.top().accept(app.top().items[2]); await frames(1)
		ok(app.top() is StateScreen and SaveStates.look("vanilla", 3).is_empty(), "deleted")
		app.top().take(1); await frames(1)
		app.top().accept(app.top().items[0]); await frames(2)
		ok(app.top() == null and game.loaded.size() == 3, "loaded from the menu: the game goes on")
		game.d["scene"] = "title"; await frames(3)
		ok(not app.can_states(), "not at the title")
		SaveStates.remove("vanilla", 1)


## The extra buttons with the player's own bindings, read through scripts/core.
func _pads() -> void:
	_fake_input()
	await _make(Vector2i(1920, 1080), "level")
	await frames(2)
	fake.down["0 b8"] = true
	await frames(2)
	fake.down.clear()
	await _hold_frames()
	eq(game.touches, [HudView.ITEM_SPOT] as Array[Vector2i], "the bound button uses the item")
	fake.down["0 b4"] = true
	await frames(2)
	ok(app.top() is PauseScreen, "Select opens the menu while Menu has no button")
	fake.down.clear()
	# A report of 27 Dec: after the menu no button worked for the rest of the session. The release of a button can get lost
	app.nav._held["b7.0"] = &"accept"
	app.resume()
	var began := Time.get_ticks_msec()
	while game.paused and Time.get_ticks_msec() - began < 3000: await frames(1)
	ok(not game.paused, "a button whose release never came does not stop the game for good")
	ok(app.nav._held.is_empty(), "and it is forgotten")
	app.open_menu()
	await frames(2)
	key(KEY_ESCAPE)
	await frames(3)
	ok(app.stack.is_empty(), "closed again")
	CoreInput.shared().devices[1].profile.bind("menu", 0, "b5")
	fake.down["0 b4"] = true
	await frames(2)
	ok(app.stack.is_empty(), "with its own button, Select is left to the game")
	fake.down = {"0 b5": true}
	await frames(2)
	ok(app.top() is PauseScreen, "and the bound button opens the menu")
	fake.down.clear()
	app.resume()
	# Minigame: both sticks move the pointer, A touches, and stick bindings do not fire
	await _make(Vector2i(1920, 1080), "minigame")
	await frames(2)
	var x := app.view.pointer.x
	fake.down["0 a0"] = 1.0
	await _hold_frames(0.2)
	ok(app.view.pointer.x > x + 5, "the left stick moves the pointer in minigames")
	fake.down = {"0 a3": -1.0}
	game.touches.clear()
	await _hold_frames(0.1)
	ok(game.touches.is_empty(), "pushing the right stick only moves the pointer")
	fake.down = {"0 b1": true}
	await frames(3)
	ok(game._down, "A touches at the pointer")
	fake.down.clear()
	await frames(3)
	ok(not game._down, "and lets go")
	# Pages that take buttons: A is A there, the Touch button still touches
	game.d["kind"] = 5
	await frames(2)
	game.touches.clear()
	fake.down = {"0 b1": true}
	await frames(3)
	ok(game.touches.is_empty(), "A does not touch on the rules page of Mario vs. Luigi")
	fake.down = {"0 b8": true}
	await frames(3)
	eq(game.touches.size(), 1, "the Touch button does")
	fake.down.clear()
	await frames(3)
	# The game's action on the lower screen (bonus rooms)
	await _make(Vector2i(1920, 1080), "level")
	var a := app.view.top.texture
	game.swapped = true
	app.view.tap(HudView.ITEM_SPOT)
	await _hold_frames(0.15)
	ok(app.view.top.texture == a and app.view.top.visible, "one screen follows the action")
	ok(game.touches.is_empty(), "and nothing is touched then, as on the DS")


# --- Quick play and open games ------------------------------------------------------------------

func _quick_flow() -> void:
	await _make(Vector2i(1280, 720))
	UiSettings.values.met = 0
	UiSettings.values.nicked = 1               # the name was asked for before
	var made: Array[FakeVisit] = []
	QuickScreen.stand_in = func() -> NetProviderVisit:
		made.append(FakeVisit.new())
		return made[-1]
	var played := FakeGame.new("map")
	played.auto = false
	var core := FakeVisit.Line.new()
	played.core = core
	app.make_source = func() -> GameSource: return played
	app.show_only(MainMenu.at_state(MainMenu.S.GAME))
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	ok(app.top() is AskScreen and (app.top() as AskScreen).text == UiText.t("join.address"), "the first time it says what others can see")
	pad(JOY_BUTTON_B)
	ok(app.top() is MainMenu and made.is_empty(), "Back: nothing is looked for")
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_A)
	ok(app.top() is QuickScreen, "Play: it looks for a game")
	eq(UiSettings.num("met"), 1, "and it is not asked again")
	pad(JOY_BUTTON_A)
	ok(app.top() is QuickScreen, "a second press by accident does nothing")
	await frames(8)
	eq(made[0].asked, [["", false]], "the search has begun")
	var q := app.top() as QuickScreen
	eq(q.words, UiText.t("quick.look"), "nobody yet")
	made[0].answer = {"found": 1}
	await frames(2)
	eq(q.words, UiText.t("quick.one"), "somebody")
	ok(q.left > QuickScreen.KNOCKS, "and more time")
	q.now = 5.0
	pad(JOY_BUTTON_B)
	ok(app.top() is MainMenu and made[0].gone == 1, "Back ends the search")
	pad(JOY_BUTTON_A)
	await frames(8)
	q = app.top() as QuickScreen
	made[1].answer = {"found": 0, "blocked": true}
	q.now = 7.0
	q.until = 40.0
	await frames(2)
	ok(app.top() is AskScreen and (app.top() as AskScreen).text == UiText.t("quick.blocked"), "a network that lets nothing through is said")
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_A)
	await frames(8)
	(app.top() as QuickScreen).now = 5.0
	(app.top() as QuickScreen).until = 0.0
	await frames(3)
	ok(app.view.game == played and app.stack.is_empty(), "nobody has a game: the own one begins")
	eq(played.opened, [0, 0], "the file that was played last")
	eq(made[2].gone, 1, "the search has ended")
	await get_tree().create_timer(0.4).timeout
	ok("visit open 2 0" in core.said, "and everybody may join: %s" % [core.said.slice(-2)])
	eq(UiSettings.num("join"), 0, "the option stays as it was")
	app.leave_game()
	QuickScreen.stand_in = func() -> NetProviderVisit: return FakeVisit.new()


func _join_flow() -> void:
	await _make(Vector2i(1280, 720), "level")
	UiSettings.values.nicked = 1
	var core := FakeVisit.Line.new()
	game.core = core
	game.d.merge({"kind": 3, "turn": 1}, true)
	app.view.refresh()
	UiSettings.values.met = 1
	UiSettings.values.nicked = 1
	await get_tree().create_timer(0.25).timeout
	eq(core.said.size(), 0, "as it comes nobody can join, and nothing is asked")
	app.open_menu()
	var row: UiItem = app.top().item("join")
	ok(row != null and row.label.ends_with(UiText.t("join.0")), "the menu says who can join")
	app.top().accept(row)
	var s := app.top() as JoinScreen
	eq(s.focused().id, "who0", "Nobody is chosen")
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	eq([app.open_play.who, UiSettings.num("join")], [1, 1], "Friends")
	ok("visit open 1 0" in core.said, "the game is open for friends")
	ok(core.said.any(func(l: String) -> bool: return l.begins_with("visit who ") and l.length() == 42), "with a number of this PC")
	core.visit = {"role": "host", "open": 1, "code": "K7QX9M", "visitors": [], "names": ["Player", "", "", ""], "events": [], "free": 3}
	await get_tree().create_timer(0.25).timeout
	ok(s.item("copy").rect.has_area(), "the code can be copied")
	ok(not s.item("rivals").rect.has_area(), "rivals only with Anyone")
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	await frames(2)
	ok("visit open 2 0" in core.said and s.item("rivals").rect.has_area(), "Anyone")
	core.visit.merge({"open": 2, "visitors": [{"seat": 1, "count": 1, "name": "Cora", "ping": 40, "rival": false, "who": "0123456789abcdef0123456789abcdef"}], "events": [{"n": 1, "what": "in", "seat": 1, "name": "Cora"}], "names": ["Player", "Cora", "", ""]}, true)
	await get_tree().create_timer(0.25).timeout
	eq(app._toast, UiText.t("join.said.in") % "Cora", "a line says who came")
	ok(game.company, "the game is told that its time goes on")
	ok(not app.can_states(), "save states rest")
	eq(s.item("guest0").label, "Cora", "she is on the page")
	s.accept(s.item("guest0"))
	(app.top() as AskScreen).accept(app.top().items[0])
	ok("visit remove 1" in core.said, "she can be sent home")
	s.accept(s.item("guest0"))
	(app.top() as AskScreen).accept(app.top().items[1])
	ok("visit block 1" in core.said and OpenPlay.kept().blocked.any(func(b: Dictionary) -> bool: return b.name == "Cora"), "and kept away for good")
	pad(JOY_BUTTON_B)
	ok(app.top() is PauseScreen, "Back leads to the menu")
	app.resume()
	eq(game.connection().get("name", "") if false else app.open_play._friend().name, "Cora", "the sign says who is there")
	eq(app.leave_text(), "pause.leave.open", "leaving: the others play on")
	core.visit.visitors = []
	core.visit.events.append({"n": 2, "what": "out", "seat": 1, "name": "Cora"})
	await get_tree().create_timer(0.25).timeout
	ok(not game.company, "she left")
	eq(app.leave_text(), "pause.leave.auto", "leaving now ends it for nobody else, and the map has saved")
	UiSettings.put("autosave", 0)
	eq(app.leave_text(), "pause.leave", "without autosave: what came after the last save is lost")
	var st := GameState.new(); st.scene = "map"
	ok(not PlayView.saves_itself(["scene"], st, 0), "switched off: only where the DS asks")
	UiSettings.put("autosave", 1)
	ok(PlayView.saves_itself(["scene"], st, 0) and not PlayView.saves_itself([], st, 0), "the map saves once it is reached")
	ok(not PlayView.saves_itself(["scene"], st, 1), "a visitor leaves it to the first player")
	st.scene = "level"
	ok(not PlayView.saves_itself(["scene"], st, 0), "a level does not save")
	app.online_with = NetProvider.new()
	eq(app.leave_text(), "pause.leave.auto", "also in a room of friends whom everybody has left")
	app.open_play.seen = {}
	eq(app.leave_text(), "pause.leave.online", "a match ends for both")
	app.online_with = null
	# As a guest: the line breaks, comes back, breaks for good
	core.visit = {"role": "guest", "state": "playing", "was_in": true, "seat": 1, "count": 1, "ping": 30, "names": ["Anna", "Player", "", ""], "events": [], "code": "K7QX9M"}
	await get_tree().create_timer(0.3).timeout
	eq(OpenPlay.lost_game(), "K7QX9M", "the game can be found again after a crash")
	eq(app.view.st.me, 1, "he is player 2")
	core.visit.state = "again"
	await get_tree().create_timer(0.4).timeout
	ok(app.stack.is_empty(), "a short break is not worth a word")
	for i in 40:                            # a busy PC draws fewer pictures
		if not app.top() is WaitScreen: await get_tree().create_timer(0.1).timeout
	ok(app.top() is WaitScreen, "a longer one says that it connects again")
	pad(JOY_BUTTON_A)
	eq(core.said[-1], "visit alone", "he can play on alone")
	pad(JOY_BUTTON_B)
	ok(app.top() is AskScreen, "Back asks before he leaves")
	core.visit.state = "playing"
	await get_tree().create_timer(0.25).timeout
	ok(app.stack.is_empty() and app.view.game == game, "the line is back: the game goes on")
	core.visit.merge({"state": "ended", "message": "You were sent home."}, true)
	await get_tree().create_timer(0.25).timeout
	ok(app.view.game == null and app.top() is AskScreen and (app.top() as AskScreen).text == UiText.t("join.end.sent"), "the end is said in one sentence")
	eq(OpenPlay.lost_game(), "", "and nothing is kept")
	# After a crash
	OpenPlay.kept().again = {"code": "K7QX9M", "at": Time.get_unix_time_from_system() - 30.0}
	app.show_only(MainMenu.at_state(MainMenu.S.GAME))
	app.open_play.ask_again()
	eq(app.top().focused().id, "choice0", "Yes is chosen first")
	pad(JOY_BUTTON_B)
	ok(app.top() is MainMenu, "Back means No")
	app.open_play.ask_again()
	ok(app.top() is MainMenu, "asked only once")
	OpenPlay.kept().again = {"code": "K7QX9M", "at": Time.get_unix_time_from_system() - 3000.0}
	app.open_play.ask_again()
	ok(app.top() is MainMenu, "not after a long time")
	# Join on Discord
	UiSettings.values.join = 0
	var f := FakeProvider.new()
	f.known_as = "code"
	app.make_providers = func() -> Array: return [f]
	app.join_room("K7QX9M")
	await frames(3)
	ok(app.top() is MainMenu and _menu().state == MainMenu.S.ONLINE and f.ways.get("join", "") == "k7qx9m", "Join on Discord in the menus: no question, %s" % [f.ways])
	app.show_only(MainMenu.at_state(MainMenu.S.GAME))
	app.play_mode("vanilla")
	game.d.merge({"kind": 3, "turn": 1}, true)
	app.view.refresh()
	f.ways.clear()
	app.join_room("K7QX9M")
	ok(app.top() is AskScreen, "in the own running game: one question")
	app.top().accept(app.top().items[0])
	await frames(3)
	ok(app.top() is MainMenu and f.ways.get("join", "") == "k7qx9m", "and he joins")
	app.show_only(FirstStart.new())
	f.ways.clear()
	app.join_room("K7QX9M")
	await frames(2)
	ok(app.top() is FirstStart and not f.ways.has("join"), "while there is no game file it waits")
	app.show_only(MainMenu.at_state(MainMenu.S.TITLE))
	await frames(4)
	ok(f.ways.get("join", "") == "k7qx9m", "and happens as soon as the menu is there")
