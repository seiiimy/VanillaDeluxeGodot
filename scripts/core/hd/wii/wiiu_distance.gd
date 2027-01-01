extends Node3D
## The scenery far behind a level out of the player's Wii U game: a whole 3D scene that is seen through a camera of its own, as
## there. Its picture stands behind the level.

const Packs := preload("packs.gd")
const Bfres := preload("bfres.gd")
const Model := preload("model.gd")
const Character := preload("character.gd")
const Stages := preload("wiiu_stages.gd")
const Paint := preload("wiiu_paint.gd")
const Pyramids := preload("wiiu_pyramids.gd")
const Fixed := preload("wiiu_shapes.gd")

const FOLDER := "distant_view/dv_%s.szs"         # beside the folder "actor"
const NEAR := 10.0
const FAR := 9000.0                               # where the picture stands behind the level

## The title screen of the Wii U game: where its camera stands.
const TITLE := {"eye": Vector3(-1984, -14, 1187), "lens": 19.0, "shift": 0.114}

static var _data := {}                            # path -> [model data, first clip or null, programs of its materials]
static var _models := {}                          # path -> Model
static var _motions := {}                         # path -> Motion
static var _lock := Mutex.new()

var name_now := ""
var place := {}                                   # {eye, lens, rate, shift}: see style_N_wiiu.gd
## The cave below the desert as the DS has it: first a band of orange rock with a ragged lower edge, then the dark wall with round stones in it.
## at: dots of the DS, y from the line on. It moves half as fast as the level, like the picture of the DS.
const BELOW := "
uniform float along = 0.0;
uniform float wide = 341.0;
const float LIP = 40.0;
float any_of(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 9371.7); }
vec3 below(vec3 c, vec2 at) {
	float edge = 28.0 + 4.0 * sin(at.x * 0.071) + 3.0 * sin(at.x * 0.19 + 1.3) + 2.0 * sin(at.x * 0.43 + 0.7);
	float down = smoothstep(-LIP, 28.0, at.y);
	vec3 rock = mix(vec3(0.80, 0.27, 0.035), vec3(0.17, 0.045, 0.006), down) * (0.93 + 0.07 * sin(at.y * 1.1 + 2.0 * sin(at.x * 0.045)));
	rock = mix(vec3(0.95, 0.55, 0.12), rock, smoothstep(-LIP, 5.0 - LIP, at.y));
	vec2 p = at / vec2(36.0, 31.0);
	float light = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 id = floor(p) + vec2(float(x), float(y));
		float r = 0.17 + 0.24 * any_of(id + 3.7);
		if (any_of(id + 9.1) < 0.42) continue;
		vec2 d = (p - id - 0.5 - 0.6 * (vec2(any_of(id), any_of(id + 5.3)) - 0.5)) / r;
		float l = length(d * vec2(1.0, 1.0 + 0.4 * any_of(id + 1.9)));
		light = max(light, (1.0 - smoothstep(0.86, 1.0, l)) * (0.42 + 0.58 * clamp(0.6 - 0.45 * (d.x + d.y), 0.0, 1.0)));
	}
	vec3 wall = mix(c * 0.62, vec3(0.115, 0.055, 0.014), 0.9 * light);
	wall *= mix(0.40, 1.0, smoothstep(edge, edge + 30.0, at.y));
	return mix(rock, wall, smoothstep(edge - 0.6, edge + 0.6, at.y));
}
"
## 1-1 of the DS is a bright morning: a strong blue sky over a clear green meadow, here both were pale and olive (report of 30 Dec). Only what is green or blue
## gets more of it, by how green or blue it is: clouds, rock and the castle stay as they are.
const MORNING := "
uniform float morning = 0.0;
vec3 brighten(vec3 c) {
	float most = max(max(c.r, c.g), max(c.b, 0.001));
	float green = clamp((c.g - max(c.r, c.b)) / most * 3.2, 0.0, 1.0) * morning;
	float blue = clamp((c.b - max(c.r, c.g * 0.8)) / most * 2.2, 0.0, 1.0) * morning;
	c = mix(c, c * vec3(0.62, 1.32, 0.80), green);
	return mix(c, c * vec3(0.48, 0.80, 1.06), blue);
}
"
var under := -1.0                                 # only below this line of the level (y down) and before another distance. -1 = everywhere
var _shift := 0.0                                 # how far the horizon lies below the middle, share of half the height
var _path := ""
var _port: SubViewport
var _camera: Camera3D
var _screen: MeshInstance3D
var _figure: Character


