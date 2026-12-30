extends Node3D
## Pipes that Mega Mario has knocked away or pushes into each other. The game draws them as flat pictures on polygons; here each one is made
## of the same parts as the pipes that stand, in its colour and with its torn end. Called by hd_scene.gd like hd_mushroom_lifts.gd:
##   step(feed, world) -> Array      after every game step: numbers of the objects that are drawn here
##   show_moment(feed, t)
## What it is stands in the object's first word (TiledPartQuadBarCreationBits): length, kind, colour. Where it is and how long it is now
## comes from the polygons.

const KIND := 0xd3
const B := HdFeed.Batch
const FULL := 25                    # kinds from here on are the same ones, for the small pipes
const LYING := 17                   # from here on they lie
const FIRST := [0, 2, 2, 0, 0, 1, 0, 2, 1, 2, 0, 2, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 0, 0]      # gPartQuadBarFirstPartKinds: 0 mouth, 1 cut straight, 2 torn
const LAST := [2, 0, 2, 0, 1, 0, 0, 1, 2, 2, 2, 0, 1, 1, 0, 0, 0, 0, 1, 0, 1, 0, 1, 0, 0]
const TONES := ["", "red", "yellow", ""]
const FLAT := 0.4                   # pressed together in depth: it flies in front of the ground and behind nobody's back
const FRONT := 17.0

var _nodes := {}                    # object -> [node, now, last, step, seen, shape]
var _of: HdWorld


func step(feed: HdFeed, world: HdWorld) -> Array:
	if world != _of:
		_of = world
		for n: Array in _nodes.values(): n[0].queue_free()
		_nodes.clear()
		for c: Chain in _chains.values(): c.node.queue_free()
		_chains.clear()
	for n: Array in _nodes.values(): n[4] = false
	var b: PackedInt32Array = feed.lists.get("d3_batch", PackedInt32Array())
	var corners := {}
	if world and world.things:
		for o in range(0, b.size(), B.SIZE):
			if b[o + B.OBJECT_KIND] != KIND or b[o + B.OBJECT] == 0: continue
			var id := b[o + B.OBJECT]
			var list: PackedVector2Array = corners.get(id, PackedVector2Array())
			for i in b[o + B.VERTICES]: list.append(Vector2((feed.lists.d3_place as PackedByteArray).decode_float(b[o] + i * 12), (feed.lists.d3_place as PackedByteArray).decode_float(b[o] + i * 12 + 4)))
			corners[id] = list
	var out := _step_chains(feed, world, b)
	for row in feed.object_count():
		var id := feed.object(row, HdFeed.Obj.ID)
		if corners.has(id) and _show(feed, row, id, corners[id]): out.append(id)
	for id: int in _nodes.keys():
		var n: Array = _nodes[id]
		n[0].visible = n[4]
		if not n[4] and feed.step - n[3] > 120:
			n[0].queue_free()
			_nodes.erase(id)
	return out


# ---------------------------------------------------------------- pipes that bend
## The upper part of a pipe that shakes somebody out (CarryingSegmentChain): the DS draws it as flat strips, one below the other, two next to
## each other. The line on which the two meet is the middle of the pipe. Round parts of the pipes that stand are laid along it.
const CHAIN := 0xca
const PART := 4.0
class Chain:
	var node := Node3D.new()
	var parts: Array[Node3D] = []       # the mouth first, then the body downwards
	var now: Array[Transform3D] = []
	var last: Array[Transform3D] = []
	var length := 0.0
	var step := -99
	var seen := true

var _chains := {}


