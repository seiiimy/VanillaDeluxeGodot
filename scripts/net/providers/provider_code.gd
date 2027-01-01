class_name NetProviderCode
extends "res://scripts/net/providers/provider_direct.gd"
## Rooms with a code of six letters, without any service: the invitation and the answer of NetProviderDirect travel as encrypted notes
## through the public address book of NetNotes, and only who has the code can find and read them. From then on it is the same: the PCs
## talk to each other and to nobody else.
##
## The host's note "host" holds the invitations for all places that are free. The friend takes one, and writes his answer into the note
## "answer N" of that place. When two take the same one, the second finds it taken, reads the host's note again and takes the next.

const NOT_FOUND := 15000         # milliseconds until a code counts as wrong
const NO_WAY := 25000            # both know each other and still do not connect
const PLACES := 3
const FRESH := 300               # seconds: a host writes the time into his note again and again. An older one belongs to a room that is closed
const TAKEN := "This place is taken already."      # core/net/room.cpp

var notes: NetNotes
var known := false               # host: the note lies in the book, a friend can find the room
var _joins := ""                 # friend: the code
var _place := 0                  # friend: the place he asks for
var _tried := []
var _gone := 0                   # when the host's note did not offer his place any more
var _since := 0
var _seen := 0                   # friend: when the room was found
var _written := 0                # friend: the time in the host's note
var _taken := {}                 # host: place -> the answer that was used


func id() -> String: return "code"
func title() -> String: return UiText.t("online.way.code")
func code_length() -> int: return NetNotes.LENGTH


func invitation(_n := 1) -> String: return code


func _book() -> NetNotes:
	if notes == null:
		notes = NetNotes.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(notes)
	return notes


func leave() -> void:
	if notes and _host and known and state == State.IN_ROOM:      # nobody shall look for a room that is closed (28 Dec: a code was tried 20 minutes later)
		var last := notes
		_log(last)
		notes = null
		last.say_goodbye(code, "host", JSON.stringify({"v": 1, "free": {}, "closed": true}))
	_put_away()
	if state != State.OFF:
		link.command("soon 0")
		if _joins != "": link.command("visit leave")
	_joins = ""; _place = 0; _gone = 0; _written = 0; _tried.clear(); _taken.clear()
	known = false
	super()


func _put_away() -> void:
	if notes == null: return
	_log(notes)
	notes.stop()
	notes.queue_free()
	notes = null


func _log(n: NetNotes) -> void:
	for l in n.log_lines: print("room code: ", l)      # times and numbers only: helps with a report


static func _version() -> String: return str(ProjectSettings.get_setting("application/config/version", "")).get_slice(" ", 0)


# ---------------------------------------------------------------- host
func create_room(values := {}, public := false) -> void:
	super(values, public)
	if state == State.OFF: return
	link.command("soon 1")                       # what the own router says comes with the next note
	code = NetNotes.new_code()
	_since = Time.get_ticks_msec()
	_book()


func _host_notes() -> void:
	var free := {}
	for n in range(1, PLACES + 1 if int(link.status().get("room", {}).get("most", 2)) > 2 else 2):
		if members.any(func(m: Dictionary) -> bool: return m.id == str(n)): continue
		var text := super.invitation(n)
		if text == "": return                    # the own addresses are still being found out
		free[str(n)] = text
	if players() >= (4 if can_share() else 2): free.clear()
	_book().put(code, "host", JSON.stringify({"v": 1, "free": free, "b": _version(), "t": int(Time.get_unix_time_from_system()) / 120 * 120}))
	for n: String in free: notes.seek(code, "answer " + n, _answer.bind(n))
	known = known or notes.stored(code, "host") >= 3


func _answer(text: String, n: String) -> void:
	if _taken.get(n, "") == text: return
	_taken[n] = text
	if find_text(text) != "" and link.command("answer " + find_text(text)): answered = true


# ---------------------------------------------------------------- friend
## The same code leads into the room and into its game when that has begun already: both are looked for at once.
func join(text: String) -> void:
	var c := NetNotes.find_code(text)
	if c == "":
		_fail(UiText.t("online.code.wrong"))
		return
	if not _open("Luigi"): return                # finds out the own addresses meanwhile
	link.command("soon 1")
	_host = false
	_joins = c
	_since = Time.get_ticks_msec()
	_seen = 0
	link.command("visit code %s 1" % c)
	_book().seek(c, "host", _found)
	notes.seek(c, "answer 1", func(_t: String) -> void: pass)      # learns the way for the own answer


