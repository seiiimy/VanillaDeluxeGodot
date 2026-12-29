extends Node3D
## Deluxe mode: a block of ice around everything that is frozen (list "deluxe" of the core, see core/deluxe/deluxe.h). With the player's own
## Wii U files it is the block of that game, and its pieces when it breaks. Else one of our own.

const PLAYER := 0
const ITEM := 1
const FROZEN := 2
const TALL := {0x55: 12.0, 0x5e: 28.0, 0x5f: 28.0, 0x60: 26.0, 0x65: 26.0, 0x44: 30.0, 0x58: 30.0, 0x59: 30.0, 0x91: 24.0}   # height of a thing by its kind, else 18
const ROW := 36                   # numbers per object of w_object: 0 id, 1 kind, 5 x, 6 y down

var _blocks := {}                 # object id -> MeshInstance3D
var _places := {}                 # object id -> [last, now, steps left]
var _ice: Material
var library: RefCounted           # library.gd, set by actors.gd
var _own := []                    # materials of the Wii U ice: [back, front], empty until they are made
var _pieces := []                 # [node, place, speed, turn per step, steps left]
var _turn := 0

const Ice := preload("shaders/own_ice.gdshader")
const WALL := 3.0                 # so much larger than the thing the ice is, all around
const PIECES := 9
const FALL := 0.28
const LIVES := 34                 # steps until a piece is gone


const ON_MAP := 5         # figure of the world map -> form + 256 * suit
static func rows(lists: Dictionary, what: int) -> Dictionary:
	var out := {}
	var l: PackedInt32Array = lists.get("deluxe", PackedInt32Array())
	for i in range(0, l.size() - 2, 3):
		if l[i] == what: out[l[i + 1]] = l[i + 2]
	return out


func step(feed) -> void:
	var now := rows(feed.lists, FROZEN)
	if feed.lists.get("deluxe", PackedInt32Array()).size() and library and library.available("wiiu"):      # read before the first ball flies
		for n: String in KINDS: library.prepare(n)
		for n: String in SHARDS: library.prepare(n)
		for n: String in KINDS: _get_ready(n)
	var turn := int(feed.lists.get("state", PackedInt32Array([_turn + 1]))[0])
	for i in clampi(turn - _turn, 0, 8): _fall()
	_turn = turn
	for id in _blocks.keys():
		if not now.has(id):
			_break(_blocks[id])
			_blocks[id].queue_free()
			_blocks.erase(id); _places.erase(id)
	if now.is_empty(): return
	var o: PackedInt32Array = feed.lists.get("w_object", PackedInt32Array())
	for i in range(0, o.size(), ROW):
		var id := o[i]
		if not now.has(id): continue
		var at := Vector3(o[i + 5], -o[i + 6], 0.0) / 4096.0
		if _blocks.has(id) and _blocks[id].has_meta("glass") and _ready_made(_kind(_blocks[id].get_meta("tall"))):      # the model came later than the ice
			_blocks[id].queue_free(); _blocks.erase(id)
		if not _blocks.has(id): _blocks[id] = _block(TALL.get(o[i + 1], 18.0))
		_places[id] = [_places[id][1] if _places.has(id) else at, at, now[id]]


func show_moment(t: float) -> void:
	for id in _blocks:
		if not _places.has(id): continue
		var p: Array = _places[id]
		var shake := sin(p[2] * 2.1) * 0.7 if p[2] < 60 else 0.0       # it trembles before it breaks open
		_blocks[id].position = p[0].lerp(p[1], t) + Vector3(shake, _blocks[id].get_meta("tall") * 0.5, 2.0)


const KINDS: Array[String] = ["x:ice_low", "x:ice_tall"]
const SHARDS: Array[String] = ["x:ice_piece1", "x:ice_piece2", "x:ice_piece3"]

var _spare := {}                  # kind -> [character, steps it has been there]: it lies behind the camera until it is needed, so that nothing has to be built in the middle of a jump

static func _kind(tall: float) -> String:
	return KINDS[1] if tall >= 24.0 else KINDS[0]


func _ready_made(kind: String) -> bool:
	return _spare.has(kind) and _spare[kind][1] > 8


