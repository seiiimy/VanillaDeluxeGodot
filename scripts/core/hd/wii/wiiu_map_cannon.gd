extends RefCounted
## The cannon of the world maps. The Wii U game has a green pipe in its place, and nobody takes that for a cannon beside the DS map:
## so this one is made here, black with a golden mouth on a golden plate like that of the DS, round and shining like the things around it.

const NAME := "cannon_own"
const LOOKS := [[Color(0.045, 0.045, 0.06), Color(0.62, 0.68, 0.80)], [Color(0.90, 0.72, 0.06), Color(1.0, 0.96, 0.55)], [Color(0.012, 0.012, 0.02), Color(0.03, 0.03, 0.05)],
	[Color(0.88, 0.70, 0.05), Color(0.98, 0.86, 0.28)], [Color(0.66, 0.50, 0.03), Color(0.92, 0.76, 0.20)], [Color(0.80, 0.42, 0.06), Color(1.0, 0.72, 0.30)], [Color(0.52, 0.55, 0.60), Color(0.92, 0.94, 0.97)]]
enum { BLACK, GOLD, HOLE, PLATE, SIDE, RING, SILVER }
const SHINE := 32                 # steps from the plain colour to the light on it
const ROUND := 32
const HIGH := 15.5                # middle of the ball above the ground, in DS pixels
const LEANS := PI - 0.72          # up and to the left, as on the DS
## The fat ball and its short neck, along the barrel: [place, radius, colour], the same place twice = an edge
const BARREL := [[-11.6, 0.0, BLACK], [-11.2, 3.0, BLACK], [-10.0, 5.9, BLACK], [-8.2, 8.2, BLACK], [-5.8, 10.0, BLACK], [-3.0, 11.2, BLACK], [0.0, 11.6, BLACK], [3.0, 11.2, BLACK], [5.6, 10.1, BLACK], [7.6, 8.6, BLACK],
	[9.2, 7.0, BLACK], [10.8, 6.2, BLACK], [13.0, 6.0, BLACK], [13.0, 6.0, GOLD], [13.2, 7.6, GOLD], [14.0, 8.4, GOLD], [16.8, 8.4, GOLD], [17.8, 7.7, GOLD], [18.0, 6.0, GOLD], [17.8, 5.2, HOLE], [11.0, 4.8, HOLE], [10.0, 0.0, HOLE]]
## The ring it lies in, from the plate up
const SOCKET := [[3.0, 14.4, RING], [6.6, 14.4, RING], [8.0, 13.6, RING], [8.4, 12.4, RING], [8.2, 10.0, RING]]


## Into a pack of wiiu_map_pack.gd: scale = DS pixels for one of its units.
static func add(pack: Dictionary, scale: float) -> void:
	if pack.things.has(NAME): return
	var img := Image.create_empty(LOOKS.size() * 4, SHINE, false, Image.FORMAT_RGBA8)
	for x in img.get_width():
		for y in SHINE: img.set_pixel(x, y, (LOOKS[x / 4][0] as Color).lerp(LOOKS[x / 4][1], y / float(SHINE - 1)))
	pack.pictures[NAME] = {"w": img.get_width(), "h": SHINE, "mips": false, "format": Image.FORMAT_RGBA8, "data": img.get_data()}
	var p := {"cut": false, "soft": false, "cull": 0, "ref": 0.0, "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(), "bake": PackedVector2Array(),
		"idx": PackedInt32Array(), "picture": NAME, "wrap": Vector2i.ZERO, "ao": "", "lit": "", "shade": Vector3.ZERO, "power": Vector3.ZERO}
	_round(p, BARREL, Basis(Vector3(0, 0, 1), LEANS), Vector3(1.5, HIGH, -1.0))
	_round(p, SOCKET, Basis(Vector3(0, 0, 1), PI / 2.0), Vector3(1.0, 0.0, -1.0))
	_plate(p, Vector3(-20, 0, -17), Vector3(20, 4.6, 17), 1.8)
	var front := {}                                              # the small lid on its front
	for k in p: front[k] = p[k].slice(0, 0) if p[k] is PackedVector3Array or p[k] is PackedVector2Array or p[k] is PackedColorArray or p[k] is PackedInt32Array else p[k]
	_lid(front, Vector3(-4.6, -3.4, 0), Vector3(4.6, 3.4, 1.8), GOLD)
	_lid(front, Vector3(-3.4, -0.9, 1.7), Vector3(3.4, 1.1, 2.5), SILVER)
	var lies := Transform3D(Basis(Vector3(1, 0, 0), -0.42), Vector3(1.5, HIGH + 3.0, 9.0))
	var from: int = p.pos.size()
	for i in front.pos.size(): p.pos.append(lies * front.pos[i]); p.nrm.append(lies.basis * front.nrm[i])
	p.uv.append_array(front.uv); p.col.append_array(front.col); p.bake.append_array(front.bake)
	for i: int in front.idx: p.idx.append(i + from)
	for i in p.pos.size(): p.pos[i] /= scale
	pack.things[NAME] = [p]


