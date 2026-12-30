class_name MenuOnline
extends RefCounted
## The online pages of the main menu: Play a Friend, the room code, the two texts of friends without a service, and the room. They only know
## NetProvider (scripts/net/net_provider.gd), so every service looks and works the same.

const Config := preload("res://scripts/net/net_config.gd")

enum Page { HOME, CODE, ROOM, TEXT, SETUP }
enum Step { GET, WAIT, SEND, SENT }     # the friend's way on the page TEXT
const LOOK := 0.4             # seconds between two looks into the clipboard
const GAMES := ["versus", "coop", "minigames"]
const KEYS := ["1234567890", "abcdefghij", "klmnopqrst", "uvwxyz-<+="]       # < delete, + paste, = join
const LONGEST := 16
const BUTTONS := [["online.create", Color8(70, 180, 40), "im_star_02"], ["online.join", Color8(40, 120, 220), "key"], ["online.game", Color8(220, 120, 40), "vs"], ["online.service", Color8(110, 90, 210), "globe"]]
const BAND := MenuDraw.BAND_T

const Direct := preload("res://scripts/net/providers/provider_direct.gd")

var m: Variant                # the MainMenu this belongs to
var net: NetPlay
var list: Array[NetProvider] = []
var p: NetProvider
var page := Page.HOME
var game := 1                 # co-op first
var file := 0                 # co-op: the file of the host that is played, 0 to 2
var own_camera := false
var _prior: Array = []         # cancel restores the complete host choice, including a rehosted story
var shared_source := ""        # host can start from a saved independent adventure
var credit_file := -2          # -2 before room settings, -1 disables personal changes
var _room_story := ""
var _room_campaign := ""
var _credit_mode := ""
var _credit_text := ""
var deluxe := false           # co-op: the Deluxe mode with its own files
var newer := false            # optional native campaign on this machine
var typed := ""
var cell := Vector2i(0, 1)
var problem := ""             # what went wrong last, in the provider's words
var _since := 0.0             # when the room was opened or the join began
var _check := ""              # sentence of Test My Connection, "" = not asked
var _said := ""               # what the page shows now, to draw it again when that changes
var clip := 0                 # may the game look for the friend's text in the clipboard? 0 = not asked yet, 1 = yes, -1 = no
var board: Array[String] = []  # tests: a made-up clipboard with one text, so that the real one is left alone
var _copied := ""             # the own text that is on its way to the friend
var _taken := ""              # the last text that was found in the clipboard
var _look_at := 0.0
var _late := false            # the ways out were shown
var _names := {}              # who was here, to say who left


func _init(menu: Variant) -> void:
	m = menu


func open() -> void:
	if list.is_empty():
		if m.app.make_providers.is_valid():
			list.assign(m.app.make_providers.call())
		else:
			net = NetPlay.new(null, RomCheck.keep_path)       # starts the game program by itself with the first room
			var app: UiApp = m.app
			var start: Callable = net.link.maker
			net.link.maker = func() -> RefCounted:
				app.end_title()          # the title behind the menu runs in the same game program: it would end the room's when it closes
				return start.call()
			list.assign(net.providers().filter(func(q: NetProvider) -> bool: return q.id() != "local" and (q.id() != "yougame" or Config.yougame_id() != "")))   # switched off: not shown
	page = Page.HOME
	problem = ""
	credit_file = -2
	_credit_mode = ""
	shared_source = ""
	_room_story = ""
	_room_campaign = ""
	_files.clear()
	if game == 1:
		newer = m.game == 2 and CampaignPack.staged()
		deluxe = m.game == 1
		file = clampi(m.file, 0, 2)
	if p == null:
		_use(maxi(0, list.find_custom(func(q: NetProvider) -> bool: return q.why_not() == "")))


## Ctrl+V on any page of the menus: an invitation from a friend is used at once. False when there is none.
func quick() -> bool:
	if m.state == m.S.ONLINE and page != Page.HOME: return false
	return quick_text(_clipboard())


func quick_text(text: String) -> bool:
	var word: String = Direct.find_text(text)
	if word == "": return false
	if m.state != m.S.ONLINE: open()
	if p == null or not by_text():
		var i := list.find_custom(func(q: NetProvider) -> bool: return q.has_method("take_answer") and q.code_length() == 0)
		if i < 0: return false
		_use(i)
	var why := p.why_not() if p.why_not() != "" else _missing()
	if why != "" or working():
		problem = why
		m._go(m.S.ONLINE)
		return true
	_join_with(word)
	return true


## A code that did not come from the keyboard: joins at once.
func with_code(code: String) -> void:
	if list.is_empty(): open()
	var i := list.find_custom(func(q: NetProvider) -> bool: return q.id() == "code")
	if i < 0 or list[i].why_not() != "": return
	_use(i)
	page = Page.CODE
	typed = code.to_lower()
	cell = Vector2i(0, 1)
	m._go(m.S.ONLINE)
	_join()


func _join_with(word: String) -> void:
	page = Page.TEXT
	_copied = ""
	_taken = word
	clip = 1                     # he pasted it himself. The answer is copied without another question
	m._go(m.S.ONLINE)
	use_text(word)


## A service without codes works with invitations as text: copy and paste.
func by_text() -> bool:
	return p.has_method("take_answer") and p.code_length() == 0


func _use(i: int) -> void:
	if p:
		p.changed.disconnect(_changed)
		p.failed.disconnect(_failed)
		p.started.disconnect(_started)
		p.leave()
	p = list[i]
	p.changed.connect(_changed)
	p.failed.connect(_failed)
	p.started.connect(_started)


func poll() -> void:
	if m.state == m.S.ONLINE and page == Page.HOME and p:
		if _check != "":
			var t: Dictionary = p.connection_test()
			_check = t.text if t.get("done", false) else UiText.t("online.testing")
		if _check != _said:
			_said = _check
			m._build()
	if m.state == m.S.ONLINE and p and by_text() and page in [Page.TEXT, Page.ROOM]:
		_texts()
	elif m.state == m.S.ONLINE and p and page == Page.ROOM and p.has_method("waits_for") and p.waits_for() != _said:
		_said = p.waits_for()
		m._build()
	if p and p.state != NetProvider.State.OFF:
		p.poll()


func close() -> void:
	if p and p.state != NetProvider.State.OFF:
		p.leave()
	CoreInput.shared().party = 1
	if net:                       # also ends the game program that ran for the room
		net.close()


## Games the core can play online now. The others would be shown and say so.
func _missing() -> String:
	return ""


func _campaign() -> String:
	return NativeCampaign.MODE if newer else "deluxe" if deluxe else "vanilla"


func _compatibility() -> String:
	if not p or not p.settings.has("newer"): return ""
	var id: String = p.link.images.get("newer", "") if p.link and p.link.core else CampaignPack.active_id()
	return CampaignPack.mismatch(p.settings, id)


## Host chooses a starting file. Both players receive a separate copy of the story.
func _settings() -> Dictionary:
	var s := {"mode": GAMES[game]}
	if game == 2:
		s.luck = randi() & 0x3fffffff
	if game == 1:
		if own_camera:
			s.own_camera = true
		if shared_source.is_empty():
			var chip := SaveVault.load_save(_campaign())
			if chip.is_empty() and SaveVault.exists(SaveVault.path(_campaign())):
				return {"save_error": true}
			s.file = SaveVault.encode_story(chip, file)
		else:
			s.file = SaveVault.encode_story(StoryProgress.continuation(_campaign(), shared_source), 0)
		s.story = StoryProgress.run_id()
		_assign_figures(s)
		if newer:
			s.newer = CampaignPack.active_id()
		elif deluxe:
			s.files = "deluxe"
			if UiSettings.num("powers") == 1: s.deluxe = true      # the new power-ups, for everybody in the room
	return s


