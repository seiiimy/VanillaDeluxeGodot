extends HdWorld
## A level with ground, blocks and distance out of the player's own New Super Mario Bros. U (scripts/core/hd/wii/wiiu_ground.gd and
## wiiu_distance.gd). Pipes, coins and the few things the Wii U game does not have come from the shared shapes.
## Without the files, or for a place the Wii U game does not have (the maze inside of a pipe), this is the clean style.

const Ground := preload("res://scripts/core/hd/wii/wiiu_ground.gd")
const Distance := preload("res://scripts/core/hd/wii/wiiu_distance.gd")
const Library := preload("res://scripts/core/hd/wii/library.gd")
const Paint := preload("res://scripts/core/hd/wii/wiiu_paint.gd")
const Fixed := preload("res://scripts/core/hd/wii/wiiu_shapes.gd")
const CHUNK := 24
const FRONT := 10.0            # the ground is drawn in front of what comes out of it, as in all styles
const PLAIN := "clean"

## DS ground -> level and area of the Wii U game with the same kind of ground
const GROUND := {"nohara": ["1-1", 1], "sabaku": ["2-1", 1], "sabaku2": ["2-1", 1], "sabaku_boss": ["1-21", 1], "kaigan": ["3-1", 1], "kaigan2": ["3-1", 1], "kaigan3": ["3-1", 1],
	"setsugen": ["4-1", 1], "setsugen2": ["4-1", 1], "jungle": ["5-1", 1], "kazan": ["6-1", 1], "kazangake": ["6-1", 1], "kazangake2": ["6-1", 1],
	"kumo": ["7-3", 1], "kumo2": ["7-3", 1], "koopa_heigen": ["8-1", 1], "koopa_iwa": ["8-1", 1], "yougan": ["8-2", 1], "yougantate": ["8-4", 1],
	"chika": ["1-2", 2], "chika2": ["1-2", 2], "chika3": ["1-2", 2], "chika4": ["1-2", 2], "suichu": ["3-2", 2], "dokansoto": ["1-23", 1],
	"toride": ["1-21", 1], "toride_boss": ["1-21", 2], "yakata": ["1-23", 1], "yakata2": ["1-23", 1], "yakata_boss": ["1-23", 1], "obakeyasiki": ["4-20", 1]}
## 7-1 has hardly any walls to learn from. It is only used with files that were read before 1.0.5
const OLDER := {"7-3": ["7-1", 1]}
## DS background -> distant view
## The levels of World 1 of the Wii U game name Isiyama_3 and Isiyama_2, those of the other worlds what stands here for them.
const DISTANCE := {"nohara": "Isiyama_3", "nohara_W1_1": "Nohara", "nohara2": "Isiyama_2", "nohara_VS": "Isiyama_3", "dokansoto": "Toride", "dokan_W1": "Isiyama_3",
	"sabaku": "Sabaku", "sabaku2": "Sabaku_2", "sabaku3": "Sabaku", "sabaku4": "Sabaku", "sabaku5": "Sabaku", "sabaku_boss": "Toride", "dokan_W2": "Sabaku",
	"kaigan": "Kaigan", "kaigan2": "Kaigan_2", "dokan_W3": "Kaigan", "setsugen": "Setugen", "setsugen2": "Setugen_2", "setsugen3": "Setugen", "dokan_W5": "Setugen",
	"jungle": "Mori_2", "jungle2": "Mori", "dokan_W4": "Isiyama_3", "kazan": "Iwaba", "kazangake": "Iwaba", "kazangake2": "Iwaba_2",
	"kumo": "KumoUe", "kumo2": "KumoUe", "koopa_heigen": "Yougan_Ue", "koopa_iwa": "Yougan_Ue", "yougan": "Yougan", "yougantate": "Yougan",
	"chika": "Tika", "chika2": "Tika_2", "chika3": "Tika_3", "chika4": "Tika", "suichu": "Suityu",
	"toride": "Toride", "toride_boss": "Toride", "yakata": "Siro", "yakata_boss": "Siro", "koopa_shiro": "Siro_2", "obakeyasiki": "Obake", "obake_soto": "Obake_Soto"}