## Reads the file, may run on a worker thread. false: not there.
func open(root: String, n: String, from: Dictionary) -> bool:
	name_now = n
	place = from
	_path = root.path_join(FOLDER % n)
	_lock.lock()
	if not _data.has(_path): _data[_path] = _read(_path)
	var fine: bool = not _data[_path].is_empty()
	_lock.unlock()
	return fine


static func _read(path: String) -> Array:
	if not FileAccess.file_exists(path): return []
	var files := Packs.files(Packs.unpack(FileAccess.get_file_as_bytes(path)))
	for f: String in files:
		if not f.ends_with(".bfres"): continue
		var r = Bfres.open(Packs.unpack(files[f]))
		if r == null or r.model_names().is_empty(): continue
		var d = r.model(r.model_names()[0])
		if d == null: continue
		_clouds_go_down(d)
		var clips: Dictionary = r.clips()
		var moves = r.clip(clips.keys()[0], clips.values()[0]) if clips.size() else null
		return [d, moves, Stages.programs(files.get(f.get_basename() + ".sharc", PackedByteArray()), d.materials.map(func(m: Dictionary) -> String: return m.get("program", m.name))),
			Stages.haze(files.get(f.get_basename() + ".baglenv", PackedByteArray())), _offset(files.get(f.get_basename() + ".camera", PackedByteArray()))]
	return []


## The sea of clouds lies in rows, and the front ones can be looked through a little. The camera there never sees where the second row ends below; ours
## stands nearer and did: a straight line across the clouds (2-6 and the cloud of 1-1, reports of 29 Dec). So this row, and the sky behind it, go on
## below their end as their own mirror picture.
static func _clouds_go_down(d: RefCounted) -> void:
	if not d.materials.any(func(m: Dictionary) -> bool: return m.name == "kumoRoll_B"): return
	for s: Dictionary in d.surfaces:
		if not d.materials[s.material].name in ["kumoRoll_B", "mt_sora_gr"]: continue
		var pos: PackedVector3Array = s.pos; var n := pos.size(); var low := INF
		for v in pos: low = minf(low, v.y)
		for i in n: pos.append(Vector3(pos[i].x, 2.0 * low - pos[i].y, pos[i].z))
		s.pos = pos
		for key in ["nrm", "col", "col2", "bones", "weights"]:
			var all = s[key]
			all.append_array(all.duplicate())
			s[key] = all
		for k in s.uv.size():
			var uv: PackedVector2Array = s.uv[k]
			uv.append_array(uv.duplicate())
			s.uv[k] = uv
		var idx: PackedInt32Array = s.idx
		for i in range(0, idx.size(), 3): idx.append_array(PackedInt32Array([idx[i] + n, idx[i + 2] + n, idx[i + 1] + n]))
		s.idx = idx


## Every view has a small file about its camera. The only thing in it that is ever used: how far the horizon is shifted.
static func _offset(d: PackedByteArray) -> float:
	var at := d.hex_encode().find("mProjOffset".to_ascii_buffer().hex_encode())
	return d.decode_float(at / 2 + 19) if at >= 0 and at / 2 + 23 <= d.size() else 0.0


