extends RefCounted
## Lifting a friend looks like in the Wii U game: its four animations for holding a player (carryP_start, _wait, _walk, _throw)
## out of the player's own files, laid over the bones of the running game before anything is drawn with them. The game says who
## lifts whom (list coop_carry). Without these files the game's own pose stays: the arms of somebody who hangs from an edge.

const Clip := preload("clip.gd")
const Library := preload("library.gd")
const ARCHIVE := "P_rcha"
const CLIPS := ["carryP_start", "carryP_wait", "carryP_walk", "carryP_throw"]
const SUITS := ["M_glide", "M_flutter", "M_run", "M_b_dash", "star_roll", "PL_spin_jump"]     # Super Acorn and Propeller Mushroom
const LIFT := 11                 # steps of carryP_start, as in core/coop/coop_player.cpp
const THROW := 22                # so long the throw is seen, then the game's own walking goes on
const MODEL := 12
const UPPER := "spin"            # chest, arms and head hang on this bone
const LEGS := 1.0 / 1.8          # hips of the DS models against those of the animations: the same for small and big
const ROOT := "skl_root"
const APART := {"arm_l1": -14.0, "arm_r1": 14.0}   # degrees the arms go further apart, and how much they stretch: past the big caps, up to the shoes
const REACH := {"arm_l2": 1.45, "arm_r2": 1.45, "wrist_l1": 1.45, "wrist_r1": 1.45}

var clips := {}                  # name -> Clip, empty until they are read
var _task := -1
const PALM := 2.2                # his wrist is so far below what he holds
var grips := {}                  # object -> how high its hands are on the DS, now and one step ago, while a movement of the Toads is laid over it

const TOADS := "KinopioAnm"      # the Toads' own movements: how they hang from a rope, duck, and are glad at the goal instead of taking a cap off
const TOAD_IN_SUIT := {2: "PLKB_", 3: "MKB_"}
var toad_clips := {}             # name of the DS movement with one of the prefixes -> Clip
var _toad_task := -1
var _toads := {}                 # object -> {turn, clip, frame, share, and the last two of the step before}


## Reads the animations on another thread, once.
func prepare(library: Library) -> void:
	if _task != -1: return
	var path := library._path("wiiu", ARCHIVE) if library.available("wiiu") else ""
	if path == "": _task = -2; return
	_task = WorkerThreadPool.add_task(func() -> void:
		var files := Library._contents(path)
		for f in files:
			var r := Library._reader(files[f])
			if r == null: continue
			var all: Dictionary = r.clips()
			var found := {}
			for n in CLIPS:
				if all.has(n): found[n] = r.clip(n, all[n])
			if found.size() < CLIPS.size(): continue
			for n: String in SUITS:
				if all.has(n): found[n] = r.clip(n, all[n])
			(func() -> void: clips = found).call_deferred())


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	if _toad_task >= 0: WorkerThreadPool.wait_for_task_completion(_toad_task)


func _prepare_toads(library: Library) -> void:
	if _toad_task != -1: return
	var path := library._path("wiiu", TOADS) if library.available("wiiu") else ""
	if path == "": _toad_task = -2; return
	_toad_task = WorkerThreadPool.add_task(func() -> void:
		var files := Library._contents(path)
		for f in files:
			var r := Library._reader(files[f])
			if r == null: continue
			var all: Dictionary = r.clips()
			var found := {}
			for n: String in all: found[n] = r.clip(n, all[n])
			(func() -> void: toad_clips = found).call_deferred())


