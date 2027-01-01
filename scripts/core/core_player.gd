class_name CorePlayer
extends Control
## Runs the original game (NsmbCore): 60 steps per second, drawing at any rate.
##
## One drawn frame:
##   1. the engine reads the window's events (keyboard, mouse, pads) and calls _process
##   2. CoreStepClock says how many steps are due, usually 0 or 1
##   3. for each step: read every device now, run the step, take its sound
##   4. the newest picture is drawn and shown
## Input delay from this side:
##   - The adapter is read on its own thread. The step uses its newest report.
##   - V-Sync off: a step runs within one drawn frame of its time, so Unlimited or a high limit gives the least delay.
##   - V-Sync on: the picture waits for the monitor, up to one monitor frame. late_input spends that wait before step 3
##     instead of after it.
##   - The original game adds its own delay. That is part of the game and stays.
##
## Start it with start(rom_bytes). With autostart it uses the variable FIXTURE or CoreOptions.rom_path().

signal started
signal stopped(reason: String)
signal crashed(reason: String)     # the game's own process ended. message shows it, restart() starts it again
signal left_game                  # the game has left for its title: the menu takes over. start_file() begins the next one
signal eased(what: String)         # the graphics were made easier for this PC, tell the player
signal menu_requested             # the "menu" action was pressed
signal style_requested            # the "graphics" action was pressed
signal item_requested             # the "use stored item" action was pressed

## A test core (VD_CORE_EXE) must never write into the player's save.
static var save_file := "user://core/save.bin" if CoreNative.test_core() == "" else "user://core/test_save.bin"

const SAVE_CHECK_STEPS := 60
const START_BIT := 8              # PADB_START
const CLASSIC := 16               # the Classic picture in parts
const PICTURES := 1               # NsmbCore.set_output
const LISTS := 6
const WIDE := 512                 # DS pixels to prepare for wide windows
const RESERVE_USEC := 6000        # late_input: time kept free for drawing

@export var autostart := true
@onready var view: CoreView = %View
@onready var audio: CoreAudio = %Audio
@onready var message: Label = %Message

var rays: HdRtx                    # ray traced light, made when it is switched on
var upscale: GfxUpscale           # NVIDIA DLSS, made when it is switched on
var _upscale_asked := 0
var _upscale_told := 0
static var _upscale_ready := false        # DLSS has been made ready since the program started
var _fit := GfxFit.new()          # makes Deluxe easier on a PC that is too slow for it
var _fed := 0                     # steps that Deluxe has seen since it was switched on
var _shown_place: Node            # scenery of the last picture: with another one nothing of the old may shine through
var deluxe: HdScene               # the Deluxe picture, made when it is first needed
var core: RefCounted
var clock := CoreStepClock.new()
var pace: LowDelay                # waits at the right moment of every frame, so the newest input gets into the picture
var ahead := CoreRunAhead.new()            # the game on its own clock, docs/LATENCY.md. Not active: step() below runs it
var controls := CoreFastControls.new()
var steps_done := 0
var paused := false: set = set_paused
var _running := false
var _warming := false
var _preparing := false           # Deluxe gets a new place ready while the DS picture is shown
var _warm_since := 0
## The card "World 1-1" stays until the scenery of the level is ready, so that the old picture never shows at its start.
const CARD_STEPS := 80           # the card is fully there, and does not fade yet
const CARD_MS := 25000          # a slow PC, or one that is busy with something else: rather a long card than the picture of the DS in another style
var _card_from := -1             # step at which the card came
var _card_since := -1            # the game waits at the card since then
var _card_over := false
## A place opens out of black. If its scenery is not ready by then (a pipe, a door) the game waits there, still black. Online nothing can wait: there it stays black for a moment while the game goes on.
const CURTAIN_MS := 8000
const CURTAIN_MAP_MS := 15000
const CURTAIN_ONLINE_MS := 700
var _curtain_since := -1
var _curtain_over := false        # it took too long here: the DS picture is shown until the scenery is there
const WARM_HOLD_MS := 3000
var _warm_told := -1
var _waits := false
var _left := false
var online := false               # a game with a friend: nothing may stop its time, and it has no save file
## Somebody at another PC has joined the running game: as in an online game nothing may stop its time. The save file stays the own one.
var company := false:
	set(on):
		if company == on: return
		company = on
		if not _running: return
		if on and paused or not on and _no_input: set_paused(true)      # with a menu open the game goes on behind it as soon as he is there, and stops when he left
		_hold()
