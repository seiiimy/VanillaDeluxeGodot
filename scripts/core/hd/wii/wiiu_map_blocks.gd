extends RefCounted
## The small things of the DS map that the Wii U game has none of: heaps of blocks, blocks of stone, fences and turning rollers. Where they
## stand and how large they are comes from the DS map model of the player's own game, their pictures are painted here in the manner of the map.
##
##   var b = Blocks.new(); b.take(number, surface) ..; b.finish()      on a worker thread
##   b.places                 [Rect2 on the ground, height]: nothing else may stand there
##   b.add(pack, scale)       -> name of the thing in this pack, "" = the map has none

enum { BLOCK, STONE, WOOD, ROLLER }
const STONES := {1: Vector2i(64, 128), 5: Vector2i(32, 64)}      # world -> size of its picture with blocks of stone
const DOTS := 64

var number := 0
var places := []
var _boxes := [[], [], [], []]       # kind -> [AABB]
var _tris := [[], [], [], []]        # kind -> [[a, b, c, uv a, uv b, uv c]]
var _colours := [Color("#c8701c"), Color("#d8862c"), Color("#d99a62"), Color("#f0a020")]


func take(n: int, s: Dictionary) -> void:
	number = n
	if s.image == null or s.get("alpha", 1.0) < 0.99 or s.verts.size() < 3: return
	var size: Vector2i = s.image.get_size()
	var kind := -1
	var part := func(_uv: Vector2) -> bool: return true
	if size == Vector2i(16, 16) and _tall(s.verts) and _solid(s.image): kind = BLOCK
	elif STONES.get(n, Vector2i.ZERO) == size: kind = STONE
	elif size == Vector2i(128, 32) and _tall(s.verts):
		kind = WOOD
		part = func(uv: Vector2) -> bool: return fposmod(uv.x, 1.0) < 0.25
	elif n == 4 and size == Vector2i(64, 64) and _cut_out(s.image):
		kind = WOOD
		part = func(uv: Vector2) -> bool: return fposmod(uv.y, 1.0) > 0.5
	elif n == 1 and size == Vector2i(16, 32): kind = ROLLER
	if kind < 0: return
	if kind == BLOCK or kind == STONE: _colours[kind] = _mean(s.image)
	for t in range(0, s.verts.size() - 2, 3):
		if not part.call((s.uvs[t] + s.uvs[t + 1] + s.uvs[t + 2]) / 3.0): continue
		_boxes[kind].append(AABB(s.verts[t], Vector3.ZERO).expand(s.verts[t + 1]).expand(s.verts[t + 2]))
		_tris[kind].append([s.verts[t], s.verts[t + 1], s.verts[t + 2], s.uvs[t], s.uvs[t + 1], s.uvs[t + 2]])


## What touches belongs together.
func finish() -> void:
	for kind in _boxes.size():
		var again: bool = kind != WOOD
		if kind == WOOD:                          # a fence is one leaning picture of two triangles
			var one: Array[AABB] = []
			var used := {}
			for i: int in _boxes[WOOD].size():
				if used.has(i): continue
				var b: AABB = _boxes[WOOD][i]
				for j in range(i + 1, _boxes[WOOD].size()):
					var same := 0
					for v in 3: for w in 3: if (_tris[WOOD][i][v] as Vector3).distance_to(_tris[WOOD][j][w]) < 0.2: same += 1
					if same >= 2 and not used.has(j): used[j] = true; b = b.merge(_boxes[WOOD][j]); break
				if b.size.y > 18.0 and b.size.y < 31.0 and b.size.x > 12.0 and b.size.x < 140.0 and b.position.y > -20.0: one.append(b)
			_boxes[WOOD] = one
		while again:
			again = false
			var rest: Array[AABB] = []
			for b: AABB in _boxes[kind]:
				var at := -1
				for i in rest.size(): if rest[i].grow(0.6).intersects(b.grow(0.6)): at = i; break
				if at < 0: rest.append(b)
				else: rest[at] = rest[at].merge(b); again = true
			_boxes[kind] = rest
		for b: AABB in _boxes[kind]: places.append([Rect2(b.position.x, b.position.z, b.size.x, b.size.z), b.end.y])


