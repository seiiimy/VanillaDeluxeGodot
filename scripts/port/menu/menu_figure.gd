class_name MenuFigure
extends Node3D
## Mario, Luigi or a Toad for the menus, out of the player's Wii U files (a Toad also out of OwnToads), standing as in the game: his bones take their places from the waiting
## movement of the DS figure, exactly as LivePose does it in a level.
##
##   MenuFigure.make(who, look)      look: which Toad, see PlayerLook. null while the files are still being read, or when there is no such figure
##   show_at(frame)            frame of the DS movement, 60 in a second

const Library := preload("res://scripts/core/hd/wii/library.gd")
const LivePose := preload("res://scripts/core/hd/wii/live_pose.gd")
const HEAD := 1.8                  # heads were made in the size of their body, see players.gd
const TOAD := 0.6                  # the body of a Toad against that of a brother, as in core/coop/coop_toad.cpp

static var _lib: RefCounted

var _body: LivePose
var _head: LivePose
var _world: Callable
var _frames := 1.0
var _neck := 0
var _size := 1.0


static func there(look := 0) -> bool: return WiiUFiles.root() != "" or look > 0 and OwnToads.zip() != ""


static func make(who: int, look := 0) -> MenuFigure:
	if not there(look): return null
	if _lib == null: _lib = Library.new()
	var name: String = ["mario", "luigi"][who]
	var ready_now := true
	var toad := "%0" if look > 0 else ""
	for part: String in [name + "_model" + toad, name + "_head_cap" + toad]:
		if not _lib.is_ready(part):
			_lib.prepare(part)
			ready_now = false
	if not ready_now: return null
	var ds = _lib._ds_model(name + "_model")
	var top = _lib._ds_model(name + "_head_cap")
	for part: String in [name + "_model" + toad, name + "_head_cap" + toad]:
		if _lib._models.get(part) == null or _lib._models[part].data.source != "wiiu": return null
	var wait := "wait" if who == 0 else "L_wait"
	if ds == null or top == null or not ds.clips().has(wait) or ds.data.bone("face_1") < 0: return null
	var f := MenuFigure.new()
	var clip = ds.clip(wait, ds.clips()[wait])
	f._world = clip.world
	f._frames = maxf(1.0, clip.frames)
	f._neck = ds.data.bone("face_1")
	f._body = LivePose.new()
	f._body.setup(_lib._models[name + "_model" + toad], ds.data, false)
	f._head = LivePose.new()
	f._head.setup(_lib._models[name + "_head_cap" + toad], top.data, true, HEAD)
	if look > 0:
		f._size = TOAD
		f._head.own_root = true
		var worn: Array = Library.Table.TOAD[0]
		f._body.picture("mat_player_body", worn[4] % (3 if look == 1 else 0))
		f._head.picture("mat_player_hat", worn[5] % (3 if look == 1 else 0))
	else:
		# In a level a figure has the hips of the DS figure, and Luigi's legs are longer: all of him shrinks. Here nothing depends on that, and he
		# is as tall beside Mario as in his own game (Seimy, 28 Dec: he looks odd in the room)
		f._size = f._body.size / HEAD
		f._head.hide_part("mat_player_hat", false)
		f._head.hide_part("mat_player_hair", true)
	for part: LivePose in [f._body, f._head]:
		f.add_child(part)
		OwnColours.put_on(part, who if look == 0 else -1, part == f._head)
	f.show_at(0.0)
	return f


## Nothing more to wait for: make() gives a figure now, or never.
static func is_ready(who: int, look := 0) -> bool:
	if _lib == null: return false
	var toad := "%0" if look > 0 else ""
	for part: String in ["_model", "_head_cap"]:
		if not _lib.is_ready(["mario", "luigi"][who] + part + toad): return false
	return true


static func failed(who: int) -> bool:
	var name: String = ["mario", "luigi"][who] + "_model"
	return not there() or _lib != null and _lib._models.has(name) and _lib._models[name] == null


func show_at(frame: float) -> void:
	var places: Array = _world.call(fposmod(frame, _frames)).map(func(t: Transform3D) -> Transform3D: return t.scaled(Vector3.ONE * _size))
	_body.pose(_list(places), 0, Vector3.ZERO, Vector3.ZERO)
	_body.moment(1.0)
	_head.pose(_list([(places[_neck] as Transform3D).scaled_local(Vector3.ONE / _size)]), 0, _body.neck_shift[0], _body.neck_shift[1])
	_head.moment(1.0)


## As the game's list has them: 24 numbers for each bone, now and one step ago.
static func _list(places: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for t: Transform3D in places:
		for twice in 2: out.append_array([t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z])
	return out
