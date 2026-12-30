class_name RunnerSource
extends GameSource
## The real game: the runner scene of scripts/core (scenes/core/core_player.tscn). The runner keeps the clock, the sound,
## the devices and the save file. This class gives it the stylus and takes its two pictures. The runner's own view stays
## hidden, because the UI shows the pictures itself.


## Sits between the runner and the core, so the stylus of the UI reaches the game, and the buttons that move through the
## world list do not. The runner has two ways to play (docs/LATENCY.md): it makes every step itself (step), or the game runs
## on its own clock and gets the newest input (send_input, set_controls). Both pass through here.
class Gate extends RefCounted:
	const SHORTEST := 40000      # microseconds a touch lasts at least, so a step of the game always sees it
	const PICTURES := 1          # bit of set_output: the two DS pictures

	var core: RefCounted
	var pens: Array[Vector2i] = [GameSource.NO_TOUCH, GameSource.NO_TOUCH, GameSource.NO_TOUCH, GameSource.NO_TOUCH]
	var used := [true, true, true, true]     # false: this touch was not part of a step yet
	var blow := PackedInt32Array([0, 0, 0, 0])  # how strong each player blows, 0 to 7
	var blocked := false: set = _block
	var pictures := false: set = _want
	var _touch_at := [0, 0, 0, 0]
	var _sent := PackedInt32Array()
	var _controls := [PackedInt32Array(), true]
	var _output := [PICTURES, 0]

	func hold(list: Array[Vector2i]) -> void:
		for i in 4:
			if list[i] != GameSource.NO_TOUCH:
				if pens[i] == GameSource.NO_TOUCH:
					_touch_at[i] = Time.get_ticks_usec()
					used[i] = false
				pens[i] = list[i]
			elif used[i] and Time.get_ticks_usec() - _touch_at[i] >= SHORTEST:
				pens[i] = GameSource.NO_TOUCH

	## Everything besides the buttons: the touch of players 2 to 4, and the microphone in bits 12 to 14 of the buttons
	func _more(pads: PackedInt32Array) -> void:
		if blocked:
			for i in pads.size():
				pads[i] &= 0x1ff0000          # the DS options of CoreDsOptions are no buttons
		for i in 4:
			pads[i] |= 0 if blocked else blow[i] << 12
		var rest := PackedInt32Array([pens[1].x, pens[1].y, pens[2].x, pens[2].y, pens[3].x, pens[3].y])
		if rest != _sent:
			_sent = rest
			core.set_pens(rest)
		used.fill(true)

	func step(pads: PackedInt32Array, _touch: Vector2i) -> void:
		_more(pads)
		core.step(pads, pens[0])

	func send_input(pads: PackedInt32Array, _touch: Vector2i) -> void:
		_more(pads)
		core.send_input(pads, pens[0])

	func apply_campaign_patch(base: PackedByteArray, patch: PackedByteArray) -> PackedByteArray:
		return core.apply_campaign_patch(base, patch)

	func set_controls(list: PackedInt32Array, on: bool) -> void:
		_controls = [list, on]
		core.set_controls(list, on and not blocked)

	func _block(on: bool) -> void:
		if on != blocked:
			blocked = on
			if core and not _controls[0].is_empty():
				core.set_controls(_controls[0], _controls[1] and not on)

	func set_output(what: int, width: int) -> void:
		_output = [what, width]
		core.set_output(what | (PICTURES if pictures else 0), width)

	func _want(on: bool) -> void:
		if on != pictures:
			pictures = on
			if core:
				set_output(_output[0], _output[1])

	# Everything else goes straight through. tests/ui_tests.gd checks that no call of the core is missing here.
	func open_core(program: String, log_file: String) -> bool: return core.open_core(program, log_file)
	func load_rom(rom: PackedByteArray) -> bool: return core.load_rom(rom)
	func start_file(file: int, character: int, new_game: bool) -> bool: return core.start_file(file, character, new_game)
	func start_minigames(players: int, luck: int) -> bool: return core.start_minigames(players, luck)
	func start_versus(luck: int) -> bool: return core.start_versus(luck)
	func set_pens(list: PackedInt32Array) -> void: core.set_pens(list)
	func stop() -> void: core.stop()
	func open_sound() -> bool: return core.open_sound()
	func close_sound() -> void: core.close_sound()
	func set_sound_volume(thousandths: int) -> void: core.set_sound_volume(thousandths)
	func sound_info() -> Dictionary: return core.sound_info()
	func run(how: int, show: int) -> bool: return core.run(how, show)
	func control_stats() -> PackedInt32Array: return core.control_stats()
	func moment(offset: int) -> PackedFloat64Array: return core.moment(offset)
	func get_lists() -> Dictionary: return core.get_lists()
	func classic_since(turn: int) -> Dictionary: return core.classic_since(turn)
	func query(what: int, values: PackedInt32Array) -> Dictionary: return core.query(what, values)
	func get_info() -> Dictionary: return core.get_info()
	func get_state() -> Dictionary: return core.get_state()
	func get_screen(index: int) -> PackedByteArray: return core.get_screen(index)
	func get_save() -> PackedByteArray: return core.get_save()
	func get_adventure() -> PackedByteArray:
		return core.get_adventure() if core.has_method("get_adventure") else PackedByteArray()
	func set_save(data: PackedByteArray) -> bool: return core.set_save(data)
	func save_summary(data: PackedByteArray, file: int) -> Dictionary: return core.save_summary(data, file)
	func save_import(data: PackedByteArray) -> PackedByteArray: return core.save_import(data)
	func take_audio(frames: int) -> PackedVector2Array: return core.take_audio(frames)
	func net_command(line: String) -> int: return core.net_command(line)
	func partner(frame_usec: int) -> PackedFloat64Array: return core.partner(frame_usec)
	func partner_lists(at: int) -> Dictionary: return core.partner_lists(at)
	func partner_results() -> PackedInt32Array: return core.partner_results()
	func net_status() -> String: return core.net_status()
	func achieve(what: int, number: int, status: int, data: PackedByteArray) -> int: return core.achieve(what, number, status, data)
	func achieve_message() -> String: return core.achieve_message()
	func state_save() -> PackedByteArray: return core.state_save()
	func state_load(data: PackedByteArray) -> int: return core.state_load(data)
	func set_muted(on: bool) -> void: core.set_muted(on)
	func set_sound_levels(music: int, effects: int) -> void: core.set_sound_levels(music, effects)
	func set_suit_sounds(on: bool) -> void: core.set_suit_sounds(on)
	func set_toad_voices(on: bool) -> void: core.set_toad_voices(on)
	func set_cheats(bits: int) -> void: core.set_cheats(bits)