## The picture through a lens whose middle is shifted: the horizon moves, upright things stay upright.
func _aim(size: Vector2, away := 0.0) -> void:
	var high := 2.0 * NEAR * tan(deg_to_rad(place.get("lens", 20.0)) * 0.5)
	# Even a centered camera can see past the tower on ultrawide screens. Crop only
	# the distant scene to the wall's width, keeping the level camera unchanged.
	if away > 0.0 and place.has("wall"):
		var wall: Array = place.wall
		high = minf(high, (wall[1] - wall[0]) * NEAR * size.y / ((away - wall[2]) * size.x))
	if _camera.projection == Camera3D.PROJECTION_FRUSTUM and is_equal_approx(_camera.size, high): return
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.set_frustum(high, Vector2(0.0, _shift * high * 0.5), NEAR, 60000.0)


func _ready() -> void:
	_shift = place.get("shift", 0.0) + _data[_path][4]
	if not _models.has(_path):
		var m := Model.new()
		m.data = _data[_path][0]
		m.bare = true
		m.build()
		Stages.dress(m, _data[_path][2], _data[_path][3])
		_models[_path] = m
		_motions[_path] = Motion.new(m, _data[_path][1])
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.handle_input_locally = false
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_port.positional_shadow_atlas_size = 0
	add_child(_port)
	_camera = Camera3D.new()
	_aim(Vector2(16, 9))
	_port.add_child(_camera)
	_camera.make_current()
	var w := WorldEnvironment.new()
	w.environment = Environment.new()
	w.environment.background_mode = Environment.BG_COLOR
	var haze: Dictionary = _data[_path][3]              # what is behind everything has the colour in which far things disappear
	w.environment.background_color = place.get("sky", Color(haze.colour.x, haze.colour.y, haze.colour.z) if haze.get("on", false) else Color("6fb7ff"))
	w.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	w.environment.ambient_light_color = Color.WHITE
	w.environment.ambient_light_energy = 1.0
	_port.add_child(w)
	_figure = Character.new()
	_figure.setup(_models[_path])
	_port.add_child(_figure)
	_figure.view.custom_aabb = AABB(Vector3.ONE * -60000.0, Vector3.ONE * 120000.0)      # clouds drift far
	if place.has("without"): Pyramids.leave_out(_figure.view, _data[_path][0], place.without)
	if place.has("pyramids"): Pyramids.dress(_port, _figure.view, _data[_path][0], place.pyramids == "large", place.get("sky_now", []))
	if place.has("meadow"):              # its camera stands higher than that of the Wii U game and would look between two pieces of the ground
		var ground := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(80000, 1000)
		quad.material = StandardMaterial3D.new()
		(quad.material as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(quad.material as StandardMaterial3D).albedo_color = place.meadow
		ground.mesh = quad
		ground.position = Vector3(0, -360, -2600)      # behind the far piece, so it only shows in the gap
		_port.add_child(ground)
	if place.has("castle") and Fixed.castle():
		var castle := MeshInstance3D.new()
		castle.mesh = Fixed.castle()
		castle.position = place.castle[0]
		castle.scale = Vector3.ONE * float(place.castle[1])
		castle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_port.add_child(castle)
	_screen = MeshInstance3D.new()
	_screen.mesh = QuadMesh.new()
	(_screen.mesh as QuadMesh).size = Vector2.ONE
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var s := ShaderMaterial.new()
	s.shader = Shader.new()
	s.shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled, fog_disabled;\nuniform sampler2D view : source_color, filter_linear, repeat_disable;\nuniform vec4 quiet = vec4(1.0, 1.0, 1.0, 0.0);\nuniform float from = -1.0;\n" + Paint.CODE + BELOW + MORNING + "void fragment() { if (from >= 0.0 && (UV.y - from) * 192.0 < -LIP) discard; vec3 c = brighten(repaint(texture(view, UV).rgb)); c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), quiet.a) * quiet.rgb; ALBEDO = from >= 0.0 ? below(c, vec2(along + (UV.x - 0.5) * wide, (UV.y - from) * 192.0)) : c; }"
	s.set_shader_parameter("view", _port.get_texture())
	s.set_shader_parameter("morning", place.get("morning", 0.0))
	s.set_shader_parameter("quiet", place.get("quiet", Color(1, 1, 1, 0)))
	Paint.give(s, place.get("paint", []), place.get("power", 1.0))
	_screen.material_override = s
	add_child(_screen)


