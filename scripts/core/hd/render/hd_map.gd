class_name HdMap
extends Node3D
## The world map in Deluxe: the game's own map, drawn from the game's camera with real light, shadows, haze and distance.
## Its flat pictures of trees become real bushes, meadows get grass, water gets waves. What the game moves (Mario, clouds,
## bridges, enemies) comes from the running game in every step, so nothing can be in another place than in the original.
##
##   step(feed)               after every game step
##   show_moment(feed, t)     every drawn frame, moves the camera
##   can_show                 false until there is a map
##   environment              light and air, HdScene puts it into the picture while the map is shown

const MAP := 9        # number of the scene in the state list
const DS := Vector2(256.0, 192.0)

var can_show := false
var environment := Environment.new()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var pieces := Pieces.new()
var _now := PackedFloat32Array()
var _last := PackedFloat32Array()
var _back := HdMapBack.new()
var keep := HdMapKeep.new()
var ends := HdMapEnds.new()
var _number := -1
var _names := ""
var _plants := {}      # key of a group of trees -> node
var _shapes: HdShapes
var _look: HdTheme
var _low := false
var block := preload("hd_map_block.gd").new()      # the red ? block that flies about
var wiiu: Node3D        # the map out of the player's Wii U files (wii/wiiu_map.gd), only in that style


