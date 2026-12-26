class_name StylePicture
extends Node
## Real pictures of the styles for the menus: the beginning of World 1-1 as each style shows it, and the eight worlds of the Wii U
## style. Nothing is painted for this and nothing is shipped: the DS picture is put together from the player's ROM, the other two are
## taken once from the scenery itself, small and off the screen, and kept in user://pictures.
##
##   StylePicture.level(node, UiStyles.WIIU, true)     a texture, null until it is there. true: Mario stands in it
##   StylePicture.world(node, 3)                       World 4 behind a level of the Wii U game
##
## One picture after the other, never while a game runs.

const FOLDER := "user://pictures"
const NAME := "v3"                          # new when the pictures would look different
const SIZE := Vector2i(1024, 576)
const DOTS := Vector2i(342, 192)            # of the DS picture
const AREA := "A01_1"
const FROM := 16                            # first dot of the level in the picture
const SIDE := 43                            # dots beside the picture of the DS, on each side
const BACK_AT := 288                        # line of the backgrounds at the top of the first screen, as on the DS
const MARIO := 84.0                         # his place in the picture, and the ground he stands on
const GROUND := 176.0
const Distance := preload("res://scripts/core/hd/wii/wiiu_distance.gd")
const TURN := 65.0                           # he looks to the right, as in the game
const SETTLE := 45                          # pictures until every shader and texture of the scenery is there

static var _here := {}                      # key -> texture
static var _wanted := []                    # keys, in the order they were asked for
static var _failed := {}
static var _maker: StylePicture

var _key := ""
var _job := -1
var _port: SubViewport
var _count := 0
var _got: Image
var _world: HdWorld
var _course: HdCourse
var _wants_mario := false
var _light: HdLight
var _camera: HdCamera
var _far: Node3D


static func level(from: CanvasItem, style: int, mario := false) -> Texture2D:
	if style in [UiStyles.ORIGINAL, UiStyles.WIDE, UiStyles.NEW_UI]: return _ask(from, "ds" + ("_m" if mario else ""))
	if style == UiStyles.WIIU and UiStyles.why_not(style) != "": return null
	return _ask(from, ("wiiu" if style == UiStyles.WIIU else "deluxe") + ("_m" if mario else ""))


static func world(from: CanvasItem, n: int) -> Texture2D:
	return _ask(from, "wiiu_w%d" % n) if UiStyles.why_not(UiStyles.WIIU) == "" else null


## No picture will come: the files are missing, or this PC cannot draw it.
static func gave_up(style: int) -> bool:
	if style == UiStyles.WIIU and UiStyles.why_not(style) != "": return true
	return _failed.has(("wiiu" if style == UiStyles.WIIU else "deluxe" if style == UiStyles.DELUXE else "ds") + "_m")


## The lower screen of the DS at the beginning of World 1-1, every sprite where the game has it.
static func lower() -> Texture2D:
	if not _here.has("low"):
		var img := lower_dots()
		if img: img.resize(1024, 768, Image.INTERPOLATE_NEAREST); img.generate_mipmaps()
		_here["low"] = ImageTexture.create_from_image(img) if img else null
	return _here["low"]


static func lower_dots() -> Image:
	if not RomStore.is_ready() or MenuWall.image(0) == null: return null
	var img: Image = MenuWall.image(0).duplicate()
	var all := Rect2i(0, 0, 256, 192)
	for map: String in ["/uiStudio/d_2d_UI_O_1P_game_in_d_nsc.bin", MenuDsParts.COURSES[0]]:
		var layer := MenuWall.compose(MenuDsParts.BACK[0], MenuDsParts.BACK[1], map, true)
		if layer: img.blend_rect(layer, all, Vector2i.ZERO)
	var list := [["world", 20, 12], ["place1", 37, 12], ["node1", 68, 12], ["head0", 175, 8], ["cross", 197, 12], ["low5", 225, 12], ["score", 22, 121], ["ring", 184, 120], ["none", 192, 148],
		["arrow", 12, 66], ["head0", 8, 42]]
	for i in 8: list.append(["low0", 74 + 8 * i, 117 - i])
	for q: Array in list:
		var part := MenuDsParts.image(q[0])
		if part: img.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(q[1], q[2]))
	for y in 192:                          # the lower screen is a little darker on the DS (BLDY 1)
		for x in 256:
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * 0.9375, c.g * 0.9375, c.b * 0.9375))
	return img


## After the ROM or the Wii U files changed.
static func refresh() -> void:
	_here.clear()
	_failed.clear()
	_wanted.clear()
	for f in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		if f.get_extension() == "png": DirAccess.remove_absolute(FOLDER.path_join(f))


