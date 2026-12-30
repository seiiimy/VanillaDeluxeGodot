extends Node3D
## The red ? block with wings that flies about on the world map: the block of the levels (hd_stand_ins.gd) in place of the small DS model.
##   step(feed, shapes)      after every game step, before the pieces are read
##   show_moment(t)

const MODEL := 12                   # numbers per row of d3_model
const NAME := "pata_block"
const RIGHT_WING := 2               # its bone: it beats around z
const LEFT_OUT := 4                 # a kind that HdPieces leaves out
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


# A block of the level is made to be seen from the front. The camera of the map looks from above: the top has its picture, too.
func _make(shapes: HdShapes) -> Array:
	var node := Node3D.new()
	for turn: Basis in [Basis.IDENTITY, Basis(Vector3.RIGHT, -PI / 2), Basis(Vector3.UP, -PI / 2), Basis(Vector3.UP, PI / 2)]:
		var face := MeshInstance3D.new()
		face.mesh = shapes.mesh("question@red")
		face.basis = turn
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
