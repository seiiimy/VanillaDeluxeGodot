extends Node
## Plays a friend match with the whole program, from the menu to the result screen. Start it twice:
##   VD_ROLE=host|guest  VD_OUT=folder of this copy  VD_MEET=file for the invitation  VD_ROM=path of the ROM
##   VD_BAD="75 5 0.02"  simulated connection: one way delay ms, average jitter ms, loss
##   VD_DELUXE=1              co-op in the Deluxe mode
##   VD_CASE=match (default)  menu to result, rematch to the second result, leave
##           wrong_text version rom   the guest's text has a mistake, or the programs do not fit: the players must be told why
##           quit                    the guest's program ends in the match: the host must be told
##           cable2 cable20 cable40  nothing gets through for so many seconds in the match
##           crash                   the guest's program is killed in the match, without a goodbye
##           pause                   the guest opens the menu over the game for 5 seconds: the match goes on
##           stalls                  the guest's display stands still again and again for 100 to 500 ms
##           coop                    the campaign in file 2 of the host (VD_SAVE = a .sav for his folder): into a level, then both
##                                   pick each other up and throw for VD_SECONDS (60)
##   VD_MASH=1 wild buttons in the match
##   VD_MATCHES=2 how many matches in a row     VD_LOOK=classic|deluxe     VD_FPS=60 picture rate of this copy
## Exit code 0 when the result screen came, both programs stayed equal and the player's save files were left alone.

## Buttons as in core/coop/tests: scene kind, its n-th start, step after it, held so many steps, buttons.
## 6 = characters, 5 = rules and stage, 3 = the match, 10 = result
const A := 1
const RIGHT := 0x10
const LEFT := 0x20
const Y := 0x800
const KEYS := {
	"host": [[6, 1, 80, 4, A], [5, 1, 150, 4, LEFT], [5, 1, 160, 4, A], [5, 1, 180, 4, LEFT], [5, 1, 190, 4, A], [5, 1, 220, 3, LEFT], [5, 1, 227, 3, LEFT],
		[5, 1, 240, 4, A], [5, 1, 260, 4, A]],       # and A again and again until the match begins
	"guest": [[3, 1, 100, 9000, RIGHT | Y]],     # runs into every hole until all lives are gone
}
const RESULT := 10
const PLACES := {"cable2": 2.0, "cable20": 20.0, "cable40": 40.0}

var role := OS.get_environment("VD_ROLE")
var seat := int(OS.get_environment("VD_SEAT")) if OS.has_environment("VD_SEAT") else int(role != "host")
var party := clampi(int(OS.get_environment("VD_COUNT")), 2, 4)
var saw_party := false
var earn_mask := int(OS.get_environment("VD_EARN_MASK")) if OS.has_environment("VD_EARN_MASK") else 8
var one_screen_at := int(OS.get_environment("VD_ONE_SCREEN_AT"))
var view_style := -1
const TEST_SIZES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]
var warp_guest := OS.get_environment("VD_WARP_GUEST")
var course_cell := int(OS.get_environment("VD_COURSE_CELL")) if OS.has_environment("VD_COURSE_CELL") else 1
const NAMES := ["Anna", "Ben", "Cam", "Dev"]
var out := OS.get_environment("VD_OUT")
var meet := OS.get_environment("VD_MEET")
var app: UiApp
var pad := FakePad.new()
var failed := 0
var last_status := {}
var files := NativeCampaign.MODE if OS.get_environment("VD_NEWER") != "" else "deluxe" if OS.get_environment("VD_DELUXE") != "" else "vanilla"
var saw_clock := false
var expected_time := int(OS.get_environment("VD_EXPECT_TIME"))
var what := OS.get_environment("VD_CASE") if OS.get_environment("VD_CASE") != "" else "match"
var matches := maxi(1, int(OS.get_environment("VD_MATCHES")))
var worst_memory := []
var began_at := Time.get_ticks_msec()


## A controller that the controller thread of the core does not know, so its buttons come from here.
class FakePad extends RefCounted:
	var bits := 0
	func pads() -> Array[int]: return [0]
	func pad_name(_i: int) -> String: return "PS5 Controller"
	func pad_guid(_i: int) -> String: return "test"
	func pad_info(_i: int) -> Dictionary: return {"vendor_id": 0x054c}
	func key(_code: int) -> bool: return false
	func button(_i: int, n: int) -> bool:
		if bits == 0:
			return false
		var profile: CoreProfile = CoreInput.shared().devices.filter(func(d: CoreDevice) -> bool: return d.kind == CoreNames.PLAYSTATION)[0].profile
		for i in 12:                       # the first 12 actions are the DS buttons, in the order of their bits
			if bits >> i & 1 and "b%d" % n in [profile.binding(CoreNames.ACTIONS[i], 0), profile.binding(CoreNames.ACTIONS[i], 1)]:
				return true
		return false
	func axis(_i: int, _n: int) -> float: return 0.0
	func rumble(_i: int, _strength: float, _seconds: float) -> void: pass