static func _ask(from: CanvasItem, key: String) -> Texture2D:
	if _here.has(key): return _here[key]
	if _failed.has(key) or not RomStore.is_ready(): return null
	var path := FOLDER.path_join("%s_%s.png" % [NAME, key])
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			img.generate_mipmaps()
			_here[key] = ImageTexture.create_from_image(img)
			return _here[key]
	if not from is Node or not (from as Node).is_inside_tree(): return null
	if not key in _wanted: _wanted.append(key)
	if _maker == null or not is_instance_valid(_maker):
		_maker = StylePicture.new()
		(from as Node).get_tree().root.add_child.call_deferred(_maker)
	return null


static func _can_draw() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility"


# ---------------------------------------------------------------- one picture after the other

func _process(_delta: float) -> void:
	if _key == "":
		if _wanted.is_empty():
			queue_free()
			_maker = null
			return
		_key = _wanted[0]
		if not _begin(): _end(null)
		return
	if _job >= 0:
		if not UiWork.done(_job): return
		_job = -1
		if _key.begins_with("ds"):
			if _got == null: _end(null)
			elif _key.ends_with("_m") and _can_draw(): _ds_figure()
			else: _end(_got)
			return
		_stand()
		return
	if _port:
		_count += 1
		if _light: _light.show_finish(true)
		if _world and _camera: _world.look_at_view(_camera.position, 1.0)
		if _wants_mario and not _add_figure(): _count = mini(_count, 5)
		if _count >= (3 if _key.begins_with("ds") else SETTLE): _take()


func _begin() -> bool:
	if _key.begins_with("ds"):
		RomStore.level_table("unt", 0)
		_job = UiWork.add(func() -> void: _got = _ds_level())
		return true
	if not _can_draw(): return false
	if _key.begins_with("wiiu_w"): return _distance(_key.trim_prefix("wiiu_w").to_int())
	RomStore.level_table("unt", 0)      # reads its table now, so the thread only looks things up
	var style := "N_wiiu" if _key.begins_with("wiiu") else "clean"
	_job = UiWork.add(func() -> void:
		_course = MenuLook._piece()
		if _course:
			_world = StyleWorld.make(style)
			_world.open(_course, style))
	return true


func _end(img: Image) -> void:
	if img:
		DirAccess.make_dir_recursive_absolute(FOLDER)
		img.save_png(FOLDER.path_join("%s_%s.png" % [NAME, _key]))
		img.generate_mipmaps()
		_here[_key] = ImageTexture.create_from_image(img)
	else: _failed[_key] = true
	_wanted.erase(_key)
	_key = ""
	_got = null
	_count = 0
	if _port: _port.queue_free()
	_port = null; _world = null; _course = null; _wants_mario = false; _light = null; _camera = null; _far = null


func _exit_tree() -> void:
	if _job >= 0: UiWork.finish(_job)
	if _world and not _world.is_inside_tree(): _world.free()


func _take() -> void:
	var img: Image = (_far.picture() if _far else _port.get_texture()).get_image()
	if img == null:
		_end(null)
		return
	img.convert(Image.FORMAT_RGBA8)
	if _key.begins_with("ds"):
		var k := _got.get_height() / DOTS.y
		img.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
		_got.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(roundi((MARIO - 17.0) * k), roundi((GROUND - 31.0) * k)))
		img = _got
	else: img.convert(Image.FORMAT_RGB8)
	_end(img)


func _open(size: Vector2i, clear := false) -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.transparent_bg = clear
	_port.size = size
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_port)


# ---------------------------------------------------------------- the DS picture

## The first screen of World 1-1 out of its tiles and its two backgrounds, where the game has them. Three pixels for every dot.
func _ds_level() -> Image:
	var made: Dictionary = NsmbLevelBuilder.new(RomStore.get_file).build(NsmbLevelBuilder.LEVEL_1_1)
	if made.get("terrain") == null or made.views.is_empty(): return null
	var view: Rect2 = made.views[0]
	var from := Vector2i(int(view.position.x) + FROM, int(view.end.y) - DOTS.y)
	var img := Image.create_empty(DOTS.x, DOTS.y, false, Image.FORMAT_RGBA8)
	for b: Dictionary in made.backgrounds:
		var back: Image = b.image
		var x := posmod(roundi((from.x + SIDE) * b.kx + b.c) - SIDE, back.get_width())
		var at := 0
		while at < DOTS.x:
			var w := mini(back.get_width() - x, DOTS.x - at)
			img.blend_rect(back, Rect2i(x, BACK_AT, w, DOTS.y), Vector2i(at, 0))
			at += w
			x = 0
	img.blend_rect(made.terrain, Rect2i(from, DOTS), Vector2i.ZERO)
	for kind in [["qblocks", "qblock"], ["bricks", "brick"]]:
		for b: Dictionary in made[kind[0]]: img.blend_rect(made.textures[kind[1]], Rect2i(0, 0, 16, 16), b.cell * 16 - from)
	for c: Vector2i in made.coins: img.blend_rect(made.textures.coin, Rect2i(0, 0, 16, 16), c * 16 - from)
	img.resize(DOTS.x * 3, DOTS.y * 3, Image.INTERPOLATE_NEAREST)
	return img