## Ground and distance of the Wii U game in the colours of the DS place: [colour over there, colour here], see wiiu_paint.gd
const PURPLE := [["9aa32a", "8a6cd6"], ["62a01e", "7f62cc"], ["1f7a45", "6f9bd2"], ["c9d2bb", "a9cdee"]]
const SAND_ROCK := [["d0cbb8", "d8bc68"], ["4c9a2c", "58a828"]]      # the oases of World 2: the chalk of the beach is sandstone there
const RED_EARTH := [["7d5526", "a8502b"], ["e6d3a3", "f4c08a"]]
const STONE := [["8a4a1c", "a3a7c2"], ["f0d98a", "c3d0c6"]]
const RUIN := [["9aa32a", "9a7cc8"], ["62a01e", "9274c0"], ["1f7a45", "bfa862"], ["c9d2bb", "dccd96"]]
const MEADOW := [["47c41a", "54e01c"], ["bda26a", "e89c44"], ["6b5058", "8a5236"]]      # the light grass and the orange earth of World 1
const SLATE := [["4fa8c8", "6d7cae"]]      # 1-2: slate with a pale edge, not ice
const REEF := [["6f8f7c", "443462"], ["c8e4f0", "c9b48c"], ["2a6fd0", "2a6fd0"]]      # the dark rock below the sea
const PAINT := {"nohara": MEADOW, "chika": SLATE, "suichu": REEF, "toride": PURPLE, "toride_boss": PURPLE, "yakata": STONE, "yakata2": STONE, "yakata_boss": [["8a4a1c", "5fa488"], ["f0d98a", "d6d49a"]], "sabaku": RED_EARTH, "sabaku2": RED_EARTH, "kaigan3": SAND_ROCK, "sabaku_boss": RUIN, "kazan": [["a8a27a", "6f5c4c"], ["4f8f80", "3f3532"]], "dokansoto": [["8a4a1c", "b08c30"], ["f0d98a", "e6cf6a"]]}
const HALL := [["47423b", "2b3a86"], ["8a2a12", "26337a"], ["d8d2cc", "7d92d8"]]
const DAY := [["1c56a8", "58b0e8"], ["6a78a4", "d4ecf8"], ["4a2a5e", "63aebd"]]      # the forest of World 5 lies in the sun
const ROCKS := [["8d97a3", "a8967f"], ["4f9be0", "2fa597"]]
const EMBERS := [["8d97a3", "643525"], ["4f9be0", "858c2c"]]      # the volcanoes of World 8: red clouds over an olive sky
const DUSK := [["7a2c2c", "843c7e"], ["e58a62", "c23a2c"], ["d6d2ce", "a894b8"]]
const POWER := {"setsugen": 0.55, "setsugen3": 0.55, "dokan_W5": 0.55}
## The desert of the DS lies under a yellow sky
const NOON := [["f6e6b4", "fbd84a"], ["f0a24a", "f2a638"], ["97917a", "c2a05a"]]
const PAINT_FAR := {"sabaku": NOON, "sabaku3": NOON, "sabaku4": NOON, "sabaku5": NOON, "toride": [["4a4a48", "4a3d72"]], "toride_boss": [["4a4a48", "2f5a5a"]], "yakata": HALL, "yakata_boss": [["47423b", "3f6a66"], ["8a2a12", "8c2226"], ["d8d2cc", "c23a34"]],
	"setsugen": DAY, "setsugen3": DAY, "dokan_W5": [["1c56a8", "8a3a80"], ["6a78a4", "bfd8ee"], ["4a2a5e", "6fa6c4"]],
	"kazan": EMBERS, "kazangake": ROCKS, "kazangake2": ROCKS, "dokan_W6": ROCKS, "koopa_shiro": [["47504f", "5e4c44"], ["4fc8c8", "b0683a"]], "dokansoto": [["4a4a48", "2c4640"]], "koopa_iwa": DUSK, "koopa_heigen": DUSK,
	"sabaku_boss": [["4a4a48", "6a3f36"]], "kumo2": [["4a90dc", "e8ae2c"], ["a9c8f0", "f4cf6c"], ["f4f8ff", "f3dda0"]]}      # darker than on the DS: the coins there have a dark rim, these got lost in it