static func _point(p: Dictionary, v: Vector3, n: Vector3, look: int) -> int:
	n = n.normalized()
	var light := maxf(n.dot(Vector3(-0.35, 0.80, 0.49).normalized()), 0.0)
	var strong := pow(light, 14.0) if look == BLACK else pow(light, 5.0) * 0.9
	p.pos.append(v); p.nrm.append(n); p.col.append(Color.WHITE); p.bake.append(Vector2.ZERO)
	p.uv.append(Vector2((look + 0.5) / LOOKS.size(), lerpf(0.5 / SHINE, 1.0 - 0.5 / SHINE, strong)))
	return p.pos.size() - 1


# A line turned once around its axis
static func _round(p: Dictionary, line: Array, turn: Basis, at: Vector3) -> void:
	var rows := []
	for i in line.size():
		var b: Array = line[i]
		var edge_before: bool = i > 0 and line[i - 1][2] == b[2]
		var edge_after: bool = i + 1 < line.size() and line[i + 1][2] == b[2]
		var from: Array = line[i - 1] if edge_before else b
		var to: Array = line[i + 1] if edge_after else b
		var along := Vector2(to[0] - from[0], to[1] - from[1]).normalized()      # place, radius
		var out := Vector2(-along.y, along.x)
		var row := []
		for k in ROUND + 1:
			var a := TAU * k / ROUND
			var side := Vector3(0, cos(a), sin(a))
			row.append(_point(p, turn * (Vector3(b[0], 0, 0) + side * b[1]) + at, turn * (Vector3(out.x, 0, 0) + side * out.y), b[2]))
		rows.append(row)
	for i in rows.size() - 1:
		if line[i][2] != line[i + 1][2] and line[i][0] == line[i + 1][0]: continue
		for k in ROUND: _four(p, rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k + 1])


static func _four(p: Dictionary, a: int, b: int, c: int, d: int) -> void: p.idx.append_array([a, b, c, a, c, d])


static func _lid(p: Dictionary, low: Vector3, high: Vector3, look: int) -> void:
	var c := [Vector3(low.x, low.y, high.z), Vector3(high.x, low.y, high.z), Vector3(high.x, high.y, high.z), Vector3(low.x, high.y, high.z)]
	var a: Array = c.map(func(v: Vector3) -> int: return _point(p, v, Vector3(0, 0.2, 1), look))
	_four(p, a[0], a[1], a[2], a[3])
	for k in 4:
		var v: Vector3 = c[k]; var w: Vector3 = c[(k + 1) % 4]
		var n := Vector3(w.y - v.y, v.x - w.x, 0)
		var deep := Vector3(0, 0, low.z - high.z)
		_four(p, _point(p, v, n, look), _point(p, v + deep, n, look), _point(p, w + deep, n, look), _point(p, w, n, look))


static func _plate(p: Dictionary, low: Vector3, high: Vector3, cut: float) -> void:
	var top := [Vector3(low.x + cut, high.y, high.z - cut), Vector3(high.x - cut, high.y, high.z - cut), Vector3(high.x - cut, high.y, low.z + cut), Vector3(low.x + cut, high.y, low.z + cut)]
	var rim := [Vector3(low.x, high.y - cut, high.z), Vector3(high.x, high.y - cut, high.z), Vector3(high.x, high.y - cut, low.z), Vector3(low.x, high.y - cut, low.z)]
	var foot: Array = rim.map(func(v: Vector3) -> Vector3: return Vector3(v.x, low.y - 3.0, v.z))
	var out := [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]
	var up: Array = top.map(func(v: Vector3) -> int: return _point(p, v, Vector3.UP, PLATE))
	_four(p, up[0], up[1], up[2], up[3])
	for k in 4:
		var m := (k + 1) % 4
		var soft: Vector3 = out[k] + Vector3.UP
		_four(p, _point(p, rim[k], soft, GOLD), _point(p, rim[m], soft, GOLD), _point(p, top[m], soft, GOLD), _point(p, top[k], soft, GOLD))
		_four(p, _point(p, foot[k], out[k], SIDE), _point(p, foot[m], out[k], SIDE), _point(p, rim[m], out[k], SIDE), _point(p, rim[k], out[k], SIDE))