const SCENE := "res://scenes/core/core_player.tscn"
const ITEM_PIXELS := 3       # LINK_ASK_ITEM_PIXELS of core/ext/link.h
const BLANK_STEPS := 45      # a lower screen that stays black this long is not shown

var player: CorePlayer
var story: StoryProgress
var _visit_base := PackedByteArray()
var _visit_expansion := false
var _visit_mode := ""
var _visit_notice := false
var gate := Gate.new()
var _state := {}
var _tex: Array[ImageTexture] = [null, null]
var _hybrid_card: ImageTexture
var _hybrid_card_live := false
var _players := 1            # consoles on this PC
var _versus := false         # they play Mario vs. Luigi
var _page := false           # and its first page was shown
var _more: Array[ImageTexture] = [null, null, null, null, null, null]      # the screens of players 2 to 4
var _seen := -1              # step of the pictures and the state above
var _main_on_top := true
var _dots := PackedByteArray()      # of the lower picture
var _black := PackedByteArray()
var _blank_since := -1       # step at which the picture without the action turned black
var roll_art: Array[PackedByteArray] = []


static func _roll_file(rom: PackedByteArray, index: int, limit: int) -> PackedByteArray:
	if rom.size() < 80 or rom.decode_u32(76) < (index + 1) * 8: return PackedByteArray()
	var entry := rom.decode_u32(72) + index * 8
	if entry + 8 > rom.size(): return PackedByteArray()
	var begin := rom.decode_u32(entry)
	var end := rom.decode_u32(entry + 4)
	if begin >= end or end > rom.size() or end - begin > limit: return PackedByteArray()
	return rom.slice(begin, end)