## Its camera is that of the level: a lens of 20 degrees, as near as the picture is high, and it moves along one to one. Where it stands at
## the beginning, and how far the horizon is shifted, was measured in 1-1 of the running Wii U game (two places of the level and the title).
## top: so far up something is painted, measured from the place where the camera begins. wall: left end, right end and depth of the back wall
## of a room. quiet: colour that lies over it, and how much of its own goes: the ground of a tower has the same green as its wall. Levels of the DS can be higher and wider than that: then the camera moves less over there (Distance.look).
## Kaigan: farther left its first rock is cut off straight (3-4 and 3-1, report of 30 Dec)
const VIEWS := {"": {"eye": Vector3(-3870, -43, 0), "lens": 20.0, "rate": Vector2(1.0, 1.0), "shift": 0.112},
	"Toride": {"top": 6000.0, "wall": [-423.0, 428.0, -709.0], "quiet": Color(0.60, 0.64, 0.78, 0.45)}, "Obake": {"top": 320.0, "wall": [-3291.0, 2992.0, -709.0]}, "Obake_Soto": {"top": 900.0},
	"Siro": {"top": 1150.0, "without": ["mado_hikari", "mado_light"]}, "Siro_2": {"top": 900.0}, "Tika": {"top": 200.0}, "Tika_2": {"top": 1200.0}, "Tika_3": {"top": 200.0}, "Suityu": {"top": 780.0},
	"Mori": {"top": 850.0}, "Mori_2": {"top": 900.0}, "Kaigan_2": {"top": 1560.0}, "Kaigan": {"eye": Vector3(-3310, -43, 0)}, "Isiyama_3": {"top": 2400.0}, "Nohara": {"eye": Vector3(-3520, 118, 0), "shift": 0.36, "meadow": Color("7f9a40")}}

## 1-1 of the DS begins before Peach's castle, with round hills behind it. The hills are in a view of the Wii U game, too, the castle is on its world map:
## [where it stands in that view, how large]
const CASTLE := [Vector3(-3250, 170, -2700), 1.45]

var _example: RefCounted
var _far: Distance
var _deep: Distance           # the cave below an open landscape, seen from a line of the level on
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


func own_shape(name: String, size := 0.0) -> Mesh:
	match name:
		"vine": return Fixed.vine(size)
		"vine_head": return Fixed.vine_head()
		"wood": return Fixed.board(roundi(size))
		"fire": return Fixed.fire()
		"prize flower": return Fixed.item("im_fireFlower_02", size)
		"prize mushroom red": return Fixed.item("im_kinoko_02", size)
		"prize mushroom blue": return Fixed.item("im_mameKinoko_02", size)
		"prize shell": return Fixed.shell(size)
		"donut", "donut_red": return Fixed.donut(name == "donut_red")
		"flag", "flag_red", "flag_win": return Fixed.flag(name, roundi(size))
	return null


func open(from: HdCourse, style := "N_wiiu") -> void:
	var files := root()
	if files != "": Fixed.prepare()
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
	shapes.cave = place.begins_with("chika")
	shapes.place = course.blocks
	shapes.sand = place.begins_with("sabaku") and place != "sabaku_boss"
	shapes.tones = _tones(["stone", "metal", "pyramid"])
	_paint = PAINT.get(place, [])
	_others = HdProps.not_ground(course.behaviour, course.tileset, look)
	_values = _soil()
	_take_sides(is_ground)
	for c: Vector2i in course.cells: _learn(c)
	_ground_again()
	_build_slabs()
	things = HdThings.new()
	things.reach = 4.0
	add_child(things)
	things.build(course.cells, look, shapes)
	_build_rest(func(c: Vector2i) -> bool: return _solid.has(c) or _slabs.has(c))      # else the stones of the DS stand behind ours and show at the side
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
	if _back_is("chika3") or _back_is("chika") or _back_is("toride") or _back_is("toride_boss"): n = ""      # heaps of rock, pillars and fires as on the DS: the Wii U game has only plain walls there
	if n == "": return
	if course.back == 52: n = "Sabaku"
	if course.back == 8: n = DISTANCE.nohara_W1_1
	var d := Distance.new()
	var place := (VIEWS[""] as Dictionary).merged(VIEWS.get(n, {}), true)
	var own := course.tileset.get_slice("_M_", 1) if "_M_" in course.tileset else course.tileset
	for word in places(course):
		if word.begins_with("back_"): own = word.trim_prefix("back_")
	if PAINT_FAR.has(own): place = place.merged({"paint": PAINT_FAR[own], "power": POWER.get(own, 1.0), "quiet": Color(1, 1, 1, 0)}, true)
	if course.back == 8: place = place.merged({"castle": CASTLE, "morning": 1.0}, true)
	if n == "Sabaku": place["pyramids"] = "small" if course.back == 53 else "large"
	if course.back == 52: place = place.merged({"sky_now": [Color(0.17, 0.62, 0.60), Color(0.93, 0.95, 0.80)], "paint": []}, true)      # 2-1, 2-2 and 2-7: turquoise
	if not d.open(files, n, place) and not (n.begins_with("Isiyama") and d.open(files, "Nohara", place)):      # files that were read before 1.0.5
		d.free()
		return
	_far = d
	var view := course.views[0] if not course.views.is_empty() else Rect2i(0, 0, 4096, 512)
	_zone = view
	_home = Vector2(view.position.x, -view.end.y + 96.0)
	_far.set_meta("far", true)
	add_child(_far)
	if background:
		background.queue_free()
		background = null


