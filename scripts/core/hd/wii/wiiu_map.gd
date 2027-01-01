extends Node3D
## A world map made of the player's own New Super Mario Bros. U: its ground, cliffs, water, paths, trees, towers and Toad houses. The DS
## game goes on deciding everything. The land has the shape of the DS map (wiiu_map_ground.gd), and marks, houses and figures stand
## where the DS list has them in every step.
##
##   possible()              are there files for it?
##   open(number, feed)      begins to build a world on a worker thread, asked again it does nothing
##   shown                   number of the world that stands there, -1 = none yet. complete: its marks and houses, too
##   step(feed)              after every game step. pictures: DS picture by its key, see HdPieces

const Pack := preload("wiiu_map_pack.gd")
const Ground := preload("wiiu_map_ground.gd")
const Table := preload("wiiu_map_table.gd")
const Players := preload("players.gd")
const Library := preload("library.gd")
const Cannon := preload("wiiu_map_cannon.gd")
const Bridge := preload("wiiu_map_bridge.gd")
const Sign := preload("wiiu_map_sign.gd")
const SHADERS := {"ground": preload("shaders/wiiu_map_ground.gdshader"), "wall": preload("shaders/wiiu_map_wall.gdshader"), "rim": preload("shaders/wiiu_map_rim.gdshader"),
	"thing": preload("shaders/wiiu_map_thing.gdshader"), "sea": preload("shaders/wiiu_map_sea.gdshader"), "mark": preload("shaders/wiiu_map_mark.gdshader")}
const K := Table.SCALE
## DS models that something else stands for here. All others are drawn as the DS has them.
const REPLACED := ["point", "tree", "shadow", "tower", "castle", "kinoko_p", "kinoko_g", "kinoko_r", "kinoko_b", "kinoko_a", "dragon"]      # dragon: the sign across a path that costs Star Coins
const HOUSES := {"kinoko_r": "house_red", "kinoko_g": "house_green", "kinoko_b": "house_star", "kinoko_a": "house_red"}
const MARK := 5.0                # height of a mark in the DS
const COLOURS := {"closed": Color(0.10, 0.09, 0.09), "open": Color(0.62, 0.10, 0.09), "blink": Color(0.86, 0.30, 0.16), "done": Color(0.12, 0.36, 0.86)}
## Where a building stands beside its DS place, and its doors in the building, in Wii U units
const PLACES := {"tower": Vector3(0, 0, -44), "castle": Vector3(0, 0, -36)}
## Buildings of the DS ground: so far behind the DS place that the mark in front of them stays free
const BEHIND := {"house_ghost": 17.0}
const DOORS := {"tower": ["tower_door", Vector3(0, 5, -18)], "castle": ["castle_door", Vector3(0, 4, -12)]}

const AT_ONCE := 4               # marks and houses that are made in one step, so that no picture has to wait

var shown := -1
var complete := false
var _waited := 0
var _rest: GfxShaders.Rest
var _rest_from := 0
var players := Players.new()
var pictures := {}
var world: Node3D
var _wanted := -1
var _task := -1
var _spots := []
var _files := root()
var _info: Dictionary = {}
var _live := {}                       # "name|part" -> node
var _states := PackedByteArray()
var _state_picture: ImageTexture
var _kinds := {}                      # DS picture of a mark -> "closed", "open", "blink", "done"
var _found := {}                      # box of a path piece -> number of the path
var _kept := {}                       # number -> finished world, the newest two


static func root() -> String:
	var r := Library._find_root("wiiu")
	return r if r != "" and Pack.ready(r) else ""
static func possible() -> bool: return root() != ""


func _init() -> void:
	add_child(players)
	players.flat = false


func open(number: int, feed: HdFeed) -> void:
	if number == _wanted or number < 0 or number > 7: return
	_wanted = number
	_spots = spots_of(feed)
	if _task < 0: _start()


