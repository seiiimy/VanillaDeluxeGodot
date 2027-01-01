class_name UiApp
extends Control
## Root of the program (scenes/ui/main.tscn): start-up, mode choice, options, the menu over the game, and the running game
## below them. The game itself is the runner of scripts/core, reached through a GameSource.

const TOAST := 2.6                  # seconds

var stack: Array[UiScreen] = []
var view := PlayView.new()
var nav := UiNav.new()
var bug := BugReport.new()
var cheevos := Cheevos.new()        # RetroAchievements
var mode_now := ""
var _again := Callable()           # starts the same game again after a crash
var discord := DiscordStatus.new()
var open_play := OpenPlay.new()     # others join the running game, and come back to it
var _minigames := false
var online_with: NetProvider        # set while an online game runs
var online_game := ""
var online_file := -1             # personal credit destination on this PC, or -1
var make_source := Callable()       # replaces the real game in tests: returns a GameSource
var make_providers := Callable()    # replaces the online services in tests: returns an Array of NetProvider
var picker := Callable()            # replaces the file picker in tests: (kind, callback)
var quit_call := Callable()         # replaces quitting in tests
var skip_start := false
var _toast := ""
var _toast_t := 0.0
var _toast_for := TOAST
var _toast_view := Control.new()
var _fps := Label.new()             # pictures per second, Options, Video
var egg := UiEgg.new()              # a secret of the main menu
var _wait_release := false          # buttons that closed a menu must be let go before the game sees any
const RELEASE_AT_MOST := 0.5        # seconds
var _waited := 0.0
var _dialog: FileDialog
var _extra := 0                     # extra buttons held in the last frame
const COURSE_BAR_ON := 0.75
const COURSE_BAR_OFF := 0.35
var _road_held := false
var _road_focused := true
var _prompt_kind := ""
var _pads := {}                     # controllers that were used since they were plugged in: id -> name


const TouchControls := preload("res://scripts/ui/play/touch_controls.gd")
var touch_controls: TouchControls


func _fit_phone() -> void:
	var win := get_viewport().get_visible_rect().size
	var screen := Vector2(DisplayServer.screen_get_size())
	var area := TouchControls.safe_bounds(screen, win, DisplayServer.get_display_safe_area())
	var cuts: Array = DisplayServer.get_display_cutouts() if OS.has_feature("android") else []
	var panels := TouchControls.split_panels(screen, win, area, cuts)
	offset_left = area.position.x
	offset_top = area.position.y
	offset_right = area.end.x - win.x
	offset_bottom = area.end.y - win.y
	if touch_controls:
		touch_controls.panels = panels
		touch_controls.reflow()
	if view.panels != panels:
		view.panels = panels
		view.arrange()


func _ready() -> void:
	if LaunchSetup.asked():             # set-up without a window: nothing of the program itself starts
		set_process(false)
		set_process_input(false)
		for n: Node in [view, bug, cheevos, discord, open_play, _toast_view, _fps, egg]: n.free()
		add_child(LaunchSetup.new())
		return
	# Questions of the game on the map ("Save?", "Saved.") lie in a window of the style, not in the dark box of the DS
	HdPanel.dress = func(c: Control) -> void:
		var k := c.get_viewport_rect().size.y / MenuDraw.H
		MenuDraw.on(c, k).window(Rect2(Vector2.ZERO, c.size / k))
	HdPanel.write = func(c: Control, lines: Array, corner: Vector2, dot: float) -> void:
		var k := c.get_viewport_rect().size.y / MenuDraw.H
		var d := MenuDraw.on(c, k)
		for l: Dictionary in GameWords.said(lines):
			var middle: Vector2 = (corner + (Vector2(l.box.position) + Vector2(l.box.size) * 0.5) * dot) / k
			d.text(l.text, middle, 0.56, MenuDraw.WHITE2, 1, 1, 212.0 * dot / k)
	HdPanel.press = func(c: Control, middle: Vector2) -> void:
		var k := c.get_viewport_rect().size.y / MenuDraw.H
		var d := MenuDraw.on(c, k)
		d.key("accept", middle / k - Vector2(d.key_width("accept"), 42.0) / 2.0)
	LookGuard.at_start()
	var died := ClassicGuard.at_start()
	GfxShaders.lay_out()
	UiWork.stop = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED     # the UI does its own whole-number scaling
	# This screen handles dropped files itself, on a worker thread and with clear messages.
	if w.files_dropped.is_connected(RomStore._on_files_dropped):
		w.files_dropped.disconnect(RomStore._on_files_dropped)
	w.files_dropped.connect(_dropped)
	CoreInput.shared().devices_changed.connect(_devices_changed)
	UiSettings.listeners.append(_setting_changed)
	if died and not UiStyles.is_ds(UiStyles.now()):
		UiStyles.use(UiStyles.ORIGINAL)
		UiSettings.save_file()
	view.visible = false
	add_child(view)
	if UiSettings.handheld():
		touch_controls = TouchControls.new()
		touch_controls.play = view
		add_child(touch_controls)
		touch_controls.set_active(false)
		get_viewport().size_changed.connect(_fit_phone)
		_fit_phone()
	add_child(bug)
	add_child(cheevos)
	discord.app = self
	add_child(discord)
	open_play.app = self
	add_child(open_play)
	cheevos.note.connect(func(text: String) -> void: toast(text, 5.0))
	_toast_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_toast_view.z_index = 10
	_toast_view.draw.connect(_draw_toast)
	add_child(_toast_view)
	_fps.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps.z_index = 10
	_fps.add_theme_constant_override("outline_size", 6)
	_fps.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_fps)
	add_child(egg)
	if not skip_start:
		_begin.call_deferred()


func _exit_tree() -> void:
	if CoreInput.shared().devices_changed.is_connected(_devices_changed):
		CoreInput.shared().devices_changed.disconnect(_devices_changed)
	UiWork.finish_all()
	LookGuard.at_end()
	ClassicGuard.ends()
	UiSettings.listeners.erase(_setting_changed)