func say(text: String) -> void:
	print("[%s %.1f] %s" % [role, Time.get_ticks_msec() / 1000.0, text])


func check(ok: bool, what: String) -> bool:
	if not ok:
		failed += 1
	say(("ok: " if ok else "FAILED: ") + what)
	return ok


func until(what: String, seconds: float, done: Callable) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if done.call():
			return check(true, what)
		await get_tree().process_frame
	return check(false, what)


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		if app.view.game:                     # no window here: the two screens of the game itself
			for i in 2:
				var b: PackedByteArray = app.view.game.player.core.get_screen(i)
				if not b.is_empty():
					Image.create_from_data(256, 192, false, Image.FORMAT_RGBA8, b).save_png("%s/%s_%s_%d.png" % [out, role, name, i])
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, role, name])


func _ready() -> void:
	# Nothing may leave this PC: no STUN server, no request to the router
	var offline := ConfigFile.new()
	offline.set_value("direct", "upnp", false)
	offline.set_value("direct", "stun", [])
	NetConfig.use(offline)
	UiSettings.path = out + "/user/settings.json"
	RomCheck.keep_path = OS.get_environment("VD_ROM")
	SaveVault.folder = out + "/user/saves"
	CampaignPack.folder = out + "/user/campaigns/newer_ds"
	var pack := OS.get_environment("VD_CAMPAIGN")
	var replay_id := OS.get_environment("VD_REUSE_PACKAGE")
	if replay_id != "":
		# Each trace peer starts with its own copy of the package. NetLink still
		# validates and mounts that copy when it opens the room.
		var started := Time.get_ticks_msec()
		var valid := what == "coop" and files == NativeCampaign.MODE and pack != "" \
			and OS.get_environment("VD_TRACE") != "" and replay_id == CampaignPack.IMAGE_119 \
			and CampaignPack.active_id() == replay_id \
			and FileAccess.get_sha256(RomCheck.keep_path) == NativeCampaign.US_SHA256 \
			and FileAccess.get_sha256(CampaignPack._pack_path(replay_id)) == replay_id
		if not check(valid, "verified replay package %s in %d ms" % [replay_id, Time.get_ticks_msec() - started]):
			get_tree().quit(2)
			return
	elif pack != "":
		var installed := CampaignPack.stage(pack)
		if not check(installed.ok, "campaign install " + installed.message):
			get_tree().quit(2)
			return
	CoreProfile.folder = out + "/user/controls"
	CoreOptions.settings_file = out + "/user/core_options.cfg"
	DirAccess.make_dir_recursive_absolute(out + "/user")
	CoreInput._shared = CoreInput.new()
	CoreInput._shared.start(pad, null)
	app = (load("res://scenes/ui/main.tscn") as PackedScene).instantiate()
	app.skip_start = true
	if OS.get_environment("VD_LOOK") != "":
		UiSettings.put("graphics", 0 if OS.get_environment("VD_LOOK") == "classic" else 1)
	if one_screen_at > 0:
		# The headless window itself is just 64x64. Give each peer a real display size.
		var port := SubViewport.new()
		port.size = TEST_SIZES[seat]
		add_child(port)
		port.add_child(app)
		view_style = [UiStyles.DELUXE, UiStyles.WIDE, UiStyles.NEW_UI, UiStyles.WIDE][seat]
		UiStyles.use(view_style)
	else:
		add_child(app)
	await get_tree().process_frame
	if OS.get_environment("VD_FPS") != "":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _play()
	say("finished, %d failed" % failed)
	get_tree().quit(1 if failed else 0)


