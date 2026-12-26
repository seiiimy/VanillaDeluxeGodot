class_name CoreDevice
extends RefCounted
## One keyboard, controller or adapter port. value() gives 0..1 for any code of CoreNames.

const TRIGGER_ON := 0.3
const SECTOR := 0.3827   # sin(22.5 degrees): splits the stick into 8 equal directions
const STICK_FULL := 100.0    # what a GameCube stick reaches from its neutral position, about
const TRIGGER_FULL := 180.0

var id := ""             # unique while the program runs
var name := ""
var kind := CoreNames.GENERIC
var index := -1          # engine device number, or adapter port 0..3
var player := 0          # 0 = everybody, 1..4 = only this player
var can_rumble := false
var profile: CoreProfile
var source: RefCounted   # CoreInput.Engine for keyboard and pads
var raw := PackedInt32Array()   # adapter ports: the 8 numbers of NsmbAdapter.get_pads
var latched := {}        # codes pressed since the last step, so a very short press is not lost


func value(code: String) -> float:
	var p := CoreNames.parts(code)
	match p.x:
		0: return 1.0 if kind == CoreNames.KEYBOARD and source.key(p.y) else 0.0
		1: return 1.0 if button(p.y) else 0.0
		2: return maxf(axis(p.y) * p.z, 0.0)
	return 0.0


func button(n: int) -> bool:
	if kind == CoreNames.ADAPTER:
		return raw.size() == 8 and raw[1] >> n & 1 != 0
	return kind != CoreNames.KEYBOARD and source.button(index, n)


## Sticks -1..1 with y down, triggers 0..1.
func axis(n: int) -> float:
	if kind != CoreNames.ADAPTER:
		return 0.0 if kind == CoreNames.KEYBOARD else source.axis(index, n)
	if raw.size() != 8 or n > 5:
		return 0.0
	if n >= 4:
		return clampf(raw[2 + n] / TRIGGER_FULL, 0.0, 1.0)
	return clampf(raw[2 + n] / STICK_FULL, -1.0, 1.0) * (-1.0 if n % 2 == 1 else 1.0)


## Whether this counts as pressed. A stick direction needs the stick outside the deadzone and within 67.5 degrees of
## that direction, so diagonals work and a slightly crooked push to the right does not duck.
func pressed(code: String) -> bool:
	if code == "":
		return false
	if latched.has(code):
		return true
	return _down(CoreNames.parts(code))


func _down(p: Vector3i) -> bool:
	match p.x:
		0: return kind == CoreNames.KEYBOARD and source.key(p.y)
		1: return button(p.y)
		2:
			var v := maxf(axis(p.y) * p.z, 0.0)
			if p.y > 3:
				return v >= TRIGGER_ON
			var length := Vector2(axis(p.y & ~1), axis(p.y | 1)).length()
			return length >= profile.deadzone and v >= length * SECTOR
	return false


func action_pressed(action: String) -> bool:
	return pressed(profile.binding(action, 0)) or pressed(profile.binding(action, 1))


## Bits in the order of CoreNames.ACTIONS. What the engine knows of keys and pads is new only once per drawn picture, and several ask for it
## in each. steady: that is so for the source of this device. The reports of the adapter come at any time, they are always read.
var steady := false
static var fresh := 0                     # counted up by who takes in new events in the middle of a picture
var _bits := 0
var _bits_of := Vector2i(-1, -1)

func read_actions() -> int:
	if not steady or kind == CoreNames.ADAPTER: return _read_actions()
	var now := Vector2i(Engine.get_process_frames(), fresh)
	if now != _bits_of or not latched.is_empty():
		_bits = _read_actions()
		_bits_of = now if latched.is_empty() else Vector2i(-1, -1)
	return _bits


func _read_actions() -> int:
	var bits := 0
	if not latched.is_empty():
		for i in CoreNames.ACTIONS.size():
			if action_pressed(CoreNames.ACTIONS[i]):
				bits |= 1 << i
		return bits
	var l := profile.list()
	for i in range(0, l.size(), 4):
		if bits & l[i + 3] == 0 and _down(Vector3i(l[i], l[i + 1], l[i + 2])): bits |= l[i + 3]
	return bits