func add(pack: Dictionary, scale: float) -> String:
	var name := "blocks_own_%d" % number
	if pack.things.has(name): return name
	var parts := []
	for kind in _boxes.size():
		if _boxes[kind].is_empty(): continue
		var look := "%s_%d" % [name, kind]
		var img := _paint(kind, _colours[kind])
		pack.pictures[look] = {"w": img.get_width(), "h": img.get_height(), "mips": true, "format": img.get_format(), "data": img.get_data()}
		var p := {"cut": false, "soft": false, "cull": 0, "ref": 0.0, "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(), "bake": PackedVector2Array(),
			"idx": PackedInt32Array(), "picture": look, "wrap": Vector2i.ONE, "ao": "", "lit": "", "shade": Vector3.ZERO, "power": Vector3.ZERO}
		match kind:
			BLOCK, STONE: _solids(p, kind)
			WOOD: for b: AABB in _boxes[kind]: _fence(p, b)
			ROLLER: for b: AABB in _boxes[kind]: _roller(p, b)
		for i in p.pos.size(): p.pos[i] /= scale
		if p.idx.size(): parts.append(p)
	if parts.is_empty(): return ""
	pack.things[name] = parts
	return name


static func _tall(v: PackedVector3Array) -> bool:
	var low := INF; var high := -INF
	for p in v: low = minf(low, p.y); high = maxf(high, p.y)
	return high - low > 5.0
static func _solid(img: Image) -> bool:
	for k in [Vector2i(1, 1), Vector2i(14, 1), Vector2i(8, 8), Vector2i(1, 14), Vector2i(14, 14)]: if img.get_pixelv(k).a < 0.9: return false
	return true
static func _cut_out(img: Image) -> bool: return img.get_pixel(1, 1).a < 0.1 and img.get_pixel(1, img.get_height() - 30).a < 0.1
static func _mean(img: Image) -> Color:
	var sum := Vector3.ZERO; var n := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5: sum += Vector3(c.r, c.g, c.b); n += 1.0
	sum /= maxf(n, 1.0)
	return Color(sum.x, sum.y, sum.z)


static func _point(p: Dictionary, v: Vector3, n: Vector3, uv: Vector2) -> int:
	p.pos.append(v); p.nrm.append(n.normalized()); p.uv.append(uv); p.col.append(Color.WHITE); p.bake.append(Vector2.ZERO)
	return p.pos.size() - 1


# The faces of the DS itself, with their places on the block (one picture for each block)
func _solids(p: Dictionary, kind: int) -> void:
	for t: Array in _tris[kind]:
		var middle: Vector3 = (t[0] + t[1] + t[2]) / 3.0
		var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
		var box: AABB = _boxes[kind][0]
		for b: AABB in _boxes[kind]: if b.grow(0.7).has_point(middle): box = b; break
		if n.dot(middle - box.get_center()) < 0.0: n = -n
		for i in 3:
			var uv: Vector2 = t[3 + i]
			if kind == STONE:
				var q: Vector3 = (t[i] - box.position) / box.size.max(Vector3.ONE * 0.01) * (box.size / 15.0).round().max(Vector3.ONE)
				uv = Vector2(q.x, q.z) if absf(n.y) > 0.7 else Vector2(q.x if absf(n.z) > absf(n.x) else q.z, -q.y)
			p.idx.append(_point(p, t[i], n, uv))


static func _box(p: Dictionary, low: Vector3, high: Vector3, tip: float, at: float) -> void:
	var line := [Vector2(low.x, low.y), Vector2(high.x, low.y), Vector2(high.x, high.y - tip), Vector2(lerpf(low.x, high.x, 0.75), high.y), Vector2(lerpf(low.x, high.x, 0.25), high.y), Vector2(low.x, high.y - tip)]
	var uv := func(q: Vector2, deep := 0.0) -> Vector2: return Vector2(at + (q.x - low.x + deep) / 16.0, q.y / 24.0)
	var front: Array = line.map(func(q: Vector2) -> int: return _point(p, Vector3(q.x, q.y, high.z), Vector3(0, 0.1, 1), uv.call(q)))
	for k in range(1, front.size() - 1): p.idx.append_array([front[0], front[k], front[k + 1]])
	for k in line.size():
		var a: Vector2 = line[k]; var b: Vector2 = line[(k + 1) % line.size()]
		var n := Vector3(b.y - a.y, a.x - b.x, 0)
		var i := _point(p, Vector3(a.x, a.y, high.z), n, uv.call(a)); _point(p, Vector3(b.x, b.y, high.z), n, uv.call(b))
		_point(p, Vector3(b.x, b.y, low.z), n, uv.call(b, high.z - low.z)); _point(p, Vector3(a.x, a.y, low.z), n, uv.call(a, high.z - low.z))
		p.idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


