extends RefCounted
## Fixed shapes out of the player's Wii U files, for things that the level builds itself: the vine one climbs, and the wooden board that hangs
## on ropes. No bones, one mesh for each length. null = the files are not there, then the shared shapes stand in.

const Library := preload("library.gd")
const HEAD := "mat_block_tsuta_head"
const NECK := -8.5             # here the vine ends and its flower begins
const PERIOD := 16.0           # the vine looks the same again after so much
const LONGEST := 416.0
const WOOD := ["lift_han_wood_L", "lift_han_wood_M", "lift_han_wood_R"]

static var _parts := {}        # archive -> {model: [[material, picture, places, normals, picture places, corners, its edges], ..]}
static var _made := {}
static var _paints := {}
static var _lock := Mutex.new()


## The files are small, but reading them takes longer than a picture. So it is done when a level begins, on a thread of the engine.
static func prepare() -> void:
	WorkerThreadPool.add_task(func() -> void:
		for archive: String in ["block_tsuta", "lift_han_wood"]: _read(archive), false, "Wii U shapes")


static func _read(archive: String) -> Dictionary:
	_lock.lock()
	if not _parts.has(archive):
		_parts[archive] = {}
		var root := Library._find_root("wiiu")
		var path := Library.folder_of("wiiu", root).path_join(archive + ".szs") if root != "" else ""
		var files: Dictionary = Library._contents(path) if path != "" and FileAccess.file_exists(path) else {}
		var readers := []
		for f in files:
			var r = Library._reader(files[f])
			if r: readers.append(r)
		for r in readers:
			for q in readers:
				if q != r: r.others.append(q)
			for name: String in r.model_names():
				var d = r.model(name)
				if d == null: continue
				var list := []
				for s in d.surfaces:
					var m: Dictionary = d.materials[s.material]
					var colour := ""; var wrap := [1, 1]
					for t in m.textures:
						if t.role == "color" and colour == "":
							colour = t.name
							wrap = t.wrap
					var img: Image = d.texture_source.image(colour, "") if colour != "" and d.texture_source else null
					if img != null:
						img = img.duplicate()
						if not img.is_compressed() and not img.has_mipmaps(): img.generate_mipmaps()
					list.append([m.name, img, s.pos, s.nrm, s.uv[0] if s.uv.size() else PackedVector2Array(), s.idx, wrap])
				_parts[archive][name] = list
	var out: Dictionary = _parts[archive]
	_lock.unlock()
	return out


## The vine without its flower: the upper end is y = 0, its middle x = 0.
static func vine(high: float) -> ArrayMesh:
	var key := "vine %d" % roundi(high)
	if not _made.has(key):
		var list: Array = _read("block_tsuta").get("block_tsuta", [])
		var by := {}
		var from := 0.0
		while from < high and not list.is_empty():
			var part := minf(LONGEST, high - from)
			for p: Array in list:
				if p[0] != HEAD: _take(by, p, Transform3D(Basis.IDENTITY, Vector3(0, -NECK - from, 0)), Vector2(-from - part, -from))
			from += part
		_made[key] = _mesh(by)
	return _made[key]


## Its flower, around the middle of the DS picture of it.
static func vine_head() -> ArrayMesh:
	if not _made.has("head"):
		var by := {}
		for p: Array in _read("block_tsuta").get("block_tsuta", []):
			if p[0] == HEAD: _take(by, p, Transform3D(Basis.IDENTITY, Vector3(0, -NECK - 8.0, 0)))
		_made["head"] = _mesh(by)
	return _made["head"]


## Peach's castle of the world map, standing on y = 0
static func castle() -> ArrayMesh:
	if not _made.has("castle"):
		var by := {}
		for p: Array in _read("cobPeachCastle").get("cobPeachCastle", []): _take(by, p, Transform3D.IDENTITY)
		_made["castle"] = _mesh(by)
	return _made["castle"]


## A board so many tiles long, its middle is 0.
static func board(tiles: int) -> ArrayMesh:
	var key := "board %d" % tiles
	if not _made.has(key):
		var by := {}
		var models := _read("lift_han_wood")
		for i in tiles:
			for p: Array in models.get(WOOD[0 if i == 0 else 2 if i == tiles - 1 else 1], []):
				_take(by, p, Transform3D(Basis.from_scale(Vector3(1, 1, 0.45)), Vector3((i + 0.5 - tiles * 0.5) * 16.0, 0, 0)))
		_made[key] = _mesh(by)
	return _made[key]


# One part of a model into the mesh. between: only what lies there (lowest, highest), the rest is cut off.
static func _take(by: Dictionary, p: Array, at: Transform3D, between := Vector2(-INF, INF)) -> void:
	var into: Array = by.get_or_add(p[0], [p[1], PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), p[6]])
	var turn := at.basis.inverse().transposed()
	var pos: PackedVector3Array = p[2]; var nrm: PackedVector3Array = p[3]; var uv: PackedVector2Array = p[4]; var idx: PackedInt32Array = p[5]
	for k in range(0, idx.size(), 3):
		var corners := []
		for i in 3:
			var n: int = idx[k + i]
			corners.append([at * pos[n], (turn * nrm[n]).normalized() if n < nrm.size() else Vector3.BACK, uv[n] if n < uv.size() else Vector2.ZERO])
		var lo := minf(corners[0][0].y, minf(corners[1][0].y, corners[2][0].y)); var hi := maxf(corners[0][0].y, maxf(corners[1][0].y, corners[2][0].y))
		if hi < between.x or lo > between.y: continue
		if lo < between.x: corners = _cut(corners, between.x, 1.0)
		if hi > between.y: corners = _cut(corners, between.y, -1.0)
		for i in range(2, corners.size()):
			for c: Array in [corners[0], corners[i - 1], corners[i]]:
				into[1].append(c[0]); into[2].append(c[1]); into[3].append(c[2])


static func _cut(corners: Array, y: float, side: float) -> Array:
	var out := []
	for i in corners.size():
		var a: Array = corners[i]; var b: Array = corners[(i + 1) % corners.size()]
		var da: float = (a[0].y - y) * side; var db: float = (b[0].y - y) * side
		if da >= 0.0: out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			var t := da / (da - db)
			out.append([a[0].lerp(b[0], t), a[1].lerp(b[1], t), a[2].lerp(b[2], t)])
	return out


static func _mesh(by: Dictionary) -> ArrayMesh:
	var m := ArrayMesh.new()
	for name: String in by:
		var p: Array = by[name]
		if p[1].is_empty(): continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p[1]; a[Mesh.ARRAY_NORMAL] = p[2]; a[Mesh.ARRAY_TEX_UV] = p[3]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, _paint(name, p[0], p[4]))
	return m if m.get_surface_count() else null


static func _paint(name: String, img: Image, wrap: Array) -> ShaderMaterial:
	if not _paints.has(name):
		var m := ShaderMaterial.new()
		m.shader = preload("shaders/wiiu_shape.gdshader")
		if img: m.set_shader_parameter("picture", ImageTexture.create_from_image(img))
		m.set_shader_parameter("wrap", Vector2i(wrap[0], wrap[1]))
		_paints[name] = m
	return _paints[name]