func _read_roll(rom: PackedByteArray) -> void:
	expansion_roll = _roll_file(rom, 2848, 65536)
	# Keep only the six local presentation files referenced by load records.
	# Delay image decoding until the player actually reaches the ending.
	roll_art.resize(6)
	var pos := 0
	while pos + 4 <= expansion_roll.size():
		var length := int(expansion_roll[pos])
		var op := int(expansion_roll[pos + 1])
		if length < 4 or pos + length > expansion_roll.size() or op == 34: break
		if op == 32 and length >= 8:
			var slot := int(expansion_roll[pos + 4])
			var index := expansion_roll.decode_u16(pos + 2)
			if slot < 6 and index == 2849 + slot:
				roll_art[slot] = _roll_file(rom, index, 33000)
		pos += length


func start(mode: String, rom_path: String, host: Node) -> String:
	var rom: PackedByteArray
	if mode == NativeCampaign.MODE:
		if online and online.link:
			var why := CampaignPack.mismatch(online.settings, online.link.images.get("newer", ""))
			if why != "": return why
			rom = online.link.images.get("rom", PackedByteArray())
		else:
			rom = CampaignPack.mounted(SaveVault._read(rom_path), CampaignPack.active_id())
		if rom.is_empty(): return "Newer DS could not be opened. Add your patched game again."
	else:
		rom = FileAccess.get_file_as_bytes(rom_path)
	if online and online.id() == "visit": _visit_base = rom
	hammer_reserve = MenuDsParts.newer_hammer(rom) if mode == NativeCampaign.MODE else null
	expansion_roll = PackedByteArray()
	roll_art = []
	if mode == NativeCampaign.MODE: _read_roll(rom)
	DirAccess.make_dir_recursive_absolute(SaveVault.path(mode).get_base_dir())
	CorePlayer.save_file = story_path if story_path != "" else SaveVault.path(mode)
	player = (load(SCENE) as PackedScene).instantiate()
	player.autostart = false
	# An open game's host keeps the normal save writer. Each participating
	# machine also receives a separate confirmed story through this callback.
	if not online or online.id() == "visit": player.visit_save = _receive_visit
	player.story_resume_path = story_path if online == null else ""
	player.deluxe_mode = mode == "deluxe" and UiSettings.num("powers") == 1
	player.visible = false
	host.add_child(player)
	player.crashed.connect(_crashed)
	player.style_requested.connect(func() -> void: if on_style.is_valid(): on_style.call())
	player.eased.connect(func(what: String) -> void: if on_note.is_valid(): on_note.call(what))
	if online and online.link and online.link.core:         # the room already runs in a core: the game goes on in that one
		var apart: bool = online.settings.get("mode", "") != "coop"        # co-op: everybody at this PC is in the same picture
		if player.has_method("start_online") and player.call("start_online", online.link.core, rom, online.own_seats(), apart):
			_players = online.own_seats() if apart else 1
			if online.settings.get("mode", "") == "coop" and online.id() != "visit":
				story = StoryProgress.new(mode, str(online.settings.get("story", "")), online_file)
				story.problem = _story_problem
				player.online_save = story.receive
			return _connect_gate()
		player.queue_free()
		player = null
		return UiText.t("opt.missing")
	if cheevos and UiSettings.cheats() == 0: player.before_run = cheevos.begin
	if player.start(rom):
		return _connect_gate()
	var why := player.message.text
	player.queue_free()
	player = null
	return why


## The runner would start again by itself on Start: here the menu asks first.
func _crashed(_message: String) -> void:
	var why := player.message.text.get_slice("\n\n", 0)
	player.message.hide()
	if on_crash.is_valid():
		on_crash.call(why)