## A Toad is moved by the game like Mario. Where the files have his own movement of that name it is laid over the bones.
## paint: column of d3_model that says who is a Toad. suits: object -> suit
func toad_moves(l: Dictionary, names: PackedStringArray, clip_id: Callable, suits: Dictionary, library: Library, paint: int) -> void:
	grips.clear()
	var m: PackedInt32Array = l.d3_model
	var f: PackedFloat32Array = l.d3_model_f
	var turn := int(l.get("state", PackedInt32Array([0]))[0])
	for k in m.size() / MODEL:
		if m[k * MODEL + paint] <= 0 or not names[k].contains("\t" + ROOT): continue
		_prepare_toads(library)
		if toad_clips.is_empty(): return
		var id := m[k * MODEL + 2]
		if _moves.has(id) and (_moves[id].share > 0.0 or _moves[id].share_last > 0.0): continue      # his suit moves him
		var s: Dictionary = _toads.get_or_add(id, {"turn": turn - 1, "clip": "", "frame": 0.0, "share": 0.0, "last": 0.0, "share_last": 0.0, "holds": false})
		if turn != s.turn:
			var a := k * 6 * 4
			var want := ""; var frame := 0.0; var holds := false
			if l.d3_anim.size() > a + 3 and l.d3_anim[a + 3] > 0 and clip_id.is_valid():
				var n: Array = clip_id.call(l.d3_anim[a + 1], l.d3_anim[a + 2])
				var called: String = n[1] if n.size() > 1 else ""
				for pre: String in [TOAD_IN_SUIT.get(suits.get(id, 0), "KB_"), "KB_"]:
					if want == "" and toad_clips.has(pre + called): want = pre + called
				holds = called.begins_with("monkey_")
				if want != "": frame = l.d3_anim_f[k * 6 * 3] / float(l.d3_anim[a + 3]) * toad_clips[want].frames
			var same: bool = want == s.clip and turn == s.turn + 1
			s.turn = turn
			s.share_last = s.share
			s.share = move_toward(s.share, 1.0 if want != "" else 0.0, BLEND)
			if want != "":
				if s.clip != want and s.share_last > 0.0: s.share = 1.0           # from one of his movements to the next
				s.last = s.frame if same else frame
				s.frame = frame
				s.clip = want
				s.holds = holds
			else: s.last = s.frame
		if s.share <= 0.0 and s.share_last <= 0.0: continue
		var legs := _legs(library, names[k].get_slice("\t", 0))
		if legs <= 0.0: continue
		var c: Clip = toad_clips[s.clip]
		var node := names[k].split("\t").slice(1)
		var first := m[k * MODEL + 6]
		if s.holds:
			var high := [-INF, -INF]
			for t in 2:
				for n: String in ["wrist_l1", "wrist_r1"]:
					if node.has(n): high[t] = maxf(high[t], l.d3_bone_f[(first + node.find(n)) * 24 + t * 12 + 10])
				# the core has made his bones smaller for the picture (kSize in core/coop/coop_toad.cpp), but the rope is where a brother has his hands
				var foot := f[k * 24 + t * 12 + 10]
				s.reach = maxf(s.get("reach", 0.0), (high[t] - foot) / (0.693 if names[k].begins_with("s") else 0.6))      # one hand is always up there, also while he swings on
				high[t] = foot + s.reach + PALM
			grips[id] = high
		else: s.reach = 0.0
		_lay(l, k, id, node, first, c, s, legs, func(_t: int) -> Basis: return Basis.IDENTITY)


# Hips of the DS model against those of the Toad's: his movements are made for his own size. 0 while it is not read
var _toad_legs := {}
func _legs(library: Library, ds: String) -> float:
	if _toad_legs.has(ds): return _toad_legs[ds]
	var toad = library._models.get(ds + "%0"); var own = library._ds_model(ds)
	if toad == null or own == null: return 0.0
	var a: int = toad.data.bone(ROOT); var b: int = own.data.bone(ROOT)
	_toad_legs[ds] = own.data.bind[b].origin.y / toad.data.bind[a].origin.y if a >= 0 and b >= 0 and toad.data.bind[a].origin.y > 0.01 else 0.0
	return _toad_legs[ds]


