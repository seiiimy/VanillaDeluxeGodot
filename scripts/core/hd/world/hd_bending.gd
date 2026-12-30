extends Node3D
## What gives way under the players. The long ropes that sag: the game draws one as a row of small flat pictures, here it is made of three twisted
## strands like the ropes that belong to the level (_rope in hd_props.gd). And the deep snow of World 5 in which they sink: it lies in front of them.
## The meshes are straight and built once, the graphics card bends them to the points of the game. Called by hd_scene.gd like hd_slabs.gd:
##   step(feed, world) -> Array      after every game step: numbers of the objects that are drawn here
##   show_moment(feed, t)

const B := HdFeed.Batch
const ROPE := 0xe8                  # SaggingRope
const SNOW := 0xc8                  # SinkingSurface
const DEEP := 40.0                  # height of the straight piece of snow, the shader stretches it to what the game has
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
uniform float bottom = 0.0;
uniform float deep = 0.0;       // 0: a rope. Else snow: its lower edge stays where it is, both ends are round
float height_at(float x) {
	float k = clamp((x - ends[0]) / max(ends[1] - ends[0], 1.0), 0.0, 1.0) * 47.0;
	int i = min(int(k), 46);
	return mix(heights[i], heights[i + 1], k - float(i));
}
void vertex() {
	float x = clamp(VERTEX.x + base, ends[0], ends[1]);
	float slope = (height_at(x + 3.0) - height_at(x - 3.0)) / 6.0;
	if (deep > 0.0) {
		float k = clamp(min(x - ends[0], ends[1] - x) / 7.0, 0.0, 1.0), round_end = 1.0 - sqrt(1.0 - (1.0 - k) * (1.0 - k));
		VERTEX = vec3(x, height_at(x) - round_end * 5.0 + VERTEX.y * (height_at(x) - round_end * 5.0 - bottom) / deep, VERTEX.z - round_end * 6.0);
		NORMAL = normalize(vec3(-slope * NORMAL.y + sign(x - (ends[0] + ends[1]) * 0.5) * (1.0 - k) * 1.2, NORMAL.y, NORMAL.z));
		vec4 at = MODEL_MATRIX * vec4(VERTEX, 1.0);        // before everybody, but as large as if it lay where they are
		vec4 near = PROJECTION_MATRIX * (VIEW_MATRIX * (at + vec4(0.0, 0.0, 34.0, 0.0)));
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * at);
		POSITION.z = near.z / near.w * POSITION.w;
	} else {
		VERTEX = vec3(x - VERTEX.y * slope, height_at(x) + VERTEX.y, VERTEX.z);
		NORMAL = normalize(vec3(NORMAL.x - NORMAL.y * slope, NORMAL.y + NORMAL.x * slope, NORMAL.z));
		POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));      // has to be told here, too, or the rope is nowhere
	}
"

var _nodes := {}                    # object -> [node, material, now, last, step, seen, length, kind]; now and last: [from, to, heights, lower edge]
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
		var kinds := {}
		for o in range(0, b.size(), B.SIZE):
			if not b[o + B.OBJECT_KIND] in [ROPE, SNOW] or b[o + B.OBJECT] == 0 or b[o + B.MODEL] >= 0: continue
			kinds[b[o + B.OBJECT]] = b[o + B.OBJECT_KIND]
			var place: PackedByteArray = feed.lists.d3_place
			var rows: Dictionary = ropes.get_or_add(b[o + B.OBJECT], {})
			for i in b[o + B.VERTICES]:
				var at := b[o + B.PLACE] + i * 12
				var x := roundf(place.decode_float(at)); var y := place.decode_float(at + 4)
				var r: Vector2 = rows.get(x, Vector2(y, y))
				rows[x] = Vector2(minf(r.x, y), maxf(r.y, y))
		for id: int in ropes:
			if ropes[id].size() < 2: continue
			_show(feed, id, ropes[id], kinds[id])
			out.append(id)
	for id: int in _nodes.keys():
		var n: Array = _nodes[id]
		n[0].visible = n[5]
		if not n[5] and feed.step - n[4] > 300:
			n[0].queue_free()
			_nodes.erase(id)
	return out


func _show(feed: HdFeed, id: int, rows: Dictionary, kind: int) -> void:
	var xs := rows.keys()
	xs.sort()
	var now := points_of(xs, rows, 1.0 if kind == SNOW else 0.5)
	var move := feed.piece_offset(false)
	now[0] += move.x
	now[1] += move.x
	for i in POINTS: now[2][i] += move.y
	now[3] += move.y
	var long := ceilf((now[1] - now[0]) / PART + 1.0) * PART
	if not _nodes.has(id) or _nodes[id][6] < long:
		if _nodes.has(id): _nodes[id][0].queue_free()
		var node := MeshInstance3D.new()
		node.mesh = _mesh(long) if kind == ROPE else _snow(long)
		var painted := kind == SNOW and CoreOptions.deluxe_style().begins_with("N_wiiu")
		node.material_override = _bending(_of.look.material("wood" if kind == ROPE else "grass"), painted)
		if kind == SNOW:
			var m := node.material_override as ShaderMaterial
			m.set_shader_parameter("deep", DEEP)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # it stands farther in front than it lies, and darkened itself
			if painted:                           # the colours of the ground beside it
				for c: Array in [["top", "#f2faff"], ["mid", "#c4e0fa"], ["low", "#6ea6e4"]]: m.set_shader_parameter(c[0], Color(c[1]))
		node.set_meta("no_rays", true)            # the rays would only know the straight mesh
		node.layers = HdLight.SCENERY
		node.custom_aabb = AABB(Vector3(-20000, -20000, -20), Vector3(40000, 40000, 40))      # it lies where the shader puts it
		add_child(node)
		_nodes[id] = [node, node.material_override, now, now, feed.step, true, long, kind]
	var n: Array = _nodes[id]
	if feed.step != n[4]:
		n[3] = n[2] if feed.step - n[4] < 4 and absf(n[2][0] - now[0]) < 24.0 else now
		n[4] = feed.step
	n[2] = now
	n[5] = true


