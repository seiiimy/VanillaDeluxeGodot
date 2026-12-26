extends HdWorld
## A level with ground, blocks and distance out of the player's own New Super Mario Bros. U (scripts/core/hd/wii/wiiu_ground.gd and
## wiiu_distance.gd). Pipes, coins and the few things the Wii U game does not have come from the shared shapes.
## Without the files, or for a place the Wii U game does not have, this is the clean style.

const Ground := preload("res://scripts/core/hd/wii/wiiu_ground.gd")
const Distance := preload("res://scripts/core/hd/wii/wiiu_distance.gd")
const Library := preload("res://scripts/core/hd/wii/library.gd")
const CHUNK := 24
const FRONT := 10.0            # the ground is drawn in front of what comes out of it, as in all styles
const PLAIN := "clean"

## DS ground -> level and area of the Wii U game with the same kind of ground
const GROUND := {"nohara": ["1-1", 1], "sabaku": ["2-1", 1], "sabaku_boss": ["2-1", 1], "kaigan": ["3-1", 1], "kaigan2": ["3-1", 1], "kaigan3": ["3-1", 1],
	"setsugen": ["4-1", 1], "setsugen2": ["4-1", 1], "jungle": ["5-1", 1], "kazan": ["6-1", 1], "kazangake": ["6-1", 1], "kazangake2": ["6-1", 1],
	"kumo": ["7-3", 1], "kumo2": ["7-3", 1], "koopa_heigen": ["8-1", 1], "koopa_iwa": ["8-1", 1], "yougan": ["8-2", 1], "yougantate": ["8-4", 1],
	"chika": ["1-2", 2], "chika2": ["1-2", 2], "chika3": ["1-2", 2], "chika4": ["1-2", 2], "suichu": ["3-2", 2], "dokannaka": ["1-2", 2], "dokansoto": ["1-1", 1],
	"toride": ["1-21", 1], "toride_boss": ["1-21", 2], "yakata": ["1-23", 1], "yakata2": ["1-23", 1], "yakata_boss": ["1-23", 1], "obakeyasiki": ["4-20", 1]}
## 7-1 has hardly any walls to learn from. It is only used with files that were read before 1.0.5
const OLDER := {"7-3": ["7-1", 1]}
## DS background -> distant view
## The levels of World 1 of the Wii U game name Isiyama_3 and Isiyama_2, those of the other worlds what stands here for them.
const DISTANCE := {"nohara": "Isiyama_3", "nohara_W1_1": "Isiyama_3", "nohara2": "Isiyama_2", "nohara_VS": "Isiyama_3", "dokansoto": "Isiyama_3", "dokan_W1": "Isiyama_3",
	"sabaku": "Sabaku", "sabaku2": "Sabaku_2", "sabaku3": "Sabaku_2", "sabaku4": "Sabaku", "sabaku5": "Sabaku", "sabaku_boss": "Sabaku", "dokan_W2": "Sabaku",
	"kaigan": "Kaigan", "kaigan2": "Kaigan_2", "dokan_W3": "Kaigan", "setsugen": "Setugen", "setsugen2": "Setugen_2", "setsugen3": "Setugen", "dokan_W5": "Setugen",
	"jungle": "Mori", "jungle2": "Mori_2", "dokan_W4": "Mori", "kazan": "Iwaba", "kazangake": "Iwaba", "kazangake2": "Iwaba_2",
	"kumo": "KumoUe", "kumo2": "KumoUe", "koopa_heigen": "Yougan_Ue", "koopa_iwa": "Yougan_Ue", "yougan": "Yougan", "yougantate": "Yougan",
	"chika": "Tika", "chika2": "Tika_2", "chika3": "Tika_3", "chika4": "Tika", "suichu": "Suityu", "dokannaka": "Tika",
	"toride": "Toride", "toride_boss": "Toride", "yakata": "Siro", "yakata_boss": "Siro", "koopa_shiro": "Siro_2", "obakeyasiki": "Obake", "obake_soto": "Obake_Soto"}
## Its camera is that of the level: a lens of 20 degrees, as near as the picture is high, and it moves along one to one. Where it stands at
## the beginning, and how far the horizon is shifted, was measured in 1-1 of the running Wii U game (two places of the level and the title).
const VIEWS := {"": {"eye": Vector3(-3870, -43, 0), "lens": 20.0, "rate": Vector2(1.0, 1.0), "shift": 0.112}}

var _example: RefCounted
var _far: Distance
var _solid := {}               # cell -> true
var _slopes := {}
var _one_ways := {}
var _pieces := {}              # chunk -> node
var _home := Vector2.ZERO
var _values := {}


static func root() -> String:
	var r := Library._find_root("wiiu")
	return Library.folder_of("wiiu", r).get_base_dir() if r != "" else ""