## The models of the map with their own shaders.
class Pieces extends HdPieces:
	const MAP_SHADERS := [preload("shaders/hd_map_solid.gdshader"), preload("shaders/hd_map_cut.gdshader"), preload("shaders/hd_map_soft.gdshader")]
	var trees := {}     # texture key -> it is a tree
	var skip := {}      # pieces that are drawn as real plants -> the faces of them that are none (fences, flowers), as numbers of corners
	var again := false  # look at the whole list again
	var above_clouds := false     # World 7
	var unseen := {}    # translucent batches the DS never shows, see _find_unseen
	var instead := Callable()   # a DS model by name: true when something else is drawn for it, see HdMap.choose_wiiu
	var _names := PackedStringArray()
	var rank := {}      # translucent batch -> its place in the order of the game: water lies in several sheets

	func part_of(o: int) -> PackedByteArray: return skip.get(o, PackedByteArray())

	func _prepare_map(node: MeshInstance3D) -> void: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	func _is_block(feed: HdFeed, b: PackedInt32Array, _f: PackedFloat32Array, i: int) -> bool:
		var o := i * HdFeed.Batch.SIZE
		if unseen.has(o): return true
		if instead.is_valid():
			var m := b[o + HdFeed.Batch.MODEL]
			return m >= 0 and m < _names.size() and instead.call(_names[m].get_slice("\t", 0))
		var t := b[o + HdFeed.Batch.TEXTURE]
		if t >= 0 and skip.has(o) and (skip[o] as PackedByteArray).is_empty(): return true

		var place: PackedByteArray = feed.lists.d3_place
		var low := Vector3.ONE * 1e9
		var high := -low
		for v in b[o + HdFeed.Batch.VERTICES]:
			var at := b[o] + v * 12
			var z := place.decode_float(at + 8)
			if z > -90.0 and not above_clouds: return false
			var p := Vector3(place.decode_float(at), place.decode_float(at + 4), z)
			low = low.min(p)
			high = high.max(p)
		return HdMapBack.hides(low, high) or above_clouds and HdMapBack.is_sheet_below(low, high)

	func _material(l: Dictionary, b: PackedInt32Array, o: int, _turn := 0) -> ShaderMaterial:
		var t := b[o + HdFeed.Batch.TEXTURE]
		var key: int = l.d3_tex[t * 3] if t >= 0 else 0
		var kind := b[o + HdFeed.Batch.KIND]
		var order: int = rank.get(o, 0)
		var wrap_s := 0 if _shown_once(l, b, o, 0) else b[o + HdFeed.Batch.WRAP_S]
		var wrap_t := 0 if _shown_once(l, b, o, 1) else b[o + HdFeed.Batch.WRAP_T]
		var name := [key, kind, wrap_s, wrap_t, b[o + HdFeed.Batch.LIT], b[o + HdFeed.Batch.DEPTH_EQUAL], order]
		if _materials.has(name): return _materials[name]
		var m := ShaderMaterial.new()
		m.shader = MAP_SHADERS[kind]
		m.set_shader_parameter("picture", _pictures.get(key))
		m.set_shader_parameter("noise", HdTheme.noise())
		m.set_shader_parameter("wrap", Vector4(name[2], name[3], 1.0 if _pictures.has(key) else 0.0, 0.0))
		m.set_shader_parameter("lit", float(name[4]))
		m.set_shader_parameter("nearer", 0.4 if name[5] else 0.0)
		m.set_shader_parameter("detail", 0.0 if HdTheme.low_detail else 1.0)
		m.render_priority = order
		if key == 0 or _pictures.has(key): _materials[name] = m
		return m

	## A cut-out picture that repeats, but is shown just once on this piece, along axis 0 or 1. Smoothed, its lower edge would come out
	## above the upper one as a thin line in the air.
	static func _shown_once(l: Dictionary, b: PackedInt32Array, o: int, axis: int) -> bool:
		if b[o + HdFeed.Batch.KIND] != Kind.CUTOUT or b[o + HdFeed.Batch.WRAP_S + axis] != 1: return false
		for v in b[o + HdFeed.Batch.VERTICES]:
			var at: float = l.d3_look.decode_float(b[o + HdFeed.Batch.LOOK] + v * 24 + 4 + axis * 4)
			if at < -0.001 or at > 1.001: return false
		return true

	## One piece of the game's list. Nearly everything on the map is the same in every step: it is compared, not sent again.
	class Slot extends RefCounted:
		var node: MeshInstance3D
		var key := []                    # what it is: picture, kind, model ..
		var raw := PackedInt32Array()    # its numbers in the list without the places
		var place := PackedByteArray()
		var look := PackedByteArray()
		var index := PackedByteArray()
		var still := 0                   # steps without any change
		var used := false                # drawn at all
		var kept := false                # its finished picture is shown instead, see HdMapKeep
		var finished: Node3D
		var what := 0                    # hash of all of it
		var here := false                # in the newest list
		var shown := -1.0
		var waits := false               # for its picture, which comes later

	var slots: Array[Slot] = []          # in the order of the list
	var changes := 0                     # how often the list had other pieces in it
	var sent := 0                        # pieces sent in the last step, for tests
	var before := Callable()             # called when the list has other pieces, before they are taken
	var _tex := PackedInt64Array()
	var _place_all := PackedByteArray()
	var _look_all := PackedByteArray()

	func update(feed: HdFeed) -> void:
		const S := HdFeed.Batch.SIZE
		var l := feed.lists
		if not l.has("d3_batch"): return
		sent = 0
		var tex_same: bool = l.d3_tex == _tex
		if not again and tex_same and l.d3_place == _place_all and l.d3_look == _look_all: return
		_tex = l.d3_tex
		_place_all = l.d3_place
		_look_all = l.d3_look
		var b: PackedInt32Array = l.d3_batch
		var n := b.size() / S
		var other := again or n != slots.size()
		again = false
		if not other:
			for i in n:
				if tex_same and b.slice(i * S + HdFeed.Batch.TEXTURE, i * S + 18) == slots[i].raw: continue
				if _key(b, i * S) != slots[i].key:
					other = true
					break
		if other:
			if instead.is_valid(): _names = String(l.get("d3_names", "")).split("\n")
			_sort(feed, b, n)
		for i in n:
			var s := slots[i]
			if not s.used: continue
			var o := i * S
			if s.waits and _pictures.has(s.key[0]):
				s.waits = false
				s.node.material_override = _material(l, b, o)
			var v := b[o + HdFeed.Batch.VERTICES]
			var place := _place_all.slice(b[o], b[o] + v * 16)
			var look := _look_all.slice(b[o + HdFeed.Batch.LOOK], b[o + HdFeed.Batch.LOOK] + v * 24)
			var from := b[o + HdFeed.Batch.INDEX]
			var index: PackedByteArray = part_of(o)           # of trees only what is no real bush
			if index.is_empty(): index = l.d3_index.slice(from, from + b[o + HdFeed.Batch.INDICES] * 2)
			var corners := index == s.index and place.size() == s.place.size()
			if corners and place == s.place and look == s.look:
				s.still += 1
				continue
			sent += 1
			s.still = 0
			s.what = 0
			if s.kept:
				s.kept = false
				if is_instance_valid(s.finished): s.finished.visible = false
				s.node.visible = true
			var rid := s.node.mesh.get_rid()
			if corners and s.shown >= 0.0:               # the same corners at other places: refilled, nothing is made new
				if place != s.place: RenderingServer.mesh_surface_update_vertex_region(rid, 0, 0, place)
				if look != s.look: RenderingServer.mesh_surface_update_attribute_region(rid, 0, 0, look)
			else:
				RenderingServer.mesh_clear(rid)
				RenderingServer.mesh_add_surface(rid, {
					"primitive": Mesh.PRIMITIVE_TRIANGLES, "format": _format, "vertex_count": v, "index_count": index.size() / 2,
					"vertex_data": place, "attribute_data": look, "index_data": index, "aabb": custom_aabb})
				if s.shown < 0.0: s.shown = 0.0
			s.place = place
			s.look = look
			s.index = index

	func _key(b: PackedInt32Array, o: int) -> Array:
		var t := b[o + HdFeed.Batch.TEXTURE]
		return [_tex[t * 3] if t >= 0 else 0, b[o + HdFeed.Batch.KIND], b[o + HdFeed.Batch.WRAP_S], b[o + HdFeed.Batch.WRAP_T], b[o + HdFeed.Batch.MODEL], b[o + HdFeed.Batch.OBJECT], b[o + HdFeed.Batch.LIT], b[o + HdFeed.Batch.DEPTH_EQUAL]]

	## Other pieces than before: every one that was there keeps its place, wherever it is in the list now.
	func _sort(feed: HdFeed, b: PackedInt32Array, n: int) -> void:
		const S := HdFeed.Batch.SIZE
		changes += 1
		if before.is_valid(): before.call(feed)
		var known := {}
		for s in slots:
			s.here = false
			known.get_or_add(s.key, []).append(s)
		var now: Array[Slot] = []
		pieces = 0
		for i in n:
			var o := i * S
			var key := _key(b, o)
			var list: Array = known.get(key, [])
			var s: Slot
			if list.size() == 1: s = list.pop_back()
			elif list.size() > 1:                        # several of a kind: the one with the same corners
				var place := _place_all.slice(b[o], b[o] + b[o + HdFeed.Batch.VERTICES] * 16)
				var at := 0
				for k in list.size():
					if (list[k] as Slot).place == place:
						at = k
						break
				s = list.pop_at(at)
			else:
				s = Slot.new()
				s.node = MeshInstance3D.new()
				_prepare(s.node)
				s.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				add_child(s.node)
				s.key = key
			s.here = true
			s.raw = b.slice(o + HdFeed.Batch.TEXTURE, o + 18)
			s.used = b[o + HdFeed.Batch.VERTICES] > 0 and key[1] <= Kind.SOFT and not _is_block(feed, b, feed.lists.d3_batch_f, i)
			s.node.visible = s.used and not s.kept
			if s.used:
				pieces += 1
				s.node.material_override = _material(feed.lists, b, o)
				s.waits = key[0] != 0 and not _pictures.has(key[0])
			now.append(s)
		for s in slots:
			if not s.here:
				s.node.queue_free()
				if s.kept and is_instance_valid(s.finished): s.finished.visible = false
		slots = now

	func show_map(t: float) -> void:
		for s in slots:
			if not s.used or s.kept: continue
			var moment := 1.0 if s.still > 0 else t
			if s.shown == moment + 1.0: continue
			s.shown = moment + 1.0
			s.node.set_instance_shader_parameter("now_place", Vector4(0, 0, 0, moment))

	func forget() -> void:
		super.forget()
		for s in slots: s.node.queue_free()
		slots.clear()
		_place_all = PackedByteArray()