func _assign_figures(s: Dictionary) -> void:
	s.erase("who")
	if p == null: return
	var who := who_by_place(true)
	var flat: Array = []
	for l: Array in who: flat.append_array(l)
	if flat != range(flat.size()):      # somebody chose: the room says who everybody is, for each of its four places
		s.who = [[], [], [], []]
		for i in who.size(): s.who[_place(i)] = who[i]


# --- What the provider says ---------------------------------------------------------------------

func _changed() -> void:
	if page != Page.ROOM and p.state == NetProvider.State.IN_ROOM:
		page = Page.ROOM
		_since = m.now
		_names = _here()
		p.set_pick(PlayerLook.wish())      # who he likes to be: the others see it, and the host decides with it
		UiSound.play("open")
		m._go(m.S.ONLINE)
		return
	if page == Page.ROOM:
		var here := _here()
		for id in here:
			if not _names.has(id):
				UiSound.play("world")
				m._say(UiText.t("online.came") % here[id])
		for id in _names:
			if not here.has(id):
				UiSound.play("no")
				m._say(UiText.t("online.left") % _names[id])
		_names = here
		# Somebody came, left or chose another figure: the host's settings say who everybody is, and travel with the start
		if p.is_host() and p.state == NetProvider.State.IN_ROOM and game == 1:
			var updated := p.settings.duplicate()
			_assign_figures(updated)
			if updated != p.settings: p.set_settings(updated)
	_share_pads()
	m._build()


## Which controller belongs to whom at this PC: shown on the cards, and the same in the game.
func _share_pads() -> void:
	CoreInput.shared().party = p.own_seats() if page == Page.ROOM and p.can_share() else 1


func _here() -> Dictionary:
	var out := {}
	for q in p.members:
		out[q.id] = short(q.name)
	return out


func _failed(message: String) -> void:
	problem = message
	if AskScreen.is_blocked(message):
		m.app.push(AskScreen.nostart(message))
	elif message.contains("\n"):       # too long for the line on the page
		problem = ""
		m.app.push(AskScreen.tell(message))
	UiSound.play("no")
	if page == Page.TEXT:
		_copied = ""
	elif page == Page.ROOM:
		if p.state == NetProvider.State.OFF:
			page = Page.HOME
			m._go(m.S.ONLINE, 0)
			return
		m._say(message)
	m._build()


func _started() -> void:
	var incompatible := _compatibility()
	if incompatible != "":
		p.leave()
		_failed(incompatible)
		return
	var mode: String = p.settings.get("mode", GAMES[game])
	if mode == "coop": _credit()
	m.app.start_online(p, mode, credit_file if mode == "coop" else -1)


func working() -> bool:
	return p.state == NetProvider.State.WORKING


## The room can begin: a friend is here and everybody is ready.
func all_ready() -> bool:
	return p.members.size() > 1 and p.members.all(func(q: Dictionary) -> bool: return q.ready or q.host)


# --- Pages --------------------------------------------------------------------------------------

func fill() -> void:
	match page:
		Page.HOME: _home()
		Page.SETUP: _setup()
		Page.CODE: _code()
		Page.ROOM: _room()
		Page.TEXT: _text_page()


## What is played, in words: also which world the file of the adventure is in, so nobody has to know what "Vanilla 2" was.
func choice() -> String:
	if game != 1: return UiText.t("online." + GAMES[game])
	var mode := _campaign()
	if shared_source != "":
		return "%s · %s · %s" % [UiText.t("online.coop"), UiText.t("mode." + mode), UiText.t("online.story")] + (" " + UiText.t("online.own") if own_camera else "")
	if _files.get("mode") != mode: _files = {"mode": mode, "all": SaveVault.summary(SaveVault.load_save(mode))}
	var f: Dictionary = _files.all[file] if file < _files.all.size() else {}
	return "%s, %s %d: %s" % [UiText.t("online.coop"), UiText.t("mode." + mode), file + 1, UiText.t("online.world") % f.world if f.get("used", false) else UiText.t("online.new")] + (" " + UiText.t("online.own") if own_camera else "")

var _files := {}              # {mode, all}: what the three files hold, read once per mode


## The host can still change it while the room is open. Mario vs. Luigi is for two, so it is left out when more are here.
func change_room(step: int) -> void:
	if not p.is_host() or p.state != NetProvider.State.IN_ROOM:
		return
	# A rehosted adventure is its own option, never an alias of File 1.
	if shared_source != "":
		_room_story = shared_source
		_room_campaign = _campaign()
	var options: Array = []
	if p.players() <= 2 and p.own_seats() < 2: options.append([0, 0, false, false, false, ""])
	for separate in [false, true]:
		for mode: String in MainMenu.GAMES:
			if mode == NativeCampaign.MODE and not CampaignPack.staged(): continue
			for slot in 3: options.append([1, slot, mode == "deluxe", mode == NativeCampaign.MODE, separate, ""])
			if mode == _room_campaign and _room_story != "":
				options.append([1, 0, mode == "deluxe", mode == NativeCampaign.MODE, separate, _room_story])
	options.append([2, 0, false, false, false, ""])
	var previous := [game, file, deluxe, newer, own_camera, shared_source]
	var index := 0 if game == 0 else options.size() - 1 if game == 2 else options.find(previous)
	_apply_room_choice(options[posmod(index + step, options.size())])
	var settings := _settings()
	if settings.has("save_error") or (shared_source != "" and settings.get("file", "") == "") or settings.get("newer", "-") == "" or JSON.stringify(settings).to_utf8_buffer().size() > 900:
		_apply_room_choice(previous)
		m._say("Could not load that choice. The room is unchanged.")
		return
	credit_file = -2
	p.set_settings(settings)
	UiSound.play("cursor")
	m._build()


func _apply_room_choice(values: Array) -> void:
	game = values[0]
	file = values[1]
	deluxe = values[2]
	newer = values[3]
	own_camera = values[4]
	shared_source = values[5]


func _host_seats() -> void:
	var choices := []
	for n in range(1, mini(3, 4 - p.players() + p.own_seats()) + 1):
		choices.append([str(n), Color8(30, 135, 210), seats.bind(n - p.own_seats()) if n != p.own_seats() else Callable()])
	if _free(): choices.append([UiText.t("online.paste"), Color8(70, 170, 52), answer])
	choices.append([UiText.t("back"), Color8(94, 105, 128), Callable()])
	m.app.push(AskScreen.choose(UiText.t("online.here"), choices, p.own_seats() - 1, UiText.t("online.coop")))


## The last button chooses the service. With only one there is nothing to choose.
func _rows() -> int:
	return 4 if list.size() > 1 else 3


func _home() -> void:
	m._header = UiText.t("online.title")
	var why := p.why_not() if p.why_not() != "" else _missing()
	for i in _rows():
		var b: Array = BUTTONS[i]
		var on: bool = i == m.sel
		var label: String = UiText.t(b[0] + ".text" if i < 2 and by_text() else b[0])
		if i == 2:
			label = choice()
		elif i == 3:
			label = p.title()
		var usable := i > 1 or (why == "" and not working())
		m._p(Rect2(m.M, BAND + i * 86, 470, 76), 1, "sel" if on else "", func(d: MenuDraw):
			d.button(label, b[1], Rect2(0, 0, 470, 76), on, 0.56, b[2], usable)
			if i == 3:
				for s: float in [-1.0, 1.0]:
					d.triangle(Vector2(235 + s * 222, 38), 9, Vector2(s, 0), MenuDraw.YELLOW if on else Color(1, 1, 1, 0.75), MenuDraw.LINE),
			_press.bind(i), m._hover.bind(i)).sig = [i, on, label, usable]
	var x: float = m.V.x - m.M - 640
	m._p(Rect2(x, BAND - 4, 640, 276), 2, "pop", _picture, Callable(), Callable(), "online%d" % game).live = true
	var help: String = ["online.create.help", "online.join.help", "online.%s.help" % GAMES[game], "online.service.help"][mini(m.sel, 3)]
	if m.sel < 2 and by_text(): help += ".text"
	elif m.sel < 2 and p.code_length() > 0: help += ".code"
	var words := UiText.t("online.choose" if m.sel == 2 else help)
	if problem != "":
		words = problem
	elif working():
		words = UiText.t("online.working")
	elif _check != "":
		words = _check
	elif why != "" and (m.sel != 2 or p.why_not() == ""):
		words = why
	var bad: bool = problem != "" or words == why
	m._p(Rect2(x, BAND + 282, 640, 68), 2, "", func(d: MenuDraw):
		d.plate(Rect2(0, 0, 640, 68))
		_lines(d, words, Vector2(320, 34), 600, MenuDraw.GOLD if bad else MenuDraw.WHITE2)).sig = [words, bad]
	m._hints = [["updown", "select"], ["accept", "ok"]] + ([["sides", "change"]] if m.sel == 3 else []) + ([["alt", "online.test"]] if _can_test() else [])