## Runs after the older start-up code of the project, which sets a window and a frame limit of its own.
func _begin() -> void:
	UiSettings.owns_window = get_tree().current_scene == self
	GfxStart.settle()
	UiText.choose(UiSettings.num("lang"))
	UiStyles.renew()
	UiStyles.follow()
	UiSettings.apply()
	resized.connect(_cursor)
	_cursor()
	if CoreNative.test_core() != "":
		SaveVault.folder = "user://test_saves"       # a test core never touches the player's saves
	first_screen()
	var requested := LaunchSetup.value("--campaign")
	if requested != "":
		add_campaign(requested)
	elif OS.has_feature("template") and not UiSettings.handheld():
		var found := CampaignPack.discover(OS.get_executable_path().get_base_dir())
		if found != "": add_campaign(found, true)
	if RomCheck.remembered(): open_play.ask_again()
	if Updater.is_fresh():               # the first start of a new version: when it stands here, the one before is not needed any more
		toast(UiText.t("update.done") % NewVersion.here().get_slice(" ", 0), 8.0)
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		# The player can accept the prompt before this timer fires. From that
		# moment the updater owns its work folder, including cancellation.
		if not _update_started: Updater.tidy())
	var asks := NewVersion.new()
	asks.said = _new_version
	add_child(asks)
	var kept := get_node_or_null("/root/VdReport")
	if kept and kept.unclean:
		toast(UiText.t("bug.last"))
		driver_stopped = driver_stopped or kept.get("driver_stopped") == true
	if GfxCard.none(): toast(UiText.t("card.none"), 15.0)


func _new_version(v: String) -> void:
	if top() is MainMenu:
		top()._build()
		if str(UiSettings.values.told) != v:      # asked once for each version. The button in the menu stays
			UiSettings.values.told = v
			UiSettings.save_file()
			ask_update()
			return
	if view.game == null or at_title(): toast(UiText.t("new.toast") % v, 12.0)


var _update_started := false

## A new version is out: shall the game put it in? Where it cannot, its page opens.
func ask_update() -> void:
	if NewVersion.found == "" or top() is AskScreen: return
	if Updater.why_not() != "" or Updater.pick(NewVersion.release).is_empty():
		NewVersion.open()
		return
	var q := AskScreen.choose(UiText.t("update.ask") % [NewVersion.found, NewVersion.here().get_slice(" ", 0), roundi(Updater.pick(NewVersion.release).size / 1000000.0)], [
		[UiText.t("update.now"), Color8(70, 180, 40), func() -> void:
			_update_started = true
			end_title()
			push(UpdateScreen.make(NewVersion.release))],
		[UiText.t("update.what"), Color8(40, 120, 220), NewVersion.open],
		[UiText.t("style.wiiu.later"), Color8(90, 90, 100), Callable()]], 2, UiText.t("new.button") % NewVersion.found)
	q.first = 0
	push(q)


var restart_call := Callable()             # tests end nothing

## The files of the new version take the places of these, then the game ends and starts again. Everything that has to be read or written happens
## before. "" = done, else the file that could not be changed: then all is as it was.
func install(work: Updater) -> String:
	UiSettings.save_file()
	open_play.closed()
	if view.game: view.game.stop()
	await cheevos.finish(3.0)
	var stuck := work.swap()
	if stuck != "": return stuck
	if restart_call.is_valid():
		restart_call.call()
		return ""
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()
	return ""


## The mouse pointer is a hand, as a real system pointer, so it has no delay.
func _cursor() -> void:
	if UiSettings.handheld() or DisplayServer.get_name() == "headless":
		return
	var img := MenuIcons.image("hand", clampi(roundi(size.y / 24.0), 24, 96))
	Input.set_custom_mouse_cursor(ImageTexture.create_from_image(img), Input.CURSOR_ARROW, Vector2(img.get_size()) * Vector2(0.36, 0.06))


func first_screen() -> void:
	if RomVersions.made(RomCheck.keep_path) < RomVersions.MADE: RomCheck.mend()
	if not RomCheck.remembered() and not RomCheck.mend():
		show_only(FirstStart.new())
		if LaunchSetup.value("--game") != "":
			(top() as FirstStart).take_path(LaunchSetup.value("--game"))
			return
		if OS.has_feature("template"):       # a ROM beside the program is taken without a question
			var beside := OS.get_executable_path().get_base_dir()
			var found := Array(DirAccess.get_files_at(beside)).filter(func(f: String) -> bool: return f.get_extension().to_lower() == "nds")
			if found.size() == 2 and LaunchSetup.value("--campaign") == "" and not CampaignPack.staged():
				(top() as FirstStart).take_pair(PackedStringArray([beside.path_join(found[0]), beside.path_join(found[1])]), true)
			else:
				var originals := found.filter(func(f: String) -> bool: return not "newer" in f.to_lower())
				if originals.size() == 1:
					(top() as FirstStart).take_path(beside.path_join(originals[0]))
		return
	UiSound.start(self)
	front(true)


## Where the game begins, and where it comes back to when a game is left: the title of the DS game itself, or the main menu.
## The first time the player chooses a style.
func front(first := false, state := MainMenu.S.TITLE) -> void:
	if UiSettings.owns_window and DisplayServer.has_feature(DisplayServer.FEATURE_ICON):
		var icon := RomCheck.icon()
		if icon: DisplayServer.set_icon(icon)
	UiStyles.dress()
	if UiStyles.chosen() < 0:
		show_only(StyleScreen.make(true))
		return
	var last := UiSettings.mode()
	if first and UiSettings.num("boot") == 1 and last != "" and (last != "deluxe" or MainMenu.DELUXE_READY):
		var prefix := "newer_" if last == NativeCampaign.MODE else ""
		start_file(last, UiSettings.num(prefix + "file"), UiSettings.num(prefix + "who"))
	elif UiStyles.is_ds(UiStyles.now()):
		play_mode("vanilla")
		if first and view.game and UiSettings.num("hinted") == 0:      # once. After that it opens like the DS game, without a word of ours
			UiSettings.put("hinted", 1)
			UiSettings.save_file()
			toast(UiText.t("style.menu"))
	else:
		show_only(MainMenu.at_state(state))
		if first and UiStyles.now() == UiStyles.WIIU: StyleScreen.ask_again(self)


func rom_ready() -> void:
	if view.game:
		_close_game()      # it was running with the old file
	front(true)


# --- Screens ------------------------------------------------------------------------------------

func top() -> UiScreen:
	return stack[stack.size() - 1] if stack.size() > 0 else null


func push(s: UiScreen) -> void:
	s.app = self
	stack.append(s)
	add_child(s)
	move_child(_toast_view, -1)
	if egg.get_parent() == self: move_child(egg, -1)
	_show_stack()


