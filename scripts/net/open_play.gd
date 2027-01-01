class_name OpenPlay
extends Node
## Open games on the screen (docs/QUICKPLAY.md): who may join the running game, who came and who left, coming back after a lost
## connection. The work itself is done in the core (core/net/visit_net.h). There is no server: friends come with a code, others find the
## game in the public address book, and the PCs talk to each other.
##
## Nobody can join as long as the player has not chosen it (option "join"). An online co-op room is an open game for friends by itself.

enum { NOBODY, FRIENDS, ANYONE }
const LOOK := 0.1                 # seconds between two looks at the game
const RETURN := 600.0             # so long after the program ended the game is offered again
const GOES_BACK := 60.0           # who played on alone for a shorter time goes back to the others by himself
const NAMELESS := ["", "Player", "Mario", "Luigi"]
const ENDS := {"The connection to the others is lost.": "join.end.lost", "The other player has closed the game.": "join.end.closed", "You were sent home.": "join.end.sent",
	"The game is closed now.": "join.end.closed", "You are out. The host has won!": "join.end.out", "You have won!": "join.end.won",
	"This game could not be joined.": "join.end.bad", "The games on the two PCs became different.": "join.end.bad"}

static var path := "user://online.json"      # who this PC is for the others, whom it does not want to meet, and the last game
static var _kept := {}
static var _blocked_from := ""      # where blocked players came from: only as long as the program runs, never written down

var app: UiApp
var link: NetLink                 # of the running game, null = it is not open
var seen := {}                    # what the core says about the open game, part "visit" of its status
var who := NOBODY                 # who may join now
var once := -1                    # quick play: the next game is for everybody, whatever the option says
var _game: GameSource
var _next := 0.0
var _option := -1
var _rivals := -1
var _last := 0                    # number of the last event that was told
var _lines: Array[String] = []
var _wrote := 0.0
var _noted := ""
var _afterwards := []
var _returned := []
var _alone_since := 0.0
var _had := false                 # somebody else was in this game


# ---------------------------------------------------------------- what is kept on this PC
static func kept() -> Dictionary:
	if _kept.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_kept = v if v is Dictionary else {}
		if not str(_kept.get("who", "")).is_valid_hex_number() or str(_kept.who).length() != 32: _kept.who = Crypto.new().generate_random_bytes(16).hex_encode()
		if not _kept.get("blocked") is Array: _kept.blocked = []
	return _kept


static func write() -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(kept(), "\t"))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)


## Everything the core has to know before it opens or looks for a game.
static func prepare(to: NetLink, name := "Player") -> void:
	var space := NetConfig.space()
	if space != "": to.command("visit space " + space)
	if NetConfig.book() != "": to.command("visit book " + NetConfig.book())
	to.command("visit name " + NetLink.dressed(name))
	to.command("visit wants %d" % PlayerLook.wish())
	to.command("visit who " + str(kept().who))
	to.command("visit upnp %d" % int(NetConfig.upnp()))
	for server: String in NetConfig.stun(): to.command("visit stun " + server)
	if str(kept().get("known", "")) != "": to.command("visit know " + str(kept().known))
	if _blocked_from != "": to.command("visit blocked_from " + _blocked_from)
	to.command("visit blocked " + " ".join(PackedStringArray(kept().blocked.map(func(b: Variant) -> String: return str(b.get("who", "")) if b is Dictionary else ""))))


# ---------------------------------------------------------------- questions of the menus
func role() -> String: return seen.get("role", "off")
func on() -> bool: return role() in ["host", "guest"]
func is_guest() -> bool: return role() == "guest"
## Somebody else plays in this game right now.
func company() -> bool: return is_guest() or not (seen.get("visitors", []) as Array).is_empty()


## The campaign with one picture can be open. "" or the key of the text that says why not.
func why_not() -> String:
	if app.view.game == null or app.playing_minigames() or app.view.game.is_versus() or app.view.game.consoles() > 1 or not app.view.st.battle.is_empty(): return "join.not_here"
	if app.online_with and not on(): return "join.not_room"
	if not on() and app.view.game.players_here() > 3: return "join.not_full"
	return ""


func code() -> String: return seen.get("code", "")