func _can_test() -> bool:
	return p.has_method("test_connection") and p.why_not() == "" and p.state == NetProvider.State.OFF


func test_connection() -> void:
	if not _can_test():
		return
	problem = ""
	UiSound.play("decide")
	_check = UiText.t("online.testing")
	if not p.test_connection():
		_check = ""
		problem = p.why_not() if p.why_not() != "" else p.link.error()
	m._build()


func _picture(d: MenuDraw) -> void:
	var r := Rect2(10, 10, 620, 256)
	d.card(r.grow(10), 26)
	var real := MenuBack.picture_of(d, r, 1 if game == 0 else 0, UiStyles.now(), m.now)
	for i in 2 if game == 0 else 4: m._draw_character(d, i, Vector2(150 + i * 340 if game == 0 else 90 + i * 105, 236), 0.19 if game == 0 else 0.17, false)
	if game == 1:
		var which := UiText.t("online.story") if shared_source != "" else UiText.t("online.file") % (file + 1)
		var camera := UiText.t("online.separate" if own_camera else "online.shared")
		d.info("%s   ·   %s camera" % [which, camera], Rect2(46, 20, 548, 46), 0.36)
	if game == 0:
		d.text("VS", Vector2(320, 132), 1.5, [Color8(255, 246, 130), Color8(255, 120, 0)], 1, 1)
	else:
		if not real:
			for n in 3: d.icon("block" if n == 1 else "brick", Vector2(486 + n * 48, 104), 48)
	d.line(r.grow(10), 26, 10, Color.WHITE, Color8(222, 232, 246))
	d.line(r, 16, 2, Color(0, 0.1, 0.3, 0.35), Color(0, 0.1, 0.3, 0.12))


## One or two lines around a point, as large as fits.
static func _lines(d: MenuDraw, s: String, at: Vector2, w: float, cols: Array) -> void:
	var sc := 0.42 if MenuDraw.text_w(s, 0.42) <= w else 0.32
	while sc > 0.24 and MenuDraw.lines_of(s, sc, w).size() > 2:
		sc -= 0.02
	var h := sc * 82.0
	d.text_box(s, at - Vector2(0, MenuDraw.lines_of(s, sc, w).size() * h / 2.0), sc, w, h, cols, 1)


func _code() -> void:
	m._header = UiText.t("online.code")
	var w := 760.0
	var x: float = (m.V.x - w) / 2.0
	m._p(Rect2(x, BAND - 10, w, 84), 4, "", func(d: MenuDraw):
		d.card(Rect2(0, 0, w, 84), 24)
		d.fill(Rect2(7, 7, w - 14, 70), 18, [[0.0, Color8(22, 34, 82)], [1.0, Color8(40, 66, 138)]])
		if typed == "":
			d.text(UiText.t("online.code.empty"), Vector2(w / 2.0, 42), 0.42, MenuDraw.GREY, 1, 1, w - 60)
		else:
			d.text(" ".join(typed.to_upper().split("")), Vector2(w / 2.0, 42), 0.8, MenuDraw.GOLD, 1, 1, w - 60)).sig = "typed " + typed
	var bw := (w - 9 * 8.0) / 10.0
	for y in KEYS.size():
		for cx in 10:
			var c: String = KEYS[y][cx]
			var on := cell == Vector2i(cx, y)
			var good := c != "=" or (typed.length() >= 4 and not working())
			m._p(Rect2(x + cx * (bw + 8), BAND + 92 + y * 60, bw, 50), 0, "sel" if on else "", func(d: MenuDraw):
				var q := Rect2(0, 0, bw, 50)
				d.soft(Rect2(0, 3, bw, 50), 15, 10, Color(0, 0, 0, 0.4))
				if on:
					d.chosen(q.grow(5), 20)
				d.bar(q, {"<": Color8(210, 50, 45), "+": Color8(110, 90, 210), "=": Color8(70, 180, 40) if good else Color8(110, 114, 128)}.get(c, Color8(62, 84, 150)), 1.0, 15)
				if c in "<+=":
					d.icon({"<": "delete", "+": "paste", "=": "check"}[c], q.get_center(), 32)
				else:
					d.text(c.to_upper(), q.get_center(), 0.5, MenuDraw.GOLD if on else MenuDraw.WHITE2, 1, 1),
				func(): cell = Vector2i(cx, y); _key(c), _to.bind(Vector2i(cx, y))).sig = [c, on, good]
	var words := problem if problem != "" else UiText.t("online.working" if working() else "online.code.help6" if p.code_length() > 0 else "online.code.help")
	m._p(Rect2(x, BAND + 330, w, 44), 0, "", func(d: MenuDraw): _lines(d, words, Vector2(w / 2.0, 14), w, MenuDraw.GOLD if problem != "" else MenuDraw.WHITE2)).sig = "words " + words
	m._hints = [["accept", "select"], ["alt", "online.delete"], ["alt2", "menu.start"]]


func _credit() -> void:
	var campaign := CampaignPack.mode_of(p.settings)
	if credit_file != -2 and _credit_mode == campaign: return
	_credit_mode = campaign
	var suggested := 0
	if p.is_host() and shared_source.is_empty():
		suggested = file
	elif UiSettings.mode() == campaign:
		suggested = UiSettings.num("newer_file" if campaign == NativeCampaign.MODE else "file")
	credit_file = StoryProgress.preference(campaign, suggested)
	_credit_label()


func _credit_label() -> void:
	_credit_text = "Off"
	if credit_file >= 0:
		var summary: Dictionary = SaveVault.summary(SaveVault.load_save(_credit_mode))[credit_file]
		_credit_text = "File %d  ·  " % (credit_file + 1) + ("World %d" % summary.world if summary.used else "New")


func _step_credit(direction: int) -> void:
	_credit()
	credit_file = posmod(credit_file + 1 + direction, 4) - 1
	_credit_label()
	if not StoryProgress.set_preference(_credit_mode, credit_file):
		m._say("Could not remember the file for next time.")
	m._moved()


