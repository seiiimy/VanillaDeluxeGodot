extends Node3D
## The clouds one walks on in the bonus rooms and in World 7 (CloudPlatform). The game draws each one as a strip of pictures whose upper edge
## is a curve: it sinks in where somebody stands. Here it is a round body along that curve, and the puffs on it sink in with it.
## Called by hd_scene.gd like hd_loose_pipes.gd:
##   step(feed, world) -> Array      after every game step: numbers of the objects that are drawn here
##   show_moment(feed, t)

const KIND := 0xc9
const B := HdFeed.Batch
const LAYER := 3.0                  # where its middle lies
const WHITE := Color("#ffffff")
const LOW := Color("#a9d2f2")
const EDGE := Color("#8fc4e8")      # a fine line where one can stand, as on the DS: white on white could not be seen
## The body from its back over the top to its lower front: [below the edge, depth, which way it looks]
const ROUND := [[0.6, -7.0, Vector2(1.0, -0.2)], [0.0, -2.0, Vector2(1, 0)], [0.0, 2.5, Vector2(1, 0.05)], [0.5, 5.0, Vector2(0.9, 0.45)], [0.7, 5.2, Vector2(0.9, 0.45)], [1.2, 5.9, Vector2(0.85, 0.5)], [2.6, 7.4, Vector2(0.55, 0.85)],
	[6.0, 8.4, Vector2(0.1, 1)], [11.0, 8.0, Vector2(-0.25, 1)], [17.0, 5.5, Vector2(-0.7, 0.7)], [20.0, 1.0, Vector2(-1, 0.1)]]

const STEP := 6.0            # dots between two columns
static var _below := PackedFloat32Array(ROUND.map(func(r: Array) -> float: return r[0]))
static var _deep := PackedFloat32Array(ROUND.map(func(r: Array) -> float: return r[1]))
static var _out := PackedVector2Array(ROUND.map(func(r: Array) -> Vector2: return (r[2] as Vector2).normalized()))

var _clouds := {}                   # object -> {node, body, puffs: [node, x, below, ...], line, step, seen}
var _ball: ArrayMesh
var _paint: Material
var _of: HdWorld


func step(feed: HdFeed, world: HdWorld) -> Array:
	if world != _of:
		_of = world
		_ball = null
		_paint = null
		for c: Dictionary in _clouds.values(): c.node.queue_free()
		_clouds.clear()
	var lines := {}
	if world and world.look:
		var b: PackedInt32Array = feed.lists.get("d3_batch", PackedInt32Array())
		for o in range(0, b.size(), B.SIZE):
			if b[o + B.OBJECT_KIND] != KIND or b[o + B.OBJECT] == 0: continue
			var place: PackedByteArray = feed.lists.d3_place
			var line: Dictionary = lines.get_or_add(b[o + B.OBJECT], {})
			for i in b[o + B.VERTICES]:
				var x := snappedf(place.decode_float(b[o] + i * 12), 0.25)
				var y := place.decode_float(b[o] + i * 12 + 4)
				line[x] = maxf(line.get(x, -INF), y)
	var out := []
	var move := feed.piece_offset(false)
	var whole := {}
	if not lines.is_empty():
		for row in feed.object_count():
			var id := feed.object(row, HdFeed.Obj.ID)
			if lines.has(id): whole[id] = [feed.object(row, HdFeed.Obj.X) / 4096.0, feed.object(row, HdFeed.Obj.PARAM)]
	for id: int in lines:
		var line := PackedVector2Array()
		var at: Array = lines[id].keys()
		at.sort()
		for x: float in at: line.append(Vector2(x + move.x, lines[id][x] + move.y))
		if line.size() < 2 or line[-1].x - line[0].x < 8.0: continue
		var ends := Vector2(line[0].x, line[-1].x)
		if whole.has(id): ends = extent(whole[id][0], whole[id][1], ends, feed.ring * 16.0)
		_show(feed, id, line, ends)
		out.append(id)
	for id: int in _clouds.keys():
		var c: Dictionary = _clouds[id]
		c.node.visible = c.step == feed.step
		if feed.step - c.step > 300:
			c.node.queue_free()
			_clouds.erase(id)
	return out


## The game cuts the strip off at the edge of the picture. How long the cloud really is follows from its first word. x: where the object stands, always
## so far to the right of the left end, whatever its length. Taken for the end itself, the floor lay over the gap of the bonus room of 1-1 as soon as its
## left end was outside (1 Jan 2027). ring: width of a level without ends
const TO_THE_LEFT := 272.0           # kindRow->mPosOffsetX, and mViewBounds of CloudPlatform
static func extent(x: float, word: int, seen: Vector2, ring: float) -> Vector2:
	x -= TO_THE_LEFT
	var long := ((word & 15) + 1) * 32.0 + 32.0
	if ring > 0.0: x += roundf((seen.x + seen.y - 2.0 * x - long) / 2.0 / ring) * ring
	if seen.x < x - 2.0 or seen.y > x + long + 2.0: return seen      # not what we think it is
	return Vector2(x, x + long)


func _show(feed: HdFeed, id: int, line: PackedVector2Array, ends: Vector2) -> void:
	var c: Dictionary = _clouds.get(id, {})
	if c.is_empty():
		c = {"node": Node3D.new(), "body": MeshInstance3D.new(), "puffs": [], "line": PackedVector2Array(), "ends": Vector2.ZERO}
		c.body.layers = HdLight.SCENERY
		c.body.material_override = _soft()
		c.node.add_child(c.body)
		add_child(c.node)
		_clouds[id] = c
	c.step = feed.step
	if c.line == line: return
	c.line = line
	var high := heights(line, ends)
	_body(c, high, ends)
	if c.ends != ends:
		c.ends = ends
		for p: Array in c.puffs: p[0].queue_free()
		c.puffs = _puffs(ends)
		for p: Array in c.puffs: c.node.add_child(p[0])
	for p: Array in c.puffs: p[0].position.y = high[clampi(roundi((p[1] - ends.x) / STEP), 0, high.size() - 1)] - p[2]