func _init() -> void:
	add_child(camera)
	add_child(pieces)
	add_child(_back)
	add_child(keep)
	add_child(ends)
	add_child(block)
	pieces.hide_blocks = true  # asks _is_block for every piece
	pieces.before = _look_again
	camera.near = 40.0
	camera.far = 4000.0
	add_child(sun)
	sun.rotation_degrees = Vector3(-44, -52, 0)
	sun.light_color = Color("#ffd2a0")
	sun.light_energy = 1.25
	sun.shadow_enabled = HdLight._can_shadow()
	sun.shadow_bias = 0.9
	sun.shadow_normal_bias = 4.0
	sun.shadow_blur = 1.6
	sun.light_angular_distance = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 900.0
	var e := environment
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#c98fa6")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#b4b4e4")
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.ssao_enabled = false
	e.ssao_radius = 9.0
	e.ssao_intensity = 2.2
	e.glow_enabled = true
	e.glow_intensity = 0.35
	e.glow_bloom = 0.02
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color("#f0b894")
	e.fog_depth_begin = 520.0
	e.fog_depth_end = 1100.0
	e.fog_density = 0.35
	e.fog_sky_affect = 0.0


## The same steps as HdLight.set_quality. The number of samples and the size of the shadow picture are set there for both.
func set_quality(q: HdLight.Quality) -> void:
	var low := q == HdLight.Quality.LOW
	environment.ssao_enabled = false      # it changed nothing that can be seen and cost 0.1 to 0.4 ms
	environment.glow_enabled = not low and air == null
	sun.light_angular_distance = 1.5 if q >= HdLight.Quality.HIGH else 0.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if low else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if low != _low:
		_low = low
		pieces._materials.clear()
		if HdMapKeep.possible(): return      # finished pictures cost the same whatever is on them
		_look = null       # the plants are built again, with fewer leaves or more
		for name in _plants: _plants[name].queue_free()
		_plants.clear()
		_growing.clear()
		_grown_once = false
		_number = -1


