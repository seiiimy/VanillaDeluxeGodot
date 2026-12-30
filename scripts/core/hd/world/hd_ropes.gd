extends Node3D
## The long ropes that sag under whoever stands on them or hangs from them. The game draws one as a row of small flat pictures; here it is made of
## three twisted strands like the ropes that belong to the level (_rope in hd_props.gd). Its mesh is straight and built once, the graphics card bends
## it to the points of the game. Called by hd_scene.gd like hd_slabs.gd:
##   step(feed, world) -> Array      after every game step: numbers of the objects that are drawn here
##   show_moment(feed, t)

const B := HdFeed.Batch
const ROPE := 0xe8                  # SaggingRope
const POINTS := 48                  # heights along the rope the shader gets
const TWIST := 12.0                 # dots for once around
const PART := 192.0                 # meshes are built in lengths of so many dots
const STEP := 1.5
const ROUND := 8
const WIND := 1.05                  # how far a strand runs from the middle, and how thick it is
const THICK := 1.3
const FRONT := 6.5                  # before the coins that hang on it
const BEND := "
uniform float ends[2];
uniform float base = 0.0;
uniform float heights[48];
float height_at(float x) {
	float k = clamp((x - ends[0]) / max(ends[1] - ends[0], 1.0), 0.0, 1.0) * 47.0;
	int i = min(int(k), 46);
	return mix(heights[i], heights[i + 1], k - float(i));
}
void vertex() {
	float x = clamp(VERTEX.x + base, ends[0], ends[1]);
	float slope = (height_at(x + 3.0) - height_at(x - 3.0)) / 6.0;
	VERTEX = vec3(x - VERTEX.y * slope, height_at(x) + VERTEX.y, VERTEX.z);
	NORMAL = normalize(vec3(NORMAL.x - NORMAL.y * slope, NORMAL.y + NORMAL.x * slope, NORMAL.z));
"

var _nodes := {}                    # object -> [node, material, now, last, step, seen, length]; now and last: [from, to, heights]
var _meshes := {}                   # length -> ArrayMesh
var _of: HdWorld


func step(feed: HdFeed, world: HdWorld) -> Array:
	if world != _of:
		_of = world
		for n: Array in _nodes.values(): n[0].queue_free()
		_nodes.clear()
	for n: Array in _nodes.values(): n[5] = false
	var out := []
	if world and world.look:
		var b: PackedInt32Array = feed.lists.get("d3_batch", PackedInt32Array())
		var ropes := {}             # object -> {x: [lowest, highest]}
		for o in range(0, b.size(), B.SIZE):
			if b[o + B.OBJECT_KIND] != ROPE or b[o + B.OBJECT] == 0 or b[o + B.MODEL] >= 0: continue
			var place: PackedByteArray = feed.lists.d3_place
			var rows: Dictionary = ropes.get_or_add(b[o + B.OBJECT], {})
			for i in b[o + B.VERTICES]:
				var at := b[o + B.PLACE] + i * 12
				var x := roundf(place.decode_float(at)); var y := place.decode_float(at + 4)
				var r: Vector2 = rows.get(x, Vector2(y, y))
				rows[x] = Vector2(minf(r.x, y), maxf(r.y, y))
		for id: int in ropes:
			if ropes[id].size() < 2: continue
			_show(feed, id, ropes[id])
			out.append(id)
	for id: int in _nodes.keys():
		var n: Array = _nodes[id]
		n[0].visible = n[5]
		if not n[5] and feed.step - n[4] > 300:
			n[0].queue_free()
			_nodes.erase(id)
	return out


func _show(feed: HdFeed, id: int, rows: Dictionary) -> void:
	var xs := rows.keys()
	xs.sort()
	var now := points_of(xs, rows)
	var move := feed.piece_offset(false)
	now[0] += move.x
	now[1] += move.x
	for i in POINTS: now[2][i] += move.y
	var long := ceilf((now[1] - now[0]) / PART + 1.0) * PART
	if not _nodes.has(id) or _nodes[id][6] < long:
		if _nodes.has(id): _nodes[id][0].queue_free()
		var node := MeshInstance3D.new()
		node.mesh = _mesh(long)
		node.material_override = _bending(_of.look.material("wood"))
		node.layers = HdLight.SCENERY
		node.custom_aabb = AABB(Vector3(-20000, -20000, -20), Vector3(40000, 40000, 40))      # it lies where the shader puts it
		add_child(node)
		_nodes[id] = [node, node.material_override, now, now, feed.step, true, long]
	var n: Array = _nodes[id]
	if feed.step != n[4]:
		n[3] = n[2] if feed.step - n[4] < 4 and absf(n[2][0] - now[0]) < 24.0 else now
		n[4] = feed.step
	n[2] = now
	n[5] = true


## [from, to, height of its middle at POINTS places between them]
static func points_of(xs: Array, rows: Dictionary) -> Array:
	var heights := PackedFloat32Array()
	var k := 0
	for i in POINTS:
		var x: float = lerpf(xs[0], xs[-1], i / (POINTS - 1.0))
		while k < xs.size() - 2 and xs[k + 1] < x: k += 1
		var a: Vector2 = rows[xs[k]]; var b: Vector2 = rows[xs[k + 1]]
		heights.append(lerpf((a.x + a.y) / 2, (b.x + b.y) / 2, clampf((x - xs[k]) / maxf(xs[k + 1] - xs[k], 0.01), 0.0, 1.0)))
	return [float(xs[0]), float(xs[-1]), heights]


func show_moment(_feed: HdFeed, t: float) -> void:
	for n: Array in _nodes.values():
		if not n[5]: continue
		var m: ShaderMaterial = n[1]; var a: Array = n[3]; var b: Array = n[2]
		var heights := PackedFloat32Array()
		heights.resize(POINTS)
		for i in POINTS: heights[i] = lerpf(a[2][i], b[2][i], t)
		var from := lerpf(a[0], b[0], t)
		m.set_shader_parameter("ends", PackedFloat32Array([from, lerpf(a[1], b[1], t)]))
		m.set_shader_parameter("base", floorf(from / TWIST) * TWIST)      # the strands stay where they are when the picture shows more of the rope
		m.set_shader_parameter("heights", heights)


static var _shaders := {}
static func _bending(from: Material) -> ShaderMaterial:
	var out := from.duplicate() as ShaderMaterial
	if not _shaders.has(out.shader):
		var s := Shader.new()
		s.code = out.shader.code.replace("#include \"style", "#include \"" + HdTheme.SHADERS + "style").replace("#include \"mirror", "#include \"" + HdTheme.SHADERS + "mirror").replace("#include \"shine", "#include \"" + HdTheme.SHADERS + "shine").replace("void vertex() {", BEND)
		_shaders[out.shader] = s
	out.shader = _shaders[out.shader]
	return out


func _mesh(long: float) -> ArrayMesh:
	if not _meshes.has(long):
		var m := HdMesh.new()
		var stations := int(long / STEP) + 1
		for k in 3:
			m.tint = [Color("#f2d58a"), Color("#d9b160"), Color("#ffecb4")][k]
			var first := m.v.size()
			for i in stations:
				var around := i * STEP / TWIST * TAU + k * TAU / 3
				var middle := Vector3(i * STEP, sin(around) * WIND, cos(around) * WIND + FRONT)
				for q in ROUND + 1:
					var out := Vector3(0, sin(TAU * q / ROUND), cos(TAU * q / ROUND))
					m.vert(middle + out * THICK, out)
			m.grid(first, stations, ROUND + 1)
		_meshes[long] = m.build()
	return _meshes[long]
