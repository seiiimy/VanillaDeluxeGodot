extends RefCounted
## The land of a world map for the Wii U style. Where there is land, how high it lies and where the paths run comes from the DS game's
## own map model and from its own movements of Mario on it, so every mark lies on a path and Mario walks on it. The shape
## is that of the Wii U game: round shores, cliffs with a rim, paths with scalloped edges. No engine nodes in here: worker threads.
##
##   var g = Ground.new(); g.read(number); g.build(table)
##   g.tops, g.cliffs, g.rims      mesh arrays for each layer
##   g.map                         picture seen from above: distance to the next path, place along it, number of the path
##   g.shore                       how far inside the land a place is, for foam and shade
##   g.free(place, room)           may something stand here?

const Anim := preload("res://scripts/port/nitro_anim.gd")
const Model := preload("res://scripts/port/nitro_model.gd")
const Blocks := preload("wiiu_map_blocks.gd")

const CELL := 4.0                            # DS pixels
const FROM := Vector2(-1040.0, -272.0)
const SIZE := Vector2i(552, 128)             # cells: to x 1168, z 240
const FINE := 2.0                            # one dot of the picture of the paths
const REACH := 16.0                          # so far from its middle line a path is written into it
const HALF := 7.2                            # half of a path, without its edge
const STRIP := 46.0                          # DS pixels along a path for one length of its picture
const NONE := -999.0
const LIFT := 2.5                            # the DS has its paths this much above its ground, and on the picture ours lie where those are

var number := 0
var high := PackedFloat32Array()             # height of the DS ground per cell, NONE outside
var looks := {}                              # name of a path -> [colour, kind]: 0 plain, 1 boards, 2 stones, as its picture on the DS is
var blocks := Blocks.new()
var paths := []                              # [name, PackedVector2Array], as Mario walks them
var circles := []                            # [middle, radius]: the start and the places where paths meet
var layers := []                             # [height, field] with field: 1 inside, 0 outside, soft between
var shores := []                             # of the lowest layer: [line, closed]
var tops := []; var cliffs := []; var rims := []
var map: Image
var shore: Image
var buildings: Array[Rect2] = []             # cannon and ghost houses belong to the DS ground: the place they need, see things
var things := []                             # [name, Vector3]
var bridges := []                            # log bridges of the DS map: [middle, size (x, z), 0 = one walks along x, 1 = along z]
var plants := []                             # large mushrooms, palms and bushes of the DS map: ["tree" or "bush", place, height]
var left := 0.0; var right := 0.0            # where the DS map ends


func read(n: int) -> bool:
	number = n
	var file := RomStore.get_file("/map/w%d.nsbmd" % (n + 1))
	if file.is_empty(): return false
	var m := Model.new()
	m.name_override = {"@alpha": 1, "@texmtx": 1}
	if not m.parse(file): return false
	high.resize(SIZE.x * SIZE.y)
	high.fill(NONE)
	left = 1e9; right = -1e9
	var drawn := {}
	for s: Dictionary in m.surfaces:
		if s.verts.is_empty() or s.bones.is_empty(): continue
		var bone: String = m.bones[s.bones[0]].name
		if bone.begins_with("move"):
			drawn[bone] = true
			if s.image != null and s.image.get_size() == Vector2i(32, 8): _take_bridge(s.verts)
			if s.image != null and _flat_area(s.verts) < 20000.0 and _flat_area(s.verts) > looks.get(bone, [0, 0, 0.0])[2]: looks[bone] = path_look(s.image) + [_flat_area(s.verts)]
			_circle(s.verts)
			continue
		if bone.begins_with("water") or bone == "barrel" or s.get("alpha", 1.0) < 1.0: continue
		blocks.take(n, s)
		if not _building(s) and _flat_area(s.verts) >= 3000.0: _lay(s.verts)
		if number == 0 and s.image != null and s.image.get_size() == Vector2i(128, 32): _find_plants([s], "bush")
	blocks.finish()
	for p: Array in blocks.places: buildings.append((p[0] as Rect2).grow(3.0))
	var tree := Model.new()
	tree.name_override = {"@alpha": 1, "@texmtx": 1}
	var trees := RomStore.get_file("/map/w%d_tree.nsbmd" % (n + 1))
	if not trees.is_empty() and tree.parse(trees):
		_find_plants(tree.surfaces, "tree")
	_go_on()
	var a := Anim.new()
	if not a.parse(RomStore.get_file("/map/w%d_move.nsbca" % (n + 1))): return false
	for name: String in a.anims:
		if not drawn.has(name): continue
		var line := PackedVector2Array()
		var last := a.frames(name) - 1
		for f in range(0, last + 1):
			var p: Vector3 = a.sample(name, f, [Transform3D.IDENTITY])[0].origin
			var q := Vector2(p.x, p.z)
			if line.is_empty() or line[-1].distance_to(q) > 3.0 or f == last: line.append(q)
		if line.size() > 1: paths.append([name, line])
	return not paths.is_empty()


