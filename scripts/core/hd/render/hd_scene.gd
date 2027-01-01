class_name HdScene
extends Node3D
## The Deluxe picture: a real 3D scene driven by the running game. It only reads what the game does.
##
##   open(rom)                 once, with the player's ROM: the scenery reads the level files from it
##   can_show()                false while there is nothing to show (no level, scenery still being built)
##   step(core)                after every game step
##   show_moment(t, window)    every drawn frame. t = 0 the step before, 1 = the newest one
##
## EXPECTED FROM THE NEIGHBOURS
##   scripts/core/hd/world/hd_world.gd  (class HdWorld): open(course, style), set_tile(cell, id), look_at_view(camera, time),
##       and `look` (HdTheme) with the light values. In use.
##   scripts/core/hd/wii/actors.gd  (Node3D, not there yet). When the file exists it is used like this:
##       open(rom)                          the ROM and where the Wii files are, once
##       step(feed: HdFeed) -> Dictionary   after every step; returns {object id: true} for everything it draws itself,
##                                          so the DS model of that object is left out
##       show_moment(feed: HdFeed, t)       every drawn frame: places and poses for the moment t, HdFeed.object_place(row, t)
##   Both: 1 unit = 1 DS pixel, y up, play plane z = 0, no lights or environments of their own.
##   Characters: render_mode ambient_light_disabled plus render/shaders/hd_character_light.gdshaderinc, cast_shadow off (HdStage gives them one soft shadow), any light layer but the third.

static var builds_ahead := false # the other rooms of a level get ready while one plays. Off until its cost per picture is measured on a quiet PC
const WIIU_STYLE := "N_wiiu"
const ACTORS := "res://scripts/core/hd/wii/actors.gd"

static var early: HdScene       # warms up behind the menu, see begin_early
static var warmed := false      # everything was prepared once since the program started: that is enough

var feed := HdFeed.new()
var camera := HdCamera.new()
var light := HdLight.new()
var stage := HdStage.new()
var pieces := HdPieces.new()
var sprites := HdSprites.new()
var world: HdWorld
var liquids := HdLiquids.new()
var wipe := HdWipe.new()
var map := HdMap.new()
var panel := HdPanel.new()
var _on_map := false
var _map_steps := 0               # since the game shows its map
const MAP_BEGINS := 4             # so many of them are still dark
var actors: Node3D
var house := preload("res://scripts/core/hd/wii/house_things.gd").new()   # blocks and cards in a Toad's house
var mushrooms := preload("res://scripts/core/hd/world/hd_mushroom_lifts.gd").new()   # mushrooms that move
var loose_pipes := preload("res://scripts/core/hd/world/hd_loose_pipes.gd").new()     # pipes that Mega Mario has knocked away
var doors := preload("res://scripts/core/hd/world/hd_doors.gd").new()                    # doors while they open
var stand_ins := preload("res://scripts/core/hd/world/hd_stand_ins.gd").new()            # the Blockhopper, the ? block with wings, the seesaw
var flat_things := preload("res://scripts/core/hd/world/hd_flat_things.gd").new()      # flags of the goal, turning gates, balls of fire
var slabs := preload("res://scripts/core/hd/world/hd_slabs.gd").new()                    # stone slabs that move, in towers and castles, and platforms
var bending := preload("res://scripts/core/hd/world/hd_bending.gd").new()                # ropes that sag, deep snow
var soft_clouds := preload("res://scripts/core/hd/world/hd_soft_clouds.gd").new()        # clouds one can walk on
var float_bubbles := preload("res://scripts/core/hd/render/hd_float_bubbles.gd").new()   # around whoever floats back to the others
var quality := HdLight.Quality.HIGH
var _rom: NdsRom
var _area := ""
var _worlds := {}               # area -> HdWorld, null = there is none
var _made := {}                 # area -> HdWorld that a thread has finished and _built has not taken yet
var _made_lock := Mutex.new()
var _hurry := {}                # area -> true: somebody waits for it
var _asked_built := {}          # HdWorld -> GfxShaders.asked().x before it was built
var _tasks := {}                # area -> number of the thread task that builds it
var style_name := ""            # see CoreOptions.deluxe_style
var _player := Vector4.ZERO
var _warm := 0                  # pictures since the preparation began, -1 = done
var _others := {}               # feed.others one step ago
var _samples: Node3D
var _scenery_warm_up: HdWarmUp


func _init() -> void:
	add_child(camera)
	add_child(light)
	add_child(stage)
	add_child(map)
	add_child(panel)
	light.air_changed.connect(func() -> void: light.give_air(camera))
	light.give_air(camera)
	map.visible = false
	map.other_air.connect(_other_map_air)
	map.sun.visible = false
	map.pieces._pictures = pieces._pictures     # one store: the core sends every picture only once
	stage.add_child(pieces)
	stage.add_child(liquids)
	pieces.hide_liquids = true
	pieces.wipe = wipe
	add_child(wipe)
	stage.add_child(sprites)
	stage.add_child(house)
	add_child(mushrooms)
	add_child(loose_pipes)
	add_child(doors)
	add_child(stand_ins)
	add_child(slabs)
	add_child(flat_things)
	add_child(bending)
	add_child(soft_clouds)
	add_child(float_bubbles)