# Lays the movement over the bones of row k, now and one step ago. Head and cap sit on the neck. s: frame, last, share, share_last
func _lay(l: Dictionary, k: int, id: int, node: PackedStringArray, first: int, c: Clip, s: Dictionary, legs: float, stance: Callable) -> void:
	var b: PackedFloat32Array = l.d3_bone_f
	var m: PackedInt32Array = l.d3_model
	for t in 2:                       # 0 = now, 1 = one step ago
		var at := t * 12
		var share: float = s.share if t == 0 else s.share_last
		if share <= 0.0: continue
		var neck: int = (first + node.find("face_1")) * 24 + at
		var before := _read(b, neck)
		var frame: float = s.frame if t == 0 else s.last
		frame = fposmod(frame, c.frames) if c.loop else minf(frame, c.frames)
		_pose(b, l.d3_bone, first, node, at, c, frame, false, legs, 0.0, share, stance.call(t))
		if not node.has("face_1"): continue
		var change := _read(b, neck) * before.affine_inverse()
		for o in m.size() / MODEL:
			if o == k or m[o * MODEL + 2] != id: continue
			for j in m[o * MODEL + 7]:
				var x := (m[o * MODEL + 6] + j) * 24 + at
				_write(b, x, change * _read(b, x))
	l.d3_bone_f = b


## Changes d3_bone_f of everybody who lifts, holds or throws. names: the lines of d3_names.
func apply(l: Dictionary, names: PackedStringArray, clip_id: Callable) -> void:
	var who: PackedInt32Array = l.get("coop_carry", PackedInt32Array())
	if who.is_empty() or clips.is_empty(): return
	var m: PackedInt32Array = l.d3_model
	var b: PackedFloat32Array = l.d3_bone_f
	var parents: PackedInt32Array = l.d3_bone
	for i in range(0, who.size(), 7):
		if who[i + 1] != 1: continue
		var body := -1
		var others := []
		for k in m.size() / MODEL:
			if m[k * MODEL + 2] != who[i]: continue
			if names[k].contains("\t" + ROOT): body = k
			else: others.append(k)
		if body < 0: continue
		var anim := ""
		var phase := 0.0
		var a: int = body * 6 * 4
		if l.d3_anim.size() > a + 3 and l.d3_anim[a + 3] > 0:
			var id: Array = clip_id.call(l.d3_anim[a + 1], l.d3_anim[a + 2]) if clip_id.is_valid() else []
			anim = id[1] if id.size() > 1 else ""
			phase = l.d3_anim_f[body * 6 * 3] / float(l.d3_anim[a + 3])
		var pick := _pick(who, i, anim, phase)
		if pick.is_empty(): continue
		var node := names[body].split("\t").slice(1)
		var first := m[body * MODEL + 6]
		var legs := LEGS
		var reach := 0.0 if pick[0] == "carryP_throw" else clampf(who[i + 2] / float(LIFT), 0.0, 1.0)
		for t in 2:                       # 0 = now, 1 = one step ago
			var at := t * 12
			var before := _read(b, (first + node.find("face_1")) * 24 + at) if node.has("face_1") else Transform3D.IDENTITY
			_pose(b, parents, first, node, at, clips[pick[0]], maxf(pick[1] - t * pick[3], 0.0), pick[2], legs, reach)
			if not node.has("face_1"): continue
			var turn := _read(b, (first + node.find("face_1")) * 24 + at) * before.affine_inverse()
			for k: int in others:          # head and cap sit on the neck
				for j in m[k * MODEL + 7]:
					var o := (m[k * MODEL + 6] + j) * 24 + at
					_write(b, o, turn * _read(b, o))
	l.d3_bone_f = b


## Whoever opens a door a few dots beside its middle is pushed there by the game: for one to three steps he runs sideways, then turns to the door once
## more. On the DS nobody sees it, a large figure jumps about in the doorway (bonus house, report of 29 Dec). So he keeps standing with his back to
## us, as he opened it, until the game has turned him again, and goes over into its walk.
const DOOR := "door_walk"
const DOOR_LONG := 14            # steps it may take at most
const DOOR_OVER := 0.2           # share per step
var _doors := {}                 # object -> {turn, from, share, share_last, poses: {model: bones}, at}