## Mario out of his DS model, in the dots of the DS.
func _ds_figure() -> void:
	var skel := _ds_mario()
	if skel == null:
		_end(_got)
		return
	_open(Vector2i(34, 34), true)
	_port.msaa_3d = Viewport.MSAA_DISABLED
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 34.0
	camera.position = Vector3(0, 14, 100)
	_port.add_child(camera)
	camera.make_current()
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color.WHITE
	air.environment.ambient_light_energy = 0.55
	_port.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 0.9
	_port.add_child(sun)
	skel.rotation_degrees.y = TURN
	_port.add_child(skel)


## Standing as he waits in the game. null: the ROM does not have him.
static func _ds_mario() -> Node3D:
	var body := RomStore.get_model("/player/mario_model_LZ.bin", 1)
	var head := RomStore.get_model("/player/mario_head_cap_LZ.bin", 1, {"@texmtx": 1})
	var anim := RomStore.get_anim("/player/pl_mario_LZ.bin")
	if body == null or head == null or anim == null: return null
	var skel := body.build()
	var neck := BoneAttachment3D.new()
	skel.add_child(neck)
	neck.bone_name = "face_1"
	neck.add_child(head.build())
	var poses: Array = anim.sample("wait", 0, body.bones.map(func(b): return b.rest))
	for i in poses.size(): skel.set_bone_pose(i, poses[i])
	return skel


# ---------------------------------------------------------------- the scenery of the other two

func _stand() -> void:
	if _world == null:
		_end(null)
		return
	_open(SIZE)
	_camera = HdCamera.new()
	_light = HdLight.new()
	_port.add_child(_camera)
	_port.add_child(_light)
	_light.set_quality(_port, mini(2, CoreOptions.deluxe_quality()))
	_camera.make_current()
	_port.add_child(_world)
	for n: VisualInstance3D in _world.find_children("*", "VisualInstance3D", true, false): n.layers = HdLight.SCENERY
	_light.set_theme(_world.look)
	var zone: Rect2i = _course.views[0]
	var high := float(DOTS.y)
	var at := Vector2(zone.position.x + FROM + high * SIZE.x / SIZE.y / 2.0, zone.end.y - high / 2.0)
	_camera.position = Vector3(at.x, -at.y, HdCamera.distance_for(high))
	_camera.near = _camera.position.z - HdCamera.NEAR_ROOM
	if _world.background and _world.background._sky: _world.background._sky.position.z = -_camera.position.z * 20.0
	_wants_mario = _key.ends_with("_m")


## The figure the player's files have for him: the Wii U one, else that of the DS. false: still being read.
func _add_figure() -> bool:
	var who: Node3D = MenuFigure.make(0)
	if who == null and not MenuFigure.failed(0): return false
	_wants_mario = false
	if who == null:
		who = _ds_mario()
		if who == null: return true
	_port.add_child(who)
	var zone: Rect2i = _course.views[0]
	who.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(TURN)), Vector3(zone.position.x + FROM + MARIO, -(zone.end.y - DOTS.y + GROUND), 0.0))
	return true


## A world of the Wii U game, as it lies behind a level.
func _distance(n: int) -> bool:
	var style = load("res://scripts/core/hd/world/style_N_wiiu.gd")
	var name: String = style.DISTANCE[["nohara", "sabaku", "kaigan", "jungle", "setsugen", "kazangake", "kumo", "koopa_heigen"][clampi(n, 0, 7)]]
	var place: Dictionary = (style.VIEWS[""] as Dictionary).merged(style.VIEWS.get(name, {}), true)
	var far := Distance.new()
	if not far.open(WiiUFiles.root().path_join("content/Common"), name, place) and not far.open(WiiUFiles.root().path_join("content/Common"), "Nohara", place):
		far.free()
		return false
	_open(SIZE)
	_port.add_child(far)
	far.glide(0.0, SIZE)
	far.look_at_start(DOTS.y)
	_far = far
	return true