var _no_input := false
var _rom := PackedByteArray()
var _slowest := 0.0               # recent time needed for the steps of one frame, in microseconds
var _saved_hash := 0
var story_resume_path := ""  # Pinned to one adventure for this runner.
var _story_write_failed := false
var _story_origin := PackedByteArray()
var before_run := Callable()      # (core): the game is loaded and has not made its first step yet. For achievements
var visit_save := Callable()
var _last_visit := PackedByteArray()
var online_save := Callable()     # Receives finalized co-op snapshots, never a personal save.
var _followed := -1.0             # monitor rate last given to the clock


func _ready() -> void:
	var hint: Control = preload("res://scripts/core/blow_hint.gd").new()
	hint.player = self
	add_child(hint)
	CoreDsOptions.player = self
	pace = LowDelay.new()
	add_child(pace)
	CoreOptions.changed().connect(_on_option)
	_on_option("dots")
	view.wide_changed.connect(func() -> void: if core: _choose_picture())
	view.eased.connect(func(what: String) -> void: eased.emit(tr(what)))
	CoreInput.shared().devices_changed.connect(_on_devices)
	_apply_view_options()
	_apply_options.call_deferred()   # after the start-up code of the older scenes, which sets a frame limit of its own
	if autostart:
		var path := OS.get_environment("FIXTURE")
		if path == "":
			path = CoreOptions.rom_path()
		start(FileAccess.get_file_as_bytes(path) if path != "" else PackedByteArray())


func _exit_tree() -> void:
	stop()
	if upscale: upscale.stop()


func start(rom: PackedByteArray) -> bool:
	stop()
	core = CoreNative.new_core()
	if core == null:
		return _fail(CoreNative.why())
	if rom.is_empty():
		return _fail(tr("Choose your New Super Mario Bros. (USA) ROM first."))
	if not _load_save():
		return _fail(tr("Could not safely read or back up the save. Check the file and free space."))
	if not core.load_rom(rom):
		var why: String = core.get_info().error
		return _fail(why if why != "" else tr("This file is not New Super Mario Bros. (USA)."))
	_rom = rom
	if before_run.is_valid(): before_run.call(core)
	_close_deluxe()
	_choose_picture()
	message.hide()
	audio.begin(core)
	clock.reset()
	steps_done = 0
	_left = false
	_running = true
	controls.begin(core)
	ahead.begin(core, CoreOptions.run_ahead())
	_hold()
	started.emit()
	return true


## Straight to the world map with one of the three save files. After start(). character: 0 Mario, 1 Luigi, 2 to 4 so many players
## together, OWN_CAMERAS: two, each with a console and a camera of his own.
const OWN_CAMERAS := 5
const TOADS := 8                 # alone as Yellow Toad, one more: as Blue Toad
var deluxe_mode := false          # the game mode with more power-ups, see core/deluxe
var opening := false              # an empty file begins with the scene at Peach's castle, as in the file menu of the original
func start_file(file: int, character := 0, new_game := false) -> bool:
	var start_flags := (16 if deluxe_mode else 0) + (32 if opening else 0)
	if not story_resume_path.is_empty():
		if file != 0 or new_game or character >= 2: return false
		start_flags |= 64
	if core == null or not core.start_file(file, character + start_flags, new_game):
		return false
	var many := 2 if character == OWN_CAMERAS else 1 if character >= TOADS else maxi(character, 1)
	consoles = 2 if character == OWN_CAMERAS else 1
	CoreInput.shared().party = many
	CoreInput.shared().keep_seats(many > 2)       # nobody gets another figure because somebody's controller is gone
	_choose_picture()
	_left = false
	clock.reset()
	ahead.begin(core, CoreOptions.run_ahead())   # a new game ends the old clock
	_hold()
	return true