## The part of the level the camera is in: a level can have several, each with a beginning of its own.
func _zone_of(camera: Vector3) -> Rect2:
	# Between rooms keep the last wall in view until the camera reaches the next room.
	var at := Vector2(camera.x, -camera.y)
	if Rect2(_zone).has_point(at): return Rect2(_zone)
	for z in course.views:
		if Rect2(z).has_point(at):
			_zone = z
			break
	return Rect2(_zone)


## The hewn blocks of the DS are golden in World 1, white in the bonus houses, grey in the sea. Those of the Wii U game are always grey: they get the
## tone of the picture that lies there. kind -> [average, light parts]
## The walls beside the rooms of the Toads are white stones nobody sees on the DS. Here they are as golden as the floor (report of 30 Dec).
const FLOOR := 257

func _tones(kinds: Array) -> Dictionary:
	var out := {}
	if course.pictures == null or course.blocks != "": return out      # there the game puts other colours over the picture
	var here := {}
	for c: Vector2i in course.cells: here[course.cells[c]] = true
	for kind: String in kinds:
		for id in look.get_at("tiles", {}).get(kind, []):
			if not here.has(int(id)): continue
			var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
			if not course.pictures.paint(FLOOR if int(id) == HdCourse.STONE and course.tileset.begins_with("kinoko") else int(id), img, Vector2i.ZERO): continue
			var all := []
			for i in 256: if img.get_pixel(i & 15, i >> 4).a > 0.5: all.append(img.get_pixel(i & 15, i >> 4))
			if all.size() < 200: continue
			all.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
			var mean := func(from: int, to: int) -> Color:
				var sum := Color(0, 0, 0)
				for c: Color in all.slice(from, to): sum += c
				return Color(sum.r / (to - from), sum.g / (to - from), sum.b / (to - from))
			out[kind] = [(mean.call(all.size() / 5, all.size()) as Color).to_html(false), (mean.call(all.size() * 5 / 6, all.size()) as Color).to_html(false)]
			break
	return out


# A place whose ground the Wii U game does not have still gets its blocks
func _shapes() -> HdShapes:
	var s := Shapes.new(look)
	var files := root()
	if files != "": s.tiles = Ground.of(files, GROUND.nohara[0], GROUND.nohara[1])
	s.place = course.blocks
	s.tones = _tones(["stone", "metal", "pyramid"])
	return s


## Small caves have round blue stones on black behind them on the DS (1-1). The Wii U game has upright slabs there, so they keep the shared stones, without the lamp
## A tower has a wall of rough stones on the DS, with pillars and dark arches. The wall of the Wii U game has none of these, and nobody recognised it
## (2-Tower, reports of 28 and 29 Dec): the shared wall as well, darker, its windows without the evening behind them.
func _back_is(name: String) -> bool:
	var all := places(course)
	return "back_" + name in all or course.tileset == name and not all.any(func(n: String) -> bool: return n.begins_with("back_"))


func _dark_arches(layer: Dictionary) -> void:
	layer.items = layer.items.filter(func(i: Dictionary) -> bool: return i.get("look", "") != "beam")
	for i: Dictionary in layer.items:
		# The fire of a tower is red on the DS (report of 30 Dec)
		if i.get("look", "") == "flame": i.merge({"w": i.w * 1.45, "h": i.h * 1.1, "y": i.y - i.h * 0.1}, true)
		if i.get("look", "") in ["flame", "halo"]: i.look = "red_" + i.look
		if i.get("colour", "") == "warm": i.merge({"colour": "ember", "power": i.power * 0.7}, true)
		if i.shape == "window_evening": i.merge({"shape": "niche", "size": 0.56, "y": i.y - 7}, true)
		if i.shape == "block_wall": i.merge({"seed": 5, "colours": i.colours.map(func(c: String) -> String: return "#" + Color(c).darkened(0.30).to_html(false))}, true)


