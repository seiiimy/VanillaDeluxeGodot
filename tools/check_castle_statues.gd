extends SceneTree
## godot --headless --audio-driver Dummy --path . --script res://tools/check_castle_statues.gd -- /path/to/game.nds
## Run in an isolated DS-only profile. No rendering or extracted game files required.

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var statue = load("res://scripts/core/hd/world/hd_statue.gd")
	if args.size() != 1 or statue.possible():
		push_error("Provide one DS image and run without Wii or Wii U assets")
		quit(2)
		return
	var rom = load("res://scripts/port/nds_rom.gd").new()
	var err: String = rom.open(FileAccess.get_file_as_bytes(args[0]))
	if not err.is_empty():
		push_error(err)
		quit(2)
		return
	var lib = statue.Library.new()
	lib.ds_file = rom.get_file
	lib.sources.assign(["ds"])
	lib._read("koopa")
	var model = lib._ready.koopa[0]
	if not model:
		push_error("Missing castle figure in the supplied DS image")
		quit(1)
		return
	# The untouched shader table stores each joint's bind position in the last column.
	# Applying it to the model must give exactly the same vertices as no animation.
	var rest: Array = statue._solid(model, PackedFloat32Array(), 46.0, 0.0, Color.WHITE)
	var bound: Array = statue._solid(model, model._table, 46.0, 0.0, Color.WHITE)
	_check(rest[Mesh.ARRAY_VERTEX] == bound[Mesh.ARRAY_VERTEX], "Bind pose moved the vertices")
	await _shape(statue, model, rom, "yakata_boss", "statue_bowser", "kp_roar2", 0.3, -75.0)
	await _shape(statue, model, rom, "back_koopa_boss", "statue_king", "kp_roar", 0.8, 0.0)
	print("Castle statues: %d checks, %d failures" % [checks, failures])
	quit(1 if failures or checks != 15 else 0)


func _shape(statue, model, rom, room: String, shape: String, clip: String, share: float, turn: float) -> void:
	var theme = load("res://scripts/core/hd/world/hd_theme.gd").open(["base", room])
	var items: Array = theme.list("things").duplicate()
	for layer in theme.list("background"): items.append_array(layer.get("items", []))
	_check(items.any(func(item): return item.get("shape") == shape), room + " missing " + shape)
	_check(model.has_clip(clip), "Missing " + clip)
	if not model.has_clip(clip): return
	var shapes = load("res://scripts/core/hd/world/hd_shapes.gd").new(theme)
	shapes.files = rom.get_file
	var mesh: ArrayMesh = shapes.mesh(shape)
	var deadline := Time.get_ticks_msec() + 15000
	while mesh.get_surface_count() < 2 and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(mesh.get_surface_count() == 2, shape + " missing figure or used crest")
	if mesh.get_surface_count() != 2: return
	var colour: Color = theme.colour("colours.statue")
	var cached: Array = statue.kept("koopa", [clip], share, 46.0, colour, turn)
	_check(not cached.is_empty(), shape + " missing cached pose")
	if cached.is_empty(): return
	var animation = model.clip(clip)
	var stride: int = model.data.bone_name.size() * 12
	var start := stride * int(share * (animation.frames - 1))
	var rows: PackedFloat32Array = animation.bake(model.data).slice(start, start + stride)
	var expected: Array = statue._solid(model, rows, 46.0, turn, colour)
	var unposed: Array = statue._solid(model, PackedFloat32Array(), 46.0, turn, colour)
	_check(expected[Mesh.ARRAY_VERTEX] != unposed[Mesh.ARRAY_VERTEX], shape + " stayed in bind pose")
	_check(cached[Mesh.ARRAY_VERTEX] == expected[Mesh.ARRAY_VERTEX], shape + " wrong pose")
	var placed := Transform3D(Basis.IDENTITY, Vector3(4, 16, 0)) * (expected[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	_check(mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX] == placed, shape + " incorrect placement")
	print("%s %s, %d vertices" % [room, clip, placed.size()])