func _room() -> void:
	var many := for_four()
	m._header = UiText.t("online." + room_mode())
	if room_mode() == "coop": m._header += "  ·  " + UiText.t("mode." + CampaignPack.mode_of(p.settings))
	var all := seated()
	for i in range(2, 4) if many else []:       # the third and the fourth player
		var more: Dictionary = all[i] if i < all.size() else {}
		var side: float = m.V.x / 2.0 + [-628.0, 484.0][i - 2]
		m._p(Rect2(side, BAND + 26, 144, 212), 1 + i, "", _small_card.bind(i, more), _toggle if more.get("me", false) else Callable()).sig = ["small", i, more]
	for i in 2:
		var who: Dictionary = all[i] if i < all.size() else {}
		var x: float = m.V.x / 2.0 + [-472.0, 190.0][i]
		m._p(Rect2(x, BAND - 8, 282, 302), 1 + i, "", _card.bind(i, who), _toggle if who.get("me", false) else Callable()).sig = ["card", i, who]
		if who.get("me", false) and who.has("figure") and who.pad in ["", ConsolesView.owner_of(0)]:      # the arrows beside his figure
			for s: int in [-1, 1]: m._p(Rect2(x + 141 + s * 112 - 24, BAND - 8 + 150 - 24, 48, 48), 4, "", func(_d: MenuDraw): pass, pick_step.bind(s)).sig = ["pick", i, s]
		m._p(Rect2(x + 11, BAND + 302, 260, 48), 3, "", func(d: MenuDraw): d.info(short(who.get("name", UiText.t("online.free"))), Rect2(0, 0, 260, 48), 0.46, MenuDraw.WHITE2 if not who.is_empty() else MenuDraw.GREY)).sig = ["name", i, who.get("name", "")]
		if who.is_empty():      # still waiting: three dots that rise one after the other
			m._p(Rect2(x + 71, BAND + 100, 140, 60), 0, "", func(d: MenuDraw):
				for n in 3:
					d.circle(Vector2(30 + n * 40, 40 - 14.0 * maxf(0.0, sin(m.now * 5.0 - n * 0.8))), 9, Color(1, 1, 1, 0.9))).live = true
	var c: float = m.V.x / 2.0
	if p.can_share() and room_mode() != "coop":
		var here := p.own_seats()
		var more: bool = p.players() < 4 and here < 3
		m._p(Rect2(c - 165, BAND - 4, 330, 92), 4, "", func(d: MenuDraw):
			d.plate(Rect2(0, 0, 330, 92), MenuDraw.DARK, 0.85, 22)
			d.text(UiText.t("online.here"), Vector2(165, 20), 0.3, MenuDraw.WHITE2, 1, 1, 300)
			d.text(str(here), Vector2(165, 58), 0.82, MenuDraw.GOLD, 1, 1, 300)
			for s: float in [-1.0, 1.0]:
				d.triangle(Vector2(165 + s * 70, 58), 13, Vector2(s, 0), MenuDraw.YELLOW if (more if s > 0 else here > 1) else Color8(110, 122, 150)), Callable(), Callable()).sig = ["here", here, more]
		for s in [-1, 1]:
			m._p(Rect2(c + (-165 if s < 0 else 0), BAND + 28, 165, 60), 4, "", func(_d: MenuDraw): pass, seats.bind(s)).sig = ["seats", s]
	elif room_mode() == "coop":
		_credit()
		var shared := p.can_share()
		var local_count := p.own_seats() if shared else 1
		var top := 28 if shared else 0
		m._p(Rect2(c - 165, BAND - 4, 330, 92), 4, "", func(d: MenuDraw):
			d.plate(Rect2(0, 0, 330, 92))
			if shared:
				d.text(UiText.t("online.here") + "   " + str(local_count), Vector2(165, 16), 0.32, MenuDraw.WHITE2, 1, 1, 252)
				for side: float in [-1.0, 1.0]:
					d.triangle(Vector2(165 + side * 143, 16), 8, Vector2(0, -side), MenuDraw.YELLOW)
			d.text("Also save to my file", Vector2(165, 43 if shared else 22), 0.32, MenuDraw.WHITE2, 1, 1, 306)
			d.text(_credit_text, Vector2(165, 70 if shared else 60), 0.43, MenuDraw.GOLD, 1, 1, 258)
			for side: float in [-1.0, 1.0]:
				d.triangle(Vector2(165 + side * 143, 68 if shared else 60), 9, Vector2(side, 0), MenuDraw.YELLOW), Callable(), Callable()).sig = ["credit", _credit_text, local_count, shared]
		for side in [-1, 1]:
			var left := c - 165 if side < 0 else c
			if shared:
				m._p(Rect2(left, BAND - 4, 165, top), 4, "", func(_d: MenuDraw): pass, seats.bind(side)).sig = ["local", side]
			m._p(Rect2(left, BAND - 4 + top, 165, 92 - top), 4, "", func(_d: MenuDraw): pass, _step_credit.bind(side)).sig = ["choose_credit", side, shared]
	else: m._p(Rect2(c - 100, BAND - 6, 200, 96), 4, "pulse", func(d: MenuDraw): d.text("VS" if room_mode() != "coop" else "&", Vector2(100, 48), 1.15, [Color8(255, 245, 120), Color8(255, 120, 0)], 1, 1)).sig = "vs"
	var code := p.code
	var late := code == "" and by_text() and p.is_host() and p.invitation() == ""      # the addresses are still being found out
	m._p(Rect2(c - 165, BAND + 100, 330, 92), 3, "", func(d: MenuDraw):
		d.plate(Rect2(0, 0, 330, 92), MenuDraw.DARK, 0.85, 22)
		d.text(UiText.t("online.code" if code != "" else "online.invite"), Vector2(165, 20), 0.3, MenuDraw.WHITE2, 1, 1, 300)
		d.text(code.to_upper() if code != "" else UiText.t("online.getting" if late else "online.copy"), Vector2(165, 58), 0.82 if code != "" else 0.5, MenuDraw.GOLD, 1, 1, 300), copy).sig = ["code", code, late]
	m._p(Rect2(c - 165, BAND + 202, 330, 42), 3, "", func(d: MenuDraw):
		d.plate(Rect2(0, 0, 330, 42))
		_connection(d)).sig = "way " + _way()
	var alone := by_text() and p.is_host() and p.members.size() < 2
	var act := "online.copy" if p.code_length() > 0 and p.is_host() and p.members.size() < 2 else ("online.copy" if _copied == "" else "online.paste") if alone else "online.start" if p.is_host() else ("online.not_ready" if p.me().get("ready", false) else "menu.ready")
	m._p(Rect2(c - 135, BAND + 262, 270, 58), 3, "sel", func(d: MenuDraw):
		d.button(UiText.t(act), Color8(220, 120, 40) if act == "online.not_ready" else Color8(70, 180, 40), Rect2(0, 0, 270, 58), true, 0.5, "", _can_start() if act == "online.start" else not late), press_room).sig = [act, _can_start()]
	if p.id() in ["direct", "code"]:
		m._p(Rect2(c - 165, BAND + 326, 330, 24), 0, "", func(d: MenuDraw): d.text(UiText.t("online.address"), Vector2(165, 12), 0.25, MenuDraw.WHITE2, 1, 1, 330)).sig = "address"
	if p.is_host():
		var words := choice()
		var wide: float = m.V.x - 2.0 * m.M
		m._p(Rect2(m.M, BAND - 62, wide, 40), 3, "", func(d: MenuDraw):
			var w := minf(MenuDraw.text_w(words, 0.42), wide - 80.0)
			d.text(words, Vector2(wide / 2.0, 20), 0.42, MenuDraw.GOLD, 1, 1, wide - 80.0)
			for s: float in [-1.0, 1.0]: d.triangle(Vector2(wide / 2.0 + s * (w / 2.0 + 24.0), 20), 9, Vector2(0, s), MenuDraw.YELLOW), change_room.bind(1)).sig = ["choice", words]
	m._note(_status())
	var crowded := room_mode() == "coop" and _free() and p.members.size() > 1      # with the answer to paste there is no room for all of them
	m._hints = ([] if crowded else [["accept", "ok"]]) + ([["tabs", "online.who"]] if room_mode() == "coop" else []) + ([["sides", "online.here.short"]] if p.can_share() and room_mode() != "coop" else [["sides", "online.credit"]] if room_mode() == "coop" else []) + [["alt", "online.copy"]] + ([["alt2", "online.here.short"]] if p.is_host() and p.can_share() and room_mode() == "coop" else [["alt2", "online.paste"]] if _free() and p.members.size() > 1 else []) + [["back", "online.leave"]]


