extends RefCounted
## What the world map of the Wii U style is made of, taken once out of the player's own New Super Mario Bros. U: pictures of its
## grounds, cliffs and paths, the light of each world, and single things (trees, rocks, towers, Toad houses) with the light that is
## baked into them there. wiiu_map.gd puts them together on the places of the DS map.
##
##   make(read, folder)      while the files are imported, see WiiUFiles. read: path below content/ -> bytes
##   open(root, number)      of(world 0..7): Pack, null when the player's files were read by an older version. Worker threads only

const Packs := preload("packs.gd")
const Bfres := preload("bfres.gd")

const VERSION := 1
const FOLDER := "map"                      # beside "content" in user://wiiu
const SCENE := "Common/course_select/CS_%s.szs"
const ACTOR := "Common/actor/%s.szs"
const LIGHT := "Common/env/env_pack.szs"
const LIGHT_NAMES := {"W1": "CS_W1a", "W2a": "CS_W2a", "W3": "CS_W3a", "W4": "CS_W4a", "W5a": "CS_W5a", "W6a": "CS_W6a", "W7": "CS_W7a", "W8b": "CS_W8b"}

## DS world -> scene of the Wii U game with the same kind of land
const SCENES := ["W1", "W2a", "W3", "W5a", "W4", "W6a", "W7", "W8b"]
## Pictures of the ground that are used as they are
const PICTURES := {
	"W1": ["Grass_alb", "Gake_alb", "RouteW1_alb", "RouteW1_spm", "Kusa_alb"],
	"W2a": ["Sand_alb", "SandWall_alb", "RouteW2_alb", "RouteW2_spm", "QuickSand_alb", "Cream_alb"],
	"W3": ["Grass_alb", "IwaKabe_alb", "IwaYuka_alb", "RouteW3_alb", "RouteW3_spm", "Water_alb", "KaiganWall_alb"],
	"W4": ["SnowGround_alb", "IceGround_alb", "SnowWall_alb", "RouteW4a_alb", "RouteW4a_spm", "Water_alb", "MountainBlue_alb"],
	"W5a": ["Grass_alb", "GakeW5_alb", "RouteW5a_alb", "RouteW5a_spm", "Moya_alb2"],
	"W6a": ["Stone_Yellow_alb", "RockWall_alb", "RouteW6_alb", "RouteW6_spm", "GroundPink_alb"],
	"W7": ["Cloud_White_alb", "RouteRainbow_alb", "RouteRainbow_spm", "Grass_alb"],
	"W8b": ["RockGround_alb", "YouganWall_alb", "RouteW8_alb", "RouteW8_spm", "BGCloud_alb", "RockGray_alb"]}