func _step_chains(feed: HdFeed, world: HdWorld, b: PackedInt32Array) -> Array:
	var out := []
	for c: Chain in _chains.values(): c.seen = false
	var quads := {}
	if world and world.things:
		var place: PackedByteArray = feed.lists.get("d3_place", PackedByteArray())
		for o in range(0, b.size(), B.SIZE):
			if b[o + B.OBJECT_KIND] != CHAIN or b[o + B.OBJECT] == 0 or b[o + B.VERTICES] % 4: continue
			var list: PackedVector2Array = quads.get(b[o + B.OBJECT], PackedVector2Array())
			for i in b[o + B.VERTICES]: list.append(Vector2(place.decode_float(b[o] + i * 12), place.decode_float(b[o] + i * 12 + 4)))
			quads[b[o + B.OBJECT]] = list
	for id: int in quads:
		var line := middle_of(quads[id])
		if line.size() < 2: continue
		_lay(feed, id, line)
		out.append(id)
	for id: int in _chains.keys():
		var c: Chain = _chains[id]
		c.node.visible = c.seen
		if not c.seen and (feed.step - c.step > 120 or world != _of):
			c.node.queue_free()
			_chains.erase(id)
	return out


## The corners of four-cornered pieces, each lower left, lower right, upper right, upper left. The points that are the right side of one and
## the left side of another, from the lowest one on.
static func middle_of(q: PackedVector2Array) -> PackedVector2Array:
	var right := {}
	for i in q.size() / 4:
		for k in [1, 2]: right[Vector2i((q[i * 4 + k] * 4.0).round())] = q[i * 4 + k]
	var points := {}
	for i in q.size() / 4:
		for k in [0, 3]:
			var key := Vector2i((q[i * 4 + k] * 4.0).round())
			if right.has(key): points[key] = right[key]
	var left: Array = points.values()
	var out := PackedVector2Array()
	if left.is_empty(): return out
	left.sort_custom(func(a: Vector2, c: Vector2) -> bool: return a.y < c.y)
	out.append(left.pop_front())
	while not left.is_empty():                    # always the nearest next one: it can bend over
		var best := 0
		for i in left.size():
			if (left[i] as Vector2).distance_squared_to(out[-1]) < (left[best] as Vector2).distance_squared_to(out[-1]): best = i
		var next: Vector2 = left.pop_at(best)
		if next.distance_to(out[-1]) > 0.3: out.append(next)
	return out


func _lay(feed: HdFeed, id: int, line: PackedVector2Array) -> void:
	var length := 0.0
	for i in line.size() - 1: length += line[i].distance_to(line[i + 1])
	var count := maxi(1, roundi((length - HdShapes.PIPE_MOUTH) / PART))
	if not _chains.has(id):
		_chains[id] = Chain.new()
		add_child(_chains[id].node)
	var c: Chain = _chains[id]
	if c.parts.size() != count + 1:
		for p in c.parts: p.queue_free()
		c.parts.clear()
		for i in count + 1:
			var part: MeshInstance3D = _of.things._one("pipe_mouth" if i == 0 else "pipe_body")
			part.layers = HdLight.SCENERY         # the light of the pipes that stand
			c.node.add_child(part)
			c.parts.append(part)
		c.step = -99
	var laid: Array[Transform3D] = []
	var move := feed.piece_offset(false)
	var body := (length - HdShapes.PIPE_MOUTH) / count
	var into := 3.0 if _of.things._pipe_ids().has(_of.course.cells.get(below(line[0] + Vector2(move.x, move.y)), 0)) else 0.0      # on a block it stood out in front of it (3-Castle, report of 30 Dec)
	for i in count + 1:                           # each hangs from its upper end
		var high := length if i == 0 else length - HdShapes.PIPE_MOUTH - (i - 1) * body
		var long := HdShapes.PIPE_MOUTH if i == 0 else body
		var top := _along(line, high)
		var low := _along(line, high - long)
		var way := (top - low).normalized()
		var turn := way.angle() - PI / 2.0
		var bent := absf(_along(line, high - long * 0.2).angle_to_point(top) - low.angle_to_point(top))
		var grow := 1.0 if absf(turn) < 0.001 and bent < 0.001 else 1.0 + 0.9      # on the outside of the bend there would be gaps
		var stretch := Vector3(1, 1, 1) if i == 0 else Vector3(1, long * grow + (into if i == count else 0.0), 1)      # the last one reaches into the pipe below
		laid.append(Transform3D(Basis(Vector3.BACK, turn) * Basis.from_scale(stretch), Vector3(top.x + move.x, top.y + move.y, 0)))
	if feed.step != c.step:
		c.last = c.now if c.now.size() == laid.size() and feed.step - c.step < 4 else laid
		c.step = feed.step
	c.now = laid
	c.length = length
	c.seen = true