func pop() -> void:
	if stack.is_empty():
		return
	_drop_top()
	_prompt_kind = ""         # bindings may have changed
	if stack.is_empty() and view.game == null:       # the title had to end for a room
		front()
		return
	if stack.is_empty():
		_back_to_game()
	else:
		top().opened()
	_show_stack()


func _drop_top() -> void:
	var s: UiScreen = stack.pop_back()
	remove_child(s)
	s.queue_free()


func _drop_all() -> void:
	while stack.size() > 0:
		_drop_top()


func show_only(s: UiScreen) -> void:
	_drop_all()
	push(s)
	if s is MainMenu: GfxUpscale.begin_early()
	if s is MainMenu and view.game == null and not _look_went_back() and not _greet():
		_prepare_deluxe()


## A look that closed the program the last time: said once, see LookGuard. True while the message is open.
func _look_went_back() -> bool:
	var died := ClassicGuard.news()
	if died != "":
		push(AskScreen.tell(UiText.t(died)))
		return true
	var look := LookGuard.news()
	if look == "": return false
	push(AskScreen.tell(tr("The game closed while the look %s was getting ready.") % tr(MenuLook.word(look)) + "\n" + tr("The look is Clean again. A newer driver for your graphics card may help.")))
	return true


func _prepare_deluxe() -> void:
	if view.game == null and UiSettings.num("graphics") == 1:
		HdScene.begin_early(self, CoreOptions.deluxe_style())


var _greeted := false
var driver_stopped := false          # the last session ended because of the graphics driver

## In the main menu, once Deluxe is wanted: one line about what was chosen for this PC, and the faster way to draw as an offer.
## True while it asks. Deluxe is prepared only after the answer: a program that is still making shaders cannot end in
## time, is ended by force (package/report.gd), and then would not start again.
func _greet() -> bool:
	if driver_stopped and not _greeted and not CoreOptions.d3d12() and not CoreOptions.hdr():
		_greeted = true
		push(AskScreen.choose(UiText.t("opt.driver.ask"), [
			[UiText.t("yes"), Color8(70, 180, 40), func(): UiSettings.put("driver", 1); GfxStart.again(get_tree())],
			[UiText.t("no"), Color8(90, 90, 100), _prepare_deluxe]], 0))
		return true
	if UiSettings.num("graphics") != 1:       # Classic runs well everywhere: nothing to say before Deluxe is wanted
		return false
	var line := GfxFit.greeting()
	if not _greeted and GfxHdr.should_ask():
		_greeted = true
		push(AskScreen.choose(UiText.t("opt.hdr.ask"), [
			[UiText.t("yes"), Color8(70, 180, 40), func(): UiSettings.put("hdr", 1); GfxStart.again(get_tree())],
			[UiText.t("no"), Color8(90, 90, 100), func(): CoreOptions.set_hdr_asked(); _prepare_deluxe()]], 1))
		return true
	if _greeted or not GfxStart.would_help():
		if line != "": toast(tr(line))
		return false
	_greeted = true
	push(AskScreen.choose(tr("Deluxe can be drawn faster on this PC after a restart.") + "\n" + tr("Restart now for a faster picture?"), [
		[tr("Restart Now"), Color8(70, 180, 40), func(): GfxStart.again(get_tree())],
		[tr("Later"), Color8(40, 120, 220), _prepare_deluxe]], 1))
	return true


## A screen without its own wallpaper (a question, the menu over the game) keeps what is below it visible.
func _show_stack() -> void:
	var on := true
	for k in range(stack.size() - 1, -1, -1):
		stack[k].visible = on
		if stack[k].wall:
			on = false
	view.visible = on and view.game != null
	view.hud.visible = stack.is_empty()


func toast(text: String, seconds := TOAST) -> void:
	_toast = text
	_toast_t = seconds
	_toast_for = seconds
	_toast_view.queue_redraw()


func quit() -> void:
	UiSettings.save_file()
	open_play.closed()
	if view.game:
		view.game.stop()
	await cheevos.finish(3.0)
	if quit_call.is_valid():
		quit_call.call()
	else:
		get_tree().quit()


# --- Game ---------------------------------------------------------------------------------------

## One menu for everything: Start opens ours, which has what the two of the DS had. In the Original styles they stay as they were, and with a
## friend on another PC, because the menu of the DS stops the game for both.
func one_menu() -> bool:
	var st := view.st
	return view.game != null and online_with == null and not UiStyles.is_ds(UiStyles.now()) and st.scene in ["level", "map"] and not st.paused and st.battle.is_empty() and not view.many.visible


func game_running() -> bool:
	return view.game != null


func continue_story(mode: String, path: String) -> void:
	if StoryProgress.continuation(mode, path).is_empty():
		push(AskScreen.tell("The shared story could not be read."))
		return
	play_mode(mode, path)
	if view.game and not view.game.open_file(0, 0): toast("Choose File 1 to continue your story.")


## Starts file 0 to 2 of a game with Mario (0), Luigi (1) or 2 to 4 players, straight to the world map when the core can do that.
## places: who each player chose, 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad. Empty: in this order.
func start_file(mode: String, file: int, player: int, places: Array[int] = []) -> void:
	if view.game == null and not (top() is ReadyScreen) and ReadyScreen.needed():
		push(ReadyScreen.make(func() -> void: _start_file(mode, file, player, places)))
		return
	_start_file(mode, file, player, places)


func _start_file(mode: String, file: int, player: int, places: Array[int]) -> void:
	var prefix := "newer_" if mode == NativeCampaign.MODE else ""
	UiSettings.put(prefix + "file", file)
	UiSettings.put(prefix + "who", player)
	play_mode(mode)
	CoreInput.shared().places = places
	if view.game and not view.game.open_file(file, player):
		toast(UiText.t("hud.own_menu") % (file + 1))
	elif view.game:
		if view.game.consoles() > 1: view.open(view.game)            # two pictures now
		_tell_cheats()
	if view.game and UiStyles.is_ds(UiStyles.now()):
		var narrow := ClassicGuard.why_narrow()
		if narrow != "": toast(UiText.t(narrow), 9.0)