func _start() -> void:
	var number := _wanted
	if _kept.has(number):
		_show(_kept[number])
		return
	var files := _files
	var spots := _spots
	var library := players.library
	if library:
		library._ds_warm("")
		for s: Array in spots:
			if Players.is_player(s[0]): library.prepare(s[0])
	_task = WorkerThreadPool.add_task(func() -> void:
		for s: Array in spots:                    # the DS skeletons the figures move with: a tenth of a second each
			if library and Players.is_player(s[0]): library._ds_model(s[0])
		_done.call_deferred(build(files, number, spots), number), true, "Wii U world map")      # not behind the shaders, see HdScene._build


func _done(made: Dictionary, number: int) -> void:
	if is_queued_for_deletion():
		if made.has("node"): made.node.free()
		return
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if made.is_empty():
		shown = -2                    # cannot be made: the map of the other styles stays
		return
	_kept[number] = made
	for n: int in _kept.keys():
		if _kept.size() > 2 and n != number and _kept[n].node.get_parent() == null:
			_kept[n].node.free()
			_kept.erase(n)
	if number != _wanted: _start()
	else: _show(made)


func _show(made: Dictionary) -> void:
	if world and world.get_parent() == self: remove_child(world)
	if made.node.get_parent(): made.node.get_parent().remove_child(made.node)
	_info = made
	world = made.node
	add_child(world)
	shown = made.number
	complete = false
	_waited = 0
	_rest = null
	_states = made.states.duplicate()
	_state_picture = made.state_picture
	_state_picture.update(Image.create_from_data(64, 1, false, Image.FORMAT_L8, _states))
	_found.clear()
	for k in _live: _live[k].queue_free()
	_live.clear()


func _exit_tree() -> void:
	if _task >= 0: UiWork.finish(_task)
	_task = -1
	_rest = null


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	for made: Dictionary in _kept.values():      # those that are not shown now
		if is_instance_valid(made.node) and made.node.get_parent() == null: made.node.free()


static func spots_of(feed: HdFeed) -> Array:
	var out := []
	var m: PackedInt32Array = feed.lists.get("d3_model", PackedInt32Array())
	var f: PackedFloat32Array = feed.lists.get("d3_model_f", PackedFloat32Array())
	var names := String(feed.lists.get("d3_names", "")).split("\n")
	for i in m.size() / 12: out.append([names[i].get_slice("\t", 0) if i < names.size() else "", m[i * 12 + 4], Vector3(f[i * 24 + 9], f[i * 24 + 10], f[i * 24 + 11])])
	return out


# ---------------------------------------------------------------- build, on a worker thread