static func on_map(feed: HdFeed) -> bool: return feed.scene == MAP and feed.lists.has("d3_camera")


func step(feed: HdFeed) -> void:
	var cam: PackedFloat32Array = feed.lists.get("d3_camera", PackedFloat32Array())
	if cam.size() < 32 or feed.lists.get("d3_batch", PackedInt32Array()).is_empty():
		can_show = false
		return
	if _look == null:
		_look = HdTheme.open(["base", "open_air"])
		_look.data.materials.leaf.merge({"light": "#86b83c", "mid": "#3f8a34", "dark": "#123c26"}, true)
		_shapes = HdShapes.new(_look)
	_last = _now if _now.size() == cam.size() and _place(_now).origin.distance_to(_place(cam).origin) < 60.0 else cam
	_now = cam
	var number := _number
	if number < 0 or feed.lists.d3_names != _names:
		_names = feed.lists.d3_names
		number = int((feed.lists.get("w_info", PackedInt32Array([0, 0, 0, 0])) as PackedInt32Array)[3])
		if _names.contains("\tw"): number = int(_names.get_slice("\tw", 1).left(1)) - 1   # the model says which map it is
	if number != _number and number >= 0 and number < 8:
		_number = number
		pieces.above_clouds = number == 6
		keep.forget()
		ends.forget()
		for name in _plants: _plants[name].queue_free()
		_plants.clear()
		_growing.clear()
		_grown_once = false
		_back.build(number, _look, _shapes)
	block.wiiu = wiiu != null
	block.step(feed, _shapes)
	if wiiu: _step_wiiu(feed)
	_step_people(feed)
	pieces.update(feed)
	if ends.waits: ends.update(pieces, feed, _number)
	keep.watch(self)
	can_show = _is_there()