## Who has which number: one Dictionary per player, that of his PC, with a name of his own and `pad`, the controller he has here.
func seated() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var same := {}               # two friends who gave no name are both called Luigi
	for q in p.members:
		for n in int(q.get("seats", 1)):
			var one := q.duplicate()
			same[q.name] = same.get(q.name, 0) + 1
			if same[q.name] > 1:
				one.name = UiText.t("online.player") % [short(q.name), same[q.name]]
			one.pad = ConsolesView.owner_of(n) if q.me and p.can_share() else ""
			out.append(one)
	if room_mode() == "coop":      # who each of them is
		var flat: Array = []
		for l: Array in who_by_place(false): flat.append_array(l)
		for i in out.size(): out[i].figure = int(flat[i]) if i < flat.size() else i
	return out


## Who everybody in a co-op room is: for each PC, in the order of p.members, the figures of its players (0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue
## Toad). Who asked for one gets it when nobody before him has it, the host first. Everybody else: the first one that is free, as it always was.
## The host decides (decides = true); the others show what his settings say as soon as they have them.
func who_by_place(decides: bool) -> Array:
	var told: Variant = p.settings.get("who")
	if not decides and not p.is_host() and told is Array and told.size() == 4:
		var by: Array = range(p.members.size()).map(func(i: int) -> Variant: return told[_place(i)])
		if range(by.size()).all(func(i: int) -> bool: return by[i] is Array and by[i].size() == int(p.members[i].get("seats", 1))):
			return by.map(func(l: Array) -> Array: return l.map(func(v: Variant) -> int: return clampi(int(v), 0, 3)))
	var out: Array = []
	var taken := {}
	for q in p.members:
		var l: Array = []
		l.resize(int(q.get("seats", 1)))
		l.fill(-1)
		var pick := int(q.get("pick", -1))
		if pick >= 0 and pick <= 3 and not taken.has(pick):
			l[0] = pick
			taken[pick] = true
		out.append(l)
	for l: Array in out:
		for i in l.size():
			if l[i] >= 0: continue
			for f in 4:
				if not taken.has(f):
					l[i] = f
					taken[f] = true
					break
			if l[i] < 0: l[i] = 0
	return out


## Which of the four places of the room this PC has
func _place(member: int) -> int:
	var id := str(p.members[member].get("id", ""))
	return clampi(int(id) if id.is_valid_int() else member, 0, 3)


## The next figure that nobody else in the room has. Only in co-op: the other games have their own figures.
func pick_step(step: int) -> void:
	if room_mode() != "coop" or p.state != NetProvider.State.IN_ROOM: return
	var mine := -1
	var others := {}
	var all := who_by_place(false)
	for i in p.members.size():
		if i >= all.size(): break
		if p.members[i].me: mine = int(all[i][0])
		for j in all[i].size():
			if not p.members[i].me or j > 0: others[int(all[i][j])] = true
	if mine < 0: return
	for n in range(1, 4):
		var f := posmod(mine + step * n, 4)
		if others.has(f) and not _own_extra(all, f): continue
		UiSettings.put("crew", f)
		p.set_pick(f)
		UiSound.play("cursor")
		return
	UiSound.play("no")


## A second or third player at this PC has this figure only because nobody asked for it: the first one may take it.
func _own_extra(all: Array, figure: int) -> bool:
	for i in p.members.size():
		if i < all.size() and p.members[i].me: return all[i].slice(1).has(figure)
	return false


## Mario vs. Luigi is for two, co-op and the minigames for up to four.
func for_four() -> bool: return room_mode() != "versus"


## One player more or less at this PC. The host gives the seats.
func seats(step: int) -> void:
	if not p.can_share():
		return
	var want := p.own_seats() + step
	if want < 1 or want > 3 or (step > 0 and p.players() > 3):
		UiSound.play("no")
		if step > 0:
			m._say(UiText.t("online.full"))
		return
	UiSound.play("cursor")
	p.set_seats(want)


func _card(d: MenuDraw, i: int, who: Dictionary) -> void:
	var here := not who.is_empty()
	d.soft(Rect2(0, 7, 282, 302), 22, 22, Color(0, 0, 0, 0.45))
	var edge: Array = [[Color8(255, 110, 96), Color8(196, 24, 34)], [Color8(110, 214, 100), Color8(24, 124, 48)]][i] if here else [Color8(150, 166, 196), Color8(92, 106, 138)]
	var inside: Array = [[Color8(255, 226, 214), Color8(240, 120, 110)], [Color8(224, 252, 214), Color8(110, 205, 116)]][i] if here else [Color8(120, 138, 172), Color8(78, 94, 130)]
	d.fill(Rect2(0, 0, 282, 302), 24, [[0.0, edge[0]], [1.0, edge[1]]])
	d.line(Rect2(0, 0, 282, 302), 24, 2, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.2))
	d.fill(Rect2(11, 11, 260, 280), 14, [[0.0, inside[0]], [1.0, inside[1]]])
	d.text(["1P", "2P"][i], Vector2(26, 34), 0.46, MenuDraw.ORANGE, 0, 1)
	if not here:
		d.text(UiText.t("online.wait"), Vector2(141, 210), 0.42, MenuDraw.WHITE2, 1, 1, 230)
		return
	var sign: bool = who.ready and not who.host        # he stands above it, not behind it
	m._draw_character(d, int(who.get("figure", i)), Vector2(141, 214 if sign else 262), 0.23 if who.pad == "" and not sign else 0.185, false)
	if who.me and who.has("figure") and who.pad in ["", ConsolesView.owner_of(0)]:      # the first player of this PC chooses who he is
		for s: float in [-1.0, 1.0]: d.triangle(Vector2(141 + s * 112, 150), 11, Vector2(s, 0), MenuDraw.YELLOW)
	if who.me:
		d.text(UiText.t("online.you"), Vector2(256, 34), 0.34, MenuDraw.WHITE2, 2, 1)
		if who.pad != "":
			d.text(who.pad, Vector2(141, 62), 0.26, MenuDraw.WHITE2, 1, 1, 250)
	if sign:
		d.plate(Rect2(21, 222, 240, 56))
		d.text(UiText.t("menu.ready"), Vector2(141, 250), 0.62, MenuDraw.GREEN, 1, 1, 220)


## What the room plays: the host's choice.
func room_mode() -> String:
	var mode: String = p.settings.get("mode", GAMES[game])
	return mode if mode in GAMES else GAMES[game]


func _small_card(d: MenuDraw, i: int, who: Dictionary) -> void:
	var here := not who.is_empty()
	var col: Color = ConsolesView.COLOURS[i] if here else Color8(120, 136, 166)
	d.soft(Rect2(0, 5, 144, 212), 16, 16, Color(0, 0, 0, 0.45))
	d.rrect(Rect2(0, 0, 144, 212), 18, col)
	d.fill(Rect2(8, 8, 128, 196), 12, [[0.0, Color(1, 1, 1, 0.75)], [1.0, Color(1, 1, 1, 0.35)]])
	d.text("%dP" % (i + 1), Vector2(18, 28), 0.4, MenuDraw.ORANGE, 0, 1)
	if not here:
		d.text(UiText.t("online.wait"), Vector2(72, 116), 0.3, MenuDraw.WHITE2, 1, 1, 120)
		return
	if room_mode() == "coop": m._draw_character(d, int(who.get("figure", i)), Vector2(72, 138), 0.13 if who.pad == "" else 0.095, false)
	else: d.icon(["im_star_02", "im_mameKinoko_02"][i - 2], Vector2(72, 92 if who.pad == "" else 108), 74 if who.pad == "" else 52)
	d.text(short(who.name), Vector2(72, 154), 0.3, MenuDraw.WHITE2, 1, 1, 120)
	if who.ready:
		d.text(UiText.t("menu.ready"), Vector2(72, 184), 0.36, MenuDraw.GREEN, 1, 1, 120)
	if who.me:
		d.text(UiText.t("online.you"), Vector2(130, 28), 0.28, MenuDraw.WHITE2, 2, 1)
		if who.pad != "":
			_lines(d, who.pad, Vector2(72, 62), 124, MenuDraw.WHITE2)


