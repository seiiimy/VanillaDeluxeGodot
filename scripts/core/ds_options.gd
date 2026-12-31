class_name CoreDsOptions
## The two options of the DS game itself: Sound Mode and Button Layout. They live in the game's own save (one block for the
## whole cartridge, not one per file), so the original's Options page and our menu show the same thing.
## While a game runs it is asked and told through the buttons of a step (core/platform/platform.h, start_options), so saved
## states and recordings hold. Without a game the block in the save file is read and written.

const LEVELS := [0, 2, 1]          # Surround, Stereo, Headphones as the game numbers them
const BLOCK := 17
const SIZE := 20
const VERSION := 0x30303033
const MODES := ["vanilla", "deluxe"]
const STEPS := 8                   # pictures the change is sent for

static var player: CorePlayer      # the game that runs, set by it
static var _sent := {}             # {sound, buttons} on the way to the game
static var _left := 0
enum Wish { TO_MAP = 1, SAVE = 2, AUTO_SAVE = 3 } # what our menu asks the game for, in place of the DS menu. AUTO_SAVE: as soon as the map stands still
static var _wish := 0
static var _wish_left := 0
static var _who := -1               # another character for the one who plays alone, on the map: 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad
static var _who_left := 0

static func become(who: int) -> void:
	if _playing() and not player.online:
		_who = clampi(who, 0, 3)
		_who_left = STEPS


static func ask(what: Wish) -> void:
	if _playing() and not player.online:
		_wish = what
		_wish_left = STEPS


## The map was reached: the game saves by itself. The buttons of the first player go to every PC of an online game, so all of them do the same
static func auto_save() -> void:
	if _playing() and _wish == 0:
		_wish = Wish.AUTO_SAVE
		_wish_left = STEPS


static func _playing() -> bool:
	return is_instance_valid(player) and player.is_running()


## {sound: 0 surround 1 headphones 2 stereo, buttons: 1 = B and A jump, 0 = A and X jump}
static func now(mode := "") -> Dictionary:
	if not _sent.is_empty():
		return _sent
	if _playing():
		var s: Dictionary = player.core.get_state()
		if s.has("ds_sound"):
			return {"sound": int(s.ds_sound), "buttons": int(s.ds_buttons)}
	for m: String in ([mode] if mode != "" else MODES):
		var d := SaveVault.block(SaveVault.load_save(m), BLOCK, SIZE)
		if d.size() == SIZE and d.decode_u32(0) == VERSION:
			return {"sound": clampi(d.decode_u32(8), 0, 2), "buttons": d.decode_u32(12) & 1}
	return {"sound": 0, "buttons": 1}


## False in a game with a friend: there both sides must agree, the game sets the layout itself.
static func can_change() -> bool:
	return not (_playing() and player.online)


static func change(sound: int, buttons: int) -> void:
	if not can_change():
		return
	if _playing():
		_sent = {"sound": sound, "buttons": buttons}
		_left = STEPS
	for m: String in MODES:
		if _playing() and SaveVault.path(m) == CorePlayer.save_file:
			continue               # the game writes this one itself
		var b := SaveVault.load_save(m)
		if b.size() != SaveVault.SIZE:
			b = SaveVault.blank()
		var d := SaveVault.block(b, BLOCK, SIZE)
		if d.size() != SIZE or d.decode_u32(0) != VERSION:
			d = PackedByteArray()
			d.resize(SIZE)
			d.encode_u32(0, VERSION)
		d.encode_u32(4, d.decode_u32(4) | 1)
		d.encode_u32(8, sound)
		d.encode_u32(12, buttons)
		SaveVault.put_block(b, BLOCK, d)
		SaveVault.store(m, b)


## Bits for the first pad of a step.
static func pad_bits() -> int:
	return _wish << 20 | (0 if _who < 0 else 0x400000 | _who << 23) | (0 if _sent.is_empty() else 0x10000 | int(_sent.sound) << 17 | int(_sent.buttons) << 19)


## One more picture was sent to the running game.
static func sent() -> void:
	if _wish_left > 0:
		_wish_left -= 1
		if _wish_left == 0: _wish = 0
	if _who_left > 0:
		_who_left -= 1
		if _who_left == 0: _who = -1
	if _left > 0:
		_left -= 1
		if _left == 0:
			_sent = {}


# --- As rows of a menu: Surround, Stereo, Headphones and B Jumps, A Jumps -------------------------
static func sound_row() -> int: return LEVELS.find(now().sound)
static func set_sound_row(row: int) -> void: change(LEVELS[row], now().buttons)
static func buttons_row() -> int: return 0 if now().buttons == 1 else 1
static func set_buttons_row(row: int) -> void: change(now().sound, 1 - row)
