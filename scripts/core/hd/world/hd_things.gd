class_name HdThings
extends Node3D
## Everything on the tile map that is not ground: blocks, bricks, coins, pipes and decoration. One MultiMesh per kind.

const CELL := 16.0

var shapes: HdShapes
var look: HdTheme
var kind_of := {}     # tile id -> name of a shape (blocks and coins)
var _parts := {}      # tile id -> [thing, column, row] for things of more than one tile
var _cells := {}      # cell -> kind
var _nodes := {}      # kind -> MultiMeshInstance3D
var _changed := {}    # kinds to build again
var _joints: MultiMeshInstance3D
var _built := {}      # cell -> node of a pipe or a thing of several tiles
var _tiles := {}      # the map this was built from


func build(cells: Dictionary, theme: HdTheme, from: HdShapes) -> void:
	for c in get_children(): c.queue_free()
	look = theme
	shapes = from
	kind_of.clear()
	_parts.clear()
	_cells.clear()
	_nodes.clear()
	_joints = null
	var kinds: Dictionary = theme.get_at("tiles", {})
	for kind in kinds:
		for id in kinds[kind]: kind_of[int(id)] = kind
	for thing in theme.get_at("things", []):
		var rows: Array = thing.ids
		for y in rows.size():
			for x in rows[y].size():
				if rows[y][x]: _parts[int(rows[y][x])] = [thing, x, y]
	for c: Vector2i in cells:
		if kind_of.has(cells[c]):
			_cells[c] = kind_of[cells[c]]
			_changed[_cells[c]] = true
	_refresh()
	_built.clear()
	_tiles = cells
	_build_things(cells)
	_build_pipes(cells)
	_own.clear()
	if look.get_at("palms") is Dictionary: _build_palms(cells)
	if look.get_at("mushrooms") is Dictionary:
		_own.merge(HdMushrooms.ids(look))
		var m := HdMushrooms.new()
		add_child(m)
		m.build(cells, look)


# Palms: the tile "first" is the upper left corner of a crown of 4 x 3 tiles, the trunk stands below its middle.
func _build_palms(cells: Dictionary) -> void:
	var d: Dictionary = look.get_at("palms")
	var trunk := {}
	for id in d.trunk: trunk[int(id)] = true
	for id in d.trunk + d.crown: _own[int(id)] = true
	for c: Vector2i in cells:
		if cells[c] != int(d.first): continue
		if cells.get(c + Vector2i(1, 0), -1) == int(d.first): continue      # beside a room its last column is repeated: that is no palm, only its left leaves (3-3, report of 30 Dec)
		var n := 0
		while trunk.has(cells.get(c + Vector2i(1, 3 + n), -1)) or trunk.has(cells.get(c + Vector2i(2, 3 + n), -1)): n += 1
		var high := (n + 1.7) * CELL
		var m := HdMesh.new()
		HdWild.palm(m, high, 36.0, absi(c.x * 7 + c.y), look.colour("colours.palm_leaf"), look.colour("colours.palm_bark"), shapes)
		var node := MeshInstance3D.new()
		node.mesh = m.build(null, look.material("palm"))
		node.position = Vector3((c.x + 2) * CELL, -(c.y + 3 + n) * CELL - 1.0, -9 - c.x % 3)
		add_child(node)


const HdWild := preload("hd_wild.gd")
const HdMushrooms := preload("hd_mushrooms.gd")
var _hidden := {}
var _own := {}  # tile ids drawn by hd_mushrooms.gd


func knows(id: int) -> bool:
	if _hidden.is_empty():
		for x in look.list("hidden") + look.list("hidden_more"): _hidden[int(x)] = true   # numbers in the files are not whole ones
	return _own.has(id) or kind_of.has(id) or _parts.has(id) or _pipe_ids().has(id) or _hidden.has(id)


