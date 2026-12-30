extends Node3D
## Models of the DS that are only a picture on a square, as things of their own. Called by hd_scene.gd like hd_slabs.gd:
##   the flags at the end of a level: the one that slides down the pole and the one that goes up on the castle (HdWorld.own_shape has them). In all
##   styles the second one is not shown before it rises: it waits 48 dots lower and looked out between the battlements (2-6, report of 29 Dec)
##   the balls of fire of the Flame Chomp (own_shape)
##   the gates in the sewers that turn when somebody runs against them (2-3, report of 29 Dec)

const NAMES := {"s_flag": "flag_win", "obj_goal_flag": "flag", "obj_goal_flagR": "flag_red", "keronpa_body": "fire", "W_ben": "gate", "W_ben_01": "gate_left"}
const SIZE := {"keronpa_body": 8.0}      # these are balls with the radius 1
const MODEL := 12              # numbers per row of d3_model, see players.gd
const PAINT := 11
const WAITS := 48.0            # SFlag::mDrawOffsetY at the beginning
const FRONT := {"W_ben": 16.0, "W_ben_01": 16.0}      # the gates lie on the wall of bricks, not in it

var _nodes := {}               # object -> [node, now, last, seen, shape]
var _of: HdWorld


func step(feed: HdFeed, world: HdWorld) -> Array:
	if world != _of:
		_of = world
		_gates.clear()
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
			if mesh == null: mesh = _gate(1.0 if name == "W_ben" else -1.0) if name.begins_with("W_ben") else null
			if mesh == null: continue
			out.append(id)
			var by := Basis.from_scale(Vector3.ONE * float(SIZE.get(name, 1.0)))
			while _nodes.has(id) and _nodes[id][3]: id += 0x1000000      # one object with several of them
			_show(id, mesh, pressed(now, feed.piece_offset(false)) * Transform3D(by, Vector3.ZERO), pressed(_place(f, i * 24 + 12), feed.piece_offset(true)) * Transform3D(by, Vector3.ZERO))
			_nodes[id][5] = FRONT.get(name, 1.0)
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
		_nodes[id] = [node, now, last, true, null, 1.0]
	var n: Array = _nodes[id]
	if n[4] != mesh:
		n[4] = mesh
		n[0].mesh = mesh
		HdTheme.carry(n[0])
	n[1] = now
	n[2] = last if last.origin.distance_to(now.origin) < 24.0 else now
	n[3] = true


## A golden plate of 15 x 38 that hangs on one end, with the arrow that shows the way through. side: 1 it points to +x
var _gates := {}
func _gate(side: float) -> ArrayMesh:
	if _gates.has(side): return _gates[side]
	var m := HdMesh.new()
	for q: Array in [[0.0, 5.0, "8c6206"], [1.1, 6.4, "ffc92e"], [2.7, 6.0, "e09c0c"]]:      # rim, frame, the field in it
		var by: float = q[0]
		m.tint = Color(q[2])
		m.xf.origin = Vector3(0, 0, q[1] - 5.0 if q[2] != "e09c0c" else 1.0)
		m.add_plate(PackedVector2Array([Vector2(-7.6 + by, 7.3 + by), Vector2(7.6 - by, 7.3 + by), Vector2(7.6 - by, 41.4 - by * 0.4), Vector2(4.0 - by * 0.4, 45.6 - by), Vector2(-4.0 + by * 0.4, 45.6 - by), Vector2(-7.6 + by, 41.4 - by * 0.4)]), 5.0, 0.7, 3)
	for q: Array in [[4.6, 7.4, 1.6, "ffffff"], [2.6, 4.0, 2.2, "f0301c"]]:
		var wide: float = q[0]; var high: float = q[1]
		var line := PackedVector2Array([Vector2(-wide * 0.9, 25.0 - high), Vector2(wide, 25.0), Vector2(-wide * 0.9, 25.0 + high)])
		if side < 0.0: line = PackedVector2Array([Vector2(wide * 0.9, 25.0 + high), Vector2(-wide, 25.0), Vector2(wide * 0.9, 25.0 - high)])
		m.tint = Color(q[3])
		m.xf.origin = Vector3(0, 0, q[2])
		m.add_plate(line, 5.0, 0.4, 2)
	_gates[side] = m.build(null, _of.look.material("used"))
	return _gates[side]


func show_moment(feed: HdFeed, t: float) -> void:
	for id: int in _nodes:
		var n: Array = _nodes[id]
		if not n[3]: continue
		var at: Transform3D = (n[2] as Transform3D).interpolate_with(n[1], t)
		at.origin += feed.moves.get(id, Vector3.ZERO) + Vector3(0.0, 0.0, n[5])
		n[0].transform = at


## Where it stands in the scene. The game has the gates 160 dots behind the player, only to sort them: like everything else they are pressed together
## (HdFeed.depth). With the bare number they stood 112 dots before the wall and slid over it when the camera moved (2-3, report of 30 Dec)
static func pressed(at: Transform3D, offset: Vector3) -> Transform3D:
	at.origin = Vector3(at.origin.x + offset.x, at.origin.y + offset.y, HdFeed.depth(at.origin.z + offset.z + HdFeed.PLAY_Z))
	return at


static func _place(f: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(Vector3(f[o], f[o + 1], f[o + 2]), Vector3(f[o + 3], f[o + 4], f[o + 5]), Vector3(f[o + 6], f[o + 7], f[o + 8]), Vector3(f[o + 9], f[o + 10], f[o + 11]))
