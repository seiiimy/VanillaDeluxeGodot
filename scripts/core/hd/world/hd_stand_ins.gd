extends Node3D
## Things the game has a model of, but one of a few flat pictures, although they belong to the level. Here they have its look. Called by hd_scene.gd like hd_doors.gd:
##   step(feed, world, better) -> void       after every game step, before the pieces are read. better: names somebody else draws
##   show_moment(feed, t)

const MODEL := 12                   # numbers per row of d3_model
const B := HdFeed.Batch
const FACE := 2                     # kind of the batches with the fronts of its blocks; its eyes and feet have another
const LEFT_OUT := 4                 # a kind that HdPieces leaves out
## The Blockhopper: two blocks one above the other that get up when somebody comes near. Until then nobody should tell it from the level. Its eyes
## and feet stay those of its model. The red ? block with wings, also after somebody has hit it. The seesaw. The red frames in the towers, the knob of a rope, the wheel of two platforms on one rope,
## the snowy branches that bend.
## name of the model -> which shape, how it hangs on the first bone (that one lies on its side in two of them, and is 16 times as large in others):
## turn, size, middle
const PARTS := {"new_body": ["question", -PI / 2, Vector3.ONE, Vector3.ZERO], "new_head": ["brick", -PI / 2, Vector3.ONE, Vector3(14, 0, 0)], "head1": ["brick", 0.0, Vector3(0.062364, 0.062364, 0.062364), Vector3(0, 8, 0)],
	"pata_block": ["question@red", 0.0, Vector3.ONE, Vector3.ZERO], "I_hatena_pata": ["question@red", 0.0, Vector3.ONE, Vector3.ZERO], "I_hatena_block": ["used@red", 0.0, Vector3.ONE, Vector3.ZERO],
	"seesaw_lift": ["seesaw", 0.0, Vector3(0.0625, 1, 1), Vector3.ZERO],
	"square_lift": ["frame_square", 0.0, Vector3.ONE, Vector3.ZERO], "rect_lift": ["frame_rect", 0.0, Vector3.ONE, Vector3.ZERO], "tri_lift": ["frame_tri", 0.0, Vector3.ONE, Vector3.ZERO],
	"rope_end": ["rope_end", 0.0, Vector3.ONE, Vector3.ZERO], "s_pulley": ["pulley", 0.0, Vector3.ONE, Vector3.ZERO],
	"I_mominoki_eda": ["fir_right", 0.0, Vector3.ONE, Vector3(-32, 0, 0)], "I_mominoki_eda2": ["fir_left", 0.0, Vector3.ONE, Vector3(32, 0, 0)],      # their bone is in the middle of the picture, ours begin at the trunk: they hung in the air (5-1, report of 31 Dec)
	"I_mominoki_yuki2": ["snow_lump", 0.0, Vector3.ONE, Vector3.ZERO], "I_mominoki_yuki3": ["snow_heap", 0.0, Vector3.ONE, Vector3.ZERO]}
const WHOLE := ["pata_block", "I_hatena_pata", "I_hatena_block", "seesaw_lift", "square_lift", "rect_lift", "tri_lift", "rope_end", "s_pulley",
	"I_mominoki_eda", "I_mominoki_eda2", "I_mominoki_yuki2", "I_mominoki_yuki3"]     # nothing of these stays
const ALONE := ["seesaw", "frame_square", "frame_rect", "frame_tri", "rope_end", "pulley", "fir_right", "fir_left", "snow_lump", "snow_heap"]      # shapes that are whole by themselves, no blocks
const NEAR := ["new_body", "pata", "I_hatena_block", "seesaw", "square_lift", "rect_lift", "tri_lift", "rope_end", "s_pulley", "mominoki"]     # one of these in the list of the models: look closer
const WINGS := {"pata_block": 2}    # which bone is its right wing: it beats around z

var _many := {}                     # in this step: object and name -> how many of them were there already. The tall Blockhopper has two bricks
var _nodes := {}                    # object, name and which of them -> [node, now, last, step, seen, turn]
var _of: HdWorld


func step(feed: HdFeed, world: HdWorld, better: Callable) -> void:
	if world != _of:
		_of = world
		for n: Array in _nodes.values(): n[0].queue_free()
		_nodes.clear()
	for n: Array in _nodes.values(): n[4] = false
	_many.clear()
	var names := String(feed.lists.get("d3_names", ""))
	var m: PackedInt32Array = feed.lists.get("d3_model", PackedInt32Array())
	if world and world.things and not m.is_empty() and NEAR.any(func(n: String) -> bool: return names.contains(n)):
		var list := names.split("\n")
		var rows := {}
		for i in mini(m.size() / MODEL, list.size()):
			var n := list[i].get_slice("\t", 0)
			if PARTS.has(n) and not better.call(n):
				_show(feed, n, i, m)
				rows[i] = n
		var b: PackedInt32Array = feed.lists.d3_batch
		for o in range(0, b.size(), B.SIZE):
			if not rows.has(b[o + B.MODEL]): continue
			if b[o + B.KIND] == FACE or rows[b[o + B.MODEL]] in WHOLE: b[o + B.KIND] = LEFT_OUT
			else: _without_sides(feed.lists, b, o, m[b[o + B.MODEL] * MODEL + 6] * 24)
		feed.lists.d3_batch = b
	for k in _nodes.keys():
		var n: Array = _nodes[k]
		n[0].visible = n[4]
		if not n[4] and feed.step - n[3] > 300:
			n[0].queue_free()
			_nodes.erase(k)