# A bridge is a box 8 dots deep whose top is where its picture of a log lies. At a corner the rest of the way hangs on it: only the part 16 wide counts
func _take_bridge(verts: PackedVector3Array) -> void:
	var b := AABB(verts[0], Vector3.ZERO)
	for v: Vector3 in verts: b = b.expand(v)
	if b.size.y < 6.0: return
	var along := 0 if b.size.x > b.size.z else 1
	bridges.append([Vector3(b.get_center().x, 0.0, b.get_center().z), Vector2(b.size.x, b.size.z), along])


## Single plants are one or two upright pictures each, or a trunk and a crown. All of a world are one piece: what touches belongs together.
func _find_plants(all: Array, kind: String) -> void:
	var found: Array[AABB] = []
	for s: Dictionary in all:
		for t in range(0, s.verts.size() - 2, 3):
			var u: float = (s.uvs[t].x + s.uvs[t + 1].x + s.uvs[t + 2].x) / 3.0
			if kind == "bush" and fposmod(u, 1.0) < 0.5: continue      # the left half of this picture: fence and flowers
			found.append(AABB(s.verts[t], Vector3.ZERO).expand(s.verts[t + 1]).expand(s.verts[t + 2]))
	var again := true
	if kind == "tree" and number == 0: found = _by_stems(all); again = false
	while again:
		again = false
		var rest: Array[AABB] = []
		for b in found:
			var at := -1
			for i in rest.size():
				var a := rest[i].get_center(); var c := b.get_center()
				if Vector2(a.x, a.z).distance_to(Vector2(c.x, c.z)) < 13.0 and rest[i].grow(1.5).intersects(b.grow(1.5)):
					at = i
					break
			if at < 0: rest.append(b)
			else:
				rest[at] = rest[at].merge(b)
				again = true
		found = rest
	for b in found:
		if b.size.y < (7.0 if kind == "tree" and number == 0 else 14.0) or b.size.y > 90.0 or b.size.x > 70.0 or b.size.x < 6.0 or b.position.y > 34.0: continue      # World 1 has mushrooms of 9 dots, too (report of 30 Dec)
		var p := Vector2(b.get_center().x, b.get_center().z + minf(b.size.z * 0.5, 6.0))
		if plants.any(func(q: Array) -> bool: return (q[1] as Vector2).distance_to(p) < 9.0): continue
		plants.append([kind, p, b.size.y, _colour_in(all, b) if kind == "tree" and number == 0 else ""])


## The mushrooms of World 1, each around its stem. A large and a small one touch each other beside 1-1, and only one of them was there (report of 30 Dec)
static func _by_stems(all: Array) -> Array[AABB]:
	var stems: Array[AABB] = []; var rest := []
	for s: Dictionary in all:
		for t in range(0, s.verts.size() - 2, 3):
			var b := AABB(s.verts[t], Vector3.ZERO).expand(s.verts[t + 1]).expand(s.verts[t + 2])
			if (s.uvs[t].y + s.uvs[t + 1].y + s.uvs[t + 2].y) / 3.0 < STEM: rest.append(b); continue
			var at := -1
			for i in stems.size():
				var d := stems[i].get_center() - b.get_center()
				if Vector2(d.x, d.z).length() < 6.0: at = i; break
			if at < 0: stems.append(b)
			else: stems[at] = stems[at].merge(b)
	var out := stems.duplicate()
	for b: AABB in rest:
		var best := -1; var near := 24.0
		for i in stems.size():
			var c := stems[i].get_center()
			var d := Vector3(c.x, stems[i].end.y, c.z).distance_to(b.get_center())
			if d < near: near = d; best = i
		if best >= 0: out[best] = out[best].merge(b)
	return out
const STEM := 0.82             # from here on their picture shows the stem


