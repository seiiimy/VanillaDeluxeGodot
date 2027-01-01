class_name HdRtxGeometry
extends RefCounted
## The Deluxe scene as the graphics card's ray tracing structures. Reads the nodes, changes nothing in them.
##
##   look_for(roots, eye)  which things belong into it now: everything near the camera. Cheap, but not for every frame
##   work(usec)            builds what is missing, for at most about this long. True = nothing is missing any more
##   new_step()            the game made a step: the DS models are new
##   place(feed, pieces, t)   once per picture: moving things get their pose, everything gets its place
##
## Nothing is read back from the graphics card: a compute shader copies the engine's own mesh buffers, posed like the
## engine's vertex shader does it, into one big list of triangles. Kinds of parts:
##   STILL   scenery. Built once. Its node may move as a whole (background layers)
##   SPIN    coins: one shape, placed many times
##   SKIN    characters (shaders/hd_char.gdshaderinc in ../wii). Posed for every picture
##   PIECES  the DS game's own models (render/hd_pieces.gd). Posed for every picture
## SKIN and PIECES also know where every corner was in the picture before, so their motion is exact.

const DIR := "res://scripts/core/hd/rtx/shaders/"
const ROW := 96                  # bytes per part in the table, struct Part in rtx_trace.glsl
const REACH := 700.0             # to both sides of the picture's middle: what can throw a shadow into it
const MOST_TRIANGLES := 2400000
const MOST_THINGS := 1024
const BUFFER_BITS := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT | RenderingDevice.BUFFER_CREATION_AS_STORAGE_BIT \
	| RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
enum Kind { STILL, SKIN, PIECES, SPIN }
enum Flag { THIN = 1, GLOWS = 2, SHINY = 4, MOVES = 8, GRASS = 16, FIGURE = 32, OWN_LIGHT = 64 }      # OWN_LIGHT: its picture is finished, with the light of its own game in it
enum Mask { SOLID = 1, GRASS = 2, FIGURE = 4 }

## Scenery shaders: where the colour of a thing comes from when it is not on the screen, and how it takes light.
## colours: uniforms whose middle is the colour. vertex: COLOR.rgb is the colour, in sRGB.
const LOOKS := {
	"solid": {"vertex": true}, "masonry": {"vertex": true}, "coin": {"vertex": true, "flags": Flag.SHINY},
	"earth": {"colours": ["light", "band"]}, "grass": {"colours": ["top", "mid"], "flags": Flag.GRASS},
	"blade": {"colours": ["top", "mid"], "flags": Flag.THIN | Flag.GRASS}, "leaf": {"colours": ["light", "mid"], "flags": Flag.THIN},
	"hill": {"colours": ["light", "dark"]}, "dome": {"colours": ["colour"]}, "wall": {"colours": ["colour", "colour_b"]},
}

const AT_ONCE := 150000          # triangles in one picture: more of them the graphics card does not build beside its picture

class Part:
	var node: GeometryInstance3D
	var mesh: Mesh
	var kind := Kind.STILL
	var first := PackedInt32Array([-1, -1])   # first triangle. Two places for moving things: this picture and the last one
	var count := 0
	var room := 0
	var blas: Array[RID] = [RID(), RID()]
	var built := [false, false]  # the graphics card has them
	var there := false           # its instance stands on a built one
	var row := PackedByteArray()
	var number := 0              # row in the table
	var stale := true
	var made := 0                # HdThings: how often it had built this kind when it was read
	var seen := false            # was posed for the last picture
	var last := Transform3D.IDENTITY
	var jobs := []               # per surface: uniform set, push constant, sources
	var instances: Array[RDAccelerationStructureInstance] = []
	var places := []             # SPIN: where the copies are
	var mask := Mask.SOLID
	var fixed := true            # its node never moves

var rd: RenderingDevice
var corners := RID()             # the big buffers
var colours := RID()
var table := RID()
var tlas := RID()
var version := 0                 # changes when one of the RIDs above does
var good := false                # tlas holds the scene of now. Else nobody may trace: it can point at things that are gone
var parts := {}                  # node -> Part
var used := 0                    # triangles in use, for tests
var turn := 0.0                  # angle of the coins