func _get_ready(kind: String) -> void:
	if _spare.has(kind):
		_spare[kind][1] += 1
		return
	if not library.is_ready(kind) or library.source_of(kind) != "wiiu": return      # ice out of other files: ours. Asked before one is made, else there were two more in every step
	var c = library.character(kind)
	if c == null: return
	_dress(c)
	c.position = library.BEHIND
	add_child(c)
	_spare[kind] = [c, 0]


func _block(tall: float) -> Node3D:
	var kind := _kind(tall)
	if not _ready_made(kind): return _glass(tall)
	var c: Node3D = _spare[kind][0]
	_spare.erase(kind)
	var box: AABB = c.view.mesh.get_aabb()
	var wide := maxf(18.0, tall * 0.8) + WALL
	c.scale = Vector3(wide / maxf(box.size.x, 0.01), (tall + WALL) / maxf(box.size.y, 0.01), wide / maxf(box.size.x, 0.01))
	c.view.position = -box.get_center()
	c.set_meta("tall", tall); c.set_meta("wide", wide)
	return c


# Its own colours: the files only have how bright each facet is.
func _dress(c: Node3D) -> void:
	for i in c.model.data.surfaces.size():
		var m: Dictionary = c.model.data.materials[c.model.data.surfaces[i].material]
		var inner: bool = String(m.name).ends_with("inside")
		var key := 0 if inner else 1
		while _own.size() < 2: _own.append(null)
		if _own[key] == null:
			var own := ShaderMaterial.new()
			own.shader = Ice
			own.set_shader_parameter("facets", c.model.texture(m.textures[1].name))
			own.set_shader_parameter("gloss", c.model.texture(m.textures[0].name))
			own.set_shader_parameter("inner", float(inner))
			own.render_priority = 1 if inner else 2
			_own[key] = own
		c.view.set_surface_override_material(i, _own[key])


# The block breaks: its pieces fly apart and fall.
func _break(block: Node3D) -> void:
	if not block.has_meta("wide") or SHARDS.any(func(n: String) -> bool: return not library.is_ready(n) or library.source_of(n) != "wiiu"): return
	var tall: float = block.get_meta("tall"); var wide: float = block.get_meta("wide")
	for i in PIECES:
		var c = library.character(SHARDS[i % SHARDS.size()])
		if c == null: return
		_dress(c)
		var a := TAU * (i + 0.35 * sin(i * 7.0)) / PIECES
		var at := block.position + Vector3(cos(a) * wide * 0.3, sin(a) * tall * 0.3, 4.0)
		var long: float = c.view.mesh.get_aabb().get_longest_axis_size()
		c.scale = Vector3.ONE * (5.0 + 3.0 * absf(sin(i * 3.7))) / maxf(long, 0.01)
		c.position = at
		add_child(c)
		_pieces.append([c, at, Vector3(cos(a) * 1.5, 1.6 + sin(a) * 1.3, 0.15), Vector3(0.21 + i * 0.02, 0.17, 0.13), LIVES])


func _fall() -> void:
	for k in range(_pieces.size() - 1, -1, -1):
		var p: Array = _pieces[k]
		p[4] -= 1
		if p[4] <= 0:
			p[0].queue_free()
			_pieces.remove_at(k)
			continue
		p[2].y -= FALL; p[1] += p[2]
		var n: Node3D = p[0]
		n.position = p[1]
		n.rotation += p[3]
		n.visible = p[4] > 10 or p[4] % 2 == 0


func _glass(tall: float) -> MeshInstance3D:
	if _ice == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.85, 1.0, 0.45)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.08; m.metallic_specular = 0.9
		m.rim_enabled = true; m.rim = 1.0; m.rim_tint = 0.2
		m.emission_enabled = true; m.emission = Color(0.25, 0.5, 0.7); m.emission_energy_multiplier = 0.35
		_ice = m
	var n := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(maxf(18.0, tall * 0.8), tall + 2.0, 16.0)
	n.mesh = b; n.material_override = _ice
	n.set_meta("tall", tall); n.set_meta("glass", true)
	add_child(n)
	return n
