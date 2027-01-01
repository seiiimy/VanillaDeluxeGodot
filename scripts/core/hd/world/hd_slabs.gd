extends Node3D
## The stone slabs that slide in towers and castles, some with spikes on their sides. The game draws each one as up to nine flat pictures (NinePartQuad)
## and up to two rows of spikes, and leaves out what is not in the picture. Here a slab is one solid body with a rim. And the platforms that move,
## wait or fall in the other levels (ThreePartQuad, up to three pictures): a light board on a row of round stones. Called by hd_scene.gd
## like hd_loose_pipes.gd:
##   step(feed, world) -> Array      after every game step: numbers of the objects that are drawn here
##   show_moment(feed, t)

const B := HdFeed.Batch
const EDGES := 0xa8                 # DamagingEdgeMover: its first word has the size with the spikes and which sides have them
const LIFTS := {0xa5: 7, 0xa6: 15, 0xa7: 15}     # VerticalMover, HorizontalMover: which bits are the width
## The platforms -> [which bits of the first word are the length, what is added, times so many tiles]; 0 bits = always so many
const BOARDS := {0xa1: [7, 1, 1], 0xa2: [15, 1, 1], 0xa3: [15, 1, 1], 0xad: [3, 1, 2], 0xae: [15, 1, 1], 0xb0: [15, 0, 1], 0xb2: [0, 4, 1], 0xb6: [0, 4, 1]}
const WHEEL := 0xaf                 # platforms around a hub (3-4, 3-A): two flat halves each, hub and arms are models and stay
const LEFT_OUT := 4                 # a kind that HdPieces leaves out
const ON_ROPES := 0xb0              # these hang on ropes and pulleys (3-2)
const SIDES := [[], ["up"], ["down"], ["up", "down"], ["right"], ["left"], ["right", "left"], []]
const T := 16.0
const STONE := Color("#96b298")     # olive on the DS; the lamps of the towers are warm
const DARK := Color("#7d8a63")
const EDGE := Color("#b2ccb6")
const LIGHT := Color("#d6f4f0")
const DEEP := 15.0
const FRONT := 7.5                  # they slide past in front of the walls

var _nodes := {}                    # object -> [node, now, last, step, seen, shape]
var _made := {}                     # shape -> Mesh
var _of: HdWorld


func step(feed: HdFeed, world: HdWorld) -> Array:
	if world != _of:
		_of = world
		for n: Array in _nodes.values(): n[0].queue_free()
		_nodes.clear()
		_made.clear()
	for n: Array in _nodes.values(): n[4] = false
	var out := []
	if world and world.look:
		var b: PackedInt32Array = feed.lists.get("d3_batch", PackedInt32Array())
		var parts := {}; var wheels := {}; var changed := false
		for o in range(0, b.size(), B.SIZE):
			var kind := b[o + B.OBJECT_KIND]
			if kind == WHEEL and b[o + B.MODEL] < 0 and b[o + B.VERTICES] >= 4:
				wheels.get_or_add(b[o + B.OBJECT], []).append_array(_quads(feed, b[o], b[o + B.VERTICES]))
				b[o + B.KIND] = LEFT_OUT; changed = true
				continue
			if kind != EDGES and not LIFTS.has(kind) and not BOARDS.has(kind) or b[o + B.OBJECT] == 0 or b[o + B.VERTICES] < 4: continue
			parts.get_or_add(b[o + B.OBJECT], []).append_array(_quads(feed, b[o], b[o + B.VERTICES]))
		if changed: feed.lists.d3_batch = b
		_rest = Vector2.ZERO
		for id: int in wheels:
			var i := 0
			for r: Rect2 in pairs_of(wheels[id]):
				_place(feed, id << 8 | 1 << 40 | i, [Vector2(r.size.x, T), ["wood"]], Transform3D(Basis(), Vector3(r.get_center().x, r.get_center().y, 14.0)))   # before the arms
				i += 1
		if not parts.is_empty():
			for row in feed.object_count():
				var id := feed.object(row, HdFeed.Obj.ID)
				if not parts.has(id): continue
				var kind := feed.object(row, HdFeed.Obj.KIND)
				var word := feed.object(row, HdFeed.Obj.PARAM)
				_rest = beyond_dots(feed.objects[row * 36 + 5], feed.objects[row * 36 + 6])
				if _board(feed, id, BOARDS[kind], word, parts[id], kind == ON_ROPES) if BOARDS.has(kind) else _show(feed, id, kind, word, parts[id]): out.append(id)
	for id: int in _nodes.keys():
		var n: Array = _nodes[id]
		n[0].visible = n[4]
		if not n[4] and feed.step - n[3] > 300:
			n[0].queue_free()
			_nodes.erase(id)
	return out