const AWAY := Transform3D(Basis(), Vector3(0, -90000, 0))     # of what has just been hidden, until look_for() comes again
var _movers := []                # see look_for()
var _free := []                  # [first, count], sorted
var _shader := RID()
var _pipeline := RID()
var _none := RID()
var _none_pipeline := RID()
var _none_table := RID()
var _none_range := 0
var _blank_pose := RID()
var _nearest := RID()
var _instances: Array[RDAccelerationStructureInstance] = []
var _odd := 0
var _numbers := []               # free rows
var _known := {}                 # Shader -> name for LOOKS, "" = leave out
var _pieces: Part
var _piece_buffers: Array[RID] = []
var _pieces_new := false
var _steps := 0.0                # steps since the last picture
var _last_t := 0.0
var _middle := 0.0
var _list_changed := true


func _init(device: RenderingDevice) -> void:
	rd = device
	_shader = rd.shader_create_from_spirv(load(DIR + "rtx_gather.glsl").get_spirv())
	_pipeline = rd.compute_pipeline_create(_shader)
	# Godot 4.8 wants a hit table for every instance, also when nothing but ray queries looks at the scene: an empty one.
	_none = rd.shader_create_from_spirv(load(DIR + "rtx_none.glsl").get_spirv())
	var one := RDPipelineShader.new()
	one.shader = _none
	var group := RDHitGroup.new()
	group.closest_hit_shader = one
	_none_pipeline = rd.raytracing_pipeline_create([one], [], [group], 1)
	_none_table = rd.hit_sbt_create(_none_pipeline, 1)
	_none_range = rd.hit_sbt_range_alloc(_none_table, 1)
	rd.hit_sbt_range_update(_none_table, _none_range, 0, PackedInt32Array([0]))
	var f := RDTextureFormat.new()
	f.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	f.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	f.width = 4
	f.height = 4
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	_blank_pose = rd.texture_create(f, RDTextureView.new())
	_nearest = rd.sampler_create(RDSamplerState.new())
	table = rd.storage_buffer_create(MOST_THINGS * ROW)
	tlas = rd.tlas_create(MOST_THINGS, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	for i in MOST_THINGS: _numbers.append(MOST_THINGS - 1 - i)


func free_all() -> void:
	for node in parts.keys(): _drop(node)
	if _pieces: _release(_pieces)
	for r in _piece_buffers + [tlas, table, corners, colours, _pipeline, _shader, _none_pipeline, _none, _blank_pose, _nearest]:
		if r.is_valid(): rd.free_rid(r)
	_piece_buffers.clear()
	_pieces = null
	_instances.clear()
	tlas = RID()
	good = false


# ---------------------------------------------------------------- what belongs to the scene
## scenery and figures: nodes to search. eye: where the camera is.
## movers: scenery that moves by itself: platforms, slabs, blocks that live, doors.
func look_for(scenery: Node, figures: Node, eye: Vector3, movers: Array = []) -> void:
	var wanted := {}
	_movers = movers
	for m: Node3D in movers:
		if m.is_visible_in_tree(): _find(m, wanted, false, true)
	if scenery: _find(scenery, wanted, false)
	if figures: _find(figures, wanted, true)
	for node in parts.keys():
		if not is_instance_valid(node) or not wanted.has(node): _drop(node)
	for node: GeometryInstance3D in wanted:
		if not wanted[node]:                 # scenery far to the side stays out. Far behind, the picture shows more
			var box := node.global_transform * node.get_aabb()
			var reach := REACH * maxf(1.0, (eye.z - box.position.z) / maxf(eye.z, 1.0))
			if box.end.x < eye.x - reach or box.position.x > eye.x + reach:
				if box.end.x < eye.x - reach * 1.3 or box.position.x > eye.x + reach * 1.3: _drop(node)
				continue
		var part: Part = parts.get(node)
		if part == null:
			part = Part.new()
			part.node = node
			parts[node] = part
		var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh
		if part.mesh != mesh: part.stale = true
		if part.kind == Kind.SPIN: _spread(part, eye.x)


## Tiles changed: instance groups are looked at again.
## Only the kinds of blocks that lost or got one are read again. All of them together, at the first brick that broke, stopped the picture.
## HdThings builds them a moment later, so this is looked at for a few pictures.
func tiles_changed() -> void: _compare = 6

var _compare := 0
func _look_for_changed() -> void:
	_compare -= 1
	for node in parts:
		if not is_instance_valid(node) or not node is MultiMeshInstance3D or not node.get_parent() is HdThings: continue
		if parts[node].made != node.get_meta("made", 0): parts[node].stale = true


func new_step() -> void:
	_pieces_new = true
	_steps += 1.0


func _find(n: Node, into: Dictionary, figure: bool, only_seen := false) -> void:
	if only_seen and n is Node3D and not n.visible or n.has_meta("no_rays"): return
	if n is MeshInstance3D or n is MultiMeshInstance3D:
		var m: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n.multimesh else null)
		if m is ArrayMesh and not n is HdPieces and m.get_surface_count() and (figure or _look(_material(n, m, 0)) != ""):
			if not figure or n.is_visible_in_tree(): into[n] = figure
	for c in n.get_children(): _find(c, into, figure, only_seen)