## The minigames, alone or with up to 4 players on this PC.
func start_minigames(players: int) -> void:
	play_mode("vanilla")
	if view.game == null:
		return
	if not view.game.open_minigames(players):
		leave_game()
		push(AskScreen.tell(UiText.t("hud.nostart")))
		return
	_again = start_minigames.bind(players)
	_minigames = true
	view.open(view.game)
	if players > 1:
		toast(UiText.t("mini.start"))


## Mario vs. Luigi for two on this PC.
func start_versus() -> void:
	play_mode("vanilla")
	if view.game == null:
		return
	if not view.game.open_versus():
		leave_game()
		push(AskScreen.tell(UiText.t("hud.nostart")))
		return
	_again = start_versus
	view.open(view.game)


## Starts the game at its own title screen.
func play_mode(mode: String, story_path := "") -> void:
	_minigames = false
	CoreInput.shared().places = []
	var g: GameSource = make_source.call() if make_source.is_valid() else RunnerSource.new()
	g.online = online_with
	g.story_path = story_path
	g.online_file = online_file if online_with else -1
	g.cheevos = cheevos if mode == "vanilla" and online_with == null else null
	if view.game:                    # started from a menu over the DS title
		view.game.stop()
		view.game = null
	var problem := g.start(mode, RomCheck.keep_path, self)
	if problem != "":
		if stack.is_empty():
			show_only(MainMenu.new())
		push(AskScreen.nostart(problem))
		return
	g.on_crash = _crashed.call_deferred
	g.on_note = toast
	g.on_style = switch_graphics
	mode_now = mode
	if story_path.is_empty() and online_with == null:
		UiSettings.put("mode", mode)
		UiSettings.save_file()
	_again = play_mode.bind(mode) if story_path.is_empty() else continue_story.bind(mode, story_path)
	view.open(g)
	_drop_all()
	_back_to_game()
	_show_stack()
	if mode == "deluxe" and UiSettings.num("powers") == 1 and UiSettings.num("deluxe_told") == 0:      # once: a Fire Flower can be something else here
		UiSettings.put("deluxe_told", 1)
		UiSettings.save_file()
		toast(UiText.t("mode.deluxe.first"), 8.0)


## Everybody in the room was told to begin. The game source gets the provider before it starts.
func start_online(provider: NetProvider, game: String, file := -1) -> void:
	online_with = provider
	online_game = game
	online_file = file
	play_mode(CampaignPack.mode_of(provider.settings) if game == "coop" else "vanilla")


func playing_minigames() -> bool: return _minigames or online_with != null and online_game == "minigames"


## What leaving does: in a campaign the others play on, a match ends for both. When everybody else has left, it is like a game alone.
func leave_text() -> String:
	if open_play.company(): return "pause.leave.open"
	if online_with and not open_play.on(): return "pause.leave.online"
	return "pause.leave" if UiSettings.num("autosave") == 0 else "pause.leave.auto"


## One press: somebody's open game, or after a short search the own one, open for others. code: a friend's running game instead.
func quick_play(code := "") -> void:
	var search := func() -> void:
		if view.game: end_title()
		push(QuickScreen.make(code))
	var go := func() -> void:
		if view.game and (online_with or not at_title()):
			push(AskScreen.ask(UiText.t(leave_text()), func() -> void:
				leave_game()
				search.call()))
		else: search.call()
	if code != "" or online_with: go.call()
	else: OpenPlay.ask_first(self, go)


## The room that is open in the menu now, null = none.
func room() -> NetProvider:
	for s in stack:
		if s is MainMenu and s.online.p and s.online.p.state == NetProvider.State.IN_ROOM: return s.online.p
	return null


## Somebody pressed Join on Discord. Asks before a running game is left, and nothing else. A program that was just started for it, or has no
## game file yet, does it as soon as it can.
var _invited := ""
func join_room(code: String) -> void:
	if room() or code == open_play.code(): return
	_invited = ""
	if stack.is_empty() and view.game == null or top() is FirstStart or UiStyles.chosen() < 0 or top() is ReadyScreen:
		_invited = code
		return
	DisplayServer.window_request_attention()
	var go := func() -> void:
		if view.game: leave_game()
		var m := MainMenu.at_state(MainMenu.S.ONLINE)
		show_only(m)
		m.online.with_code.call_deferred(code)
	if view.game and (online_with or not at_title()): push(AskScreen.ask(UiText.t("discord.join") % code, go))
	else: go.call()


var _style_before := -1

## The next style, with the key. In a running level only the picture changes, nothing stops.
func switch_graphics() -> void:
	if UiStyles.chosen() < 0 or top() is StyleScreen or top() is FirstStart: return
	var was := UiStyles.now()
	choose_style(UiStyles.other(was, _style_before) if UiSettings.num("viewkey") == 1 else UiStyles.next(was))
	_style_before = was
	UiSound.play("cursor")
	toast(UiText.t("style") + ": " + UiStyles.title(UiStyles.now()))


## Picture and menus of a style. At a title the game goes over to the title of that style.
func choose_style(i: int) -> void:
	var was := UiStyles.now()
	UiStyles.use(i)
	if online_with == null and view.game and UiStyles.is_ds(was) and not UiStyles.is_ds(i) and at_title():
		_close_game()
		show_only(MainMenu.new())
	elif view.game == null and UiStyles.is_ds(i):
		front()
	else:
		var open := top()
		if open is MainMenu and view.game == null: show_only(MainMenu.at_state((open as MainMenu).state))
		elif open:
			open.opened()
			open.fit()
	view.refresh_all()


## The title, the file list and the options of the DS game: no progress is lost when it ends here.
func at_title() -> bool:
	if view.st.scene == "intro": return false      # the opening of a new file
	var kind := int(view.st.keys.get("kind", -1))
	return kind in [0, 4, 6] or kind < 0 and view.st.scene in ["title", "none"]


var _before_menu: Image           # the picture of the game when its menu opened
func open_menu() -> void:
	if view.game == null or stack.size() > 0:
		return
	view.game.set_paused(true)
	view.mouse_down = false
	UiSound.play("pause")
	_before_menu = BugReport.picture(get_viewport())      # a report from this menu shows the game, not the menu
	push(PauseScreen.new())


## Save states: the campaign on this PC with one picture, in a level or on the map.
func can_states() -> bool:
	return view.game != null and online_with == null and not open_play.on() and view.game.consoles() < 2 and not playing_minigames() and view.st.battle.is_empty() and view.st.scene in ["level", "map"]