## The colour of a mushroom of the DS map: what most of the strong colours in its pictures are. "" = red
static func _colour_in(all: Array, box: AABB) -> String:
	var votes := {"": 0, "orange": 0, "purple": 0, "green": 0}
	for s: Dictionary in all:
		if s.image == null: continue
		var img: Image = s.image
		if img.is_compressed(): continue
		for t in range(0, s.verts.size() - 2, 3):
			if not box.grow(0.5).has_point((s.verts[t] + s.verts[t + 1] + s.verts[t + 2]) / 3.0): continue
			for i in 7:
				for j in 7 - i:
					var u: Vector2 = s.uvs[t] + (s.uvs[t + 1] - s.uvs[t]) * (i / 6.0) + (s.uvs[t + 2] - s.uvs[t]) * (j / 6.0)
					var c := img.get_pixel(clampi(int(fposmod(u.x, 1.0) * img.get_width()), 0, img.get_width() - 1), clampi(int(fposmod(u.y, 1.0) * img.get_height()), 0, img.get_height() - 1))
					var kind := colour_name(c)
					if kind != "none": votes[kind] += 1
	var best := ""
	for k: String in votes: if votes[k] > votes[best]: best = k
	return best


static func colour_name(c: Color) -> String:
	if c.a < 0.5 or c.s < 0.35 or c.v < 0.3: return "none"
	if c.h > 0.72 and c.h < 0.95: return "purple"
	if c.h > 0.25 and c.h < 0.55: return "green"
	if c.h > 0.045 and c.h < 0.12 and c.s > 0.75: return "orange"
	return "" if c.h <= 0.045 or c.h >= 0.95 else "none"


## Colour and kind of a path: the upper part of its picture is a straight piece. Boards and stones have dark gaps, plain ground has none.
static func path_look(img: Image) -> Array:
	var sum := Vector3.ZERO; var lights := PackedFloat32Array()
	for y in range(1, img.get_height() / 4):
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.9: sum += Vector3(c.r, c.g, c.b); lights.append(c.get_luminance())
	if lights.is_empty(): return [Color.WHITE, 0]
	sum /= lights.size()
	var middle := 0.0; var away := 0.0
	for l in lights: middle += l / lights.size()
	for l in lights: away += absf(l - middle) / lights.size()
	var columns := PackedFloat32Array()
	for x in img.get_width():
		var l := 0.0; var n := 0
		for y in range(img.get_height() / 16, img.get_height() * 3 / 16):
			var c := img.get_pixel(x, y)
			if c.a > 0.9: l += c.get_luminance(); n += 1
		if n: columns.append(l / n)
	var across := 0.0
	for l in columns: across += absf(l - middle) / columns.size()
	var c := Color(sum.x, sum.y, sum.z)
	if c.h < 0.05 and c.v < 0.56: return [c, 1]                    # the dark red ones of World 2 and 5
	if across / maxf(middle, 0.05) < 0.06 or away / maxf(middle, 0.05) < 0.165 or (c.s < 0.15 and c.v > 0.78): return [c, 0]
	return [c, 2 if c.s > 0.3 and c.s < 0.45 else 1]


## Cannon, ghost house and warp pipes are part of the DS ground: known by their pictures and sizes.
func _building(s: Dictionary) -> bool:
	if s.image == null: return false
	var b := AABB(s.verts[0], Vector3.ZERO)
	for p: Vector3 in s.verts: b = b.expand(p)
	var size: Vector2i = s.image.get_size()
	var what := ""
	if size == Vector2i(128, 128) and b.size.y > 35.0 and b.size.y < 42.0 and b.size.x > 34.0 and b.size.x < 46.0: what = "cannon"
	elif size == Vector2i(32, 128) and b.size.y > 30.0 and b.size.y < 40.0 and b.size.x > 45.0 and b.size.x < 60.0: what = "house_ghost"
	if size == Vector2i(32, 32) and b.size.y < 0.5 and absf(b.position.y - 5.0) < 1.0:      # the yellow rings of all pipes of a world are one piece
		var found := []                # boxes of single pipes
		for p: Vector3 in s.verts:
			var near := -1
			for i in found.size():
				if (found[i] as AABB).get_center().distance_to(p) < 30.0: near = i
			if near < 0: found.append(AABB(p, Vector3.ZERO))
			else: found[near] = (found[near] as AABB).expand(p)
		for q: AABB in found:
			things.append(["pipe", Vector3(q.get_center().x, 0.0, q.get_center().z)])
			buildings.append(Rect2(q.position.x - 4.0, q.position.z - 14.0, q.size.x + 8.0, q.size.z + 18.0))
		return true
	if what == "": return false
	things.append([what, Vector3(b.get_center().x, 0.0, b.get_center().z)])
	buildings.append(Rect2(b.position.x - 4.0, b.position.z - 10.0, b.size.x + 8.0, b.size.z + 16.0))
	return true


