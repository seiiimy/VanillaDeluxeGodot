extends RefCounted
## Fixed shapes out of the player's Wii U files, for things that the level builds itself: the vine one climbs, and the wooden board that hangs
## on ropes. No bones, one mesh for each length. null = the files are not there, then the shared shapes stand in.

const Library := preload("library.gd")
const HEAD := "mat_block_tsuta_head"
const NECK := -8.5             # here the vine ends and its flower begins
const PERIOD := 16.0           # the vine looks the same again after so much
const LONGEST := 416.0
const SNOW := "toride_snow_model"      # a second skin over the castle
const DOOR := 3.2              # right of this the castle hides who has gone in, see HdThings.FORT_FRONT
## The flags at the end of a level -> [picture on it, below it]. 0 to 3: who put it up (Mario, Luigi, the yellow and the blue Toad)
const FLAGS := {"flag": ["goal_flag.0", "141416"], "flag_red": ["goal_flag.1", "c41212"], "0": ["goal_flag_player.1", "d81c1c"], "1": ["goal_flag_player.2", "2aa52e"],
	"2": ["goal_flag_player.3", "f7b21e"], "3": ["goal_flag_player.4", "3f7cf0"]}
const WOOD := ["lift_han_wood_L", "lift_han_wood_M", "lift_han_wood_R"]

static var _parts := {}        # archive -> {model: [[material, picture, places, normals, picture places, corners, its edges], ..]}
static var _made := {}
static var _flags := {}        # name -> Image
static var _paints := {}
static var _lock := Mutex.new()


## The files are small, but reading them takes longer than a picture. So it is done when a level begins, on a thread of the engine.
static func prepare() -> void:
	WorkerThreadPool.add_task(func() -> void:
		for archive: String in ["block_tsuta", "lift_han_wood", "goal_set", "obj_chikuwa_block"]: _read(archive)
		_lock.lock()
		if _fire == null:
			var root := Library._find_root("wiiu")
			_fire = WiiUFiles.fireball_image(root) if root != "" else null
		_lock.unlock(), false, "Wii U shapes")


static var _fire: Image

## The fire ball, as large as a ball with the radius 1
static func fire() -> Mesh:
	if not _made.has("fire"):
		if _fire == null: return null
		var img := _fire.duplicate() as Image
		img.generate_mipmaps()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.56, 2.56)
		var m := ShaderMaterial.new()
		m.shader = preload("shaders/wiiu_fire.gdshader")
		m.set_shader_parameter("picture", ImageTexture.create_from_image(img))
		quad.material = m
		_made["fire"] = quad
	return _made["fire"]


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
					list.append([m.name, img, s.pos, s.nrm, s.uv[-1] if s.uv.size() else PackedVector2Array(), s.idx, wrap, d.bone_name[s.bone] if s.bone < d.bone_name.size() else "", m.get("cutout", false) or m.get("soft", false)])
				if archive == "goal_set" and d.texture_source and _flags.is_empty():
					for k: String in FLAGS: _flags[k] = d.texture_source.image(FLAGS[k][0], "")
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


const SINKS := 4.0        # the castle stands in the grass. On it one saw the meadow below its walls and its door (report of 30 Dec)
const BACK := 16.0        # so far back that its round wall does not come through the grass

## The end of a level: "fort", "fort_front" (its wall right of the door), "pole_foot", and one tile of the pole ("pole", "pole_ball")
static func goal(part: String) -> ArrayMesh:
	if not _made.has(part):
		var all := _read("goal_set"); var by := {}
		match part:
			"fort", "fort_front":
				for p: Array in all.get("toride_std", []):
					if p[7] != SNOW: _take(by, p, Transform3D(Basis(), Vector3(0, -SINKS, -BACK)), Vector2(DOOR, INF) if part == "fort_front" else Vector2(-INF, INF), 0)
				if part == "fort_front": by = _above(by, 3.0)      # nearer to the camera, it reached down over the grass. The castle stands behind it
			"pole_foot":
				for p: Array in all.get("baseA", []): _take(by, p, Transform3D.IDENTITY)
			"pole": _pole(by, all, 0.0, 16.0, 1.0)
			"pole_ball": _pole(by, all, 56.0, 80.0, 1.0)
		_made[part] = _mesh(by)
		if part == "fort_front" and _made[part]: _made[part].set_meta("back", BACK)
	return _made[part]