## The sewer of 2-3: its wall stands still behind the ledges and has the bricks of the DS, 16 x 8: it went along at half the speed and they were twice as large
func theme(style: String) -> HdTheme:
	var t := super.theme(style)
	if course.tileset == "dokannaka":
		for layer: Dictionary in t.list("background"):
			layer.factor = 1.0; layer.rise = 1.0
			for item: Dictionary in layer.items:
				if item.shape == "block_wall": item.merge({"seed": 7, "wide": [16, 16], "high": [8, 8], "depth": 1.4}, true)
	if _back_is("toride"):
		for layer: Dictionary in t.list("background"): _dark_arches(layer)
	if _back_is("chika3") or _back_is("chika"):
		for layer: Dictionary in t.list("background"): layer.items = layer.items.filter(func(i: Dictionary) -> bool: return not i.shape in ["light", "glow", "lantern", "lamp"])
	return t


# The sewer of 2-3: the DS lays patches of bricks over a wall of the same bricks. The wall of the Wii U game has larger ones, and the patches
# lay on it like a second wall with holes in it (reports of 28 Dec)
func _props_without() -> Array: return ["brickwork"] if course.tileset == "dokannaka" else []


# Among those patches are the thin ledges one jumps through from below. They went with them, and nobody saw what he stood on (reports of 29 Dec)
func _build_rest(in_ground: Callable) -> void:
	super._build_rest(in_ground)
	if _props_without().is_empty(): return
	var at: Array[Transform3D] = []
	for c: Vector2i in course.cells:
		if HdGround.one_way(course.behaviour.get(course.cells[c], 0)): at.append(Transform3D(Basis.IDENTITY, Vector3(c.x * 16.0 + 8.0, -c.y * 16.0 - 8.0, 0.0)))
	if at.is_empty(): return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _shapes().mesh("ledge")
	many.instance_count = at.size()
	for i in at.size(): many.set_instance_transform(i, at[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.name = "Ledges"
	add_child(node)


func solid_cells() -> Dictionary: return super.solid_cells() if ground else _solid if _slabs.is_empty() else _solid.merged(_slabs)


# --- Ground -------------------------------------------------------------------------------------

const DOOR := 0x1000000           # the lowest tiles of a door carry a value, too: one goes in there, nobody stands on them
func _learn(c: Vector2i) -> void:
	var id: int = course.cells.get(c, 0)
	var value: int = _values.get(id, 0)
	_solid.erase(c)
	_slopes.erase(c)
	_slabs.erase(c)
	if id == 0 or value == 0 or value & DOOR or not is_ground(id) or HdGround.one_way(value): return
	if SLABS.get(course.tileset, {}).has(id):
		_slabs[c] = id
		return
	_solid[c] = true
	if not StyleGround.SLOPES.has(value & 0xff) and value & 0xff != Ground.UNDER: return
	if value & 0x200000: _slopes[c] = value & 0xff
	elif value & 0x400000: _slopes[c] = value & 0xff | 64


## Levels that the DS builds out of single hewn stones: the blocks of the desert (2-5 is full of them), and everything in a tower. A tile is
## a whole stone or a part of a larger one: [colours, part across, part down], 0 its beginning, 1 its middle, 2 its end, 3 all of it.
## Three small stones in one tile have a place each: [colours, [left, top, right, bottom], ..].
const SLABS := {
	"sabaku": {288: [0, 0, 0], 289: [0, 1, 0], 290: [0, 2, 0], 291: [0, 0, 1], 292: [0, 1, 1], 293: [0, 2, 1], 294: [0, 0, 2], 295: [0, 1, 2], 296: [0, 2, 2], 297: [0, 3, 0], 298: [0, 3, 2], 301: [0, 3, 3],
		313: [0, 0, 0], 314: [0, 2, 0], 329: [0, 0, 2], 330: [0, 2, 2]},
	"sabaku2": {288: [0, 0, 0], 289: [0, 1, 0], 290: [0, 2, 0], 291: [0, 0, 1], 292: [0, 1, 1], 293: [0, 2, 1], 294: [0, 0, 2], 295: [0, 1, 2], 296: [0, 2, 2], 297: [0, 3, 0], 298: [0, 3, 2], 299: [0, 0, 3], 300: [0, 2, 3], 301: [0, 3, 3],
		313: [0, 0, 0], 314: [0, 2, 0], 329: [0, 0, 2], 330: [0, 2, 2]},      # the outer side of 2-Castle: walls of long bricks
	"toride": {256: [0, 3, 0], 272: [0, 3, 2], 257: [0, 3, 3], 258: [0, 0, 3], 259: [0, 2, 3], 260: [0, 0, 0], 261: [0, 2, 0], 276: [0, 0, 2], 277: [0, 2, 2],
		273: [0, [0.0, 0.0, 0.5, 0.5], [0.0, 0.5, 0.5, 1.0], [0.5, 0.0, 1.0, 1.0]], 274: [0, [0.0, 0.0, 0.5, 0.5], [0.5, 0.0, 1.0, 0.5], [0.0, 0.5, 1.0, 1.0]],
		262: [1, 0, 0], 263: [1, 2, 0], 278: [1, 0, 2], 279: [1, 2, 2], 265: [1, 3, 3], 267: [1, 3, 3], 268: [1, 3, 3], 283: [1, 3, 3], 280: [1, 0, 3], 281: [1, 2, 3],
		288: [1, 3, 0], 304: [1, 3, 2], 289: [1, 0, 3], 290: [1, 2, 3], 294: [1, 0, 0], 295: [1, 2, 0], 310: [1, 0, 2], 311: [1, 2, 2], 296: [1, 3, 3], 312: [1, 0, 3], 313: [1, 2, 3],
		298: [1, 0, 0], 299: [1, 2, 0], 314: [1, 0, 2], 315: [1, 2, 2], 300: [1, 0, 0], 301: [1, 2, 0], 316: [1, 0, 2], 317: [1, 2, 2],
		320: [1, 0, 0], 321: [1, 2, 0], 336: [1, 0, 2], 337: [1, 2, 2], 322: [1, 0, 0], 323: [1, 2, 0], 338: [1, 0, 2], 339: [1, 2, 2], 326: [1, 3, 0], 342: [1, 3, 2], 340: [1, 0, 3], 341: [1, 2, 3],
		330: [1, 0, 0], 331: [1, 2, 0], 346: [1, 0, 2], 347: [1, 2, 2], 332: [1, 0, 0], 333: [1, 2, 0], 348: [1, 0, 2], 349: [1, 2, 2], 354: [1, 3, 3]}}
const SLAB := {"sabaku": [[["9a9ba4", "dc7a1c"], ["ffffff", "ffb454"]]], "sabaku2": [[["9a9ba4", "dc7a1c"], ["ffffff", "ffb454"]]],
	"toride": [[["9a9ba4", "6b98c4"], ["ffffff", "b9daf2"]], [["9a9ba4", "7a58c0"], ["ffffff", "c4b0f0"]]]}
var _slabs := {}               # cell -> tile
var _slab_node: Node3D

func _build_slabs() -> void:
	if _slab_node: _slab_node.queue_free()
	_slab_node = null
	if _slabs.is_empty(): return
	_slab_node = Node3D.new()
	add_child(_slab_node)
	var table: Dictionary = SLABS[course.tileset]
	var spot := Ground.spot(Shapes.BLOCKS.stone)
	const FROM := [0.0, 0.42, 0.55, 0.0]; const TO := [0.45, 0.58, 1.0, 1.0]
	for paint in SLAB[course.tileset].size():
		var pos := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array(); var nrm := PackedVector3Array()
		for c: Vector2i in _slabs:
			var stone: Array = table[_slabs[c]]
			if stone[0] != paint: continue
			var whole: bool = not stone[1] is Array
			for piece: Array in ([[0.0, 0.0, 1.0, 1.0]] if whole else stone.slice(1)):
				var a := Vector2(FROM[stone[1]], FROM[stone[2]]) if whole else Vector2.ZERO
				var b := Vector2(TO[stone[1]], TO[stone[2]]) if whole else Vector2.ONE
				var first := pos.size()
				for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					pos.append(Vector3((c.x + lerpf(piece[0], piece[2], q.x)) * 16.0, -(c.y + lerpf(piece[1], piece[3], q.y)) * 16.0, FRONT))
					uv.append(spot.position + spot.size * (a + (b - a) * q))
					nrm.append(Vector3.BACK)
				idx.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
		if pos.is_empty(): continue
		var all := []
		all.resize(Mesh.ARRAY_MAX)
		all[Mesh.ARRAY_VERTEX] = pos; all[Mesh.ARRAY_TEX_UV] = uv; all[Mesh.ARRAY_INDEX] = idx; all[Mesh.ARRAY_NORMAL] = nrm
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
		mesh.surface_set_material(0, flat(_example.texture(0), SLAB[course.tileset][paint]))
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_slab_node.add_child(node)


var _paint := []               # what the ground is painted with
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
				if _whole.has(c + n) or _seen(c + n) or _open_air.has(c + n): continue
				_whole[c + n] = true
				more.append(c + n)
		last = more


func _seen(c: Vector2i) -> bool:
	var r := Rect2i(c * 16, Vector2i(16, 16))
	return course.views.any(func(v: Rect2i) -> bool: return v.intersects(r)) or course.turned.any(func(v: Rect2i) -> bool: return v.intersects(r))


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
			var lean: Array = StyleGround.SLOPES.get(_slopes[c] & 63, [0, 0]) if _example.leaning.has(c) and _slopes.has(c) else [0, 0]
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				pos.append(Vector3((c.x + q.x) * 16.0, -(c.y + q.y) * 16.0 - lerpf(lean[0], lean[1], q.x), FRONT + (0.1 if lean != [0, 0] else 0.0)))
				uv.append(spot.position + spot.size * q)
				nrm.append(Vector3.BACK)
			idx.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = idx; a[Mesh.ARRAY_NORMAL] = nrm
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, flat(_example.texture(s), _paint))
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static var _flat := {}
static var _shader: Shader

## They lie in front of the players, and from the camera that was a dot and a half further down at the lower edge of the picture: whoever stood there
## hung in the air (2-6 and 1-1, reports of 29 Dec). So they are drawn as if they lay in the plane of the players, only their depth stays.
const AT_FEET := "void vertex() {
	vec4 at = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec4 real = PROJECTION_MATRIX * (VIEW_MATRIX * at);
	at.z = 0.0;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * at);
	POSITION.z = real.z / real.w * POSITION.w;
}
"