static func _flat_area(v: PackedVector3Array) -> float:
	var sum := 0.0
	for t in range(0, v.size() - 2, 3):
		var n := (v[t + 1] - v[t]).cross(v[t + 2] - v[t])
		if absf(n.y) > 0.6 * n.length(): sum += absf(n.y) * 0.5
	return sum


## The round place at the start and those where paths meet are pictures of their own, a little below the paths.
func _circle(v: PackedVector3Array) -> void:
	var b := AABB(v[0], Vector3.ZERO)
	for p in v: b = b.expand(p)
	if v.size() == 12 and b.size.x > b.size.z * 1.5:      # two of them in one piece: the start and the crossing of World 3 (report of 30 Dec)
		for i in 2: _circle(v.slice(i * 6, i * 6 + 6))
		return
	if absf(b.size.x - b.size.z) > 2.0 or b.size.x < 60.0 or fposmod(b.end.y, 16.0) > 2.2: return
	circles.append([Vector2(b.get_center().x, b.get_center().z), 21.0 if b.size.x > 80.0 else 13.0])


func _lay(v: PackedVector3Array) -> void:
	for t in range(0, v.size() - 2, 3):
		var a := v[t]; var b := v[t + 1]; var c := v[t + 2]
		var n := (b - a).cross(c - a)
		if absf(n.y) < 0.6 * n.length(): continue
		left = minf(left, minf(a.x, minf(b.x, c.x))); right = maxf(right, maxf(a.x, maxf(b.x, c.x)))
		var x0 := clampi(int((minf(a.x, minf(b.x, c.x)) - FROM.x) / CELL), 0, SIZE.x - 1); var x1 := clampi(int((maxf(a.x, maxf(b.x, c.x)) - FROM.x) / CELL) + 1, 0, SIZE.x - 1)
		var y0 := clampi(int((minf(a.z, minf(b.z, c.z)) - FROM.y) / CELL), 0, SIZE.y - 1); var y1 := clampi(int((maxf(a.z, maxf(b.z, c.z)) - FROM.y) / CELL) + 1, 0, SIZE.y - 1)
		var all := (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
		if absf(all) < 0.01: continue
		for y in range(y0, y1 + 1):
			var pz := FROM.y + (y + 0.5) * CELL
			for x in range(x0, x1 + 1):
				var px := FROM.x + (x + 0.5) * CELL
				var u := ((px - a.x) * (c.z - a.z) - (pz - a.z) * (c.x - a.x)) / all
				var w := ((b.x - a.x) * (pz - a.z) - (b.z - a.z) * (px - a.x)) / all
				if u < -0.001 or w < -0.001 or u + w > 1.001: continue
				var h := a.y + (b.y - a.y) * u + (c.y - a.y) * w
				var i := y * SIZE.x + x
				if h > high[i]: high[i] = h


## Beside the DS map and behind it everything goes on as at its end.
func _go_on() -> void:
	var x0 := SIZE.x; var x1 := -1
	for x in SIZE.x:
		for y in range(20, SIZE.y - 20):
			if high[y * SIZE.x + x] > NONE:
				x0 = mini(x0, x); x1 = maxi(x1, x)
				break
	if x1 < 0: return
	for y in SIZE.y:
		for x in range(0, x0 + 2): high[y * SIZE.x + x] = high[y * SIZE.x + x0 + 2]
		for x in range(x1 - 1, SIZE.x): high[y * SIZE.x + x] = high[y * SIZE.x + x1 - 2]
	for x in SIZE.x:
		var y := 0
		while y < SIZE.y and high[y * SIZE.x + x] <= NONE: y += 1
		if y >= SIZE.y: continue
		y = mini(y + 3, SIZE.y - 1)
		for k in y: high[k * SIZE.x + x] = high[y * SIZE.x + x]


# ---------------------------------------------------------------- build

## table: {"layers": [{"above", "y", "low", "rim"}]}, lowest first
func build(table: Dictionary) -> void:
	_draw_paths()
	for l: Dictionary in table.layers:
		var f := _field(l.above, l.get("calm", 0.0), table.get("ponds", false))
		var y: float = l.y + LIFT
		layers.append([y, f])
		var loops := _loops(f)
		if shores.is_empty(): shores = loops
		tops.append(_top(f, y))
		cliffs.append(_cliff(loops, y, l.low, l.get("lean", 0.12)))
		rims.append(_rim(loops, y, l.get("rim", "")))
	_draw_shore()


func _cell(p: Vector2) -> Vector2i: return Vector2i(((p - FROM) / CELL).floor())


## Distance to the paths, for one place.
func path_distance(p: Vector2) -> float:
	var q := Vector2i(((p - FROM) / FINE).floor())
	if q.x < 0 or q.y < 0 or q.x >= map.get_width() or q.y >= map.get_height(): return REACH
	return map.get_pixelv(q).r * REACH


# Land where the DS has land. Holes in it are closed: in the Wii U style the paths run over them on the ground.
func _field(above: float, calm: float, ponds := false) -> PackedFloat32Array:
	var w := SIZE.x; var h := SIZE.y
	var land := PackedByteArray()
	land.resize(w * h)
	for i in w * h: land[i] = 255 if high[i] > above else 0
	var outside := PackedByteArray()
	outside.resize(w * h)
	var next := PackedInt32Array()
	for x in w: next.append((h - 1) * w + x)
	if above > 10.0:                    # on top of the land nothing is closed
		next.clear()
		outside.fill(1)
	if ponds and above <= 10.0:           # wide holes in the land stay open: the DS has water in them, with boards across it
		var middle := _wider(land, 3)
		for y in range(12, h - 12):
			for x in range(1, w - 1): if middle[y * w + x] == 0: next.append(y * w + x)
	var tight := _wider(land, 4 if not ponds else 1)          # a gap of less than 9 cells is no way out: cracks in the shore are closed, too
	while next.size():
		var i := next[-1]
		next.resize(next.size() - 1)
		if outside[i] or tight[i]: continue
		outside[i] = 1
		var x := i % w
		if x > 0: next.append(i - 1)
		if x < w - 1: next.append(i + 1)
		if i >= w: next.append(i - w)
		if i < (h - 1) * w: next.append(i + w)
	if above <= 10.0: outside = _wider(outside, 4 if not ponds else 1)
	for i in w * h:
		if land[i] == 0 and outside[i] == 0: land[i] = 255
	var img := Image.create_from_data(w, h, false, Image.FORMAT_L8, land)
	img.convert(Image.FORMAT_RF)
	var soft := 3 if not ponds else 2
	img.resize(w / soft, h / soft, Image.INTERPOLATE_TRILINEAR)
	img.resize(w, h, Image.INTERPOLATE_CUBIC)
	var f := img.get_data().to_float32_array()
	for y in h:
		var z := FROM.y + (y + 0.5) * CELL
		for x in w:
			var i := y * w + x
			if f[i] < 0.02 or f[i] > 0.98: continue
			var px := FROM.x + (x + 0.5) * CELL
			f[i] += (sin(px * 0.085 + sin(z * 0.06) * 2.0) + sin(px * 0.19 + z * 0.13) * 0.6) * 0.11 * (1.0 - calm)
	if layers.is_empty():                  # under a path there is always ground
		for y in h:
			for x in w:
				var i := y * w + x
				if f[i] > 0.95: continue
				var d := path_distance(FROM + Vector2(x + 0.5, y + 0.5) * CELL)
				if d < REACH - 1.0 and _on(Vector2i(x, y), above): f[i] = maxf(f[i], 1.25 - d / (16.0 if not ponds else 11.0))
	return f


# Everything that is not 0 grows by n cells to all sides.
static func _wider(from: PackedByteArray, n: int) -> PackedByteArray:
	var out := from.duplicate()
	for turn in 2:                         # sideways, then up and down
		var by := 1 if turn == 0 else SIZE.x
		var was := out.duplicate()
		for i in was.size():
			if was[i] == 0: continue
			for k in range(-n, n + 1):
				var q := i + k * by
				if q < 0 or q >= was.size() or turn == 0 and q / SIZE.x != i / SIZE.x: continue
				out[q] = 1
	return out


# Is the DS ground around this cell as high as the layer, or a hole in it?
func _on(c: Vector2i, above: float) -> bool:
	for y in range(-5, 6, 5):
		for x in range(-5, 6, 5):
			var q := c + Vector2i(x, y)
			if q.x >= 0 and q.y >= 0 and q.x < SIZE.x and q.y < SIZE.y and high[q.y * SIZE.x + q.x] > above: return true
	return false


func _at(f: PackedFloat32Array, x: int, y: int) -> float: return f[y * SIZE.x + x]
func _spot(x: float, y: float) -> Vector2: return FROM + Vector2(x + 0.5, y + 0.5) * CELL


## The shore as closed lines, land on the left hand. Points on the edges of the grid, made round afterwards.
func _loops(f: PackedFloat32Array) -> Array:
	var follow := {}                   # start of a piece -> its end, by key
	var place := {}
	var w := SIZE.x
	var key := func(x: int, y: int, down: bool) -> int:
		var k := (y * w + x) * 2 + int(down)
		if not place.has(k):
			var a := _at(f, x, y); var b := _at(f, x, y + 1) if down else _at(f, x + 1, y)
			var t := clampf((0.5 - a) / (b - a), 0.02, 0.98)
			place[k] = _spot(x, y + t) if down else _spot(x + t, y)
		return k
	for y in SIZE.y - 1:
		for x in w - 1:
			var c := int(_at(f, x, y) > 0.5) | int(_at(f, x + 1, y) > 0.5) << 1 | int(_at(f, x + 1, y + 1) > 0.5) << 2 | int(_at(f, x, y + 1) > 0.5) << 3
			if c == 0 or c == 15: continue
			# sides: 0 top, 1 right, 2 bottom, 3 left
			for pair: Array in PIECES[c]:
				var ends := []
				for side: int in pair:
					match side:
						0: ends.append(key.call(x, y, false))
						1: ends.append(key.call(x + 1, y, true))
						2: ends.append(key.call(x, y + 1, false))
						3: ends.append(key.call(x, y, true))
				follow[ends[0]] = ends[1]
	var out := []
	while follow.size():
		var line := PackedVector2Array()
		var start: int = follow.keys()[0]
		for k in follow: if not follow.values().has(k): start = k; break
		var k := start
		while follow.has(k):
			line.append(place[k])
			var n: int = follow[k]
			follow.erase(k)
			k = n
		var closed := k == start
		if not closed: line.append(place[k])
		if line.size() < 6: continue
		for i in 2: line = _round(line, closed)
		out.append([line, closed])
	return out

const PIECES := {1: [[0, 3]], 2: [[1, 0]], 3: [[1, 3]], 4: [[2, 1]], 5: [[0, 1], [2, 3]], 6: [[2, 0]], 7: [[2, 3]], 8: [[3, 2]], 9: [[0, 2]], 10: [[1, 2], [3, 0]], 11: [[1, 2]], 12: [[3, 1]], 13: [[0, 1]], 14: [[3, 0]]}


static func _round(l: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := l.size()
	for i in n:
		if not closed and (i == 0 or i == n - 1): out.append(l[i])
		else: out.append((l[posmod(i - 1, n)] + l[i] * 2.0 + l[(i + 1) % n]) * 0.25)
	return out


func _top(f: PackedFloat32Array, y0: float) -> Array:
	var v := PackedVector3Array(); var idx := PackedInt32Array()
	var w := SIZE.x
	for y in SIZE.y - 1:
		var run := -1
		for x in w:
			var c := 0
			if x < w - 1: c = int(_at(f, x, y) > 0.5) | int(_at(f, x + 1, y) > 0.5) << 1 | int(_at(f, x + 1, y + 1) > 0.5) << 2 | int(_at(f, x, y + 1) > 0.5) << 3
			if c == 15:
				if run < 0: run = x
				continue
			if run >= 0:
				var a := _spot(run, y); var b := _spot(x, y + 1)
				var n := v.size()
				for p in [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]: v.append(Vector3(p.x, y0, p.y))
				idx.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
				run = -1
			if c == 0: continue
			var ring := PackedVector2Array()
			var q := [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 1, y + 1), Vector2i(x, y + 1)]
			for i in 4:
				var a: Vector2i = q[i]; var b: Vector2i = q[(i + 1) % 4]
				var fa := _at(f, a.x, a.y); var fb := _at(f, b.x, b.y)
				if fa > 0.5: ring.append(_spot(a.x, a.y))
				if (fa > 0.5) != (fb > 0.5): ring.append(_spot(a.x, a.y).lerp(_spot(b.x, b.y), clampf((0.5 - fa) / (fb - fa), 0.02, 0.98)))
			var n := v.size()
			for p in ring: v.append(Vector3(p.x, y0, p.y))
			for i in range(1, ring.size() - 1): idx.append_array([n, n + i, n + i + 1])
	return [v, idx]


## A wall along the shore. UV: along it and down, both in DS pixels.
func _cliff(loops: Array, y0: float, low: float, lean: float) -> Array:
	var v := PackedVector3Array(); var nrm := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array()
	for l: Array in loops:
		var line: PackedVector2Array = l[0]
		var n := line.size()
		var along := 0.0
		var first := v.size()
		var count := n + int(l[1])
		for i in count:
			var p := line[i % n]
			var out := _outward(line, i % n, l[1])
			for k in 3:
				var t := k * 0.5
				v.append(Vector3(p.x, lerpf(y0, low, t), p.y) + Vector3(out.x, 0, out.y) * ((y0 - low) * lean * t * t - 0.4))
				nrm.append(Vector3(out.x, lean, out.y).normalized())
				uv.append(Vector2(along, (y0 - low) * t))
			along += p.distance_to(line[(i + 1) % n])
		for i in count - 1:
			for k in 2:
				var a := first + i * 3 + k
				idx.append_array([a, a + 1, a + 4, a, a + 4, a + 3])
	return [v, nrm, uv, idx]


static func _outward(l: PackedVector2Array, i: int, closed: bool) -> Vector2:
	var n := l.size()
	var a := l[posmod(i - 1, n)] if closed or i > 0 else l[i]
	var b := l[(i + 1) % n] if closed or i < n - 1 else l[i]
	var d := (b - a).normalized()
	return Vector2(d.y, -d.x)


## What hangs over the edge. "grass": two rows of pointed leaves, "snow" and "sand": a soft lip with drops. COLOR.r: how bright, UV as on the top.
func _rim(loops: Array, y0: float, kind: String) -> Array:
	var v := PackedVector3Array(); var nrm := PackedVector3Array(); var col := PackedColorArray(); var idx := PackedInt32Array()
	if kind == "" or kind == "puffs": return [v, nrm, col, idx]      # puffs are things, see wiiu_map.gd
	for l: Array in loops:
		var line: PackedVector2Array = l[0]
		var steps := _even(line, l[1], 5.2 if kind == "grass" else 3.0)
		if kind == "grass":
			for row in 2:
				for i in steps.size() - 1:
					var a := steps[i]; var b := steps[i + 1]
					if row == 0: a = a.lerp(b, 0.5); b = b.lerp(b + (steps[i + 1] - steps[i]), 0.5)
					if path_distance(a) < 9.0: continue             # a path runs over the edge here
					var d := (b - a).normalized(); var o := Vector2(d.y, -d.x)
					var r := fposmod(sin(i * 12.9898 + row * 7.1) * 43758.5, 1.0)
					var long := (9.0 if row == 0 else 6.0) + 3.0 * r
					var mid := (a + b) * 0.5; var half := a.distance_to(b) * 0.62
					var up := y0 + 0.06 + 0.06 * row
					var n := v.size()
					var out := 1.0 + row * 1.0
					var g := [Vector3(mid.x - d.x * half * 0.7, up, mid.y - d.y * half * 0.7) - _flat(o) * 0.8, Vector3(mid.x + d.x * half * 0.7, up, mid.y + d.y * half * 0.7) - _flat(o) * 0.8,
						Vector3(mid.x - d.x * half, up - long * 0.38, mid.y - d.y * half) + _flat(o) * out, Vector3(mid.x + d.x * half, up - long * 0.38, mid.y + d.y * half) + _flat(o) * out,
						Vector3(mid.x, up - long, mid.y) + _flat(o) * (out + 1.4), Vector3(mid.x, up - long * 0.3, mid.y) + _flat(o) * (out + 1.0)]
					v.append_array(PackedVector3Array(g))
					for k in 6:
						nrm.append((_flat(o) + Vector3.UP * (1.2 if k < 2 else 0.35)).normalized())
						var bright: float = [1.0, 1.0, 0.74, 0.60, 0.46, 0.86][k] * (0.72 if row == 0 else 1.0)
						col.append(Color(bright, bright, bright))
					idx.append_array([n, n + 5, n + 2, n, n + 1, n + 5, n + 1, n + 3, n + 5, n + 2, n + 5, n + 4, n + 5, n + 3, n + 4])
		else:
			var first := v.size()
			for i in steps.size():
				var a := steps[i]; var b := steps[mini(i + 1, steps.size() - 1)]
				if i == steps.size() - 1: b = a + (a - steps[i - 1])
				var d := (b - a).normalized(); var o := Vector2(d.y, -d.x)
				var drop := 4.0 + 2.6 * absf(sin(i * 0.62)) + 1.6 * sin(i * 0.23 + 1.0)
				var p := [[-0.6, 0.05, 1.0], [0.8, -0.4, 1.0], [2.2, -2.2, 0.92], [1.8, -drop, 0.72], [0.2, -drop - 0.8, 0.5]]
				for q: Array in p:
					v.append(Vector3(a.x, y0 + q[1], a.y) + _flat(o) * q[0])
					nrm.append((_flat(o) * maxf(q[0] + 2.0, 0.2) + Vector3.UP * (2.5 + q[1])).normalized())
					col.append(Color(q[2], q[2], q[2]))
			for i in steps.size() - 1:
				for k in 4:
					var a := first + i * 5 + k
					idx.append_array([a, a + 1, a + 6, a, a + 6, a + 5])
	return [v, nrm, col, idx]


static func _flat(o: Vector2) -> Vector3: return Vector3(o.x, 0, o.y)


static func _even(line: PackedVector2Array, closed: bool, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	var left_over := step
	var n := line.size()
	for i in n - 1 + int(closed):
		var a := line[i]; var b := line[(i + 1) % n]
		var long := a.distance_to(b)
		var at := left_over
		while at <= long:
			out.append(a.lerp(b, at / maxf(long, 0.001)))
			at += step
		left_over = at - long
	return out


# ---------------------------------------------------------------- pictures from above

func _draw_paths() -> void:
	var w := int(SIZE.x * CELL / FINE); var h := int(SIZE.y * CELL / FINE)
	var near := PackedFloat32Array(); near.resize(w * h); near.fill(REACH)
	var data := PackedByteArray(); data.resize(w * h * 4)
	for i in w * h: data[i * 4] = 255
	var put := func(p: Vector2, along: float, id: int, back: float, reach: float) -> void:       # back: a circle is a path around its middle that is farther away
		var c := (p - FROM) / FINE
		var r := int(ceilf(reach / FINE))
		for y in range(maxi(0, int(c.y) - r), mini(h, int(c.y) + r + 1)):
			for x in range(maxi(0, int(c.x) - r), mini(w, int(c.x) + r + 1)):
				var away := (Vector2(x + 0.5, y + 0.5) - c) * FINE
				var d := maxf(away.length() - back, 0.0)
				var i := y * w + x
				if d >= near[i]: continue
				near[i] = d
				var t := along if back == 0.0 else fposmod(away.angle() / TAU * roundf(TAU * (back + HALF) / STRIP * 2.0) * 0.5 * STRIP, STRIP)
				var a := t / STRIP * TAU
				data[i * 4] = int(d / REACH * 255.0)
				data[i * 4 + 1] = int(cos(a) * 127.0 + 128.0)
				data[i * 4 + 2] = int(sin(a) * 127.0 + 128.0)
				data[i * 4 + 3] = id
	for c: Array in circles: put.call(c[0], 0.0, _path_at(c[0]), c[1] - HALF, c[1] - HALF + REACH)
	for n in paths.size():
		var line: PackedVector2Array = _even(_corners(paths[n][1]), false, 1.0)
		for i in range(0, line.size(), 1): put.call(line[i], float(i), n, 0.0, REACH)
	map = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)


## Corners get a radius, as over there.
static func _corners(l: PackedVector2Array) -> PackedVector2Array:
	var out := _even(l, false, 2.0)
	for i in 5: out = _round(out, false)
	return out


func _path_at(p: Vector2) -> int:
	var best := 0; var most := 1e9
	for n in paths.size():
		var line: PackedVector2Array = paths[n][1]
		var d := minf(line[0].distance_to(p), line[-1].distance_to(p))
		if d < most: most = d; best = n
	return best


func _draw_shore() -> void:
	var f: PackedFloat32Array = layers[0][1]
	var img := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RF, f.to_byte_array())
	img.convert(Image.FORMAT_L8)
	var wide := img.duplicate()
	for i in 2:
		wide.resize(SIZE.x / 6, SIZE.y / 6, Image.INTERPOLATE_TRILINEAR)
		wide.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_CUBIC)
	var a := img.get_data(); var b: PackedByteArray = wide.get_data()
	var both := PackedByteArray()
	both.resize(a.size() * 2)
	for i in a.size():
		both[i * 2] = a[i]
		both[i * 2 + 1] = b[i]
	shore = Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RG8, both)


## Height of the land here, NONE beside it.
func height(p: Vector2) -> float:
	var c := _cell(p)
	if c.x < 1 or c.y < 1 or c.x >= SIZE.x - 1 or c.y >= SIZE.y - 1: return NONE
	for i in range(layers.size() - 1, -1, -1):
		if (layers[i][1] as PackedFloat32Array)[c.y * SIZE.x + c.x] > 0.5: return layers[i][0]
	return NONE


## Is there land of any height this close?
func near_land(p: Vector2, r: float) -> bool:
	if height(p) > NONE: return true
	for a in 12:
		if height(p + Vector2.from_angle(a * TAU / 12.0) * r) > NONE: return true
	return false


## Is there level ground of this height all around?
func level(p: Vector2, r: float, y: float) -> bool:
	for a in 8:
		if height(p + Vector2.from_angle(a * TAU / 8.0) * r) != y: return false
	return height(p) == y