## Who is there, one Dictionary per PC that is not this one: {seat, name, rival, ping, who}
func others() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if role() == "host":
		for v: Dictionary in seen.get("visitors", []): out.append({"seat": int(v.seat), "name": name_of(v.name, int(v.seat)), "rival": v.rival, "ping": float(v.ping), "who": v.who})
	elif is_guest():
		var names: Array = seen.get("names", [])
		var mine := range(int(seen.seat), int(seen.seat) + int(seen.count))
		for p in names.size():
			if str(names[p]) != "" and not p in mine: out.append({"seat": p, "name": name_of(names[p], p), "rival": false, "ping": float(seen.ping), "who": ""})
	return out


## Nobody has to give a name. Then he is called what his figure is called.
func name_of(name: String, seat: int) -> String:
	var second := name.length() > 2 and name[-2] == " " and name[-1] in "23"        # "Player 2": the second one at the same PC
	if not (name.left(-2) if second else name) in NAMELESS: return MenuOnline.short(name)
	var figure: int = PlayerLook.figure(seat, app.view.st.character ^ (app.view.st.me & 1)) if seat < 2 else clampi(seat, 0, 3)
	var who: Variant = app.view.st.keys.get("who")               # everybody can ask for another one than that of his place
	if who is Array and who.size() == 4: figure = clampi(int(who[clampi(seat, 0, 3)]), 0, 3)
	return UiText.t(PlayerLook.NAMES[figure])


## The name was changed: also in the game that runs.
func renamed() -> void:
	if link: link.command("visit name " + NetLink.dressed(NameScreen.own()))


## Place in the game -> the name its player chose. "" for the own ones, and for those who chose none
func chosen() -> Array:
	var out := ["", "", "", ""]
	if on():
		for o in others():
			if not MenuOnline.short(o.name) in [UiText.t("name.mario"), UiText.t("name.luigi"), UiText.t("name.yellow"), UiText.t("name.blue")]: out[clampi(int(o.seat), 0, 3)] = MenuOnline.short(o.name)
	return out


## Said once, before other people can see where this PC is.
static func ask_first(the_app: UiApp, go: Callable) -> void:
	var then := func() -> void: ask_name(the_app, go)
	if UiSettings.num("met") == 1: return then.call()
	var s := AskScreen.choose(UiText.t("join.address"), [
		[UiText.t("join.address.yes"), Color8(70, 180, 40), func() -> void:
			UiSettings.put("met", 1)
			UiSettings.save_file()
			then.call()],
		[UiText.t("back"), Color8(90, 90, 100), Callable()]], 1, UiText.t("join.address.head"))
	s.first = 0
	the_app.push(s)


## Once, on the way into an online game: what shall the others call him? He can leave it empty.
static func ask_name(the_app: UiApp, then: Callable) -> void:
	if UiSettings.num("nicked") == 1 or str(UiSettings.values.get("nick", "")) != "" or not then.is_valid():
		if then.is_valid(): then.call()
		return
	UiSettings.put("nicked", 1)
	UiSettings.save_file()
	the_app.push(NameScreen.make(then))


# ---------------------------------------------------------------- what the player chooses
func choose(n: int) -> void:
	if app.online_with == null: UiSettings.put("join", n)
	_option = UiSettings.num("join")
	who = n
	_tell()


func let_rivals(yes: bool) -> void:
	UiSettings.put("rivals", int(yes))
	_tell()


func _tell() -> void:
	_rivals = UiSettings.num("rivals")
	if is_guest(): return
	if link == null:
		if who == NOBODY: return
		var core := app.view.game.line() if app.view.game else null
		if core == null: return
		link = NetLink.new(core)
		prepare(link, NameScreen.own())
		if app.view.game.cheevos: app.view.game.cheevos.leave_game()
	link.command("visit open %d %d" % [who, int(who == ANYONE and _rivals == 1)])
	_next = 0.0


func send_home(seat: int, for_ever := false) -> void:
	for v in others():
		if v.seat == seat and for_ever and v.who != "":
			kept().blocked.append({"who": v.who, "name": v.name})
			if kept().blocked.size() > 200: kept().blocked.pop_front()
			write()
	if link: link.command(("visit block %d" if for_ever else "visit remove %d") % seat)