static func build(files: String, number: int, spots: Array) -> Dictionary:
	var pack := Pack.open(files, "w%d" % number)
	var marks := Pack.open(files, "marks")
	if pack.is_empty() or marks.is_empty(): return {}
	var table: Dictionary = Table.WORLDS[number]
	var ground := Ground.new()
	if not ground.read(number): return {}
	ground.build(table)
	var node := Node3D.new()
	var from := Ground.FROM
	var size := Vector2(Ground.SIZE) * Ground.CELL
	var shade := Image.create_empty(Ground.SIZE.x * 2, Ground.SIZE.y * 2, false, Image.FORMAT_L8)
	shade.fill(Color.WHITE)
	_scatter(node, pack, table, ground, spots, shade)
	Cannon.add(marks, K)
	Sign.add(marks, K)
	var blocks: String = ground.blocks.add(pack, K)
	if blocks != "": _put(node, pack, blocks, Vector3(0, Ground.LIFT, 0), K, pack.light)
	_add_arrow(marks)
	for n: String in marks.things: thing(marks, n, pack.light)      # all that may appear later is made now, not while the game runs
	for t: Array in ground.things: _put(node, marks, Cannon.NAME if t[0] == "cannon" else t[0], t[1] + Vector3(0, Ground.LIFT, -BEHIND.get(t[0], 0.0)), K, pack.light)
	for b: Array in ground.bridges: _put(node, marks, Bridge.add(marks, K, b[1], b[2]), b[0] + Vector3(0, Ground.LIFT, 0), K, pack.light)
	var states := PackedByteArray()
	states.resize(64)
	var kinds := Image.create_empty(64, 1, false, Image.FORMAT_RGBA8)      # of what a path is made: colour, and in the last part plain, boards or stones
	for i in mini(ground.paths.size(), 64):
		var look: Array = ground.looks.get(ground.paths[i][0], [Color.WHITE, 0])
		kinds.set_pixel(i, 0, Color(look[0], look[1] * 0.5))
	var kind_picture := ImageTexture.create_from_image(kinds)
	var state_picture := ImageTexture.create_from_image(Image.create_from_data(64, 1, false, Image.FORMAT_L8, states))
	var map := ImageTexture.create_from_image(ground.map)
	var shore := ImageTexture.create_from_image(ground.shore)
	var dark := ImageTexture.create_from_image(shade)
	for i in table.layers.size():
		var l: Dictionary = table.layers[i]
		if ground.tops[i][1].is_empty(): continue
		var top := _picture(pack if l.top.size() < 3 else Pack.open(files, l.top[2]), l.top[0])
		var bright: Color = l.get("bright", table.bright)
		_add(node, _mesh({Mesh.ARRAY_VERTEX: ground.tops[i][0], Mesh.ARRAY_INDEX: ground.tops[i][1]}), _material("ground", pack.light, {"top": top, "wide": l.top[1], "path": _picture(pack, table.path + "_alb"),
			"line": _picture(pack, table.path + "_spm"), "map": map, "number": map, "state": state_picture, "kinds": kind_picture, "shade": dark, "from": from, "size": size, "bright": _rgb(bright), "way": _rgb(table.get("way", table.bright)), "closed": table.closed,
			"edge": _rgb(table.edge), "dark": _rgb(table.dark), "with_paths": 1.0 if l.above < 10.0 else 0.0, "rows": l.get("rows", 1.0), "mirror": 1.0 if table.has("mirror") else 0.0, "tiles": 1.0 if table.path == "RouteRainbow" else 0.0}))
		var c: Array = ground.cliffs[i]
		if c[3].size(): _add(node, _mesh({Mesh.ARRAY_VERTEX: c[0], Mesh.ARRAY_NORMAL: c[1], Mesh.ARRAY_TEX_UV: c[2], Mesh.ARRAY_INDEX: c[3]}), _material("wall", pack.light, {"wall": _picture(pack if l.wall.size() < 4 else Pack.open(files, l.wall[3]), l.wall[0]),
			"wide": Vector2(l.wall[1], l.wall[2]), "deep": l.y + Ground.LIFT - l.low, "mist": 1.0 if table.sea[0] == 4 and i == 0 else 0.0, "below": _rgb(table.sea[2])}))
		var r: Array = ground.rims[i]
		if r[3].size(): _add(node, _mesh({Mesh.ARRAY_VERTEX: r[0], Mesh.ARRAY_NORMAL: r[1], Mesh.ARRAY_COLOR: r[2], Mesh.ARRAY_INDEX: r[3]}), _material("rim", pack.light, {"top": top, "wide": l.top[1],
			"bright": _rgb(bright), "deep": _rgb((table.dark as Color).lerp(Color.WHITE, 0.35))}))
	var sea := PlaneMesh.new()
	sea.size = Vector2(5200, 1700)
	_add(node, sea, _material("sea", pack.light, {"kind": table.sea[0], "deep": _rgb(table.sea[2]), "light": _rgb(table.sea[3]), "shore": shore, "cells": _picture(marks, "Water_alb"), "from": from,
		"size": size})).position = Vector3(0, table.sea[1], -200)
	return {"number": number, "node": node, "states": states, "state_picture": state_picture, "paths": ground.paths}