func open(rom: PackedByteArray) -> void:
	_rom = NdsRom.new()
	if _rom.open(rom) != "":
		_rom = null
	elif not RomStore.is_ready():
		RomStore.load_rom_bytes(rom)   # the scenery takes the names of the tile sets from there
	# Without it, or while it has an error, the DS models and sprites are drawn.
	var script: GDScript = load(ACTORS) if ResourceLoader.exists(ACTORS) else null
	if script and script.can_instantiate():
		actors = script.new()
		stage.add_child(actors)
		actors.open(rom)
		if "small" in actors: add_child(actors.small.scenery)      # blocks and coins on their way stand beside the scenery
		map.figures = actors
	map.choose_wiiu(style_name.begins_with(WIIU_STYLE))


func start() -> void:
	set_quality(CoreOptions.deluxe_quality())   # before the first picture: everything is prepared for this quality only
	camera.make_current()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		light.show_finish(is_visible_in_tree())
		wipe.visible = is_visible_in_tree()


func set_quality(value: int) -> void:
	if quality != value: _warm_ended = false
	quality = value as HdLight.Quality
	HdTheme.low_detail = quality == HdLight.Quality.LOW
	light.set_quality(get_viewport(), quality)
	map.set_quality(quality)


## Another look for the scenery. The old one stays on the screen until the new one is built.
func set_style(value: String) -> void:
	if value == style_name:
		return
	style_name = value
	_warm_ended = false
	LookGuard.trying(value)
	if _rom: map.choose_wiiu(value.begins_with(WIIU_STYLE))
	for area: String in _worlds.keys():
		if area != _area:
			_drop(area)
	_coming = ""
	if _area != "":
		_build(_area)


## Behind the menu: the scene that the next game will use begins to warm up already. The menu covers it. Call it as often as you
## like, it does something only once. The game takes the scene with take_early, ready or not.
static func begin_early(host: Node, style: String) -> void:
	if early or warmed or DisplayServer.get_name() == "headless":
		return
	early = HdScene.new()
	early.set_style(style)
	early.set_meta("early", true)
	host.add_child(early)
	host.get_viewport().disable_3d = false
	early.start()


## How far that is, 0..1. 1 = there is nothing to wait for.
static func early_part() -> float:
	if warmed or early == null or not is_instance_valid(early): return 1.0
	return clampf(0.05 + 0.95 * early._scenery_warm_up.progress, 0.05, 0.99) if early._scenery_warm_up else 0.05


## Were these shaders made on this PC before? Then the driver has them on the disk and it takes a second or two.
const KNOWN := "user://core/shaders_made.txt"
static func _this_card(style: String) -> String:
	return "%s | %s | %s | %s | %s" % [ProjectSettings.get_setting("application/config/version", ""), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(),
		RenderingServer.get_current_rendering_method(), style]

static func known() -> bool:
	return early != null and is_instance_valid(early) and FileAccess.file_exists(KNOWN) and _this_card(early.style_name) in FileAccess.get_file_as_string(KNOWN).split("\n")

static func _note_made(style: String) -> void:
	var lines := FileAccess.get_file_as_string(KNOWN).split("\n", false) if FileAccess.file_exists(KNOWN) else PackedStringArray()
	if _this_card(style) in lines: return
	lines.append(_this_card(style))
	DirAccess.make_dir_recursive_absolute(KNOWN.get_base_dir())
	var f := FileAccess.open(KNOWN, FileAccess.WRITE)
	if f: f.store_string("\n".join(lines.slice(-40)))


static func take_early(style: String) -> HdScene:
	var scene := early
	early = null
	if scene and not is_instance_valid(scene):
		return null
	if scene:
		scene.remove_meta("early")
		scene.get_parent().remove_child(scene)
		if scene.style_name != style:
			scene.set_style(style)
	return scene


func _process(_delta: float) -> void:
	if not has_meta("early"):
		set_process(false)
	elif not warm_up():
		set_process(false)
		visible = false                    # done: nothing is drawn behind the menu any more
		get_viewport().disable_3d = true