func _connect_gate() -> String:
	gate.core = player.core
	player.core = gate
	player.controls.begin(gate)
	player.ahead.begin(gate, CoreOptions.run_ahead())
	player.left_game.connect(func(): _state = _state.merged({"left": 1}, true))
	set_cheats(UiSettings.cheats())
	dress()
	return ""


## The clothes of Mario and Luigi in the player's own colours, at once.
func dress() -> void:
	if gate.core and gate.core.has_method(&"net_command"): gate.core.net_command(OwnColours.line())


## Count at once, also in a running level. A game with a friend never has any, and with one of them on nothing is earned any more.
func set_cheats(bits: int) -> void:
	if player == null: return
	if online: bits = 0
	if bits != 0 and cheevos: cheevos.leave_game()
	gate.set_cheats(bits)
	player.ahead.resend()


func open_file(file: int, who: int) -> bool:
	if player: player.opening = true
	var ok := player != null and player.start_file(file, who)
	_players = 2 if ok and who == CorePlayer.OWN_CAMERAS else 1
	return ok


func open_minigames(players: int) -> bool:
	_players = players if player != null and player.start_minigames(players) else 1
	return _players == players


func open_versus() -> bool:
	_versus = player != null and player.start_minigames(2, true)
	_players = 2 if _versus else 1
	return _versus


func is_versus() -> bool:
	return _versus


func save_state() -> PackedByteArray: return player.save_state() if player else super()
func load_state(data: PackedByteArray) -> int: return player.load_state(data) if player else super(data)


func consoles() -> int:
	return _players


func console_screens(who: int) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	out.assign([_more[who * 2 - 2], _more[who * 2 - 1]] if who > 0 else [_tex[0], _tex[1]])
	return out


func need_pictures(on: bool) -> void:
	gate.pictures = on


func stop(keep_save := true) -> void:
	if player == null:
		return
	if not keep_save:
		CorePlayer.save_file = "user://core/replaced_save.bin"   # the runner writes once more when it stops
	if cheevos: cheevos.end()
	player.stop()
	player.queue_free()
	player = null


func set_paused(on: bool) -> void:
	if player and (player.paused != on or player.common()):      # a common game is never paused, but its buttons are let go and must come back
		player.paused = on


func line() -> Object: return gate if player and gate.core else null
func _story_problem(message: String) -> void:
	if on_note.is_valid(): on_note.call(message)


func _receive_visit(chip: PackedByteArray) -> bool:
	# The native scheduler only exports finalized events for participating
	# seats. Its campaign travels with the snapshot, independent of menu state.
	if chip.size() != SaveVault.SIZE or chip.decode_u32(StoryProgress.BASE) != StoryProgress.NETWORK: return true
	var tag := chip[StoryProgress.BASE + 5]
	if tag < 1 or tag > 3: return true
	var campaign: String = ["vanilla", "deluxe", NativeCampaign.MODE][tag - 1]
	if online and campaign == NativeCampaign.MODE and (not online.link or not online.link.images.has("newer")): return false
	if not story or _visit_mode != campaign:
		var suggested := UiSettings.num("newer_file" if campaign == NativeCampaign.MODE else "file")
		# Hosts already get ordinary rewards in their active file.
		var target := StoryProgress.OFF
		if online:
			target = StoryProgress.preference(campaign, suggested) if online_file == -2 else online_file
		_visit_notice = false
		story = StoryProgress.new(campaign, StoryProgress.run_id(), target)
		story.problem = _story_problem
		_visit_mode = campaign
	var saved := story.receive(chip)
	if saved and not _visit_notice and chip[StoryProgress.BASE + 4] == 1 and on_note.is_valid():
		_visit_notice = true
		on_note.call(UiText.t("quick.credit.saved"))
	return saved


func in_company(yes: bool) -> void:
	if not player: return
	player.company = yes
	if _visit_base.is_empty() or not visit.has("newer") or not online or not online.link: return
	var expansion := bool(visit.newer)
	if expansion == _visit_expansion: return
	var rom: PackedByteArray = online.link.images.get("rom", PackedByteArray()) if expansion else _visit_base
	if rom.is_empty(): return
	_visit_expansion = expansion
	hammer_reserve = MenuDsParts.newer_hammer(rom) if expansion else null
	expansion_roll = PackedByteArray()
	roll_art.clear()
	if expansion: _read_roll(rom)
	player.online_picture_source(rom)