## Prepares all grounds once, out of the levels: that takes a while, later they are there at once. read: see WiiUFiles.
static func make(read: Callable, folder: String) -> bool:
	var list := []
	for at: Array in GROUND.values():
		if not at in list: list.append(at)
	var fine := []
	fine.resize(list.size())
	var group := WorkerThreadPool.add_group_task(func(i: int) -> void: fine[i] = Ground.make(read, folder, list[i][0], list[i][1]), list.size(), mini(4, list.size()), true, "Wii U grounds")
	WorkerThreadPool.wait_for_group_task_completion(group)
	return fine.all(func(x: Variant) -> bool: return x == true)


func open(from: HdCourse, style := "N_wiiu") -> void:
	var files := root()
	var place := from.tileset.get_slice("_M_", 1) if "_M_" in from.tileset else from.tileset
	var at: Array = GROUND.get(place, [])
	_example = Ground.of(files, at[0], at[1]) if files != "" and not at.is_empty() else null
	if _example == null and files != "" and not at.is_empty() and OLDER.has(at[0]):
		at = OLDER[at[0]]
		_example = Ground.of(files, at[0], at[1])
	if _example == null:
		super.open(from, PLAIN)
		_open_distance(files)
		return
	for c in get_children(): c.queue_free()
	_pieces.clear()
	course = from
	look = theme(style)
	var shapes := Shapes.new(look)
	shapes.tiles = Ground.of(files, at[0], at[1])
	shapes.files = course.files
	_others = HdProps.not_ground(course.behaviour, course.tileset)
	_values = _soil()
	for c: Vector2i in course.cells: _learn(c)
	_ground_again()
	things = HdThings.new()
	add_child(things)
	things.build(course.cells, look, shapes)
	_build_rest(func(c: Vector2i) -> bool: return _solid.has(c))
	_build_sand()
	_open_distance(files)
	if _far == null:                  # the shared distance
		background = HdBackground.new()
		add_child(background)
		_place_background(shapes)


func _place_background(shapes: HdShapes) -> void:
	var view := course.views[0] if not course.views.is_empty() else Rect2i(0, 0, 4096, 512)
	_zone = view
	background.anchor(view)
	var longest := Vector2i(view.end.x, view.size.y)
	for z in course.views: longest = longest.max(z.size)
	background.build(look, shapes, longest.x, -view.end.y + 96.0, longest.y)


func _open_distance(files: String) -> void:
	if files == "": return
	var n := ""
	for word in places(course):
		if word.begins_with("back_"): n = DISTANCE.get(word.trim_prefix("back_"), "")
	if n == "": n = DISTANCE.get(course.tileset, "")
	if n == "": return
	var d := Distance.new()
	var place := (VIEWS[""] as Dictionary).merged(VIEWS.get(n, {}), true)
	if not d.open(files, n, place) and not (n.begins_with("Isiyama") and d.open(files, "Nohara", place)):      # files that were read before 1.0.5
		d.free()
		return
	_far = d
	var view := course.views[0] if not course.views.is_empty() else Rect2i(0, 0, 4096, 512)
	_home = Vector2(view.position.x, -view.end.y + 96.0)
	add_child(_far)
	if background:
		background.queue_free()
		background = null


func solid_cells() -> Dictionary: return super.solid_cells() if ground else _solid


# --- Ground -------------------------------------------------------------------------------------

func _learn(c: Vector2i) -> void:
	var id: int = course.cells.get(c, 0)
	var value: int = _values.get(id, 0)
	_solid.erase(c)
	_slopes.erase(c)
	if id == 0 or value == 0 or not is_ground(id) or HdGround.one_way(value): return
	_solid[c] = true
	if not StyleGround.SLOPES.has(value & 0xff): return      # 10: level ground beside a slope
	if value & 0x200000: _slopes[c] = value & 0xff
	elif value & 0x400000: _slopes[c] = value & 0xff | 64


var _whole := {}               # _solid, and two cells more where the picture of the game ends: the ground goes on there and has no edge

func _go_on(only: Dictionary) -> void:
	for c: Vector2i in only:
		if _solid.has(c): _whole[c] = true
		elif _seen(c): _whole.erase(c)
	if not only.is_empty(): return
	_whole = _solid.duplicate()
	var last: Array = _solid.keys()
	for ring in 2:
		var more := []
		for c: Vector2i in last:
			for n: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if _whole.has(c + n) or _seen(c + n): continue
				_whole[c + n] = true
				more.append(c + n)
		last = more


func _seen(c: Vector2i) -> bool:
	var r := Rect2i(c * 16, Vector2i(16, 16))
	return course.views.any(func(v: Rect2i) -> bool: return v.intersects(r))