## The first 3D frame makes the graphics driver prepare shadows, lights and effects, which can take seconds, and every new shader
## stops the picture when it is drawn before the driver has it. So one small thing of every kind is made ready first, far away
## from the level, in small bites on the engine's threads. Until this returns false the caller shows the DS picture, and the
## game goes on. The first time ever it can take a minute on a small PC, later the driver remembers. Call once per frame.
func warm_up() -> bool:
	if _warm < 0:
		return false
	if _samples == null:
		_samples = Node3D.new()
		_samples.position = FAR_AWAY
		add_child(_samples)
		_warm_camera = HdCamera.new()
		_warm_camera.position = Vector3(0, 0, HdCamera.distance_for(192.0))
		_samples.add_child(_warm_camera)
		_draw_plain_things()
	if _plain_rest:                       # behind the camera until the threads have made them, then in view
		_plain_seen += 1
		if not _warm_camera.current: _warm_camera.make_current()
		if _plain_seen < 4 or not _plain_rest.is_there(): return true
		_plain_rest = null
		for thing: Node3D in _plain: thing.position -= HdWarmUp.BEHIND
		_plain.clear()
	_warm += 1
	# The level or the map may be built meanwhile. It must not be drawn yet, or everything would be made at once
	if not _warm_camera.current: _warm_camera.make_current()
	if _warm < 5: return true
	if _warm == 5:
		for shader: Shader in HdPieces.SHADERS + HdMap.Pieces.MAP_SHADERS: _add_sample(shader, HdPieces.sample_mesh(), shader in HdMap.Pieces.MAP_SHADERS)
		for shader: Shader in [HdSprites.SHADER, HdLiquids.SHADER, HdStage.SHADOW_SHADER]: _add_sample(shader, QuadMesh.new(), false)
		_warm_mark = _mark()
		if not warmed:
			_scenery_warm_up = HdWarmUp.start(style_name)
			_scenery_warm_up.finished.connect(func() -> void:
				_warm_ended = not _scenery_warm_up._rest.gave_up if _scenery_warm_up._rest else false
				_scenery_warm_up = null
				warmed = true
				_note_made(style_name))
			_samples.add_child(_scenery_warm_up)
	if _warm_mark:
		if _warm < 10 or not _warm_mark.is_there(): return true
		_warm_mark = null
	if not _waiting_samples.is_empty():          # they are ready: each is drawn once, one per picture
		var one: Node3D = _waiting_samples.pop_back()
		one.position = Vector3(_waiting_samples.size() * 3.0 - 15.0, 0, 0)
		_warm = 10
		return true
	if _scenery_warm_up != null or _warm < 14:
		return true
	if warmed and _warm_ended:                    # a preparation that ended here: its shaders are finished for this way of drawing
		_drawn_as = _way()
		_all_done = true
		for shader: Shader in HdWarmUp._kept: _finished[shader.get_instance_id()] = true
	_warm = -1
	_samples.queue_free()
	_samples = null
	_warm_camera = null
	(map.camera if _on_map else camera).make_current()
	return false


## The engine learns only from the first drawn things which picture formats, shadows and light it has to make shaders for. What was
## prepared before is made again then, while the picture waits. So first one plain thing of each sort is drawn.
func _draw_plain_things() -> void:
	var solid := StandardMaterial3D.new()
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.albedo_color.a = 0.5
	for material: Material in [solid, clear]:
		var one := MeshInstance3D.new()
		one.mesh = BoxMesh.new()
		var many := MultiMeshInstance3D.new()
		many.multimesh = MultiMesh.new()
		many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		many.multimesh.use_colors = true
		many.multimesh.mesh = one.mesh
		many.multimesh.instance_count = 1
		for thing: GeometryInstance3D in [one, many]:
			thing.material_override = material
			thing.layers = HdLight.SCENERY | 1
			thing.position = Vector3(_samples.get_child_count() * 3.0, 0, 0) + HdWarmUp.BEHIND
			_samples.add_child(thing)
			_plain.append(thing)
	_plain_rest = _mark()
	_plain_seen = 0


const FAR_AWAY := Vector3(0, 400000, 0)
var _warm_camera: HdCamera
var _plain: Array[Node3D] = []       # see _draw_plain_things
var _plain_rest: GfxShaders.Rest
var _warm_ended := false
var _plain_seen := 0
var _warm_mark: GfxShaders.Rest
var _waiting_samples: Array[Node3D] = []

func _add_sample(shader: Shader, mesh: Mesh, shadow: bool) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = ShaderMaterial.new()
	m.material_override.shader = shader
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = HdWarmUp.BEHIND
	_samples.add_child(m)
	_waiting_samples.append(m)


## Done when the engine's threads have finished everything that was there before.
static func _mark() -> GfxShaders.Rest: return GfxShaders.Rest.new()


## A new place is in the scene, but its shaders may still be in work. It is shown when they are ready.
var _settling: GfxShaders.Rest
var _settle_from := 0
## On a busy PC it can take seconds until all threads are free at the same time, and they do other work, too: figures. But a place that needs
## nothing new does not have to wait for them: all it is drawn with was finished with an earlier place or with the preparation. Two things
## must say so: every shader in it is one of those, and the engine was not asked for anything (it counts that, but a shader it has never
## seen only after a while). And everything before must have been certainly finished. Else it is waited for as always.
var _all_done := false           # everything the places asked for so far is finished
var _done_before := false        # that was so when this one came
var _asked_before := Vector2i(-1, -1)      # GfxShaders.asked before it was built, before it came into the scene. -1 = not known
var _finished := {}              # numbers of the shaders that are certainly finished
var _shaders_now := {}           # those of the place that gets ready
var _drawn_as := []              # how the picture was drawn then: in another way everything has to be made again

