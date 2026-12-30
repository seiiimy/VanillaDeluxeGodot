class_name NetLink
extends RefCounted
## The way from the scripts to the netcode in the core process (core/net/net_api.h). Commands and answers are text.
## `core` is anything with net_command(String) -> int and net_status() -> String: the extension's core object, or a stand-in in
## tests.

const PROTOCOL := 1
const NO_CORE := "The game program did not start. Start a level once: if that does not work either, the game says why."
const NO_GAME := "Your DS game cannot be read. Choose it again: Options, Game, Game File."

var core: Object
var images := {}  # pinned when the room opens, even if a different file is installed later
var maker := Callable()          ## makes the core at the first command, so opening a menu costs nothing. Returns it or null
var _status := {}
var _asked := -1


func _init(the_core: Object = null) -> void:
	core = the_core


func ready() -> bool:
	return core != null and core.has_method(&"net_command") or core == null and maker.is_valid()


## true = done. The reason for false is in status().error.
func command(line: String) -> bool:
	_asked = -1
	if core == null and maker.is_valid() and line != "leave":
		core = maker.call()
	return core != null and core.has_method(&"net_command") and core.net_command(line) == 0


static var no_core := ""       # why the game program did not start, in its or Windows' words


## A running game program for online play: the player's ROM, no save file. Null when it is not possible.
static func start_core(rom_path: String, images: Dictionary = {}) -> RefCounted:
	var rom := FileAccess.get_file_as_bytes(rom_path)
	var made := CoreNative.new_core() if not rom.is_empty() else null      # no DS game: nothing to start
	no_core = ""
	if rom.is_empty():
		no_core = NO_GAME
		return null
	if made == null or not made.has_method(&"net_command"):
		no_core = made.get_info().get("error", "") if made else CoreNative.why()
		return null
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA1)
	h.update(rom)
	var base_hash := h.finish().hex_encode()
	images.clear()
	var id := CampaignPack.active_id()
	if id != "":
		# A guest doesn't know the host's campaign until the room opens. Pass
		# both local images to the native host. Only their IDs go over the wire.
		var campaign := CampaignPack.mounted(rom, id)
		if not campaign.is_empty():
			var offset := rom.size()
			rom.append_array(campaign)
			rom.append_array(PackedInt32Array([offset, campaign.size(), 0x32424356]).to_byte_array())
			images.newer = id
			images.rom = campaign
	if not made.load_rom(rom):
		no_core = made.get_info().get("error", "")
		return null
	made.net_command("rom " + base_hash)
	return made


## Ends the game program, when no game took it over.
func close() -> void:
	if core and maker.is_valid():
		core.stop()
		core = null
		images.clear()


## Room, players, addresses and the running game, as net_status_json() describes them. Asked at most once per frame.
func status() -> Dictionary:
	if core == null or not core.has_method(&"net_status"):
		return {}
	if _asked != Engine.get_process_frames():
		_asked = Engine.get_process_frames()
		var text: String = core.net_status()
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_status = parsed if parsed is Dictionary else {}
	return _status


func error() -> String:
	return status().get("error", "") if core else no_core if no_core != "" else NO_CORE


func build_id() -> String:
	return "vd%d-%s" % [PROTOCOL, status().get("build", "none")]


## 32 random bytes as text, for a room
static func new_key() -> String:
	return Crypto.new().generate_random_bytes(32).hex_encode()


## Letters that every command may carry
static func clean(text: String, most := 32) -> String:
	var out := ""
	for c in text.strip_edges():
		if c.unicode_at(0) >= 32:
			out += c
	return out.left(most)
