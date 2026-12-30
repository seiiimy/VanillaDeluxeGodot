class_name DiscordStatus
extends Node
## What friends see on Discord: the world and the level, who plays, and with whom. It talks only to the Discord program on this PC
## (core/ext/discord_pipe.cpp), never to the internet, and only while the option is on. Nothing happens on a PC without Discord.
##
## The host of a room with a code also offers "Join" there: the friend's game gets the code and enters the room.
## The number of the application is in scripts/net/online.cfg. Without one all of this is off and the option is not shown.

const Config := preload("res://scripts/net/net_config.gd")
const AGAIN := 15.0              # seconds until Discord is looked for again
const REFUSED := 300.0
const PAUSE := 4.0               # Discord takes at most five changes in 20 seconds
const LONGEST := 128             # letters of a line

enum Op { HELLO, FRAME, CLOSE, PING, PONG }

static var first := 0            # tests use a stand-in with another number

var app: UiApp
var pipe: Object = null          # tests bring their own
var open := false
var greeted := false             # Discord said hello
var shown := ""                  # the last status that was sent
var trouble := ""

var _wait := 1.0
var _since_sent := PAUSE
var _look := 0.0
var _bytes := PackedByteArray()
var _number := 0
var _began := 0                  # unix time in milliseconds
var _where := ""                 # the last level or map
var _left := 0                   # when it was left: between two places the game is nowhere for a moment


static func app_id() -> String:
	var id: String = Config.discord_id()
	return id if id != "" and id.is_valid_int() else ""


## Tests run without sound: they must not show up on the Discord of whoever starts them.
static func can() -> bool: return app_id() != "" and OS.get_environment("VD_MUTE") == "" and CoreNative.available() and ClassDB.class_exists(&"NsmbDiscord")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_began = int(Time.get_unix_time_from_system() * 1000.0)


func _exit_tree() -> void: stop()


func stop() -> void:
	if open and greeted: _send(Op.FRAME, {"cmd": "SET_ACTIVITY", "nonce": "end", "args": {"pid": OS.get_process_id(), "activity": null}})
	if pipe and open: pipe.close()
	open = false; greeted = false; shown = ""; _where = ""
	_bytes.clear()


func _process(delta: float) -> void:
	if UiSettings.num("discord") == 0 or pipe == null and app_id() == "":
		if open: stop()
		return
	_wait -= delta
	_since_sent += delta
	_look -= delta
	if not open:
		if _wait > 0.0: return
		_wait = AGAIN
		if pipe == null and can(): pipe = ClassDB.instantiate(&"NsmbDiscord")
		if pipe == null: return
		if not pipe.open(first): return
		open = true
		_bytes.clear()
		if not _send(Op.HELLO, {"v": 1, "client_id": app_id()}): return _lost()
	if _look > 0.0: return
	_look = 0.25
	_hear()
	if greeted and _since_sent >= PAUSE:
		var now := activity()
		var text := JSON.stringify(now)
		if text == shown: return
		_number += 1
		if not _send(Op.FRAME, {"cmd": "SET_ACTIVITY", "nonce": str(_number), "args": {"pid": OS.get_process_id(), "activity": now}}): return _lost()
		shown = text
		_since_sent = 0.0


func _lost(pause := AGAIN) -> void:
	if pipe: pipe.close()
	open = false; greeted = false; shown = ""
	_wait = pause


func _send(op: int, what: Dictionary) -> bool:
	var body := JSON.stringify(what).to_utf8_buffer()
	var d := PackedByteArray(); d.resize(8)
	d.encode_u32(0, op); d.encode_u32(4, body.size())
	return pipe.write(d + body)