## The minigames for 1 to 4 players, each with a console of his own on this PC. After start(). With one player the records are
## kept in the save file, as on the DS. The matches of several change nothing in it. versus: Mario vs. Luigi for two instead.
func start_minigames(players: int, versus := false) -> bool:
	var luck := randi() & 0x7fffffff
	if core == null or not (core.start_versus(luck) if versus else core.start_minigames(players, luck)):
		return false
	consoles = players
	CoreInput.shared().party = players
	_choose_picture()
	_left = false
	clock.reset()
	ahead.begin(core, CoreOptions.run_ahead())
	_hold()
	return true


## Takes over the core of a room (NetLink.core) whose online game begins. The save file is not read and not written.
## rom: the scenery of Deluxe is built from it. here: how many play at this PC. apart: each of them has a console of his own (minigames),
## else they share one picture (co-op).
func start_online(from: RefCounted, rom: PackedByteArray, here := 1, apart := true) -> bool:
	stop()
	_rom = rom
	if from == null:
		return _fail(tr("The online game could not be started."))
	core = from
	online = true
	consoles = here if apart else 1
	CoreInput.shared().party = here
	CoreInput.shared().keep_seats(here > 1)
	_saved_hash = 0
	_close_deluxe()
	_choose_picture()
	message.hide()
	audio.begin(core)
	clock.reset()
	steps_done = 0
	_left = false
	_running = true
	controls.begin(core)
	core.net_command("display 0")     # nobody starts before the graphics of both PCs are ready
	if not ahead.begin(core, CoreOptions.run_ahead()):
		stop()
		return _fail(tr("The online game could not be started."))
	_when_ready()
	started.emit()
	return true


func _when_ready() -> void:
	while _running and online and _warming:
		await get_tree().process_frame
	if _running and online:
		core.net_command("display 1")


## Save states, see SaveStates. The bytes, or a single one that says why not.
func save_state() -> PackedByteArray:
	return core.state_save() if _running and not online and consoles < 2 and ahead.active and core.has_method("state_save") else PackedByteArray([2])


## 0 = the game stands where the state was made. Else it goes on as before, see SaveStates.WHY.
func load_state(state: PackedByteArray) -> int:
	if not _running or online or consoles > 1 or not ahead.active or not core.has_method("state_load"): return 2
	var result: int = core.state_load(state)
	if result != 0: return result
	ahead.resend()                 # the loudness and the cheats of now, not those of then
	clock.reset()
	_curtain_since = -1
	_curtain_over = false
	_card_from = -1
	_card_since = -1
	_card_over = false
	_bridge_from = -1
	_card_left = -1
	_loaded_from = steps_done if deluxe and deluxe.visible else -1
	if upscale: upscale.reset()
	_hold()
	_choose_picture()
	return 0


func stop() -> void:
	if not _running:
		return
	_running = false
	_write_save()
	audio.end()
	ahead.end()
	core.stop()
	core = null
	online = false
	company = false
	CoreInput.shared().keep_seats(false)
	_no_input = false


## Starts the same game again, for example after a crash. Continues from the last save data.
func restart() -> bool:
	return start(_rom)


func _crash(reason: String) -> void:
	_running = false
	_write_save()   # what the game had saved before the crash
	audio.end()
	core = null
	message.text = reason + "\n\n" + tr("Press Start or Enter to start it again.")
	message.show()
	crashed.emit(message.text)


func is_running() -> bool:
	return _running


func set_paused(on: bool) -> void:
	if common():          # the common game goes on. Only the own buttons are let go
		if paused: clock.reset()
		paused = false
		_no_input = on
		if view:
			view.release_touch()
		return
	_no_input = false
	paused = on
	clock.reset()
	_hold()
	if view:
		view.release_touch()


func common() -> bool: return online or company