func _material(n: GeometryInstance3D, m: Mesh, surface: int) -> Material:
	if n.material_override: return n.material_override
	if n is MeshInstance3D and n.get_surface_override_material(surface): return n.get_surface_override_material(surface)
	return m.surface_get_material(surface)


## Name for LOOKS, "" for what is not solid: light, air, glass and everything else that is drawn see-through.
func _look(m: Material) -> String:
	if not m is ShaderMaterial or m.shader == null: return ""
	var s: Shader = m.shader
	if _known.has(s): return _known[s]
	var name: String = s.resource_path.get_file().get_basename()
	var code := s.code
	if "unshaded" in code or "blend_add" in code or "ALPHA =" in code: name = ""
	elif name == "":                       # a styled copy keeps the text of the original
		name = "other"
		for k in LOOKS:
			var first: String = load(HdTheme.SHADERS + k + ".gdshader").code.get_slice("\n", 1)
			if first.begins_with("//") and first in code: name = k
	_known[s] = name
	return name


# ---------------------------------------------------------------- room in the big buffers
func _is_figure(node: Node) -> bool:
	var m := _material(node, node.mesh, 0) if node is MeshInstance3D else null
	return m is ShaderMaterial and "hd_skin" in m.shader.code


func _make_room() -> void:
	var need := 0
	for node in parts: need += _count(node) * (2 if _is_figure(node) else 1)
	var room := clampi(int(need * 1.6) + 400000, 800000, MOST_TRIANGLES)
	corners = rd.vertex_buffer_create(room * 36, PackedByteArray(), BUFFER_BITS)
	colours = rd.storage_buffer_create(room * 4)
	_free = [[0, room]]
	version += 1


func _take(count: int) -> int:
	for f in _free:
		if f[1] >= count:
			var first: int = f[0]
			f[0] += count
			f[1] -= count
			if f[1] == 0: _free.erase(f)
			used += count
			return first
	return -1


func _give(first: int, count: int) -> void:
	if first < 0 or count == 0: return
	used -= count
	_free.append([first, count])
	_free.sort_custom(func(a, b): return a[0] < b[0])
	var i := 0
	while i < _free.size() - 1:
		if _free[i][0] + _free[i][1] == _free[i + 1][0]:
			_free[i][1] += _free[i + 1][1]
			_free.remove_at(i + 1)
		else: i += 1


func _release(p: Part) -> void:
	for i in 2:
		if p.blas[i].is_valid(): rd.free_rid(p.blas[i])
		p.blas[i] = RID()
		p.built[i] = false
		_give(p.first[i], p.room)
		p.first[i] = -1
	for j in p.jobs: _end_job(j)
	p.jobs.clear()
	p.room = 0
	p.count = 0
	if p.row.size(): _numbers.append(p.number)
	p.row = PackedByteArray()
	p.instances.clear()
	p.there = false
	_list_changed = true


func _end_job(job: Dictionary) -> void:
	if job.set.is_valid() and rd.uniform_set_is_valid(job.set): rd.free_rid(job.set)
	for r in job.own: rd.free_rid(r)


func _drop(node: Variant) -> void:
	if not parts.has(node): return
	_release(parts[node])
	parts.erase(node)