## Alone on the map: Mario, Luigi and the Toads can change places.
func can_change_who() -> bool:
	return view.game != null and online_with == null and not open_play.on() and view.game.consoles() < 2 and not playing_minigames() and view.st.battle.is_empty() and view.st.scene == "map" and view.st.together == 1


## Puts the running game into a place. "" or the key of the text that says why not.
func save_state(n: int) -> String:
	if not can_states(): return "state.not_here"
	var shot := _before_menu if _before_menu and not stack.is_empty() else BugReport.picture(get_viewport())
	return SaveStates.save(view.game.save_state(), mode_now, n, {"place": discord.place(view.st), "players": view.st.together}, shot)


func load_state(n: int) -> void:
	var wrong := "state.not_here"
	if can_states():
		var data := SaveStates.bytes(mode_now, n)
		var result := view.game.load_state(data) if not data.is_empty() else 4
		wrong = "" if result == 0 else SaveStates.WHY.get(result, "state.damaged")
	if wrong != "":
		if stack.is_empty(): toast(UiText.t(wrong), 5.0)
		else: push(AskScreen.tell(UiText.t(wrong)))
		return
	if not stack.is_empty(): resume()
	toast(UiText.t("state.loaded"))


## F5 and F7: the first place, without a menu.
func _quick_state(load_it: bool) -> void:
	if not stack.is_empty() or not can_states(): return
	if load_it:
		if SaveStates.look(mode_now, StateScreen.QUICK).is_empty(): toast(UiText.t("state.none"))
		else: load_state(StateScreen.QUICK)
		return
	var wrong := save_state(StateScreen.QUICK)
	toast(UiText.t("state.kept" if wrong == "" else wrong))


## The bug report screen, over whatever is shown now. The game stands still meanwhile.
func report_bug() -> void:
	if top() is ReportScreen or top() is MarkScreen:
		return
	var here := where_now()
	var paused := _before_menu != null and stack.any(func(s: UiScreen) -> bool: return s is PauseScreen)
	var menu: Image = BugReport.picture(get_viewport()) if paused else null      # the menu itself can be what is wrong
	var shot := _before_menu if _before_menu and stack.any(func(s: UiScreen) -> bool: return s is PauseScreen) else BugReport.picture(get_viewport())
	if view.game and stack.is_empty():
		view.game.set_paused(true)
		view.mouse_down = false
	UiSound.play("pause")
	push(ReportScreen.make(shot, here, menu))


## Where the player is, in one line for a bug report.
func where_now() -> String:
	var out := "menu" if stack.size() < 2 and view.game == null else ""
	if view.game:
		var all: Array = view.st.keys.get("players", [])      # where exactly he stands: a fault can be looked at in the same place
		var one: Dictionary = all[0] if not all.is_empty() and all[0] is Dictionary else {}
		var spot := "%d,%d power %d" % [int(one.get("x", 0)) >> 12, -int(one.get("y", 0)) >> 12, int(one.get("power", 0))] if one.has("x") else "?"
		out = "%s, %s, World %d, course %d, area %s, at %s, player %s, time %d, step %s" % [mode_now, view.st.scene, view.st.world, view.st.node,
			view.game.place_name(), spot, ["Mario", "Luigi"][clampi(view.st.character, 0, 1)], view.st.time, str(view.st.keys.get("turn", "?"))]
	out += " | %d pictures a second, quality %s, size %d %%, scale %d %%, %s" % [Engine.get_frames_per_second(), CoreOptions.QUALITY_NAMES[CoreOptions.deluxe_quality()], CoreOptions.deluxe_share(),
		roundi(get_viewport().scaling_3d_scale * 100.0), RenderingServer.get_current_rendering_method()]
	return "%s | graphics %s, style %s, window %s, online %s, controllers: %s" % [out, UiStyles.IDS[UiStyles.now()],
		str(CoreOptions.deluxe_style()), str(get_window().size), online_game if online_with else "no",
		", ".join(CoreInput.shared().devices.map(func(c: CoreDevice) -> String: return c.name))]


func resume() -> void:
	_drop_all()
	_back_to_game()
	_show_stack()


func _back_to_game() -> void:
	# The game goes on when the button that closed the menu is let go, so that button does nothing in it.
	_wait_release = nav.anything_held()
	_waited = 0.0
	_before_menu = null
	if view.game and not _wait_release:
		view.game.set_paused(false)


func leave_game() -> void:
	OwnColours.theirs = {}
	_close_game()
	front(false, MainMenu.S.GAME)


## The save on disk was just replaced: start again with it.
func restart_game() -> void:
	view.game.stop(false)
	view.game = null
	play_mode(mode_now)


## The game's own process ended. The window stays, and the last save is on disk.
func _crashed(why: String) -> void:
	if view.game == null:
		return
	_drop_all()
	var back := OpenPlay.lost_game() if open_play.company() else ""      # the others play on without him
	push(AskScreen.choose((why + "\n" if why != "" else "") + UiText.t("crash.saved"), [
		[UiText.t("crash.back" if back != "" else "crash.again"), Color8(70, 180, 40), func(): _close_game(); quick_play(back) if back != "" else _again.call()],
		[UiText.t("crash.menu"), Color8(40, 120, 220), leave_game]], 0, UiText.t("crash.head")))


## An online room needs the game program for itself. The title of the DS game that runs behind the menu ends, the menu stays. It comes
## back when the last menu closes, see pop().
func end_title() -> void:
	if view.game == null or online_with: return
	view.game.stop()
	view.game = null
	view.st.scene = "none"
	for s in stack.duplicate():
		if s is MainMenu: continue
		stack.erase(s)
		remove_child(s)
		s.queue_free()
	view.refresh_all()
	_show_stack()


func _close_game() -> void:
	CoreMic.shared().close()
	open_play.closed()
	if online_with:
		# Flush the last confirmed story before the provider drops its connection.
		if view.game is RunnerSource and view.game.player: view.game.player._write_save()
		online_with.leave()
		online_with = null
	if view.game:
		view.game.stop()
	view.game = null
	view.st.scene = "none"


## The runner is a child of this node, so it steps after this function and before PlayView collects the pictures.
## A PC without memory: the driver cannot make a picture any more, and everything stands still (8 GB, 0.4 free, report of 31 Dec). Said once, and only while
## a 3D style is on. Free memory is the word of Windows, which counts what it can take back at once.
const MEMORY_LOW := 500                # MB
var _memory_told := false
var _memory_in := 20.0