## [from, to, height at POINTS places between them, lowest dot]. part: 0.5 = of its middle, 1 = of its upper edge
static func points_of(xs: Array, rows: Dictionary, part := 0.5) -> Array:
	var heights := PackedFloat32Array()
	var lowest := INF
	var k := 0
	for r: Vector2 in rows.values(): lowest = minf(lowest, r.x)
	for i in POINTS:
		var x: float = lerpf(xs[0], xs[-1], i / (POINTS - 1.0))
		while k < xs.size() - 2 and xs[k + 1] < x: k += 1
		var a: Vector2 = rows[xs[k]]; var b: Vector2 = rows[xs[k + 1]]
		heights.append(lerpf(lerpf(a.x, a.y, part), lerpf(b.x, b.y, part), clampf((x - xs[k]) / maxf(xs[k + 1] - xs[k], 0.01), 0.0, 1.0)))
	return [float(xs[0]), float(xs[-1]), heights, lowest]


func show_moment(_feed: HdFeed, t: float) -> void:
	for n: Array in _nodes.values():
		if not n[5]: continue
		var m: ShaderMaterial = n[1]; var a: Array = n[3]; var b: Array = n[2]
		var heights := PackedFloat32Array()
		heights.resize(POINTS)
		for i in POINTS: heights[i] = lerpf(a[2][i], b[2][i], t)
		var from := lerpf(a[0], b[0], t)
		m.set_shader_parameter("ends", PackedFloat32Array([from, lerpf(a[1], b[1], t)]))
		m.set_shader_parameter("bottom", lerpf(a[3], b[3], t))
		m.set_shader_parameter("base", from if n[7] == SNOW else floorf(from / TWIST) * TWIST)      # the strands stay where they are when the picture shows more of the rope
		m.set_shader_parameter("heights", heights)


static var _shaders := {}
## painted: without light, like the pictures of the Wii U ground
static func _bending(from: Material, painted := false) -> ShaderMaterial:
	var out := from.duplicate() as ShaderMaterial
	var key := [out.shader, painted]
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = out.shader.code.replace("#include \"style", "#include \"" + HdTheme.SHADERS + "style").replace("#include \"mirror", "#include \"" + HdTheme.SHADERS + "mirror").replace("#include \"shine", "#include \"" + HdTheme.SHADERS + "shine")
		if "void vertex() {" in s.code: s.code = s.code.replace("void vertex() {", BEND)
		else: s.code = s.code.replace("void fragment() {", BEND + "}\n\nvoid fragment() {")
		if painted: s.code = s.code.replace("render_mode ", "render_mode unshaded, ")
		_shaders[key] = s
	out.shader = _shaders[key]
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


## Deep snow, DEEP high, its upper edge at 0: a round lip in front, cushions along the lower edge like those of the snow that covers the ground.
func _snow(long: float) -> ArrayMesh:
	var key := -long
	if not _meshes.has(key):
		var m := HdMesh.new()
		var stations := int(long / 3.0) + 1
		const RING := [[0.0, -14.0], [0.0, 8.0], [-0.8, 12.0], [-3.0, 15.0], [-6.5, 16.5], [-14.0, 17.0], [-24.0, 17.0], [-31.0, 17.4], [-36.0, 16.8], [-39.0, 14.6], [-40.0, 11.5]]      # height, z
		for i in stations:
			var x := i * 3.0
			var lobe := absf(sin(x / 13.0 * PI + 0.6 * sin(x / 31.0)))         # 0 between two cushions
			for k in RING.size():
				var h: float = RING[k][0]; var z: float = RING[k][1]
				if h < -26.0: h += (1.0 - lobe) * 5.0 * (-26.0 - h) / 14.0; z -= (1.0 - lobe) * 1.6
				var up: Array = RING[maxi(k - 1, 0)]; var low: Array = RING[mini(k + 1, RING.size() - 1)]
				var out := Vector2(up[0] - low[0], up[1] - low[1])
				m.vert(Vector3(x, h, z), Vector3(0, -out.y, out.x).normalized(), Vector2(x, float(k) / (RING.size() - 1)), Color(lerpf(1.0, lobe, clampf((-h - 20.0) / 14.0, 0.0, 1.0)), clampf((-h - 22.0) / 26.0, 0.0, 1.0), 0.5))
		m.grid(0, stations, RING.size(), true)
		_meshes[key] = m.build()
	return _meshes[key]