# ---------------------------------------------------------------- building
func work(usec: int) -> bool:
	var end := Time.get_ticks_usec() + usec
	if corners == RID():
		if parts.is_empty(): return false
		_make_room()
	if _compare > 0: _look_for_changed()
	var todo := []
	for node in parts:
		if parts[node].stale and is_instance_valid(node): todo.append([_count(node), parts[node]])
	var built := 0
	todo.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])      # high towers have more stones than there is room: rather one kind of stone is missing than the wall behind everything
	for q: Array in todo:
		if Time.get_ticks_usec() > end or built > 0 and built + q[0] > AT_ONCE: return false
		built += q[0]
		_build(q[1])
	return true


func _count(n: GeometryInstance3D) -> int:
	var m: ArrayMesh = n.mesh if n is MeshInstance3D else n.multimesh.mesh
	var c := 0
	for i in m.get_surface_count(): c += _triangles(m, i)
	return c * (n.multimesh.instance_count if n is MultiMeshInstance3D and not _spins(n) else 1)


func _triangles(m: ArrayMesh, i: int) -> int:
	var k := m.surface_get_array_index_len(i)
	return (k if k else m.surface_get_array_len(i)) / 3


func _spins(n: GeometryInstance3D) -> bool:
	if not n is MultiMeshInstance3D: return false
	var m := _material(n, n.multimesh.mesh, 0)
	return _look(m) == "coin" and _number(m, "turn", 1.0) > 0.5


func _build(p: Part) -> void:
	p.stale = false
	p.made = p.node.get_meta("made", 0)
	var n := p.node
	var mesh: ArrayMesh = n.mesh if n is MeshInstance3D else n.multimesh.mesh
	p.mesh = mesh
	_release(p)
	var count := _count(n)
	if count == 0 or _numbers.is_empty(): return
	var figure := _is_figure(n)
	p.kind = Kind.SKIN if figure else Kind.SPIN if _spins(n) else Kind.STILL
	p.first[0] = _take(count)
	if figure: p.first[1] = _take(count)
	if p.first[0] < 0 or figure and p.first[1] < 0:       # no room: this thing throws no shadow
		for i in 2:
			_give(p.first[i], count)
			p.first[i] = -1
		return
	p.count = count
	p.room = count
	p.fixed = not figure and not _in_background(n)
	var m0 := _material(n, mesh, 0)
	var info: Dictionary = LOOKS.get(_look(m0), {})
	p.jobs = _jobs(p, mesh)
	p.number = _numbers.pop_back()
	p.row = _row(p, m0, info)
	p.mask = Mask.FIGURE if figure else Mask.GRASS if _look(m0) == "blade" else Mask.SOLID
	rd.buffer_update(table, p.number * ROW, ROW, p.row)
	for i in 2 if figure else 1: p.blas[i] = _new_blas(p.first[i], count, figure)
	p.seen = false
	if p.kind != Kind.SKIN:
		var list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list, _pipeline)
		var at := p.first[0]
		for j in p.jobs: at += _run(list, j, at)
		rd.compute_list_end()
		p.built[0] = rd.blas_build(p.blas[0]) == OK
		p.there = p.built[0]
		for j in p.jobs: _end_job(j)             # still things need their sources only once
		p.jobs.clear()
	if p.kind == Kind.SPIN:
		p.places.clear()
		for i in n.multimesh.instance_count: p.places.append(n.multimesh.get_instance_transform(i))
		_spread(p, _middle)
	else: p.instances = [_instance(p)]
	_list_changed = true


func _new_blas(first: int, count: int, often: bool) -> RID:
	var g := RDAccelerationStructureGeometry.new()
	g.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
	g.vertex_buffer = corners
	g.vertex_offset = first * 36
	g.vertex_stride = 12
	g.vertex_count = count * 3
	g.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	return rd.blas_create([g], RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT if often else RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)


func _in_background(n: Node) -> bool:
	while n:
		if n is HdBackground or n in _movers: return true
		n = n.get_parent()
	return false


func _instance(p: Part) -> RDAccelerationStructureInstance:
	var one := RDAccelerationStructureInstance.new()
	one.blas = p.blas[0]
	one.id = p.number
	one.mask = p.mask
	one.hit_sbt_range = _none_range
	one.flags = RenderingDevice.ACCELERATION_STRUCTURE_INSTANCE_TRIANGLE_FACING_CULL_DISABLE_BIT
	one.transform = p.node.global_transform
	return one