func door_moves(l: Dictionary, names: PackedStringArray, clip_id: Callable) -> void:
	if not clip_id.is_valid(): return
	var m: PackedInt32Array = l.d3_model
	var f: PackedFloat32Array = l.d3_model_f
	var turn := int(l.get("state", PackedInt32Array([0]))[0])
	for k in m.size() / MODEL:
		var a := k * 6 * 4
		if not names[k].contains("\t" + ROOT) or l.d3_anim.size() <= a + 3 or l.d3_anim[a + 3] <= 0: continue
		var called: Array = clip_id.call(l.d3_anim[a + 1], l.d3_anim[a + 2])
		var clip: String = called[1] if called.size() > 1 else ""
		var id := m[k * MODEL + 2]
		if clip != DOOR and not _doors.has(id): continue
		var place := _read(f, k * 24)
		var s: Dictionary = _doors.get_or_add(id, {"turn": turn - 1, "from": -100, "share": 0.0, "share_last": 0.0, "poses": {}, "at": place.origin})
		if turn != s.turn:
			var kept := in_door(clip, place.basis.z, turn - int(s.from))
			s.share_last = s.share if turn == s.turn + 1 else 0.0
			s.turn = turn
			s.share = 1.0 if kept == 1 and not s.poses.is_empty() else move_toward(s.share, 0.0, DOOR_OVER) if clip == DOOR else 0.0
			if kept == 1 and turn - int(s.from) == 1 and s.share > 0.0: s.share_last = 1.0      # what was seen a step ago is the pose that is kept
			if kept == 0:
				s.from = turn
				if s.share <= 0.0:
					s.at = place.origin
					s.poses.clear()
					for o in m.size() / MODEL:
						if m[o * MODEL + 2] == id and _of_him(names[o]): s.poses[names[o]] = l.d3_bone_f.slice(m[o * MODEL + 6] * 24, (m[o * MODEL + 6] + m[o * MODEL + 7]) * 24)
			elif kept < 0 and s.share <= 0.0 and s.share_last <= 0.0:
				_doors.erase(id)
				continue
		if s.share <= 0.0 and s.share_last <= 0.0: continue
		var b: PackedFloat32Array = l.d3_bone_f
		for o in m.size() / MODEL:
			var pose: PackedFloat32Array = s.poses.get(names[o], PackedFloat32Array()) if m[o * MODEL + 2] == id else PackedFloat32Array()
			if pose.size() != m[o * MODEL + 7] * 24: continue
			for t in 2:
				var share: float = s.share if t == 0 else s.share_last
				if share <= 0.0: continue
				var by: Vector3 = _read(f, k * 24 + t * 12).origin - s.at
				for j in m[o * MODEL + 7]:
					var x := (m[o * MODEL + 6] + j) * 24 + t * 12
					var own := _read(pose, j * 24).translated(by)
					_write(b, x, own if share >= 1.0 else _read(b, x).interpolate_with(own, share))
		l.d3_bone_f = b


# The door is a model of the same object: it stays where it is
static func _of_him(row: String) -> bool:
	var n := row.get_slice("\t", 0)
	return row.contains("\t" + ROOT) or n.contains("_head") or n.ends_with("_cap") or n == "mario_shell"


## 0: he stands with his back to us in the door. 1: he did a moment ago, and the game moves him about. -1: neither. since: steps since the last 0
static func in_door(clip: String, looks: Vector3, since: int) -> int:
	if clip == DOOR and absf(atan2(looks.x, looks.z)) > 3.1: return 0
	return 1 if since > 0 and since <= DOOR_LONG and clip in [DOOR, "run", "walk", "wait"] else -1


# What a player in a suit does (core/deluxe/deluxe.h, ExtraMove) -> the original's animation. The drill is the one of the DS.
enum Move { NONE, FLY, FLOAT, DRILL, GLIDE, PUSH, ROLL, SAIL, CLING }
const SUIT_CLIPS := {Move.FLY: "PL_spin_jump", Move.FLOAT: "PL_spin_jump", Move.GLIDE: "M_glide", Move.PUSH: "M_glide", Move.ROLL: "star_roll", Move.SAIL: "M_flutter"}
const SUIT_RUNS := {"run": "M_run", "b_dash": "M_b_dash", "b_dash2": "M_b_dash"}       # the acorn runs with the skin open
const LEAN := 50.0               # degrees the acorn leans forward at full speed, and pixels per step of that
const LEAN_AT := 3.0
const LEAN_STEP := 1.6           # degrees per step
const ROLL_FROM := 8.3           # picture in which he sits upright. One turn from there, then he stays like that
const ROLL_TURN := 10.0
const BLEND := 0.25              # share per step

