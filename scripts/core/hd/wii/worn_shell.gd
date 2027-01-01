extends RefCounted
## The blue shell on a player's back in the Wii U style. That game has no shell suit, but the shell of its Koopas has the same parts as the one of the DS:
## plates, a white rim, a belly with holes for arms and legs. The shape stays that of the DS, because it was made for a player and his arms go through its
## holes. It is painted with the shell of the Wii U game in blue, out of the player's own files, in far more dots than the DS has
## (reports of 30 and 31 Dec: first a shell without holes, then one that sat badly, then the old picture of the DS again).

const BACK := 320                 # dots of the picture of the plates
const FINER := 6                  # so many times finer is the picture of the rest
const INWARD := 0.93              # the plates of the DS end a little farther in: nothing of the rim on them
const PLATE := Color(0.91, 0.81, 0.557); const LINE := Color(0.745, 0.643, 0.408); const INSIDE := Color(0.227, 0.173, 0.125); const RIM := Color(0.98, 0.973, 0.965)


## ds: the model of the DS (ds_model.gd). parts: the shell of the Koopas as wiiu_shapes.gd reads it. A model like ds, or null when something is missing.
static func painted(ds: RefCounted, parts: Array) -> RefCounted:
	if ds == null or ds.data == null or ds._images.is_empty() or ds.data.surfaces.size() != 1 or parts.is_empty() or parts[0][1] == null: return null
	var old: Image = ds._images[0].duplicate()
	old.convert(Image.FORMAT_RGBA8)
	var out := _copy(ds)
	out._images = [_rest(old), _plates(parts[0])] as Array[Image]
	var s: Dictionary = out.data.surfaces[0]
	var box := AABB(s.pos[0], Vector3.ZERO)
	for p: Vector3 in s.pos: box = box.expand(p)
	var back := PackedInt32Array(); var rest := PackedInt32Array()
	for t in range(0, s.idx.size(), 3):
		var uv: Vector2 = (s.uv[0][s.idx[t]] + s.uv[0][s.idx[t + 1]] + s.uv[0][s.idx[t + 2]]) / 3.0
		var c := old.get_pixel(clampi(int(fposmod(uv.x, 1.0) * old.get_width()), 0, old.get_width() - 1), clampi(int(fposmod(uv.y, 1.0) * old.get_height()), 0, old.get_height() - 1))
		for k in 3: (back if c.b > c.r + 0.16 else rest).append(s.idx[t + k])
	if back.is_empty() or rest.is_empty(): return null
	var plates := s.duplicate(true)
	var seen := PackedVector2Array()
	for p: Vector3 in s.pos:      # seen from behind: x goes up along the back, z to the side
		seen.append(Vector2(0.5, 0.5) + Vector2((p.z - box.position.z) / box.size.z - 0.5, 0.5 - (p.x - box.position.x) / box.size.x) * INWARD)
	plates.uv = [seen]; plates.idx = back; plates.material = out.data.materials.size()
	s.idx = rest
	var m: Dictionary = out.data.materials[s.material].duplicate(true)
	m.name = "m%d" % plates.material
	m.textures = [{"name": "1", "palette": "", "wrap": [0, 0]}]
	out.data.materials.append(m)
	out.data.surfaces.append(plates)
	return out


static func _copy(ds: RefCounted) -> RefCounted:
	var out: RefCounted = ds.get_script().new()
	out.data = ds.data.get_script().new()
	for p in ds.data.get_property_list():
		if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: continue
		var v = ds.data.get(p.name)
		out.data.set(p.name, v.duplicate(true) if v is Array or v is Dictionary else v)
	out.data.texture_source = out
	out._rests = ds._rests
	out._images = ds._images.duplicate()
	return out


## For shoulders that are narrower than Mario's, by = 0.5 .. 1: the back, the rim and the holes, which are where the arms are. The belly in front (y) stays as wide,
## else his clothes come through. z goes to the side
static func narrower(ds: RefCounted, by: float) -> RefCounted:
	if ds == null or ds.data == null: return ds
	var out := _copy(ds)
	for s in out.data.surfaces:
		var pos: PackedVector3Array = s.pos; var nrm: PackedVector3Array = s.nrm
		for i in pos.size():
			var here := lerpf(by, 1.0, smoothstep(-0.6, 1.6, pos[i].y))
			pos[i].z *= here
			nrm[i] = Vector3(nrm[i].x, nrm[i].y, nrm[i].z / here).normalized()
		s.pos = pos; s.nrm = nrm
	return out