## Coins near the picture get an instance each.
func _spread(p: Part, x: float) -> void:
	_middle = x
	var near := []
	for t: Transform3D in p.places:
		if absf(t.origin.x - _middle) < REACH: near.append(t)
	if p.instances.size() != near.size():
		p.instances.clear()
		for t in near: p.instances.append(_instance(p))
		_list_changed = true
	for i in near.size(): p.instances[i].set_meta(&"at", near[i])


# One compute job per surface: where its numbers are, and how they become places.
func _jobs(p: Part, mesh: ArrayMesh) -> Array:
	var out := []
	var n := p.node
	var group := n is MultiMeshInstance3D and p.kind != Kind.SPIN
	var many: int = n.multimesh.instance_count if group else 1
	var own_places := RID()
	var place_buffer := RID()
	var stride := 12
	if group:
		var mm: MultiMesh = n.multimesh
		stride = 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
		if n.get_parent() is HdThings:            # filled one by one: the engine keeps these numbers in memory
			var b := mm.buffer.to_byte_array()
			own_places = rd.storage_buffer_create(b.size(), b)
		else: place_buffer = RenderingServer.multimesh_get_buffer_rd_rid(mm.get_rid())
	else: own_places = rd.storage_buffer_create(48, PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]).to_byte_array())
	if own_places.is_valid(): place_buffer = own_places
	var rid := mesh.get_rid()
	for i in mesh.get_surface_count():
		var format := mesh.surface_get_format(i)
		var vertices := mesh.surface_get_array_len(i)
		var indices := mesh.surface_get_array_index_len(i)
		var m := _material(n, mesh, i)
		var info: Dictionary = LOOKS.get(_look(m), {})
		var offset := func(what: int, bit: int) -> int:
			return RenderingServer.mesh_surface_get_format_offset(format, vertices, what) / 4 if format & bit else -1
		var attributes := RenderingServer.mesh_surface_get_attribute_buffer_rd_rid(rid, i)
		var attribute_stride := RenderingServer.mesh_surface_get_format_attribute_stride(format, vertices)
		var own: Array[RID] = []
		var a := _copy(RenderingServer.mesh_surface_get_vertex_buffer_rd_rid(rid, i), vertices * 12, own)
		var short := RenderingServer.mesh_surface_get_format_index_stride(format, vertices) == 2
		var b := _copy(RenderingServer.mesh_surface_get_index_buffer_rd_rid(rid, i) if indices else RID(), indices * (2 if short else 4), own)
		var c := _copy(attributes, vertices * attribute_stride, own)
		if i == 0 and own_places.is_valid(): own.append(own_places)
		var pose = m.get_shader_parameter("hd_pose") if p.kind == Kind.SKIN and m is ShaderMaterial else null
		var hidden = m.get_shader_parameter("hd_hidden") if pose else null
		var push := PackedByteArray()
		push.resize(112)
		var colour := _colour(m, info)
		var triangles := _triangles(mesh, i)
		for k in [[0, triangles], [4, many], [8, stride], [16, p.kind if _look(m) != "" else 9], [20, attribute_stride / 4],
				[24, offset.call(Mesh.ARRAY_COLOR, Mesh.ARRAY_FORMAT_COLOR)], [28, offset.call(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_FORMAT_CUSTOM0)],
				[32, 0 if indices == 0 else 1 if short else 2], [36, int(hidden) if hidden != null else -1],
				[40, 1 if info.get("vertex", false) else 0]]: push.encode_s32(k[0], k[1])
		for k in 3: push.encode_float(48 + k * 4, colour[k])
		out.append({"sources": [a, b, c, place_buffer], "pose": pose, "own": own, "set": RID(), "push": push, "count": triangles * many})
	return out


func _copy(from: RID, size: int, own: Array[RID]) -> RID:
	var to := rd.storage_buffer_create(maxi((size + 3) & ~3, 16))
	if from.is_valid() and size: rd.buffer_copy(from, to, 0, 0, size)
	own.append(to)
	return to