static func _quads(feed: HdFeed, from: int, corners: int) -> Array:
	var place: PackedByteArray = feed.lists.d3_place; var out := []
	for q in corners / 4:
		var c := PackedVector2Array()
		for i in 4: c.append(Vector2(place.decode_float(from + q * 48 + i * 12), place.decode_float(from + q * 48 + i * 12 + 4)))
		out.append(c)
	return out


## The platforms of a wheel out of their halves: what lies side by side at the same height is one. In the order of the first halves, as the game has them.
static func pairs_of(quads: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for q: PackedVector2Array in quads:
		var r := Rect2(q[0], Vector2.ZERO).expand(q[1]).expand(q[2]).expand(q[3])
		var at := -1
		for i in out.size(): if absf(out[i].position.y - r.position.y) < 0.6 and out[i].grow(0.6).intersects(r): at = i
		if at < 0: out.append(r)
		else: out[at] = out[at].merge(r)
	return out


## [width and height of the stone, sides with spikes]
static func shape_of(kind: int, word: int) -> Array:
	if LIFTS.has(kind): return [Vector2(maxi(2, (word & int(LIFTS[kind])) + 1), 1 << (word >> 12 & 3)) * T, []]
	var sides: Array = SIDES[word >> 24 & 7]
	var beside := int(sides.has("left")) + int(sides.has("right"))
	var above := int(sides.has("up")) + int(sides.has("down"))
	return [Vector2(maxi((word & 15) + 1, 2 + beside) - beside, maxi((word >> 4 & 15) + 1, 1 + above) - above) * T, sides]


## Where the whole slab lies when only some of its nine pictures are there: the others lie outside, on the side of the picture it is at.
## middle: of the picture. Empty = nothing of the stone is there.
static func whole(size: Vector2, parts: Array, middle: Vector2) -> Rect2:
	var there := Rect2()
	for r: Rect2 in parts:
		var wide := absf(r.size.x - T) < 0.5 or absf(r.size.x - size.x + 2.0 * T) < 0.5
		var high := absf(r.size.y - T / 2) < 0.5 or absf(r.size.y - size.y + T) < 0.5
		if wide and high: there = r if there == Rect2() else there.merge(r)      # else spikes
	if there == Rect2(): return there
	var at := there.position
	var missing := size - there.size
	if absf(missing.x - 2.0 * T) < 0.5 and there.size.x > T + 0.5: at.x -= T                # only the middle: it is wider than the picture
	elif missing.x > 0.5 and there.get_center().x < middle.x: at.x -= missing.x
	if absf(missing.y - T) < 0.5 and there.size.y > T / 2 + 0.5 and parts.all(func(r: Rect2) -> bool: return r.size.y > T / 2 + 0.5): at.y -= T / 2
	elif missing.y > 0.5 and there.get_center().y < middle.y: at.y -= missing.y
	return Rect2(at, size)


func _show(feed: HdFeed, id: int, kind: int, word: int, parts: Array) -> bool:
	var shape := shape_of(kind, word)
	var boxes := parts.map(func(q: PackedVector2Array) -> Rect2: return Rect2(q[0], Vector2.ZERO).expand(q[1]).expand(q[2]).expand(q[3]))
	var r := whole(shape[0], boxes, _middle(feed))
	if r == Rect2(): return false
	_place(feed, id, shape, Transform3D(Basis(), Vector3(r.get_center().x, r.get_center().y, FRONT)))
	return true


func _middle(feed: HdFeed) -> Vector2: return Vector2(feed.camera.x + 128.0, -feed.camera.y - 96.0)


# A platform can be turned, and it swells up when it appears.
func _board(feed: HdFeed, id: int, how: Array, word: int, parts: Array, hangs := false) -> bool:
	var at := board(maxi(2, ((word & int(how[0])) + int(how[1])) * int(how[2])) * T, parts, _middle(feed))
	if at[0] == Vector2.INF: return false
	_place(feed, id, [Vector2(at[3], T), ["wood" if hangs else "board"]], Transform3D(Basis(Vector3.BACK, at[1]).scaled(Vector3.ONE * maxf(float(at[2]), 0.01)), Vector3(at[0].x, at[0].y, 4.0)))
	return true


## [middle of the whole platform (INF = not known), its angle, its size, its length] out of the pictures that are there.
static func board(length: float, parts: Array, middle: Vector2) -> Array:
	var q: PackedVector2Array = parts[0]
	var a := q[1] - q[0]
	var b := q[2] - q[1]
	var along := a if absf(a.x) > absf(b.x) else b          # one side of a picture, the longer way to the side
	var up := b if absf(a.x) > absf(b.x) else a
	var size := up.length() / T
	if size < 0.001 or along.length() < 0.001: return [Vector2.INF, 0.0, 1.0, length]
	along = along.normalized() * signf(along.x)
	var lo := INF; var hi := -INF; var high := 0.0; var n := 0
	for p: PackedVector2Array in parts:
		for c in p:
			lo = minf(lo, c.dot(along)); hi = maxf(hi, c.dot(along)); high += c.dot(along.orthogonal()); n += 1
	var missing := length * size - (hi - lo)
	if missing > 0.6 * size:                  # its ends lie outside of the picture
		if absf(missing - 2.0 * T * size) < 0.6 and parts.size() == 1 and length > 160.0: lo -= T * size
		elif (lo + hi) / 2 < middle.dot(along): lo -= missing
	return [along * (lo + length * size / 2) + along.orthogonal() * (high / n), along.angle(), size, length]


func _place(feed: HdFeed, id: int, shape: Array, at: Transform3D) -> void:
	if not _nodes.has(id): _nodes[id] = [MeshInstance3D.new(), at, at, -99, true, []]; add_child(_nodes[id][0])
	var n: Array = _nodes[id]
	if n[5] != shape:
		n[5] = shape
		if not _made.has(shape): _made[shape] = _boards(shape[0].x) if shape[1] == ["board"] else _wood(shape[0].x) if shape[1] == ["wood"] else _mesh(shape[0], shape[1])
		n[0].mesh = _made[shape]
		HdTheme.carry(n[0])
		n[0].layers = HdLight.SCENERY
	var move := feed.piece_offset(false)
	at.origin += Vector3(move.x, move.y, 0)
	if on_dots(at.origin): at.origin += Vector3(_rest.x, _rest.y, 0)
	if feed.step != n[3]:
		n[2] = n[1] if feed.step - n[3] < 4 and (n[1] as Transform3D).origin.distance_to(at.origin) < 24.0 else at
		n[3] = feed.step
	n[1] = at
	n[4] = true


## The game draws most of these on whole dots. A platform that moves by less than one in a step trembled under the feet of whoever stood on it, who is
## drawn at his exact place (2-6, report of 29 Dec). So what was cut off is added again.
var _rest := Vector2.ZERO

## What is cut off of a place in 1/4096 dots, y down as in the game's list. The result is y up.
static func beyond_dots(x: int, y: int) -> Vector2: return Vector2(x & 0xfff, -y & 0xfff) / 4096.0
static func on_dots(p: Vector3) -> bool: return absf(p.x * 2.0 - roundf(p.x * 2.0)) < 0.01 and absf(p.y * 2.0 - roundf(p.y * 2.0)) < 0.01


func show_moment(feed: HdFeed, t: float) -> void:
	for id: int in _nodes:
		var n: Array = _nodes[id]
		if not n[4]: continue
		var at: Transform3D = (n[2] as Transform3D).interpolate_with(n[1], t)
		at.origin += feed.moves.get(id, Vector3.ZERO)
		n[0].transform = at


## The stone around 0, as the DS paints it (reports of 30 Dec: it had white pearls all around, then on its upper edge): a flat olive face with a narrow
## light edge, on top a thin pale band with a wavy lower line, at the bottom small pale teeth. All of it is flat. Steel points on some sides.
func _mesh(size: Vector2, sides: Array) -> ArrayMesh:
	var m := HdMesh.new()
	m.tint = DARK
	m.add_round_box(Vector3(size.x - 0.2, size.y - 0.2, DEEP), 0.8, 2)
	m.xf.origin = Vector3(0, 0, DEEP / 2)
	m.tint = EDGE
	m.add_plate(_corners(size - Vector2(1.6, 1.6), 0.8), 0.7, 0.3, 2)
	m.tint = STONE
	m.add_plate(_corners(size - Vector2(5.4, 4.0), 0.8), 1.1, 0.3, 2)
	m.tint = LIGHT
	m.xf.origin = Vector3(0, size.y / 2 - 0.8, 0.3)
	m.add_round_box(Vector3(size.x - 0.8, 1.6, DEEP + 0.8), 0.5, 2)
	var broad := size.x - 1.6; var count := maxi(1, roundi(broad / 8.0)); var one := broad / count
	for k in count:
		var x := -broad / 2 + (k + 0.5) * one
		var half := one / 2 + 0.3       # they lie a little in each other, no seams
		var wave := PackedVector2Array([Vector2(half, 0), Vector2(-half, 0)])
		for q in 7: wave.append(Vector2(-half * cos(PI * q / 6.0), -1.9 - 1.3 * sin(PI * q / 6.0)))
		m.tint = LIGHT
		m.xf.origin = Vector3(x, size.y / 2 - 0.9, DEEP / 2 + 0.2)
		m.add_plate(wave, 1.2, 0.3, 2)
		m.tint = EDGE.lerp(LIGHT, 0.6)
		m.xf.origin = Vector3(x, -size.y / 2 + 0.9, DEEP / 2 + 0.2)
		m.add_plate(PackedVector2Array([Vector2(one * 0.40, 0), Vector2(one * 0.36, 0.8), Vector2(one * 0.10, 2.7), Vector2(-one * 0.10, 2.7), Vector2(-one * 0.36, 0.8), Vector2(-one * 0.40, 0)]), 1.1, 0.3, 2)
	m.xf.origin = Vector3.ZERO
	var out := m.build(null, _of.look.material("block"))
	if sides.is_empty(): return out
	var s := HdMesh.new()
	for name: String in sides:
		var turn: float = {"up": 0.0, "down": PI, "left": PI / 2, "right": -PI / 2}[name]
		var upright := name in ["up", "down"]
		var long := size.x if upright else size.y
		for i in int(long / 8.0):
			for z: float in [4.0, -4.5]:
				var p := Vector3(-long / 2 + 4.0 + i * 8.0, (size.y if upright else size.x) / 2, z)
				s.xf = Transform3D(Basis(Vector3.BACK, turn), Vector3.ZERO) * Transform3D(Basis(), p)
				s.tint = Color("#eef6ff") if z > 0.0 else Color("#b4c0d0")
				s.add_lathe(PackedVector2Array([Vector2(0, 15.4), Vector2(0.5, 14.8), Vector2(3.6, 2.2), Vector2(3.8, 1.2)]), 12)
				s.tint = Color("#5c6a78")
				s.add_lathe(PackedVector2Array([Vector2(3.8, 1.2), Vector2(4.2, 0.9), Vector2(4.2, 0)]), 12)
	return s.build(out, _of.look.material("pole"))


func _wood(long: float) -> Mesh:
	var own := _of.own_shape("wood", long / T)
	return own if own else _boards(long)


# A light board, and under it round stones, a narrow and a wide one in turn.
func _boards(long: float) -> ArrayMesh:
	var m := HdMesh.new()
	m.tint = Color("#dea566")
	m.xf.origin = Vector3(0, 4.5, 0)
	m.add_round_box(Vector3(long, 7.0, 15.0), 1.5, 4)
	m.tint = Color("#63401a")
	m.xf.origin = Vector3(0, -3.0, 0)
	m.add_round_box(Vector3(long - 3.0, 8.6, 12.0), 0.8, 2)
	var pairs := maxi(1, roundi((long - 2.0) / 16.0))
	var each := (long - 2.0) / pairs
	for k in pairs * 2:
		var wide: float = each * [0.4, 0.6][k % 2]
		m.tint = [Color("#b3743a"), Color("#99602c")][k % 2]
		m.xf.origin = Vector3(-long / 2 + 1.0 + (k / 2) * each + (0.0 if k % 2 == 0 else each * 0.4) + wide / 2, -3.4, 0)
		m.add_round_box(Vector3(wide - 0.3, 9.0, 13.4), 1.9, 4)
	return m.build(null, _of.look.material("block"))


static func _corners(size: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var h := size / 2 - Vector2(r, r)
	for q in 4:
		for i in 4:
			var a := PI / 2 * q + PI / 6 * i
			out.append(Vector2([h.x, -h.x, -h.x, h.x][q], [h.y, h.y, -h.y, -h.y][q]) + Vector2(cos(a), sin(a)) * r)
	return out