static func memory_short(free_mb: int, in_3d: bool) -> bool: return free_mb > 0 and free_mb < MEMORY_LOW and in_3d

func _watch_memory(delta: float) -> void:
	_memory_in -= delta
	if _memory_told or _memory_in > 0.0: return
	_memory_in = 10.0
	var free_mb: int = OS.get_memory_info().get("free", 0) >> 20
	if memory_short(free_mb, view.game != null and CoreOptions.graphics() == CoreOptions.Graphics.DELUXE):
		_memory_told = true
		toast(UiText.t("guard.memory") % free_mb, 14.0)


func _process(delta: float) -> void:
	if touch_controls:
		touch_controls.set_active(view.game != null and stack.is_empty() and not _wait_release)
	_read_pads()
	_watch_memory(delta)
	_fps.visible = UiSettings.num("showfps") == 1
	if _fps.visible:
		_fps.add_theme_font_size_override("font_size", roundi(size.y / 40.0))
		_fps.text = UiText.t("opt.fps.n") % Engine.get_frames_per_second()
	if not egg.faces.is_empty() and not top() is MainMenu: egg.clear()
	if view.game and stack.is_empty():
		var held := 0
		for d in CoreInput.shared().devices: held |= d.read_actions()
		if egg.watch(held):
			UiEgg.walters = not UiEgg.walters
			toast("Walter!" if UiEgg.walters else "Mushrooms are back")
	# Without V-Sync, or behind other windows, the menu alone ran at 2000 pictures a second. A game sets its own limit when it starts
	if view.game == null and Engine.max_fps == 0: Engine.max_fps = maxi(roundi(CoreOptions.monitor_rate() * 1.5), 90)
	CoreInput.start_is_menu = one_menu()
	_steps(nav.tick(delta), true)
	_look_for_friends(delta)
	if _invited != "" and (view.game or top() is MainMenu) and not top() is ReadyScreen: join_room(_invited)
	if view.game:
		if _wait_release:      # never for long: a lost release or a stick that does not rest in the middle would stop the game for good
			_waited += delta
			if _waited > RELEASE_AT_MOST: nav.forget_lost()
		if _wait_release and (not nav.anything_held() or _waited > RELEASE_AT_MOST * 2.0):
			_wait_release = false
			if stack.is_empty():
				view.game.set_paused(false)
		view.names = open_play.chosen()
		if Engine.get_process_frames() % 20 == 0 and not top() is MainMenu and OwnColours.meet(view.st.keys.get("who") if view.st.keys.get("who") is Array else [], view.game.first_player(), view.game.players_here(), view.game.dresses()) and view.game.has_method("dress"): view.game.dress()
		view.step(delta, stack.is_empty() and not _wait_release)
		if online_with and online_with.link:
			online_with.playing()
		var match_now: Dictionary = online_with.link.status().get("game", {}) if online_with and online_with.link else {}
		if match_now.get("state", "") == "ended":  # the friend left or the connection is lost: say why, never just stop
			var why: String = match_now.message
			leave_game()
			push(AskScreen.tell(why))
		elif view.game.state().get("left", 0):      # quit on the map, game over or the end of the credits
			leave_game()
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast_view.queue_redraw()


## The DS menus look for another DS nearby. There is none, so the ways of this port are offered: online, or two on this PC.
var _search := 0.0
func _look_for_friends(delta: float) -> void:
	if view.game == null or online_with or not view.game.state().get("search", false):
		_search = 0.0
		return
	if not stack.is_empty() or _search < 0.0: return
	_search += delta
	if _search < 1.2: return
	_search = -1.0                     # once for each search
	view.game.set_paused(true)
	push(MainMenu.together(2 if int(view.st.keys.get("kind", 0)) == 385 else 0))


# --- Input --------------------------------------------------------------------------------------

func _steps(list: Array[StringName], repeat: bool) -> void:
	for a in list:
		if top():
			if top() is MainMenu and not repeat and _secret(a): continue
			top().nav(a, repeat)
		elif view.game and view.hud.picking >= 0:
			view.nav(a)


## Buttons of the main menu for the secret. True when the press belongs to it. The faces leave when a game starts.
func _secret(a: StringName) -> bool:
	var b := &"b" if a == &"back" or a == &"alt" and UiNav.device == "nintendo" else &"a" if a == &"accept" else a
	var mine := egg.waits() and b in [&"a", &"b"]
	var who := egg.press(b)
	if who != "":
		egg.send(who == "walter")
		UiSound.play("decide")
	return mine


func _input(e: InputEvent) -> void:
	if touch_controls:
		if touch_controls.active and (e is InputEventScreenTouch or e is InputEventScreenDrag):
			var drag := e is InputEventScreenDrag
			touch_controls.feed(e.index, e.position - global_position, drag or (e.pressed and not e.canceled), drag)
			get_viewport().set_input_as_handled()
			return
		if e is InputEventMouse:
			if touch_controls.active and e.device == InputEvent.DEVICE_ID_EMULATION: return
			e = make_input_local(e)
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_A, KEY_B] and top() is MainMenu and egg.waits():
		_secret(&"accept" if e.physical_keycode == KEY_A else &"back")      # the letters themselves, although A is Left here
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and top() is MainMenu and egg.click(e.position):
		UiSound.play("cursor")
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.physical_keycode == KEY_F2 and NewVersion.found != "" and (view.game == null or at_title()):
		if e.pressed and not e.echo: ask_update()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.physical_keycode == KEY_F1:
		if e.pressed and not e.echo:
			report_bug()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.physical_keycode in [KEY_F5, KEY_F7] and e.pressed and not e.echo:
		_quick_state(e.physical_keycode == KEY_F7)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.physical_keycode == KEY_F8 and e.pressed and not e.echo:
		switch_graphics()
		return
	if not touch_controls and e is InputEventKey and e.pressed and not e.echo and (e.physical_keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):
		UiSettings.put("window", 2 if UiSettings.num("window") < 2 else 0)
		UiSettings.save_file()
		if top() is MainMenu:
			(top() as MainMenu)._build()
		get_viewport().set_input_as_handled()
		return
	if top() and top().grab(e):
		nav.event(e)      # only to know what is held
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouse:
		_mouse(e)
		return
	var list := nav.event(e)
	if e is InputEventKey or e is InputEventJoypadButton:
		if e.is_pressed() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_steps(list, false)
	if top():
		get_viewport().set_input_as_handled()