func _play() -> void:
	app.show_only(MainMenu.at_state(MainMenu.S.ONLINE))
	await get_tree().create_timer(0.5).timeout
	var menu: MainMenu = app.stack[0]
	var o := menu.online
	o.board.assign([""])     # isolated simulated clipboard for the headless peer
	o.clip = -1
	# The public menu can default to a room code. This replay exchanges direct
	# per-seat invitations through private files and must stay off the service.
	var direct := o.list.find_custom(func(q: NetProvider) -> bool: return q.id() == "direct")
	if not check(direct >= 0, "direct provider available"): return
	o._use(direct)
	if not check(o.by_text(), "direct invitation mode"): return
	o.p.player_name = NAMES[seat]
	if not check(o.p.why_not() == "", "direct play can be chosen " + o.p.why_not()):
		return
	var rehost := OS.get_environment("VD_REHOST")
	if role == "host" and what == "coop" and rehost != "":
		var original := StoryProgress.directory(files).path_join("0000000000000001.sav")
		check(SaveVault._write(original, SaveVault._read(rehost)), "load a previous guest story")
		menu.game = MainMenu.GAMES.find(files)
		menu._stories()
		if not check(app.top() is AskScreen, "saved stories can be opened"): return
		var choice := app.top() as AskScreen
		app.pop()
		choice.choices[1][2].call()
		check(o.shared_source == original and o._settings().file == SaveVault.encode_story(SaveVault._read(original), 0), "choose Host from a previous story")
	elif role == "host" and what == "coop":
		if OS.get_environment("VD_SAVE") != "":
			DirAccess.make_dir_recursive_absolute(SaveVault.path(files).get_base_dir())
			DirAccess.copy_absolute(OS.get_environment("VD_SAVE"), SaveVault.path(files))
			check(SaveVault.copy_file(files, 0, 1) and SaveVault.file_text(files, 1) != "", "file 2 of the host holds a game")
		menu.sel = 2
		o.nav(&"accept")
		o.nav(&"down")
		if files == NativeCampaign.MODE: o.nav(&"left")
		elif files == "deluxe": o.nav(&"right")
		o.nav(&"down")
		o.nav(&"right")
		o.nav(&"down")
		o.nav(&"down")
		o.nav(&"accept")
		check(o.game == 1 and o.file == 1 and o._campaign() == files, "co-op with file 2 is chosen")
	if role == "host":
		menu.sel = 0
		o.nav(&"accept")
		if not await until("the room is open", 20.0, func() -> bool: return o.page == MenuOnline.Page.ROOM and o.p.invitation() != ""):
			return say("problem: " + o.problem)
		_bad(o)
		for index in range(1, party):
			if not await until("invitation for player %d" % (index + 1), 90.0, func() -> bool: return o.p.members.size() == index and o.p.invitation(index) != ""): return
			var dest := meet + ("" if index == 1 else str(index))
			if party > 2: check(o._free() and o._invitation() == o.p.invitation(index), "menu selects next free place")
			var f := FileAccess.open(dest + ".new", FileAccess.WRITE)
			f.store_string(o.p.invitation(index))
			f.close()
			DirAccess.rename_absolute(dest + ".new", dest)
	else:
		var source := meet + ("" if seat == 1 else str(seat))
		if not await until("an invitation came", 1500.0, func() -> bool: return FileAccess.file_exists(source)):
			return
		menu.sel = 1
		var text := FileAccess.get_file_as_string(source)
		if what == "wrong_text":
			text = text.left(6) + ("B" if text[6] == "A" else "A") + text.substr(7)
		o.paste(text)
		if text.length() <= MenuOnline.LONGEST:
			o._join()
		_bad(o)
		if what == "version":
			o.p.link.command("pretend 12345678")
		if what == "rom":
			o.p.link.command("rom 00112233445566778899aabbccddeeff00112233")
	if what == "wrong_text" and role != "host":
		await until("the guest is told why: ", 40.0, func() -> bool: return o.problem != "")
		say("message: " + o.problem)
		check(app.view.game == null, "no game runs")
		return
	if what == "wrong_text":
		await get_tree().create_timer(25.0).timeout
		check(o.p.members.size() == 1 and o.page == MenuOnline.Page.ROOM, "the host's room is still open and empty")
		return
	var deadline := 120.0 if what == "coop" else 1500.0
	if not await until("all %d PCs are in the room" % party, deadline, func() -> bool: return o.page == MenuOnline.Page.ROOM and o.p.members.size() == party):
		return say("room problem: %s" % o.problem)
	for i in party: check(o.p.members[i].name == NAMES[i], "name for seat %d" % i)
	if party == 4: check(not o._free(), "no fifth invitation")
	if OS.get_environment("VD_INCOMPATIBLE") != "":
		if role == "guest":
			o.press_room()
			check(o._compatibility() != "" and not o.p.me().get("ready", false), "guest cannot ready with wrong campaign")
			say(o._compatibility())
			var flag := FileAccess.open(meet + ".blocked", FileAccess.WRITE)
			flag.store_8(1)
			flag.close()
			await get_tree().create_timer(1.0).timeout
		else:
			await until("guest rejected the campaign", 10.0, func() -> bool: return FileAccess.file_exists(meet + ".blocked"))
			check(not o._can_start(), "host cannot start an incompatible pair")
		check(app.view.game == null and StoryProgress.history(files).is_empty(), "no game or progress on mismatch")
		o.p.leave()
		return
	if what == "coop":
		o._credit()
		var selected := o.credit_file
		check(selected == (1 if role == "host" and rehost.is_empty() else 0), "default credit slot")
		for n in selected + 1: o.nav(&"left")
		check(o.credit_file == -1 and StoryProgress.preference(files) == -1, "turn off local credit")
		for n in selected + 1: o.nav(&"right")
		check(o.credit_file == selected and StoryProgress.preference(files) == selected, "turn local credit back on")
	if OS.get_environment("VD_NO_CREDIT") != "":
		for n in o.credit_file + 1: o.nav(&"left")
	var local_credit := o.credit_file
	o.press_room()                                       # ready
	await until("everybody is ready", 50.0, func() -> bool: return o.all_ready())
	await shot("1_room")
	if role == "host":
		o.press_room()                                   # start
	if what in ["version", "rom"]:
		if role == "host":
			var word: String = {"version": "another version", "rom": "another game file"}[what]
			await until("the host is told why", 30.0, func() -> bool: return word in o.problem)
			say("message: " + o.problem)
			check(app.view.game == null, "no game runs")
		else:
			await get_tree().create_timer(12.0).timeout
		return
	if not await until("the game runs", 90.0, func() -> bool: return app.view.game != null and app.view.game.state().has("kind")):
		return say("problem: %s %s" % [o.problem, o.p.link.status()])
	if what == "coop":
		check(app.mode_now == files, "the mode is " + files)
		var trace := OS.get_environment("VD_TRACE")
		if trace.is_empty(): await _together()
		else: await _clear_course(trace)
		check(saw_party, "all %d players active in level" % party)
		if expected_time: check(saw_clock, "observed campaign timer in running level")
		if app.view.game:
			app.view.game.player._write_save()
			var history := StoryProgress.history(files)
			check(not history.is_empty(), "confirmed save exists on " + role)
			if not history.is_empty():
				var snapshot := SaveVault._read(history[0].path)
				check(not SaveVault.encode_story(snapshot, 0).is_empty(), "can host again from saved story")
			if not trace.is_empty():
				var credited := SaveVault.load_save(files)
				var slot := local_credit
				if not warp_guest.is_empty():
					# A cannon opens another world without clearing a course.
					var off := StoryProgress.BASE + StoryProgress.STRIDE * slot + 8
					check(credited.is_empty() or (credited.size() == SaveVault.SIZE and credited[off + course_cell] == 0), "no personal cannon exit credit")
				elif OS.get_environment("VD_NO_CREDIT") != "":
					check(credited.is_empty(), "Off leaves personal file alone after a clear")
				else:
					check(credited.size() == SaveVault.SIZE and (credited[StoryProgress.BASE + StoryProgress.STRIDE * slot + 8 + course_cell] & earn_mask) == earn_mask, "personal credit for the expected exit and coins")
			elif role != "host":
				check(not FileAccess.file_exists(SaveVault.path(files)), "no personal guest write before level completion")
		if role == "host" and OS.get_environment("VD_LOOK") == "deluxe" and DisplayServer.get_name() != "headless":
			await until("Deluxe is on the screen", 60.0, func() -> bool: return app.view.game != null and app.view.game.player.deluxe != null and app.view.game.player.deluxe.visible and app.view.game.player.deluxe.world != null)
		check(app.view.game.player.core.get_lists().has("deluxe") == (files == "deluxe"), "the core plays this mode")
		_look()
		await shot("4_coop")
		var link: NetLink = app.online_with.link if app.online_with else null
		if party > 2 and link:
			var done := FileAccess.open(meet + ".played" + str(seat), FileAccess.WRITE)
			done.close()
			await until("every PC reached the final check", 45.0, func() -> bool:
				for i in party:
					if not FileAccess.file_exists(meet + ".played" + str(i)): return false
				return true)
		if role == "host" and link:             # the guest leaves first, and the host must be told at once
			# Under load a guest's three seconds of simulated time can take
			# longer than the entire real-time disconnect deadline. Keep
			# the 15-second check, but measure from an actual leave request.
			if not await until("a guest requested leave", 75.0, func() -> bool:
				for i in range(1, party):
					if FileAccess.file_exists(meet + ".leaving" + str(i)): return true
				return false): return
			await until("the host is told that the guest left", 15.0, func() -> bool: return app.view.game == null)
			say("message: " + str(app.stack[-1].get("text")) if app.stack.size() else "")
			return
		if link:
			link.command("simulate 0 0 0")      # else the made-up delay would hold back the goodbye of a program that ends
		await get_tree().create_timer(3.0).timeout
		if link and role != "host":
			var leaving := FileAccess.open(meet + ".leaving" + str(seat), FileAccess.WRITE)
			leaving.close()
		app.leave_game()
		await get_tree().create_timer(0.5).timeout
		if UiStyles.is_ds(UiStyles.now()) and UiStyles.chosen() >= 0:
			# UiApp.front starts the native title scene for DS and DS Widescreen.
			await until("back at the offline DS title", 10.0, func() -> bool:
				return app.online_with == null and app.mode_now == "vanilla" and app.view.game != null \
					and app.view.game.story_path.is_empty() and app.at_title() and app.stack.is_empty())
		else:
			check(app.view.game == null and app.stack.size() > 0, "back in the menu")
		if rehost != "":
			var personal_before := SaveVault.load_save(files)
			var saved := StoryProgress.history(files)
			if not check(saved.size() == 1, "guest has an independent copy"): return
			# Solo map initialization may legitimately advance an ending save.
			# Keep the exact network chip for the host/guest comparison. Resume a
			# byte-identical copy with the same personal file in a fresh profile.
			var shared_chip := SaveVault._read(saved[0].path)
			var original_folder := SaveVault.folder
			SaveVault.folder = out + "/solo/saves"
			var resume_path := StoryProgress.directory(files).path_join(str(saved[0].path).get_file())
			if not check(SaveVault._write(resume_path, shared_chip) and SaveVault._read(resume_path) == shared_chip, "copy exact shared story for solo resume"): return
			if not personal_before.is_empty():
				if not check(SaveVault._write(SaveVault.path(files), personal_before), "copy personal file for solo resume"): return
			var solo := MainMenu.at_state(MainMenu.S.FILES)
			app.show_only(solo)
			solo.game = MainMenu.GAMES.find(files)
			solo._stories()
			if not check(app.top() is AskScreen, "open the guest copy"): return
			var choose := app.top() as AskScreen
			app.pop()
			choose.choices[0][2].call()
			await until("resume guest story on the solo map", 25.0, func() -> bool:
				return app.view.game != null and app.view.game.story_path == resume_path and app.view.game.state().get("kind", -1) == 9)
			app.leave_game()
			check(SaveVault.load_save(files) == personal_before, "solo resume leaves ordinary files alone")
			if not trace.is_empty() and warp_guest.is_empty():
				var resumed := SaveVault.block(SaveVault._read(resume_path), 2, 584)
				check(resumed.size() == 584 and (resumed[0x70 + course_cell] & 0x80) != 0, "solo resume retains course clear")
			SaveVault.folder = original_folder
			check(SaveVault._read(saved[0].path) == shared_chip, "network story remains unmodified")
		return
	for i in matches:
		if not await _match(i):
			break
		if i < 2 or i % 10 == 9:
			await shot("4_result%d" % (i + 1))
	_look()
	if what in ["quit", "cable40", "crash"]:
		if role == "host" or what == "cable40":
			check(app.view.game == null and app.stack.size() > 1, "back in the menu with a message")
			var words: String = str(app.stack[-1].get("text"))
			say("message: " + words)
			check(("left the game" if what == "quit" else "is lost") in words, "the message says what happened")
			await shot("5_message")
		return
	var saves := DirAccess.get_files_at(SaveVault.folder) if DirAccess.dir_exists_absolute(SaveVault.folder) else PackedStringArray()
	check(saves.is_empty(), "no save file was written %s" % saves)
	await get_tree().create_timer(1.0).timeout           # let the other program see the last steps, too
	app.leave_game()
	await get_tree().create_timer(0.5).timeout
	check(app.view.game == null and app.stack.size() > 0, "back in the menu")
	DirAccess.remove_absolute(meet)