func _settle(before := Vector2i(-1, -1)) -> void:
	if _settling or DisplayServer.get_name() == "headless": return
	_settling = _mark()
	_settle_from = Engine.get_frames_drawn()
	_without = 0
	if before.x < 0: _shaders_now = {}
	var way := _way()
	_done_before = _all_done and way == _drawn_as
	if way != _drawn_as: _finished.clear()
	_drawn_as = way
	_asked_before = before
	_all_done = false


## True while a place is made ready that nobody sees yet: 3D has to be on for that, below the picture of the DS.
func prepares() -> bool:
	return _settling != null and not _on_map and (_ready_world != null or feed.in_level() and world != null)


const NO_3D := 120               # pictures. Nobody switched 3D on for it: then it is not waited for any longer
var _without := 0

func _is_settled() -> bool:
	if _settling == null: return true
	if prepares() and _without < NO_3D and (not is_visible_in_tree() or get_viewport().disable_3d):
		_without += 1
		_settle_from = Engine.get_frames_drawn()      # nothing was asked for yet
		return false
	if Engine.get_frames_drawn() < _settle_from + 4: return false
	if _done_before and _asked_before.x >= 0 and _knows_all() and GfxShaders.asked() == _asked_before and _way() == _drawn_as:
		_settled()
		_all_done = true
		return true
	# The engine still makes faster versions of what was drawn in the preparation, up to 20 s. Nothing has to wait for those.
	if _done_before and HdWarmUp.remembered and (_on_map or _knows_all()) and _way() == _drawn_as:
		_settled()
		_all_done = true
		return true
	if not _settling.is_there(): return false
	_all_done = not _settling.gave_up and _way() == _drawn_as and _without < NO_3D
	if _all_done: _finished.merge(_shaders_now)
	_settled()
	return true


## Before this the place stands in the scene, but is not drawn: with an unfinished shader the picture would stop until it is there.
func _settled() -> void:
	_settling = null
	if world and world != _ready_world: world.visible = true
	_build_ahead()


func _knows_all() -> bool:
	for id: int in _shaders_now:
		if not _finished.has(id): return false
	return not _shaders_now.is_empty()


## Numbers of all shaders that something below this node is drawn with. Plain materials of the engine have none: -1, never known.
static func shaders_in(node: Node) -> Dictionary:
	var out := {}
	for n: Node in [node] + node.find_children("*", "GeometryInstance3D", true, false):
		if not n is GeometryInstance3D: continue
		var list: Array = [n.material_override, n.material_overlay]
		var mesh: Mesh = n.mesh if n is MeshInstance3D else n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh else null
		if mesh:
			for i in mesh.get_surface_count():
				if n.material_override == null: list.append(n.get_surface_override_material(i) if n is MeshInstance3D and n.get_surface_override_material(i) else mesh.surface_get_material(i))
		for first: Material in list:
			var m := first
			while m:
				out[m.shader.get_instance_id() if m is ShaderMaterial and m.shader else -1] = true
				m = m.next_pass
	return out


func _way() -> Array:
	var vp := get_viewport()
	return [quality, style_name, vp.msaa_3d, vp.screen_space_aa, vp.use_taa, vp.scaling_3d_mode, CoreOptions.rays(), CoreOptions.upscale()] if vp else []


func warm_up_progress() -> float:
	return _scenery_warm_up.progress if _scenery_warm_up else 1.0


## False where Deluxe has nothing to show yet: outside of levels, or without scenery for this one.
func can_show() -> bool:
	return (feed.in_level() and world != null or _on_map) and _is_settled() and _far_is_there()


## Newer DS brings its own pictures for the ground and the distance: 171 of its 176 rooms. The scenery here is made for those of the original
## and belongs to the numbers of its tile sets, so 1-1 became a crystal cave and rails became pipes. There the campaign's own art is shown,
## drawn finely (CoreView), until it has scenery of its own.
func no_scenery() -> bool: return feed.in_level() and feed.newer


## Is there scenery for this place, or is it being made?
func comes() -> bool: return feed.in_level() and (world != null or _tasks.has(_area)) or on_map()


func on_map() -> bool: return _map_steps > 0


## The game can stand still now: everything that is being made is known.
func can_wait() -> bool: return _map_steps == 0 or map.is_told(feed)


## A map that is being made while the game waits for it. Ask once per drawn picture.
func look_again() -> void:
	if _map_steps == 0 or _on_map: return
	map.look_again(feed)
	_choose_place(map.can_show)


func on_card() -> bool: return feed.scene == CARD


## The level after the card is known and still being made ready. Ask once per drawn picture.
func is_coming() -> bool:
	if _ready_world: return not _is_settled()
	return _coming != "" and _tasks.has(_coming)