## For the menus: only the picture, without a level in front of it.
func picture() -> Texture2D: return _port.get_texture() if _port else null


func glide(x: float, size: Vector2) -> void:
	if _camera == null: return
	_screen.visible = false
	_port.size = Vector2i(size.max(Vector2(64, 64)))
	_camera.position = place.get("eye", TITLE.eye) + Vector3(x, 0, 0)


## As at the beginning of a level that shows `high` dots of the DS.
func look_at_start(high: float) -> void:
	_camera.position = place.eye + Vector3(high * 8.0 / 9.0, 0.0, high * 0.5 / tan(deg_to_rad(place.lens) * 0.5))


## Where the camera stands over there, from its beginning: along one to one, or less where the level is larger than the scenery.
func _along(camera: Vector3, home: Vector2, zone: Rect2, away: float, wide: float) -> Vector2:
	var out: Vector2 = Vector2(camera.x - home.x, camera.y - home.y) * (place.get("rate", Vector2.ONE) as Vector2)
	if not zone.has_area(): return out
	var half := camera.z * tan(deg_to_rad(HdCamera.VIEW_ANGLE * 0.5))       # what the level shows, half as high
	if place.has("top"):
		var way := maxf(zone.size.y - 2.0 * half, 0.0)
		out.y = clampf((camera.y + zone.end.y - half) * minf(1.0, place.top / maxf(way, 1.0)), 0.0, place.top)
	if place.has("wall"):
		var wall: Array = place.wall
		var seen: float = (away - wall[2]) * tan(deg_to_rad(place.get("lens", 20.0)) * 0.5) * wide
		var room := maxf(wall[1] - wall[0] - 2.0 * seen, 0.0)
		var way := maxf(zone.size.x - 2.0 * half * wide, 0.0)
		var rate := minf(1.0, room / maxf(way, 1.0))
		out.x = (wall[0] + wall[1]) * 0.5 + clampf(camera.x - zone.get_center().x, -way * 0.5, way * 0.5) * rate - (place.get("eye", TITLE.eye) as Vector3).x
	return out


## The camera of the level, over there. zone: the part of the level it is in, y down
func look(camera: Vector3, home: Vector2, time: float, zone := Rect2()) -> void:
	if _camera == null: return
	var view := get_viewport()
	var size := Vector2i(view.get_visible_rect().size) if view else Vector2i(1280, 720)
	if view is SubViewport: size = (view as SubViewport).size
	size = size.max(Vector2i(64, 64))
	if _port.size != size: _port.size = size
	var eye: Vector3 = place.get("eye", TITLE.eye)
	var away := camera.z * tan(deg_to_rad(HdCamera.VIEW_ANGLE * 0.5)) / tan(deg_to_rad(place.get("lens", 20.0)) * 0.5)      # as near as its lens needs for the same height
	if place.has("wall"): _aim(Vector2(size), away)
	var on := _along(camera, home, zone, away, float(size.x) / size.y)
	_camera.position = eye + Vector3(on.x, on.y, away)
	var stands := FAR if under < 0.0 else FAR * 0.9
	var high := 2.0 * (camera.z + stands) * tan(deg_to_rad(HdCamera.VIEW_ANGLE * 0.5))
	if under >= 0.0:
		var from := 0.5 + (camera.y + under) / (2.0 * camera.z * tan(deg_to_rad(HdCamera.VIEW_ANGLE * 0.5)))      # the line in the picture, 0 = its upper edge
		visible = from < 1.0 + 40.0 / 192.0
		_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
		var own := _screen.material_override as ShaderMaterial
		own.set_shader_parameter("from", from)
		own.set_shader_parameter("along", camera.x * 0.5)
		own.set_shader_parameter("wide", 192.0 * size.x / size.y)
	_screen.position = Vector3(camera.x, camera.y, -stands)
	_screen.scale = Vector3(high * size.x / size.y, high, 1.0)
	_motions[_path].show(_figure.view, time * 60.0)