## The game changed a tile. The map given to build() must already hold the new id.
func set_tile(cell: Vector2i, id: int) -> void:
	var kind: String = kind_of.get(id, "")
	var old: String = _cells.get(cell, "")
	if kind != old:
		if _changed.is_empty(): _refresh.call_deferred()
		if old != "": _changed[old] = true
		_cells.erase(cell)
		if kind != "":
			_cells[cell] = kind
			_changed[kind] = true
	var node: Node3D = _built.get(cell)
	if node or _parts.has(id) or _pipe_ids().has(id):  # a pipe or a larger thing: build what is left of it again
		var cells := {cell: true}
		if node:
			for c in _built:
				if _built[c] == node: cells[c] = true
			node.queue_free()
		for c in cells: _built.erase(c)
		var here := {}
		for c in cells:
			if _tiles.has(c): here[c] = _tiles[c]
		_build_pipes(here)
		if id != 0: _build_things(here)


func _refresh() -> void:
	for kind in _changed:
		var list := []
		for c in _cells:
			if _cells[c] == kind: list.append(c)
		if not _nodes.has(kind):
			var node := MultiMeshInstance3D.new()
			node.multimesh = MultiMesh.new()
			node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			node.multimesh.mesh = shapes.mesh(kind)
			_nodes[kind] = node
			add_child(node)
		var mm: MultiMesh = _nodes[kind].multimesh
		_nodes[kind].set_meta("made", _nodes[kind].get_meta("made", 0) + 1)      # for whoever keeps a copy, see rtx_geometry.gd
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, centre(list[i])))
		_fill_joints(kind, list)
	_changed.clear()


## Blocks with cut corners leave a hole where four of them meet (3-Castle, report of 30 Dec). HdShapes.joint() has what lies behind it.
func _fill_joints(kind: String, list: Array) -> void:
	var mesh := shapes.joint(kind)
	if mesh == null: return
	if _joints == null:
		_joints = MultiMeshInstance3D.new()
		_joints.multimesh = MultiMesh.new()
		_joints.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_joints.multimesh.mesh = mesh
		_joints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_joints)
	var at := joints(list)
	_joints.multimesh.instance_count = at.size()
	for i in at.size(): _joints.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(at[i].x * CELL, -at[i].y * CELL, 0)))


## The corners that belong to four blocks: the cell to the lower right of each
static func joints(cells: Array) -> Array[Vector2i]:
	var there := {}; var out: Array[Vector2i] = []
	for c: Vector2i in cells: there[c] = true
	for c: Vector2i in cells:
		if there.has(c + Vector2i.LEFT) and there.has(c + Vector2i.UP) and there.has(c - Vector2i.ONE): out.append(c)
	return out


static func centre(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL + 8.0, -c.y * CELL - 8.0, 0)


# A thing is built once, at the tile of its lower left corner (or the lowest part that is there).
func _build_things(cells: Dictionary) -> void:
	var done := {}
	for c: Vector2i in cells:
		var part = _parts.get(cells[c])
		if part == null: continue
		var origin: Vector2i = c - Vector2i(part[1], part[2])
		var key := [part[0].shape, origin]
		if done.has(key): continue
		done[key] = true
		var rows: Array = part[0].ids
		var wide := 0
		for r in rows: wide = maxi(wide, r.size())
		var at := Vector3((origin.x + wide * 0.5) * CELL, -(origin.y + rows.size()) * CELL, float(part[0].get("z", 0)))
		var thing: Dictionary = part[0]
		if thing.shape.begins_with("pipe_cross"):  # in the colour of the pipes there
			_pipe_ids()
			for q in [Vector2i(-1, 0), Vector2i(2, 0), Vector2i(0, -1), Vector2i(0, 2)]:
				var tone: String = _family.get(cells.get(origin + q, -1), "")
				if tone != "" and tone != "small": thing = {"shape": part[0].shape + "@" + tone}
		var node := _thing(thing, at, hash(origin))
		add_child(node)
		for y in rows.size():
			for x in rows[y].size(): _built[origin + Vector2i(x, y)] = node