## Before the runner's steps of this drawn frame: the stylus.
func advance(_delta: float, pens: Array[Vector2i], input: bool) -> void:
	gate.blocked = not input
	gate.hold(pens)


func blow(who: int, strength: int) -> void:
	gate.blow.fill(0)
	gate.blow[who] = strength


## After the steps: pictures and state, only when there are new ones.
func collect() -> void:
	if player == null or not player.is_running() or player.steps_done == _seen:
		return
	_seen = player.steps_done
	var core := player.core
	_state = core.get_state()
	player.view.duel = _state.has("battle")
	if _versus:                     # Back on the first page leads to the title of the DS: that is our menu
		_page = _page or int(_state.get("kind", 0)) == 6
		if _page and int(_state.get("kind", 0)) == 4:
			_state = _state.merged({"left": 1}, true)
	if not MenuDsParts.knows_extras():          # Deluxe mode: the pictures of the new items, when the first one is kept
		for p: Dictionary in _state.get("players", []):
			if int(p.get("box_kind", 0)) > 0: MenuDsParts.learn(core.query(ITEM_PIXELS, PackedInt32Array()).get("data", PackedByteArray()))
	_main_on_top = core.get_info().top_is_main
	if _black.is_empty():
		_black.resize(256 * 192 * 4)
		for i in range(3, _black.size(), 4):
			_black[i] = 255
	_hybrid_card_live = false
	for i in 2:
		var b: PackedByteArray = core.get_screen(i)
		if b.is_empty():
			continue
		if i == (1 if _main_on_top else 0):
			_dots = b
			_blank_since = -1 if b != _black else (_seen if _blank_since < 0 else _blank_since)
		var img := Image.create_from_data(256, 192, false, Image.FORMAT_RGBA8, b)
		if UiStyles.now() == UiStyles.HYBRID and int(_state.get("kind",0)) == CARD and i == (0 if _main_on_top else 1):
			var slot := clampi(first_player(),0,3)
			var who := clampi(int(_state.get("character",0)),0,1) ^ (slot & 1)
			var toad := PlayerLook.of(slot)
			for q: Dictionary in _state.get("players",[]):
				if int(q.get("slot",-1)) == slot: who = clampi(int(q.get("character",who)),0,1); toad = clampi(int(q.get("look",toad)),0,2)
			var face := HudView.hybrid_face(who,toad)
			var card := hybrid_card_image(img,face.get_image() if face else null)
			if card:
				if _hybrid_card: _hybrid_card.update(card)
				else: _hybrid_card = ImageTexture.create_from_image(card)
				_hybrid_card_live = true
		if _tex[i] == null:
			_tex[i] = ImageTexture.create_from_image(img)
		else:
			_tex[i].update(img)
	for i in (_players - 1) * 2:
		var b: PackedByteArray = core.get_screen(i + 2)
		if not b.is_empty():
			var img := Image.create_from_data(256, 192, false, Image.FORMAT_RGBA8, b)
			if _more[i] == null: _more[i] = ImageTexture.create_from_image(img)
			else: _more[i].update(img)


func main_on_top() -> bool:
	return _main_on_top


func turn() -> int: return _seen if player and not player.paused and online == null and not player.company else -1


func main_picture() -> Texture2D:
	if UiStyles.now() == UiStyles.HYBRID and _hybrid_card_live: return _hybrid_card
	var clean := player.view.clean_texture() if player else null
	return clean if clean else _tex[0 if _main_on_top else 1]


func main_size() -> Vector2:
	if UiStyles.now() == UiStyles.HYBRID and _hybrid_card_live: return CoreView.DS
	return player.view.logical_size if player else CoreView.DS


func ds_left() -> float:
	return player.view.ds_left() if player else 0.0


func fit(room: Vector2, now: Vector2) -> void:
	if player: player.view.host(room, now)


func sub_picture() -> Texture2D:
	return _tex[1 if _main_on_top else 0]