## Clouds and other things that drift. These movements last up to 30000 pictures for 125 parts, so they are not worked out in advance
## like those of the characters: only the places of now and of a moment later, and the graphics card draws what is between them.
class Motion extends RefCounted:
	const Clip := preload("clip.gd")
	const STEP := 12.0             # pictures from one place to the next
	const FROM := 3; const TO := 4; const ROWS := 8

	var model: Model
	var clip: Clip
	var _tracks := []              # [bone, its 9 curves]
	var _data := PackedFloat32Array()
	var _table := Texture2DArray.new()
	var _wide := 0
	var _step := -1000
	var _places: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]      # of the joints, before and at the row TO

	func _init(m: Model, moves: Clip) -> void:
		model = m
		clip = moves
		if clip == null: return
		for i in m.data.bone_name.size():
			var c = clip.bones.get(m.data.bone_name[i])
			if c != null: _tracks.append([i, c])
		if _tracks.is_empty(): return
		_wide = m._width * 4
		_data = m._table.slice(0, _wide * 3)
		_data.resize(_wide * ROWS)
		_table.create_from_images([_image()])
		for x in m.materials: x.set_shader_parameter("hd_pose", _table)

	func _image() -> Image: return Image.create_from_data(_wide / 4, ROWS, false, Image.FORMAT_RGBAF, _data.to_byte_array())

	func show(view: GeometryInstance3D, frame: float) -> void:
		if _tracks.is_empty(): return
		var at := floori(frame / STEP)
		if at != _step:
			if at == _step + 1:
				for k in _wide: _data[FROM * _wide + k] = _data[TO * _wide + k]
			else: _work_out(at * STEP, FROM)
			_work_out((at + 1) * STEP, TO)
			_step = at
			_table.update_layer(_image(), 0)
		view.set_instance_shader_parameter("hd_a", Vector4(FROM, TO, frame / STEP - at, 0.0))

	func _work_out(frame: float, row: int) -> void:
		var f := fposmod(frame, maxf(clip.frames, 1.0))
		var d := model.data
		var size: PackedVector3Array = d.bone_scale.duplicate()
		var turn: PackedVector3Array = d.bone_rot.duplicate()
		var place: PackedVector3Array = d.bone_pos.duplicate()
		var quat: Array = d.bone_quat.duplicate()
		for t in _tracks:
			var i: int = t[0]; var c: Array = t[1]
			for k in 3:
				if c[k] != null: size[i][k] = Clip.sample(c[k], f)
				if c[3 + k] != null: turn[i][k] = Clip.sample(c[3 + k], f); quat[i] = null
				if c[6 + k] != null: place[i][k] = Clip.sample(c[6 + k], f)
		var now: Array = d.pose_world(size, turn, place, quat)
		var o := row * _wide
		var joints := PackedVector3Array()
		for i in now.size():
			var b: Basis = now[i].basis * d.bind_inv[i].basis
			var p: Vector3 = now[i].origin
			joints.append(p)
			for k in 3:
				_data[o] = b.x[k]; _data[o + 1] = b.y[k]; _data[o + 2] = b.z[k]; _data[o + 3] = p[k]
				o += 4
		if row == TO and _places[0].size() == joints.size():      # a cloud that begins again at the other end jumps there, it does not fly back
			for i in joints.size():
				if joints[i].distance_to(_places[1][i]) > 60.0 + 6.0 * _places[1][i].distance_to(_places[0][i]):
					for k in 12: _data[FROM * _wide + i * 12 + k] = _data[TO * _wide + i * 12 + k]
		_places[0] = _places[1] if _places[1].size() == joints.size() else joints
		_places[1] = joints