## Pictures of the Wii U game have their light painted in.
static func flat(t: Texture2D, paint := []) -> ShaderMaterial:
	var name := [t, paint]
	if not _flat.has(name):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = "shader_type spatial;\nrender_mode unshaded, cull_back, shadows_disabled, depth_draw_opaque;\nuniform sampler2D sheet : source_color, filter_linear, repeat_disable;\n" + Paint.CODE + AT_FEET + "void fragment() {\n	vec4 c = texture(sheet, UV);\n	ALBEDO = min(repaint(c.rgb), vec3(1.0));\n	ALPHA = c.a;\n	ALPHA_SCISSOR_THRESHOLD = 0.5;\n	ALPHA_ANTIALIASING_EDGE = 0.4;\n	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(sheet, 0));\n}"
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("sheet", t)
		Paint.give(m, paint)
		_flat[name] = m
	return _flat[name]


func set_tiles(changes: Dictionary) -> void:
	if _example == null:
		super.set_tiles(changes)
		return
	var earth := {}; var stones := false
	for c: Vector2i in changes:
		var id: int = changes[c]
		if id == course.cells.get(c, 0): continue
		if id: course.cells[c] = id
		else: course.cells.erase(c)
		var was := _solid.has(c); var bent: int = _slopes.get(c, -1); var stone: int = _slabs.get(c, 0)
		_learn(c)
		if stone != _slabs.get(c, 0): stones = true
		if was != _solid.has(c) or bent != _slopes.get(c, -1):
			for y in range(-2, 3):
				for x in range(-2, 3): earth[c + Vector2i(x, y)] = true
		things.set_tile(c, id)
		if props: props.set_tile(c, id)
	if not earth.is_empty(): _ground_again.call_deferred(earth)
	if stones: _build_slabs.call_deferred()