## The game's own picture is black: a level begins, or the player goes through a pipe or a door.
func is_black() -> bool:
	var w: PackedInt32Array = feed.lists.get("w_wipe", PackedInt32Array())
	if _map_steps > 0: return _map_steps < MAP_BEGINS or w.size() > 5 and w[0] != 0 and w[5] >= 3300      # from one world to the next the map only goes dark
	return w.size() > 9 and (w[0] != 0 and w[5] >= 4096 or w[9] <= -16)


## The far scenery of a new place is finished pictures: they are taken before the place is shown, which needs 2 to 8 drawn pictures.
var _far_waits := 0
var _far_of: HdWorld

func _far_is_there() -> bool:
	if _on_map or world == _far_of or world == null: return true
	var all: Array = [world.background.tiles if world.background else null, world.get("tiles")].filter(func(x: Variant) -> bool: return x != null)
	if all.is_empty(): return true
	if feed.zoom < 0.2 or feed.last_zoom < 0.2: return true          # the game has no picture yet
	if _far_waits == 0: _far_waits = Engine.get_frames_drawn()
	camera.follow(feed, 1.0, get_viewport().get_visible_rect().size)
	world.look_at_view(camera.position, feed.time)
	world.look_into_cave(camera.position, feed.time)
	if all.any(func(x: HdTiles) -> bool: return x.busy() > 0) and Engine.get_frames_drawn() < _far_waits + 90: return false
	_far_waits = 0
	_far_of = world
	return true


func camera_now() -> Camera3D: return map.camera if _on_map else camera


## The map has changed to that of another style while it is shown.
func _other_map_air() -> void:
	if not _on_map: return
	var own := map.air_now() == map.environment
	map.sun.visible = own
	light.lay_over(map.air if own else null)
	light._place.environment = map.air_now()
	_settle()


## Level or world map: each has its camera, light and air.
func _choose_place(on_map: bool) -> void:
	if on_map == _on_map:
		return
	_on_map = on_map
	map.visible = on_map
	map.sun.visible = on_map and map.air_now() == map.environment
	panel.visible = on_map and panel.shown
	stage.visible = not on_map
	mushrooms.visible = not on_map
	loose_pipes.visible = not on_map
	doors.visible = not on_map
	stand_ins.visible = not on_map
	slabs.visible = not on_map
	flat_things.visible = not on_map
	bending.visible = not on_map
	soft_clouds.visible = not on_map
	float_bubbles.visible = not on_map
	if actors and "small" in actors: actors.small.scenery.visible = not on_map
	light.sun.visible = not on_map
	light.show_finish(is_visible_in_tree())
	light._finish.visible = not on_map and light._finish.material != null and light.air == null and quality >= HdLight.Quality.MEDIUM
	if on_map: map.choose_air(light)
	light.lay_over((map.air if map.air_now() == map.environment else null) if on_map else light.air)
	wipe.visible = is_visible_in_tree()
	wipe.clear()            # the closed mask of a level would lie over the map
	light._place.environment = map.air_now() if on_map else light.environment
	light._place.camera_attributes = null if on_map or not light._blur.dof_blur_far_enabled else light._blur
	if on_map: _settle()
	if _warm_camera == null: (map.camera if on_map else camera).make_current()


func step(core: RefCounted) -> void:
	feed.update(core)
	if feed.area_name != _area:
		_left_area = _area
		_area = feed.area_name
		_open_area()
	if _area == "": _look_ahead(core)
	_receive()
	wipe.look(feed)
	var here := HdMap.on_map(feed)
	_map_steps = _map_steps + 1 if here else 0
	if here:
		map.step(feed)
		panel.update(feed, sprites)
	_choose_place(here and map.can_show)
	if here or no_scenery():
		return
	feed.changes = world.course.all_around(feed.tiles_unlike(world.course.cells, world.course.behaviour)) if world else {}
	if actors and "small" in actors:
		actors.small.world = world
		if world and not feed.changes.is_empty() and feed.mirror == 0.0: actors.small.tiles_change(feed.changes, world)
	if world and world.props:
		world.props.turned = feed.switches & 8 != 0
		world.props.stairs = feed.switches >> 4 & 7
	if not feed.changes.is_empty():
		world.set_tiles(feed.changes)
	house.step(feed, world, sprites)                  # before the actors: a prize belongs on the front of its block
	pieces.hidden_objects = actors.step(feed) if actors else {}
	for id: int in mushrooms.step(feed, pieces._pictures, world): pieces.hidden_objects[id] = true
	for id: int in loose_pipes.step(feed, world): pieces.hidden_objects[id] = true
	for id: int in slabs.step(feed, world): pieces.hidden_objects[id] = true
	for id: int in flat_things.step(feed, world): pieces.hidden_objects[id] = true
	feed.net_at = world.props.is_net if world and world.props else Callable()
	if world and world.props: world.props.turn_gates(feed)
	for id: int in bending.step(feed, world): pieces.hidden_objects[id] = true
	for id: int in soft_clouds.step(feed, world): pieces.hidden_objects[id] = true
	# only when it can be drawn: while a door of the player's files was still being read, neither that one nor ours was there, and one saw the DS model
	var better := func(n: String) -> bool: return actors != null and actors.library.source_of(n) != "ds" and actors.library.is_ready(n)
	pieces.hidden_models = doors.step(feed, world, better)
	stand_ins.step(feed, world, better)
	float_bubbles.step(feed)
	pieces.update(feed)
	liquids.update(feed)
	sprites.hidden_objects = pieces.hidden_objects
	sprites.update(feed)
	_place_shadows()