func _bad(o: MenuOnline) -> void:
	if what == "wrong_text":
		return
	if OS.get_environment("VD_BAD") != "":
		check(o.p.link.command("simulate " + OS.get_environment("VD_BAD")), "simulated connection " + OS.get_environment("VD_BAD"))


## The campaign for two: the map, a level, and then grabbing and throwing without a pause. Buttons go by the steps of the game.
## The paired test build stamps each player's own recorded buttons at
## the network tick. Wait for the real course to finish on both sides.
func _clear_course(path: String) -> void:
	var sampled := false
	var frames := FileAccess.get_file_as_string(path).count("\n")
	var finale := files == NativeCampaign.MODE and course_cell == 187 and (earn_mask & 8) != 0
	var finish_scene := 12 if finale else 9
	var entered := false
	var last := -1
	var next_checkpoint := 900
	var until_time := Time.get_ticks_msec() + maxi(240000, 60000 + frames * 32)
	while app.view.game and Time.get_ticks_msec() < until_time:
		await get_tree().process_frame
		if not app.view.game: break
		var state: Dictionary = app.view.game.state()
		var step := int(state.get("frame", 0))
		var kind := int(state.get("kind", -1))
		if kind == 3: _campaign_timer(state)
		if one_screen_at > 0 and not sampled and step >= one_screen_at:
			sampled = true
			var v := app.view
			var main: Rect2 = v.place.get("main", Rect2())
			var sub: Rect2 = v.place.get("sub", Rect2())
			var mode: String = v.place.get("hud", "none")
			var bounds := Rect2(Vector2.ZERO, Vector2(TEST_SIZES[seat]))
			var single := kind == 3 and UiStyles.now() == view_style and UiSettings.num("layout") == 0 \
				and v.size == bounds.size and bounds.encloses(main) \
				and main.has_area() and not sub.has_area() and not v.bottom.visible and not v.low.visible \
				and (v.own or v.top.visible) and mode in ["over", "side"] and not v.wants_sub()
			check(single, "single gameplay viewport %s at %d size=%s main=%s sub=%s hud=%s bottom=%s strip=%s" % [
				UiStyles.IDS[UiStyles.now()], step, v.size, main, sub, mode, v.bottom.visible, v.low.visible])
		if kind != last:
			last = kind
			say("scene %d at %d" % [kind, step])
			# "node" identifies the map icon. Story::earn stores the course index ("level").
			if kind == 3: entered = int(state.get("world", -1)) * 25 + int(state.get("level", -1)) == course_cell
		# The final rescue proceeds through the playable credits to the save prompt.
		# Require the same confirmed session mask and persistent story bit there.
		if kind == finish_scene and entered and step >= frames + 80:
			app.view.game.player._write_save()
			var chip := SaveVault._read(app.view.game.story.path)
			var data := SaveVault.block(chip, 2, 584)
			# The map can already be cleared in a rehosted story. Verify this session's
			# confirmed earnings even if personal credit is disabled on this peer.
			var live: PackedByteArray = app.view.game.player.core.get_save()
			if live.size() != SaveVault.SIZE or live.decode_u32(StoryProgress.BASE) != StoryProgress.NETWORK: continue
			var earned := int(live[StoryProgress.BASE + 8 + course_cell])
			if not warp_guest.is_empty():
				var target_world := 5 if course_cell == 120 else 4
				if int(state.get("world", -1)) != target_world or int(state.get("level", -1)) != 0: continue
				var expected := SaveVault.block(SaveVault._read(warp_guest), 2, 584)
				if expected.size() != 584 or data != expected: continue
				for cell in 200:
					if live[StoryProgress.BASE + 8 + cell] != 0:
						check(false, "unexpected exit credit during the cannon flight")
						return
				check(true, "confirmed cannon flight to World %d with no exit credit" % (target_world + 1))
				return
			if (earned & earn_mask) != earn_mask: continue
			if not data.is_empty() and (data[0x70 + course_cell] & 0x80) != 0:
				say("confirmed session credit %02x for cell %d" % [earned, course_cell])
				check(true, "completed expected course in the shared story")
				return
		if step >= next_checkpoint and kind == 3:
			var positions := []
			for player: Dictionary in state.get("players", []):
				if player.get("plays", false):
					positions.append([player.slot, int(player.x) >> 12, -int(player.y) >> 12])
			say("trace tick %d room %s players %s" % [step, state.get("course", []), positions])
			next_checkpoint += 180
		# A predicted loss can be rolled back. Only the existing confirmed
		# earnings and saved map checks above can pass a trace.
		if step >= frames + 510: break
	check(false, "the players reached the expected end scene with the course cleared")