static func _fence(p: Dictionary, b: AABB) -> void:
	b.size.y = minf(b.size.y, 17.0)                # the DS has it leaning back, as tall as its picture
	var many := maxi(2, roundi(b.size.x / 6.0))
	var step := b.size.x / many
	var z := b.end.z
	for i in many:
		var x := b.position.x + (i + 0.5) * step
		var up := b.end.y - (0.0 if i % 2 == 0 else b.size.y * 0.07)
		_box(p, Vector3(x - step * 0.39, b.position.y - 2.0, z - 0.9), Vector3(x + step * 0.39, up, z + 0.9), b.size.y * 0.13, i * 0.37)
	for h: float in [0.34, 0.68]: _box(p, Vector3(b.position.x - 0.6, b.position.y + b.size.y * h - 0.9, z - 2.1), Vector3(b.end.x + 0.6, b.position.y + b.size.y * h + 0.9, z - 0.9), 0.1, h)


# Lies across: a red and yellow drum with blue ends. Columns of the picture: drum, blue
static func _roller(p: Dictionary, b: AABB) -> void:
	var r := clampf(b.size.y * 0.5, 2.5, 7.0)
	var c := b.get_center()
	var line := [[b.position.x, 0.0, 0.8], [b.position.x, r * 1.1, 0.8], [b.position.x + 5.0, r * 1.1, 0.8], [b.position.x + 5.0, r * 0.9, 0.8], [b.position.x + 5.0, r * 0.9, 0.2], [b.end.x - 5.0, r * 0.9, 0.2],
		[b.end.x - 5.0, r * 0.9, 0.8], [b.end.x - 5.0, r * 1.1, 0.8], [b.end.x, r * 1.1, 0.8], [b.end.x, 0.0, 0.8]]
	for i in line.size() - 1:
		var from: Array = line[i]; var to: Array = line[i + 1]
		var out := Vector2(from[1] - to[1], to[0] - from[0])           # along, outwards
		if out.length() < 0.01: continue
		for k in 16:
			var a := TAU * k / 16.0; var e := TAU * (k + 1) / 16.0
			var u := Vector3(0, cos(a), sin(a)); var w := Vector3(0, cos(e), sin(e))
			var at := func(q: Array, d: Vector3) -> Vector3: return Vector3(q[0], c.y, c.z) + d * q[1]
			var nu := Vector3(out.x, u.y * out.y, u.z * out.y); var nw := Vector3(out.x, w.y * out.y, w.z * out.y)
			var j := _point(p, at.call(from, u), nu, Vector2(from[2], k / 4.0)); _point(p, at.call(to, u), nu, Vector2(to[2], k / 4.0)); _point(p, at.call(to, w), nw, Vector2(to[2], (k + 1) / 4.0)); _point(p, at.call(from, w), nw, Vector2(from[2], (k + 1) / 4.0))
			p.idx.append_array([j, j + 1, j + 2, j, j + 2, j + 3])


static func _paint(kind: int, c: Color) -> Image:
	var img := Image.create_empty(DOTS, DOTS, false, Image.FORMAT_RGBA8)
	var luck := FastNoiseLite.new()
	luck.seed = 7; luck.frequency = 0.05
	for y in DOTS:
		for x in DOTS:
			var p := Vector2(x + 0.5, y + 0.5) / DOTS
			var light := 1.0
			var here := c
			match kind:
				BLOCK, STONE:
					var side := minf(minf(p.x, p.y), minf(1.0 - p.x, 1.0 - p.y))
					if side < 0.085: light = 1.42 if minf(p.x, p.y) < minf(1.0 - p.x, 1.0 - p.y) else 0.62
					elif kind == BLOCK:                               # three rows of bricks, each with a light upper edge
						var row := fposmod((p.y - 0.085) / 0.277, 1.0)
						var col := fposmod((p.x - 0.085) / 0.83 * 2.0 + (0.5 if int((p.y - 0.085) / 0.277) % 2 == 1 else 0.0), 1.0)
						light = 0.70 if row > 0.86 or col > 0.93 else 1.26 if row < 0.13 or col < 0.06 else 1.04 - 0.10 * row
					else:                                            # a groove inside its edge
						light = 0.74 if side < 0.17 and side > 0.13 else 1.12 if side < 0.20 else 1.0 + 0.10 * luck.get_noise_2d(x * 1.5, y * 1.5)
				WOOD: light = 1.0 + 0.22 * luck.get_noise_2d(x * 5.0, y * 0.6) + (0.10 if fposmod(x / 16.0, 1.0) < 0.15 else 0.0)
				ROLLER:
					here = (Color("#e83018") if fposmod(p.y * 2.0, 1.0) < 0.5 else Color("#ffc020")) if p.x < 0.5 else Color("#2f62d8")
					light = 1.0
			img.set_pixel(x, y, Color(minf(here.r * light, 1.0), minf(here.g * light, 1.0), minf(here.b * light, 1.0)))
	img.generate_mipmaps()
	return img