## The core sends a picture only with the first lists that show it. Everybody who will ever need it gets it now, no matter which place
## is shown at the moment.
func _receive() -> void:
	var l := feed.lists
	if l.has("d3_tex_i"):
		pieces._take_pictures(l)
	sprites.receive(l)
	if actors:
		actors.receive(l)


## Scenery that moves by itself, for the ray tracing, and how many things of it are there now.
func movers() -> Array: return [doors, loose_pipes, mushrooms, stand_ins, slabs, soft_clouds, flat_things]
func movers_there() -> int:
	var n := 0
	for m: Node3D in movers():
		if m.visible: for c in m.get_children(): n += int(c is Node3D and c.visible)
	return n


func show_moment(t: float, window: Vector2) -> void:
	if _on_map:
		map.show_moment(feed, t)
		wipe.show_moment(feed, t, window)
		return
	if world and not _ready_world and _coming == "": LookGuard.drawn(style_name)
	camera.follow(feed, t, window)
	pieces.show_moment(feed, t)
	sprites.show_moment(feed, t)
	house.show_moment(feed, t)
	mushrooms.show_moment(feed, t)
	loose_pipes.show_moment(feed, t)
	doors.show_moment(feed, t)
	stand_ins.show_moment(feed, t)
	slabs.show_moment(feed, t)
	flat_things.show_moment(feed, t)
	bending.show_moment(feed, t)
	soft_clouds.show_moment(feed, t)
	float_bubbles.show_moment(feed, t)
	if actors:
		actors.show_moment(feed, t)
	liquids.show_moment(feed, t, camera.position)
	wipe.show_moment(feed, t, window)
	stage.line_up(camera.position)
	stage.show_moment(t, feed)
	var turned := lerpf(feed.last_turn, feed.turn, t)
	var middle := Vector3(feed.turn_middle.x, -feed.turn_middle.y, 0)
	if world:
		world.turn(turned, middle, feed.mirror)
		world.look_at_view(camera.position, lerpf(feed.last_time, feed.time, t))
		world.look_into_cave(camera.position, lerpf(feed.last_time, feed.time, t))
		if world.background:
			world.background._sky.position.z = -camera.position.z * 20.0   # behind the farthest hills with this long lens


# ---------------------------------------------------------------- shadows on the ground
func _place_shadows() -> void:
	var now := PackedVector4Array()
	var last := PackedVector4Array()
	var owners := PackedInt64Array()
	if feed.has_level_lists:
		for i in feed.object_count():
			var flags := feed.object(i, HdFeed.Obj.FLAGS)
			if flags & HdFeed.ObjFlag.VISIBLE == 0 or flags & (HdFeed.ObjFlag.REACTIVE | HdFeed.ObjFlag.PLAYER) == 0:
				continue
			if feed.inside.has(feed.object(i, HdFeed.Obj.ID)) or feed.object(i, HdFeed.Obj.KIND) == HdFeed.PLAYER and feed.object(i, HdFeed.Obj.Z) < 0: continue      # in a pipe there is no ground
			var half := clampf(feed.object(i, HdFeed.Obj.HALF_W), 5.0, 40.0)
			owners.append(feed.object(i, HdFeed.Obj.ID))
			for t in 2:
				var p := feed.object_place(i, float(t))
				if t == 1:
					now.append(Vector4(p.x, p.y, half, 1.0))
				else:
					last.append(Vector4(p.x, p.y, half, 1.0))
	else:
		var s: PackedInt32Array = feed.lists.get("state", PackedInt32Array())
		if s.size() > HdFeed.State.Y and s[s.size() - 1]:
			var p := Vector2(s[HdFeed.State.X], s[HdFeed.State.Y]) / 4096.0
			now.append(Vector4(p.x, p.y, 7.0, 1.0))
			last.append(now[0] if feed.cut else _player)
			_player = now[0]
			owners.append(feed.own)
		for id: int in feed.others:   # online: the partner and whatever else is a 3D model
			if feed.has_model(id):
				var here: Vector3 = feed.others[id]
				var before: Vector3 = _others.get(id, here)
				now.append(Vector4(here.x, here.y, 7.0, 1.0))
				last.append(Vector4(before.x, before.y, 7.0, 1.0) if before.distance_to(here) < HdFeed.JUMP else now[now.size() - 1])
				owners.append(id)
		_others = feed.others.duplicate()
		var boxes := sprites.boxes(false)
		var before := sprites.boxes(true)
		for i in mini(boxes.size(), before.size()):
			now.append(Vector4(boxes[i].get_center().x, boxes[i].position.y, boxes[i].size.x * 0.4, 1.0))
			last.append(Vector4(before[i].get_center().x, before[i].position.y, before[i].size.x * 0.4, 1.0))
		if actors and actors.has_method("shadow_spots"):   # figures that stand in for sprites
			var more: Array = actors.shadow_spots()
			now.append_array(more[0])
			last.append_array(more[1])
	stage.set_shadows(now, last, ground_below, owners)