func _is_there() -> bool:
	return wiiu.complete if wiiu and wiiu.shown == _number else (_number != 0 or _grown_once) and (wiiu == null or wiiu.shown == -2)


## The game has sent what the map is made from. Its first steps are still empty.
func is_told(feed: HdFeed) -> bool:
	return _number >= 0 and feed.lists.get("d3_camera", PackedFloat32Array()).size() >= 32 and not feed.lists.get("d3_batch", PackedInt32Array()).is_empty()


## The game waits while threads make the map: the same step once more.
func look_again(feed: HdFeed) -> void:
	if not is_told(feed): return
	if wiiu: _step_wiiu(feed)
	_step_people(feed)
	if pieces.again:                      # else the pieces of the other map would lie over the new one in its first picture
		pieces.update(feed)
		keep.watch(self)
	can_show = _is_there()


const WIIU := preload("../wii/wiiu_map.gd")
const PEOPLE := preload("../wii/players.gd")
var people: Node3D       # the players' figures out of the player's own files, on the usual map as in the levels
var figures: Node3D      # wii/actors.gd, which has read the models of the players
var _clean: Environment

## The style of the scenery has changed: the map out of the player's own Wii U files, or the usual one.
func choose_wiiu(on: bool) -> void:
	on = on and WIIU.possible()
	if on == (wiiu != null): return
	if on:
		wiiu = WIIU.new()
		wiiu.visible = false
		wiiu.pictures = pieces._pictures
		add_child(wiiu)
		if figures and "players" in figures:
			wiiu.players.library = figures.library
			wiiu.players.face_keys = figures.players.face_keys
			wiiu.players.clip_id = figures.players.clip_id
		return                           # the old map stays until the new one is there
	_lay_out(false)
	wiiu.queue_free()
	wiiu = null


func _step_wiiu(feed: HdFeed) -> void:
	wiiu.open(_number, feed)
	if wiiu.shown == _number: wiiu.step(feed)
	_lay_out(wiiu.shown == _number and wiiu.complete)
	if wiiu.visible: wiiu.before(feed)


## Before the pieces of the DS are taken: a player with a better figure leaves the list.
func _step_people(feed: HdFeed) -> void:
	if wiiu and wiiu.visible:
		if people: people.visible = false        # that map has its own
		return
	if people == null:
		if figures == null or not "players" in figures or figures.library == null or not (figures.library.available("wiiu") or figures.library.available("wii")): return
		people = PEOPLE.new()
		people.flat = false
		people.library = figures.library
		people.face_keys = figures.players.face_keys
		people.clip_id = figures.players.clip_id
		add_child(people)
	people.visible = true
	people.step_on_map(feed, pieces._pictures)


## Which of the two maps is seen.
func _lay_out(new: bool) -> void:
	if wiiu.visible == new: return
	wiiu.visible = new
	pieces.instead = wiiu.replaces if new else Callable()
	pieces.again = true
	_back.visible = not new
	keep.visible = not new
	ends.visible = not new
	for name in _plants: _plants[name].visible = not new
	other_air.emit()

signal other_air         # HdScene puts the air of the map into the picture again

func air_now() -> Environment:
	if wiiu == null or not wiiu.visible: return environment
	if _clean == null:
		_clean = Environment.new()
		_clean.background_mode = Environment.BG_COLOR
		_clean.background_color = Color("#2422b8")
		_clean.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_clean.ambient_light_color = Color.WHITE
		_clean.ambient_light_energy = 0.55
		_clean.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	return _clean


## Glow of the map, small. Without it the engine's own.
var air: HdAir
func choose_air(light: HdLight) -> void:
	if air != null: return
	environment.glow_enabled = not _low
	air = HdAir.make(null, environment, light.picture_size())
	if air == null: return
	environment.glow_enabled = false
	air.fitted.connect(func() -> void: if light._shown_air == air: light.lay_over(air))
	light.give_air(camera, air)