# ---------------------------------------------------------------- the running game
func _process(delta: float) -> void:
	_speak()
	_next -= delta
	if _next > 0.0: return
	_next = LOOK
	var g := app.view.game
	if g != _game: _new_game(g)
	if g == null: return
	if app.online_with == null and UiSettings.num("join") != _option:         # changed in the options
		_option = UiSettings.num("join")
		who = _option
		if why_not() == "" and (link or who > NOBODY): _tell()
	if link == null:
		if who > NOBODY and app.view.st.scene in ["level", "map"] and why_not() == "": _tell()
		return
	if app.online_with == null and UiSettings.num("rivals") != _rivals: _tell()
	_look()


func _new_game(g: GameSource) -> void:
	_game = g
	seen = {}
	_afterwards.clear()
	_returned.clear()
	_waits_since = 0
	_waits_at = -10000
	_last = 0
	_had = false
	_alone_since = 0.0
	_option = UiSettings.num("join")
	link = app.online_with.link if g and app.online_with else null
	who = FRIENDS if app.online_with else once if once >= 0 else _option
	once = -1


func _look() -> void:
	var before := role()
	seen = link.status().get("visit", {})
	if on(): seen.friend = _friend()
	if seen.has("blocked_from"): _blocked_from = str(seen.blocked_from).strip_edges()
	_game.visit = seen
	_game.in_company(company())
	if role() == "seek" and app.online_with:          # the host left while he was still on his way in: the core looks for the next one
		if not _waiting(): app.push(WaitScreen.for_game(self))
		return
	if not on():
		if app.online_with == null and before == "host" and who == NOBODY: link = null
		return
	if role() == "host" and before != "host" and app.online_with: who = int(seen.get("open", FRIENDS))
	# Visit's deluxe bit describes the base rules. The expansion also sends
	# false, including when a guest catches up after a change of host.
	if is_guest() and seen.has("deluxe") and seen.state != "catching_up":
		if seen.get("newer", false):
			app.mode_now = NativeCampaign.MODE
			if app.online_with and link.images.has("newer"):
				app.online_with.settings.newer = link.images.newer
		elif seen.has("newer"):
			app.mode_now = "deluxe" if seen.deluxe else "vanilla"
			if app.online_with and app.online_with.id() == "visit":
				app.online_with.settings.erase("newer")
		elif app.online_with and CampaignPack.mode_of(app.online_with.settings) == NativeCampaign.MODE:
			app.mode_now = NativeCampaign.MODE
		elif app.mode_now != NativeCampaign.MODE:
			app.mode_now = "deluxe" if seen.deluxe else "vanilla"
	for e: Dictionary in seen.get("events", []):
		if int(e.n) > _last:
			_last = int(e.n)
			# Who gave no name is called what his figure is called, and that is known only a moment after he is in
			if e.what in ["in", "rival"] and str(e.name) in NAMELESS and DisplayServer.get_name() != "headless": get_tree().create_timer(1.2).timeout.connect(_happened.bind(e))
			else: _happened(e)
	_had = _had or company()
	_remember()
	if role() == "host":
		if company() or not _had: _alone_since = 0.0
		elif _alone_since == 0.0: _alone_since = Time.get_ticks_msec() / 1000.0
		if _waiting(): app.resume()
		return
	match str(seen.state):
		"ended":
			var words: String = seen.message
			_forget()
			app.leave_game()
			if words != "": app.push(AskScreen.tell(UiText.t(ENDS[words]) if ENDS.has(words) else words))
		"playing":
			if _waiting(): app.resume()
		_:
			if not _waiting() and _waits_long():
				if not app.stack.is_empty(): app.resume()
				app.push(WaitScreen.for_game(self))


func _waiting() -> bool: return app.stack.any(func(s: UiScreen) -> bool: return s is WaitScreen)


## The change to another host is done in a moment. Only a longer wait is worth a word.
var _waits_since := 0
var _waits_at := -10000
func _waits_long() -> bool:
	var now := Time.get_ticks_msec()
	if now - _waits_at > 1500: _waits_since = now
	_waits_at = now
	return now - _waits_since > (700 if seen.get("was_in", false) else 1500)


