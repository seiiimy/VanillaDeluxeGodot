extends Node3D
## The flags at the end of a level: the one that slides down the pole and the one that goes up on the castle. A style can have shapes of its own for
## them (HdWorld.own_shape). In all styles the second one is not shown before it rises: it waits 48 dots lower and looked out between the battlements
## (2-6, report of 29 Dec). The balls of fire of the Flame Chomp are done here, too: a flat model with a DS picture on it.
## Called by hd_scene.gd like hd_slabs.gd.

const NAMES := {"s_flag": "flag_win", "obj_goal_flag": "flag", "obj_goal_flagR": "flag_red", "keronpa_body": "fire"}
const SIZE := {"keronpa_body": 8.0}      # these are balls with the radius 1
const MODEL := 12              # numbers per row of d3_model, see players.gd
const PAINT := 11
const WAITS := 48.0            # SFlag::mDrawOffsetY at the beginning
const FRONT := 1.0

var _nodes := {}               # object -> [node, now, last, seen, shape]
var _of: HdWorld


func step(feed: HdFeed, world: HdWorld) -> Array:
	if world != _of:
		_of = world
		for n: Array in _nodes.values(): n[0].queue_free()
		_nodes.clear()
	for n: Array in _nodes.values(): n[3] = false
	var out := []
	var m: PackedInt32Array = feed.lists.get("d3_model", PackedInt32Array())
	if world and not m.is_empty():
		var names := String(feed.lists.get("d3_names", "")).split("\n")
		var f: PackedFloat32Array = feed.lists.get("d3_model_f", PackedFloat32Array())
		for i in mini(m.size() / MODEL, names.size()):
			var name := names[i].get_slice("\t", 0)
			if not NAMES.has(name) or f.size() < i * 24 + 24: continue
			var id := m[i * MODEL + 2]
			var now := _place(f, i * 24)
			if name == "s_flag" and not _rises(feed, id, now.origin.y):
				out.append(id)
				continue
			var mesh := world.own_shape(NAMES[name], _who(names, m) if name == "s_flag" else 0)
			if mesh == null: continue
			out.append(id)
			var by := Basis.from_scale(Vector3.ONE * float(SIZE.get(name, 1.0)))
			while _nodes.has(id) and _nodes[id][3]: id += 0x1000000      # one object with several of them
			_show(id, mesh, now * Transform3D(by, Vector3.ZERO), _place(f, i * 24 + 12) * Transform3D(by, Vector3.ZERO))
	for id: int in _nodes.keys():
		_nodes[id][0].visible = _nodes[id][3]
	return out


func _rises(feed: HdFeed, id: int, y: float) -> bool:
	for row in feed.object_count():
		if feed.object(row, HdFeed.Obj.ID) == id: return rises(y, feed.object(row, HdFeed.Obj.Y))
	return true


## y: where it is drawn, up. place: of the object, 1/4096 dots, as in the game's list
static func rises(y: float, place: int) -> bool: return absf(y - place / 4096.0) < WAITS - 0.5 or absf(y + place / 4096.0) < WAITS - 0.5


## Whose sign it carries: 0 Mario, 1 Luigi, 2 the yellow Toad, 3 the blue one
static func _who(names: PackedStringArray, m: PackedInt32Array) -> int:
	for i in mini(m.size() / MODEL, names.size()):
		var name := names[i].get_slice("\t", 0)
		if not name in ["mario_model", "small_model", "luigi_model", "s_luigi_model"]: continue
		var paint := m[i * MODEL + PAINT]
		return 1 + clampi(paint, 1, 2) if paint > 0 else int(name.contains("luigi"))
	return 0


func _show(id: int, mesh: Mesh, now: Transform3D, last: Transform3D) -> void:
	if not _nodes.has(id):
		var node := MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.layers = HdLight.SCENERY
		add_child(node)
		_nodes[id] = [node, now, last, true, null]
	var n: Array = _nodes[id]
	if n[4] != mesh:
		n[4] = mesh
		n[0].mesh = mesh
	n[1] = now
	n[2] = last if last.origin.distance_to(now.origin) < 24.0 else now
	n[3] = true


func show_moment(feed: HdFeed, t: float) -> void:
	var move := feed.piece_offset(false)
	for id: int in _nodes:
		var n: Array = _nodes[id]
		if not n[3]: continue
		var at: Transform3D = (n[2] as Transform3D).interpolate_with(n[1], t)
		at.origin += feed.moves.get(id, Vector3.ZERO) + Vector3(move.x, move.y, FRONT)
		n[0].transform = at


static func _place(f: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(Vector3(f[o], f[o + 1], f[o + 2]), Vector3(f[o + 3], f[o + 4], f[o + 5]), Vector3(f[o + 6], f[o + 7], f[o + 8]), Vector3(f[o + 9], f[o + 10], f[o + 11]))
