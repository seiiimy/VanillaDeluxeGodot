extends RefCounted
## The log bridges of the world maps, around 1-2 above all. The Wii U map has no such thing, and an ordinary path lay there (report of 30 Dec): so they
## are made here, round logs side by side across the way, with light ends where they were sawn off, as on the DS.

const LOOKS := [[Color(0.24, 0.125, 0.055), Color(0.66, 0.42, 0.20)], [Color(0.21, 0.105, 0.045), Color(0.58, 0.35, 0.16)], [Color(0.27, 0.15, 0.07), Color(0.72, 0.48, 0.25)],
	[Color(0.62, 0.45, 0.24), Color(0.96, 0.82, 0.56)], [Color(0.44, 0.29, 0.14), Color(0.70, 0.52, 0.30)]]      # three kinds of bark, the sawn end, its ring
const END := 3; const RING := 4
const SHINE := 32
const ROUND := 14
const THICK := 2.9                # radius of a log
const OVER := 3.5                 # so far it reaches over the way on each side
const UP := -0.9                  # its middle, above the ground


## Into a pack of wiiu_map_pack.gd, for a bridge of this size: x and z in DS pixels. along: 0 one walks along x, 1 along z. Returns its name.
static func add(pack: Dictionary, scale: float, size: Vector2, along: int) -> String:
	var n := "bridge_%d_%d_%d" % [roundi(size.x), roundi(size.y), along]
	if pack.things.has(n): return n
	if not pack.pictures.has("bridge_own"):
		var img := Image.create_empty(LOOKS.size() * 4, SHINE, false, Image.FORMAT_RGBA8)
		for x in img.get_width():
			for y in SHINE: img.set_pixel(x, y, (LOOKS[x / 4][0] as Color).lerp(LOOKS[x / 4][1], y / float(SHINE - 1)))
		pack.pictures["bridge_own"] = {"w": img.get_width(), "h": SHINE, "mips": false, "format": Image.FORMAT_RGBA8, "data": img.get_data()}
	var p := {"cut": false, "soft": false, "cull": 0, "ref": 0.0, "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(), "bake": PackedVector2Array(),
		"idx": PackedInt32Array(), "picture": "bridge_own", "wrap": Vector2i.ZERO, "ao": "", "lit": "", "shade": Vector3.ZERO, "power": Vector3.ZERO}
	var way := size[along]; var wide := size[1 - along] + OVER * 2.0
	var count := maxi(2, roundi(way / (THICK * 1.9)))
	for i in count:
		var luck := fposmod(sin(i * 12.9898 + way) * 43758.5453, 1.0)
		_log(p, (i + 0.5) / count * way - way / 2.0, wide * (0.97 + 0.06 * luck), THICK * (0.96 + 0.1 * luck), (i + roundi(luck)) % 3, along, UP + luck * 0.35)
	for i in p.pos.size(): p.pos[i] /= scale
	pack.things[n] = [p]
	return n


# One log: at = its place along the way
static func _log(p: Dictionary, at: float, long: float, r: float, look: int, along: int, up: float) -> void:
	var turn := func(v: Vector3) -> Vector3: return Vector3(v.z, v.y, v.x) if along == 0 else v      # v.x = along the log
	var rows := []
	for e in 2:
		var side := long * (0.5 if e else -0.5); var out := Vector3(1 if e else -1, 0, 0)
		var row := []
		for k in ROUND + 1:
			var a := TAU * k / ROUND; var n := Vector3(0, cos(a), sin(a))
			row.append(_point(p, turn.call(Vector3(side, up, at) + n * r), turn.call(n), look))
		rows.append(row)
		var middle := _point(p, turn.call(Vector3(side * 1.004, up, at)), turn.call(out), END)
		var inner := []; var edge := []; var rim := []
		for k in ROUND + 1:
			var a := TAU * k / ROUND; var n := Vector3(0, cos(a), sin(a))
			inner.append(_point(p, turn.call(Vector3(side * 1.004, up, at) + n * r * 0.55), turn.call(out), END))
			edge.append(_point(p, turn.call(Vector3(side * 1.004, up, at) + n * r * 0.72), turn.call(out), RING))
			rim.append(_point(p, turn.call(Vector3(side * 1.004, up, at) + n * r * 0.96), turn.call(out), END))
		for k in ROUND:
			p.idx.append_array([middle, inner[k], inner[k + 1]])
			_four(p, inner[k], edge[k], edge[k + 1], inner[k + 1]); _four(p, edge[k], rim[k], rim[k + 1], edge[k + 1])
	for k in ROUND: _four(p, rows[0][k], rows[1][k], rows[1][k + 1], rows[0][k + 1])


static func _four(p: Dictionary, a: int, b: int, c: int, d: int) -> void: p.idx.append_array([a, b, c, a, c, d])


static func _point(p: Dictionary, v: Vector3, n: Vector3, look: int) -> int:
	n = n.normalized()
	var light := clampf(n.dot(Vector3(-0.30, 0.85, 0.42).normalized()) * 0.75 + 0.25, 0.0, 1.0)
	p.pos.append(v); p.nrm.append(n); p.col.append(Color.WHITE); p.bake.append(Vector2.ZERO)
	p.uv.append(Vector2((look + 0.5) / LOOKS.size(), lerpf(0.5 / SHINE, 1.0 - 0.5 / SHINE, pow(light, 1.4))))
	return p.pos.size() - 1