## Everything that stands has its light and its shadows in finished pictures: the sun only has to light the figures.
func settled(yes: bool) -> void:
	sun.shadow_enabled = not yes and HdLight._can_shadow()


## The game's list has other pieces than one step ago: what they are.
func _look_again(feed: HdFeed) -> void:
	if _number == 0: _grow(feed)   # only the first map has flat bushes, the others have trees of their own
	else: pieces.skip.clear()      # places in the list of the first map: another piece is there now, sometimes the ground
	pieces.rank.clear()
	var b: PackedInt32Array = feed.lists.d3_batch
	# The DS paints no translucent piece over another one with the same number: of such a row the first one lies on top. So a
	# bridge is not under the water that comes after it.
	var row := []
	for i in b.size() / HdFeed.Batch.SIZE + 1:
		var o := i * HdFeed.Batch.SIZE
		var soft := o < b.size() and b[o + HdFeed.Batch.KIND] == HdPieces.Kind.SOFT
		if not row.is_empty() and (o >= b.size() or soft and b[o + HdFeed.Batch.ID] != b[row[0] + HdFeed.Batch.ID]):
			row.reverse()
			for q: int in row: pieces.rank[q] = mini(pieces.rank.size() + 1, 120)
			row.clear()
		if soft: row.append(o)
	_find_unseen(feed.lists)
	ends.update(pieces, feed, _number)


# The DS paints a polygon number only once per pixel. The game lays plain sheets over the water that therefore never show:
# four corners, a tiny picture, and an earlier translucent piece with the same number everywhere around them.
func _find_unseen(l: Dictionary) -> void:
	pieces.unseen.clear()
	var b: PackedInt32Array = l.d3_batch
	var place: PackedByteArray = l.d3_place
	var before := []   # [number, box on the ground]
	var order := pieces.rank.keys()
	order.sort()       # as the game draws them
	for o: int in order:
		var box := Rect2()
		for v in b[o + HdFeed.Batch.VERTICES]:
			var p := Vector2(place.decode_float(b[o] + v * 12), place.decode_float(b[o] + v * 12 + 8))
			box = Rect2(p, Vector2.ZERO) if v == 0 else box.expand(p)
		var picture: ImageTexture = pieces._pictures.get(l.d3_tex[b[o + HdFeed.Batch.TEXTURE] * 3]) if b[o + HdFeed.Batch.TEXTURE] >= 0 else null
		if picture and picture.get_width() <= 8 and picture.get_height() <= 8:
			var plain := b[o + HdFeed.Batch.VERTICES] == 4
			for x in before:
				var under: Rect2 = x[1]
				if x[0] != b[o + HdFeed.Batch.ID]: continue
				# at the edge of the map the sheet is cut and has more corners: then it must be as large as the water itself (World 3: a little larger)
				if (under.grow(70.0).encloses(box) if plain else under.grow(70.0 if minf(box.size.x, box.size.y) > 200.0 else 1.0).encloses(box) and box.get_area() > under.get_area() * 0.95): pieces.unseen[o] = true
		before.append([b[o + HdFeed.Batch.ID], box])


static func _place(c: PackedFloat32Array) -> Transform3D:  # the view matrix, turned round: where the camera is
	return Transform3D(Vector3(c[0], c[1], c[2]), Vector3(c[4], c[5], c[6]), Vector3(c[8], c[9], c[10]), Vector3(c[12], c[13], c[14])).orthonormalized().affine_inverse()


func show_moment(_feed: HdFeed, t: float) -> void:
	if not can_show: return
	camera.transform = _place(_last).interpolate_with(_place(_now), t)
	camera.fov = rad_to_deg(2.0 * atan(1.0 / maxf(lerpf(_last[21], _now[21], t), 0.1)))
	pieces.show_map(t)
	block.show_moment(t)
	if wiiu and wiiu.visible: wiiu.show_moment(_feed, t)
	elif people: people.show_moment(_feed, t)


# ---------------------------------------------------------------- plants instead of flat pictures of trees