func _process(_delta: float) -> void:
	if not _running and message.visible and not _rom.is_empty():
		if CoreInput.shared().read_pads()[0] & START_BIT:
			restart()
		return
	if not _running or paused or _left:
		return
	if _warming:
		_warm_up()
		if _waits:          # the game stands still. Else it is played on with the DS picture
			return
	if _curtain_since >= 0 or _card_from >= 0:        # also between two steps: no new one tells that it is ready
		if deluxe: deluxe.look_again()
		_choose_picture()
		var held := _curtain_holds()
		if held != _held_there: _hold()
		if (held or _card_since >= 0) and not common() and not ahead.active: return
	if ahead.active:
		_draw_ahead()
		return
	if CoreOptions.late_input() and clock.is_following_monitor() and not pace.is_pacing():
		_wait_for_late_input()
	var due := clock.advance(Time.get_ticks_usec())
	if due == 0:
		_show_deluxe()
		return
	var from := Time.get_ticks_usec()
	for i in due:
		if not step():
			return
	if view.visible:
		view.show_screens(core, deluxe.feed.lists if deluxe and CoreOptions.graphics() == CoreOptions.Graphics.DELUXE else {})
	_slowest = maxf(_slowest * 0.98, Time.get_ticks_usec() - from)
	_show_deluxe()


## One drawn frame while the game runs on its own clock. Nothing here waits for the game.
func _draw_ahead() -> void:
	var input := CoreInput.shared()
	controls.update(input, view.take_touch(), get_window().has_focus() and not _no_input)
	input.read_pads()   # for the actions of the engine side
	if not ahead.frame():
		if not core.get_info().running:
			_crash(core.get_info().error)
		return
	if deluxe:
		deluxe.feed.set_corrections(ahead.steer, ahead.partner)
		deluxe.feed.fade_camera(get_process_delta_time() * 1000.0)
	if ahead.fresh:
		if deluxe and CoreOptions.graphics() == CoreOptions.Graphics.DELUXE:
			var was: Vector2 = deluxe.feed.camera
			var zoom_was: float = deluxe.feed.zoom
			deluxe.step(core)
			if not ahead.partner.is_empty(): deluxe.feed.correct_camera(was, zoom_was, ahead.steps)
			_fed += 1
			if over: over.take(deluxe.feed.lists)
			if rays: rays.step()
			_choose_picture()
		if view.visible:
			view.show_screens(core, deluxe.feed.lists if deluxe and CoreOptions.graphics() == CoreOptions.Graphics.DELUXE else {})
		if core.get_info().left:
			_left = true
			ahead.end()
			_write_save()
			left_game.emit()
			return
	if ahead.steps > 0:
		audio.feed(core, ahead.steps)
		var before := steps_done
		steps_done += ahead.steps
		if steps_done / SAVE_CHECK_STEPS != before / SAVE_CHECK_STEPS:
			_write_save()
			_check_monitor()
	_engine_actions(input)
	_show_deluxe()


## One game step with the input of this moment. False when the game has stopped.
func step() -> bool:
	var input := CoreInput.shared()
	var pads := input.read_pads()
	pads[0] |= CoreDsOptions.pad_bits()
	CoreDsOptions.sent()
	pace.note_input()
	core.step(pads, view.take_touch())
	var info: Dictionary = core.get_info()
	if not info.running:
		_crash(info.error)
		return false
	if info.left:
		_left = true
		_write_save()
		left_game.emit()
		return false
	audio.feed(core)
	steps_done += 1
	if deluxe and CoreOptions.graphics() == CoreOptions.Graphics.DELUXE:
		deluxe.step(core)
		_fed += 1
		if over: over.take(deluxe.feed.lists)
		if rays: rays.step()
		_choose_picture()
	_engine_actions(input)
	if steps_done % SAVE_CHECK_STEPS == 0:
		_write_save()
		_check_monitor()
	return true


func _engine_actions(input: CoreInput) -> void:
	if input.is_front_pressed("graphics"):
		if style_requested.get_connections().is_empty(): CoreOptions.set_graphics(1 - CoreOptions.graphics())
		else: style_requested.emit()
	if input.is_front_pressed("swap_screens"):
		view.other_screen = not view.other_screen
	if input.is_front_pressed("use_item"):
		item_requested.emit()
	if input.is_front_pressed("menu"):
		menu_requested.emit()