## Where a world begins the DS has a dark button with an arrow on it. The Wii U game has none, so it is laid on its button here.
static func _add_arrow(marks: Dictionary) -> void:
	if marks.things.has("arrow_own"): return
	var disc: Dictionary = marks.things.mark[0]
	var up := -INF; var wide := 0.0
	for v: Vector3 in disc.pos: up = maxf(up, v.y); wide = maxf(wide, absf(v.x))
	var p := disc.duplicate(true)
	for k in ["pos", "nrm", "uv", "col", "bake", "idx"]: p[k] = p[k].slice(0, 0)
	for q: Vector2 in [Vector2(-0.60, -0.17), Vector2(0.06, -0.17), Vector2(0.06, 0.17), Vector2(-0.60, 0.17), Vector2(0.06, -0.52), Vector2(0.66, 0.0), Vector2(0.06, 0.52)]:
		p.pos.append(Vector3(q.x * wide, up + 0.8, q.y * wide)); p.nrm.append(Vector3.UP); p.uv.append(Vector2.ZERO); p.col.append(Color.WHITE); p.bake.append(Vector2.ZERO)
	p.idx = PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6])
	marks.things.arrow_own = [p]


static func _rgb(c: Color) -> Vector3: return Vector3(c.r, c.g, c.b)


static func _picture(pack: Dictionary, n: String) -> Texture2D:
	var p = pack.pictures.get(n)
	if p == null: return null
	if not p.has("texture"): p.texture = ImageTexture.create_from_image(Pack.image(p))
	return p.texture