## Name -> [models, box around it there (x, x, z, z), materials (all but grounds when missing), scale]
const THINGS := {
	"W1": {
		"tree": ["CS_W1_World+CS_W1_Synchro", [-841, -636, -1408, -1249]],
		"big_tree": ["CS_W1_World+CS_W1_Synchro", [-671, -74, -425, 55]],
		"rocks": ["CS_W1_World", [-717, -367, -940, -786]],
		"rocks_small": ["CS_W1_World", [-108, 75, 238, 320]],
		"rocks_side": ["CS_W1_World", [-1082, -710, -366, -242]],
		"kusa": ["CS_W1_World", [-688, -544, -1338, -1310]],
		"flower_a": ["CS_W1_World+CS_W1_Synchro", [-2, 31, -222, -207]],
		"flower_b": ["CS_W1_World+CS_W1_Synchro", [3, 34, 40, 55]],
		"flower_c": ["CS_W1_World+CS_W1_Synchro", [75, 107, -104, -89]],
		"flower_d": ["CS_W1_World+CS_W1_Synchro", [125, 159, 63, 79]],
		"flower_e": ["CS_W1_World+CS_W1_Synchro", [177, 209, 63, 78]],
		"flower_f": ["CS_W1_World+CS_W1_Synchro", [-192, -161, -185, -170]],
		"bush": ["CS_W1_World", [70, 185, 334, 427]],
		"bush_b": ["CS_W1_World", [-355, -251, 442, 527]],
		"pipe_green": ["CS_W1_World", [292, 385, 55, 137]],
		"pipe_yellow": ["CS_W1_World", [463, 565, -202, -135]],
		"pipe_blue": ["CS_W1_World", [473, 561, 39, 105]],
		"pipe_red": ["CS_W1_World", [257, 400, -268, -130]],
		"mushroom": ["CS_W1_World", [320, 519, -1599, -1400]]},
	"W2a": {
		"ice_blue": ["CS_W2a_World", [-489, -342, -417, -251]],
		"ice_pink": ["CS_W2a_World", [-336, -189, -770, -604]],
		"kohaku": ["CS_W2a_World", [-106, -53, -1065, -1014]],
		"moai": ["CS_W2a_World", [-587, -344, -1619, -1336]],
		"palm": ["CS_W2a_Synchro", [-8, 89, -46, 46]],
		"palm_small": ["CS_W2a_Synchro", [102, 179, -37, 38]],
		"mesa": ["CS_W2a_World", [670, 949, -2259, -1968], ["Dansou", "Kaseki"]],
		"mesa_big": ["CS_W2a_World", [2192, 2727, -2939, -2389], ["Dansou", "Kaseki"]]},
	"W3": {
		"palm": ["CS_W3_Synchro", [-61, 65, -64, 62]],
		"rock": ["CS_W3_World+CS_W3_Synchro", [1136, 1300, 1038, 1153], ["IwaKabe", "IwaYuka", "GakeLeef", "GakeLeefBack"]],
		"rock_low": ["CS_W3_World", [459, 596, 2290, 2424], ["IwaKabe", "IwaYuka"]],
		"rock_wide": ["CS_W3_World+CS_W3_Synchro", [-565, -358, 678, 815], ["IwaKabe", "IwaYuka", "GakeLeef", "GakeLeefBack"]],
		"arch": ["CS_W3_World+CS_W3_Synchro", [113, 906, 3181, 3533], ["IwaKabe", "IwaYuka", "GakeLeef", "GakeLeefBack"]],
		"coral_red": ["CS_W3_Synchro", [-419, -286, 1338, 1359]],
		"coral_blue": ["CS_W3_Synchro", [41, 171, 2181, 2202]],
		"coral_orange": ["CS_W3_Synchro", [718, 832, 1114, 1132]],
		"coral_pink": ["CS_W3_Synchro", [-481, -325, 991, 1010]],
		"coral_purple": ["CS_W3_Synchro", [-955, -876, 3440, 3457]],
		"coral_corn": ["CS_W3_Synchro", [375, 429, 3960, 3991]],
		"moss": ["CS_W3_Synchro", [-138, 15, 1911, 2070]]},
	"W4": {
		"snow_tree": ["CS_W4_World+CS_W4_Synchro", [-10, 145, -1310, -1140]],
		"snow_ball": ["CS_W4_World", [440, 576, -962, -833]],
		"ice": ["CS_W4_World", [1311, 1383, -811, -739]],
		"ice_wide": ["CS_W4_World", [2880, 3173, -943, -808]]},
	"W5a": {
		"tree": ["CS_W5a_World+CS_W5a_Synchro1", [351, 895, 4279, 4671]],
		"fern": ["CS_W5a_World+CS_W5a_Synchro1", [170, 479, 4256, 4267]],
		"kusa": ["CS_W5a_World", [131, 331, 647, 685]],
		"flower": ["CS_W5a_World+CS_W5a_Synchro1", [263, 328, 1543, 1572]],
		"mushroom": ["CS_W5a_World", [310, 590, 3028, 3309], ["KinokoRed", "KinokoKuki"]],
		"mushroom_purple": ["CS_W5a_World", [1700, 2100, 3850, 4240], ["KinokoPurple", "KinokoKuki"]],
		"mushroom_blue": ["CS_W5a_World", [2545, 2710, 1722, 1887]],
		"bridge": ["CS_W5a_World", [1209, 1729, 583, 915], ["Bridge"]]},
	"W6a": {
		"shrub": ["CS_W6a_World+CS_W6a_Synchro", [-818, -739, -376, -301], ["Leaf"]],
		"spire_green": ["CS_W6a_World", [-274, 163, -1693, -1355], ["StoneGreenNonShadow"]],
		"spire_pink": ["CS_W6a_World", [178, 687, -1747, -1437], ["StonePink"]],
		"stone_green": ["CS_W6a_World", [1353, 1886, 268, 667], ["StoneGreen"]],
		"stones": ["CS_W6a_World", [-730, 177, -861, -347], ["StonePink", "StoneBlue", "StoneBlueNonShadow", "StoneYellow", "StoneGreen"]]},
	"W7": {
		"egg_blue": ["CS_W7_World", [10, 210, -969, -715]],
		"egg_green": ["CS_W7_World", [-417, -217, -2464, -2211]],
		"egg_pink": ["CS_W7_World", [-1732, -1532, -2813, -2564]],
		"egg_yellow": ["CS_W7_World", [315, 515, -1568, -1318]],
		"mushroom": ["CS_W7_World", [-1341, -1118, -353, -127], ["KinokoTopYellow", "KinokoEriYellow", "KinokoJikuYellow"]],
		"puff": ["CS_W7_Synchro", [109, 251, -298, -186], ["CloudWhiteShadow"]],
		"puffs": ["CS_W7_Synchro", [-322, 49, -1069, -130], ["CloudWhiteShadow"]]},
	"W8b": {
		"column": ["CS_W8b_World", [-130, 130, -30, 230], ["RockGround", "YouganWall"]]}}