const FORT_FRONT := 27.0          # Mario runs into the fort: so far before it is its right half once more
func _thing(thing: Dictionary, at: Vector3, seed: int) -> Node3D:
	var node: Node3D
	if thing.has("balls"):
		var balls := []
		for b in thing.balls: balls.append([Vector3(b[0], b[1], b[2]), float(b[3])])
		node = shapes.bush(balls, seed)
		if thing.shape != "bush": node.add_child(_one(thing.shape))
	else:
		node = _one(thing.shape)
		node.scale = Vector3.ONE * float(thing.get("size", 1.0))
		if thing.has("look"): node.material_override = look.material(thing.look)
		if thing.shape == "fort":
			var front := _one("fort_front")
			front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in front.mesh.get_surface_count(): front.set_surface_override_material(i, nearer(front.mesh.surface_get_material(i), FORT_FRONT + float(front.mesh.get_meta("back", 0.0))))
			node.add_child(front)
	node.position = at
	return node


static var _near := {}            # shader -> the same one, but nearer

## The same material, drawn where it is and yet before everything that lies up to so many dots in front of it. Moved there it was larger, and a seam
## went down through the castle (2-6, report of 29 Dec).
static func nearer(m: Material, by: float) -> Material:
	if not m is ShaderMaterial or not "void vertex() {" in m.shader.code: return m
	if not _near.has(m.shader):
		var code: String = m.shader.code
		if not "#include \"res://" in code: code = code.replace("#include \"", "#include \"" + HdTheme.SHADERS)
		var at := code.find("void vertex() {") + 15; var deep := 1
		while deep > 0 and at < code.length():
			deep += int(code[at] == "{") - int(code[at] == "}")
			at += 1
		var s := Shader.new()
		s.code = code.insert(at - 1, "	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));\n	vec4 at_front = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0) + vec4(0.0, 0.0, %.2f, 0.0));\n	POSITION.z = at_front.z / at_front.w * POSITION.w;\n" % by)
		_near[m.shader] = s
	var out := m.duplicate() as ShaderMaterial
	out.shader = _near[m.shader]
	return out