# The sides of the block are in one batch with the eyes and feet: their triangles shrink to a point.
func _without_sides(l: Dictionary, b: PackedInt32Array, o: int, bone: int) -> void:
	var place: PackedByteArray = l.d3_place
	var index: PackedByteArray = l.d3_index
	var to_block := HdDoors._bone(l.d3_bone_f, bone, Vector3.ZERO).affine_inverse()
	var on := PackedByteArray()
	for i in b[o + B.VERTICES]:
		var at := b[o + B.PLACE] + i * 12
		var p := (to_block * Vector3(place.decode_float(at), place.decode_float(at + 4), place.decode_float(at + 8))).abs()
		on.append(int(minf(p.x, minf(p.y, p.z)) > 7.8 and maxf(p.x, maxf(p.y, p.z)) < 8.2))       # one of its eight corners
	for i in range(b[o + B.INDEX], b[o + B.INDEX] + b[o + B.INDICES] * 2, 6):
		var first := index.decode_u16(i)
		if on[first] and on[index.decode_u16(i + 2)] and on[index.decode_u16(i + 4)]:
			index.encode_u16(i + 2, first)
			index.encode_u16(i + 4, first)
	l.d3_index = index


func _show(feed: HdFeed, name: String, row: int, m: PackedInt32Array) -> void:
	var f: PackedFloat32Array = feed.lists.d3_bone_f
	var part: Array = PARTS[name]
	var o := m[row * MODEL + 6] * 24
	var at := Transform3D(Basis(Vector3.BACK, part[1]).scaled(part[2]), (part[3] as Vector3) * (part[2] as Vector3))
	var now := HdDoors._bone(f, o, feed.piece_offset(false)) * at
	var last := HdDoors._bone(f, o + 12, feed.piece_offset(true)) * at
	now.origin.z = 0.0                        # in the row of the blocks around it
	last.origin.z = 0.0
	var k := [m[row * MODEL + 2], name, 0]
	k[2] = _many.get([k[0], name], 0)
	_many[[k[0], name]] = int(k[2]) + 1
	if not _nodes.has(k):
		_nodes[k] = [_block(part[0]), now, last, 0, true]
		add_child(_nodes[k][0])
		if WINGS.has(name):
			var wings := FeatherWings.new()
			wings.name = "wings"
			wings.position = Vector3(0, 3.0, -4.5)
			wings.scale = Vector3.ONE * 1.5
			wings.rotation.x = 0.5                # seen a little from above: level with the eye they were two thin lines
			_nodes[k][0].add_child(wings)
	if WINGS.has(name):
		var w := f[o + int(WINGS[name]) * 24 + 1]
		_nodes[k][0].get_node("wings").beat(atan2(w, f[o + int(WINGS[name]) * 24]))
	var n: Array = _nodes[k]
	n[1] = now
	n[2] = now if m[row * MODEL + 5] != 0 else last
	n[3] = feed.step
	n[4] = true


# Awake it turns, and then its sides can be seen: they look like its front. A block of the level is only made to be seen from the front, and
# in some styles it is only a picture where its front would be.
func _block(shape: String) -> Node3D:
	var out := Node3D.new()
	if shape in ALONE:
		out.add_child(_of.things._one(shape))
		(out.get_child(0) as MeshInstance3D).layers = HdLight.SCENERY
		return out
	if shape in ["question@red", "used@red"]:   # with the blocks of the player's Wii U levels around it, painted red (reports of 30 Dec)
		var picture = MapBlock._wiiu_picture(shape == "used@red") if _of.get_script() == MapBlock.StyleN else null
		if picture:
			MapBlock.cube(out, picture)
			return out
	for turn: float in [0.0, -PI / 2, PI / 2]:
		var face: MeshInstance3D = _of.things._one(shape)
		face.layers = HdLight.SCENERY         # the light of the blocks around it
		out.add_child(face)
		var deep := face.mesh.get_aabb().size.z
		if turn != 0.0:
			face.basis = Basis(Vector3.UP, turn) * Basis.from_scale(Vector3.ONE if deep < 6.0 else Vector3(0.88, 0.99, maxf(1.0, 16.6 / deep)))
	return out


func show_moment(_feed: HdFeed, t: float) -> void:
	for n: Array in _nodes.values():
		if not n[4]: continue
		n[0].transform = n[2].interpolate_with(n[1], t)
		var turned := absf(n[0].transform.basis.x.normalized().z)
		if n[0].get_child_count() > 2:
			for i in [1, 2]: if n[0].get_child(i) is MeshInstance3D: n[0].get_child(i).visible = turned > 0.05


const HdDoors := preload("hd_doors.gd")
const MapBlock := preload("../render/hd_map_block.gd")
const FeatherWings := preload("../wii/feather_wings.gd")