## Marks and buildings: name -> archive in content/Common/actor
const MARKS := {"mark": "cobCourse", "ring": "cobRing", "tower_door": "cobToride", "castle_door": "cobCastle", "ghost_door": "cobGhost", "house_red": "cobKinokoRed",
	"house_green": "cobKinoko1up", "house_star": "cobKinokoStar", "cannon": "cobCannon", "pipe": "cobDokan", "star_coin": "cobStarCoin", "bones": "cobTomb"}
## Buildings that stand in the scenes of single worlds and are used in all
const SHARED := {"W1": {"tower": ["CS_W1_World", [392, 566, -840, -629], ["Object", "ObjectBase"]], "castle": ["CS_W1_World", [-17, 197, -1982, -1769], ["Object", "ObjectBase"]]},
	"W4": {"house_ghost": ["CS_W4_World", [2561, 2778, -1352, -1170], ["GhostBody", "GhostBase", "WindowGlass"]]}, "W3": {}}
const SHARED_PICTURES := {"W3": ["Water_alb"]}
const GROUNDS := ["Grass", "Route", "RW", "RF", "Sand", "Gake", "Start", "CourseRing", "Object", "SnowGround", "SnowWall", "IceGround", "IceWall", "W2Ground", "Cream", "Cloud", "Mountain",
	"Water", "Sky", "Stone", "RockWall", "Shadow", "Wall", "Dansou", "RimRock"]
const CARD := "LeafDonguriShadow"          # white cards that only throw a shadow there

static var _kept := {}                     # path -> Dictionary
static var _lock := Mutex.new()


static func ready(root: String) -> bool:
	return root != "" and FileAccess.file_exists(root.path_join(FOLDER).path_join("w0.bin")) and FileAccess.file_exists(root.path_join(FOLDER).path_join("marks.bin"))


## What make() reads, below content/.
static func files() -> Array[String]:
	var out: Array[String] = [LIGHT]
	for s in SCENES: out.append(SCENE % s)
	for a in MARKS.values(): out.append(ACTOR % a)
	return out


## The finished pack of a world, or "marks". Reading takes a moment: call it on a worker thread.
static func open(root: String, n: String) -> Dictionary:
	var path := root.path_join(FOLDER).path_join(n + ".bin")
	_lock.lock()
	if not _kept.has(path):
		var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
		var d = f.get_var() if f else null
		_kept[path] = d if d is Dictionary and d.get("version") == VERSION else {}
	var out: Dictionary = _kept[path]
	_lock.unlock()
	return out


## Another world: the old one gives its memory back.
static func forget(root: String, n: String) -> void:
	_lock.lock()
	_kept.erase(root.path_join(FOLDER).path_join(n + ".bin"))
	_lock.unlock()


# ---------------------------------------------------------------- import