func _one(shape: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = shapes.mesh(shape)
	return m


# ---------------------------------------------------------------- pipes

var _pipes := {}
var _family := {}  # tile id -> colour of the pipe

func _pipe_ids() -> Dictionary:  # tile id -> direction, for the first of the two tiles across
	if _pipes.is_empty():
		for id in look.get_at("pipes.upright", []): _pipes[int(id)] = Vector2i.DOWN
		for id in look.get_at("pipes.lying", []): _pipes[int(id)] = Vector2i.RIGHT
		for id in look.get_at("pipes.second", []): _pipes[int(id)] = Vector2i.ZERO
		for id in _pipes: _family[id] = ""
		for f in look.list("pipes.families"):  # {colour, up: [[first, second], ...], lying: [[upper, lower], ...]}
			for way in ["up", "lying"]:
				for pair in f.get(way, []):
					_pipes[int(pair[0])] = Vector2i.DOWN if way == "up" else Vector2i.RIGHT
					_family[int(pair[0])] = f.colour
					if pair.size() > 1:
						_pipes[int(pair[1])] = Vector2i.ZERO
						_family[int(pair[1])] = f.colour
	return _pipes


func _build_pipes(cells: Dictionary) -> void:
	var ids := _pipe_ids()
	var first := {}
	for id in look.get_at("pipes.mouth_first", []): first[int(id)] = true
	var last := {}
	for id in look.get_at("pipes.mouth_last", []): last[int(id)] = true
	var torn_up := {}      # Mega Mario has knocked the rest away
	for id in look.get_at("pipes.torn_up", []): torn_up[int(id)] = true
	var torn_down := {}
	for id in look.get_at("pipes.torn_down", []): torn_down[int(id)] = true
	for c: Vector2i in cells:
		var along = ids.get(cells[c])
		if along == null or along == Vector2i.ZERO: continue
		var tone: String = _family.get(cells[c], "")
		var goes_on := func(q: Vector2i) -> bool: return ids.get(cells.get(q, -1)) == along and _family.get(cells.get(q, -1), "") == tone
		if goes_on.call(c - along): continue
		var n := 1
		while goes_on.call(c + along * n): n += 1
		var low: int = cells[c + along * (n - 1)]
		var torn := [torn_up.has(cells[c]) or n > 1 and torn_down.has(cells[c]), torn_down.has(low) or n > 1 and torn_up.has(low)]
		var into := Vector2.ZERO
		if along == Vector2i.RIGHT and reach > 0.0: into = Vector2(reach if meets(cells, c, along, ids) else 0.0, reach if meets(cells, c + along * (n - 1), -along, ids) else 0.0)
		var node := _pipe(c, along, n, first.has(cells[c]), last.has(low), tone, torn, into)
		var across := Vector2i.RIGHT if along == Vector2i.DOWN else Vector2i.DOWN
		for i in n:
			_built[c + along * i] = node
			_built[c + along * i + across] = node


## So far a lying pipe goes into the ground beside it. The rock of the Wii U game is rounded and begins a little farther in: there was a gap (3-3,
## report of 30 Dec)
var reach := 0.0

## Is there ground where the pipe ends? c: its last tile, along: into the pipe
static func meets(cells: Dictionary, c: Vector2i, along: Vector2i, pipes: Dictionary) -> bool:
	return range(2).all(func(i: int) -> bool: return cells.get(c - along + Vector2i(0, i), 0) != 0 and not pipes.has(cells.get(c - along + Vector2i(0, i), 0)))


# cell: upper left tile of the pipe. mouth_a: thick end at the start, mouth_b: at the end. torn: the same two ends are broken off.
func _pipe(cell: Vector2i, along: Vector2i, count: int, mouth_a: bool, mouth_b: bool, tone := "", torn := [false, false], into := Vector2.ZERO) -> Node3D:
	into *= Vector2(float(not mouth_a and not torn[0]), float(not mouth_b and not torn[1]))
	var node := pipe_of(count * CELL + into.x + into.y, [0 if mouth_a else 2 if torn[0] else 1, 0 if mouth_b else 2 if torn[1] else 1], tone)
	var middle := 8.0 if tone == "small" else 16.0
	node.transform = Transform3D(Basis() if along == Vector2i.DOWN else Basis(Vector3.BACK, PI / 2), Vector3(cell.x * CELL, -cell.y * CELL, 0) + (Vector3(middle, 0, 0) if along == Vector2i.DOWN else Vector3(-into.x, -middle, 0))) * node.transform
	add_child(node)
	return node


## A pipe from its upper end at y = 0 down to -length. ends: how the upper and the lower one look, 0 mouth, 1 cut straight, 2 torn.
func pipe_of(length: float, ends: Array, tone := "") -> Node3D:
	const PARTS := ["pipe_mouth", "", "pipe_torn"]
	const HIGH := [HdShapes.PIPE_MOUTH, 0.0, HdShapes.PIPE_TORN]
	var small := tone == "small"  # one tile wide
	if small: tone = ""
	var end := "" if tone == "" else "@" + tone
	var node := Node3D.new()
	var from := 0.0
	var to := length
	if ends[0] != 1:
		node.add_child(_one(PARTS[ends[0]] + end))
		from = HIGH[ends[0]]
	if ends[1] != 1:
		var m := _one(PARTS[ends[1]] + end)
		m.transform = Transform3D(Basis(Vector3.BACK, PI), Vector3(0, -length, 0))
		node.add_child(m)
		to -= HIGH[ends[1]]
	if to > from:
		var body := _one("pipe_body" + end)
		body.scale = Vector3(1, to - from, 1)
		body.position = Vector3(0, -from, 0)
		node.add_child(body)
	if small: node.scale = Vector3(0.5, 1, 0.5)
	return node