static func _material(kind: String, light: Dictionary, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADERS[kind]
	m.set_shader_parameter("sun_to", light.to)
	m.set_shader_parameter("sun_high", light.high)
	m.set_shader_parameter("sun_low", light.low)
	for k: String in values:
		if values[k] != null: m.set_shader_parameter(k, values[k])
	return m


static func _mesh(parts: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	for k: int in parts: a[k] = parts[k]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static func _add(node: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(m)
	return m


## {parts: [[mesh, material], ..], size} of a thing, made once.
static func thing(pack: Dictionary, n: String, light: Dictionary) -> Dictionary:
	if not pack.things.has(n): return {}
	if not pack.has("ready"): pack.ready = {}
	var key := "%s|%s" % [n, light.low]
	if pack.ready.has(key): return pack.ready[key]
	var parts := []
	var box := AABB()
	for p: Dictionary in pack.things[n]:
		var mesh := _mesh({Mesh.ARRAY_VERTEX: p.pos, Mesh.ARRAY_NORMAL: p.nrm, Mesh.ARRAY_TEX_UV: p.uv, Mesh.ARRAY_TEX_UV2: p.bake, Mesh.ARRAY_INDEX: p.idx})
		parts.append([mesh, _material("thing", light, {"picture": _picture(pack, p.picture), "ao": _picture(pack, p.ao), "lit": _picture(pack, p.lit), "power": p.power, "dark": p.shade, "wrap": p.wrap,
			"baked": 1.0 if p.ao != "" else 0.0, "cut": 0.45 if p.cut or p.soft else 0.0})])
		if parts.size() == 1: box.position = p.pos[0]
		for v in p.pos: box = box.expand(v)
	pack.ready[key] = {"parts": parts, "size": box.size}      # no AABB in a store that lives as long as the program: the engine complains at its end
	return pack.ready[key]


## The same thing with its red in another colour: the DS has orange, purple and green mushrooms beside the red ones, the map of the Wii U game only those
const TINTS := {"orange": 0.075, "purple": 0.82, "green": 0.38}
static func tinted(pack: Dictionary, n: String, colour: String) -> String:
	var name := n + "_" + colour
	if pack.things.has(name): return name
	var parts := []
	for p: Dictionary in pack.things[n]:
		var q := p.duplicate()
		var had: Dictionary = pack.pictures.get(p.picture, {})
		if not had.is_empty():
			var key: String = str(p.picture) + "_" + colour
			if not pack.pictures.has(key):
				var img := Image.create_from_data(had.w, had.h, had.get("mips", false), had.format, had.data)
				if not img.is_compressed() or img.decompress() == OK:
					img.clear_mipmaps(); img.convert(Image.FORMAT_RGBA8)
					for y in img.get_height():
						for x in img.get_width():
							var c := img.get_pixel(x, y)
							if c.s > 0.35 and (c.h < 0.06 or c.h > 0.93): img.set_pixel(x, y, Color.from_hsv(TINTS[colour], c.s * (0.8 if colour != "orange" else 1.0), minf(c.v * 1.05, 1.0), c.a))
					img.generate_mipmaps()
					pack.pictures[key] = {"w": img.get_width(), "h": img.get_height(), "mips": true, "format": Image.FORMAT_RGBA8, "data": img.get_data()}
			if pack.pictures.has(key): q.picture = key
		parts.append(q)
	pack.things[name] = parts
	return name


## Trees, rocks and flowers: always the same ones for a world. Nothing may cover a path, a mark, a house or another thing.
static func _scatter(node: Node3D, pack: Dictionary, table: Dictionary, ground: Ground, spots: Array, shade: Image) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 4711
	var keep: Array[Rect2] = []           # places on the ground that have to be seen
	for s: Array in spots:
		var p := Vector2(s[2].x, s[2].z)
		match s[0]:
			"point": keep.append(Rect2(p - Vector2(13, 11), Vector2(26, 22)))
			"tower", "castle": keep.append(Rect2(p - Vector2(42, 60), Vector2(84, 84)))
			"kinoko_p": keep.append(Rect2(p - Vector2(20, 36), Vector2(40, 52)))
			"dragon": keep.append(Rect2(p - Vector2(16, 20), Vector2(32, 34)))
	keep.append_array(ground.buildings)
	var taken: Array[Vector3] = []        # x, z, radius
	var places := {}                      # thing -> transforms
	for b: Array in ground.blocks.places:
		var r: Rect2 = b[0]
		var step := maxf(r.size.y, 8.0)
		for i in maxi(1, ceili(r.size.x / step)): _cast(shade, Vector2(minf(r.position.x + step * (i + 0.5), r.end.x - 2.0), r.end.y - r.size.y * 0.4), step * 0.62, 7.0, pack.light.to)
		taken.append(Vector3(r.get_center().x, r.get_center().y, r.size.length() * 0.45))
	for t: Array in ground.plants:                                  # first those that the DS map has, each in its own place
		var n: String = table.get("plants", {}).get(t[0], "")
		if not pack.things.has(n): continue
		if t.size() > 3 and t[3] != "": n = tinted(pack, n, t[3])
		var box: Vector3 = thing(pack, n, pack.light).size
		var size: float = maxf(t[2], 9.0) / box.y
		var p: Vector2 = t[1]; var half := box.x * 0.5 * size
		taken.append(Vector3(p.x, p.y, half * 0.8))
		keep.append(Rect2(p.x - half, p.y - t[2] * 0.8, half * 2.0, t[2] * 0.8))
		places.get_or_add(n, []).append(Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(p.x, maxf(ground.height(p), table.layers[0].y), p.y)))
		_cast(shade, p, half * 0.8, 10.0, pack.light.to)
	for over_sea: bool in [false, true]:
		for row: Array in table.sea_things if over_sea else table.things:
			var names: Array = row[0].filter(func(n: String) -> bool: return pack.things.has(n))
			if names.is_empty(): continue
			for i in row[1]:
				var n: String = names[luck.randi() % names.size()]
				var size: float = row[3] * K * luck.randf_range(0.9, 1.1)
				var p := Vector2(luck.randf_range(-980.0, 1120.0), luck.randf_range(row[4], row[5]))
				var box: Vector3 = thing(pack, n, pack.light).size
				var half := box.x * 0.5 * size
				var tall: float = box.y * size - row[6]
				var y: float = table.sea[1] if over_sea else ground.height(p)
				if y <= Ground.NONE: continue
				if over_sea:
					if ground.near_land(p, half + 6.0): continue
				elif not ground.level(p, minf(half, 26.0) * 0.8 + 2.0, y): continue
				var room: float = row[2] * 0.5
				if taken.any(func(t: Vector3) -> bool: return Vector2(t.x, t.y).distance_to(p) < t.z + room): continue
				var hides := Rect2(p.x - half, p.y - (tall + y) * 0.88 - 3.0, half * 2.0, maxf((tall + y) * 0.88, 0.0) + 7.0 + box.z * 0.5 * size)
				if keep.any(func(k: Rect2) -> bool: return k.intersects(hides)) or _on_path(ground, hides): continue
				taken.append(Vector3(p.x, p.y, room))
				places.get_or_add(n, []).append(Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(p.x, y - row[6], p.y)))
				if not over_sea and half > 3.0: _cast(shade, p, half, clampf(tall * 0.25, 2.0, 22.0), pack.light.to)
	if table.layers[0].rim == "puffs":            # the shore of a cloud
		for l: Array in ground.shores:
			for q in Ground._even(l[0], l[1], 15.0):
				places.get_or_add("puff", []).append(Transform3D(Basis.from_scale(Vector3(1.0, 1.25, 1.0) * K * luck.randf_range(0.62, 0.9)), Vector3(q.x, luck.randf_range(-15.0, -11.0), q.y)))
		for i in 170: _cast(shade, Vector2(luck.randf_range(-980.0, 1120.0), luck.randf_range(-250.0, 130.0)), luck.randf_range(16.0, 44.0), 0.0, pack.light.to, 0.22)
	for n: String in places:
		for part: Array in thing(pack, n, pack.light).parts:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = part[0]
			many.instance_count = places[n].size()
			for i in places[n].size(): many.set_instance_transform(i, places[n][i])
			var m := MultiMeshInstance3D.new()
			m.multimesh = many
			m.material_override = part[1]
			if table.has("dim"): (part[1] as ShaderMaterial).set_shader_parameter("dim", table.dim)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(m)


static func _on_path(ground: Ground, r: Rect2) -> bool:
	var y := r.position.y
	while y <= r.end.y:
		var x := r.position.x
		while x <= r.end.x:
			if ground.path_distance(Vector2(x, y)) < 10.0: return true
			x += minf(6.0, maxf(r.size.x, 1.0))
		y += 6.0
	return false


## A soft shadow on the ground, away from the light.
static func _cast(img: Image, p: Vector2, r: float, long: float, to: Vector3, strong := 0.62) -> void:
	var d := Vector2(to.x, to.z).normalized() * long * 0.5
	var c := (p + d - Ground.FROM) / 2.0
	var a := Vector2(r + absf(d.x) * 0.6, r * 0.62 + absf(d.y) * 0.6) / 2.0 * 1.25
	for y in range(maxi(0, int(c.y - a.y)), mini(img.get_height(), int(c.y + a.y) + 1)):
		for x in range(maxi(0, int(c.x - a.x)), mini(img.get_width(), int(c.x + a.x) + 1)):
			var q := (Vector2(x + 0.5, y + 0.5) - c) / a
			var s := 1.0 - strong * smoothstep(1.0, 0.45 if strong > 0.5 else 0.0, q.length())
			if s < img.get_pixel(x, y).r: img.set_pixel(x, y, Color(s, s, s))


# ---------------------------------------------------------------- what the game moves

## Before the pieces of the DS are taken: figures that have a model of their own leave the list.
func before(feed: HdFeed) -> void:
	if players.library == null: return
	players.step_on_map(feed, pictures)


func step(feed: HdFeed) -> void:
	if world == null: return
	var made := 0
	var l := feed.lists
	var m: PackedInt32Array = l.get("d3_model", PackedInt32Array())
	var f: PackedFloat32Array = l.get("d3_model_f", PackedFloat32Array())
	var names := String(l.get("d3_names", "")).split("\n")
	var b: PackedInt32Array = l.d3_batch
	var looks := {}                    # model -> picture of its first piece
	for i in range(0, b.size(), HdFeed.Batch.SIZE):
		var row := b[i + HdFeed.Batch.MODEL]
		if row >= 0 and b[i + HdFeed.Batch.TEXTURE] >= 0 and not looks.has(row): looks[row] = l.d3_tex[b[i + HdFeed.Batch.TEXTURE] * 3]
	if _read_paths(l, b, names): _state_picture.update(Image.create_from_data(64, 1, false, Image.FORMAT_L8, _states))
	var here := {}
	for i in m.size() / 12:
		var n := names[i].get_slice("\t", 0) if i < names.size() else ""
		if not n in REPLACED or n == "tree" or n == "shadow": continue
		var key := "%s|%d" % [n, m[i * 12 + 4]]
		here[key] = true
		var node: Node3D = _live.get(key)
		if node == null:
			if not complete and made >= AT_ONCE: continue
			made += 1
			node = _make(n)
			_live[key] = node
			add_child(node)
		node.visible = true
		if n == "dragon":                 # it falls over when it is paid for
			var o := m[i * 12 + 6] * 24
			var q: PackedFloat32Array = l.get("d3_bone_f", PackedFloat32Array())
			if q.size() >= o + 12: node.transform = Transform3D(Vector3(q[o], q[o + 1], q[o + 2]), Vector3(q[o + 3], q[o + 4], q[o + 5]), Vector3(q[o + 6], q[o + 7], q[o + 8]), Vector3(q[o + 9], q[o + 10], q[o + 11]))
			continue
		node.position = Vector3(f[i * 24 + 9], snappedf(f[i * 24 + 10], 16.0), f[i * 24 + 11])      # low land lies at -16, the DS has its marks at -17
		var size := Vector3(f[i * 24], f[i * 24 + 1], f[i * 24 + 2]).length()
		node.scale = Vector3.ONE * (maxf(size, 0.001) if absf(size - 1.0) > 0.01 else 1.0)
		if n == "point" and Vector2(node.position.x, node.position.z).distance_to(_info.paths[0][1][0]) < 4.0:      # where a world begins: the dark button with the arrow
			if node.get_meta("kind", "") != "start":
				node.set_meta("kind", "start")
				var marks := Pack.open(_files, "marks")
				var arrow := _add(node, thing(marks, "arrow_own", Pack.open(_files, "w%d" % shown).light).parts[0][0], (node.get_child(0) as MeshInstance3D).material_override)
				arrow.transform = (node.get_child(0) as Node3D).transform
				arrow.set_instance_shader_parameter("colour", Color(0.95, 0.34, 0.09))
				(node.get_child(0) as GeometryInstance3D).set_instance_shader_parameter("colour", COLOURS.closed)
		elif n == "point" and looks.has(i):
			var kind := _kind_of(looks[i])
			if kind != "" and node.get_meta("kind", "") != kind:
				node.set_meta("kind", kind)
				(node.get_child(0) as GeometryInstance3D).set_instance_shader_parameter("colour", COLOURS[kind])
	if made == 0 and not complete:
		_waited += 1
		var figures: bool = _waited > 240 or players.library == null or not _spots.any(func(s: Array) -> bool: return Players.is_player(s[0]) and not players.library.is_ready(s[0]))      # with its Mario, not before him
		if figures and _rest == null:             # everything is in the scene, but not seen yet: the graphics driver gets ready for it on threads of its own
			_rest = GfxShaders.Rest.new()
			_rest_from = Engine.get_frames_drawn()
		elif figures and Engine.get_frames_drawn() > _rest_from + 4 and _rest.is_there(): complete = true
	for key: String in _live:
		if not here.has(key): _live[key].visible = false


## Which paths are open: the DS draws the others nearly clear.
func _read_paths(l: Dictionary, b: PackedInt32Array, names: PackedStringArray) -> bool:
	var other := false
	var place: PackedByteArray = l.d3_place
	var look: PackedByteArray = l.d3_look
	for i in range(0, b.size(), HdFeed.Batch.SIZE):
		var row := b[i + HdFeed.Batch.MODEL]
		if row < 0 or b[i + HdFeed.Batch.KIND] != HdPieces.Kind.SOFT or b[i + HdFeed.Batch.VERTICES] < 3 or not names[row].begins_with("w%d\t" % (shown + 1)): continue
		var low := Vector3.ONE * 1e9; var high := -low
		for v in b[i + HdFeed.Batch.VERTICES]:
			var o := b[i] + v * 12
			var p := Vector3(place.decode_float(o), place.decode_float(o + 4), place.decode_float(o + 8))
			low = low.min(p); high = high.max(p)
		if fposmod(high.y, 16.0) < 2.2 or fposmod(high.y, 16.0) > 3.6: continue      # paths lie a little above the ground, everything else does not
		var n := _path_in(Rect2(low.x, low.z, high.x - low.x, high.z - low.z))
		if n < 0: continue
		var clear := look[b[i + HdFeed.Batch.LOOK] + 3]      # 8 of 31 while it is closed, 30 when it is open, between them while it appears
		var open := clampi((clear - 66) * 255 / 181, 0, 255)
		if _states[n] != open:
			_states[n] = open
			other = true
	return other


func _path_in(r: Rect2) -> int:
	var key := str(r)
	if not _found.has(key):
		_found[key] = -1
		var best := 0.3
		for n in _info.paths.size():
			var line: PackedVector2Array = _info.paths[n][1]
			var inside := 0
			for p in line:
				if r.grow(1.0).has_point(p): inside += 1
			if float(inside) / line.size() > best:
				best = float(inside) / line.size()
				_found[key] = n
	return _found[key]


func _kind_of(key: int) -> String:
	if _kinds.has(key): return _kinds[key]
	var t: ImageTexture = pictures.get(key)
	if t == null: return ""
	var img := t.get_image()
	var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
	var most := maxf(c.r, maxf(c.g, c.b))
	_kinds[key] = "closed" if most - minf(c.r, minf(c.g, c.b)) < 0.15 else "done" if c.b > c.r else "blink" if c.g > c.r * 0.4 else "open"
	return _kinds[key]


func _make(n: String) -> Node3D:
	var marks := Pack.open(_files, "marks")
	var light: Dictionary = Pack.open(_files, "w%d" % shown).light
	var out := Node3D.new()
	if n == "point":
		var disc := _add(out, thing(marks, "mark", light).parts[0][0], _material("mark", light, {}))
		disc.scale = Vector3.ONE * K * 0.98
		disc.position.y = MARK - 2.0 * K
		disc.set_instance_shader_parameter("colour", COLOURS.closed)
		_put(out, marks, "ring", Vector3(0, MARK, 0), K * 1.02, light)
	elif n == "dragon": _put(out, marks, Sign.NAME, Vector3.ZERO, K, light)
	elif n == "kinoko_p": _put(out, marks, "stump", Vector3(0, 6.5, 0), K * 1.05, light)
	elif HOUSES.has(n): _put(out, marks, HOUSES[n], Vector3(0, 6.5, 0), K * 1.05, light)
	else:
		_put(out, marks, n, PLACES[n] * K + Vector3(0, Ground.LIFT, 0), K, light)
		_put(out, marks, DOORS[n][0], (PLACES[n] + DOORS[n][1]) * K + Vector3(0, Ground.LIFT, 0), K, light)
	return out


static func _put(to: Node3D, pack: Dictionary, n: String, at: Vector3, size: float, light: Dictionary) -> void:
	for part: Array in thing(pack, n, light).get("parts", []):
		var m := _add(to, part[0], part[1])
		m.position = at
		m.scale = Vector3.ONE * size


func show_moment(feed: HdFeed, t: float) -> void: players.show_moment(feed, t)


## Is this DS model drawn by something of this map?
func replaces(n: String) -> bool: return n in REPLACED or n == "w%d" % (shown + 1)