# ---------------------------------------------------------------- Classic or Deluxe
## Deluxe is a 3D scene behind this control. Where it has nothing to show yet (title, map, minigames) the exact DS
## picture is shown, so there is always a picture.
## Several consoles on this PC show the pictures of the DS, one pair for each.
var consoles := 1
var over: HudOver                 # gets what the DS keeps at a fixed place of its screen
var only_ds := false              # a page of the DS that no 3D style has: its own picture is shown
func _choose_picture() -> void:
	var wanted := CoreOptions.graphics() == CoreOptions.Graphics.DELUXE and consoles < 2
	if wanted and deluxe == null and DisplayServer.get_name() != "headless":
		deluxe = HdScene.take_early(CoreOptions.deluxe_style())
		if deluxe == null:
			deluxe = HdScene.new()
			deluxe.set_style(CoreOptions.deluxe_style())
		deluxe.visible = true
		add_child(deluxe)
		deluxe.open(_rom)
		deluxe.start()
		_warming = true
		_warm_since = Time.get_ticks_msec()
		_hold()
	if not wanted: _fed = 0
	# After Classic it knows only an old moment (a level left since then, a closing mask): not before it saw the game again
	var ready := wanted and deluxe != null and deluxe.can_show() and not _warming and _fed > 1 and not only_ds
	view.visible = not ready
	_bridge(wanted and deluxe != null and not only_ds and not _warming, ready)
	_wait_at_card(wanted and deluxe != null and not only_ds and deluxe.on_card())
	_draw_curtain(wanted and deluxe != null and not ready and not only_ds and deluxe.comes() and (not _warming or deluxe.on_map()))
	if deluxe:
		_preparing = not ready and not _warming and wanted and deluxe.prepares()
		deluxe.visible = ready or _warming or _preparing      # below the DS picture. Without 3D the engine does not make the shaders of a new place
		get_viewport().disable_3d = not deluxe.visible
		_choose_rays(ready)
		_choose_upscale(ready)
	if core:
		var hybrid := UiStyles.chosen() == UiStyles.HYBRID and consoles < 2 and not only_ds and not wanted and ClassicDraw.available()
		view.hybrid_rom = _rom if hybrid else PackedByteArray()
		var wide := not ready and view.wants_wide()
		var bare: bool = wanted and deluxe != null and deluxe.no_scenery()      # a level that Deluxe has no scenery for: as wide as the picture that is shown
		var parts := hybrid or wide or not ready and CoreOptions.classic_look() > 0 and ClassicDraw.available()
		core.set_output((LISTS if (wanted and deluxe) or hybrid else 0) | (0 if ready else PICTURES) | (CLASSIC if parts else 0), WIDE if wanted and not bare else CoreView.WIDEST if wide else 256 if parts else 0)


## Between two places the 3D picture goes away, and the wide picture of the DS needs a few steps until it is there: only the small one is.
## The window shows black for that long, as the game does itself then.
const BRIDGE := 20                # steps
const BRIDGE_WIDE := 180          # when a wide picture is on its way
var _bridge_from := -1            # step at which the 3D picture went away
func _bridge(on: bool, ready: bool) -> void:
	if ready: _bridge_from = steps_done
	elif not on or not view.wants_wide() or view.logical_size.x > CoreView.DS.x or steps_done < _bridge_from: _bridge_from = -1


func _wait_at_card(here: bool) -> void:
	var was := _card_since >= 0
	if not here:
		if _card_from >= 0: _card_left = steps_done
		_card_from = -1
		_card_since = -1
		_card_over = false
	else:
		if _card_from < 0: _card_from = steps_done
		var busy := not common() and not _card_over and (deluxe.is_coming() or _warming)
		if not was and busy and steps_done - _card_from >= CARD_STEPS:
			_card_since = Time.get_ticks_msec()
		elif was and (not busy or Time.get_ticks_msec() - _card_since > CARD_MS):
			_card_since = -1
			_card_over = true
	if was == (_card_since >= 0): return
	clock.reset()
	_hold()