func _hear() -> void:
	_bytes.append_array(pipe.read())
	while _bytes.size() >= 8:
		var op := _bytes.decode_u32(0); var size := _bytes.decode_u32(4)
		if size > 65536: return _lost()
		if _bytes.size() < 8 + size: return
		var body := _bytes.slice(8, 8 + size)
		_bytes = _bytes.slice(8 + size)
		if op == Op.PING:
			var d := PackedByteArray(); d.resize(8)
			d.encode_u32(0, Op.PONG); d.encode_u32(4, size)
			pipe.write(d + body)
			continue
		var m = JSON.parse_string(body.get_string_from_utf8())
		if op == Op.CLOSE:
			trouble = str(m.get("message", "")) if m is Dictionary else ""
			print("Discord closed the connection: ", trouble)
			return _lost(REFUSED)
		if op != Op.FRAME or not m is Dictionary: continue
		match m.get("evt"):
			"READY":
				greeted = true
				if OS.has_feature("template"): pipe.register(app_id().to_ascii_buffer())      # so that Join there can start the game
				_send(Op.FRAME, {"cmd": "SUBSCRIBE", "evt": "ACTIVITY_JOIN", "nonce": "join", "args": {}})
				print("Discord status is on")
			"ACTIVITY_JOIN":
				# It comes from somebody else's PC: only what is a code of ours is used
				var code := NetNotes.find_code(str((m.get("data") if m.get("data") is Dictionary else {}).get("secret", "")).left(20))
				if code != "": app.join_room(code)


# ---------------------------------------------------------------- what is shown
func activity() -> Dictionary:
	var st: GameState = app.view.st if app.view.game else null
	var out := {"details": "In the menus", "timestamps": {"start": _began}, "instance": false}
	var p: NetProvider = app.online_with if app.online_with else app.room()
	var together := players(st)
	if st:
		out.details = place(st)
		if app.mode_now == "deluxe": out.details += ", Deluxe"
		if st.battle.is_empty() and together.size() == 1 and out.details.begins_with("World"): out.state = "Playing as " + together[0]
		elif together.size() > 1 and out.details.begins_with("World"): out.state = "%d players: %s" % [together.size(), ", ".join(together)]
	if p and p.members.size() > 0:
		var others: Array[String] = []
		for m in p.members: if not m.me: others.append(MenuOnline.short(m.name))
		if others.is_empty(): out.state = "Waiting for friends"
		else:
			var with := "Online with " + (others[0] if others.size() == 1 else ", ".join(others.slice(0, -1)) + " and " + others[-1])
			out.state = with
			if together.size() > 1: out.details += ": " + ", ".join(together)
		if app.online_with == null: out.details = "In a room"
		var most := 4 if p.can_share() else 2
		var code := p.code if p.code_length() > 0 else ""
		if code != "" or others.size() > 0:
			out.party = {"id": "vd-" + (code + "party").sha256_text().left(24), "size": [clampi(p.players(), 1, most), most]}
		if code != "" and p.is_host() and app.online_with == null and p.players() < most: out.secrets = {"join": code}
	var open := app.open_play
	if open.on():                        # others come and go while the game runs
		var here: Array[String] = []
		for o in open.others(): here.append(o.name)
		if not here.is_empty(): out.state = "Online with " + (here[0] if here.size() == 1 else ", ".join(here.slice(0, -1)) + " and " + here[-1])
		if open.code() != "" and (open.company() or int(open.seen.get("open", 0)) > 0):
			out.party = {"id": "vd-" + (open.code() + "party").sha256_text().left(24), "size": [clampi(together.size(), 1, 4), 4]}
			if open.role() == "host" and int(open.seen.get("open", 0)) > 0 and int(open.seen.get("free", 0)) > 0 and open.seen.get("code_known", false): out.secrets = {"join": open.code()}
	for k in ["details", "state"]:
		if out.has(k): out[k] = (out[k] as String).left(LONGEST)
	return out


## "World 1-3", "World 1, map", "Minigames", "Mario vs. Luigi"
func place(st: GameState) -> String:
	if not st.battle.is_empty(): return "Mario vs. Luigi"
	if app.view.game.is_versus() or app.playing_minigames(): return "Mario vs. Luigi" if app.view.game.is_versus() else "Minigames"
	match st.scene:
		"level": _where = app.view.hud.level_name() if st.node > 0 else "World %d" % st.world
		"map": _where = "World %d, map" % st.world
		_:
			if _left == 0: _left = Time.get_ticks_msec()
			return _where if _where != "" and Time.get_ticks_msec() - _left < 12000 else "Title screen"
	_left = 0
	return _where


## Who plays, by the names of the characters
static func players(st: GameState) -> Array[String]:
	var out: Array[String] = []
	if st == null: return out
	if st.together > 1 and st.battle.is_empty(): out.assign(["Mario", "Luigi", "Yellow Toad", "Blue Toad"].slice(0, st.together))
	else: out.append(["Mario", "Luigi"][clampi(st.character, 0, 1)])
	return out
