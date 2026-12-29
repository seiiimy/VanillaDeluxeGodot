extends RefCounted
## The sign with a Star Coin and a 5 that stands across a closed path. The Wii U game has none, so it is made here in the manner of
## its map: thick boards with round edges on a post, the Star Coin of that game on them, and a golden number.

const NAME := "sign_own"
const WIDE := 30.0; const HIGH := 15.0; const DEEP := 3.4      # as the one of the DS
const LOW := 9.0                  # lower edge of the boards
const ROUND := 1.5
const W := 192; const H := 128    # the picture: the front of the boards, below it plain wood for edges and post
const FRONT := 112
## The number as lines from point to point, the board is 1 high
const FIVE := [[Vector2(1.18, 0.24), Vector2(1.44, 0.24)], [Vector2(1.18, 0.24), Vector2(1.15, 0.48)], [Vector2(1.15, 0.48), Vector2(1.32, 0.45)], [Vector2(1.32, 0.45), Vector2(1.44, 0.53)],
	[Vector2(1.44, 0.53), Vector2(1.465, 0.64)], [Vector2(1.465, 0.64), Vector2(1.40, 0.75)], [Vector2(1.40, 0.75), Vector2(1.28, 0.79)], [Vector2(1.28, 0.79), Vector2(1.13, 0.74)]]


static func add(pack: Dictionary, scale: float) -> void:
	if pack.things.has(NAME): return
	var img := _picture()
	pack.pictures[NAME] = {"w": W, "h": H, "mips": img.has_mipmaps(), "format": img.get_format(), "data": img.get_data()}
	var p := {"cut": false, "soft": false, "cull": 0, "ref": 0.0, "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(), "bake": PackedVector2Array(),
		"idx": PackedInt32Array(), "picture": NAME, "wrap": Vector2i.ZERO, "ao": "", "lit": "", "shade": Vector3.ZERO, "power": Vector3.ZERO}
	_box(p, Vector3(-WIDE / 2.0, LOW, -DEEP / 2.0), Vector3(WIDE / 2.0, LOW + HIGH, DEEP / 2.0), ROUND, true)
	_box(p, Vector3(-2.8, -4.0, -3.6), Vector3(2.8, LOW + HIGH + 1.6, -DEEP / 2.0 + 0.2), 0.9, false)
	for i in p.pos.size(): p.pos[i] /= scale
	var parts := [p]
	for coin: Dictionary in pack.things.get("star_coin", []):        # it lies there: stood up, on the left half
		var q := coin.duplicate(true)
		var turn := Basis(Vector3(1, 0, 0), PI / 2.0)
		for i in q.pos.size():
			q.pos[i] = turn * (q.pos[i] * Vector3(1, 0.55, 1) * 0.36) + Vector3(-6.6, LOW + HIGH / 2.0, DEEP / 2.0 + 1.9) / scale
			q.nrm[i] = turn * q.nrm[i]
		parts.append(q)
	pack.things[NAME] = parts


static func _point(p: Dictionary, v: Vector3, n: Vector3, uv: Vector2) -> int:
	p.pos.append(v); p.nrm.append(n.normalized()); p.uv.append(uv); p.col.append(Color.WHITE); p.bake.append(Vector2.ZERO)
	return p.pos.size() - 1


# A box with cut edges at the front, its front with the picture or with plain wood
static func _box(p: Dictionary, low: Vector3, high: Vector3, cut: float, face: bool) -> void:
	var place := func(v: Vector3) -> Vector2:
		var x := (v.x - low.x) / (high.x - low.x); var y := (high.y - v.y) / (high.y - low.y)
		return Vector2(x, y * FRONT / H) if face else Vector2(0.2 + 0.1 * x, (FRONT + 2.0 + 12.0 * y) / H)
	var plain := func(v: Vector3, k: int) -> Vector2: return Vector2(fposmod((v.x if k % 2 == 0 else v.y) / WIDE + 0.5, 1.0), (FRONT + 4.0 + 8.0 * (high.z - v.z) / (high.z - low.z)) / H)
	var front := [Vector3(low.x + cut, high.y - cut, high.z), Vector3(high.x - cut, high.y - cut, high.z), Vector3(high.x - cut, low.y + cut, high.z), Vector3(low.x + cut, low.y + cut, high.z)]
	var rim := [Vector3(low.x, high.y, high.z - cut), Vector3(high.x, high.y, high.z - cut), Vector3(high.x, low.y, high.z - cut), Vector3(low.x, low.y, high.z - cut)]
	var out := [Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(-1, 0, 0)]
	var a: Array = front.map(func(v: Vector3) -> int: return _point(p, v, Vector3(0, 0.15, 1), place.call(v)))
	p.idx.append_array([a[0], a[1], a[2], a[0], a[2], a[3]])
	for k in 4:
		var m := (k + 1) % 4
		var n: Vector3 = out[k] + Vector3(0, 0, 0.9)
		var q := [_point(p, front[k], n, place.call(front[k])), _point(p, front[m], n, place.call(front[m])), _point(p, rim[m], n, place.call(rim[m])), _point(p, rim[k], n, place.call(rim[k]))]
		p.idx.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
		var back := [Vector3(rim[k].x, rim[k].y, low.z), Vector3(rim[m].x, rim[m].y, low.z)]
		q = [_point(p, rim[k], out[k], plain.call(rim[k], k)), _point(p, rim[m], out[k], plain.call(rim[m], k)), _point(p, back[1], out[k], plain.call(back[1], k)), _point(p, back[0], out[k], plain.call(back[0], k))]
		p.idx.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])


static func _picture() -> Image:
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 5; noise.frequency = 0.03
	var dark := Color(0.38, 0.20, 0.07); var light := Color(0.72, 0.45, 0.19)
	for y in H:
		var board := minf(y, FRONT - 1.0) / FRONT * 3.0              # three boards, one above the other
		var in_board := fposmod(board, 1.0)
		for x in W:
			var grain := noise.get_noise_2d(x * 0.7 + floorf(board) * 300.0, y * 6.0) * 0.5 + 0.5
			var c := dark.lerp(light, clampf(0.25 + grain * 0.75, 0.0, 1.0))
			if y < FRONT:
				var gap := minf(in_board, 1.0 - in_board) * FRONT / 3.0
				if board > 0.5 and board < 2.5 and gap < 2.0: c = c.darkened(0.55 * (1.0 - gap / 2.0))
				elif in_board * FRONT / 3.0 < 5.0: c = c.lightened(0.10)
				var q := Vector2(x + 0.5, y + 0.5) / FRONT
				var far := 9.0
				for l: Array in FIVE: far = minf(far, q.distance_to(Geometry2D.get_closest_point_to_segment(q, l[0], l[1])))
				var under := 9.0
				for l: Array in FIVE: under = minf(under, (q - Vector2(0.012, 0.025)).distance_to(Geometry2D.get_closest_point_to_segment(q - Vector2(0.012, 0.025), l[0], l[1])))
				c = c.lerp(Color(0.20, 0.09, 0.02), clampf((0.115 - under) * FRONT * 0.6, 0.0, 1.0))
				var gold := Color(1.0, 0.93, 0.45).lerp(Color(0.95, 0.66, 0.10), clampf((q.y - 0.18) / 0.6, 0.0, 1.0))
				c = c.lerp(gold, clampf((0.075 - far) * FRONT, 0.0, 1.0))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img
