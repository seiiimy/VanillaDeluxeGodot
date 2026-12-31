extends Node3D
## The red ? block with wings that flies about on the world map: the block of the levels (hd_stand_ins.gd) in place of the small DS model.
##   step(feed, shapes)      after every game step, before the pieces are read
##   show_moment(t)

const MODEL := 12                   # numbers per row of d3_model
const NAME := "pata_block"
const RIGHT_WING := 2               # its bone: it beats around z
const LEFT_OUT := 4                 # a kind that HdPieces leaves out
const StyleN := preload("../world/style_N_wiiu.gd")
var wiiu := false                   # the map out of the player's Wii U files
var _blocks := []                   # [node, wings, now, last], in the order of the list


func step(feed: HdFeed, shapes: HdShapes) -> void:
	var names := String(feed.lists.get("d3_names", ""))
	var used := 0
	if names.contains(NAME):
		var m: PackedInt32Array = feed.lists.get("d3_model", PackedInt32Array())
		var f: PackedFloat32Array = feed.lists.get("d3_bone_f", PackedFloat32Array())
		var list := names.split("\n")
		var rows := {}
		for i in mini(m.size() / MODEL, list.size()):
			if list[i].get_slice("\t", 0) != NAME: continue
			var o := m[i * MODEL + 6] * 24
			if f.size() < o + (RIGHT_WING + 1) * 24: continue
			if used == _blocks.size(): _blocks.append(_make(shapes))
			var b: Array = _blocks[used]
			var new: bool = not b[0].visible or m[i * MODEL + 5] != 0
			b[2] = HdDoors._bone(f, o, Vector3.ZERO)
			b[3] = b[2] if new else HdDoors._bone(f, o + 12, Vector3.ZERO)
			b[1].beat(atan2(f[o + RIGHT_WING * 24 + 1], f[o + RIGHT_WING * 24]))
			b[0].visible = true
			rows[i] = true
			used += 1
		var pieces: PackedInt32Array = feed.lists.d3_batch
		for o in range(0, pieces.size(), HdFeed.Batch.SIZE):
			if rows.has(pieces[o + HdFeed.Batch.MODEL]): pieces[o + HdFeed.Batch.KIND] = LEFT_OUT
		feed.lists.d3_batch = pieces
	for i in range(used, _blocks.size()): _blocks[i][0].visible = false


func show_moment(t: float) -> void:
	for b: Array in _blocks:
		if b[0].visible: b[0].transform = (b[3] as Transform3D).interpolate_with(b[2], t)


static var _red := {}

## The ? block of the player's Wii U levels in red. Its material in the levels presses everything into one plane, so here it lies on a cube.
static func _wiiu_picture(used := false) -> ImageTexture:
	if _red.has(used): return _red[used]
	var tiles = StyleN.Ground.of(StyleN.root(), "1-1", 1)
	if tiles == null or tiles.texture(0) == null: return null
	var all: Image = tiles.texture(0).get_image()
	if all == null or all.is_compressed() and all.decompress() != OK: return null
	var spot: Rect2 = tiles.spot(50 if used else 49)
	var img := all.get_region(Rect2i(Rect2(spot.position * Vector2(all.get_size()), spot.size * Vector2(all.get_size()))))
	img.clear_mipmaps(); img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			# its cut corners were light spots where two sides of the block meet (report of 30 Dec)
			img.set_pixel(x, y, Color("#5c0a08").lerp(reddened(Color(c, 1.0)), c.a))
	img.generate_mipmaps()
	_red[used] = ImageTexture.create_from_image(img)
	return _red[used]


static func reddened(c: Color) -> Color:
	var gold := c.s > 0.3 and c.h > 0.04 and c.h < 0.2
	return Color.from_hsv(0.005, minf(c.s * 1.02, 0.95), c.v * 0.93, 1.0) if gold else Color(c, 1.0)


static var SIDES: Array[Basis] = [Basis.IDENTITY, Basis(Vector3.RIGHT, -PI / 2), Basis(Vector3.UP, -PI / 2), Basis(Vector3.UP, PI / 2)]

## Front, top and both sides with this picture, 16 wide.
static func cube(node: Node3D, picture: Texture2D) -> void:
	for turn: Basis in SIDES:
		var face := MeshInstance3D.new()
		face.basis = turn
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var quad := QuadMesh.new(); quad.size = Vector2(16, 16); quad.center_offset = Vector3(0, 0, 8)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_texture = picture
		m.albedo_color = Color.WHITE * (1.0 if turn.z.y > 0.5 else 0.88 if turn.z.z > 0.5 else 0.7); m.albedo_color.a = 1.0
		quad.material = m
		face.mesh = quad
		node.add_child(face)


# A block of the level is made to be seen from the front. The camera of the map looks from above: the top has its picture, too.
func _make(shapes: HdShapes) -> Array:
	var node := Node3D.new()
	var picture := _wiiu_picture() if wiiu else null
	if picture: cube(node, picture)
	else:
		for turn: Basis in SIDES:
			var face := MeshInstance3D.new()
			face.basis = turn
			face.mesh = shapes.mesh("question@red")
			node.add_child(face)
	var wings := FeatherWings.new()
	wings.position = Vector3(0, 3.0, -4.5)
	wings.scale = Vector3.ONE * 1.5
	node.add_child(wings)
	node.visible = false
	add_child(node)
	return [node, wings, Transform3D.IDENTITY, Transform3D.IDENTITY]


const HdDoors := preload("../world/hd_doors.gd")
const FeatherWings := preload("../wii/feather_wings.gd")