func sub_dots() -> PackedByteArray: return _dots


func whole_dots(on: bool) -> void:
	if player: player.view.whole_dots = on


func state() -> Dictionary:
	# In the wide picture the counters stand at its borders, so the HUD has them
	if player and player.view.counters_gone:
		if _state.get("hud_in_picture", true): _state = _state.merged({"hud_in_picture": false}, true)
	elif _state.has("hud_in_picture"): _state.erase("hud_in_picture")
	return told(_state, _blank_since >= 0 and _seen - _blank_since >= BLANK_STEPS)


## What the bottom screen is for, when the core does not say it. Scenes it has no name for ("other": the list of the
## minigames and more) may need a touch, so both pictures are shown. A bottom screen that stays black is never shown.
const CARD := 13             # "World 1-1": the lower screen is black from its first picture on
## On the actual kind-13 course card the small life face is at (106,116).
## Only the face is replaced. The original title, ×, lives, fade and black
## margins stay the native DS picture; an unknown card or absent image stays DS.
static func hybrid_card_image(img: Image, face: Image) -> Image:
	if face == null or face.is_empty() or img.get_size() != Vector2i(256,192): return null
	var roi := Rect2i(94,104,23,24)
	var face_bright := 0.0
	var used := 0
	for y in range(roi.position.y,roi.end.y):
		for x in range(roi.position.x,roi.end.x):
			var c := img.get_pixel(x,y)
			var v := maxf(c.r,maxf(c.g,c.b))
			face_bright = maxf(face_bright,v)
			if v > 0.0: used += 1
			if (x == roi.position.x or x == roi.end.x-1 or y == roi.position.y or y == roi.end.y-1) and v > 0.0: return null
	var glyph := 0.0
	for y in range(106,126):
		for x in range(119,135):
			var c := img.get_pixel(x,y)
			glyph = maxf(glyph,minf(c.r,minf(c.g,c.b)))
	if used < 12 or face_bright <= 0.0 or glyph <= 0.0: return null
	var out: Image = img.duplicate()
	out.fill_rect(roi,Color.BLACK)
	out.resize(512,384,Image.INTERPOLATE_NEAREST)
	var p: Image = face.duplicate()
	p.convert(Image.FORMAT_RGBA8)
	var size := Vector2i(40,40)
	var aspect := float(p.get_width())/p.get_height()
	if aspect > 1.0: size.y = maxi(1,roundi(size.x/aspect))
	else: size.x = maxi(1,roundi(size.y*aspect))
	p.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
	if glyph < 1.0:
		for y in p.get_height():
			for x in p.get_width():
				var c := p.get_pixel(x,y)
				p.set_pixel(x,y,Color(c.r*glyph,c.g*glyph,c.b*glyph,c.a))
	out.blend_rect(p,Rect2i(Vector2i.ZERO,size),Vector2i(212,232)-size/2)
	return out


const MINIGAMES := 385       # they are played below and shown above: both stay, also while one is black between two rounds
static func told(d: Dictionary, black: bool) -> Dictionary:
	var sub: String = d.get("sub", "")
	var want := sub
	if int(d.get("kind", 0)) == CARD: want = "none"
	elif int(d.get("kind", 0)) == MINIGAMES: want = "touch"
	elif black and (sub == "" or d.get("scene") == "other"):
		want = "none"
	elif d.get("scene") == "other" and sub in ["", "none"]:
		want = "touch"
	return d if want == sub else d.merged({"sub": want}, true)


func show_over(over: HudOver, only_ds: bool) -> void:
	if player == null: return
	player.over = over
	player.only_ds = only_ds


func is_covered() -> bool: return player != null and player.is_covered()


func place_name() -> String: return player.deluxe._area if player and player.deluxe and player.deluxe._area != "" else "?"


## In one of the 3D styles, also while it shows a DS picture
func in_3d() -> bool: return player != null and player.deluxe != null and CoreOptions.graphics() == CoreOptions.Graphics.DELUXE


func draws_itself() -> bool:
	return player != null and player.shows_deluxe()