## The tile under the lower end of a pipe: its left half, for the middle lies between two of them
static func below(end: Vector2) -> Vector2i: return Vector2i(floori((end.x - 4.0) / 16.0), floori((-end.y + 4.0) / 16.0))


static func _along(line: PackedVector2Array, far: float) -> Vector2:
	for i in line.size() - 1:
		var d := line[i].distance_to(line[i + 1])
		if far <= d or i == line.size() - 2: return line[i].lerp(line[i + 1], far / maxf(d, 0.001))
		far -= d
	return line[0]


func _show(feed: HdFeed, row: int, id: int, p: PackedVector2Array) -> bool:
	var word := feed.object(row, HdFeed.Obj.PARAM)
	var kind := word >> 16 & 63
	var small := kind >= FULL
	if small: kind -= FULL
	if kind >= FIRST.size(): return false
	var lying := kind >= LYING
	var turn := feed.object(row, HdFeed.Obj.ROT_Z) / 65536.0 * TAU
	var along := Vector2.RIGHT.rotated(turn) if lying else Vector2.DOWN.rotated(turn)       # y goes up here: DOWN of Vector2 is up
	var side := along.orthogonal()
	var lo := Vector2(1e9, 1e9); var hi := -lo
	for q in p:
		var r := Vector2(q.dot(along), q.dot(side))
		lo = lo.min(r); hi = hi.max(r)
	var length := snappedf(hi.x - lo.x, 1.0)
	if length < 1.0: return false
	var middle := along * (lo.x + hi.x) * 0.5 + side * (lo.y + hi.y) * 0.5
	var shape := [kind, small, word >> 22 & 3, length]
	if not _nodes.has(id): _nodes[id] = [Node3D.new(), Transform3D(), Transform3D(), -99, true, []]; add_child(_nodes[id][0])
	var n: Array = _nodes[id]
	if n[5] != shape:
		n[5] = shape
		for c in n[0].get_children(): c.queue_free()
		var pipe: Node3D = _of.things.pipe_of(length, [FIRST[kind], LAST[kind]], "small" if small else TONES[word >> 22 & 3])
		pipe.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-length / 2.0, 0, 0)) * pipe.transform if lying else Transform3D(Basis(), Vector3(0, length / 2.0, 0)) * pipe.transform
		n[0].add_child(pipe)
		HdTheme.carry(pipe)
	var move := feed.piece_offset(false)
	var at := Transform3D(Basis(Vector3.BACK, turn) * Basis.from_scale(Vector3(1, 1, FLAT)), Vector3(middle.x + move.x, middle.y + move.y, FRONT))
	if feed.step != n[3]:
		n[2] = n[1] if feed.step - n[3] < 4 and n[1].origin.distance_to(at.origin) < 40.0 else at
		n[3] = feed.step
	n[1] = at
	n[4] = true
	return true


func show_moment(feed: HdFeed, t: float) -> void:
	for id: int in _chains:
		var c: Chain = _chains[id]
		if not c.seen: continue
		c.node.position = feed.moves.get(id, Vector3.ZERO)
		for i in c.parts.size(): c.parts[i].transform = c.last[i].interpolate_with(c.now[i], t)
	for id: int in _nodes:
		var n: Array = _nodes[id]
		if not n[4]: continue
		var at: Transform3D = n[2].interpolate_with(n[1], t)
		at.origin += feed.moves.get(id, Vector3.ZERO)
		n[0].transform = at