static func _pole(by: Dictionary, all: Dictionary, from: float, to: float, size: float, below := 0.0, z := 0.0) -> void:
	for p: Array in all.get("goal_flag", []):
		if p[0] == "mat_goal_pole": _take(by, p, Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(0, -from * size, z)), Vector2(-below, (to - from) * size))


## The cloth of the goal pole ("flag", "flag_red"), as the DS model of it lies. Or the flag that goes up on the castle, who = see FLAGS
static func flag(name: String, who := 0) -> ArrayMesh:
	var key := name if name != "flag_win" else str(who)
	if not _made.has("cloth " + key):
		var all := _read("goal_set"); var by := {}; var win := name == "flag_win"
		if win: _pole(by, all, 22.0, 80.0, 0.85, 15.0, -BACK)      # on the roof, the battlements of the front hide its foot. below: down behind the battlements. It ended above them, in the air (report of 30 Dec)
		var turn := Basis(Vector3(0, 0, 0.85), Vector3(0, 0.85, 0), Vector3(-0.85, 0, 0)) if win else Basis.from_scale(Vector3(1.0, 1.25, 1.28))
		for p: Array in all.get("goal_flag_player" if win else "goal_flag", []):
			if p[0] == "mat_goal_pole": continue
			var q := p.duplicate()
			q[0] = "cloth " + key
			q[1] = _flags.get(key)
			q[6] = [0, 0]
			_take(by, q, Transform3D(turn, Vector3(0, -22.0 * 0.85, -BACK) if win else Vector3(0, 1.5 - 49.75 * 1.25, 0)))
		_made["cloth " + key] = _mesh(by)
		if _paints.has("cloth " + key):
			_paints["cloth " + key].set_shader_parameter("cloth", Color(Color.html(FLAGS[key][1]), 1.0))
			if win: _paints["cloth " + key].set_shader_parameter("wave", 2.2)
	return _made["cloth " + key]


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


## The block that falls when one stands on it, its middle is 0. red: somebody does (3-4, reports of 30 Dec: it looked like a coin that lies on its side)
static func donut(red := false) -> ArrayMesh:
	var key := "donut red" if red else "donut"
	if not _made.has(key):
		var by := {}
		for p: Array in _read("obj_chikuwa_block").get("obj_chikuwa_block", []):
			var q := p.duplicate()
			if red: q[0] = "red " + q[0]
			_take(by, q, Transform3D.IDENTITY)
			if red and not _paints.has(q[0]): _paint(q[0], q[1], q[6], q[8]).set_shader_parameter("glow", Color(0.93, 0.10, 0.07, 0.93))
		_made[key] = _mesh(by)
	return _made[key]


## The blue shell as a prize, so wide, its middle is 0: the shell of the Koopas of that game, painted blue as everywhere else
static func shell(wide: float) -> ArrayMesh:
	if not _made.has("shell"):
		var by := {}; var parts: Array = _read("nokonokoA").get("nokonoko_shell", [])
		var box := AABB()
		for p: Array in parts:
			for v: Vector3 in p[2]: box = AABB(v, Vector3.ZERO) if box == AABB() else box.expand(v)
		if parts.size() and box.size.x > 0.0:
			var size := wide / box.size.x
			for p: Array in parts:
				var q := p.duplicate()
				q[0] = "shell " + q[0]
				q[1] = _in_blue(p[1])
				_take(by, q, Transform3D(Basis.from_scale(Vector3.ONE * size), -box.get_center() * size))
		_made["shell"] = _mesh(by)
	return _made["shell"]


