extends SceneTree
## godot --headless --audio-driver Dummy --path . --script res://tools/check_castle_bridge.gd
## Check the two castle tilesets and the bridge's disappearing segments without rendering.

var failures := 0
var checks := 0
var props


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


func _geometry(mesh: ArrayMesh, label: String) -> void:
	var box := mesh.get_aabb()
	_check(is_equal_approx(box.size.x, 16.0) and is_equal_approx(box.end.y, 8.0), label + " tile alignment")
	var surface := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = surface[Mesh.ARRAY_COLOR]
	var links := 0
	var rivets := 0
	for i in points.size():
		var p := points[i]
		var half := 1 if p.x < 0.0 else 2
		if colours[i].to_html(false) == "e2521a" and p.y > 0.0: links |= half
		if colours[i].to_html(false) == "9c2408" and p.z > 8.2 and absf(absf(p.x) - 4.0) < 2.0: rivets |= half
	_check(links == 3, label + " red links")
	_check(rivets == 3, label + " dark raised rivets")


func _room(room: String, style: String) -> void:
	var label := room + " " + style
	var world = load("res://scripts/core/hd/world/hd_world.gd").new()
	world.course = HdCourse.new()
	world.course.tileset = room
	world.course.behaviour[352] = 1
	world.look = world.theme(style)
	world._others = props.not_ground(world.course.behaviour, room, world.look)
	_check(not world.is_ground(352) and world.is_ground(353), label + " ground exclusion")
	var shapes = load("res://scripts/core/hd/world/style_N_wiiu.gd").Shapes.new(world.look) if style == "N_wiiu" else HdShapes.new(world.look)
	var left := Vector2i(24, 15)
	var right := left + Vector2i.RIGHT
	world.course.cells = {left: 352, right: 352}
	world.things = HdThings.new()
	world.add_child(world.things)
	world.things.build(world.course.cells, world.look, shapes)
	_check(world.things._nodes.has("bridge"), label + " missing bridge mesh")
	if world.things._nodes.has("bridge"):
		var pieces: MultiMesh = world.things._nodes.bridge.multimesh
		_geometry(pieces.mesh, label)
		_check(pieces.instance_count == 2, label + " starting span")
		world.set_tile(left, 0)
		await process_frame
		_check(pieces.instance_count == 1 and world.things._cells.has(right), label + " remaining span")
		world.set_tile(right, 0)
		await process_frame
		_check(pieces.instance_count == 0, label + " bridge did not disappear")
	world.free()


func _run() -> void:
	props = load("res://scripts/core/hd/world/hd_props.gd") # Requires the RomStore autoload.
	for style in ["golden", "N_wiiu"]:
		for room in ["yakata_boss", "koopa_boss"]:
			await _room(room, style)
		var plain := HdTheme.open(["base", "yakata"], style)
		_check(not props.not_ground({}, "yakata", plain).has(352), style + " affected a regular castle")
	print("Castle bridge: %d checks, %d failures" % [checks, failures])
	quit(1 if failures or checks != 34 else 0)