func _found(text: String) -> void:
	var v = JSON.parse_string(text)
	if not v is Dictionary or not v.get("free") is Dictionary or state != State.WORKING: return
	if _place > 0:                           # the place he asked for is given away: to him, then he is in the room at once, or to somebody else
		if not v.free.has(str(_place)) and _gone == 0: _gone = Time.get_ticks_msec()
		return
	if v.get("closed", false):
		_give_up("online.code.closed")
		return
	if int(v.get("v", 0)) != 1 or str(v.get("b", "")) != _version():      # known before the PCs call each other, else it looks as if a router were in the way
		_give_up("online.code.other")
		return
	_written = int(v.get("t", 0))
	var free: Array = v.free.keys().filter(func(n: String) -> bool: return not v.free[n] in _tried)
	if free.is_empty():
		if v.free.is_empty(): _give_up("online.code.full")
		return
	var n: String = free.pick_random()       # not always the first: others may type the same code right now
	_seen = Time.get_ticks_msec()
	_gone = 0
	_place = int(n)
	_tried.append(v.free[n])
	if not link.command("join-direct " + find_text(v.free[n])):
		var why := link.error()
		leave()
		_fail(why)


## Somebody else with the same code was faster: the host's note says which places are left.
func _next_place() -> void:
	var c := _joins; var before := _tried.duplicate(); var began := _since
	join(c)
	_tried = before
	_since = began + 8000 if Time.get_ticks_msec() - began < 60000 else began      # each new try gets some time


func _friend_notes() -> void:
	var now := Time.get_ticks_msec()
	var game := _running()
	if game.get("code_found", false):            # it runs already. The note of the room may still lie in the book
		if game.get("error", "") != "": _give_up({"full": "online.code.full", "version": "online.code.other", "rom": "online.code.rom"}.get(game.error, "online.code.no_way"))
		return
	if _place > 0:
		if answer() != "": notes.put(_joins, "answer %d" % _place, answer())
		if _gone > 0 and now - _gone > 2000: _next_place()
		elif now - _seen > NO_WAY: _give_up("online.code.no_way" if Time.get_unix_time_from_system() - _written < FRESH else "online.code.closed")
	elif notes.trouble() != "": _give_up("online.code.blocked")
	elif now - _since > NOT_FOUND: _give_up("online.code.none")


func _running() -> Dictionary: return link.status().get("visit", {}) if link else {}


func _give_up(why: String) -> void:
	var r := routers()
	leave()
	var own: bool = r.own in ["hard", "steps"]; var other: bool = r.friend in ["hard", "steps"]
	if why == "online.code.no_way" and (own or other):       # says whose router it is and what helps
		_fail(UiText.t("online.code.routers." + ("both" if own and other else "own" if own else "friend")) + "\n\n" + UiText.t("online.code.routers.how") + ("\n\n" + UiText.t("online.code.routers.port") % [r.port, r.home] if own else ""))
	else: _fail(UiText.t(why))


# ----------------------------------------------------------------
func start() -> void:
	link.command("visit use_code " + code)       # friends find the running game with the same letters
	super()


func poll() -> void:
	if _joins != "" and state == State.WORKING and _running().get("role", "") == "guest":        # in a game that runs
		_put_away()
		link.command("leave")
		_joins = ""
		members.clear()
		settings = {"mode": "coop"}
		state = State.PLAYING
		started.emit()
		return
	if _joins != "" and link and link.status().get("error", "") == TAKEN: _next_place()
	super()
	if notes == null or state == State.OFF: return
	if state == State.PLAYING: _put_away()
	elif _host: _host_notes()
	elif state == State.IN_ROOM:
		_put_away()
		link.command("visit leave")
	elif _joins != "": _friend_notes()


## What the host's page says while nobody is here. "" = the usual words.
func waits_for() -> String:
	if known: return ""
	return UiText.t("online.code.blocked" if notes and notes.trouble() != "" else "online.code.soon")