var _moves := {}                 # object -> {turn, clip, frame, share, lean, and the last three of the step before}


## The movements of the suits, out of the player's own files, one picture of the animation per step as in the original.
## suits: object -> suit (2 propeller, 3 acorn).
func suit_moves(l: Dictionary, names: PackedStringArray, clip_id: Callable, suits: Dictionary) -> void:
	if not clips.has("M_glide"): return
	var moves := {}
	var rows: PackedInt32Array = l.get("deluxe", PackedInt32Array())
	for i in range(0, rows.size() - 2, 3):
		if rows[i] == 3: moves[rows[i + 1]] = [rows[i + 2] & 15, rows[i + 2] >> 8]
	var m: PackedInt32Array = l.d3_model
	var f: PackedFloat32Array = l.d3_model_f
	var turn := int(l.get("state", PackedInt32Array([0]))[0])
	for k in m.size() / MODEL:
		var id := m[k * MODEL + 2]
		var suit: int = suits.get(id, 0)
		if suit < 2 or not names[k].contains("\t" + ROOT): continue
		var s: Dictionary = _moves.get_or_add(id, {"turn": turn - 1, "clip": "M_glide", "frame": 0.0, "share": 0.0, "lean": 0.0, "last": 0.0, "share_last": 0.0, "lean_last": 0.0})
		if turn != s.turn:
			var move: Array = moves.get(id, [Move.NONE, 0])
			var want: String = SUIT_CLIPS.get(move[0], "")
			var frame := float(move[1]) + (100.0 if move[0] == Move.FLOAT else 0.0)      # goes on where the flight up ended
			if move[0] == Move.ROLL: frame = ROLL_FROM + minf(frame, ROLL_TURN)
			if want == "" and suit == 3 and move[0] == Move.NONE:
				var a := k * 6 * 4
				if l.d3_anim.size() > a + 3 and l.d3_anim[a + 3] > 0 and clip_id.is_valid():
					var n: Array = clip_id.call(l.d3_anim[a + 1], l.d3_anim[a + 2])
					want = SUIT_RUNS.get(n[1] if n.size() > 1 else "", "")
					if clips.has(want): frame = l.d3_anim_f[k * 6 * 3] / float(l.d3_anim[a + 3]) * clips[want].frames
			if not clips.has(want): want = ""
			var same: bool = want == s.clip and turn == s.turn + 1
			s.turn = turn
			s.share_last = s.share; s.lean_last = s.lean
			s.share = move_toward(s.share, 1.0 if want != "" else 0.0, BLEND)
			if want != "":
				s.last = s.frame if same else frame
				s.frame = frame
				s.clip = want
			else: s.last = s.frame
			var fast := absf(f[k * 24 + 9] - f[k * 24 + 21])
			var lean := LEAN * minf(fast / LEAN_AT, 1.0) if move[0] in [Move.GLIDE, Move.PUSH] else 0.0
			s.lean = move_toward(s.lean, lean, LEAN_STEP if lean > 0.0 else LEAN_STEP * 4.0)
		if s.share <= 0.0 and s.share_last <= 0.0: continue
		_lay(l, k, id, names[k].split("\t").slice(1), m[k * MODEL + 6], clips[s.clip], s, LEGS, func(t: int) -> Basis:
			return _stance(suit, s.clip, _read(f, k * 24 + t * 12).basis, s.lean if t == 0 else s.lean_last))