func _grow(feed: HdFeed) -> void:
	var l := feed.lists
	var b: PackedInt32Array = l.d3_batch
	var seen := {}
	pieces.skip.clear()
	for i in b.size() / HdFeed.Batch.SIZE:
		var o := i * HdFeed.Batch.SIZE
		var t := b[o + HdFeed.Batch.TEXTURE]
		if b[o + HdFeed.Batch.KIND] != HdPieces.Kind.CUTOUT or t < 0: continue
		var key: int = l.d3_tex[t * 3]
		if not pieces.trees.has(key):
			pieces.trees[key] = _is_leafy(pieces._pictures.get(key))
			if pieces.trees[key]: _leaf_pictures[key] = (pieces._pictures[key] as ImageTexture).get_image()
		if not pieces.trees[key]: continue
		var flat := PackedByteArray()      # faces that stay as they are: no trees, or not grown yet
		for tree: Array in _trees(l, b, o):
			var box: AABB = tree[0]
			var name := "%d_%s_%s" % [key, box.position.round(), box.size.round()]
			if not _green.has(name): _green[name] = _is_green(l, b, o, tree[1], _leaf_pictures[key])
			if not _green[name]:
				flat.append_array(tree[1])
				continue
			if maxf(box.size.x, box.size.z) < 4.0: continue
			seen[name] = true
			if _plants.has(name): _plants[name].visible = wiiu == null or not wiiu.visible
			else:
				flat.append_array(tree[1])
				_growing[name] = box
		pieces.skip[o] = flat
	if _grower < 0: _grow_one()
	for name in _plants.keys():
		if not seen.has(name): _plants[name].visible = false      # it will come back


## Bushes are made on a thread, all that are missing at once. Until then the flat picture is shown. The first ones are waited for, see step().
## Each by itself: the game's list only has what is in the picture, so a whole group was another one with every tree that came into view.
var _growing := {}     # name -> its box
var _green := {}       # name -> it is a tree, no fence and no flower
var _leaf_pictures := {}      # number of a picture with leaves -> its dots
var _grower := -1
var _grown_once := false

func _grow_one() -> void:
	if _growing.is_empty():
		_grown_once = true
		return
	var boxes := _growing.duplicate()
	var number := _number
	_grower = WorkerThreadPool.add_task(func() -> void:
		var nodes := {}
		for name in boxes: nodes[name] = _bush(boxes[name])
		_grown.call_deferred(nodes, number), true)      # true: before the shaders the engine makes. Its slow queue can be full of them for 15 s, and the picture waits for this.


func _grown(nodes: Dictionary, number: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_grower)
	_grower = -1
	for name in nodes:
		var node: Node3D = nodes[name]
		if number != _number or not _growing.has(name):
			node.free()
			continue
		_growing.erase(name)
		_plants[name] = node
		node.visible = wiiu == null or not wiiu.visible
		add_child(node)
		pieces.again = true
	_grow_one()


func _exit_tree() -> void:
	if _grower >= 0: WorkerThreadPool.wait_for_task_completion(_grower)


static func _is_leafy(picture: ImageTexture) -> bool:
	if picture == null: return false
	var img := picture.get_image()
	if img.get_height() < 16: return false
	var green := 0
	var all := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.a < 0.5: continue
			all += 1
			if c.g > c.r * 1.08 and c.g > c.b * 1.08: green += 1
	return all > 24 and green > all * 0.66