static func make(read: Callable, folder: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	var light := Packs.files(read.call(LIGHT))
	var fine := []
	fine.resize(SCENES.size() + 1)
	var group := WorkerThreadPool.add_group_task(func(i: int) -> void:
		fine[i] = _make_marks(read, folder) if i == SCENES.size() else _make_world(read, folder, i, light), fine.size(), 3, true, "Wii U world maps")
	WorkerThreadPool.wait_for_group_task_completion(group)
	return fine.all(func(x: Variant) -> bool: return x == true)


static func _reader(d: PackedByteArray) -> RefCounted:
	var all := Packs.files(d)
	for n: String in all:
		if n.ends_with(".bfres"): return Bfres.open(Packs.unpack(all[n]))
	return null


static func _make_world(read: Callable, folder: String, number: int, lights: Dictionary) -> bool:
	var scene: String = SCENES[number]
	var d: PackedByteArray = read.call(SCENE % scene)
	var r := _reader(d) if d.size() else null
	if r == null: return false
	var out := {"version": VERSION, "light": light_of(lights.get(LIGHT_NAMES[scene] + ".baglenv", PackedByteArray())), "pictures": {}, "things": {}}
	for n: String in PICTURES[scene]: _picture(out, r, n)
	var models := {}
	for name: String in THINGS[scene]:
		var t: Array = THINGS[scene][name]
		var parts := []
		for m: String in String(t[0]).split("+"):
			if not models.has(m): models[m] = r.model(m)
			if models[m]: parts.append_array(_cut(out, r, models[m], t[1], t[2] if t.size() > 2 else []))
		if parts.is_empty(): push_warning("Wii U map: no %s in %s" % [name, scene])
		else: out.things[name] = _on_its_foot(parts)
	return _store(folder.path_join("w%d.bin" % number), out)


static func _make_marks(read: Callable, folder: String) -> bool:
	var out := {"version": VERSION, "light": light_of(PackedByteArray()), "pictures": {}, "things": {}}
	for name: String in MARKS:
		var d: PackedByteArray = read.call(ACTOR % MARKS[name])
		var r := _reader(d) if d.size() else null
		if r == null: continue
		var parts := _cut(out, r, r.model(r.model_names()[0]), [], [""])
		if parts.size(): out.things[name] = parts
	for scene: String in SHARED:
		var d: PackedByteArray = read.call(SCENE % scene)
		var r := _reader(d) if d.size() else null
		if r == null: return false
		for n: String in SHARED_PICTURES.get(scene, []): _picture(out, r, n)
		for name: String in SHARED[scene]:
			var t: Array = SHARED[scene][name]
			out.things[name] = _on_its_foot(_cut(out, r, r.model(t[0]), t[1], t[2]))
	if out.things.has("house_red"): _houses(out.things)
	return out.things.has("mark") and out.things.has("ring") and _store(folder.path_join("marks.bin"), out)


## The green and the yellow Toad house are kept small, they grow when they appear. Here all have the size of the red one, and its trunk is
## also what stays when nobody is there.
static func _houses(things: Dictionary) -> void:
	var red: Array = things.house_red
	red.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _box(a).size.y > _box(b).size.y)
	var whole := _box(red[0])
	things.stump = [red[-1]]
	for n: String in ["house_green", "house_star"]:
		if not things.has(n): continue
		var parts := []
		for p: Dictionary in things[n]:
			var b := _box(p)
			if b.size.y < 25.0: continue             # a trunk that lies somewhere else
			var by := whole.size.y / b.size.y
			for i in p.pos.size(): p.pos[i] = (p.pos[i] - b.position) * by + whole.position + Vector3((whole.size.x - b.size.x * by) * 0.5, 0, 0)
			parts.append(p)
		things[n] = parts + things.stump


static func _box(p: Dictionary) -> AABB:
	var b := AABB(p.pos[0], Vector3.ZERO)
	for v: Vector3 in p.pos: b = b.expand(v)
	return b


