extends Node3D
## The scenery far behind a level out of the player's Wii U game: a whole 3D scene that is seen through a camera of its own, as
## there. Its picture stands behind the level.

const Packs := preload("packs.gd")
const Bfres := preload("bfres.gd")
const Model := preload("model.gd")
const Character := preload("character.gd")
const Stages := preload("wiiu_stages.gd")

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
		var clips: Dictionary = r.clips()
		var moves = r.clip(clips.keys()[0], clips.values()[0]) if clips.size() else null
		return [d, moves, Stages.programs(files.get(f.get_basename() + ".sharc", PackedByteArray()), d.materials.map(func(m: Dictionary) -> String: return m.get("program", m.name))),
			Stages.haze(files.get(f.get_basename() + ".baglenv", PackedByteArray())), _offset(files.get(f.get_basename() + ".camera", PackedByteArray()))]
	return []


## Every view has a small file about its camera. The only thing in it that is ever used: how far the horizon is shifted.
static func _offset(d: PackedByteArray) -> float:
	var at := d.hex_encode().find("mProjOffset".to_ascii_buffer().hex_encode())
	return d.decode_float(at / 2 + 19) if at >= 0 and at / 2 + 23 <= d.size() else 0.0


## The picture through a lens whose middle is shifted: the horizon moves, upright things stay upright.
func _aim(size: Vector2) -> void:
	var high := 2.0 * NEAR * tan(deg_to_rad(place.get("lens", 20.0)) * 0.5)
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
	w.environment.background_color = place.get("sky", Color("6fb7ff"))
	w.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	w.environment.ambient_light_color = Color.WHITE
	w.environment.ambient_light_energy = 1.0
	_port.add_child(w)
	_figure = Character.new()
	_figure.setup(_models[_path])
	_port.add_child(_figure)
	_figure.view.custom_aabb = AABB(Vector3.ONE * -60000.0, Vector3.ONE * 120000.0)      # clouds drift far
	_screen = MeshInstance3D.new()
	_screen.mesh = QuadMesh.new()
	(_screen.mesh as QuadMesh).size = Vector2.ONE
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var s := ShaderMaterial.new()
	s.shader = Shader.new()
	s.shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled, fog_disabled;\nuniform sampler2D view : source_color, filter_linear, repeat_disable;\nvoid fragment() { ALBEDO = texture(view, UV).rgb; }"
	s.set_shader_parameter("view", _port.get_texture())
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


## The camera of the level, over there.
func look(camera: Vector3, home: Vector2, time: float) -> void:
	if _camera == null: return
	var view := get_viewport()
	var size := Vector2i(view.get_visible_rect().size) if view else Vector2i(1280, 720)
	if view is SubViewport: size = (view as SubViewport).size
	size = size.max(Vector2i(64, 64))
	if _port.size != size: _port.size = size
	var rate: Vector2 = place.get("rate", Vector2.ONE)
	var eye: Vector3 = place.get("eye", TITLE.eye)
	var away := camera.z * tan(deg_to_rad(HdCamera.VIEW_ANGLE * 0.5)) / tan(deg_to_rad(place.get("lens", 20.0)) * 0.5)      # as near as its lens needs for the same height
	_camera.position = eye + Vector3((camera.x - home.x) * rate.x, (camera.y - home.y) * rate.y, away)
	var high := 2.0 * (camera.z + FAR) * tan(deg_to_rad(HdCamera.VIEW_ANGLE * 0.5))
	_screen.position = Vector3(camera.x, camera.y, -FAR)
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