func _ground_again(only := {}) -> void:
	_go_on(only)
	var picked: Dictionary = _example.pick(_whole, _slopes, only if not only.is_empty() else _solid)
	if only.is_empty(): _picked = picked
	else:
		for c: Vector2i in only:
			if picked.has(c): _picked[c] = picked[c]
			else: _picked.erase(c)
	var touched := {}
	for c: Vector2i in (only if not only.is_empty() else _picked): touched[floori(c.x / float(CHUNK))] = true
	var by := {}
	for c: Vector2i in _picked:
		var k := floori(c.x / float(CHUNK))
		if touched.has(k):
			if not by.has(k): by[k] = []
			by[k].append(c)
	for k in touched:
		if _pieces.has(k): _pieces[k].queue_free()
		_pieces.erase(k)
		if by.has(k):
			_pieces[k] = _piece(by[k])
			add_child(_pieces[k])


var _picked := {}

func _piece(list: Array) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var slots := {}
	for c: Vector2i in list:
		var s: int = _picked[c] >> 8
		if not slots.has(s): slots[s] = []
		slots[s].append(c)
	for s: int in slots:
		var pos := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array(); var nrm := PackedVector3Array()
		for c: Vector2i in slots[s]:
			var spot := Ground.spot(_picked[c])
			var first := pos.size()
			var lean: Array = StyleGround.SLOPES[_slopes[c] & 63] if _example.leaning.has(c) and _slopes.has(c) else [0, 0]
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				pos.append(Vector3((c.x + q.x) * 16.0, -(c.y + q.y) * 16.0 - lerpf(lean[0], lean[1], q.x), FRONT + (0.1 if lean != [0, 0] else 0.0)))
				uv.append(spot.position + spot.size * q)
				nrm.append(Vector3.BACK)
			idx.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = idx; a[Mesh.ARRAY_NORMAL] = nrm
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, flat(_example.texture(s)))
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static var _flat := {}
static var _shader: Shader

## Pictures of the Wii U game have their light painted in.
static func flat(t: Texture2D) -> ShaderMaterial:
	if not _flat.has(t):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = "shader_type spatial;\nrender_mode unshaded, cull_back, shadows_disabled, depth_draw_opaque;\nuniform sampler2D sheet : source_color, filter_linear, repeat_disable;\nvoid fragment() {\n	vec4 c = texture(sheet, UV);\n	ALBEDO = c.rgb;\n	ALPHA = c.a;\n	ALPHA_SCISSOR_THRESHOLD = 0.5;\n	ALPHA_ANTIALIASING_EDGE = 0.4;\n	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(sheet, 0));\n}"
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("sheet", t)
		_flat[t] = m
	return _flat[t]


func set_tiles(changes: Dictionary) -> void:
	if _example == null:
		super.set_tiles(changes)
		return
	var earth := {}
	for c: Vector2i in changes:
		var id: int = changes[c]
		if id == course.cells.get(c, 0): continue
		if id: course.cells[c] = id
		else: course.cells.erase(c)
		var was := _solid.has(c); var bent: int = _slopes.get(c, -1)
		_learn(c)
		if was != _solid.has(c) or bent != _slopes.get(c, -1):
			for y in range(-2, 3):
				for x in range(-2, 3): earth[c + Vector2i(x, y)] = true
		things.set_tile(c, id)
		if props: props.set_tile(c, id)
	if not earth.is_empty(): _ground_again.call_deferred(earth)


func look_at_view(camera: Vector3, time: float) -> void:
	if _far: _far.look(camera, _home, time)
	if background: super.look_at_view(camera, time)
	else:
		if props: props.look_at_view(time)
		for n in ["coin", "mark", "gold"]: look.material(n).set_shader_parameter("clock", time)


## Blocks as boxes with the pictures of the Wii U game on them. The same shapes are used when a block is hit.
class Shapes extends HdShapes:
	const BLOCKS := {"question": 49, "brick": 48, "used": 50, "stone": 52, "ledge": 51, "red_block": 208, "pyramid": 54}
	const Me := preload("res://scripts/core/hd/world/style_N_wiiu.gd")
	var tiles: RefCounted

	func mesh(name: String) -> ArrayMesh:
		if BLOCKS.has(name) and tiles and tiles.texture(0):
			if not _made.has(name): _made[name] = _box(BLOCKS[name])
			return _made[name]
		return super.mesh(name)

	func _box(id: int) -> ArrayMesh:
		var spot: Rect2 = tiles.spot(id)
		var pos := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array(); var nrm := PackedVector3Array()
		for side in [[Vector3(-8, 8, 8), Vector3(16, 0, 0), Vector3(0, -16, 0), Vector3.BACK]]:
			var first := pos.size()
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				pos.append(side[0] + side[1] * q.x + side[2] * q.y)
				uv.append(spot.position + spot.size * q)
				nrm.append(side[3])
			idx.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = idx; a[Mesh.ARRAY_NORMAL] = nrm
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, Me.flat(tiles.texture(0)))
		return m