static func _store(path: String, d: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	return f != null and f.store_var(d)


## Direction, colour from there and colour of the shade out of the game's own settings (AAMP, version 1).
static func light_of(d: PackedByteArray) -> Dictionary:
	var out := {"to": Vector3(-0.54, -0.64, -0.54), "high": Vector3.ONE, "low": Vector3(0.42, 0.62, 0.78)}
	if d.size() < 64: return out
	for i in range(0x20, d.size() - 24):             # the first of each name belongs to the light of the ground
		if d.decode_u32(i) == 0xc19c6fd4: out.low = _three(d, i + 4); break
	for i in range(0x20, d.size() - 24):
		if d.decode_u32(i) == 0x9015351f: out.high = _three(d, i + 4); break
	for i in range(0x20, d.size() - 16):
		if d.decode_u32(i) == 0xbcbb5310: out.to = _three(d, i + 4); break
	return out
static func _three(d: PackedByteArray, o: int) -> Vector3: return Vector3(d.decode_float(o), d.decode_float(o + 4), d.decode_float(o + 8))


static func _picture(out: Dictionary, r: RefCounted, n: String) -> void:
	if n == "" or out.pictures.has(n): return
	var img: Image = r.image(n)
	if img == null: return
	if not img.is_compressed() and not img.has_mipmaps():
		img = img.duplicate()
		img.generate_mipmaps()
	out.pictures[n] = {"w": img.get_width(), "h": img.get_height(), "mips": img.has_mipmaps(), "format": img.get_format(), "data": img.get_data()}


static func image(d: Dictionary) -> Image: return Image.create_from_data(d.w, d.h, d.mips, d.format, d.data)


## The connected parts of a model whose middle lies in the box, one list per material.
static func _cut(out: Dictionary, r: RefCounted, m: RefCounted, box: Array, only: Array) -> Array:
	var parts := []
	for s: Dictionary in m.surfaces:
		var mat: Dictionary = m.materials[s.material]
		var name := String(mat.name).trim_prefix("mt").trim_prefix("_")
		if only.is_empty() and GROUNDS.any(func(g: String) -> bool: return name.contains(g)): continue
		if not only.is_empty() and only[0] != "" and not only.has(name): continue
		var keep := _inside(s, box)
		if keep.is_empty(): continue
		var p := {"cut": mat.cutout, "soft": mat.soft, "cull": mat.cull, "ref": mat.alpha_ref, "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(),
			"bake": PackedVector2Array(), "idx": PackedInt32Array(), "picture": "", "wrap": Vector2i.ONE, "ao": "", "lit": "", "shade": Vector3.ZERO, "power": Vector3.ZERO}
		for t: Dictionary in mat.textures:
			if t.name.contains("_b00_"): p.ao = t.name
			elif t.name.contains("_b01_"): p.lit = t.name
			elif t.role == "color" and p.picture == "" and not String(t.name).begins_with("lm"):
				p.picture = t.name
				p.wrap = Vector2i(t.wrap[0], t.wrap[1])      # 0 stop at the edge, 1 repeat, 2 mirror
		if p.picture == "" or p.picture == CARD: continue
		if p.picture == "albCourseColor" or name == "Course": p.picture = "CO_CourseColor_alb"
		for n: String in [p.picture, p.ao, p.lit]: _picture(out, r, n)
		if not out.pictures.has(p.picture): continue
		var set: Dictionary = mat.get("params", {})
		var st: Array = set.get("gsys_bake_st0", [1.0, 1.0, 0.0, 0.0])
		var pw: Array = set.get("gsys_bake_light_scale", [0.0, 0.0, 0.0])
		var sh: Array = set.get("shadow_color", [0.0, 0.0, 0.0])
		p.power = Vector3(pw[0], pw[1], pw[2])
		p.shade = Vector3(sh[0], sh[1], sh[2])
		var here := {}
		for i in keep:
			if not here.has(i):
				here[i] = p.pos.size()
				p.pos.append(s.pos[i])
				p.nrm.append(s.nrm[i] if s.nrm.size() else Vector3.UP)
				p.uv.append(s.uv[0][i] if s.uv.size() else Vector2.ZERO)
				p.bake.append(s.uv[1][i] * Vector2(st[0], st[1]) + Vector2(st[2], st[3]) if s.uv.size() > 1 else Vector2.ZERO)
				p.col.append(s.col[i] if s.col.size() else Color.WHITE)
			p.idx.append(here[i])
		parts.append(p)
	return parts


## Corners of the faces that belong to it, three by three.
static func _inside(s: Dictionary, box: Array) -> PackedInt32Array:
	if box.is_empty(): return s.idx
	var group := PackedInt32Array()
	group.resize(s.pos.size())
	var known := {}
	for i in s.pos.size():
		var k := Vector3i((s.pos[i] * 4.0).round())
		if not known.has(k): known[k] = i
		group[i] = known[k]
	var find := func(x: int) -> int:
		while group[x] != x:
			group[x] = group[group[x]]
			x = group[x]
		return x
	for t in range(0, s.idx.size(), 3):
		var g: int = find.call(s.idx[t])
		for q in [1, 2]: group[find.call(s.idx[t + q])] = g
	var size := {}
	for i in s.pos.size():
		var g: int = find.call(i)
		size[g] = (size[g] as AABB).expand(s.pos[i]) if size.has(g) else AABB(s.pos[i], Vector3.ZERO)
	var out := PackedInt32Array()
	for t in range(0, s.idx.size(), 3):
		var c: Vector3 = (size[find.call(s.idx[t])] as AABB).get_center()
		if c.x < box[0] or c.x > box[1] or c.z < box[2] or c.z > box[3]: continue
		for q in 3: out.append(s.idx[t + q])
	return out


## Its place there is not wanted: x and z from its middle, y from its lowest point.
static func _on_its_foot(parts: Array) -> Array:
	var b := AABB(parts[0].pos[0], Vector3.ZERO)
	for p: Dictionary in parts:
		for v in p.pos: b = b.expand(v)
	var foot := Vector3(b.get_center().x, b.position.y, b.get_center().z)
	for p: Dictionary in parts:
		for i in p.pos.size(): p.pos[i] -= foot
	return parts
