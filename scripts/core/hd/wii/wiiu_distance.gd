extends Node3D
## The scenery far behind a level out of the player's Wii U game: a whole 3D scene that is seen through a camera of its own, as
## there. Its picture stands behind the level.

const Packs := preload("packs.gd")
const Bfres := preload("bfres.gd")
const Model := preload("model.gd")
const Character := preload("character.gd")
const Stages := preload("wiiu_stages.gd")

const FOLDER := "distant_view/dv_%s.szs"         # beside the folder "actor"
const FAR := 9000.0                               # where the picture stands behind the level

static var _data := {}                            # path -> [model data, clips, text of its shaders]
static var _models := {}                          # path -> Model
static var _lock := Mutex.new()

var name_now := ""
var place := {}                                   # {eye, up, lens, rate}: see style_N_wiiu.gd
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
		if d: return [d, r, files.get(f.get_basename() + ".sharc", PackedByteArray())]
	return []


func _ready() -> void:
	if not _models.has(_path):
		var m := Model.new()
		m.data = _data[_path][0]
		m.add_clips(_data[_path][1])
		m.build()
		Stages.dress(m, _data[_path][2])
		_models[_path] = m
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.handle_input_locally = false
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_port.positional_shadow_atlas_size = 0
	add_child(_port)
	_camera = Camera3D.new()
	_camera.fov = place.get("lens", 30.0)
	_camera.near = 10.0
	_camera.far = 60000.0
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
	for n: String in _models[_path].clip_names():
		_figure.set_meta("clip", n)
		break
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
	_camera.position = place.get("eye", Vector3(0, 200, 700)) + Vector3(fposmod(x, 20000.0), 0, 0)


## The camera of the level moves far less over there.
func look(camera: Vector3, home: Vector2, time: float) -> void:
	if _camera == null: return
	var view := get_viewport()
	var size := Vector2i(view.get_visible_rect().size) if view else Vector2i(1280, 720)
	if view is SubViewport: size = (view as SubViewport).size
	size = size.max(Vector2i(64, 64))
	if _port.size != size: _port.size = size
	var rate: Vector2 = place.get("rate", Vector2(0.3, 0.3))
	var eye: Vector3 = place.get("eye", Vector3(0, 200, 700))
	_camera.position = eye + Vector3((camera.x - home.x) * rate.x, (camera.y - home.y) * rate.y, 0.0)
	_camera.rotation_degrees.x = place.get("up", 0.0)
	var high := 2.0 * (camera.z + FAR) * tan(deg_to_rad(HdCamera.VIEW_ANGLE * 0.5))
	_screen.position = Vector3(camera.x, camera.y, -FAR)
	_screen.scale = Vector3(high * size.x / size.y, high, 1.0)
	if _figure.has_meta("clip"): _figure.values(_figure.get_meta("clip"), time * 60.0)