func _way() -> String:
	for q in p.members:
		if not q.me:
			return q.way if q.way != "" else "none"
	return "wait"


func _connection(d: MenuDraw) -> void:
	var way := _way()
	draw_bars(d, Vector2(20, 31), 20.0, {"direct": 4, "none": 1}.get(way, 0))
	d.text(UiText.t("online.way." + way), Vector2(186, 21), 0.34, MenuDraw.WHITE2, 1, 1, 256)


## A name that fits everywhere.
static func short(name: String) -> String:
	return name if name.length() <= 14 else name.left(13) + "\u2026"


## Signal bars, `at` is their lower left corner. n: how many of the four are lit.
static func draw_bars(d: MenuDraw, at: Vector2, h: float, n: int) -> void:
	var col: Color = [MenuDraw.YELLOW, Color8(255, 84, 60), Color8(255, 178, 30), Color8(170, 224, 60), Color8(96, 220, 70)][n]
	for i in 4:
		var q := Rect2(at.x + i * h * 0.38, at.y - h * (0.4 + i * 0.2), h * 0.28, h * (0.4 + i * 0.2))
		d.rrect(q.grow(h * 0.07), h * 0.12, MenuDraw.LINE)
		d.rrect(q, h * 0.07, col if i < n else Color8(92, 104, 140))


## Lit bars for a running game. `ping` in milliseconds, `loss` 0..1.
static func quality(ping: float, loss: float) -> int:
	if ping <= 0.0:
		return 0
	if ping > 260.0 or loss > 0.1:
		return 1
	if ping > 170.0 or loss > 0.04:
		return 2
	return 3 if ping > 80.0 or loss > 0.01 else 4


func _status() -> String:
	var incompatible := _compatibility()
	if incompatible != "": return incompatible
	if p.members.size() < 2:
		if not by_text():
			var soon: String = p.waits_for() if p.has_method("waits_for") else ""
			return soon if soon != "" else UiText.t("online.send")
		if p.invitation() == "":
			return UiText.t("online.host.0")
		if p.answered:
			return UiText.t("online.host.3")
		if _copied == "" or _copied != _invitation():
			return UiText.t("online.host.1" if _copied == "" else "online.host.new")
		return UiText.t("online.host.2" if clip == 1 else "online.host.2b")
	if all_ready():
		return UiText.t("online.all_ready" if p.is_host() else "online.host_starts")
	for q in p.members:
		if not q.ready and not q.me and not q.host:
			return UiText.t("online.waits") % short(q.name)
	return UiText.t("online.press_ready")


# --- Input --------------------------------------------------------------------------------------

func _can_start() -> bool:
	return p.is_host() and all_ready() and _compatibility() == ""


func _press(i: int) -> void:
	m.sel = i
	if i == 2 and not working():
		_prior = [game, deluxe, newer, file, own_camera, shared_source, credit_file]
		page = Page.SETUP
		m._go(m.S.ONLINE, 0)
		return
	if i > 1:
		_change(i, 1)
		return
	var why := p.why_not() if p.why_not() != "" else _missing()
	if why != "" or working():
		problem = "" if working() else why
		UiSound.play("no")
		m._build()
		return
	problem = ""
	UiSound.play("decide")
	m._press_at = m.now
	if i == 0:
		_copied = ""
		_late = false
		var settings := _settings()
		if settings.has("save_error"):
			problem = "Could not read your save. The room was not created."
			m._build()
			return
		if settings.get("newer", "-") == "" or JSON.stringify(settings).to_utf8_buffer().size() > 900:
			problem = "Add Newer DS again." if settings.get("newer", "-") == "" else "This save is too large for a room."
			m._build()
			return
		if game == 1 and shared_source != "" and settings.file == "":
			problem = "The saved story could not be read."
			m._build()
			return
		credit_file = -2
		p.create_room(settings)
		m._build()
	elif by_text():
		var word: String = p.find_text(_clipboard())      # the button says Paste
		if word != "":
			_join_with(word)
			return
		page = Page.TEXT
		_copied = ""
		_taken = ""
		m._go(m.S.ONLINE)
		_ask_clip("online.clip.join")
	else:
		page = Page.CODE
		typed = ""
		cell = Vector2i(0, 1)
		m._go(m.S.ONLINE)


func _change(i: int, step: int) -> void:
	if working():
		UiSound.play("no")
		return
	problem = ""
	if i == 2:
		game = posmod(game + step, GAMES.size())
	else:
		_use(posmod(list.find(p) + step, list.size()))
	m._moved()


# The host sees every option at once. Changing a camera never switches
# games, files or the saved story. A guest joins with the host's choices.
func _options() -> Array:
	var rows := [[UiText.t("online.game"), GAMES.map(func(g: String): return UiText.t("online." + g)), game]]
	if game == 1:
		var campaigns := [UiText.t("mode.vanilla"), UiText.t("mode.deluxe")]
		if CampaignPack.staged(): campaigns.append(UiText.t("mode.newer_ds"))
		rows.append([UiText.t("menu.which"), campaigns, 2 if newer else 1 if deluxe else 0])
		var slots := []
		for k in 3: slots.append(UiText.t("online.file") % (k + 1))
		if _prior.size() and _prior[5] != "" and deluxe == _prior[1] and newer == _prior[2]:
			slots.append(UiText.t("online.story"))
		rows.append([UiText.t("menu.file"), slots, 3 if shared_source != "" else file])
		rows.append([UiText.t("online.camera"), [UiText.t("online.shared"), UiText.t("online.separate")], int(own_camera)])
	return rows


func _set_option(row: int, value: int) -> void:
	m.sel = row
	match row:
		0: game = value
		1:
			if value != (2 if newer else 1 if deluxe else 0):
				deluxe = value == 1
				newer = value == 2
				shared_source = ""
				file = UiSettings.num("newer_file" if newer else "file") if UiSettings.mode() == _campaign() else 0
				credit_file = -2
		2:
			shared_source = _prior[5] if value == 3 else ""
			if value < 3: file = value
			credit_file = -2
		3: own_camera = value != 0
	m._moved()


func _finish_setup(keep: bool) -> void:
	if not keep:
		game = _prior[0]
		deluxe = _prior[1]
		newer = _prior[2]
		file = _prior[3]
		own_camera = _prior[4]
		shared_source = _prior[5]
		credit_file = _prior[6]
	_prior.clear()
	page = Page.HOME
	problem = ""
	m._go(m.S.ONLINE, 0 if keep else 2)