const CAVE := "Tika_3"
const CAVE_BROWN := Color(1.75, 1.2, 0.68, 0.85)      # below the desert the rock is not blue: see quiet

func dig(style: String) -> void:
	if course == null or course.cave_from < 0.0: return
	var d := Distance.new()
	if root() == "" or not d.open(root(), CAVE, (VIEWS[""] as Dictionary).merged(VIEWS.get(CAVE, {}), true).merged({"quiet": CAVE_BROWN}, true)):
		d.free()
		super.dig(PLAIN if _example == null else style)
		return
	d.under = course.cave_from
	d.set_meta("far", true)
	add_child(d)
	_deep = d


func look_into_cave(camera: Vector3, time: float) -> void:
	if _deep == null:
		super.look_into_cave(camera, time)
		return
	var zone := Rect2(_zone_of(camera))
	var part := Rect2(zone.position.x, _deep.under, zone.size.x, maxf(zone.end.y - _deep.under, 192.0))
	_deep.look(camera, Vector2(part.position.x, -part.end.y + 96.0), time, part)


func look_at_view(camera: Vector3, time: float) -> void:
	if _far: _far.look(camera, _home, time, _zone_of(camera))
	if background: super.look_at_view(camera, time)
	else:
		if props: props.look_at_view(time)
		for n in ["coin", "mark", "gold"]: look.material(n).set_shader_parameter("clock", time)


