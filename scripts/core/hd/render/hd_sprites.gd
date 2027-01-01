class_name HdSprites
extends Node3D
## Things the DS draws as small flat pictures. LAST FALLBACK, for what has no 3D model yet: the picture stands upright in
## the scene, with a smooth outline, light and a shadow. `used` lists what was drawn like this, so it can be replaced.
## Counters and menus (sprites that belong to the screen) are left to the HUD.

enum Col { ID, OBJECT, KIND, PART, FLAGS, X, Y, LAST_X, LAST_Y, W, H, BOX_W, BOX_H, PRIORITY, PALETTE, ALPHA, TILE, PA, PB, PC, PD, SLOT, PIXELS,
	POWER, SIZE }       # POWER: what a flower of the Deluxe mode is, 1 to 3
enum Flag { SCREEN = 1, NEW = 2, JUMP = 4, AFFINE = 8, HFLIP = 16, VFLIP = 32, BLEND = 64, WINDOW = 128, PLAYER_FIRE = 256, POINTS = 512 }      # POINTS: times figure + 1, of somebody who plays with others

const SHADER := preload("shaders/hd_sprite.gdshader")
const Packs := preload("../wii/packs.gd")
const FRONT := 8.0              # before the DS models
const LAYER := 0.02
const POINTS := 0x145           # numbers for points: before everything, also before a Star Coin that turns
const SHEET := "/obj/I_score_l_ncg.bin"      # their pictures, 16 x 16 each, in this order
const NUMBERS := ["100", "200", "400", "800", "1000", "2000", "4000", "8000", "", "", "10"]
const ONE_UP := 32              # its first piece of 8 x 8 on that sheet: 32 x 16
## Shape of the numbers over red coins (as in _alike) -> which one
const RED := {"97bda057668c": "1", "dd1d262a5c6a": "2", "cd414c05ceb8": "3", "a43fc2b382bb": "4", "ab0bfc2f6723": "5", "748be5005b8d": "6", "8520d9c5e128": "7", "6b8e5ac97148": "8"}
const LETTERS := "res://scripts/ui/fonts/menu.ttf"

var hidden_objects := {}
var used := {}                  # object class -> how often
var _pictures := {}             # key -> ShaderMaterial
var _said := {}                 # key -> [the number on it, its middle in the picture]: sharp letters instead of the picture
var _known := {}                # which dots of a picture have the same colour -> its number
var _labels: Array[Label3D] = []
var _label_at := PackedInt32Array()   # number of the sprite in use, per label in use
var _pool: Array[MeshInstance3D] = []
var _places := PackedVector3Array()   # now and last, two per sprite in use
var _owners := PackedInt32Array()     # object id per sprite in use, 0 = not known
var _quad := QuadMesh.new()


## New pictures of the lists. HdScene calls it with every step.
func receive(l: Dictionary) -> void:
	var s: PackedInt32Array = l.get("w_sprite", PackedInt32Array())
	var key: PackedInt64Array = l.get("w_sprite_key", PackedInt64Array())
	for i in key.size():
		var o := i * Col.SIZE
		if s[o + Col.PIXELS] >= 0:
			_take_picture(key[i], s[o + Col.W], s[o + Col.H], s[o + Col.PIXELS], l.w_sprite_pixels)


func update(feed: HdFeed) -> void:
	var s: PackedInt32Array = feed.lists.get("w_sprite", PackedInt32Array())
	var key: PackedInt64Array = feed.lists.get("w_sprite_key", PackedInt64Array())
	_places.clear()
	_owners.clear()
	_label_at.clear()
	var n := 0
	for i in key.size():
		var o := i * Col.SIZE
		var flags := s[o + Col.FLAGS]
		if flags & (Flag.SCREEN | Flag.WINDOW) or hidden_objects.has(s[o + Col.OBJECT]) and s[o + Col.OBJECT] != 0 or not _pictures.has(key[i]):
			continue
		if n == _pool.size():
			var m := MeshInstance3D.new()
			m.mesh = _quad
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			_pool.append(m)
		var node := _pool[n]
		node.material_override = _pictures[key[i]]
		node.visible = not _said.has(key[i])
		if _said.has(key[i]): _write(_said[key[i]][0], n, _said[key[i]][1], flags / Flag.POINTS & 7)
		var w := s[o + Col.W]
		var h := s[o + Col.H]
		var basis := Basis.from_scale(Vector3(-w if flags & Flag.HFLIP else w, -h if flags & Flag.VFLIP else h, 1.0))
		if flags & Flag.AFFINE:
			# The DS matrix goes from the screen to the picture, so the picture needs its inverse. y points down there.
			var m2 := Transform2D(Vector2(s[o + Col.PA], s[o + Col.PC]) / 256.0, Vector2(s[o + Col.PB], s[o + Col.PD]) / 256.0, Vector2.ZERO)
			if absf(m2.determinant()) > 0.0001:
				m2 = m2.affine_inverse()
				basis = Basis(Vector3(m2.x.x, -m2.x.y, 0.0) * w, Vector3(-m2.y.x, m2.y.y, 0.0) * h, Vector3.BACK)
		# Sizes are those on the DS screen. When the camera steps back the game has made the picture smaller, and our camera does it again
		node.basis = basis.scaled(Vector3(feed.zoom, feed.zoom, 1.0))
		var middle := Vector2(s[o + Col.BOX_W], s[o + Col.BOX_H]) * 0.5
		var now := Vector2(s[o + Col.X], s[o + Col.Y]) / 4096.0 + middle * feed.zoom
		var last := Vector2(s[o + Col.LAST_X], s[o + Col.LAST_Y]) / 4096.0 + middle * feed.last_zoom
		if not feed.has_level_lists:   # positions on the screen: put them into the level
			now += feed.camera
			last += feed.last_camera
		var z := FRONT - float(i) * LAYER + (14.0 if s[o + Col.KIND] == POINTS or _said.has(key[i]) else 0.0)
		_places.append(Vector3(now.x, -now.y, z))
		_places.append(Vector3(last.x, -last.y, z))
		_owners.append(s[o + Col.OBJECT])
		var kind := s[o + Col.KIND]
		used[kind] = used.get(kind, 0) + 1
		n += 1
	for i in range(n, _pool.size()):
		_pool[i].visible = false
	for i in range(_label_at.size(), _labels.size()):
		_labels[i].visible = false