func _campaign_timer(state: Dictionary) -> void:
	if not saw_party and state.get("players", []).size() == party:
		var places := {}
		for p in state.players: places[int(p.slot)] = true
		if places.size() == party and int(state.get("together", 0)) == party:
			saw_party = true
			say("actual native slots " + str(places.keys()))
	if not expected_time or saw_clock: return
	var units := int(state.get("time", 0))
	if units <= 0: return
	say("native course timer " + str(units / 4096.0))
	saw_clock = true
	var limit := int(state.get("course_limit", -1))
	say("loaded course limit " + str(limit))
	check(limit == expected_time and units <= limit * 4096, "expected timer from local file")


func _together() -> void:
	var seconds := maxi(20, int(OS.get_environment("VD_SECONDS")) if OS.get_environment("VD_SECONDS") != "" else 60)
	var kind := -1
	var began := 0
	var levels := 0
	var lifted := 0
	var played := 0
	var last := 0
	var blackout := int(OS.get_environment("VD_BLACKOUT"))
	var restore_at := 0
	var cut_step := -1
	var rail := OS.get_environment("VD_RAIL") != ""
	var owners := 0
	var landed := false
	var seated_together := false
	var end := Time.get_ticks_msec() + (seconds + 190) * 1000
	while Time.get_ticks_msec() < end and played < seconds * 60:
		await get_tree().process_frame
		if app.view.game == null:
			check(false, "the game went on running: %s" % (str(app.stack[-1].get("text")) if app.stack.size() else ""))
			return
		var s: Dictionary = app.view.game.state()
		var step := int(s.get("frame", 0))
		if int(s.get("kind", -1)) != kind:
			kind = int(s.kind)
			began = step
			say("scene %d, world %s at step %d" % [kind, s.get("world"), step])
			levels += int(kind == 3)
		var at := step - began
		pad.bits = 0
		if kind == 9 and role == "host" and at > 300:       # on the map: start the course under the players, else go right first
			pad.bits = A if at % 120 < 5 else RIGHT if at % 240 in range(60, 68) else 0
		if kind == 3: _campaign_timer(s)
		if blackout > 0 and role == "host":
			if played >= 240 and cut_step < 0:
				cut_step = step
				restore_at = Time.get_ticks_msec() + blackout
				app.online_with.link.command("simulate 0 0 1")
				say("network outage at %d" % step)
			elif restore_at > 0 and Time.get_ticks_msec() >= restore_at:
				restore_at = 0
				app.online_with.link.command("simulate 0 0 0")
				say("restored traffic after %d ms" % blackout)
		if kind == 3 and at > 60:
			played += maxi(0, mini(step - last, 10))
			var both: Array = s.get("players", [])
			if both.size() == 2:
				var me := 0 if role == "host" else 1
				var dx: float = both[1 - me].x - both[me].x
				var dy: float = both[1 - me].y - both[me].y
				lifted += int(absf(dx) < 3 * 4096 and absf(dy) > 10 * 4096 and absf(dy) < 40 * 4096)
				var turn := (step / 90 + me) % 2 == 0           # one after the other
				if turn:
					pad.bits = (RIGHT if dx > 0 else LEFT) | (Y if step % 90 > 20 else 0)
				elif step % 47 < 4:
					pad.bits = A
			elif both.size() == party:
				var turn := (step / 90 + seat) % 2 == 0
				pad.bits = (RIGHT if turn else LEFT) | (A if (step + 13 * seat) % 70 < 10 else 0)
			if rail and int(s.get("riders", 0)) == (1 << party) - 1:
				seated_together = true
				var owner := int(s.get("cart_owner", 0))
				owners |= owner
				if owner == 0 and owners != 0: landed = true
				var jump := 89 + seat * 60
				pad.bits = A if at >= jump and at < jump + 12 else 0
		last = step
	if blackout > 0 and role == "host":
		check(cut_step > 0 and restore_at == 0 and last - cut_step > 400, "same room recovered after loss")
	if rail:
		check(seated_together and owners == (1 << party) - 1 and landed, "shared cart, all drivers and landing, mask %d" % owners)
	check(levels > 0 and played >= seconds * 60, "played %d s in %d levels" % [played / 60, levels])
	if not rail and party == 2: check(lifted > 60, "one was above the other in %d pictures" % lifted)