## Blocks as boxes with the pictures of the Wii U game on them. The same shapes are used when a block is hit.
class Shapes extends HdShapes:
	const BLOCKS := {"question": 49, "brick": 48, "used": 50, "stone": 52, "metal": 52, "ledge": 51, "red_block": 208, "pyramid": 54}
	const Me := preload("res://scripts/core/hd/world/style_N_wiiu.gd")
	const BLUE := Paint.BLUE
	const WHITE := Paint.WHITE
	const BY_PLACE := Paint.BLOCKS_BY_PLACE
	var tiles: RefCounted
	var cave := false
	var place := ""                # HdCourse.blocks
	var sand := false              # the desert has light stones
	var tones := {}                # see _tones

	func paint_of(name: String) -> Array:
		if tones.has(name): return [["9a9ba4", tones[name][0]], ["ffffff", tones[name][1]]] + ([["2b3aa8", tones[name][0]]] if name == "pyramid" else [])
		if sand and name == "stone": return [["9a9ba4", "d2bf86"], WHITE]
		return BY_PLACE.get(place, {}).get(name, BLUE if cave and name == "brick" else [])

	const GOAL := ["fort", "fort_front", "pole_foot", "pole_ball", "pole"]

	func mesh(name: String) -> ArrayMesh:
		if name in GOAL and Fixed.goal(name): return Fixed.goal(name)
		if BLOCKS.has(name) and tiles and tiles.texture(0):
			if not _made.has(name): _made[name] = _box(BLOCKS[name], paint_of(name), LOW if name == "ledge" else WHOLE)
			return _made[name]
		return super.mesh(name)

	## The colour of a block for its broken pieces, out of its picture. Black = not known
	func tone(name: String) -> Color:
		if not BLOCKS.has(name) or tiles == null or tiles.texture(0) == null: return Color.BLACK
		var painted := paint_of(name)
		if not painted.is_empty(): return Color(painted[0][1])
		var img: Image = tiles.texture(0).get_image()
		if img == null: return Color.BLACK
		if img.is_compressed() and img.decompress() != OK: return Color.BLACK
		var spot: Rect2 = tiles.spot(BLOCKS[name])
		var part := img.get_region(Rect2i(Rect2(spot.position * Vector2(img.get_size()), spot.size * Vector2(img.get_size()))))
		part.convert(Image.FORMAT_RGBA8)
		part.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		return Color(part.get_pixel(0, 0), 1.0)

	## The bricks of the Wii U game have cut corners. A small plate behind the place where four of them meet, in the colour of their joints
	func joint(name: String) -> ArrayMesh:
		if name != "brick" or tiles == null or tiles.texture(0) == null: return null
		if _made.has("brick joint"): return _made["brick joint"]
		var img: Image = tiles.texture(0).get_image()
		if img == null or img.is_compressed() and img.decompress() != OK: return null
		var spot: Rect2 = tiles.spot(BLOCKS[name])
		var part := Rect2i(Rect2(spot.position * Vector2(img.get_size()), spot.size * Vector2(img.get_size())))
		var best := 9.0; var at := part.get_center()
		for y in range(part.position.y + part.size.y / 4, part.end.y - part.size.y / 4):
			for x in range(part.position.x + part.size.x / 4, part.end.x - part.size.x / 4):
				var c := img.get_pixel(x, y)
				if c.a > 0.95 and c.get_luminance() < best: best = c.get_luminance(); at = Vector2i(x, y)
		var m := _box(BLOCKS[name], paint_of(name), [[Vector3(-3, 3, 7.6), Vector3(6, 0, 0), Vector3(0, -6, 0), Vector3.BACK]])
		var a := m.surface_get_arrays(0); var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		uv.fill((Vector2(at) + Vector2.ONE * 0.5) / Vector2(img.get_size())); a[Mesh.ARRAY_TEX_UV] = uv
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(0, m.surface_get_material(0))
		_made["brick joint"] = out
		return out

	const WHOLE := [[Vector3(-8, 8, 8), Vector3(16, 0, 0), Vector3(0, -16, 0), Vector3.BACK]]
	const LOW := [[Vector3(-8, 8, 8), Vector3(8, 0, 0), Vector3(0, -8, 0), Vector3.BACK], [Vector3(0, 8, 8), Vector3(8, 0, 0), Vector3(0, -8, 0), Vector3.BACK]]      # two small stones, half as high as a tile

	func _box(id: int, paint := [], sides: Array = WHOLE) -> ArrayMesh:
		var spot: Rect2 = tiles.spot(id)
		var pos := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array(); var nrm := PackedVector3Array()
		for side: Array in sides:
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
		m.surface_set_material(0, Me.flat(tiles.texture(0), paint))
		return m