func _set_of(job: Dictionary) -> RID:
	if job.set.is_valid() and rd.uniform_set_is_valid(job.set): return job.set
	var u: Array[RDUniform] = []
	for b in job.sources + [corners, colours]:
		var x := RDUniform.new()
		x.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		x.binding = u.size()
		x.add_id(b)
		u.append(x)
	var y := RDUniform.new()
	y.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	y.binding = u.size()
	y.add_id(_nearest)
	y.add_id(RenderingServer.texture_get_rd_texture(job.pose.get_rid()) if job.pose else _blank_pose)
	u.append(y)
	job.set = rd.uniform_set_create(u, _shader, 0)
	return job.set


func _run(list: int, job: Dictionary, first: int) -> int:
	var push: PackedByteArray = job.push
	push.encode_s32(12, first)
	rd.compute_list_bind_uniform_set(list, _set_of(job), 0)
	rd.compute_list_set_push_constant(list, push, push.size())
	var groups := ceili(job.count / 64.0)
	rd.compute_list_dispatch(list, ceili(groups / 64.0), mini(64, groups), 1)
	return job.count


# ---------------------------------------------------------------- materials
func _number(m: Material, k: String, otherwise: float) -> float:
	var v = m.get_shader_parameter(k) if m is ShaderMaterial else null
	return float(v) if v is float or v is int else otherwise


## Middle colour in linear light.
func _colour(m: Material, info: Dictionary) -> Color:
	if not m is ShaderMaterial: return Color(0.4, 0.4, 0.4)
	var get_one := func(k: String) -> Color:
		var v = m.get_shader_parameter(k)
		if v == null: v = RenderingServer.shader_get_parameter_default(m.shader.get_rid(), k)
		if v is Vector4 or v is Vector3: v = Color(v.x, v.y, v.z)
		return (v as Color).srgb_to_linear() if v is Color else Color(0.4, 0.4, 0.4)
	var sum := Color(0, 0, 0)
	var names: Array = info.get("colours", [])
	for k in names: sum += get_one.call(k) / names.size()
	if names.is_empty(): sum = get_one.call("tint") if info.get("vertex", false) else get_one.call("color")
	var haze := _number(m, "haze", 0.0)
	if haze > 0.0: sum = sum.lerp(get_one.call("haze_colour"), haze)
	return sum


func _row(p: Part, m: Material, info: Dictionary) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(ROW)
	var flags: int = info.get("flags", 0)
	if p.kind == Kind.SKIN or p.kind == Kind.PIECES: flags |= Flag.MOVES | Flag.FIGURE
	if p.kind == Kind.SKIN and m is ShaderMaterial and m.shader and "hd_rays" in m.shader.code: flags |= Flag.OWN_LIGHT
	if _number(m, "mirror", 0.0) > 0.0 or _number(m, "coat", 0.0) > 0.0 or _number(m, "metal", 0.0) > 0.0: flags |= Flag.SHINY
	var c := _colour(m, info)
	b.encode_u32(0, p.first[0])
	b.encode_u32(4, flags)
	b.encode_float(8, _number(m, "coat_rough", _number(m, "rough", 0.6)) if flags & Flag.SHINY else _number(m, "rough", 0.6))
	b.encode_float(12, maxf(_number(m, "mirror_tint", 0.0), _number(m, "metal", 0.0)))
	for k in 3: b.encode_float(16 + k * 4, c[k])
	b.encode_float(32, _number(m, "haze", 0.0))
	b.encode_u32(36, p.first[0])
	return b