## One match to its result. The buttons go by the steps of the game, so both programs may draw as fast or slowly as they can.
func _match(number: int) -> bool:
	if OS.get_environment("VD_FPS") != "":
		Engine.max_fps = int(OS.get_environment("VD_FPS"))
	var kind := -1
	var began := 0
	var end := Time.get_ticks_msec() + 420000
	var next_look := 0
	var frames := 0
	var looks := 0
	var shown := false
	var trouble := false
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		if app.view.game == null:
			if what in ["quit", "cable40", "crash"]:
				return false
			check(false, "the game went on running: %s" % (str(app.stack[-1].get("text")) if app.stack.size() else ""))
			return false
		frames += 1
		var s: Dictionary = app.view.game.state()
		var step := int(s.get("frame", 0))
		if int(s.get("kind", -1)) != kind:
			var first := kind < 0
			kind = int(s.kind)
			began = step
			if number == 0 or first:
				say("match %d, scene %d at step %d" % [number + 1, kind, step])
			if number > 0 and first:
				began = step
		var at := step - began
		pad.bits = 0
		if number == 0 or kind == 3:
			for k: Array in KEYS[role]:
				if k[0] == kind and at >= k[2] and at < k[2] + k[3]:
					pad.bits |= k[4]
		if role == "host" and at % 60 < 5 and (kind == 5 and at >= (300 if number == 0 else 150) or kind == RESULT and number > 0 and at >= 200):
			pad.bits |= A                                  # on with the menus, and the rematch
		if kind == 3 and OS.get_environment("VD_MASH") != "":
			pad.bits = _wild(role == "guest")
		if Time.get_ticks_msec() > next_look:
			next_look = Time.get_ticks_msec() + (5000 if matches < 3 else 60000)
			_look()
		if number == 0 and kind == 5 and at / 200 > looks:
			looks = at / 200
			if looks <= 3:
				await shot("2_rules%d" % looks)
		if kind == 3 and at >= 400 and not shown:
			shown = true
			await shot("3_match%d" % (number + 1))
		if kind == 3 and at >= 500 and not trouble:
			trouble = true
			if not await _trouble():
				return false
		if kind == RESULT and at > 150 and (number == 0 or at < 400) and Time.get_ticks_msec() - since > 8000:
			check(true, "match %d: the result screen came, %.0f pictures per second" % [number + 1, frames * 1000.0 / (Time.get_ticks_msec() - since)])
			return true
	return check(false, "match %d: the result screen came" % (number + 1))