## Pictures that touch each other belong to one thing. One Rect2 per thing, y up, for the shadows on the ground.
func boxes(last: bool) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i in _places.size() / 2:
		var p := _places[i * 2 + int(last)]
		var half := Vector2(absf(_pool[i].basis.x.x) + absf(_pool[i].basis.y.x), absf(_pool[i].basis.x.y) + absf(_pool[i].basis.y.y)) * 0.5
		var r := Rect2(Vector2(p.x, p.y) - half, half * 2.0)
		var joined := false
		for k in out.size():
			if out[k].grow(0.5).intersects(r):
				out[k] = out[k].merge(r)
				joined = true
				break
		if not joined:
			out.append(r)
	return out


func show_moment(feed: HdFeed, t: float) -> void:
	for i in _places.size() / 2:
		var p := _places[i * 2 + 1].lerp(_places[i * 2], t)
		if not feed.moves.is_empty():
			var now := _places[i * 2]
			var half := Vector2(absf(_pool[i].basis.x.x) + absf(_pool[i].basis.y.x), absf(_pool[i].basis.x.y) + absf(_pool[i].basis.y.y)) * 0.5
			p += feed.move_of(_owners[i], Rect2(Vector2(now.x, now.y) - half, half * 2.0))
		_pool[i].position = p
	for i in _label_at.size():
		_labels[i].position = _pool[_label_at[i]].position + _labels[i].get_meta("middle")


# A number of points in letters that are sharp at any size: white up to 800, golden from 1000 on, with a dark edge as on the DS.
const WHOSE := [Color8(255, 120, 110), Color8(120, 230, 110), Color8(255, 226, 90), Color8(120, 190, 255)]      # as their name tags: Mario, Luigi, the Toads
func _write(what: String, sprite: int, middle: Vector3, whose := 0) -> void:
	var i := _label_at.size()
	if i == _labels.size():
		var l := Label3D.new()
		l.font = load(LETTERS)
		l.font_size = 96
		l.pixel_size = 10.5 / 96.0
		l.outline_size = 26
		l.outline_modulate = Color8(22, 20, 32)
		l.no_depth_test = true
		l.render_priority = 3
		l.outline_render_priority = 2
		l.shaded = false
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(l)
		_labels.append(l)
	var l := _labels[i]
	l.text = what
	l.set_meta("middle", middle)
	l.modulate = Color8(120, 236, 96) if what == "1UP" else Color8(255, 92, 72) if what.length() == 1 else Color8(255, 222, 74) if what.length() > 3 else Color.WHITE
	if whose > 0: l.modulate = WHOSE[clampi(whose - 1, 0, 3)]
	l.pixel_size = (13.0 if what == "1UP" or what.length() == 1 else 10.5) / 96.0
	l.visible = true
	_label_at.append(sprite)


# The game's own sheet says which number a picture shows, whatever its colours are: dots that are alike there are alike here.
func _number_on(image: Image) -> String:
	if image.get_size() != Vector2i(16, 16) and image.get_size() != Vector2i(32, 16): return ""
	if _known.is_empty():
		_known[""] = ""
		var raw := RomStore.get_file(SHEET)
		raw = Packs.unpack(raw)
		for n in NUMBERS.size():
			if NUMBERS[n] == "" or raw.size() < (n + 1) * 128: continue
			var dots := []
			for y in 16:
				for x in 16:
					var at := n * 128 + (y / 8 * 2 + x / 8) * 32 + y % 8 * 4 + x % 8 / 2
					dots.append(raw[at] >> 4 if x & 1 else raw[at] & 15)
			_known[_alike(dots)] = NUMBERS[n]
		var up := []
		for y in 16:
			for x in 32:
				var at := (ONE_UP + y / 8 * 4 + x / 8) * 32 + y % 8 * 4 + x % 8 / 2
				if at < raw.size(): up.append(raw[at] >> 4 if x & 1 else raw[at] & 15)
		_known[_alike(up)] = "1UP"
	var dots := []
	for y in 16:
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			dots.append(c.to_rgba32() if c.a > 0.5 else 0)
	var shape := _alike(dots)
	return _known.get(shape, RED.get(shape.md5_text().left(12), ""))


static func _alike(dots: Array) -> String:
	var names := {0: "."}
	var out := ""
	for d in dots:
		if not names.has(d): names[d] = char(64 + names.size())
		out += names[d]
	return out


func _take_picture(key: int, w: int, h: int, at: int, all: PackedByteArray) -> void:
	var image := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, all.slice(at, at + w * h * 4))
	var number := _number_on(image)               # the pole of the goal shows some, too
	if number != "":
		var used_part := Rect2(image.get_used_rect())
		_said[key] = [number, Vector3(used_part.get_center().x - w * 0.5, h * 0.5 - used_part.get_center().y, 0.0)]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("picture", ImageTexture.create_from_image(image))
	_pictures[key] = m
