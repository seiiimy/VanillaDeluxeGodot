extends SceneTree
## godot --headless --audio-driver Dummy --path . --script res://tools/check_p_switch.gd
## Exercise HD tile updates, sprite classification and palette selection without rendering.

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred() # Load HD classes after project autoloads.


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


func _tiles() -> void:
	# These are the stock tile flags used by TileMapView::ComputeRemappedTileFlags.
	# Runtime course.behaviour can omit them, unlike the native flag table.
	var flags := {34: 0x20000, 104: 0x20000, 105: 0x20000, 106: 0x20000, 80: 0x100000}
	var feed = load("res://scripts/core/hd/render/hd_feed.gd").new()
	for behaviours in [{}, flags]:
		var known := {}
		var raw := PackedInt32Array([0, 0, 256, 1])
		for tile in 256:
			raw.append(tile)
			if tile > 1: known[Vector2i(tile, 0)] = tile
		for mask in [0, 1, 3, 7, 6, 4, 5, 2, 0]:
			feed.lists.level_tiles = raw + PackedInt32Array([mask])
			var delta: Dictionary = feed.tiles_unlike(known, behaviours)
			known.merge(delta, true)
			_check(feed.tiles_unlike(known, behaviours).is_empty(), "Same step changed twice")
			for tile in 256:
				var expected := 0 if tile <= 1 else tile
				if mask & 1 and flags.get(tile) == 0x20000: expected = 80
				if mask & 1 and flags.get(tile) == 0x100000: expected = 34
				if mask & 1 and tile in [36, 37]: expected = 2002
				if mask & 2 and tile in [39, 40]: expected = 34
				if mask & 6 and tile in [29, 30]: expected = 2001
				_check(known.get(Vector2i(tile, 0), 0) == expected, "Tile %d with switch mask %d" % [tile, mask])


func _switches() -> void:
	var things = load("res://scripts/core/hd/wii/small_things.gd").new()
	things.world = load("res://scripts/core/hd/world/hd_world.gd").new()
	var feed = load("res://scripts/core/hd/render/hd_feed.gd").new()
	var cols = load("res://scripts/core/hd/render/hd_sprites.gd").Col
	var row := PackedInt32Array()
	row.resize(cols.SIZE)
	var pixels := PackedByteArray()
	pixels.resize(16 * 16 * 4)
	pixels.fill(255)
	var brick: Dictionary = things._study(pixels, 0, 16, 16)
	pixels[3] = 0 # An exposed switch can still fill a 16-by-16 bounding box.
	var raised: Dictionary = things._study(pixels, 0, 16, 16)
	var pressed: Dictionary = things._study(pixels, 0, 16, 4)
	var shapes := ["switch_question", "switch_p", "switch_mark"]
	for kind in range(0xf2, 0xf8):
		row[cols.KIND] = kind
		row[cols.OBJECT] = kind
		var shape: String = shapes[(kind - 0xf2) >> 1]
		for sample: Dictionary in [brick, raised, pressed]:
			var expected := "tile brick" if kind & 1 and sample == brick else shape
			var result: Array = things._what(row, 0, sample, [], 0, feed)
			_check(not result.is_empty() and result[0] == expected, "Kind %x expected %s" % [kind, expected])
	things.world.free()
	things.scenery.free()
	things.free()


func _run() -> void:
	_tiles()
	_switches()
	var theme = load("res://scripts/core/hd/world/hd_theme.gd")
	for style in ["clean", "N_wiiu"]:
		var cave = theme.open(["base", "chika"], style)
		_check(cave.colour("colours.used") == Color("4a6c9e"), style + " underground used block")
		_check(cave.colour("colours.used_dark") == Color("25406e"), style + " underground used block shadow")
	print("P Switch: %d checks, %d failures" % [checks, failures])
	quit(1 if failures or checks != 4648 else 0)