var _held := 0
var _change := 0


## Wild but playable buttons by the clock. The guest also keeps running right, so every match comes to an end.
func _wild(runs: bool) -> int:
	var now := Time.get_ticks_msec()
	if now >= _change:
		_change = now + randi_range(20, 300)
		_held ^= [A, A, A, RIGHT, LEFT, 0x80, 0x40, Y, 0x100][randi() % 9]
	return (_held & ~LEFT | RIGHT | Y) if runs else _held


## What goes wrong in this case. false = this copy does not play on
func _trouble() -> bool:
	var link: NetLink = app.online_with.link
	if what == "quit" and role == "guest":
		say("this program ends now")
		app.leave_game()
		return false
	if what in ["crash"] and role == "guest":
		say("this program is killed now")
		OS.kill(OS.get_process_id())
	if PLACES.has(what):
		say("nothing gets through for %.0f s" % PLACES[what])
		link.command("simulate 0 0 1")
		var back: float = Time.get_ticks_msec() + PLACES[what] * 1000.0
		var told := ""
		while Time.get_ticks_msec() < back and app.view.game:
			await get_tree().process_frame
			var m: String = link.status().get("game", {}).get("message", "") if app.online_with else ""
			if m != "" and m != told:
				told = m
				say("message: " + m)
		check(told != "", "the player is told what is going on")
		if app.view.game:
			link.command("simulate " + (OS.get_environment("VD_BAD") if OS.get_environment("VD_BAD") != "" else "0 0 0"))
	if what == "pause" and role == "guest":
		var before := int(link.status().game.step)
		app.open_menu()
		await get_tree().create_timer(5.0).timeout
		check(int(link.status().game.step) > before + 250, "the match goes on behind the menu")
		app.resume()
	if what == "stalls" and role == "guest":
		for i in 12:
			OS.delay_msec(randi_range(100, 500))
			await get_tree().create_timer(0.3).timeout
	return true


func _look() -> void:
	var s: Dictionary = app.online_with.link.status().get("game", {}) if app.online_with else {}
	if s.is_empty():
		return
	last_status = s
	var other: Dictionary = s.players[1 if role == "host" else 0]
	say("step %d final %d ping %.0f ms loss %.1f%% corrections %d differences %d repairs %d waits %d %s" % [s.step, s.final, other.ping, other.loss * 100.0,
		s.corrections, s.differences, s.repairs, s.stalls, s.message])
	if s.differences > 0:
		failed += 1
	if matches > 2:
		say("memory of this program %.0f MB, %d objects" % [OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT)])