func _draw_curtain(waits: bool) -> void:
	var was := _curtain_since >= 0
	if not waits:
		_curtain_since = -1
		_curtain_over = false
	elif not was and not _curtain_over and deluxe.is_black():
		_curtain_since = Time.get_ticks_msec()
	elif was and Time.get_ticks_msec() - _curtain_since > (CURTAIN_ONLINE_MS if common() else CURTAIN_MAP_MS if not deluxe.feed.in_level() else CURTAIN_MS):
		_curtain_since = -1
		_curtain_over = true
	if was == (_curtain_since >= 0): return
	clock.reset()
	_hold()


## The DS picture is not for the eyes now: an old one, or one that would jump to the new look in a moment. The window shows black.
const LOADED := 150              # steps: a 3D style shows black after a save state, until the place of that moment is there
var _loaded_from := -1
## The card with the lives is over and the level begins behind a closed mask: the DS picture with its frame stood there for a moment (report of 29 Dec)
const AFTER_CARD := 30
var _card_left := -1             # step at which the card went away
const CARD_NEW := 4              # steps: its first pictures still show the map
func is_covered() -> bool:
	if _loaded_from >= 0 and not (steps_done > _loaded_from and deluxe != null and deluxe.visible and not view.visible) and steps_done - _loaded_from < LOADED: return true
	_loaded_from = -1
	if _card_left >= 0:
		if view.visible and steps_done >= _card_left and steps_done - _card_left < AFTER_CARD: return true
		_card_left = -1
	return _curtain_since >= 0 or _bridge_from >= 0 and not deluxe.visible and steps_done - _bridge_from < (BRIDGE_WIDE if view.wide_comes else BRIDGE) or _card_from >= 0 and steps_done - _card_from < CARD_NEW


## Ray traced light in Deluxe, docs/RTX.md. It looks after areas, styles and characters by itself.
func _choose_rays(ready: bool) -> void:
	var preset := CoreOptions.rays() if ready and HdRtx.possible() else 0
	if preset > 0 and not GfxReady.ask(self, true): preset = 0
	if preset == 0 and rays == null: return
	if rays == null:
		rays = HdRtx.new()
		add_child(rays)
	rays.scene = deluxe
	if rays.preset != preset: rays.preset = preset as HdRtx.Preset


## DLSS in Deluxe. Off, or on a PC that cannot do it, nothing here touches the viewport.
func _choose_upscale(ready: bool) -> void:
	var share := CoreOptions.share_of(CoreOptions.deluxe_share(), get_viewport_rect().size * get_viewport().get_stretch_transform().get_scale()) if ready else 0.25 if _warming or _preparing else 1.0     # nobody sees the preparation
	if upscale and upscale.enabled: upscale.keep_scale(minf(share, 1.0))
	elif get_viewport().scaling_3d_scale != share: get_viewport().scaling_3d_scale = share
	var mode := CoreOptions.upscale() if ready else 0
	if mode == 0 and upscale == null or mode > 0 and (GfxUpscale.is_starting() or GfxUpscale.why_not() != ""):
		return
	if mode > 0 and not GfxReady.ask(self, false): return
	var quality: int = [-1, GfxUpscale.Quality.DLAA, GfxUpscale.Quality.QUALITY, GfxUpscale.Quality.BALANCED, GfxUpscale.Quality.PERFORMANCE][mode]
	if mode > 0 and not _upscale_ready and common():     # nothing that could take the time of a common game
		if _upscale_told != mode: eased.emit(tr("DLSS starts after this online game."))
		_upscale_told = mode
		return
	if mode > 0 and not _upscale_ready:                # the first time NVIDIA's library builds its network, on a thread
		if not GfxUpscale.is_prepared(get_viewport(), quality as GfxUpscale.Quality): return
		_upscale_ready = true
	if upscale == null:
		upscale = GfxUpscale.new()
		get_viewport().size_changed.connect(func() -> void: if upscale: upscale.fit())
	if mode != _upscale_asked:
		_upscale_asked = mode
		upscale.failed = ""        # chosen again: another try
	if upscale.failed != "": return
	upscale.neural = CoreOptions.neural() if CoreOptions.neural() > 0 and GfxUpscale.neural_why_not() == "" else 0
	if mode == 0:
		if upscale.enabled: upscale.stop()
	elif not upscale.enabled or upscale.quality != quality or not upscale.is_for(deluxe.camera_now()):
		upscale.use(get_viewport(), deluxe.camera_now(), quality as GfxUpscale.Quality)
	elif get_viewport().msaa_3d != Viewport.MSAA_DISABLED:
		upscale.keep_msaa(get_viewport().msaa_3d)   # the quality option was changed meanwhile