# How the acorn of the original stands in the air, compared picture by picture: turned this much from the viewer to the side, leaning
# forward that way, and its animation turns the chest a little (TURNED) to the viewer, to the left just like to the right.
const SIDE := 66.0
const TURNED := 20.0
func _stance(suit: int, clip: String, place: Basis, lean: float) -> Basis:
	if suit != 3 or clip in SUIT_RUNS.values(): return Basis.IDENTITY
	var looks := rad_to_deg(atan2(place.z.x, place.z.z))
	var right := looks >= 0.0
	var out := Basis(Vector3.UP, deg_to_rad((SIDE if right else -SIDE) - looks)) * Basis(Vector3.RIGHT, deg_to_rad(lean))
	return out if right or not clip.begins_with("M_") else out * Basis(Vector3.UP, deg_to_rad(TURNED * 2.0))


# [clip, frame, only the upper body, frames per step]
func _pick(who: PackedInt32Array, i: int, anim: String, phase: float) -> Array:
	var lift := who[i + 2]; var letting := who[i + 3]
	if letting >= 0:
		return ["carryP_throw", float(letting) + 2.0, false, 1.0] if letting <= THROW and anim.contains("throw") else []
	if lift < LIFT: return ["carryP_start", float(lift), false, 1.0]
	var idle := fmod(float(lift - LIFT), float(clips["carryP_wait"].frames))
	if who[i + 4] == 0 or who[i + 6] != 0: return ["carryP_wait", idle, true, 1.0]    # in the air and ducking: only the arms
	if absi(who[i + 5]) > 0x200:
		var n := float(clips["carryP_walk"].frames)
		return ["carryP_walk", phase * n, false, n / 24.0]
	return ["carryP_wait", idle, false, 1.0]


func _pose(b: PackedFloat32Array, parents: PackedInt32Array, first: int, node: PackedStringArray, at: int, c: Clip, frame: float, upper: bool, legs: float, reach: float, share := 1.0, stance := Basis.IDENTITY) -> void:
	var was: Array[Transform3D] = []
	for i in node.size(): was.append(_read(b, (first + i) * 24 + at))
	var now := was.duplicate()
	var moved := {}
	for i in node.size():
		var p := parents[(first + i) * 3]

		if p < 0 or p >= node.size() or p == i: continue
		var n := node[i]
		var own := was[p].affine_inverse() * was[i]
		var game := own
		var mine: bool = c.bones.has(n) and (not upper or n == UPPER or moved.has(p))
		if mine:
			var v: Array = c.bones[n]
			var turn := Vector3(deg_to_rad(Clip.sample(v[3], frame)), deg_to_rad(Clip.sample(v[4], frame)), deg_to_rad(Clip.sample(v[5], frame)))
			own = Transform3D(Basis.from_euler(turn, EULER_ORDER_ZYX), own.origin)
			if APART.has(n): own.basis = Basis(Vector3.UP, deg_to_rad(APART[n] * reach)) * own.basis
			if REACH.has(n): own.origin *= lerpf(1.0, REACH[n], reach)
			if n == ROOT: own.origin = Vector3(Clip.sample(v[6], frame), Clip.sample(v[7], frame), Clip.sample(v[8], frame)) * legs
			if n == ROOT: own.basis = stance * own.basis
			if share < 1.0: own = Transform3D(game.basis.orthonormalized().slerp(own.basis.orthonormalized(), share), game.origin.lerp(own.origin, share))
		if mine or moved.has(p):
			now[i] = now[p] * own
			moved[i] = true
			_write(b, (first + i) * 24 + at, now[i])


static func _read(b: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(Vector3(b[o], b[o + 1], b[o + 2]), Vector3(b[o + 3], b[o + 4], b[o + 5]), Vector3(b[o + 6], b[o + 7], b[o + 8]), Vector3(b[o + 9], b[o + 10], b[o + 11]))


static func _write(b: PackedFloat32Array, o: int, t: Transform3D) -> void:
	for k in 3:
		b[o + k] = t.basis.x[k]
		b[o + 3 + k] = t.basis.y[k]
		b[o + 6 + k] = t.basis.z[k]
		b[o + 9 + k] = t.origin[k]