## Height (y up) of the ground below this place, NAN when there is none near.
func ground_below(x: float, y: float) -> float:
	if world == null:
		return NAN
	var column := floori(x / 16.0)
	var row := floori((-y - 4.0) / 16.0)
	for r in range(row, row + 5):
		var cell := Vector2i(column, r)
		var value: int = world.course.behaviour.get(world.course.cells.get(cell, 0), 0)
		if value == 0:
			continue
		var top := r * 16.0
		if value & 0x200000:   # a slope: height at the left and at the right border
			var s: Array = HdGround.SLOPES.get(value & 0xff, HdGround.FULL)
			top += lerpf(s[0], s[1], x / 16.0 - column)
		if top >= -y - 5.0:
			return -top
	return NAN


# ---------------------------------------------------------------- scenery
## Building an area takes seconds, so it happens on a worker thread. Until it is ready can_show() is false. Areas stay
## in memory while the level runs: going back through a pipe costs nothing.
func _open_area() -> void:
	HdTheme.low_detail = quality == HdLight.Quality.LOW
	if world:
		remove_child(world)
		world = null
	pieces.hide_blocks = false
	if no_scenery():
		_forget_worlds()
		return
	if _area == "":
		_keep_one_level(_left_area)
		return
	if _worlds.has(_area) and not _fits(_worlds[_area]):
		_drop(_area)
	if _worlds.has(_area):
		_show_world(_area)
	else:
		_build(_area)


func _build(area: String, patient := false) -> void:
	if _rom == null:
		return
	if _tasks.has(area):
		_hurry[area] = true   # _built looks at the style again when this one is ready
		return
	_hurry[area] = not patient
	var hurry := _hurry
	RomStore.level_table("unt", 0)   # reads its table now, so the thread only looks things up
	var style := style_name
	var ring := feed.ring
	var asked := GfxShaders.asked().x
	_tasks[area] = WorkerThreadPool.add_task(func() -> void:
		if patient: HdMesh.set_patient([hurry, area])
		var course := HdCourse.open(area, _rom.get_file, RomStore.level_table)
		var w: HdWorld = null
		if course:
			if ring > 0: course.make_ring(ring)
			w = StyleWorld.make(style.get_slice(",", 0).strip_edges())   # some looks have a builder of their own
			w.open(course, style)
			w.dig(style)
		_made_lock.lock()
		_made[area] = w
		_made_lock.unlock()
		if patient: HdMesh.set_patient()
		_built.call_deferred(area, w, style, asked), true)      # true: before the shaders the engine makes. Its slow queue can be full of them for 15 s, and the picture waits for this.


func _built(area: String, w: HdWorld, style: String, asked := -1) -> void:
	WorkerThreadPool.wait_for_task_completion(_tasks[area])
	_tasks.erase(area)
	_made_lock.lock()
	_made.erase(area)
	_made_lock.unlock()
	if w == null:
		push_warning("Deluxe: no level file %s" % area)
	elif actors and actors.has_method("expect") and w.course: actors.expect(w.course.models)
	if area != _area and area != _coming and not _same_level(area, _area):   # built ahead for a level that is over
		if w:
			w.free()
		_build_ahead()
		return
	if style != style_name or area == _area and not _fits(w):   # changed again in the meantime
		if w:
			w.free()
		_build(area)
		return
	var old: HdWorld = _worlds.get(area)
	_worlds[area] = w
	_asked_built = {w: asked} if w else {}
	if area == _area:
		_show_world(area)
	elif _area == "" and area == _coming:
		_make_ready(area)
	if old:
		old.queue_free()
	_build_ahead()


func _show_world(area: String) -> void:
	if world and world.get_parent() == self:
		remove_child(world)
	world = _worlds[area]
	var is_ready := world != null and world == _ready_world
	if not is_ready: _put_back()
	_ready_world = null
	_coming = ""
	if world == null:
		return
	for other: String in _worlds.keys():   # another level gives its memory back
		if not _same_level(other, area) and not _tasks.has(other):
			if _worlds[other]:
				_worlds[other].queue_free()
			_worlds.erase(other)
	if not is_ready: _add_world(world)
	world.visible = _settling == null
	light.set_theme(world.look, world as StyleWorld)
	if world.background: world.background.keep(world as StyleWorld)
	pieces.hide_blocks = true
	_build_ahead()