func _setup() -> void:
	m._header = UiText.t("online.setup")
	var rows := _options()
	var note := UiText.t("mode." + _campaign() + ".info" if game == 1 else "online." + GAMES[game] + ".help")
	var span: float = m.V.x - 2.0 * m.M
	m._p(Rect2(m.M, BAND - 59, span, 46), 0, "", func(d: MenuDraw):
		d.info(note, Rect2(0, 0, span, 46), 0.38)).sig = ["help", note, span]
	for i in rows.size():
		var line: Array = rows[i]
		var y := BAND + 72.0 * i
		var focus: bool = m.sel == i
		m._p(Rect2(m.M, y, 230, 56), 1, "", func(d: MenuDraw):
			d.info(line[0], Rect2(0, 0, 230, 56), 0.43, MenuDraw.GOLD if focus else MenuDraw.WHITE2)).sig = ["label", i, focus, line[0]]
		var w: float = (span - 234) / line[1].size() - 16
		for k in line[1].size():
			var active: bool = k == line[2]
			var label: String = line[1][k]
			m._p(Rect2(m.M + 250 + k * (w + 16), y, w, 56), 2, "sel" if focus and active else "", func(d: MenuDraw):
				var col := Color8(25, 138, 79) if active else Color8(77, 107, 149)
				d.pill(label, col, Rect2(0, 0, w, 56), 0.42, active and focus),
				_set_option.bind(i, k), m._hover.bind(i)).sig = ["pick", i, k, label, active, focus, w]
	var on: bool = m.sel == rows.size()
	m._p(Rect2(m.V.x / 2 - 140, BAND + 72 * rows.size(), 280, 60), 0, "sel" if on else "", func(d: MenuDraw):
		d.pill(UiText.t("online.done"), Color8(35, 118, 210), Rect2(0, 0, 280, 60), 0.5, on),
		_finish_setup.bind(true), m._hover.bind(rows.size())).sig = ["done", on]
	m._hints = [["updown", "select"], ["sides", "change"], ["accept", "ok"]]


func _to(at: Vector2i) -> void:
	if at != cell:
		cell = at
		m._moved()


func _key(c: String) -> void:
	match c:
		"<":
			typed = typed.left(-1)
			UiSound.play("back")
		"+": paste(_clipboard())
		"=": _join()
		_:
			if typed.length() < (p.code_length() if p.code_length() > 0 else LONGEST):
				typed += c
				UiSound.play("cursor")
				if typed.length() == p.code_length():        # the last letter: nothing more to press
					problem = ""
					m._build()
					_join()
					return
	if c != "=":
		problem = ""
	m._build()


## A code goes into the field. A whole invitation or a link is used at once.
func paste(text: String) -> void:
	text = text.strip_edges()
	if text == "":
		UiSound.play("no")
	elif text.length() > LONGEST:
		if p.code_length() > 0:              # somebody sent the long kind
			if not quick_text(text): UiSound.play("no")
			return
		UiSound.play("decide")
		problem = ""
		_enter_room(text)
	else:
		typed = text.to_lower().replace(" ", "").replace("-", "") if p.code_length() > 0 else text
		UiSound.play("cursor")
		if p.code_length() > 0 and typed.length() == p.code_length(): _join()


func _enter_room(text: String) -> void:
	_since = m.now
	_copied = ""
	_late = false
	if by_text():
		page = Page.TEXT
	p.join(text)


func _join() -> void:
	if typed.length() < 4 or working():
		UiSound.play("no")
		return
	problem = ""
	UiSound.play("decide")
	_enter_room(typed)
	m._build()                       # says that it is connecting


func _toggle() -> void:
	var incompatible := _compatibility()
	if incompatible != "":
		UiSound.play("no")
		if not p.is_host() and p.settings.get("newer") == CampaignPack.IMAGE_119 and CampaignPack.mismatch(p.settings, CampaignPack.IMAGE_119) == "":
			m.app.push(AskScreen.choose(UiText.t("campaign.room"), [
				[UiText.t("campaign.leave"), Color8(70, 170, 52), _install_for_room],
				[UiText.t("back"), Color8(40, 120, 220), Callable()]], 1, "Newer DS Beta"))
		else:
			m._say(incompatible)
		return
	UiSound.play("decide")
	p.set_ready(not p.me().get("ready", false))


func _install_for_room() -> void:
	close()
	page = Page.HOME
	m._go(m.S.ONLINE, 1)
	m.app.pick_file("campaign", m.app.add_campaign.bind(false, CampaignPack.IMAGE_119))


func press_room() -> void:
	m._press_at = m.now
	if _can_start():
		UiSound.play("decide")
		p.start()
	elif p.code_length() > 0 and p.is_host() and p.members.size() < 2:
		copy()
	elif by_text() and p.is_host() and p.members.size() < 2:
		if _copied == "" or _copied != _invitation():
			copy()
		else:
			answer()
	elif p.is_host():
		UiSound.play("no")
		m._say(_status())
	else:
		_toggle()


## The text for the next friend: each one gets his own, for the first place that is free.
func _invitation() -> String:
	for n in [1, 2, 3] if for_four() else [1]:
		if not p.members.any(func(q: Dictionary) -> bool: return q.id == str(n)):
			return p.invitation(n)
	return p.invitation(1)


## A friend without a service can still come: the host takes answers.
func _free() -> bool:
	return by_text() and p.is_host() and p.players() < (4 if for_four() else 2)


# --- The two texts of friends without a service -------------------------------------------------

## Where the friend is: gets the invitation, waits a moment, sends the answer, waits for the host.
func step() -> Step:
	if not working():
		return Step.GET
	if _copied != "" and _copied == p.answer():
		return Step.SENT
	# A host whose router lets everybody in needs no answer: most of the time the room is there before anybody reads this
	return Step.WAIT if p.answer() == "" or m.now - _since < (6.0 if p.routers().friend_open else 2.5) else Step.SEND


func _clipboard() -> String:
	if not board.is_empty():
		return board[0]
	return DisplayServer.clipboard_get() if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) else ""


func _to_clipboard(text: String) -> void:
	if not board.is_empty():
		board[0] = text
	elif DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(text)


## Asked once, before the first look: the clipboard belongs to the player.
func _ask_clip(question: String) -> void:
	if clip == 0 and (not board.is_empty() or DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)):
		m.app.push(AskScreen.ask(UiText.t(question), func():
			clip = 1
			m._build()))
		clip = -1             # until somebody says Yes


## Once per frame on these pages: takes the friend's text as soon as it is copied, and draws the page again when something changed.
func _texts() -> void:
	var host := page == Page.ROOM and _free() and p.invitation() != ""
	if clip == 1 and m.now >= _look_at and (host and _copied != "" or page == Page.TEXT and step() == Step.GET):
		_look_at = m.now + LOOK
		var word: String = p.find_text(_clipboard())
		if word != "" and word != _taken and word != _copied:
			_taken = word
			use_text(word)
	if page == Page.TEXT and clip == 1 and step() == Step.SEND:
		answer()
	if host and _copied == "" and p.members.size() < 2 and _invitation() != "" and m.app.top() == m:
		copy()               # that is why he opened the room
	if not _late and _waited() > (20.0 if _hopeless() else 45.0):
		_late = true
		m._build()
		if page == Page.ROOM:
			m.app.push(AskScreen.tell(ways_out()))
	var now := str([step(), _late, p.invitation() == "", _status(), seated().map(func(q: Dictionary) -> String: return q.pad)] if page == Page.ROOM else [step(), _late, p.answer() == ""])
	if now != _said:
		_said = now
		m._build()


## Seconds since both PCs know each other and still found no way. 0 = one of them does not know yet.
func _waited() -> float:
	if page == Page.ROOM:
		return m.now - _since if p.is_host() and p.answered and p.members.size() < 2 else 0.0
	return m.now - _since if step() == Step.SENT else 0.0


## Two difficult routers do not find each other, but for one kind whose ports can be calculated.
func _hopeless() -> bool:
	var r: Dictionary = p.routers()
	return r.own in ["hard", "steps"] and r.friend in ["hard", "steps"] and not (r.own == "steps" and r.friend == "steps") and not r.open and not r.friend_open


## What the players can change when there is no way
func ways_out() -> String:
	var r: Dictionary = p.routers()
	var how := UiText.t("online.out.how") % [r.port, r.home]
	if _hopeless():
		return UiText.t("online.out.both") + " " + how
	if r.own in ["hard", "steps"]:
		return UiText.t("online.out.own") + " " + how
	return UiText.t("online.out.friend" if r.friend in ["hard", "steps"] else "online.out.none") + (" " + how if not r.friend in ["hard", "steps"] else "")