# The Koopa shell seen from behind, in blue. It lies on its belly in the file: y up, the hole for the head at z
static func _plates(part: Array) -> Image:
	var from: Image = part[1].duplicate()
	if from.is_compressed() and from.decompress() != OK: return part[1]
	from.clear_mipmaps(); from.convert(Image.FORMAT_RGBA8)
	var pos: PackedVector3Array = part[2]; var uv: PackedVector2Array = part[4]; var idx: PackedInt32Array = part[5]
	var box := AABB(pos[0], Vector3.ZERO)
	for p in pos: box = box.expand(p)
	var out := Image.create_empty(BACK, BACK, false, Image.FORMAT_RGBA8)
	out.fill(RIM)
	var high := PackedFloat32Array(); high.resize(BACK * BACK); high.fill(-INF)
	for t in range(0, idx.size(), 3):
		var q := PackedVector2Array()
		for k in 3:
			var p := pos[idx[t + k]]
			q.append(Vector2((p.x - box.position.x) / box.size.x, 1.0 - (p.z - box.position.z) / box.size.z) * (BACK - 1))
		var area := (q[1].y - q[2].y) * (q[0].x - q[2].x) + (q[2].x - q[1].x) * (q[0].y - q[2].y)
		if absf(area) < 1e-6: continue
		for y in range(int(minf(q[0].y, minf(q[1].y, q[2].y))), int(maxf(q[0].y, maxf(q[1].y, q[2].y))) + 1):
			for x in range(int(minf(q[0].x, minf(q[1].x, q[2].x))), int(maxf(q[0].x, maxf(q[1].x, q[2].x))) + 1):
				var a := ((q[1].y - q[2].y) * (x - q[2].x) + (q[2].x - q[1].x) * (y - q[2].y)) / area
				var b := ((q[2].y - q[0].y) * (x - q[2].x) + (q[0].x - q[2].x) * (y - q[2].y)) / area
				var c := 1.0 - a - b
				if a < -0.001 or b < -0.001 or c < -0.001: continue
				var h := a * pos[idx[t]].y + b * pos[idx[t + 1]].y + c * pos[idx[t + 2]].y
				if h <= high[y * BACK + x]: continue
				high[y * BACK + x] = h
				out.set_pixel(x, y, _blue(_at(from, uv[idx[t]] * a + uv[idx[t + 1]] * b + uv[idx[t + 2]] * c, part[6])))
	out.generate_mipmaps()
	return out


# wrap: 2 = there and back, as the file says
static func _at(img: Image, uv: Vector2, wrap: Array) -> Color:
	var u := absf(fposmod(uv.x + 1.0, 2.0) - 1.0) if wrap[0] == 2 else fposmod(uv.x, 1.0)
	var v := absf(fposmod(uv.y + 1.0, 2.0) - 1.0) if wrap[1] == 2 else fposmod(uv.y, 1.0)
	var x := clampf(u * img.get_width() - 0.5, 0.0, img.get_width() - 1.001); var y := clampf(v * img.get_height() - 0.5, 0.0, img.get_height() - 1.001)
	var i := int(x); var j := int(y)
	return img.get_pixel(i, j).lerp(img.get_pixel(i + 1, j), x - i).lerp(img.get_pixel(i, j + 1).lerp(img.get_pixel(i + 1, j + 1), x - i), y - j)


static func _blue(c: Color) -> Color:
	return Color.from_hsv(0.615, minf(c.s, 0.82), minf(c.v * 1.15, 1.0)) if c.s > 0.4 and (c.h > 0.18 or c.h < 0.04) else Color(c.r, c.g, c.b)


# The picture of the DS with belly, holes and rim, finer and in the colours of the Wii U shell
static func _rest(old: Image) -> Image:
	var w := old.get_width(); var h := old.get_height(); var side := 8
	var wide := Image.create_empty(w + 2 * side, h + 2 * side, false, Image.FORMAT_RGBA8)      # it goes on at its edges
	for y in wide.get_height(): for x in wide.get_width(): wide.set_pixel(x, y, old.get_pixel(posmod(x - side, w), posmod(y - side, h)))
	wide.resize(wide.get_width() * 2, wide.get_height() * 2, Image.INTERPOLATE_BILINEAR)
	wide.resize(wide.get_width() * FINER / 2, wide.get_height() * FINER / 2, Image.INTERPOLATE_CUBIC)
	var out := wide.get_region(Rect2i(side * FINER, side * FINER, w * FINER, h * FINER))
	for y in out.get_height():
		for x in out.get_width():
			var c := out.get_pixel(x, y)
			var light := maxf(c.r, maxf(c.g, c.b))
			var col := LINE.lerp(PLATE, clampf((light - 0.59) / 0.29, 0.0, 1.0))
			col = col.lerp(RIM * clampf(light, 0.55, 1.0), clampf((0.25 - c.s) / 0.12, 0.0, 1.0)).lerp(INSIDE, smoothstep(0.0, 1.0, (0.37 - light) / 0.235))
			col.a = 1.0
			out.set_pixel(x, y, col)
	out.generate_mipmaps()
	return out