static func _in_blue(from: Image) -> Image:
	if from == null: return null
	var img := from.duplicate() as Image
	if img.is_compressed() and img.decompress() != OK: return from
	img.clear_mipmaps(); img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.s > 0.4 and (c.h > 0.18 or c.h < 0.04): img.set_pixel(x, y, Color.from_hsv(0.615, minf(c.s, 0.82), minf(c.v * 1.15, 1.0), c.a))
	img.generate_mipmaps()
	return img


## A prize as the picture that game has of it, so high. null = it has none
static func item(name: String, high: float) -> ArrayMesh:
	var key := "item %s %.0f" % [name, high]
	if not _made.has(key):
		_made[key] = null
		var root := Library._find_root("wiiu")
		var path := Library.folder_of("wiiu", root).get_base_dir().get_base_dir().get_base_dir().path_join("menu/%s.png" % name) if root != "" else ""
		var img := Image.load_from_file(path) if path != "" and FileAccess.file_exists(path) else null
		if img:
			img = img.get_region(img.get_used_rect()); img.convert(Image.FORMAT_RGBA8); img.generate_mipmaps()
			var quad := QuadMesh.new(); quad.size = Vector2(high * img.get_width() / img.get_height(), high)
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, quad.get_mesh_arrays())
			var paint := StandardMaterial3D.new()
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; paint.albedo_texture = ImageTexture.create_from_image(img)
			m.surface_set_material(0, paint)
			_made[key] = m
	return _made[key]


# One part of a model into the mesh. between: only what lies there (lowest, highest; along: 0 x, 1 y), the rest is cut off.
static func _take(by: Dictionary, p: Array, at: Transform3D, between := Vector2(-INF, INF), along := 1) -> void:
	var into: Array = by.get_or_add(p[0], [p[1], PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), p[6], p[8]])
	var turn := at.basis.inverse().transposed()
	var pos: PackedVector3Array = p[2]; var nrm: PackedVector3Array = p[3]; var uv: PackedVector2Array = p[4]; var idx: PackedInt32Array = p[5]
	for k in range(0, idx.size(), 3):
		var corners := []
		for i in 3:
			var n: int = idx[k + i]
			corners.append([at * pos[n], (turn * nrm[n]).normalized() if n < nrm.size() else Vector3.BACK, uv[n] if n < uv.size() else Vector2.ZERO])
		var lo := minf(corners[0][0][along], minf(corners[1][0][along], corners[2][0][along])); var hi := maxf(corners[0][0][along], maxf(corners[1][0][along], corners[2][0][along]))
		if hi < between.x or lo > between.y: continue
		if lo < between.x: corners = _cut(corners, between.x, 1.0, along)
		if hi > between.y: corners = _cut(corners, between.y, -1.0, along)
		for i in range(2, corners.size()):
			for c: Array in [corners[0], corners[i - 1], corners[i]]:
				into[1].append(c[0]); into[2].append(c[1]); into[3].append(c[2])


# Only what lies above this height.
static func _above(from: Dictionary, y: float) -> Dictionary:
	var out := {}
	for name: String in from:
		var p: Array = from[name]
		_take(out, [name, p[0], p[1], p[2], p[3], PackedInt32Array(range(p[1].size())), p[4], null, p[5]], Transform3D.IDENTITY, Vector2(y, INF))
	return out


static func _cut(corners: Array, y: float, side: float, along: int) -> Array:
	var out := []
	for i in corners.size():
		var a: Array = corners[i]; var b: Array = corners[(i + 1) % corners.size()]
		var da: float = (a[0][along] - y) * side; var db: float = (b[0][along] - y) * side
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
		m.surface_set_material(m.get_surface_count() - 1, _paint(name, p[0], p[4], p[5]))
	return m if m.get_surface_count() else null


static func _paint(name: String, img: Image, wrap: Array, cut: bool) -> ShaderMaterial:
	if not _paints.has(name):
		var m := ShaderMaterial.new()
		m.shader = preload("shaders/wiiu_shape.gdshader")
		if img: m.set_shader_parameter("picture", ImageTexture.create_from_image(img))
		m.set_shader_parameter("cut", cut)
		m.set_shader_parameter("wrap", Vector2i(wrap[0], wrap[1]))
		_paints[name] = m
	return _paints[name]