# ---------------------------------------------------------------- once per picture
func place(feed: HdFeed, pieces: HdPieces, t: float) -> void:
	_odd = 1 - _odd
	if _pieces_new and feed and pieces and corners.is_valid(): _take_pieces(feed, pieces)
	var moving: Array[Part] = []
	for node in parts:
		if is_instance_valid(node) and parts[node].kind == Kind.SKIN and parts[node].count: moving.append(parts[node])
	var shown := moving.filter(func(p: Part) -> bool: return p.node.is_visible_in_tree())
	for p: Part in shown: _ask(p)                 # before the list: asking makes the engine send what has just changed, and in a list it may not
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, _pipeline)
	for p: Part in shown: _pose(list, p)
	if _pieces and _pieces.count: _pose_pieces(list, feed, t)
	rd.compute_list_end()
	_last_t = t
	_steps = 0.0
	for p in moving:
		var there := p.node.is_visible_in_tree()
		if there: p.built[_odd] = rd.blas_build(p.blas[_odd]) == OK
		_note(p, there, p.node.global_transform)
	if _pieces and _pieces.count:
		_pieces.built[_odd] = rd.blas_build(_pieces.blas[_odd]) == OK
		_note(_pieces, true, pieces.global_transform)
	if _list_changed:
		_list_changed = false
		_instances.clear()
		for node in parts: if parts[node].there: _instances.append_array(parts[node].instances)
		if _pieces and _pieces.there: _instances.append_array(_pieces.instances)
		if _instances.size() > MOST_THINGS: _instances.resize(MOST_THINGS)
	var turned := Basis(Vector3(cos(turn), 0, sin(turn)), Vector3.UP, Vector3(-sin(turn), 0, cos(turn)))
	for node in parts:
		var p: Part = parts[node]
		if not is_instance_valid(node) or p.instances.is_empty(): continue
		if p.kind == Kind.SPIN:
			for one in p.instances:
				var at: Transform3D = one.get_meta(&"at")
				one.transform = Transform3D(at.basis * turned, at.origin)
		elif p.kind == Kind.STILL and not p.fixed:
			p.instances[0].transform = node.global_transform if node.is_visible_in_tree() else AWAY
	good = not _instances.is_empty() and rd.tlas_build(tlas, _instances) == OK


func _ask(p: Part) -> void:
	var a = p.node.get_instance_shader_parameter("hd_a")
	var b = p.node.get_instance_shader_parameter("hd_b")
	var m = p.node.get_instance_shader_parameter("hd_m")
	var va: Vector4 = a if a is Vector4 else Vector4.ZERO
	var vb: Vector4 = b if b is Vector4 else Vector4.ZERO
	for j in p.jobs:
		var push: PackedByteArray = j.push
		for k in 4:
			push.encode_float(64 + k * 4, va[k])
			push.encode_float(80 + k * 4, vb[k])
		push.encode_float(96, m.x if m is Vector4 else 2.0)
		j.push = push


func _pose(list: int, p: Part) -> void:
	var at := p.first[_odd]
	for j in p.jobs: at += _run(list, j, at)


# The table tells the tracer where this thing is now and where it was in the last picture.
func _note(p: Part, there: bool, now: Transform3D) -> void:
	var known := p.seen and there
	var before := p.last if known else now
	p.row.encode_u32(0, p.first[_odd])
	p.row.encode_u32(36, p.first[1 - _odd] if known or p.kind == Kind.PIECES else p.first[_odd])
	for i in 3:
		for k in 3: p.row.encode_float(48 + i * 16 + k * 4, before.basis[k][i])
		p.row.encode_float(48 + i * 16 + 12, before.origin[i])
	rd.buffer_update(table, p.number * ROW, ROW, p.row)
	p.last = now
	p.seen = there
	if p.instances:
		if p.built[_odd]:                    # a hidden figure keeps the last one it had, or stays out when it was never seen
			p.instances[0].blas = p.blas[_odd]
			if not p.there: _list_changed = true
			p.there = true
		p.instances[0].transform = now
		p.instances[0].mask = p.mask if there else 0