# The separate trees on the picture's faces: [[box, their faces as numbers of corners], ..]. Fences and flowers are on the same picture:
# they stay what they are (28 Dec: there stood bushes in their place).
static func _trees(l: Dictionary, b: PackedInt32Array, o: int) -> Array:
	var place: PackedByteArray = l.d3_place
	var index: PackedByteArray = l.d3_index
	var first := b[o + HdFeed.Batch.INDEX]
	var group := PackedInt32Array()
	for i in b[o + HdFeed.Batch.VERTICES]: group.append(i)
	var find := func(x: int) -> int:
		while group[x] != x: x = group[x]
		return x
	for i in b[o + HdFeed.Batch.INDICES] / 3:
		var a: int = find.call(index.decode_u16(first + i * 6))
		for k in [1, 2]: group[find.call(index.decode_u16(first + i * 6 + k * 2))] = a
	var out := {}
	for i in group.size():
		var at := b[o] + i * 12
		var p := Vector3(place.decode_float(at), place.decode_float(at + 4), place.decode_float(at + 8))
		var g: int = find.call(i)
		if out.has(g): out[g][0] = (out[g][0] as AABB).expand(p)
		else: out[g] = [AABB(p, Vector3.ZERO), PackedByteArray()]
	for i in b[o + HdFeed.Batch.INDICES] / 3:
		out[find.call(index.decode_u16(first + i * 6))][1] += index.slice(first + i * 6, first + i * 6 + 6)
	return out.values()


# At least half of the dots with colour on these faces are green.
static func _is_green(l: Dictionary, b: PackedInt32Array, o: int, faces: PackedByteArray, picture: Image) -> bool:
	var look: PackedByteArray = l.d3_look
	var wrap := Vector2i(b[o + HdFeed.Batch.WRAP_S], b[o + HdFeed.Batch.WRAP_T])
	var all := 0; var green := 0
	for i in faces.size() / 6:
		var uv: Array[Vector2] = []
		for k in 3:
			var at := b[o + HdFeed.Batch.LOOK] + faces.decode_u16(i * 6 + k * 2) * 24 + 4
			uv.append(Vector2(look.decode_float(at), look.decode_float(at + 4)))
		for p in 10:
			for q in 10 - p:
				var c := _dot(picture, uv[0] + (uv[1] - uv[0]) * ((p + 0.33) / 10.0) + (uv[2] - uv[0]) * ((q + 0.33) / 10.0), wrap)
				if c.a < 0.5: continue
				all += 1
				green += int(c.g > c.r * 1.08 and c.g > c.b * 1.08)
	return green * 2 >= all


# A real bush, as wide and as high as the flat tree in this box.
func _bush(box: AABB) -> Node3D:
	var w := maxf(box.size.x, box.size.z)
	var h := maxf(box.size.y, w * 0.5)
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var balls := []
	var r := minf(w * 0.30, h * 0.36)
	var seed := absf(foot.x * 3.7 + foot.z * 1.3)
	var n := clampi(int(w / r * 1.6), 4, 9)
	for i in n:
		var f := (i + 0.5) / n * 2.0 - 1.0
		balls.append([Vector3(f * (w * 0.5 - r * 0.8), r * 0.75 + (h - r * 1.7) * sqrt(maxf(0.0, 1.0 - f * f)) * (0.55 + 0.45 * fposmod(seed * (i + 1) * 0.37, 1.0)), (fposmod(seed + i * 0.61, 1.0) - 0.5) * r), r * (0.8 + 0.35 * fposmod(seed * 0.7 + i * 0.41, 1.0))])
	var low := _low and not HdMapKeep.possible()
	var node := _shapes.bush(balls, int(seed), "leaf", 1.0, 5.0 if low else 3.6, 0.12 if low else 0.22)
	node.position = foot
	return node

static func _dot(img: Image, uv: Vector2, wrap: Vector2i) -> Color:
	var out := Vector2i()
	for a in 2:
		var x := uv[a]
		if wrap[a] == 0: x = clampf(x, 0.0, 0.9999)
		else: x = fposmod(x, 1.0) if wrap[a] == 1 or int(floorf(x)) % 2 == 0 else 0.9999 - fposmod(x, 1.0)
		out[a] = clampi(int(x * img.get_size()[a]), 0, img.get_size()[a] - 1)
	return img.get_pixelv(out)


## Another map, or another game: nothing of the old one is kept.
func forget() -> void:
	for name in _plants: _plants[name].queue_free()
	_plants.clear()
	_growing.clear()
	_grown_once = false
	keep.forget()
	ends.forget()
	pieces.forget()
	pieces.trees.clear()
	pieces.skip.clear()
	_now = PackedFloat32Array()
	_number = -1