## The Deluxe picture is on the screen now. While it only gets ready behind the DS picture this is false.
func shows_deluxe() -> bool:
	return deluxe != null and deluxe.visible and not _warming and not _preparing


func _hold() -> void:
	# A game that already runs is never stopped for it, and a small PC needs too long to wait for
	var wait := _warming and steps_done == 0 and not GfxStart.is_small() and Time.get_ticks_msec() - _warm_since < WARM_HOLD_MS
	_waits = wait and not common()
	_held_there = _curtain_holds()
	ahead.hold((paused or wait or _held_there or _card_since >= 0) and not common(), _held_there and not paused and not wait)


var _held_there := false
func _curtain_holds() -> bool: return _curtain_since >= 0 and deluxe != null and deluxe.can_wait()


## The graphics card gets everything ready that Deluxe uses. It began behind the menu. If it is not done the game waits a
## moment, and then goes on with the DS picture until Deluxe is there. Only the very first time ever this can take long.
func _warm_up() -> void:
	if deluxe and deluxe.warm_up():
		var part := int(deluxe.warm_up_progress() * 4.0)
		if Time.get_ticks_msec() - _warm_since > 1500 and part > _warm_told and part < 4:      # once at the start, then at 25, 50 and 75 %
			_warm_told = part
			eased.emit(tr("The graphics are getting ready, you can play on: %d %%") % (part * 25) if part > 0 else tr("The graphics are getting ready, you can play on meanwhile."))
		_hold()
		return
	_warming = false
	_warm_told = -1
	clock.reset()
	_hold()
	_choose_picture()


func _show_deluxe() -> void:
	if deluxe and deluxe.visible and not _warming and not _preparing:
		deluxe.show_moment(ahead.share if ahead.active else clock.alpha, size)
		if deluxe.world != _shown_place:
			_shown_place = deluxe.world
			_fit.rest()
			if upscale: upscale.reset()
		var made_easier := "" if paused else _fit.watch(get_viewport())
		if made_easier != "": eased.emit(tr(made_easier))
		if rays: rays.show_moment(ahead.share if ahead.active else clock.alpha)


## The native guest has already selected its image. Rebind only the
## presentation, keeping the live session, clock and controllers intact.
func online_picture_source(rom: PackedByteArray) -> void:
	if not online or not core or rom.is_empty(): return
	_close_deluxe()
	view.forget_hybrid_rom()
	_rom = rom
	_choose_picture()


func _close_deluxe() -> void:
	# The window's picture settings go back to what they were, for the menu and for the next game.
	_fed = 0
	_wait_at_card(false)
	_draw_curtain(false)
	if rays: rays.preset = HdRtx.Preset.OFF
	if upscale: upscale.stop()
	if is_inside_tree(): get_viewport().scaling_3d_scale = 1.0
	_fit.stop()
	if deluxe:
		deluxe.queue_free()
		deluxe = null
	_warming = false


func _wait_for_late_input() -> void:
	var frame := 1000000.0 / CoreOptions.monitor_rate()
	var wait := int(frame - _slowest - RESERVE_USEC)
	if wait > 500:
		OS.delay_usec(wait)
		DisplayServer.process_events()   # what was pressed during the wait
		CoreDevice.fresh += 1