## Controllers and bindings of scripts/core: GameCube adapters in menus, and the three extra buttons in the game.
func _read_pads() -> void:
	CoreInput.shared().poll()
	# Track this even in menus and on the map, so a held stick never fires on returning to a level.
	var road_now := _road_held
	if _road_focused:
		var tilt := UiPads.course_bar_axis()
		road_now = tilt > COURSE_BAR_OFF if _road_held else tilt >= COURSE_BAR_ON
	var road_down := road_now and not _road_held
	_road_held = road_now
	for d in CoreInput.shared().devices:
		if d.kind != CoreNames.KEYBOARD and not _pads.has(d.id) and d.read_actions() != 0:
			_pads[d.id] = d.name
	_steps(nav.feed_bits(UiPads.menu_bits()), false)
	var kind := UiNav.picture_kind()
	if kind != _prompt_kind:
		_prompt_kind = kind
		UiPrompt.override = UiPads.words(kind)
	if view.game == null or stack.size() > 0:
		_extra = UiPads.ALL        # what is held while a menu closes does nothing yet
		return
	var many := view.many.visible
	if many:
		view.hands = UiPads.hands(view.many.players())
	var now := UiPads.held(view.sub_visible() or many, view.st.a_touches(), online_with != null and view.st.here < 2) & (UiPads.MENU if many else -1)
	if _wait_release:
		_extra &= now
		return
	view.stick = UiPads.stick(view.st.sub == "touch")
	var down := now & ~_extra
	var up := _extra & ~now
	_extra = now
	if down & UiPads.MENU and view.hud.picking < 0:
		open_menu()
		return
	for who in UiPads.ITEMS.size():
		if down & UiPads.ITEMS[who]:
			if view.hud.picking >= 0: view.pick(false)
			else: view.touch_button(true, who)
		elif up & UiPads.ITEMS[who]: view.touch_button(false)
	if down & UiPads.PEEK and view.hud.picking < 0:
		_peek()
	if road_down: _toggle_course_bar()


## The shortcut changes only the existing course-bar preference, not the other HUD modes.
func _toggle_course_bar() -> void:
	if not view.game or not stack.is_empty() or _wait_release or UiStyles.now() != UiStyles.HYBRID \
		or view.st.scene != "level" or view.st.paused or not view.st.has_course() or not view.hud.shown() \
		or view.hud.picking >= 0 or view.hud.menu_here or view.many.visible or view.sub_visible():
		return
	var show := UiSettings.num("hudshow")
	if show == 2: return          # "Only the Picture" is a deliberate choice; don't turn the rest back on.
	UiSettings.put("hudshow", 1 - show)
	if not UiSettings.save_file(): toast(UiText.t("save.write"))
	view.hud.queue_redraw()


## A controller that somebody plays with is gone: the game stops until it is back or another one is used.
func _devices_changed() -> void:
	for id: String in _pads.keys():
		if CoreInput.shared().find(id):
			continue
		var name: String = _pads[id]
		_pads.erase(id)
		nav.clear()            # what it held is not held any more
		if view.game and not (online_with and (view.many.visible or view.st.here > 1)):       # the others at this PC play on: the match does not wait
			open_menu()
		toast(UiText.t("pad.gone") % name)


## Shows the original bottom screen on request. In minigames, where it is always there, the button changes its size.
func _peek() -> void:
	if view.st.sub == "touch":
		UiSettings.put("touch", view.touch_now() % 3 + 1)      # what it looks like now -> the next one
	else:
		view.next_peek()
	UiSound.play("cursor")