func _happened(e: Dictionary) -> void:
	var name := name_of(e.name, int(e.get("seat", 0)))
	if e.what == "back": _returned = [name, Time.get_ticks_msec()]
	elif e.what == "in" and not _returned.is_empty() and _returned[0] == name and Time.get_ticks_msec() - int(_returned[1]) < 15000:      # one line is enough
		_returned.clear()
		return
	match str(e.what):
		"in", "out", "rival", "back", "won", "lost": _say(UiText.t("join.said." + e.what) % name)
		"host": _afterwards = [UiText.t("join.said.host") % name, Time.get_ticks_msec() + 900]
		"mine": _afterwards = [UiText.t("join.said.mine"), Time.get_ticks_msec() + 900]
		"moved":
			if _alone_since == 0.0 or Time.get_ticks_msec() / 1000.0 - _alone_since < GOES_BACK: link.command("visit back")
			else:
				var offered := link
				var offered_code := code()
				app.push(AskScreen.ask(UiText.t("join.moved"), func() -> void:
					if link == offered and role() == "host" and code() == offered_code and seen.get("moved", false) and not company():
						link.command("visit back")))
			return
	if e.what in ["in", "rival", "back"]: UiSound.play("world")


## A line for the player as soon as the one before was read.
func tell(text: String) -> void: _say(text)


func _say(text: String) -> void:
	if _lines.size() < 4 and not text in _lines: _lines.append(text)


## One line after the other, each long enough to be read.
func _speak() -> void:
	if not _afterwards.is_empty() and Time.get_ticks_msec() > int(_afterwards[1]):      # first who left, then who goes on
		_say(_afterwards[0])
		_afterwards.clear()
	if _lines.is_empty() or app._toast_t > 0.4: return
	app.toast(_lines.pop_front(), 3.4 if _lines.is_empty() else 2.4)


## The small sign over the picture, for GameSource.connection(): signal bars with the names of the others, or that the game is open.
func _friend() -> Dictionary:
	var list := others()
	if list.is_empty():
		var words := UiText.t("join.sign.2") if int(seen.get("open", 0)) == ANYONE else UiText.t("join.sign.1") % code() if int(seen.get("open", 0)) == FRIENDS else ""
		return {"name": "", "ping": 0.0, "loss": 0.0, "message": "", "sign": words} if words != "" else {}
	var fight: Array = app.view.st.keys.get("rival", []) if app.view.st.keys.get("rival") is Array else []
	var words := ", ".join(list.map(func(o: Dictionary) -> String: return o.name))
	if fight.size() == 3 and int(fight[0]) >= 0:
		var me := int(fight[0]) >= app.view.st.me and int(fight[0]) < app.view.st.me + app.view.st.here
		words = UiText.t("join.fight.me") % int(fight[1]) if me else UiText.t("join.fight") % [name_of((seen.get("names", ["", "", "", ""]) as Array)[int(fight[0])], int(fight[0])), int(fight[1])]
	return {"name": words, "ping": list.map(func(o: Dictionary) -> float: return o.ping).max(), "loss": 0.0, "message": "", "whole": true}


# ---------------------------------------------------------------- coming back
## Written now and then while others are in the game, so that a program that ended without a goodbye finds them again.
func _remember() -> void:
	var now := Time.get_unix_time_from_system()
	var here := code() if company() else ""
	if now - _wrote < 15.0 and here == _noted: return
	_wrote = now
	_noted = here
	if str(seen.get("known", "")) != "": kept().known = str(seen.known).strip_edges()
	if here != "": kept().again = {"code": code(), "at": int(now)}
	else: kept().erase("again")
	write()


func _forget() -> void:
	_wrote = 0.0
	if kept().has("again"):
		kept().erase("again")
		write()


## The code of a game that was left without a goodbye a short time ago, "" = none
static func lost_game() -> String:
	var a: Variant = kept().get("again")
	if not a is Dictionary or absf(Time.get_unix_time_from_system() - float(a.get("at", 0))) > RETURN: return ""
	return NetNotes.find_code(str(a.get("code", "")))


## At the start of the program, once.
func ask_again() -> void:
	var c := lost_game()
	_forget()
	if c == "": return
	if app.view.game: app.view.game.set_paused(true)
	var s := AskScreen.ask(UiText.t("join.again"), func() -> void: app.quick_play(c))
	s.first = 0
	app.push(s)


## The game ends by the player's wish. The others hear it, and play on.
func closed() -> void:
	if link and on():
		link.command("visit leave")
		_forget()
	link = null
	seen = {}
	_game = null
	_lines.clear()