## The friend's text, from the clipboard or a key press: an invitation on the page TEXT, an answer in the own room
func use_text(text: String) -> void:
	problem = ""
	if page == Page.ROOM:
		if p.take_answer(text):
			_since = m.now
			_late = false
			UiSound.play("decide")
			m._say(UiText.t("online.host.3"))
	else:
		UiSound.play("decide")
		_enter_room(text)
	m._build()


func _text_page() -> void:
	m._header = UiText.t("online.join")
	var at := step()
	var w := 860.0
	var x: float = (m.V.x - w) / 2.0
	var names := ["online.friend.get", "online.friend.send", "online.friend.wait"]
	var on: int = {Step.GET: 0, Step.WAIT: 1, Step.SEND: 1, Step.SENT: 2}[at]
	for i in 3:                   # three steps, the one that counts now is bright
		m._p(Rect2(x, BAND - 6 + i * 62, w, 54), 1, "", func(d: MenuDraw):
			d.plate(Rect2(0, 0, w, 54), MenuDraw.DARK, 0.9 if i == on else 0.45, 18)
			d.circle(Vector2(32, 27), 18, Color8(70, 180, 40) if i < on else Color8(220, 120, 40) if i == on else Color8(92, 106, 138))
			d.text(str(i + 1), Vector2(32, 27), 0.42, MenuDraw.WHITE2, 1, 1)
			d.text(UiText.t(names[i]), Vector2(66, 27), 0.42, MenuDraw.GOLD if i == on else MenuDraw.WHITE2 if i < on else MenuDraw.GREY, 0, 1, w - 90)).sig = ["step", i, on]
	var words := problem
	if words == "":
		words = ways_out() if _late else UiText.t(["online.get.help" if clip == 1 else "online.get.key", "online.friend.near", "online.send.help", "online.sent.help"][at])
	m._p(Rect2(x, BAND + 188, w, 104), 2, "", func(d: MenuDraw):
		d.plate(Rect2(0, 0, w, 104))
		var sc := 0.36
		while sc > 0.2 and MenuDraw.lines_of(words, sc, w - 40).size() * sc * 82.0 > 96.0:
			sc -= 0.02
		var h := sc * 82.0
		d.text_box(words, Vector2(w / 2.0, 52 - MenuDraw.lines_of(words, sc, w - 40).size() * h / 2.0), sc, w - 40, h, MenuDraw.GOLD if problem != "" else MenuDraw.WHITE2, 1)).sig = ["words", words]
	var act: String = ["online.paste.invite", "", "online.copy.answer", "online.copy.again"][at]
	if act != "":
		m._p(Rect2(m.V.x / 2.0 - 220, BAND + 304, 440, 58), 3, "sel", func(d: MenuDraw): d.button(UiText.t(act), Color8(70, 180, 40), Rect2(0, 0, 440, 58), true, 0.46), answer).sig = act
	else:
		m._p(Rect2(m.V.x / 2.0 - 70, BAND + 304, 140, 58), 0, "", func(d: MenuDraw):
			for n in 3:
				d.circle(Vector2(30 + n * 40, 40 - 14.0 * maxf(0.0, sin(m.now * 5.0 - n * 0.8))), 9, Color(1, 1, 1, 0.9))).live = true
	m._hints = ([["accept", act]] if act != "" else []) + [["back", "online.leave"]]


## The button of the friend's page, and the host's button for the answer
func answer() -> void:
	if not by_text():
		return
	if page == Page.ROOM or step() == Step.GET:
		var text := _clipboard()
		_taken = p.find_text(text)
		if _taken == "" or _taken == _copied:
			UiSound.play("no")
			problem = "" if page == Page.ROOM else UiText.t("online.get.none")
			m._say(UiText.t("online.host.none" if page == Page.ROOM else "online.get.none"))
			m._build()
		else:
			use_text(text)
	elif p.answer() != "":
		_copied = p.answer()
		_since = m.now
		_to_clipboard(_copied)
		UiSound.play("decide")
		m._say(UiText.t("online.answer.copied"))
		m._build()


func copy() -> void:
	if for_four() and p.is_host() and p.players() > 3:
		UiSound.play("no")
		m._say(UiText.t("online.full"))
		return
	var text := _invitation()
	if text == "":
		UiSound.play("no")
		return
	_to_clipboard(text)
	_copied = text
	UiSound.play("decide")
	m._say(UiText.t("online.copied"))
	m._build()
	if _free():
		_ask_clip("online.clip.host")


func nav(a: StringName) -> void:
	var step: int = {&"left": -1, &"up": -1, &"right": 1, &"down": 1}.get(a, 0)
	var side := a in [&"left", &"right"]
	match page:
		Page.HOME:
			if step != 0 and not side:
				m.sel = posmod(m.sel + step, _rows())
				problem = ""
				_check = ""
				m._moved()
			elif side and m.sel > 1:
				_change(m.sel, step)
			elif a == &"accept":
				_check = ""
				_press(m.sel)
			elif a == &"alt":
				test_connection()
		Page.SETUP:
			var rows := _options()
			if a == &"accept":
				if m.sel == rows.size(): _finish_setup(true)
				else:
					m.sel += 1
					m._moved()
			elif step != 0 and not side:
				m.sel = posmod(m.sel + step, rows.size() + 1)
				m._moved()
			elif side and m.sel < rows.size():
				var row: Array = rows[m.sel]
				_set_option(m.sel, posmod(row[2] + step, row[1].size()))
		Page.CODE:
			if step != 0:
				_to(Vector2i(posmod(cell.x + (step if side else 0), 10), posmod(cell.y + (0 if side else step), KEYS.size())))
			elif a == &"accept":
				_key(KEYS[cell.y][cell.x])
			elif a == &"alt":
				_key("<")
			elif a == &"alt2":
				_join()
		Page.ROOM:
			if a == &"accept":
				press_room()
			elif a == &"alt":
				copy()
			elif a == &"alt2" and p.is_host() and p.can_share() and room_mode() == "coop":
				_host_seats()
			elif a == &"alt2" and _free():
				answer()
			elif a in [&"tab_prev", &"tab_next"]:
				pick_step(1 if a == &"tab_next" else -1)
			elif a in [&"up", &"down"] and room_mode() == "coop" and p.can_share() and not p.is_host():
				seats(-step)
			elif side:
				if room_mode() == "coop": _step_credit(step)
				else: seats(step)
			elif step != 0:
				change_room(step)
		Page.TEXT:
			if a == &"accept":
				answer()


## Typing on the keyboard writes the code. True when the event was used.
func grab(e: InputEvent) -> bool:
	if page in [Page.TEXT, Page.ROOM] and by_text() and e is InputEventKey and e.pressed and e.keycode == KEY_V and e.is_command_or_control_pressed():
		if page == Page.TEXT and step() == Step.GET or page == Page.ROOM and _free():
			answer()
		return true
	if page != Page.CODE or not e is InputEventKey or not e.pressed:
		return false
	if e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_join()
	elif e.keycode == KEY_BACKSPACE:
		_key("<")
	elif e.keycode == KEY_V and e.is_command_or_control_pressed():
		_key("+")
	else:
		var c := char(e.unicode).to_lower() if e.unicode > 32 else ""
		if c == "" or not c in "abcdefghijklmnopqrstuvwxyz0123456789-":
			return false
		_key(c)
	return true


func back() -> void:
	match page:
		Page.HOME:
			close()
			m._go(m.S.WITH, 0)
		Page.SETUP:
			_finish_setup(false)
		Page.CODE, Page.TEXT:
			close()
			problem = ""
			page = Page.HOME
			m._go(m.S.ONLINE, 1)
		Page.ROOM:
			m.app.push(AskScreen.ask(UiText.t("online.leave.sure"), func():
				p.leave()
				page = Page.HOME
				m._go(m.S.ONLINE, 0)))