func _add_world(w: HdWorld) -> void:
	var before := Vector2i(_asked_built.get(w, GfxShaders.asked().x), GfxShaders.asked().y)
	_asked_built.erase(w)
	add_child(w)
	_settling = null
	_shaders_now = shaders_in(w)
	_settle(before)
	_light_as_scenery(w)
	for holder: Node in [w, w.ground, w.things, w.props]:   # and all that is built again later
		if holder and not holder.child_entered_tree.is_connected(_light_as_scenery):
			holder.child_entered_tree.connect(_light_as_scenery)


## While the game shows the card "World 1-1" it is known which level comes: its first area is built meanwhile, or the kept one taken, and
## stands in the scene unseen, so that its shaders and the finished pictures of its far scenery are there when the level begins.
const CARD := 13                 # scene number of the card before a level
var _left_area := ""             # where the player was last
var _coming := ""                # area that is made ready, "" = none
var _ready_world: HdWorld        # it stands in the scene, but is not shown yet

func _look_ahead(core: RefCounted) -> void:
	if feed.scene == HdFeed.LEVEL: return      # it begins: the name of the area comes with the next step
	if feed.scene != CARD:
		_put_back()
		_coming = ""
		return
	if _rom == null: return
	if _ready_world: _is_settled()        # asks again and again until the shaders are there
	var s: Dictionary = core.get_state()
	if s.get("newer", false): return           # see no_scenery
	var row: PackedInt32Array = feed.lists.get("state", PackedInt32Array())
	if row.size() <= HdFeed.State.AREA: return
	# The files are named after the game's own number of the course (sys_wide.cpp), not after the places of the map: "level" and "node" are others.
	var next := HdFeed._name(int(s.get("world", 0)), row[HdFeed.State.AREA] + 1, 0)
	if next == _coming or not _rom.has_file("/course/%s.bin" % next): return
	_put_back()
	_coming = next
	_keep_one_level(next)
	if _worlds.has(next): _make_ready(next)
	else: _build(next)


func _make_ready(area: String) -> void:
	var w: HdWorld = _worlds[area]
	if w == null or w == _ready_world: return
	_put_back()
	_ready_world = w
	w.visible = false
	_add_world(w)
	if w.background == null: return
	w.background.keep(w as StyleWorld)
	var at := w.course.first_view()
	if at.x >= 0.0: w.look_at_view(Vector3(at.x, -at.y, HdCamera.distance_for(192.0)), 0.0)


## The level that was made ready does not come, or another one does.
func _put_back() -> void:
	if _ready_world and is_instance_valid(_ready_world) and not _ready_world.is_queued_for_deletion():
		remove_child(_ready_world)
		_ready_world.visible = true
		_shaders_now = {}                # it was not waited for
	_ready_world = null


## A level that is a ring can only be built when the game runs in it: before that nobody knows its width.
func _fits(w: HdWorld) -> bool: return w == null or w.course.ring == feed.ring


func _drop(area: String) -> void:
	if _worlds[area] == _ready_world: _put_back()
	if _worlds[area]: _worlds[area].queue_free()
	_worlds.erase(area)


## Outside of a level only two places stay in memory: where the player was, and where that level begins. He often comes back at once.
func _keep_one_level(area: String) -> void:
	for other: String in _worlds.keys():
		if other != _left_area and not other.ends_with("_1") or not _same_level(other, area): _drop(other)


## Scenery and characters have lights of their own.
static func _light_as_scenery(node: Node) -> void:
	if node is VisualInstance3D:
		node.layers = HdLight.SCENERY
	for n: VisualInstance3D in node.find_children("*", "VisualInstance3D", true, false):
		n.layers = HdLight.SCENERY


static func _same_level(a: String, b: String) -> bool:
	return a != "" and a.get_slice("_", 0) == b.get_slice("_", 0)


## The other places of this level (behind pipes and doors), one after the other, so that nobody has to wait for them.
## Not while a place gets ready: that ends when all threads are free at the same time, and these would keep one of them busy.
func _build_ahead() -> void:
	if _settling or not builds_ahead or _rom == null or _area == "" or not _tasks.is_empty() or not _worlds.has(_area):
		return
	for i in range(1, 6):
		var next := "%s_%d" % [_area.get_slice("_", 0), i]
		if not _worlds.has(next) and _rom.has_file("/course/%s.bin" % next):
			_build(next, true)
			return


func _forget_worlds() -> void:
	for area: String in _worlds:
		if _worlds[area]:
			_worlds[area].queue_free()
	_worlds.clear()


func _exit_tree() -> void:
	_warm_mark = null
	_plain_rest = null
	_settling = null
	for area: String in _tasks: _hurry[area] = true
	for area: String in _tasks:
		UiWork.finish(_tasks[area])        # a plain wait would block for ever: the thread needs this one to make its meshes
	_tasks.clear()
	for w: HdWorld in _made.values():      # finished, but _built will not come any more
		if w: w.free()
	_made.clear()
	if world:
		remove_child(world)
		world = null
	_put_back()
	_forget_worlds()