# ---------------------------------------------------------------- the DS game's own models
func _take_pieces(feed: HdFeed, pieces: HdPieces) -> void:
	var l := feed.lists
	if not l.has("d3_batch"): return
	_pieces_new = false
	var b: PackedInt32Array = l.d3_batch
	var jobs := []
	var total := 0
	for i in b.size() / HdFeed.Batch.SIZE:
		var o := i * HdFeed.Batch.SIZE
		if b[o + HdFeed.Batch.KIND] > HdPieces.Kind.CUTOUT or not pieces.draws(feed, b, l.d3_batch_f, i) or HdWipe.is_wipe(b, o, l.d3_batch_f): continue
		jobs.append(o)
		total += b[o + HdFeed.Batch.INDICES] / 3
	if _pieces == null:
		_pieces = Part.new()
		_pieces.node = pieces
		_pieces.kind = Kind.PIECES
		_pieces.mask = Mask.FIGURE
	for j in _pieces.jobs: _end_job(j)
	_pieces.jobs.clear()
	for r in _piece_buffers: rd.free_rid(r)
	_piece_buffers.clear()
	_pieces.count = 0
	if total == 0:
		if _pieces.instances: _pieces.instances[0].mask = 0
		return
	if total > _pieces.room:
		_release(_pieces)
		var room := nearest_po2(maxi(total, 1024))
		_pieces.first[0] = _take(room)
		_pieces.first[1] = _take(room)
		if _pieces.first[0] < 0 or _pieces.first[1] < 0 or _numbers.is_empty():
			for i in 2:
				_give(_pieces.first[i], room)
				_pieces.first[i] = -1
			return
		_pieces.room = room
		_pieces.number = _numbers.pop_back()
		_pieces.row = _row(_pieces, null, {})
		for i in 2: _pieces.blas[i] = _new_blas(_pieces.first[i], room, true)
		_pieces.instances = [_instance(_pieces)]
	_pieces.count = total
	var places: PackedByteArray = l.d3_place
	var looks: PackedByteArray = l.d3_look
	if not feed.inside.is_empty():          # in a pipe or behind a block: moved back like in HdPieces
		places = places.duplicate()
		looks = looks.duplicate()
		for o: int in jobs:
			var back: Vector3 = feed.inside.get(b[o + HdFeed.Batch.OBJECT], Vector3.ZERO)
			if back == Vector3.ZERO: continue
			for v in b[o + HdFeed.Batch.VERTICES]:
				var p := b[o + HdFeed.Batch.PLACE] + v * 12 + 8
				var q := b[o + HdFeed.Batch.LOOK] + v * 24 + 20
				places.encode_float(p, places.decode_float(p) + back.z)
				looks.encode_float(q, looks.decode_float(q) + back.z)
	for bytes: PackedByteArray in [places, l.d3_index, looks, PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]).to_byte_array()]:
		var whole := bytes
		if whole.size() & 3 or whole.is_empty(): whole.resize(maxi((whole.size() + 3) & ~3, 16))
		_piece_buffers.append(rd.storage_buffer_create(whole.size(), whole))
	var shared := {"sources": _piece_buffers.duplicate(), "pose": null, "own": [], "set": RID()}
	_set_of(shared)
	for o in jobs:
		var push := PackedByteArray()
		push.resize(112)
		var n := b[o + HdFeed.Batch.INDICES] / 3
		for k in [[0, n], [4, 1], [8, 12], [16, Kind.PIECES], [20, 6], [24, 0], [28, 3], [32, 1], [36, -1], [40, 1],
				[100, b[o + HdFeed.Batch.PLACE] / 4], [104, b[o + HdFeed.Batch.INDEX] / 2], [108, b[o + HdFeed.Batch.LOOK] / 4]]: push.encode_s32(k[0], k[1])
		for k in 3: push.encode_float(48 + k * 4, 0.6)
		_pieces.jobs.append({"sources": [], "pose": null, "own": [], "set": shared.set, "push": push, "count": n})


func _pose_pieces(list: int, feed: HdFeed, t: float) -> void:
	var now := feed.piece_offset(false)
	var last := feed.piece_offset(true)
	for side in 2:                           # this picture, and the moment of the last one, which may lie before this step
		var first := _pieces.first[_odd if side == 0 else 1 - _odd]
		var at := first
		var moment := t if side == 0 else clampf(_last_t - _steps, -1.0, 1.0)
		for j in _pieces.jobs:
			var push: PackedByteArray = j.push
			for k in 3:
				push.encode_float(64 + k * 4, now[k])
				push.encode_float(80 + k * 4, last[k])
			push.encode_float(76, moment)
			at += _run(list, j, at)
		var left := first + _pieces.room - at
		if left > 0 and _pieces.jobs:         # what is left of the room holds nothing
			var blank: Dictionary = _pieces.jobs[0].duplicate()
			blank.push = _pieces.jobs[0].push.duplicate()
			blank.push.encode_s32(0, left)
			blank.push.encode_s32(16, 9)
			blank.count = left
			_run(list, blank, at)
