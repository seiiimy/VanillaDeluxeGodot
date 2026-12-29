extends RefCounted
## The cannon of the world maps. The Wii U game has a green pipe in its place, and nobody takes that for a cannon beside the DS map:
## so this one is made here, black with a golden mouth on a golden plate like that of the DS, round and shining like the things around it.

const NAME := "cannon_own"
const LOOKS := [[Color(0.055, 0.055, 0.075), Color(0.62, 0.68, 0.80)], [Color(0.93, 0.62, 0.07), Color(1.0, 0.95, 0.62)], [Color(0.012, 0.012, 0.02), Color(0.03, 0.03, 0.05)],
	[Color(0.90, 0.66, 0.16), Color(1.0, 0.88, 0.45)], [Color(0.66, 0.43, 0.08), Color(0.85, 0.62, 0.20)]]
enum { BLACK, GOLD, HOLE, PLATE, SIDE }
const SHINE := 32                 # steps from the plain colour to the light on it
const ROUND := 28
const HIGH := 17.0                # middle of the barrel above the ground, in DS pixels
const LEANS := PI - 0.80          # up and to the left, as on the DS
## Along the barrel: [place, radius, colour], the same place twice = an edge
const BARREL := [[-11.0, 0.0, BLACK], [-10.6, 3.2, BLACK], [-9.0, 6.6, BLACK], [-6.2, 9.2, BLACK], [-2.5, 10.6, BLACK], [1.5, 10.8, BLACK], [6.0, 10.0, BLACK], [9.5, 9.4, BLACK],
	[9.5, 9.4, GOLD], [9.7, 11.2, GOLD], [10.6, 12.2, GOLD], [13.4, 12.4, GOLD], [14.6, 11.6, GOLD], [14.8, 9.4, GOLD], [14.6, 8.4, HOLE], [6.0, 7.8, HOLE], [5.0, 0.0, HOLE]]


## Into a pack of wiiu_map_pack.gd: scale = DS pixels for one of its units.
static func add(pack: Dictionary, scale: float) -> void:
	if pack.things.has(NAME): return
	var img := Image.create_empty(LOOKS.size() * 4, SHINE, false, Image.FORMAT_RGBA8)
	for x in img.get_width():
		for y in SHINE: img.set_pixel(x, y, (LOOKS[x / 4][0] as Color).lerp(LOOKS[x / 4][1], y / float(SHINE - 1)))
	pack.pictures[NAME] = {"w": img.get_width(), "h": SHINE, "mips": false, "format": Image.FORMAT_RGBA8, "data": img.get_data()}
	var p := {"cut": false, "soft": false, "cull": 0, "ref": 0.0, "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(), "bake": PackedVector2Array(),
		"idx": PackedInt32Array(), "picture": NAME, "wrap": Vector2i.ZERO, "ao": "", "lit": "", "shade": Vector3.ZERO, "power": Vector3.ZERO}
	_barrel(p)
	for z: float in [-12.6, 12.6]: _cheek(p, z)
	_plate(p, Vector3(-20, 0, -17), Vector3(20, 3.4, 17), 1.6)
	for i in p.pos.size(): p.pos[i] /= scale
	pack.things[NAME] = [p]


static func _point(p: Dictionary, v: Vector3, n: Vector3, look: int) -> int:
	n = n.normalized()
	var light := maxf(n.dot(Vector3(-0.35, 0.80, 0.49).normalized()), 0.0)
	var strong := pow(light, 14.0) if look == BLACK else pow(light, 5.0) * 0.9
	p.pos.append(v); p.nrm.append(n); p.col.append(Color.WHITE); p.bake.append(Vector2.ZERO)
	p.uv.append(Vector2((look + 0.5) / LOOKS.size(), lerpf(0.5 / SHINE, 1.0 - 0.5 / SHINE, strong)))
	return p.pos.size() - 1


static func _barrel(p: Dictionary) -> void:
	var turn := Basis(Vector3(0, 0, 1), LEANS)
	var rows := []
	for i in BARREL.size():
		var b: Array = BARREL[i]
		var edge_before: bool = i > 0 and BARREL[i - 1][2] == b[2]
		var edge_after: bool = i + 1 < BARREL.size() and BARREL[i + 1][2] == b[2]
		var from: Array = BARREL[i - 1] if edge_before else b
		var to: Array = BARREL[i + 1] if edge_after else b
		var along := Vector2(to[0] - from[0], to[1] - from[1]).normalized()      # place, radius
		var out := Vector2(-along.y, along.x)
		var row := []
		for k in ROUND + 1:
			var a := TAU * k / ROUND
			var side := Vector3(0, cos(a), sin(a))
			row.append(_point(p, turn * (Vector3(b[0], 0, 0) + side * b[1]) + Vector3(1.0, HIGH, 0), turn * (Vector3(out.x, 0, 0) + side * out.y), b[2]))
		rows.append(row)
	for i in rows.size() - 1:
		if BARREL[i][2] != BARREL[i + 1][2] and BARREL[i][0] == BARREL[i + 1][0]: continue
		for k in ROUND: _four(p, rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k + 1])


static func _four(p: Dictionary, a: int, b: int, c: int, d: int) -> void: p.idx.append_array([a, b, c, a, c, d])


# What holds the barrel on both sides: a plate with a round top
static func _cheek(p: Dictionary, z: float) -> void:
	var line := PackedVector2Array([Vector2(-11, 2), Vector2(11, 2)])
	for k in 13:
		var a := PI * k / 12.0
		line.append(Vector2(cos(a) * 6.0 + 1.0, HIGH + sin(a) * 6.0))
	for s: float in [-1.0, 1.0]:
		var middle := _point(p, Vector3(0, 9, z + s * 1.6), Vector3(0, 0.25, s), GOLD)
		var ring := []
		for q in line: ring.append(_point(p, Vector3(q.x, q.y, z + s * 1.6), Vector3(0, 0.25, s), GOLD))
		for k in ring.size():
			var next: int = ring[(k + 1) % ring.size()]
			p.idx.append_array([middle, ring[k], next] if s > 0.0 else [middle, next, ring[k]])
	for k in line.size():
		var q := line[k]; var r := line[(k + 1) % line.size()]
		var n := Vector3(r.y - q.y, q.x - r.x, 0)
		_four(p, _point(p, Vector3(q.x, q.y, z + 1.6), n, SIDE), _point(p, Vector3(q.x, q.y, z - 1.6), n, SIDE), _point(p, Vector3(r.x, r.y, z - 1.6), n, SIDE), _point(p, Vector3(r.x, r.y, z + 1.6), n, SIDE))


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