func _mouse(e: InputEventMouse) -> void:
	if e is InputEventMouseMotion:
		if e.relative.length_squared() < 0.5:
			return
		UiNav.device = "mouse"
		if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if top():
			top().mouse_move(e.position)
		elif view.game:
			view.set_mouse(e.position)
		return
	var b := e as InputEventMouseButton
	if b == null:
		return
	UiNav.device = "mouse"
	if top():
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				top().mouse_down(b.position)
			else:
				top().mouse_up()
		elif b.pressed and b.button_index == MOUSE_BUTTON_RIGHT:
			top().nav(&"back")
		elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			top().mouse_wheel(-1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif view.game and b.button_index == MOUSE_BUTTON_LEFT:
		if b.pressed and view.hud.picking < 0 and view.hud.area_at(b.position) == "menu": open_menu()
		else: view.click(b.position, b.pressed)


# --- Files --------------------------------------------------------------------------------------

func _dropped(files: PackedStringArray) -> void:
	if files.is_empty():
		return
	var s := top()
	if s is FirstStart:
		s.dropped(files)
	elif s is MainMenu and files[0].get_extension().to_lower() in SaveVault.ENDS:
		s.import_path(files[0])
	elif online_with == null and (s is MainMenu or (s == null and view.game and at_title())):
		if files.size() != 1:
			toast(UiText.t("campaign.single"))
		elif DirAccess.dir_exists_absolute(files[0]) or files[0].get_extension().to_lower() in CampaignPack.INPUTS:
			add_campaign(files[0])


var _reading_campaign := false
var _pending_campaign := ""
var _pending_quiet := false
var _pending_required := ""


func finish_campaign_setup(explicit_path := "", discovered := false) -> void:
	if explicit_path != "" and (not discovered or _pending_campaign == ""):
		_pending_campaign = ""
		add_campaign(explicit_path, discovered)
		return
	if _pending_campaign != "":
		var path := _pending_campaign
		_pending_campaign = ""
		add_campaign(path, _pending_quiet, _pending_required)


func add_campaign(path: String, quiet := false, required_id := "") -> void:
	if _reading_campaign or path == "": return
	if not quiet and required_id == "" and CampaignPack.is_gear(path):
		_reading_campaign = true
		UiWork.add(func():
			var status := CampaignPack.install_gear(path)
			_gear_done.call_deferred(status))
		return
	if not RomCheck.remembered():
		_pending_campaign = path
		_pending_quiet = quiet
		_pending_required = required_id
		if not quiet: toast(UiText.t("campaign.queue"))
		return
	_reading_campaign = true
	# Register the extension on the main thread before patching on the worker.
	CoreNative.available()
	if not quiet: toast(UiText.t("campaign.checking"))
	UiWork.add(func():
		var result := CampaignPack.stage(path, required_id)
		_campaign_done.call_deferred(result, quiet, required_id))


func _gear_done(status: String) -> void:
	_reading_campaign = false
	if status in ["installed", "icon"]: CampaignPack.Gear.gear_changed()
	toast(UiText.t("gear." + status))


func _campaign_done(result: Dictionary, quiet: bool, required_id := "") -> void:
	_reading_campaign = false
	if result.ok: result.message = UiText.t("campaign.ready")
	if quiet or online_with or top() is FirstStart or top() is StyleScreen or (view.game and not at_title()):
		toast(result.message)
	elif result.ok:
		var ready := AskScreen.choose(result.message, [
			[UiText.t("campaign.play"), Color8(70, 170, 52), _launch_campaign.bind(false)],
			[UiText.t("campaign.together"), Color8(20, 135, 185), _launch_campaign.bind(true)],
			[UiText.t("back"), Color8(75, 112, 195), Callable()]], 2, "Newer DS")
		ready.first = 1 if required_id != "" else 0
		push(ready)
	else:
		var retry := AskScreen.choose(result.message, [
			[UiText.t("campaign.retry"), Color8(70, 170, 52), func(): pick_file("campaign", add_campaign.bind(false, required_id))],
			[UiText.t("back"), Color8(40, 120, 220), Callable()]], 1, "Newer DS Beta")
		retry.first = 0
		push(retry)


func _launch_campaign(together: bool) -> void:
	if not CampaignPack.staged(): return
	if view.game: _close_game()
	var menu := MainMenu.at_state(MainMenu.S.ONLINE if together else MainMenu.S.FILES)
	show_only(menu)
	menu._choose_game(2)
	menu.file = UiSettings.num("newer_file")
	if together:
		menu.online.game = 1
		menu.online.file = menu.file
		menu.online.newer = true
		menu.online.deluxe = false
	else:
		menu.sel = menu.file
	menu._build()


## The system file picker, the only window of the operating system the UI opens.
func pick_file(kind: String, done: Callable) -> void:
	if picker.is_valid():
		picker.call(kind, done)
		return
	if not UiSettings.handheld() and not UiNav.device in ["keys", "mouse"]:       # Windows' own window cannot be used with a controller
		push(PickScreen.make(kind, done))
		return
	if _dialog:
		_dialog.queue_free()
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.file_mode = {"save_out": FileDialog.FILE_MODE_SAVE_FILE, "wii": FileDialog.FILE_MODE_OPEN_DIR}.get(kind, FileDialog.FILE_MODE_OPEN_FILE)
	if kind != "wii":
		_dialog.filters = PackedStringArray([{"rom": "*.nds,*.zip", "campaign": "*.7z,*.nds,*.srl,*.zip,*.xdelta,*.xdelta3,*.vcdiff", "zip": "*.zip", "save_in": ",".join(SaveVault.ENDS.map(func(e: String) -> String: return "*." + e))}.get(kind, "*.sav")])
	if kind == "save_out":
		_dialog.current_file = "New Super Mario Bros.sav"
	_dialog.file_selected.connect(func(p: String): done.call(p))
	_dialog.dir_selected.connect(func(p: String): done.call(p))
	add_child(_dialog)
	_dialog.popup_centered_ratio(0.6)


# --- Rest ---------------------------------------------------------------------------------------

func _setting_changed(key: String) -> void:
	if key in ["hdr", "driver"] and GfxStart.would_help() and not game_running():
		push(AskScreen.choose(UiText.t("opt.hdr.next"), [[tr("Restart Now"), Color8(70, 180, 40), func(): GfxStart.again(get_tree())], [tr("Later"), Color8(40, 120, 220), Callable()]], 1))
	if key in UiSettings.CHEATS:
		if view.game: view.game.set_cheats(UiSettings.cheats())
		return
	view.arrange()


## Says which cheats are on when a file starts: nobody should wonder why Mario is never hurt.
func _tell_cheats() -> void:
	var on := UiSettings.CHEATS.filter(func(k: String) -> bool: return UiSettings.num(k) == 1)
	if on.size() and online_with == null: toast(UiText.t("cheats.on") % ", ".join(on.map(func(k: String) -> String: return UiText.t("opt." + k))), 5.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_road_focused = false
		nav.clear()
		if touch_controls: touch_controls.clear()
		AudioServer.set_bus_mute(0, UiSettings.num("mute") == 1)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_road_focused = true
		_road_held = true     # first return to neutral, even if a stick is held across task switching
		AudioServer.set_bus_mute(0, false)
	elif what == NOTIFICATION_APPLICATION_PAUSED and touch_controls:
		touch_controls.clear()
		nav.clear()
		if not online_with: open_menu()
		UiSettings.save_file()
	elif what == NOTIFICATION_APPLICATION_RESUMED and touch_controls:
		_fit_phone()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		UiSettings.save_file()


## Short message in the upper band: comes down, stays a moment and goes up again.
func _draw_toast() -> void:
	if _toast_t <= 0.0:
		return
	var d := MenuDraw.on(_toast_view, UiScreen.scale_for(size))
	var v := size / d.k
	var w := minf(MenuDraw.text_size(_toast, 0.4).x + 60.0, v.x - 80.0)
	var t := UiScreen.ease_out(minf(_toast_for - _toast_t, _toast_t) / 0.2)
	d.alpha = t
	var room_there := v.y * 256.0 / 192.0 * 0.5                  # over the game: between the counters on both sides
	if view.game and stack.is_empty() and w > room_there:         # in two or three lines
		var letters := MenuDraw.whole(0.36)
		var lines := MenuDraw.lines_of(_toast, letters, room_there - 40.0)
		var h := lines.size() * 30.0 + 16.0
		var r := Rect2((v.x - room_there) / 2.0, lerpf(-h - 20.0, 6.0, t), room_there, h)
		d.plate(r, MenuDraw.DARK, 0.85)
		d.text_box(_toast, Vector2(v.x / 2.0, r.position.y + 8.0), letters, room_there - 40.0, 30.0, MenuDraw.GOLD, 1)
		return
	d.info(_toast, Rect2((v.x - w) / 2.0, lerpf(-60.0, 6.0, t), w, 42), 0.4, MenuDraw.GOLD)