func show_moment(feed: HdFeed, _t: float) -> void:
	for id: int in _clouds: _clouds[id].node.position = feed.moves.get(id, Vector3.ZERO)


## How high the edge is at every STEP from its left end on.
static func heights(line: PackedVector2Array, ends: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := ceili((ends.y - ends.x) / STEP) + 1
	out.resize(count)
	var i := 0
	for k in count:
		var x := ends.x + k * STEP
		while i < line.size() - 2 and line[i + 1].x < x: i += 1
		out[k] = lerpf(line[i].y, line[i + 1].y, clampf((x - line[i].x) / maxf(line[i + 1].x - line[i].x, 0.001), 0.0, 1.0))
	return out


func _soft() -> Material:
	if _paint == null:
		_paint = _of.look.material("matte").duplicate()
		_paint.set_shader_parameter("grain", 0.03)
	return _paint


# While somebody walks on it this runs in every step: only places and directions are new then.
func _body(c: Dictionary, high: PackedFloat32Array, ends: Vector2) -> void:
	var rows := ROUND.size()
	var count := high.size()
	if c.get("shape") != ends:
		c.shape = ends
		c.high = PackedFloat32Array()
		var m := HdMesh.new()
		for i in count:
			for r: Array in ROUND: m.vert(Vector3.ZERO, Vector3.UP, Vector2.ZERO, EDGE if r[0] < 0.8 else WHITE.lerp(LOW, clampf((r[0] - 2.0) / 16.0, 0.0, 1.0)))
		m.grid(0, count, rows, true)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = m.v; a[Mesh.ARRAY_NORMAL] = m.n; a[Mesh.ARRAY_TEX_UV] = m.uv; a[Mesh.ARRAY_COLOR] = m.col; a[Mesh.ARRAY_INDEX] = m.idx
		c.arrays = a
		c.body.mesh = ArrayMesh.new()
	var place: PackedVector3Array = c.arrays[Mesh.ARRAY_VERTEX]
	var way: PackedVector3Array = c.arrays[Mesh.ARRAY_NORMAL]
	var before: PackedFloat32Array = c.high
	var all := before.size() != count
	for i in count:
		var from := maxi(i - 1, 0)
		var to := mini(i + 1, count - 1)
		if not all and before[i] == high[i] and before[from] == high[from] and before[to] == high[to]: continue      # nothing moves there
		var o := i * rows
		var x := clampf(ends.x + i * STEP, ends.x + 3.0, ends.y - 3.0)
		var end := 1.0 - clampf((minf(x - ends.x, ends.y - x) - 2.0) / 14.0, 0.0, 1.0)
		var full := sqrt(1.0 - end * end)          # its ends are round, too
		var short := lerpf(0.6, 1.0, full)
		var slope := (high[to] - high[from]) / (2.0 * STEP)
		for k in rows:
			var below := _below[k]
			place[o] = Vector3(x, high[i] - (below if below < 3.0 else below * short), LAYER + _deep[k] * full)
			way[o] = Vector3(-slope * maxf(_out[k].x, 0.0), _out[k].x, _out[k].y)
			o += 1
	c.high = high
	c.arrays[Mesh.ARRAY_VERTEX] = place
	c.arrays[Mesh.ARRAY_NORMAL] = way
	var mesh: ArrayMesh = c.body.mesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c.arrays)


# Where they are follows from the place in the level alone, so nothing jumps when more of the cloud comes into the picture.
func _puffs(ends: Vector2) -> Array:
	if _ball == null:
		var m := HdMesh.new()
		m.add_blob(Vector3.ONE, 26)
		for i in m.v.size(): m.col[i] = WHITE.lerp(LOW, clampf(0.45 - m.v[i].y * 0.75, 0.0, 1.0))
		_ball = m.build(null, _soft())
	var out := []
	var put := func(x: float, below: float, r: Vector3, z: float) -> void:
		var n := MeshInstance3D.new()
		n.mesh = _ball
		n.layers = HdLight.SCENERY
		n.position = Vector3(x, 0, LAYER + z)
		n.scale = r
		out.append([n, x, below])
	for e in 2:                         # its round ends
		var x := ends.x + 7.6 if e == 0 else ends.y - 7.6
		put.call(x, 8.0, Vector3(8.0, 8.0, 8.0), 0.0)
		put.call(x + (5.0 if e == 0 else -5.0), 15.0, Vector3(9.0, 8.0, 7.0), 1.0)
	for k in range(floori(ends.x / 13.0), ceili(ends.y / 13.0) + 1):
		var luck := fposmod(sin(k * 12.9898) * 43758.5453, 1.0)
		var x := (k + 0.5 + (luck - 0.5) * 0.35) * 13.0
		var side := minf(x - ends.x, ends.y - x)
		if side < 12.0: continue
		var r := lerpf(8.5, 11.5, luck) * clampf(0.6 + side / 50.0, 0.6, 1.0)
		put.call(x, 17.0 + luck * 2.0, Vector3(r, r * 0.92, 7.5), 1.5 + 2.0 * fposmod(luck * 7.0, 1.0))
		if k % 2 == 0: put.call(x + 6.0, 9.5 + luck, Vector3(8.5, 5.6, 4.0), 5.0)
	return out
