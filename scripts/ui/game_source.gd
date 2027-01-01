class_name GameSource
extends RefCounted
## What the UI needs from the running game. RunnerSource does it for the real game, FakeGame for tests. The UI calls
## nothing else, and never changes the game except through touch and buttons.

const NO_TOUCH := Vector2i(-1, -1)
var expansion_roll := PackedByteArray()

var online: NetProvider           # set before start() when this is an online game
var online_file := -1             # personal slot on this PC, -1 off, -2 automatic for Quick Play
var story_path := ""              # independent offline continuation of a co-op run
var hammer_reserve: Texture2D      # lower-screen sprite from this campaign's mounted image
var visit := {}                   # what the core says about the open game, see OpenPlay. {} = it is not one
var cheevos: Cheevos              # set before start() when achievements may count in this game
var on_style := Callable()          # the key for the next style was pressed
var on_note := Callable()          # (text): something the player should be told in one line
var on_crash := Callable()        # called with the reason when the game ended by itself. What it had saved is on disk


## Starts the game with a ROM and the save of a mode. Nodes go below `host`. Returns "" or what went wrong.
func start(_mode: String, _rom_path: String, _host: Node) -> String: return ""
## The core of the running game for commands of the netcode, null = none
func line() -> Object: return null
## Somebody at another PC plays along: from now on nothing stops the time of the game.
func in_company(_yes: bool) -> void: pass
## Loads file 0 to 2 of the save, new or not, with Mario (0) or Luigi (1), and goes straight to the world map. Called right
## after start(). False when this is not possible: then the game shows its own title and file screens.
func open_file(_file: int, _player: int) -> bool: return false
## The minigames for 1 to 4 players, each with a console of his own on this PC. Called right after start().
func open_minigames(_players: int) -> bool: return false
## Mario vs. Luigi for two on this PC, each with a view of his own.
func open_versus() -> bool: return false
func is_versus() -> bool: return false
## Save states: the bytes of the whole running game, or one byte that says why not. 0 = loaded, else why not (SaveStates.WHY).
func save_state() -> PackedByteArray: return PackedByteArray([2])
func load_state(_data: PackedByteArray) -> int: return 2
## How many consoles are on this PC: more than 1 only in the minigames and in Mario vs. Luigi.
func consoles() -> int: return 1
## Upper and lower screen of one of them.
func console_screens(_player: int) -> Array[Texture2D]: return []
## Called once per drawn frame before the game steps. `pens`: where each of the 4 players touches the bottom screen (256 x 192),
## or NO_TOUCH.
## `input` is false while a menu is open or while the button that closed it is still held.
func advance(_delta: float, _pens: Array[Vector2i], _input: bool) -> void: pass
## Called once per drawn frame after the game steps.
func collect() -> void: pass
## How strong a player blows, 0 to 7, for the next steps.
func blow(_player: int, _strength: int) -> void: pass
## The bits of the cheats that are on, UiSettings.cheats().
func set_cheats(_bits: int) -> void: pass


func set_paused(_on: bool) -> void: pass
## keep_save false: the save on disk was just replaced and must not be written over.
func stop(_keep_save := true) -> void: pass
## Picture with the action: 256 x 192, or wider when the core draws more of the level. The other one is the "sub" picture.
func main_picture() -> Texture2D: return null
func sub_picture() -> Texture2D: return null
## Clouds and hills of the wide DS picture move from dot to dot as on the DS.
func whole_dots(_on: bool) -> void: pass
## The dots of the lower picture, four bytes each. Empty when they are not known.
func sub_dots() -> PackedByteArray: return PackedByteArray()
## Its size in DS pixels. The texture may have more pixels than that.
func main_size() -> Vector2:
	var t := main_picture()
	return t.get_size() if t else Vector2(256, 192)
## How many of these pixels lie left of the corner of the DS picture.
func ds_left() -> float: return 0.0
## Told by the UI: what a single picture may fill (ZERO: both are on show) and how large the main one is now, in pixels.
func fit(_room: Vector2, _now: Vector2) -> void: pass
## False while the game shows its action on the lower screen (bonus rooms). One Screen always follows the action.
func main_on_top() -> bool: return true
func state() -> Dictionary: return {}
## True while the game draws its own whole picture behind the UI (Deluxe graphics). Then the pictures above are not shown.
func draws_itself() -> bool: return false
## The 3D styles: `over` gets the pictures at a fixed place of the DS screen. only_ds: show the picture of the DS instead for now.
func show_over(_over: HudOver, _only_ds: bool) -> void: pass


## Name of the level file the players are in, for a report. "?" = not known
func place_name() -> String: return "?"
## Asks for the two DS pictures also while the game draws itself, for example to show the bottom screen.
func need_pictures(_on: bool) -> void: pass
## Number of the first player on this PC, 0 = player 1. Online the players of the first PC come first, then those of the next one.
func first_player() -> int:
	if visit.get("role", "off") in ["host", "guest"]: return maxi(0, int(visit.get("seat", 0)))
	if online == null or online.link == null: return 0
	var g: Dictionary = online.link.status().get("game", {})
	if not g.has("own"): return online.own_first()
	var n := 0
	for q: Dictionary in g.get("players", []):       # one per PC
		if int(q.place) < int(g.own): n += maxi(1, int(q.get("seats", 1)))
	return n
## Place of a player -> the colours of his clothes, as he sent them (OwnColours.tag)
func dresses() -> Dictionary:
	var out := {}
	if visit.get("role", "off") in ["host", "guest"]:
		var all: Array = visit.get("dresses", [])
		var names: Array = visit.get("names", [])
		for p in names.size(): if str(names[p]) != "": out[p] = str(all[p]) if p < all.size() else ""
	elif online and online.link:
		var g: Dictionary = online.link.status().get("game", {}); var n := 0
		var all: Array = g.get("players", []).duplicate()
		all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.place) < int(b.place))
		for q: Dictionary in all:
			for k in maxi(1, int(q.get("seats", 1))):
				if not q.get("gone", false): out[n] = str(q.get("dress", ""))
				n += 1
	return out
## How many play on this PC. In co-op all of them in one picture.
func players_here() -> int:
	if visit.get("role", "off") in ["host", "guest"]: return maxi(1, int(visit.get("count", 1)))
	return online.own_seats() if online else CoreInput.shared().party
## The other PC of an online game, for the small display: {name, ping (milliseconds), loss (0..1), message}. Of several the one with
## the worst connection. {} = offline.
func connection() -> Dictionary:
	if visit.get("role", "off") in ["host", "guest"]: return visit.get("friend", {})      # written by OpenPlay
	if online == null or online.link == null:
		return {}
	var s := online.link.status()
	var worst := {}
	for q: Dictionary in s.get("game", {}).get("players", []):       # one per PC
		if int(q.place) == int(s.game.get("own", s.get("room", {}).get("place", 0))): continue
		var one := {"name": q.name, "ping": float(q.ping), "loss": float(q.loss), "message": s.game.get("message", "")}
		if worst.is_empty() or _bars(one) < _bars(worst): worst = one
	return worst


## Number of the step that the pictures and state() belong to, while the game runs. -1: not known, or it stands still.
func turn() -> int: return -1


static func _bars(q: Dictionary) -> int:
	var n := MenuOnline.quality(q.ping, q.loss)
	return n if n > 0 else 5             # not measured yet