func _input(event: InputEvent) -> void:
	if _running and not paused:
		CoreInput.shared().note_event(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and view:
		view.release_touch()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop()


func _apply_options() -> void:
	CoreOptions.apply_frame_options(pace)
	_followed = -1.0
	_check_monitor()
	_apply_view_options()


## Follows the monitor only when it really sets the pace, whoever changed V-Sync or the frame limit last.
func _check_monitor() -> void:
	var rate := 0.0
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		rate = CoreOptions.monitor_rate()
		if Engine.max_fps > 0 and Engine.max_fps < rate - 1.0:
			rate = 0.0
	if rate != _followed:
		_followed = rate
		clock.follow_monitor(rate)
		ahead.clock.follow_monitor(rate)


func _apply_view_options() -> void:
	view.layout = CoreOptions.layout() as CoreOptions.Layout
	view.sharp = CoreOptions.sharp()
	if core:
		_choose_picture()
		if deluxe:
			deluxe.set_quality(CoreOptions.deluxe_quality())
			deluxe.set_style(CoreOptions.deluxe_style())
	view.queue_redraw()
	audio.set_level(CoreOptions.volume())


func _on_option(key: String) -> void:
	if key in ["dots", "deluxe_style"]: RenderingServer.global_shader_parameter_set(&"hd_dots", 1.0 if CoreOptions.dots() else 0.0)
	if key == "run_ahead" and ahead.active:
		ahead.set_show(CoreOptions.run_ahead())
	if key == "music" or key == "effects":
		CoreAudio.set_levels(core)
		ahead.resend()
	_apply_options()


func _on_devices() -> void:
	view.release_touch()


func _load_save() -> bool:
	_saved_hash = 0
	var shared := save_file.get_base_dir().get_file() == "stories"
	if not story_resume_path.is_empty() and (not shared or story_resume_path != save_file): return false
	if not SaveVault.exists(save_file): return story_resume_path.is_empty()
	var data := SaveVault.read_chip(save_file, shared)
	if data.is_empty(): return false
	# A shared adventure already keeps the previous distinct checkpoint.
	# Opening it again must not replace that backup with a copy of the primary.
	if not shared or not SaveVault.valid_chip(SaveVault._chip_bytes(save_file + ".bak"), true):
		if not SaveVault._write(save_file + ".bak", data): return false
	core.set_save(data)
	if shared: _story_origin = data
	_saved_hash = hash(data)
	return true


func _write_save() -> void:
	if core and visit_save.is_valid() and core.has_method("get_adventure"):
		var confirmed: PackedByteArray = core.get_adventure()
		if not confirmed.is_empty() and confirmed != _last_visit and visit_save.call(confirmed) != false:
			_last_visit = confirmed
	if core == null or (online and not online_save.is_valid()):
		return
	var data: PackedByteArray = core.get_save()
	if data.is_empty() or hash(data) == _saved_hash:
		return
	if online:
		if online_save.call(data) != false:
			_saved_hash = hash(data)
		return
	if not story_resume_path.is_empty():
		# A replaced game redirects save_file during teardown. Do not write
		# a story to the replacement or promote a blank temporary chip.
		if save_file != story_resume_path: return
		var current := SaveVault.read_chip(save_file, true)
		var forked := current != _story_origin and current != data
		var destination := StoryProgress.unused_story(save_file) if forked else save_file
		if SaveVault.store_chip(destination, data, true):
			if forked:
				story_resume_path = destination
				save_file = destination
				eased.emit(tr("Another copy changed. Your adventure is saved separately in Co-op stories."))
			_story_origin = data
			_saved_hash = hash(data)
			_story_write_failed = false
		elif not _story_write_failed:
			_story_write_failed = true
			eased.emit(tr("Could not save the shared adventure. Check free space."))
		return
	if SaveVault.valid_chip(data) and SaveVault._write(save_file, data, ".tmp"):
		_saved_hash = hash(data)


func _fail(reason: String) -> bool:
	core = null
	message.text = reason
	message.show()
	stopped.emit(reason)
	return false
