extends Node
## Automatic tests of scripts/core. No window, no real devices, no ROM:
##   VD_NO_USB=1 VD_MUTE=1 <engine> --headless --path . res://scripts/core/tests/core_tests.tscn
## With core/ext/build.py done, the native part is tested too (with the test picture core).
## Exit code 0 = everything passed.

var checks := 0
var failures := 0


class FakeEngine extends RefCounted:
	var list: Array[int] = []
	var names := {}
	var ids := {}          # index -> [vendor, product]
	var guids := {}
	var keys := {}
	var buttons := {}      # Vector2i(index, button)
	var axes := {}         # Vector2i(index, axis) -> value
	var rumbled := []
	var unknown := {}      # index -> true: no button table
	func pads() -> Array[int]: return list
	func pad_name(i: int) -> String: return names.get(i, "Pad")
	func pad_guid(i: int) -> String: return guids.get(i, "guid%d" % i)
	func pad_info(i: int) -> Dictionary: return {"vendor_id": ids[i][0], "product_id": ids[i][1]} if ids.has(i) else {}
	func pad_known(i: int) -> bool: return not unknown.has(i)
	func key(code: int) -> bool: return keys.has(code)
	func button(i: int, n: int) -> bool: return buttons.has(Vector2i(i, n))
	func axis(i: int, n: int) -> float: return axes.get(Vector2i(i, n), 0.0)
	func rumble(i: int, strength: float, _seconds: float) -> void: rumbled.append([i, strength])


class FakeAdapter extends RefCounted:
	var on := false
	var state := "connected"
	var ports := PackedInt32Array()
	var motors := {}
	func _init() -> void: ports.resize(32)
	func is_test_adapter() -> void: pass
	func set_enabled(value: bool) -> bool:
		on = value
		return true
	func get_status() -> Dictionary: return {"state": state if on else "off", "reports_per_second": 125}
	func get_pads() -> PackedInt32Array: return ports
	func rumble(port: int, value: bool) -> void: motors[port] = value
	func recalibrate(_port: int) -> void: pass
	func plug(port: int, values: Array) -> void:
		for i in 8:
			ports[port * 8 + i] = values[i] if i < values.size() else 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", what)


func _ready() -> void:
	var folder := "user://core_tests_%d" % OS.get_process_id()
	CoreOptions.settings_file = folder + "/options.cfg"
	CoreProfile.folder = folder + "/controls"
	CorePlayer.save_file = folder + "/save.bin"
	test_clock()
	test_sprites_when_the_camera_steps_back()
	test_every_style_at_low_quality()
	test_shadows_are_not_black()
	test_cards_without_msaa()
	test_whole_fossils()
	test_words_of_the_ds()
	test_what_mega_mario_leaves()
	test_dots_of_the_ds()
	test_map_pictures_shown_once()
	test_blocks_under_run_ahead()
	test_corrections()
	test_camera_correction()
	test_fire_clothes()
	test_walk()
	test_joints_of_blocks()
	test_platforms_of_a_wheel()
	await test_menu_music()
	test_no_holes()
	test_ice_of_other_files()
	test_mirrored_pictures()
	test_figures_when_the_camera_steps_back()
	test_online_line_in_the_log()
	test_slopes_of_the_newer_games()
	test_slabs()
	test_stand_ins()
	test_map_trees()
	test_exact_places_and_nets()
	test_no_jump_when_the_picture_changes()
	test_cap_in_the_hand()
	test_in_the_door()
	test_goal_and_shapes()
	test_open_sides_of_narrow_rooms()
	test_rooms_turned_over()
	test_view()
	test_options()
	test_own_places()
	test_profile()
	test_device()
	test_input()
	test_capture()
	test_nav()
	await _frames(2)   # the menu actions it sent must not reach the next test
	test_audio_amount()
	test_suit_sounds()
	test_toad_voices()
	await test_controls_screen()
	if CoreNative.available():
		await test_native()
	else:
		print("native part not tested: ", CoreNative.why())
	_delete(folder)
	print("core tests: %d checks, %d failed" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _delete(folder: String) -> void:
	for d in DirAccess.get_directories_at(folder):
		_delete(folder.path_join(d))
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)


# ---------------------------------------------------------------- Deluxe scenery
class TileCore extends RefCounted:
	var tiles := {}      # cell -> number, what the game has in the step it shows now
	func get_lists() -> Dictionary:
		var list := PackedInt32Array([2, -1, 8, 6])
		for y in range(-1, 5):
			for x in range(2, 10):
				list.append(tiles.get(Vector2i(x, y), 0))
		var info := PackedInt32Array()
		info.resize(17)
		info[1] = HdFeed.Flag.LEVEL
		info[2] = HdFeed.LEVEL
		info[4] = 1   # A01_1
		var camera := PackedFloat64Array()
		camera.resize(14)
		camera[4] = 1.0
		camera[5] = 1.0
		return {"w_info": info, "w_camera": camera, "level_tiles": list}


class TileWorld extends HdWorld:
	func set_tiles(changes: Dictionary) -> void:
		for c: Vector2i in changes:
			if changes[c]:
				course.cells[c] = changes[c]
			else:
				course.cells.erase(c)
	func look_at_view(_camera: Vector3, _time: float) -> void: pass


## The camera steps back while Mario flies up from a whirling platform. The game makes its sprites smaller for that, and so does our camera:
## both together were too much, and a Koopa stood above the ground.
func test_sprites_when_the_camera_steps_back() -> void:
	const C := HdSprites.Col
	var made := []
	for zoom: float in [1.0, 1.25]:
		var feed := HdFeed.new(); feed.zoom = zoom; feed.last_zoom = zoom; feed.has_level_lists = true
		var s := PackedInt32Array(); s.resize(C.SIZE)
		for pair in [[C.W, 32], [C.H, 32], [C.BOX_W, 32], [C.BOX_H, 32], [C.FLAGS, HdSprites.Flag.AFFINE], [C.PA, int(256 * zoom)], [C.PD, int(256 * zoom)]]: s[pair[0]] = pair[1]
		# What the game does: its middle is at (200, -100) in the level, the box begins 16 dots of the screen left of it and above it
		for pair in [[C.X, 200.0], [C.LAST_X, 200.0], [C.Y, 100.0], [C.LAST_Y, 100.0]]: s[pair[0]] = int((pair[1] - 16.0 * zoom) * 4096.0)
		var dots := PackedByteArray(); dots.resize(32 * 32 * 4); dots.fill(255)
		var l := {"w_sprite": s, "w_sprite_key": PackedInt64Array([1]), "w_sprite_pixels": dots}
		feed.lists = l
		var sprites := HdSprites.new(); add_child(sprites)
		sprites.receive(l); sprites.update(feed)
		made.append(sprites.boxes(false)); made.append(sprites.boxes(true))
		sprites.queue_free()
	for r in made:
		check(r.size() == 1 and (r[0] as Rect2).is_equal_approx(Rect2(184, -116, 32, 32)), "a flat sprite keeps its size and place in the level when the camera steps back: %s" % [r])


## The same for the figures that stand there in place of these pictures: a Goomba hung in the air and was too small as soon as two players went
## away from each other (reports of 30 Dec, 1-1)
func test_figures_when_the_camera_steps_back() -> void:
	const C := HdSprites.Col
	var actors = load("res://scripts/core/hd/wii/actors.gd").new(); add_child(actors)
	actors._reader = FakeReader.new()
	var made := []
	for zoom: float in [1.0, 1.25, 1.5]:
		var feed := HdFeed.new(); feed.zoom = zoom; feed.last_zoom = zoom; feed.has_level_lists = true
		var s := PackedInt32Array(); s.resize(C.SIZE)
		for pair in [[C.OBJECT, 77], [C.KIND, 0x53], [C.W, 32], [C.H, 32], [C.BOX_W, 32], [C.BOX_H, 32], [C.FLAGS, HdSprites.Flag.AFFINE if zoom != 1.0 else 0], [C.PA, int(256 * zoom)], [C.PD, int(256 * zoom)]]: s[pair[0]] = pair[1]
		for pair in [[C.X, 200.0], [C.LAST_X, 200.0], [C.Y, 464.0], [C.LAST_Y, 464.0]]: s[pair[0]] = int((pair[1] - 16.0 * zoom) * 4096.0)
		feed.lists = {"w_sprite": s, "w_sprite_key": PackedInt64Array([5])}
		actors._pictures(feed, {})
		var r: Dictionary = actors._flat.values()[0]
		made.append([snappedf(r.place.x, 0.01), snappedf(r.place.y, 0.01), snappedf(r.last_place.y, 0.01), snappedf(r.grow, 0.01)])
	check(made[0] == made[1] and made[0] == made[2] and is_equal_approx(made[0][1], -480.0), "a Goomba keeps its feet on the ground and its size when the camera steps back: %s" % [made])
	actors.queue_free()


class FakeReader extends "res://scripts/core/hd/wii/sprite_reader.gd":
	func what(_key: int) -> Array: return ["item", 3, 0, -16, Color.WHITE, 32, 32, ""]


func test_online_line_in_the_log() -> void:
	var report = load("res://tools/package/game/report.gd")
	var before := {}
	var status := {"game": {"stalls": 3, "corrections": 40, "repairs": 0, "back": 7, "own": 0, "players": [{"place": 0, "ping": 0.0}, {"place": 1, "ping": 13.2, "loss": 0.01, "ahead": 0.4}]}}
	check(report.online_line(status, before, 2) == "online: halts 2, stalls 3, corrections 40, repairs 0, guesses up to 7, PC 2 ping 13 ms, loss 1.0 %, ahead 0.4", "what the connection did: %s" % report.online_line(status, {}, 2))
	status.game.stalls = 5
	check(report.online_line(status, before, 0).begins_with("online: halts 0, stalls 2, corrections 0"), "the counters say what is new")
	check(report.online_line({"visit": {"role": "off"}}, {}, 0) == "" and report.online_line(null, {}, 0) == "", "nothing without an online game")


## Low quality takes things away from a style, but it must not put a number where the style keeps a table: Storybook and Anime Sky then
## had no grass at all.
func test_cards_without_msaa() -> void:
	var v := SubViewport.new()
	for card in ["Radeon RX 570 Series", "AMD Radeon RX 580 2048SP", "Radeon (TM) RX 480 Graphics", "Radeon RX 560X", "AMD Radeon R7 200 Series", "AMD Radeon HD 7800 Series"]:
		GfxCard.test_name = card
		GfxCard.set_edges(v, Viewport.MSAA_4X)
		check(v.msaa_3d == Viewport.MSAA_DISABLED and v.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA, card + ": the other smoothing")
	for card in ["AMD Radeon RX 5700 XT", "Radeon RX 5500", "AMD Radeon RX 6600", "AMD Radeon RX 9070 XT", "AMD Radeon(TM) Vega 8 Graphics", "NVIDIA GeForce RTX 4070", "Intel(R) UHD Graphics 630"]:
		GfxCard.test_name = card
		check(not GfxCard.msaa_breaks(), card + ": MSAA")
	for card in ["Microsoft Basic Render Driver", "llvmpipe (LLVM 15.0.7, 256 bits)", "SwiftShader Device (Subzero)"]:
		GfxCard.test_name = card
		check(GfxCard.none(), card + ": no graphics card draws")
	GfxCard.test_name = "Intel(R) UHD Graphics 630"
	check(not GfxCard.none(), "a small card is one, too")
	GfxCard.test_name = ""
	v.free()


## What is written in a picture of the DS is found again letter by letter, and a message can be said in Spanish.
func test_words_of_the_ds() -> void:
	var f := NitroFont.shared()
	if f == null:
		check(false, "the font of the game is there")
		return
	var was := UiText.language
	for t: Array in [["You don't have enough Star", "Coins! You need 5 Star", "Coins to go through here."], ["Save?", "Yes", "No"], ["Continue", "Return to map", "Options", "Quit"]]:
		var img := Image.create_empty(256, 96, false, Image.FORMAT_RGBA8)
		for i in t.size(): f.draw(img, t[i], 128 - f.width(t[i]) / 2, 8 + i * 19)
		var lines := DsWords.read(img)
		check(lines.map(func(l: Dictionary) -> String: return l.text) == t, "read: " + " ".join(t))
		check(range(1, lines.size()).all(func(i: int) -> bool: return lines[i].box.position.y - lines[i - 1].box.position.y == 19), "the lines keep their places")
		UiText.language = "en"
		check(GameWords.said(lines) == lines, "in English nothing changes")
		UiText.language = "es"
		var there := GameWords.said(lines)
		check(there.all(func(l: Dictionary) -> bool: return not l.text in t or l.text == "No"), "and in Spanish: " + ", ".join(there.map(func(l: Dictionary) -> String: return l.text)))
	UiText.language = was
	var noise := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8); noise.fill_rect(Rect2i(10, 10, 20, 14), Color.WHITE)
	check(DsWords.read(noise).is_empty(), "a picture that is no writing stays a picture")


## Seimy's picture of 28 Dec: fossils cut in half in the ground of the desert. An example level with some of them, and a level to fill.
func test_whole_fossils() -> void:
	const Ground := preload("res://scripts/core/hd/wii/wiiu_ground.gd")
	var g = Ground.new()
	g._names.assign(["a", "b", "", ""])
	for x in 60:
		for y in 14: g.cells[Vector2i(x, y)] = 256 + (1 if y == 0 else 2 if y == 13 else 3 if x == 0 else 4 if x == 59 else 5)
	for at: Vector2i in [Vector2i(5, 4), Vector2i(14, 8), Vector2i(30, 5), Vector2i(44, 7)]:
		for i in 4: g.cells[at + Vector2i(i % 2, i / 2)] = 300 + i
	g.cells[Vector2i(20, 12)] = 256 + 3              # a tile of the left edge got into the middle
	check(g._learn(), "the example is read")
	var solid := {}
	for x in 200:
		for y in range(x / 9 % 5, 24): if not (x in range(60, 66) and y in range(9, 13)): solid[Vector2i(x, y)] = true
	var out: Dictionary = g.pick(solid, {})
	var whole := 0; var torn := 0; var strays := 0
	for c: Vector2i in out:
		if out[c] >= 300:
			var first := c - Vector2i((out[c] - 300) % 2, (out[c] - 300) / 2)
			if range(4).all(func(i: int) -> bool: return out.get(first + Vector2i(i % 2, i / 2), 0) == 300 + i): whole += 1
			else: torn += 1
		if out[c] == 259 and solid.has(c + Vector2i.LEFT) and solid.has(c + Vector2i.RIGHT): strays += 1
	check(out.size() == solid.size(), "every cell has a tile")
	check(torn == 0 and whole > 0, "fossils are whole: %d tiles of whole ones, %d of halves" % [whole, torn])
	check(strays == 0, "no tile of an edge inside the ground: %d" % strays)


func test_every_style_at_low_quality() -> void:
	var was := HdTheme.low_detail
	for style in HdTheme.styles():
		HdTheme.low_detail = false; var full = HdTheme.open(["base"], style).get_at("grass.rows")
		HdTheme.low_detail = true; var low = HdTheme.open(["base"], style).get_at("grass.rows")
		check((full is Array) == (low is Array), "%s has the same kind of grass at Low quality" % style)
		if full is Array and low is Array:
			check(low.size() == full.size() and low[0].size() == full[0].size() and low[0][1] < full[0][1], "%s: as many layers of grass, with fewer blades" % style)
	HdTheme.low_detail = was


## Shared surfaces have no shadow colour of their own: without light from the sky their shaded side is black.
func test_shadows_are_not_black() -> void:
	for style in HdTheme.styles():
		for place in ["kinoko", "kaigan", "kumo"]:
			var w := StyleWorld.make(style)
			w.course = HdCourse.new()
			w.course.tileset = place
			check(w.theme(style).num("light.sky_power", 0.42) > 0.2, "%s in %s has light in its shadows" % [place, style])
			w.free()


## Mega Mario knocks a pipe away: the game puts a torn end where the rest of it stands, and stones where the goal pole was. In the 3D
## styles there was only a hole in the ground.
func test_what_mega_mario_leaves() -> void:
	var w := HdWorld.new(); w.course = HdCourse.new(); add_child(w)
	w.look = HdTheme.open(["base"]); w.things = HdThings.new(); w.add_child(w.things)
	var kinds := [[[112, 113], [116, 132], [138, 139], 1.0], [[228, 229], [230, 246], [214, 215], 1.0], [[234, 235], [252, 236], [218, 219], 1.0], [[142], [156], [146], 0.5]]   # mouth, body, what the game writes
	for i in kinds.size():
		for y in 3:
			var row: Array = kinds[i][0 if y == 0 else 1]
			for x in row.size(): w.course.cells[Vector2i(i * 4 + x, y)] = row[x]
	w.course.cells[Vector2i(40, 5)] = 55; w.course.cells[Vector2i(41, 5)] = 56
	w.things.build(w.course.cells, w.look, HdShapes.new(w.look))
	var parts := func(cell: Vector2i) -> Array: return w.things._built[cell].get_children().map(func(m: MeshInstance3D) -> String: return str(w.things.shapes._made.find_key(m.mesh)).get_slice("@", 0)) if w.things._built.has(cell) else []
	for i in kinds.size(): check(parts.call(Vector2i(i * 4, 2)) == ["pipe_mouth", "pipe_body"], "pipe %d stands whole" % i)
	var hit := {Vector2i(40, 5): 46, Vector2i(41, 5): 47}
	for i in kinds.size():
		for x in kinds[i][2].size():
			for y in 2: hit[Vector2i(i * 4 + x, y)] = 0
			hit[Vector2i(i * 4 + x, 2)] = kinds[i][2][x]
	w.set_tiles(hit)
	for i in kinds.size():
		check(parts.call(Vector2i(i * 4, 2)) == ["pipe_torn", "pipe_body"], "of pipe %d a torn end is left: %s" % [i, parts.call(Vector2i(i * 4, 2))])
		check(not w.things._built.has(Vector2i(i * 4, 0)) and absf(w.things._built[Vector2i(i * 4, 2)].position.y + 32.0) < 0.1, "and nothing above it")
	var foot: Array = w.things.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion() and n is MeshInstance3D and absf(n.position.x - 41 * 16.0) < 1.0)
	check(foot.size() == 1 and foot[0].mesh == w.things.shapes.mesh("pole_foot_broken"), "of the goal pole one heap of stones is left, not the old foot with it")
	for pair in [[122, 123], [198, 199], [202, 203], [145], [154]]: check(w.things.knows(pair[0]), "tile %d, which the game puts there, is known" % pair[0])
	w.queue_free()


## Pictures of the DS on things without a newer model: square dots in Deluxe, smooth in the Wii U style, until the player chooses.
func test_dots_of_the_ds() -> void:
	var was: Dictionary = CoreOptions._values.duplicate()
	CoreOptions._values.dots = -1
	CoreOptions._values.deluxe_style = "clean"; check(CoreOptions.dots(), "Deluxe keeps the square dots")
	CoreOptions._values.deluxe_style = "N_wiiu"; check(not CoreOptions.dots(), "the Wii U style draws them smooth")
	CoreOptions._values.dots = 1; check(CoreOptions.dots(), "what the player chose counts in every style")
	CoreOptions._values.dots = 0; CoreOptions._values.deluxe_style = "clean"; check(not CoreOptions.dots(), "in both directions")
	CoreOptions._values = was


## A picture that is shown once must not repeat at its edge, one that goes on must.
func test_map_pictures_shown_once() -> void:
	var b := PackedInt32Array()
	b.resize(HdFeed.Batch.SIZE)
	b[HdFeed.Batch.VERTICES] = 2
	b[HdFeed.Batch.KIND] = HdPieces.Kind.CUTOUT
	b[HdFeed.Batch.WRAP_S] = 1
	b[HdFeed.Batch.WRAP_T] = 1
	var look := PackedByteArray()
	look.resize(48)
	look.encode_float(24 + 4, 2.0)       # second corner: twice from left to right, once from top to bottom
	look.encode_float(24 + 8, 1.0)
	check(not HdMap.Pieces._shown_once({"d3_look": look}, b, 0, 0), "a row of trees goes on")
	check(HdMap.Pieces._shown_once({"d3_look": look}, b, 0, 1), "but not above itself")
	b[HdFeed.Batch.WRAP_T] = 2
	check(not HdMap.Pieces._shown_once({"d3_look": look}, b, 0, 1), "a mirrored picture stays mirrored")


## Run-ahead shows a step again with other content, or leaves steps out. The scenery must always end up with the blocks the
## game has now. truth: what the final steps do. Shown in between: wrong previews and gaps.
func test_blocks_under_run_ahead() -> void:
	var scene := HdScene.new()
	var core := TileCore.new()
	scene.world = TileWorld.new()
	scene.world.course = HdCourse.new()
	scene._area = "A01_1"
	core.tiles = {Vector2i(3, 0): 20, Vector2i(4, 0): 21, Vector2i(9, 4): 7}
	scene.world.course.cells = core.tiles.duplicate()
	scene.step(core)
	check(scene.feed.changes.is_empty(), "the level file and the game agree: nothing to do")
	scene.world.course.behaviour = {901: 0x10000, 902: 0x10000}
	core.tiles[Vector2i(5, 3)] = 901
	core.tiles[Vector2i(6, 3)] = HdFeed.EMPTY
	scene.step(core)
	check(scene.feed.changes == {Vector2i(5, 3): 901}, "an empty cell is no change")
	core.tiles[Vector2i(5, 3)] = 902
	scene.step(core)
	check(scene.feed.changes.is_empty(), "another picture of the same ground is no change")
	core.tiles.erase(Vector2i(5, 3))
	core.tiles.erase(Vector2i(6, 3))
	# A preview hits a block, the corrected step does not.
	core.tiles[Vector2i(3, 0)] = 99
	scene.step(core)
	check(scene.world.course.cells[Vector2i(3, 0)] == 99, "a preview is shown at once")
	core.tiles[Vector2i(3, 0)] = 20
	scene.step(core)
	check(scene.world.course.cells[Vector2i(3, 0)] == 20, "a wrong preview is taken back")
	# Many steps with random hits. Every third one is not shown, every fourth one is shown wrong first.
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for n in 400:
		var cell := Vector2i(random.randi_range(2, 9), random.randi_range(-1, 4))
		if random.randf() < 0.5:
			core.tiles.erase(cell)
		else:
			core.tiles[cell] = random.randi_range(2, 900)
		if n % 3 == 0:
			continue
		if n % 4 == 0:
			var right := core.tiles.duplicate()
			core.tiles[Vector2i(random.randi_range(2, 9), 1)] = 555
			core.tiles.erase(Vector2i(random.randi_range(2, 9), 2))
			scene.step(core)
			core.tiles = right
		scene.step(core)
		check(scene.world.course.cells == core.tiles, "blocks after step %d" % n)
	scene.world.free()
	scene.world = null
	scene.free()


func _placed(place: Vector3, move: Vector3, own := false, held := false) -> CoreRunAhead.Placed:
	var p := CoreRunAhead.Placed.new()
	p.place = place
	p.move = move
	p.own = own
	p.held = held
	return p


## One small triangle of an object, in the form of the lists of the core.
func _piece_lists(ids: Array) -> Dictionary:
	var batch := PackedInt32Array()
	for id: int in ids:
		var row := PackedInt32Array()
		row.resize(HdFeed.Batch.SIZE)
		row[HdFeed.Batch.VERTICES] = 3
		row[HdFeed.Batch.INDICES] = 3
		row[HdFeed.Batch.TEXTURE] = -1
		row[HdFeed.Batch.OBJECT] = id
		batch.append_array(row)
	var place := PackedByteArray()
	place.resize(48)
	var look := PackedByteArray()
	look.resize(72)
	var floats := PackedFloat32Array()
	floats.resize(ids.size() * 8)
	return {"d3_batch": batch, "d3_batch_f": floats, "d3_place": place, "d3_look": look, "d3_index": PackedByteArray([0, 0, 1, 0, 2, 0]),
		"d3_tex_i": PackedInt32Array(), "d3_tex": PackedInt64Array(), "d3_pixels": PackedByteArray()}


func _moved(pieces: HdPieces, id: int) -> Vector4:
	var node: MeshInstance3D = pieces.objects[id].node      # the node carries a part of it, see HdPieces._measure
	return node.get_instance_shader_parameter("now_place") + Vector4(node.position.x, node.position.y, node.position.z, 0.0)


## Online: the camera of all glides to its corrected place. No jump in what is drawn, and soon it is exact.
func test_camera_correction() -> void:
	var feed := HdFeed.new()
	var lens := HdCamera.new()
	var window := Vector2(1366, 768)
	feed.has_level_lists = true
	feed.cut = false
	feed.camera = Vector2(400, 300); feed.last_camera = Vector2(398, 300); feed.zoom = 1.10; feed.last_zoom = 1.09
	lens.follow(feed, 1.0, window)
	var before := lens.position
	var was := feed.camera; var zoom_was := feed.zoom
	feed.camera = Vector2(388, 303); feed.last_camera = Vector2(387, 303); feed.zoom = 1.06; feed.last_zoom = 1.055
	feed.correct_camera(was, zoom_was, 0)
	lens.follow(feed, 1.0, window)
	check(lens.position.distance_to(before) < 0.01, "a corrected step does not move the picture at once: %s" % lens.position.distance_to(before))
	for i in 40: feed.fade_camera(16.7)
	lens.follow(feed, 1.0, window)
	var there := lens.position
	feed.camera_move = Vector2.ZERO; feed.zoom_move = 0.0
	lens.follow(feed, 1.0, window)
	check(there.distance_to(lens.position) < 0.1, "and 0.7 s later it is where it belongs")
	was = feed.camera; zoom_was = feed.zoom
	feed.last_camera = feed.camera; feed.camera += Vector2(2, 0); feed.last_zoom = feed.zoom
	feed.correct_camera(was, zoom_was, 1)
	check(feed.camera_move == Vector2.ZERO and feed.zoom_move == 0.0, "an ordinary step is no correction")
	feed.correct_camera(feed.camera + Vector2(900, 0), feed.zoom, 0)
	check(feed.camera_move == Vector2.ZERO, "another place is no correction")
	lens.free()


## Corrections of run-ahead and online play: who is moved, by how much, and what stays while it is not certain.
func test_corrections() -> void:
	const OWN := 5
	const FRIEND := 9
	const ENEMY := 12
	var feed := HdFeed.new()
	feed.set_corrections({OWN: Vector3(2, 0, 0), FRIEND: Vector3(50, 0, 0)}, {OWN: _placed(Vector3(100, -80, 0), Vector3(7, 7, 0), true),
		FRIEND: _placed(Vector3(190, -90, 0), Vector3(-30, 4, 9)), ENEMY: _placed(Vector3(300, -50, 0), Vector3(-6, 0, 0))})
	check(feed.own == OWN, "the own character is known")
	check(feed.moves[OWN] == Vector3(2, 0, 0), "the own character follows steer only")
	check(feed.moves[FRIEND] == Vector3(-30, 4, 0), "the partner follows the view, not steer")
	check(feed.others[FRIEND] == Vector3(220, -94, 0), "where the newest step has the partner")
	check(feed.move_of(0, Rect2(298, -60, 16, 16)) == Vector3(-6, 0, 0), "a picture without a number belongs to the enemy there")
	check(feed.move_of(0, Rect2(400, -60, 16, 16)) == Vector3.ZERO, "and none to something else")
	check(feed.move_of(77, Rect2(298, -60, 16, 16)) == Vector3.ZERO, "a known number is not guessed")
	var pieces := HdPieces.new()
	feed.lists = _piece_lists([OWN, 0, FRIEND, FRIEND, ENEMY])
	pieces.update(feed)
	check(pieces.objects.size() == 3 and pieces.pieces == 5, "a mesh of its own for every object")
	pieces.show_moment(feed, 0.5)
	var base := feed.piece_offset(false)
	check(is_equal_approx(_moved(pieces, FRIEND).x, base.x - 30.0) and is_equal_approx(_moved(pieces, FRIEND).w, 0.5), "the partner's model is moved")
	check(is_equal_approx(_moved(pieces, OWN).x, base.x + 2.0), "the own model is steered")
	check(is_equal_approx((pieces.get_instance_shader_parameter("now_place") as Vector4).x, base.x), "everything else stays")
	# The partner is missing in the newest guess, but that is not certain.
	feed.lists = _piece_lists([OWN, ENEMY])
	feed.set_corrections({}, {OWN: _placed(Vector3(100, -80, 0), Vector3.ZERO, true), FRIEND: _placed(Vector3(200, -94, 0), Vector3.ZERO, false, true)})
	pieces.update(feed)
	check(pieces.objects.has(FRIEND) and pieces.objects[FRIEND].node.visible, "a held partner stays")
	pieces.show_moment(feed, 0.25)
	check(is_equal_approx(_moved(pieces, FRIEND).x, base.x - 20.0) and _moved(pieces, FRIEND).w == 1.0, "and stands still at its place")
	feed.set_corrections({}, {})
	pieces.update(feed)
	check(not pieces.objects.has(FRIEND) and pieces.objects.size() == 2, "gone for sure: not drawn any more")
	pieces.free()


# ---------------------------------------------------------------- timing
## Runs the clock for some seconds with drawn frames of the given length (plus noise) and returns the step counts.
func _run_clock(clock: CoreStepClock, seconds: float, frame_usec: float, noise := 0.0) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var t := 0.0
	var out := {"steps": 0, "most": 0, "frames": 0, "zero": 0}
	clock.advance(0)
	while t < seconds * 1000000.0:
		t += frame_usec
		var n := clock.advance(int(t + random.randf_range(-noise, noise)))
		out.steps += n
		out.most = maxi(out.most, n)
		out.frames += 1
		out.zero += 1 if n == 0 else 0
		check(clock.alpha >= 0.0 and clock.alpha <= 1.0, "alpha in range")
	return out


func test_clock() -> void:
	for fps: float in [30.0, 60.0, 75.0, 144.0, 1000.0]:
		var r := _run_clock(CoreStepClock.new(), 10.0, 1000000.0 / fps, 300.0)
		check(absi(r.steps - 600) <= 1, "600 steps in 10 s at %d fps, got %d" % [fps, r.steps])
		check(r.most <= (3 if fps < 60.0 else 2), "no bursts at %d fps" % fps)
	# A long stall: only a few steps, then normal speed again.
	var clock := CoreStepClock.new()
	clock.advance(0)
	check(clock.advance(5000000) == CoreStepClock.MAX_STEPS, "stall limited")
	check(clock.dropped > 290, "lost time forgotten")
	check(clock.advance(5016667) == 1, "normal after the stall")
	# A PC that is too slow for 60 steps never falls further and further behind.
	clock = CoreStepClock.new()
	var slow := _run_clock(clock, 10.0, 100000.0)
	check(slow.most == CoreStepClock.MAX_STEPS and slow.steps <= 301, "slow PC runs slower instead of piling up work")
	# Following the monitor: exactly one step per frame although the rates differ a little and frames are uneven.
	for rate: float in [59.94, 60.0, 60.3]:
		clock = CoreStepClock.new()
		clock.follow_monitor(rate)
		var r := _run_clock(clock, 60.0, 1000000.0 / rate, 2500.0)
		check(clock.is_following_monitor() and r.steps == r.frames and r.most == 1, "one step per frame at %.2f Hz" % rate)
	clock = CoreStepClock.new()
	clock.follow_monitor(119.88)
	var fast := _run_clock(clock, 10.0, 1000000.0 / 119.88, 1500.0)
	check(fast.most == 1 and absi(fast.steps * 2 - fast.frames) <= 1, "every second frame at 120 Hz")
	clock.follow_monitor(144.0)
	check(not clock.is_following_monitor(), "144 Hz uses the clock")
	# V-Sync turned off in the driver: 1000 frames per second must not become 1000 steps per second.
	clock = CoreStepClock.new()
	clock.follow_monitor(60.0)
	var wrong := _run_clock(clock, 10.0, 1000.0)
	check(not clock.is_following_monitor() and absi(wrong.steps - 600) <= 8, "falls back when V-Sync is not real, %d steps" % wrong.steps)
	# One dropped monitor frame gives two steps, not a slower game.
	clock = CoreStepClock.new()
	clock.follow_monitor(60.0)
	clock.advance(0)
	check(clock.advance(33333) == 2 and clock.is_following_monitor(), "dropped frame is made up")


# ---------------------------------------------------------------- picture and stylus
func test_view() -> void:
	check([Vector2(1920, 1080), Vector2(1280, 800), Vector2(1024, 768), Vector2(3440, 1440), Vector2.ZERO].map(CoreView.width_for) == [342, 308, 256, 342, 256], "widths of the Classic picture")
	var one := CoreView.rects_for(Vector2(1920, 1080), CoreOptions.Layout.MAIN, [0], true)
	check(one == {0: Rect2(320, 60, 1280, 960)}, "one screen at 5x, %s" % one)
	var full := CoreView.rects_for(Vector2(1920, 1080), CoreOptions.Layout.MAIN, [0], false)
	check(full[0].size == Vector2(1440, 1080), "one screen fills the height")
	var small := CoreView.rects_for(Vector2(128, 96), CoreOptions.Layout.MAIN, [0], true)
	check(small[0].size == Vector2(128, 96), "smaller than a DS screen still fits")
	var both := CoreView.rects_for(Vector2(600, 800), CoreOptions.Layout.BOTH_VERTICAL, [0, 1], true)
	check(both[0].size == Vector2(512, 384) and both[1].position == both[0].position + Vector2(0, 400), "two screens stacked")
	var side := CoreView.rects_for(Vector2(1040, 400), CoreOptions.Layout.BOTH_SIDE, [0, 1], true)
	check(side[1].position == side[0].position + Vector2(528, 0) and side[1].size == Vector2(512, 384), "two screens side by side")
	var r := Rect2(100, 50, 512, 384)
	check(CoreView.touch_point(r, Vector2(100, 50), false) == Vector2i(0, 0), "stylus corner")
	check(CoreView.touch_point(r, Vector2(611, 433), false) == Vector2i(255, 191), "stylus other corner")
	check(CoreView.touch_point(r, Vector2(99, 60), false).x < 0, "press outside ignored")
	check(CoreView.touch_point(r, Vector2(9999, -5), true) == Vector2i(255, 0), "drag outside stays at the edge")
	check(CoreView.touch_point(Rect2(), Vector2(5, 5), true).x < 0, "bottom screen hidden")

	var view := CoreView.new()
	view.size = Vector2(256, 400)
	view.layout = CoreOptions.Layout.BOTH_VERTICAL
	check(view.take_touch().x < 0, "no stylus at first")
	_click(view, Vector2(10, 220), true)
	_click(view, Vector2(10, 220), false)
	check(view.take_touch() == Vector2i(10, 16), "a very short click counts for one step")
	check(view.take_touch().x < 0, "and only for one")
	view.layout = CoreOptions.Layout.MAIN
	view.top_is_main = false
	check(view.screens_shown() == [1], "one screen follows the main engine")
	view.other_screen = true
	check(view.screens_shown() == [0], "other screen")
	view.free()

	var a := [{"id": 1, "pos": Vector2(0, 0)}, {"id": 2, "pos": Vector2(0, 0)}]
	var b := [{"id": 1, "pos": Vector2(10, 4)}, {"id": 2, "pos": Vector2(100, 0), "cut": true}, {"id": 3, "pos": Vector2(7, 7)}]
	var mid := CoreView.blend_items(a, b, 0.5)
	check(mid[0].pos == Vector2(5, 2) and mid[1].pos == Vector2(100, 0) and mid[2].pos == Vector2(7, 7), "blending")
	check(b[0].pos == Vector2(10, 4), "blending does not change the step data")


func _click(view: CoreView, at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	view._gui_input(e)


# ---------------------------------------------------------------- options and profiles
func test_options() -> void:
	CoreOptions.read_file()
	check(CoreOptions.vsync() and CoreOptions.layout() == CoreOptions.Layout.MAIN and CoreOptions.deluxe_style() == "clean", "defaults include the Clean Deluxe style")
	var seen := []
	var note := func(key: String) -> void: seen.append(key)
	CoreOptions.changed().connect(note)
	CoreOptions.set_vsync(false)
	CoreOptions.set_vsync(false)
	CoreOptions.set_fps_mode(CoreOptions.Fps.CAP)
	CoreOptions.set_fps_cap(5)
	CoreOptions.set_layout(99)
	CoreOptions.changed().disconnect(note)
	check(seen == ["vsync", "fps_mode", "fps_cap", "layout"], "one signal per change, %s" % [seen])
	check(CoreOptions.fps_cap() == CoreOptions.FPS_MIN, "limit is at least 60")
	check(FileAccess.file_exists(CoreOptions.settings_file) and CoreOptions.settings_file.contains("core_tests"), "tests never write the player's options")
	CoreOptions.read_file()
	check(not CoreOptions.vsync() and CoreOptions.layout() == CoreOptions.Layout.BOTTOM, "options are read back")
	for screen: Array in [[Vector2i(1920, 1080), 60], [Vector2i(1366, 768), 80], [Vector2i(1024, 600), 100], [Vector2i(3840, 2160), GfxFit.LEAST]]:
		check(GfxFit.values_for(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "forward_plus", 8 << 30, screen[0]) == {"deluxe_quality": 0, "deluxe_share": screen[1]},
			"built-in graphics start with Low, in a size that fits the screen %s" % screen[0])
	check(GfxStart.is_small(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU) and not GfxStart.is_small(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU), "only built-in graphics get the small way to draw")
	var saved_settings := CoreOptions.settings_file
	CoreOptions.settings_file = saved_settings.get_base_dir() + "/saved-style.cfg"
	var saved_style := ConfigFile.new()
	saved_style.set_value("core", "asked", 1)
	saved_style.set_value("core", "deluxe_style", "golden")
	saved_style.save(CoreOptions.settings_file)
	CoreOptions.read_file()
	check(CoreOptions.deluxe_style() == "golden", "an existing chosen Deluxe style is preserved")
	DirAccess.remove_absolute(CoreOptions.settings_file)
	CoreOptions.settings_file = saved_settings
	CoreOptions.read_file()
	check(GfxStart._override_path(true, "", true, "C:/Vanilla Deluxe/Vanilla Deluxe.exe") == "C:/Vanilla Deluxe/override.cfg", "portable renderer setting is visible before startup")
	check(GfxStart._override_path(true, "C:/Launcher/data", false, "C:/Vanilla Deluxe/Vanilla Deluxe.exe") == "C:/Vanilla Deluxe/override.cfg", "launcher renderer setting is visible before startup")
	check(GfxStart._override_path(true, "", false, "C:/Vanilla Deluxe/Vanilla Deluxe.exe") == GfxStart.FILE, "ordinary installs keep the normal renderer setting")
	var override := CoreOptions.settings_file.get_base_dir().path_join("override.cfg")
	var custom := "[application]\nconfig/name=\"Custom\"\n"
	FileAccess.open(override, FileAccess.WRITE).store_string(custom)
	check(not GfxStart._remove_generated(override) and FileAccess.get_file_as_string(override) == custom, "keep custom overrides")
	FileAccess.open(override, FileAccess.WRITE).store_string(GfxStart.AUTO_MOBILE)
	check(GfxStart._remove_generated(override) and not FileAccess.file_exists(override), "remove only our generated override")
	check(GfxStart.text_for(GfxStart.FULL, false) == "" and GfxStart.text_for(GfxStart.SMALL, false) == GfxStart.AUTO_MOBILE, "without HDR the same start as before")
	for method: String in [GfxStart.FULL, GfxStart.SMALL]:
		FileAccess.open(override, FileAccess.WRITE).store_string(GfxStart.text_for(method, true))
		var read := ConfigFile.new()
		check(read.load(override) == OK and read.get_value("rendering", "rendering_device/driver.windows") == "d3d12" and read.get_value("rendering", "viewport/hdr_2d") == true \
			and read.get_value("display", "window/hdr/request_hdr_output") == true and read.has_section_key("rendering", "renderer/rendering_method") == (method == GfxStart.SMALL), "HDR: what the engine reads at its start, %s" % method)
		check(GfxStart._remove_generated(override), "and it is taken away again")
	for method: String in [GfxStart.FULL, GfxStart.SMALL]:
		FileAccess.open(override, FileAccess.WRITE).store_string(GfxStart.text_for(method, false, true))
		var plain := ConfigFile.new()
		check(plain.load(override) == OK and plain.get_value("rendering", "rendering_device/driver.windows") == "d3d12" and not plain.has_section("display") and not plain.has_section_key("rendering", "viewport/hdr_2d") \
			and plain.has_section_key("rendering", "renderer/rendering_method") == (method == GfxStart.SMALL), "Direct3D 12 without HDR, %s" % method)
		check(GfxStart._remove_generated(override), "and back to Vulkan")
	check(GfxStart.text_for(GfxStart.FULL, true, true) == GfxStart.text_for(GfxStart.FULL, true), "HDR has it already")
	check(GfxStart.driver_stopped("the program stopped: error c0000005 in amdvlk64.dll at +12f0, reads 8") and not GfxStart.driver_stopped("the program stopped: error c0000005 in ntdll.dll at +12f0"), "and whether the program crashed inside of it")
	check(GfxStart.driver_stopped("  269.26  ERROR: Vulkan device was lost. This could be due to a driver issue") and not GfxStart.driver_stopped("456.66  page MainMenu"), "the log says whether the driver stopped")
	GfxHdr.test_screen = 1
	check(not GfxHdr.should_ask(), "an ordinary screen: nothing is asked")
	GfxHdr.test_screen = 2
	check(GfxHdr.should_ask(), "a screen in HDR mode: asked")
	CoreOptions.set_rays(1)
	check(not GfxHdr.should_ask(), "not with ray tracing, which would be lost")
	CoreOptions.set_rays(0)
	CoreOptions.set_hdr_asked()
	check(not GfxHdr.should_ask(), "and only once")
	CoreOptions.reset()
	GfxHdr.test_screen = -1
	# What is laid over the picture knows whether that holds colours or amounts of light, also when it was made ready outside of the window (30 Dec: grey caves)
	for hdr in [false, true, false]:
		var window := SubViewport.new()
		window.use_hdr_2d = hdr
		var inside := Node3D.new()
		window.add_child(inside)
		add_child(window)
		var light := HdLight.new()
		inside.add_child(light)
		var m := light._over.material as ShaderMaterial
		check(light.linear == hdr and m.get_shader_parameter("linear_2d") == hdr and m.shader.resource_path.ends_with("hd_air_hdr.gdshader") == hdr, "over the picture with HDR %s: %s" % [hdr, m.shader.resource_path.get_file()])
		window.free()
	var fit := GfxFit.new()
	CoreOptions.reset()
	check(fit._easier(20.0) == "Deluxe Quality is now Medium, for a smooth picture." and CoreOptions.deluxe_quality() == 1, "a little too slow: one quality less")
	CoreOptions.reset()
	CoreOptions.set_graphics(CoreOptions.Graphics.DELUXE)
	check(CoreOptions.fits_itself(), "switching to Deluxe does not stop the automatic settings")
	fit._easier(40.0)
	check(CoreOptions.deluxe_quality() == 0 and CoreOptions.deluxe_share() == 100, "far too slow: Low at once")
	fit._easier(30.0)
	check(CoreOptions.deluxe_share() == 60 and CoreOptions.graphics() == CoreOptions.Graphics.DELUXE, "then the size that fits, in one go: %d" % CoreOptions.deluxe_share())
	fit._easier(60.0)
	check(CoreOptions.deluxe_share() == GfxFit.LEAST, "never smaller than that")
	fit._easier(60.0)
	check(CoreOptions.graphics() == CoreOptions.Graphics.CLASSIC and not CoreOptions.fits_itself(), "nothing helps: Classic, and who switches back is left alone")
	CoreOptions.reset()
	check(GfxFit.values_for(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "forward_plus", 16 << 30) == {}, "a real card starts with High")
	CoreOptions.set_deluxe_quality(1)
	GfxFit.test_small = true
	check(not CoreOptions.fits_itself() and GfxFit.only_when_hopeless(), "a quality chosen on built-in graphics is watched, but only for what cannot run")
	CoreOptions.let_it_fit()
	check(not GfxFit.only_when_hopeless(), "and not twice")
	GfxFit.test_small = false
	for old: Array in [[RenderingDevice.DEVICE_TYPE_OTHER, "gl_compatibility", 16], [RenderingDevice.DEVICE_TYPE_CPU, "forward_plus", 16], [RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "forward_plus", 4]]:
		check(GfxFit.values_for(old[0], old[1], old[2] << 30).get("graphics") == CoreOptions.Graphics.CLASSIC, "no Vulkan, no card or little memory: Classic")
	check(CoreOptions.graphics() == CoreOptions.Graphics.CLASSIC, "a new player starts with Classic")
	CoreOptions.set_graphics(CoreOptions.Graphics.DELUXE)
	CoreOptions.read_file()
	check(CoreOptions.graphics() == CoreOptions.Graphics.DELUXE, "Deluxe stays after a restart when a new player chose it")
	var old_file := ConfigFile.new()
	old_file.set_value("core", "graphics", 1)
	old_file.save(CoreOptions.settings_file)
	CoreOptions.read_file()
	check(CoreOptions.graphics() == CoreOptions.Graphics.CLASSIC, "options of an older version: Classic, once")
	CoreOptions.set_graphics(CoreOptions.Graphics.DELUXE)
	CoreOptions.read_file()
	check(CoreOptions.graphics() == CoreOptions.Graphics.DELUXE, "and only once")
	CoreOptions.reset()
	CoreOptions.fit({"deluxe_quality": 1, "deluxe_share": 75})
	check(CoreOptions.fits_itself() and CoreOptions.deluxe_quality() == 1 and CoreOptions.deluxe_share() == 75, "made easier, may go on")
	CoreOptions.set_deluxe_quality(3)
	CoreOptions.read_file()
	check(not CoreOptions.fits_itself() and CoreOptions.deluxe_quality() == 3 and CoreOptions.deluxe_share() == 100, "the player's own choice stays, also after a restart")
	CoreOptions.set_deluxe_quality(0)
	check(CoreOptions.fits_itself(), "Low asks for a faster picture: the size may still be fitted")
	CoreOptions.fit({"deluxe_share": 60})
	CoreOptions.set_deluxe_share(50)
	CoreOptions.read_file()
	check(not CoreOptions.fits_itself() and CoreOptions.deluxe_share() == 50, "the player's own size stays, also after a restart")
	CoreOptions.set_deluxe_quality(1)
	CoreOptions.set_deluxe_quality(0)
	check(not CoreOptions.fits_itself() and CoreOptions.deluxe_share() == 50, "and with another quality")
	CoreOptions.set_deluxe_share(1)
	check(CoreOptions.deluxe_share() == GfxFit.LEAST, "never smaller than that by hand either")
	for i in range(1, UiSettings.SHARES.size()):
		UiSettings.put("render", i)
		check(CoreOptions.deluxe_share() == UiSettings.SHARES[i] and UiSettings.num("render") == i, "the menu shows the size that was chosen: %d" % UiSettings.SHARES[i])
	UiSettings.put("render", 0)
	check(CoreOptions.fits_itself() and UiSettings.num("render") == 0, "automatic again")
	CoreOptions.fit({"deluxe_share": 60})
	CoreOptions.set_deluxe_quality(2)
	check(UiSettings.SHARES[UiSettings.num("render")] == 100 and CoreOptions.deluxe_share() == 100, "a higher quality by hand: full size")
	CoreOptions.set_deluxe_share(900)
	check(CoreOptions.deluxe_share() == 200, "never larger than twice the window")
	check(is_equal_approx(CoreOptions.share_of(200, Vector2(1920, 1080)), 2.0) and is_equal_approx(CoreOptions.share_of(200, Vector2(5120, 2880)), 1.5) and is_equal_approx(CoreOptions.share_of(50, Vector2(15360, 8640)), 0.5), "and never wider than 8K")
	CoreOptions.set_deluxe_share(100)
	check(CoreOptions.max_fps_for(CoreOptions.Fps.UNLIMITED, 240, 144.0) == 0, "unlimited")
	check(CoreOptions.max_fps_for(CoreOptions.Fps.MONITOR, 240, 143.98) == 144, "monitor")
	check(CoreOptions.max_fps_for(CoreOptions.Fps.CAP, 240, 144.0) == 240, "limit")
	CoreOptions.reset()


## Figures walk where the game has them, between the dots of the DS, too.
func test_own_places() -> void:
	var Actors := preload("res://scripts/core/hd/wii/actors.gd")
	var o := PackedInt32Array()
	o.resize(72)
	o[36] = 7
	o[41] = 100 * 4096 + 2048; o[42] = 50 * 4096
	o[44] = 101 * 4096; o[45] = 50 * 4096 + 1024
	check(Actors._own_places(o, 7) == [Vector2(100.5, -50), Vector2(101, -50.25)], "half dots count")
	check(Actors._own_places(o, 8).is_empty() and Actors._own_places(o, 0).is_empty(), "an unknown object has none")


func test_profile() -> void:
	for kind: String in [CoreNames.KEYBOARD, CoreNames.ADAPTER, CoreNames.GC_PAD, CoreNames.XBOX, CoreNames.PLAYSTATION, CoreNames.SWITCH, CoreNames.GENERIC]:
		var used := {}
		var start := CoreNames.default_bindings(kind)
		for action in CoreNames.ACTIONS:
			check(start.has(action) and start[action].size() == 2, "%s has two slots for %s" % [kind, action])
			for code: String in start[action]:
				if code != "":
					check(CoreNames.is_code(kind, code) and not used.has(code), "%s default %s for %s" % [kind, code, action])
					check(CoreNames.code_name(kind, code) != "", "name of %s on %s" % [code, kind])
					used[code] = true
	var p := CoreProfile.open("xbox_test", CoreNames.XBOX)
	check(p.bind("a", 1, "b15") == "", "bind a free button")
	check(p.bind("b", 1, "b1") == "a" and p.binding("a", 0) == "", "a button moves to its new action")
	check(p.bind("a", 0, "k32") == "" and p.binding("a", 0) == "", "a key does not fit on a pad")
	p.deadzone = 0.5
	p.rumble = false
	check(p.save(), "save")
	var q := CoreProfile.open("xbox_test", CoreNames.XBOX)
	check(q.bindings == p.bindings and q.deadzone == 0.5 and not q.rumble, "profile is read back")
	check(CoreProfile.open("xbox_test", CoreNames.SWITCH).binding("a", 1) == "", "not used for another kind of device")
	q.reset()
	check(q.binding("a", 0) == "b1" and q.rumble and q.deadzone == CoreProfile.DEADZONE, "reset")
	check(not CoreProfile.open("../../bad:name", CoreNames.XBOX).path().trim_prefix(CoreProfile.folder + "/").contains("/"), "safe file name")
	FileAccess.open(p.path(), FileAccess.WRITE).store_string("{ broken")
	check(CoreProfile.open("xbox_test", CoreNames.XBOX).binding("a", 0) == "b1", "broken file gives the defaults")
	FileAccess.open(p.path(), FileAccess.WRITE).store_string(JSON.stringify({"kind": "xbox", "deadzone": 77, "bindings": {"a": ["zz", 5], "b": "x", "y": ["b9"]}}))
	q = CoreProfile.open("xbox_test", CoreNames.XBOX)
	check(q.binding("a", 0) == "b1" and q.binding("b", 0) == "b0" and q.binding("y", 0) == "b9" and q.deadzone == CoreProfile.DEADZONE_MAX,
		"wrong values are ignored")


# ---------------------------------------------------------------- devices
func _device(kind: String, engine: FakeEngine, index := 0) -> CoreDevice:
	var d := CoreDevice.new()
	d.kind = kind
	d.index = index
	d.source = engine
	d.profile = CoreProfile.open("device_test_" + kind, kind)
	return d


func _bits(actions: Array) -> int:
	var bits := 0
	for a: String in actions:
		bits |= 1 << CoreNames.ACTIONS.find(a)
	return bits


func test_device() -> void:
	# Bit order against hw.h: PADB_A 1, B 2, SELECT 4, START 8, RIGHT 0x10, LEFT 0x20, UP 0x40, DOWN 0x80, R 0x100, L 0x200, X 0x400, Y 0x800.
	for pair: Array in [["a", 1], ["b", 2], ["select", 4], ["start", 8], ["right", 0x10], ["left", 0x20], ["up", 0x40], ["down", 0x80], ["r", 0x100],
			["l", 0x200], ["x", 0x400], ["y", 0x800]]:
		check(_bits([pair[0]]) == pair[1], "bit of %s" % pair[0])
	var engine := FakeEngine.new()
	var pad := _device(CoreNames.XBOX, engine)
	var directions := [["right"], ["right", "down"], ["down"], ["down", "left"], ["left"], ["left", "up"], ["up"], ["up", "right"]]
	for i in 32:
		var v := Vector2.from_angle(TAU * (i + 0.5) / 32.0) * 0.9
		engine.axes = {Vector2i(0, 0): v.x, Vector2i(0, 1): v.y}
		var want: Array = directions[roundi((i + 0.5) / 4.0) % 8]
		if v.y < 0.9 * CoreDevice.DOWN_SECTOR: want = want.filter(func(d: String) -> bool: return d != "down")      # down has to be meant
		check(pad.read_actions() == _bits(want), "stick direction %d is %s" % [i, want])
	engine.axes = {Vector2i(0, 0): 0.3, Vector2i(0, 1): 0.1}
	check(pad.read_actions() == 0, "inside the deadzone")
	engine.axes = {Vector2i(0, 4): 0.5, Vector2i(0, 5): 0.1}
	engine.buttons = {Vector2i(0, 1): true}
	check(pad.read_actions() == _bits(["l", "a"]), "trigger and button")

	var gc := _device(CoreNames.ADAPTER, engine)
	gc.raw = PackedInt32Array([1, 1 << 0 | 1 << 7, 100, 0, 0, 0, 0, 200])
	check(gc.read_actions() == _bits(["a", "up", "right", "r"]), "GameCube buttons")
	gc.raw = PackedInt32Array([1, 0, 0, -90, 0, 0, 0, 0])
	check(gc.read_actions() == _bits(["down"]), "GameCube stick down")
	gc.raw = PackedInt32Array()
	check(gc.read_actions() == 0, "no report yet")


func test_input() -> void:
	var engine := FakeEngine.new()
	var adapter := FakeAdapter.new()
	var input := CoreInput.new()
	var changes := []
	var on_change := func() -> void: changes.append(input.devices.size())
	input.devices_changed.connect(on_change)
	input.start(engine, adapter)
	check(input.devices.size() == 1 and input.devices[0].kind == CoreNames.KEYBOARD, "keyboard is always there")
	engine.keys = {KEY_RIGHT: true, KEY_SPACE: true}
	check(input.read_pads()[0] == _bits(["right", "b"]), "keyboard")
	engine.keys = {}

	# Hot-plug: an Xbox pad, a second one of the same model, a PlayStation pad and two adapter ports.
	engine.list = [0, 1, 4]
	engine.ids = {0: [0x045e, 0x0b12], 1: [0x045e, 0x0b12], 4: [0x054c, 0x0ce6]}
	engine.guids = {0: "xx", 1: "xx", 4: "ps"}
	engine.names = {0: "Xbox One Controller", 1: "Xbox One Controller", 4: "DualSense"}
	adapter.plug(0, [1, 1])
	adapter.plug(2, [2])
	input.poll()
	check(input.devices.map(func(d: CoreDevice) -> String: return d.kind) == [CoreNames.KEYBOARD, CoreNames.ADAPTER, CoreNames.ADAPTER, CoreNames.XBOX,
		CoreNames.XBOX, CoreNames.PLAYSTATION], "all devices in one list")
	check(input.devices[3].profile == input.devices[4].profile and input.devices[3].id != input.devices[4].id, "same model shares a profile")
	check(input.devices[1].can_rumble and not input.devices[2].can_rumble, "wireless GameCube controller has no motor")
	check(input.read_pads() == PackedInt32Array([_bits(["a"]), 0, 0, 0]), "every device plays")
	input.set_player("adapter1", 2)
	check(input.read_pads() == PackedInt32Array([0, _bits(["a"]), 0, 0]), "device for player 2")
	var again := CoreInput.new()
	again.start(engine, adapter)
	check(again.find("adapter1").player == 2, "player choice is remembered")
	input.set_player("adapter1", 0)

	# A pad that the engine has no table for: its buttons come in the maker's order, so it starts with other places.
	engine.list = [9]
	engine.names[9] = "USB Gamepad"
	engine.unknown[9] = true
	input.poll()
	engine.buttons = {Vector2i(9, 9): true, Vector2i(9, 1): true, Vector2i(9, 6): true}
	check(input.devices[-1].read_actions() == _bits(["start", "b", "l"]), "unknown pad: 10 is Start, 2 jumps, 7 is L")
	engine.buttons = {}

	# The engine shows the same adapter as a gamepad: only one of the two may be listed.
	engine.list = [0, 7]
	engine.ids[7] = [0x057e, 0x0337]
	input.poll()
	check(input.devices.size() == 4, "adapter is not listed twice")
	adapter.state = "searching"
	input.poll()
	check(input.devices[-1].kind == CoreNames.GC_PAD, "but it is used when our module does not have it")
	adapter.state = "connected"

	# Pulled out.
	engine.list = []
	adapter.plug(0, [])
	adapter.plug(2, [])
	changes.clear()
	input.poll()
	input.poll()
	check(input.devices.size() == 1 and changes == [1], "one signal when devices go away")
	input.devices_changed.disconnect(on_change)

	# A key pressed and released between two steps is seen exactly once.
	var e := InputEventKey.new()
	e.physical_keycode = KEY_SPACE
	e.pressed = true
	input.note_event(e)
	check(input.read_pads()[0] == _bits(["b"]) and input.read_pads()[0] == 0, "short key press")
	engine.keys = {KEY_TAB: true}
	input.read_pads()
	check(input.is_front_pressed("swap_screens"), "engine-side action")
	check(input.read_pads()[0] == 0 and not input.is_front_pressed("swap_screens"), "only when it goes down, and never sent to the game")
	engine.keys = {}

	# Rumble and sharing.
	adapter.plug(0, [1])
	input.poll()
	input.rumble(input.devices[1], 1.0, 0.0)
	check(adapter.motors[0], "motor on")
	input.poll()
	check(not adapter.motors[0], "motor stops by itself")
	input.devices[1].profile.rumble = false
	input.rumble(input.devices[1], 1.0, 1.0)
	check(not adapter.motors[0], "rumble switched off")
	input.set_focused(false)
	input.poll()
	check(not adapter.on and input.devices.size() == 1, "adapter is given back in the background")
	input.set_focused(true)
	check(adapter.on, "and taken again")
	CoreOptions.set_adapter(false)
	check(not adapter.on, "adapter option")
	CoreOptions.reset()


func test_capture() -> void:
	var engine := FakeEngine.new()
	var pad := _device(CoreNames.GENERIC, engine)
	var capture := CoreCapture.new()
	engine.buttons = {Vector2i(0, 0): true}          # still held from choosing the row
	engine.axes = {Vector2i(0, 4): -1.0}             # a trigger that rests at -1
	capture.start(pad)
	check(not capture.update(0.1), "held button is ignored")
	engine.buttons = {}
	check(not capture.update(0.1), "waiting")
	engine.buttons = {Vector2i(0, 0): true}
	check(capture.update(0.1) and capture.code == "b0", "pressed again counts")
	engine.buttons = {}
	capture.start(pad)
	engine.axes[Vector2i(0, 1)] = -0.8
	check(capture.update(0.1) and capture.code == "a1-", "stick direction")
	engine.axes = {}
	capture.start(pad)
	check(capture.update(100.0) and capture.code == "", "time runs out")
	var keyboard := _device(CoreNames.KEYBOARD, engine)
	capture.start(keyboard)
	var e := InputEventKey.new()
	e.physical_keycode = KEY_ESCAPE
	e.pressed = true
	check(capture.take_event(e) and capture.code == "k%d" % KEY_ESCAPE, "any key can be bound")
	check(not capture.take_event(e), "only one key")


func test_nav() -> void:
	var engine := FakeEngine.new()
	var nav := CoreUiNav.new()
	var pad := _device(CoreNames.SWITCH, engine)
	var devices: Array[CoreDevice] = [pad]
	engine.buttons = {Vector2i(0, 1): true}
	nav.update(devices, 0.016)
	check(nav._down.is_empty(), "button held from the last screen is ignored")
	engine.buttons = {}
	nav.update(devices, 0.016)
	engine.buttons = {Vector2i(0, 1): true}
	nav.update(devices, 0.016)
	check(nav._down.has("ui_accept"), "A is OK on a Switch controller")
	engine.buttons = {}
	engine.axes = {Vector2i(0, 1): 1.0}
	nav.update(devices, 0.016)
	check(nav._down.has("ui_down") and not nav._down.has("ui_accept"), "stick moves")
	engine.axes = {}
	nav.update(devices, 0.016)
	check(nav._down.is_empty(), "released")
	nav.free()


func test_audio_amount() -> void:
	# A sound card that is 0.3 % too slow or too fast: the buffer must neither run dry nor overflow in ten minutes.
	for card: float in [0.997, 1.0, 1.003]:
		var stored := CoreAudio.TARGET * CoreAudio.RATE
		var lowest := stored
		var highest := stored
		for i in 36000:
			stored += CoreAudio.PER_STEP - CoreAudio.PER_STEP * card * CoreAudio.speed_for(stored)
			lowest = minf(lowest, stored)
			highest = maxf(highest, stored)
		check(lowest > CoreAudio.PER_STEP and highest < CoreAudio.LENGTH * CoreAudio.RATE - CoreAudio.PER_STEP,
			"buffer stays between %d and %d samples" % [lowest, highest])
	check(CoreAudio.speed_for(0.0) >= 0.995 and CoreAudio.speed_for(1e9) <= 1.005, "speed change is small")


# ---------------------------------------------------------------- the controls screen, used with a controller only
## The sounds of the suits must not depend on how fast the PC draws: with fewer than 60 pictures per second they once began again and again.
class SuitCore extends RefCounted:
	var rows := PackedInt32Array()
	func set_suit_sounds(_on: bool) -> void: pass
	func get_lists() -> Dictionary: return {"deluxe": rows}

func test_suit_sounds() -> void:
	const Voice := preload("res://scripts/core/suit_voice.gd")
	const Sounds := preload("res://scripts/core/hd/wii/suit_sounds.gd")
	var full := {}
	for n: String in Sounds.NAMES: full[n] = AudioStreamWAV.new()
	check(Sounds.enough(full), "all sounds are enough")
	var less := full.duplicate()
	less.erase("SE_VOC_LU_PRPL_JUMP")
	check(Sounds.enough(less), "one voice may be missing")
	less.erase("SE_PLY_MSSB_FLYING")
	check(not Sounds.enough(less) and not Sounds.enough({}), "but nothing else")
	var plan := [[20, 60, 1], [60, 160, 2], [200, 420, 4], [420, 460, 5], [460, 478, 6], [478, 560, 7], [600, 640, 8]]       # from step, to step, move
	var first := {}
	for per in [1, 2, 3, 4]:
		var v := Voice.new()
		add_child(v)
		v._streams = full
		v.ready_now = true
		var c := SuitCore.new()
		var count := {}
		Voice.told = func(n: String, on: bool) -> void: if on: count[n] = count.get(n, 0) + 1
		var t := 0
		while t < 700:
			t += per
			c.rows = PackedInt32Array()
			for p: Array in plan: if t >= p[0] and t < p[1]: c.rows.append_array([3, 99, p[2] | (t - p[0]) << 8])
			if t >= 580 and t < 592: c.rows.append_array([4, 1, t - 580])
			v.step(c, 1.0, per)
		Voice.told = Callable()
		v.free()
		if per == 1: first = count
		check(count.get("SE_PLY_MSSB_FLYING") == 2 and count.get("SE_PLY_PRPL_JUMP") == 1 and count.get("SE_PLY_THROW_ICEBALL") == 1, "%d steps per picture: %s" % [per, count])
		check(count.size() == first.size() and count.keys().all(func(n: String) -> bool: return count[n] <= first[n]), "no sound more often than at full speed")


## Every word of a Toad comes from his own recordings, several of them in turn, and an older pack still has something for each.
class ToadCore extends SuitCore:
	func set_toad_voices(_on: bool) -> void: pass
	func get_lists() -> Dictionary: return {"voices": rows}

func test_toad_voices() -> void:
	const Voice := preload("res://scripts/core/suit_voice.gd")
	const Sounds := preload("res://scripts/core/hd/wii/suit_sounds.gd")
	var full := {}; var old := {}
	for job: Array in Sounds.jobs(): full[job[0] if job[1] == 1 else "%s~%d" % job] = AudioStreamWAV.new()
	for n: String in Sounds.NAMES: old[n] = AudioStreamWAV.new()
	for t: String in Sounds.TOADS: for w: String in Sounds.TOAD_WORDS: old[t + w] = AudioStreamWAV.new()
	check(Voice._worth(full) == 4 and Voice._worth(old) == 2, "a pack of before is known as one: %d %d" % [Voice._worth(full), Voice._worth(old)])
	var words := FileAccess.get_file_as_string("res://core/coop/coop_voices.cpp").get_slice("enum Voice {", 1).get_slice("}", 0).split(",")
	check(words.size() - 1 == Voice.WORDS.size(), "each voice of the core has a word: %d, %d" % [words.size() - 1, Voice.WORDS.size()])
	for streams: Dictionary in [full, old]:
		var v := Voice.new(); add_child(v)
		v._streams = streams; v.ready_now = true
		var c := ToadCore.new(); var heard := []
		Voice.told = func(n: String, on: bool) -> void: if on: heard.append(n)
		for toad in [1, 2]:
			for what: int in Voice.WORDS:
				heard.clear()
				for again in 6:
					c.rows = PackedInt32Array([what | toad << 8, 0]); v.step(c, 1.0, 40)
				check(heard.size() == 6 and heard.all(func(n: String) -> bool: return n.begins_with(Sounds.TOADS[toad - 1])), "voice %d of Toad %d: %s" % [what, toad, heard])
				if streams == full and Voice.WORDS[what] not in Sounds.ONE_TAKE: check(range(5).all(func(i: int) -> bool: return heard[i] != heard[i + 1]), "not the same recording twice: %s" % [heard])
		Voice.told = Callable(); v.free()


func test_controls_screen() -> void:
	var engine := FakeEngine.new()
	engine.list = [0]
	engine.ids = {0: [0x045e, 0x0b12]}
	engine.names = {0: "Xbox One Controller"}
	var adapter := FakeAdapter.new()
	var old: CoreInput = CoreInput._shared
	CoreInput._shared = CoreInput.new()
	CoreInput._shared.start(engine, adapter)
	var screen: CoreControls = load("res://scenes/core/controls.tscn").instantiate()
	screen._scale_before = []
	add_child(screen)
	screen._use_full_resolution()
	await _frames(3)
	check(screen.device.kind == CoreNames.XBOX, "a controller is chosen first")
	var button: Button = screen._buttons["up"][0]
	check(button.text == "D-pad up", "name of the button, %s" % button.text)

	# Walk with the D-pad to the first binding, like a player would.
	var steps := 0
	while get_viewport().gui_get_focus_owner() != button and steps < 12:
		await _tap(engine, 14 if get_viewport().gui_get_focus_owner().global_position.x < button.global_position.x - 5 else 11)
		steps += 1
	check(get_viewport().gui_get_focus_owner() == button, "first binding reached with the D-pad")
	await _tap(engine, 0)
	check(screen.capture.active, "A starts press-to-bind")
	engine.buttons[Vector2i(0, 15)] = true
	await _frames(2)
	engine.buttons.clear()
	await _frames(2)
	check(not screen.capture.active and screen.device.profile.binding("up", 0) == "b15" and button.text == "Share", "bound with the controller")
	await _tap(engine, 12)
	check(get_viewport().gui_get_focus_owner() == screen._buttons["down"][0], "the menu works again after binding")
	check(CoreProfile.open(screen.device.profile.id, CoreNames.XBOX).binding("up", 0) == "b15", "saved at once")

	screen._on_reset()
	check(screen.device.profile.binding("up", 0) == "b15", "reset asks first")
	screen._on_reset()
	check(screen.device.profile.binding("up", 0) == "b11", "reset")
	adapter.plug(1, [1])
	await _frames(2)
	check(screen._devices.get_child_count() == 3, "new device appears in the list")
	engine.list = []
	await _frames(2)
	check(screen.device.kind == CoreNames.ADAPTER, "another device is chosen when one is pulled out")
	var closed := [false]
	screen.closed.connect(func() -> void: closed[0] = true)
	await _frames(2)
	adapter.plug(1, [1, 2])
	await _frames(2)
	check(closed[0], "B closes the screen")
	screen.queue_free()
	await _frames(2)
	CoreInput._shared = old


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _tap(engine: FakeEngine, n: int) -> void:
	engine.buttons[Vector2i(0, n)] = true
	await _frames(2)
	engine.buttons.erase(Vector2i(0, n))
	await _frames(2)


# ---------------------------------------------------------------- the extension with the test picture core
func test_native() -> void:
	var fake := CoreNative.file_path("fake_core.exe")
	var core := CoreNative.new_core(fake)
	check(core != null, "test core opens")
	if core == null:
		return
	var rom := PackedByteArray()
	rom.resize(0x400)
	check(not core.load_rom(rom), "a file that is not the game is refused")
	for i in 6:
		rom[0x0c + i] = "A2DE01".to_ascii_buffer()[i]
	core.step(PackedInt32Array([1]), Vector2i(-1, -1))
	check(core.get_info().frame == 0, "no steps before a ROM is loaded")
	check(core.load_rom(rom) and core.get_info().running, "ROM accepted")
	for i in 10:
		core.step(PackedInt32Array([_bits(["right", "a"])]), Vector2i(20, 30))
	check(core.get_info().frame == 10, "10 steps")
	var state: Dictionary = core.get_state()
	check(state.players[0].x == 130 and state.star_coins == [true, false, false], "state arrives, %s" % state)
	core.step(PackedInt32Array([_bits(["right", "left"])]), Vector2i(-1, -1))
	check(core.get_state().players[0].x == 130, "left and right together do nothing")
	core.step(PackedInt32Array([1]), Vector2i(20, 30))
	var bottom: PackedByteArray = core.get_screen(1)
	check(bottom.size() == 256 * 192 * 4, "screen size")
	var image := Image.create_from_data(256, 192, false, Image.FORMAT_RGBA8, bottom)
	check(image.get_pixel(20, 100) == Color(1, 0, 0) and image.get_pixel(21, 100) != Color(1, 0, 0), "stylus cross in the right place and colour")
	core.set_muted(false)
	core.take_audio(-1)
	core.step(PackedInt32Array([1]), Vector2i(-1, -1))
	var sound: PackedVector2Array = core.take_audio(-1)
	check(sound.size() == 547 and absf(sound[5].x) > 0.05 and sound[5].x == sound[5].y, "tone")
	check(core.take_audio(-1).is_empty() and core.take_audio(999999).is_empty(), "nothing twice")
	var save: PackedByteArray = core.get_save()
	check(save.size() == 8192, "save data")
	save[3] = 77
	core.set_save(save)
	check(core.load_rom(rom) and core.get_info().frame == 0, "loading again starts fresh")
	core.step(PackedInt32Array([0]), Vector2i(-1, -1))
	check(core.get_save()[3] == 77, "save data is given to the new game")
	check(core.get_info().exchange_us > 0.0 and core.get_info().step_us > 0.0, "times are measured")
	check(core.get_lists().keys() == ["core"] and core.query(0, PackedInt32Array([0, 0, 1, 1])).is_empty(), "the test core has no lists")

	# Save files for a menu, without a running game
	var empty := PackedByteArray()
	empty.resize(8192)
	empty.fill(0xff)
	check(core.save_summary(empty, 0).state != "used" and core.save_summary(PackedByteArray(), 0).state != "used", "an empty save has no files")
	check(core.save_import(PackedByteArray([1, 2, 3])).is_empty(), "not a save file")
	check(core.start_file(2, 1, true) and not core.start_file(5, 0, true), "start with a file")
	core.step(PackedInt32Array([0x30c]), Vector2i(-1, -1))
	check(core.get_info().left, "the game says when it has left")

	# The adapter class, with one made-up report: port 2, A held, stick right.
	var adapter := CoreNative.new_adapter()
	check(adapter.get_status().state == "off", "adapter is off")
	if OS.has_environment("VD_NO_USB"):
		check(not adapter.set_enabled(true) and adapter.get_status().state == "off", "VD_NO_USB keeps it off")
	var report := PackedByteArray([0x21, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x14, 1, 0, 228, 128, 128, 128, 0, 0])
	report.resize(37)
	adapter.inject_report(report)
	var pads: PackedInt32Array = adapter.get_pads()
	check(pads.slice(8, 12) == PackedInt32Array([1, 1, 100, 0]) and pads[0] == 0, "report decoded, %s" % pads)

	# The runner: real time, no window. About 60 steps in one second.
	core = null
	var rom_file := CoreOptions.settings_file.get_base_dir() + "/test.nds"
	FileAccess.open(rom_file, FileAccess.WRITE).store_buffer(rom)
	OS.set_environment("VD_CORE_EXE", fake)
	OS.unset_environment("FIXTURE")
	CoreOptions.set_rom_path(rom_file)
	CoreOptions.set_fps_mode(CoreOptions.Fps.UNLIMITED)
	var player: CorePlayer = load("res://scenes/core/core_player.tscn").instantiate()
	add_child(player)
	check(player.is_running(), "runner starts, %s" % player.message.text)
	var t0 := Time.get_ticks_usec()
	await get_tree().create_timer(1.0).timeout
	var wanted := (Time.get_ticks_usec() - t0) * 60.0 / 1000000.0
	check(absf(player.steps_done + player.clock.dropped - wanted) <= 3.0, "60 steps per second, %d instead of %.1f" % [player.steps_done, wanted])
	player.paused = true
	var before := player.steps_done
	await get_tree().create_timer(0.2).timeout
	check(player.steps_done == before, "paused")
	player.paused = false
	await get_tree().create_timer(0.2).timeout
	check(player.steps_done - before in range(5, 16), "no catching up after a pause, %d" % (player.steps_done - before))
	# The same with sound. Only with the silent Dummy driver, which --headless uses.
	if AudioServer.get_driver_name() == "Dummy":
		player.audio.muted = false
		check(player.start(rom), "start with sound")
		await get_tree().create_timer(2.0).timeout   # the Dummy driver takes 93 ms at once, so the level has to rise first
		var refills := player.audio.refills
		var lost := player.clock.dropped
		await get_tree().create_timer(2.0).timeout
		var stored: int = player.audio._capacity - player.audio._playback.get_frames_available()
		check(player.audio.playing and player.audio.last_frames == 547, "sound of each step is taken")
		check(stored > 0 and stored < player.audio._capacity, "buffer level %d of %d" % [stored, player.audio._capacity])
		# A busy PC may stall this test. Then the steps that were lost explain the gap.
		check(player.audio.refills - refills <= player.clock.dropped - lost + 1, "no gaps, %d" % (player.audio.refills - refills))
		OS.delay_msec(300)
		await get_tree().create_timer(0.6).timeout
		stored = player.audio._capacity - player.audio._playback.get_frames_available()
		check(stored > CoreAudio.PER_STEP, "buffer is full again after a stall, %d" % stored)
		print("  sound buffer: %.0f ms of %.0f, speed %.4f, refills %d" % [stored / CoreAudio.RATE * 1000.0, player.audio._capacity / CoreAudio.RATE * 1000.0,
			player.audio.pitch_scale, player.audio.refills])
	# Save data: written when it changes, read again by the next game, the old one kept.
	player.stop()
	var bytes := PackedByteArray()
	bytes.resize(8192)
	bytes[9] = 42
	FileAccess.open(CorePlayer.save_file, FileAccess.WRITE).store_buffer(bytes)
	check(player.start(rom) and player.step() and player.core.get_save()[9] == 42, "the game gets the saved data")
	check(FileAccess.get_file_as_bytes(CorePlayer.save_file + ".bak") == bytes, "backup of the save")
	player._saved_hash = 0   # as if the game had written something
	player.stop()
	check(FileAccess.get_file_as_bytes(CorePlayer.save_file) == bytes, "saved again when the game ends")
	# The game's process crashes after 30 steps: a message, the window lives on, and Start begins again.
	var engine := FakeEngine.new()
	var old: CoreInput = CoreInput._shared
	CoreInput._shared = CoreInput.new()
	CoreInput._shared.start(engine, null)
	rom[0x100] = 1
	var reports := []
	player.crashed.connect(func(text: String) -> void: reports.append(text))
	check(player.start(rom), "start of a game that will crash")
	await get_tree().create_timer(1.0).timeout
	check(reports.size() == 1 and not player.is_running() and player.message.visible, "a crash is reported once")
	check(reports.size() == 1 and reports[0].contains("crash c0000005"), "with its reason, %s" % [reports])
	player._rom[0x100] = 0
	engine.keys = {KEY_ENTER: true}
	await _frames(3)
	engine.keys = {}
	for i in 80:                 # a busy PC needs longer for 30 steps
		await get_tree().create_timer(0.1).timeout
		if player.steps_done > 30: break
	check(player.is_running() and player.steps_done > 30 and not player.message.visible, "Start begins again, %d" % player.steps_done)
	CoreInput._shared = old
	player.queue_free()
	await _frames(2)
	CoreOptions.reset()


## Better models: which palette of the DS means the fire clothes (report of 27 Dec: big Mario kept them).
func test_fire_clothes() -> void:
	var w = load("res://scripts/core/hd/wii/players.gd").new()
	var body := {"name": "mario_model", "row": 0, "power": 1}
	var look := func(palette: int, power: int) -> bool:
		var q := PackedInt32Array(); q.resize(20)
		body.power = power
		return w._skins_of({"d3_batch": q, "d3_tex": PackedInt64Array([0, 0, palette])}, [body])[0]
	for i in 100: look.call(5, 1)
	var right := true
	for i in 40: right = right and not look.call(5, 2) and look.call(6, 2)      # he turns into Fire Mario: both by turns
	check(right, "while the form changes each palette keeps its meaning")
	for i in 100: right = right and look.call(6, 2)
	for i in 40: right = right and look.call(6, 1) and not look.call(5, 1)
	check(right, "and back again")
	for i in 5: look.call(7, 2)          # a new place: the first palette is seen while the form is still the old one
	var after := []
	for i in 100: after.append(look.call(7, 1))
	check(not after[-1] and after.count(true) == 0, "a palette seen in the middle of a change is not fire for good")
	for i in 100: look.call(7, 2)        # the game put another one into the same place
	check(look.call(7, 2), "and it can mean something else later")
	w.free()


## The castles of World 8 have rooms that a ? switch turns over: the copies are found, and in no other level.
## Half of the head of a Toad with the acorn is the other half mirrored: the file says so.
func test_mirrored_pictures() -> void:
	var d = load("res://scripts/core/hd/wii/dae.gd").new()
	var node := func(name: String, inside: Array, more := {}) -> Dictionary: return {">": name, "<": inside}.merged(more)
	var sampler: Dictionary = node.call("sampler2D", [node.call("wrap_s", [], {"text": " MIRROR "}), node.call("wrap_t", [], {"text": "WRAP"})])
	var ids := {"mat": node.call("material", [node.call("instance_effect", [], {"url": "#e"})]), "e": node.call("effect", [node.call("newparam", [sampler])]),
		"plain": node.call("material", [node.call("instance_effect", [], {"url": "#f"})]), "f": node.call("effect", [])}
	check(d._wrap_of(ids, "mat") == [2, 1], "a mirrored picture: %s" % [d._wrap_of(ids, "mat")])
	check(d._wrap_of(ids, "plain") == [1, 1], "nothing said: again from the start")


## Slopes of the newer games: as many steps as go in, each with what hangs down below it. They were read as plain blocks before 1.0.95.
func test_slopes_of_the_newer_games() -> void:
	# 0x90 climbs to the right: a step of two tiles (1, 2) and below it (3, 4)
	var data := PackedByteArray([0x90, 0, 10, 1, 0, 11, 1, 0xfe, 0x84, 4, 12, 1, 4, 13, 1, 0xfe, 0xff])
	var o: Dictionary = HdCourse._read_objects(data, PackedByteArray([0, 0, 0, 0]))[0]
	check(o.head == 0x90 and o.rows[0].size() == 1 and o.rows[1].size() == 1, "a slope with two parts")
	var c := HdCourse.new()
	c._put_slope(o, Rect2i(10, 10, 4, 3))
	var want := {Vector2i(10, 11): 266, Vector2i(11, 11): 267, Vector2i(10, 12): 268, Vector2i(11, 12): 269, Vector2i(12, 10): 266, Vector2i(13, 10): 267, Vector2i(12, 11): 268, Vector2i(13, 11): 269}
	check(c.cells == want, "two steps up to the right: %s" % [c.cells])
	c = HdCourse.new(); o.head = 0x93
	c._put_slope(o, Rect2i(0, 0, 4, 3))
	check(c.cells.get(Vector2i(2, 1)) == 266 and c.cells.get(Vector2i(2, 0)) == 268 and c.cells.get(Vector2i(0, 2)) == 266 and c.cells.get(Vector2i(0, 1)) == 268, "a ceiling that falls to the left: %s" % [c.cells])


## Ice that does not come out of the Wii U files is ours: no figure may be made for it, step after step (black and missing figures in 1.0.94).
class FakeIce extends RefCounted:
	var made := 0
	func available(_source: String) -> bool: return true
	func prepare(_key: String) -> void: pass
	func is_ready(_key: String) -> bool: return true
	func source_of(_key: String) -> String: return "wii"
	func character(_key: String) -> Node3D:
		made += 1
		return null

class FakeIceFeed extends RefCounted:
	var lists := {"deluxe": PackedInt32Array([2, 7, 100]), "state": PackedInt32Array([1]), "w_object": PackedInt32Array()}

func test_ice_of_other_files() -> void:
	var ice = load("res://scripts/core/hd/wii/frozen.gd").new()
	var from := FakeIce.new()
	var feed := FakeIceFeed.new()
	feed.lists.w_object.resize(36); feed.lists.w_object[0] = 7; feed.lists.w_object[1] = 0x53
	ice.library = from
	add_child(ice)
	for i in 30:
		feed.lists.state[0] = i
		ice.step(feed)
	check(from.made == 0 and ice.get_child_count() == 1, "ice: %d figures made for nothing, %d things" % [from.made, ice.get_child_count()])
	feed.lists.deluxe = PackedInt32Array()
	ice.step(feed)
	check(from.made == 0, "it breaks without pieces")
	ice.free()
	check(int(ProjectSettings.get_setting("rendering/limits/global_shader_variables/buffer_size")) >= 262144, "room for 16384 things with values of their own")


func test_rooms_turned_over() -> void:
	if not RomStore.is_ready() and OS.get_environment("VD_ROM") != "": RomStore.load_rom_path(OS.get_environment("VD_ROM"))
	if not RomStore.is_ready(): return
	var rom = load("res://scripts/port/nds_rom.gd").new()
	if rom.open(FileAccess.get_file_as_bytes(OS.get_environment("VD_ROM"))) != "": return
	var found := {}
	for world in "ABCDEFGH":
		for level in range(1, 13):
			for area in range(1, 5):
				var name := "%s%02d_%d" % [world, level, area]
				var c := HdCourse.open(name, rom.get_file, RomStore.level_table) if rom.get_file("/course/%s.bin" % name).size() > 0 else null
				if c and not c.turned.is_empty(): found[name] = c.turned
	print("rooms that can be turned over: ", found)
	check(found.has("H12_1") and Rect2i(512, 576, 512, 192) in found.H12_1, "the first room of the last castle")
	var w := HdWorld.new()
	var a := Node3D.new(); var far := Node3D.new(); far.set_meta("far", true); a.position = Vector3(10, 0, 0)
	w.add_child(a); w.add_child(far)
	w.turn(PI / 2.0, Vector3.ZERO)
	check(a.position.distance_to(Vector3(0, -10, 0)) < 0.01 and far.position == Vector3.ZERO, "clockwise, and the distance stays: %s" % a.position)
	w.turn(0.0, Vector3.ZERO, 4.0)
	check(a.position.distance_to(Vector3(6, 0, 0)) < 0.01, "then the copy to the right is shown")
	w.turn(0.0, Vector3.ZERO)
	check(a.position == Vector3(10, 0, 0), "and back")
	w.free()


## Things of the DS that are a flat picture and get a shape of their own: every name has one, and it is as large as the picture was.
func test_stand_ins() -> void:
	var StandIns := preload("res://scripts/core/hd/world/hd_stand_ins.gd")
	var shapes := HdShapes.new(HdTheme.open(["base"]))
	for n: String in StandIns.PARTS:
		var mesh: ArrayMesh = shapes.mesh(StandIns.PARTS[n][0])
		check(mesh != null and mesh.get_surface_count() > 0 and mesh.surface_get_material(0) != null, "%s has a shape" % n)
		check(StandIns.NEAR.any(func(x: String) -> bool: return n.contains(x)) or n in ["head1", "new_head"], "%s is looked for" % n)      # these two only come together with new_body
	for x: Array in [["frame_square", Vector2(48, 48)], ["frame_rect", Vector2(64, 32)], ["frame_tri", Vector2(45.5, 40.5)], ["rope_end", Vector2(15, 15)], ["pulley", Vector2(14, 14)], ["snow_lump", Vector2(28, 13)]]:
		var box: AABB = shapes.mesh(x[0]).get_aabb()
		check(absf(box.size.x - x[1].x) < 2.5 and absf(box.size.y - x[1].y) < 2.5, "%s is as large as on the DS: %s" % [x[0], box.size])
	var Ropes := preload("res://scripts/core/hd/world/hd_bending.gd")
	var rows := {10.0: Vector2(-104, -100), 58.0: Vector2(-124, -120), 106.0: Vector2(-104, -100)}      # lowest and highest dot at three places
	var got: Array = Ropes.points_of([10.0, 58.0, 106.0], rows)
	check(got[0] == 10.0 and got[1] == 106.0 and got[2].size() == Ropes.POINTS, "a rope from end to end")
	check(is_equal_approx(got[2][0], -102.0) and is_equal_approx(got[2][-1], -102.0) and absf(Array(got[2]).min() + 121.8) < 0.5, "it hangs through in the middle: %s" % Array(got[2]).min())
	var edge: Array = Ropes.points_of([10.0, 58.0, 106.0], rows, 1.0)
	check(is_equal_approx(edge[2][0], -100.0) and edge[3] == -124.0, "of snow the upper edge counts, and how far down it goes")
	for n: String in ["ends", "base", "heights", "bottom", "deep"]: check(("uniform float " + n) in Ropes.BEND, "the shader knows " + n)
	check(("heights[%d]" % Ropes.POINTS) in Ropes.BEND, "as many heights as the shader has")


## Goombas and Koopas: 8 or 16 pictures of the DS, each shown for several steps, become an even walk.
## Slabs and platforms are rebuilt out of the pictures the game draws. It leaves out those that lie outside of the picture.
func test_slabs() -> void:
	var Slabs := preload("res://scripts/core/hd/world/hd_slabs.gd")
	check(Slabs.shape_of(0xa8, 0x10173127) == [Vector2(128, 48), []], "slab of 8 x 3 tiles")
	check(Slabs.shape_of(0xa8, 0x0253e185) == [Vector2(96, 128), ["down"]], "slab with spikes below: they take one row")
	check(Slabs.shape_of(0xa8, 0x14001312) == [Vector2(32, 32), ["right"]], "slab with spikes on the right")
	check(Slabs.shape_of(0xa7, 0x2003) == [Vector2(64, 64), []], "lift of 4 x 4 tiles")
	var size := Vector2(128, 48); var at := Vector2(200, -300)
	var all := []
	for x: Array in [[0, 16], [16, 96], [112, 16]]:
		for y: Array in [[0, 8], [8, 32], [40, 8]]: all.append(Rect2(at + Vector2(x[0], y[0]), Vector2(x[1], y[1])))
	check(Slabs.whole(size, all, Vector2.ZERO) == Rect2(at, size), "a whole slab")
	check(Slabs.whole(size, [all[6], all[7], all[8]], Vector2(400, -280)) == Rect2(at, size), "only its right column, at the left edge")
	check(Slabs.whole(size, [all[0], all[1], all[2]], Vector2(100, -280)) == Rect2(at, size), "only its left column, at the right edge")
	check(Slabs.whole(size, [all[2], all[5], all[8]], Vector2(260, -200)) == Rect2(at, size), "only its upper row, at the lower edge")
	check(Slabs.whole(size, [all[3], all[4], all[5]], Vector2(260, -280)) == Rect2(at, size), "only its middle: wider than the picture")
	check(Slabs.whole(size, [Rect2(0, 0, 128, 16)], Vector2.ZERO) == Rect2(), "only spikes: not known")
	var quad := func(x: float, w: float, turn: float, k: float) -> PackedVector2Array:
		var t := Transform2D(turn, Vector2.ONE * k, 0.0, Vector2(500, -80))
		return PackedVector2Array([t * Vector2(x, 8), t * Vector2(x, -8), t * Vector2(x + w, -8), t * Vector2(x + w, 8)])
	for turn: float in [0.0, 0.3, -0.25]:
		for k: float in [1.0, 0.4, 1.3]:
			var parts := [quad.call(-48.0, 16.0, turn, k), quad.call(-32.0, 64.0, turn, k), quad.call(32.0, 16.0, turn, k)]
			var b: Array = Slabs.board(96.0, parts, Vector2(500, -80))
			check((b[0] as Vector2).distance_to(Vector2(500, -80)) < 0.05 and absf(b[1] - turn) < 0.001 and absf(b[2] - k) < 0.001, "a platform turned by %s, size %s" % [turn, k])
			b = Slabs.board(96.0, [parts[0]], Vector2(300, -80))
			check((b[0] as Vector2).distance_to(Vector2(500, -80)) < 0.05, "its left end at the right edge, %s %s" % [turn, k])
			b = Slabs.board(96.0, [parts[1], parts[2]], Vector2(700, -80))
			check((b[0] as Vector2).distance_to(Vector2(500, -80)) < 0.05, "its right part at the left edge, %s %s" % [turn, k])

	var Clouds := preload("res://scripts/core/hd/world/hd_soft_clouds.gd")
	check(Clouds.extent(272.0, 0xd, Vector2(36, 428), 0.0) == Vector2(0, 480), "a cloud of 480 dots, both ends outside of the picture")
	check(Clouds.extent(688.0, 1, Vector2(416, 476), 0.0) == Vector2(416, 512), "its right end outside")
	check(Clouds.extent(272.0, 0xd, Vector2(336, 480), 0.0) == Vector2(0, 480), "1-1: the gap behind it stays open when its left end is outside")
	check(Clouds.extent(288.0, 0, Vector2(1040, 1104), 1024.0) == Vector2(1040, 1104), "once around a level without ends")
	check(Clouds.extent(288.0, 0, Vector2(300, 500), 0.0) == Vector2(300, 500), "somewhere else: as it is seen")
	var high := Clouds.heights(PackedVector2Array([Vector2(30, 0), Vector2(60, 0), Vector2(72, -8), Vector2(84, 0), Vector2(100, 0)]), Vector2(0, 120))
	check(high.size() == 21 and high[0] == 0.0 and high[20] == 0.0 and high[12] == -8.0 and high[11] == -4.0, "heights: level outside, deepest under him")


## Trees of the map are told apart, and one keeps its box when others come into the game's list before it.
func test_map_trees() -> void:
	var list := func(at: Array) -> Array:
		var b := PackedInt32Array()
		b.resize(HdFeed.Batch.SIZE)
		b[HdFeed.Batch.VERTICES] = at.size() * 3
		b[HdFeed.Batch.INDICES] = at.size() * 3
		var place := PackedByteArray()
		var index := PackedByteArray()
		place.resize(at.size() * 36)
		index.resize(at.size() * 6)
		for i in at.size() * 3:
			place.encode_float(i * 12, at[i / 3] + [0.0, 8.0, 4.0][i % 3])
			place.encode_float(i * 12 + 4, [0.0, 0.0, 9.0][i % 3])
			index.encode_u16(i * 2, i)
		return HdMap._trees({"d3_place": place, "d3_index": index}, b, 0)
	var one: Array = list.call([50.0])
	var two: Array = list.call([10.0, 50.0])
	check(one.size() == 1 and two.size() == 2, "every tree by itself")
	check(one[0][0] == two[1][0] and one[0][0] == AABB(Vector3(50, 0, 0), Vector3(8, 9, 0)), "the same tree has the same box")
	check(two[1][1].size() == 6 and two[1][1].decode_u16(0) == 3, "with its own faces")


## A platform is drawn on whole dots and gets the rest of its place back. Who climbs behind a net is drawn behind it.
func test_exact_places_and_nets() -> void:
	var Slabs := preload("res://scripts/core/hd/world/hd_slabs.gd")
	check(Slabs.beyond_dots(100 * 4096 + 1024, 50 * 4096 + 1024) == Vector2(0.25, 0.75), "what the game cuts off, y up")
	check(Slabs.on_dots(Vector3(100.0, -51.5, 4)) and not Slabs.on_dots(Vector3(100.3, -51.5, 4)), "whole and half dots")
	var all := PackedInt32Array()
	for row: Array in [[1, 0x60, -4096, 0], [2, 0x60, 4096, 0], [3, 0x15, -4096, 0x71], [4, 0x15, -4096, 0x02], [5, 0x24, -4096, 0]]:
		var o := PackedInt32Array(); o.resize(36)
		o[0] = row[0]; o[1] = row[1]; o[7] = row[2]; o[31] = row[3]
		all.append_array(o)
	check(HdFeed.behind_nets(all) == [1, 3], "Koopas and the player on the far side, nobody else")
	all[3 * 36 + 5] = 1364 * 4096; all[3 * 36 + 6] = 2250 * 4096
	check(HdFeed.behind_nets(all, func(p: Vector2) -> bool: return p == Vector2(1364, 2248)) == [1, 3, 4], "and who jumps off it on that side")
	check(HdFeed.behind_nets(all, func(_p: Vector2) -> bool: return false) == [1, 3], "but not where no net is, for example in a door")
	all[2 * 36 + 7] = 0; all[2 * 36 + 14] = 0
	check(HdFeed.behind_nets(all) == [1, 3], "a gate has turned with the player: his depth is 0, and he looks at us")
	var there := HdFeed.new(); there.objects = all
	var row: Dictionary = HdRow.behind(there)
	check(row.keys() == [3] and absf(row[3].y + row[3].z - HdRow.WIRE) < 0.001 and row[3].x == 1.0, "he is one layer right behind the wire, Koopas are moved: %s" % row)
	all[2 * 36 + 14] = -32768
	check(HdFeed.behind_nets(all) == [1], "on this side of the net he looks away")
	var inner := func(c: Vector2i) -> bool: return Rect2i(73, 142, 12, 4).has_point(c)
	check(HdProps.gate_of(Vector2i(80, 144), inner) == Rect2i(73, 142, 12, 4) and HdProps.gate_of(Vector2i(73, 142), inner) == Rect2i(73, 142, 12, 4), "every tile in the frame of a gate finds the same frame")
	check(not HdProps.turns(0) and not HdProps.turns(0x8000) and HdProps.turns(0x4000) and HdProps.turns(-0x1000), "closed on both sides, and turning in between")


func test_no_jump_when_the_picture_changes() -> void:
	var Actors := preload("res://scripts/core/hd/wii/actors.gd")
	check(Actors.came_from(Vector2(100, -50), Vector2(101, -50), Vector2(94, -34)) == Vector2(100, -50), "from where it stood")
	check(Actors.danced(22, 5) == 0 and Actors.danced(21, 5) == 3 and Actors.danced(41, 15) == 6, "a Koopa dances also when its first picture was left out")
	var MapGround := preload("res://scripts/core/hd/wii/wiiu_map_ground.gd")
	check([Color("e83018"), Color("f08010"), Color("b850d0"), Color("30a860"), Color("f8f0d8")].map(func(c: Color) -> String: return MapGround.colour_name(c)) == ["", "orange", "purple", "green", "none"], "the colours of the mushrooms on the map")
	var Red := preload("res://scripts/core/hd/render/hd_map_block.gd")
	check(Red.reddened(Color("f0c000")).h < 0.02 and Red.reddened(Color("ffffff")) == Color("ffffff"), "the block of the map is red, its question mark stays white")
	check(Actors.danced(21, 22) == -1 and Actors.danced(22, 99) == -1 and Actors.danced(7, 6) == -1, "but only once, and not while he walks")
	check(Actors.came_from(Vector2(400, -50), Vector2(101, -50), Vector2(100, -50)) == Vector2(100, -50), "but not across the level")


func test_cap_in_the_hand() -> void:
	var pose = load("res://scripts/core/hd/wii/live_pose.gd").new()
	pose.neck_shift = [Vector3(1, 0, 0), Vector3(2, 0, 0)]
	check(pose.hand_shift(false, Vector3.ZERO) == Vector3(2, 0, 0), "without hands it goes with the head")
	pose._hands = [[], [[Vector3(10, 0, 0), Vector3(-4, 1, 0)], [Vector3(-10, 0, 0), Vector3(4, 1, 0)]]]
	check(pose.hand_shift(false, Vector3(18, 0, 0)).is_equal_approx(Vector3(-7, 1, 0)), "held by the nearer hand, and a little into it")
	check(pose.hand_shift(false, Vector3(-11, 0, 0)).is_equal_approx(Vector3(5, 1, 0)), "never through it")
	pose.free()


func test_in_the_door() -> void:
	var Carry := preload("res://scripts/core/hd/wii/carry_pose.gd")
	check(Carry.in_door("door_walk", Vector3(0, 0, -1), 200) == 0, "his back to us")
	check(Carry.in_door("run", Vector3(-1, 0, 0), 1) == 1 and Carry.in_door("door_walk", Vector3(-1, 0, -1), 5) == 1, "pushed into the middle of the door")
	check(Carry.in_door("run", Vector3(-1, 0, 0), 60) == -1 and Carry.in_door("door_walk", Vector3(1, 0, 0), 300) == -1, "on his way to it he runs and turns")
	check(Carry.in_door("jump", Vector3(0, 0, -1), 2) == -1, "and nothing else is touched")
	check(Carry._of_him("mario_model\tall_root\tskl_root") and Carry._of_him("small_head_cap\tx") and Carry._of_him("luigi_head_nocap\tx") and not Carry._of_him("W_tobira\tx"), "the door itself stays where it is")


func test_goal_and_shapes() -> void:
	var Goal := preload("res://scripts/core/hd/world/hd_flat_things.gd")
	check(not Goal.rises(-352.0, 304 * 4096) and not Goal.rises(-352.0, -304 * 4096), "the flag on the castle waits 48 dots lower and is not shown")
	check(Goal.rises(-351.0, -304 * 4096) and Goal.rises(-304.0, 304 * 4096), "as soon as it moves it is there")
	var gate := Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(864.0, -864.0, 96.0))      # as the game has it: 160 dots behind the player, only to sort it
	var level: Transform3D = Goal.pressed(gate, Vector3(0.0, 0.0, -HdFeed.PLAY_Z)); var seen: Transform3D = Goal.pressed(Transform3D(gate.basis, Vector3(64.0, 32.0, 96.0 - 1024.0)), Vector3(800.0, -896.0, 1024.0 - HdFeed.PLAY_Z))
	check(absf(level.origin.z - HdFeed.depth(96.0)) < 0.001 and level.origin.z < 5.0 and level.origin.z > -2.0, "a turning gate stands at the wall, not 96 dots before it: %.2f" % level.origin.z)
	check(seen.origin.distance_to(level.origin) < 0.001 and level.basis.is_equal_approx(gate.basis), "the same place whether the game gives it in the level or as its camera sees it")
	var Shapes := preload("res://scripts/core/hd/wii/wiiu_shapes.gd")
	var three := [[Vector3(0, 0, 0), Vector3.BACK, Vector2(0, 0)], [Vector3(10, 0, 0), Vector3.BACK, Vector2(1, 0)], [Vector3(0, 10, 0), Vector3.BACK, Vector2(0, 1)]]
	var low: Array = Shapes._cut(three, 5.0, -1.0, 1); var high: Array = Shapes._cut(three, 5.0, 1.0, 1)
	check(low.size() == 4 and high.size() == 3, "a triangle cut in two: %d and %d corners" % [low.size(), high.size()])
	check(low.all(func(c: Array) -> bool: return c[0].y <= 5.0001) and high.all(func(c: Array) -> bool: return c[0].y >= 4.9999), "each on its side")
	check(high.all(func(c: Array) -> bool: return absf(c[2].y - c[0].y / 10.0) < 0.0001), "the picture on it is cut at the same place")
	var by := {}
	Shapes._take(by, ["m", null, PackedVector3Array([three[0][0], three[1][0], three[2][0]]), PackedVector3Array(), PackedVector2Array(), PackedInt32Array([0, 1, 2]), [1, 1], "", false], Transform3D.IDENTITY, Vector2(3.2, INF), 0)
	check(by.m[1].size() == 3 and Array(by.m[1]).all(func(v: Vector3) -> bool: return v.x > 3.19), "only what lies right of a line")


func test_open_sides_of_narrow_rooms() -> void:
	var w := HdWorld.new(); var c := HdCourse.new()
	c.views = [Rect2i(0, 0, 256, 192)]; c.tileset = "toride"; c.cells = {Vector2i(0, 5): 256, Vector2i(3, 9): 256}
	w.course = c
	var ground := func(id: int) -> bool: return id >= 256
	var all := w._with_sides(ground)
	check(all.has(Vector2i(-1, 2)) and all.has(Vector2i(16, 2)) and all.has(Vector2i(23, 11)), "a tower room without walls gets some at both sides")
	check(not all.has(Vector2i(5, 5)) and c.cells.size() == 2, "nothing is changed inside of it")
	w._take_sides(ground)
	check(c.cells.size() > 2 and c.all_around({Vector2i(-1, 2): 0, Vector2i(16, 2): 0, Vector2i(3, 9): 0}) == {Vector2i(3, 9): 0}, "and the game, which has nothing there, does not take the walls away again")
	var narrow := HdCourse.new(); narrow.cells = {Vector2i(0, 5): 7, Vector2i(1, 5): 7, Vector2i(15, 5): 9}; narrow.make_ring(16)      # 8-6, as wide as the DS picture
	check(narrow.cells.get(Vector2i(16, 5)) == 7 and narrow.cells.get(Vector2i(-1, 5)) == 9 and narrow.cells.get(Vector2i(33, 5)) == 7 and narrow.cells.get(Vector2i(-32, 5)) == 7, "a narrow ring goes on as far as a wide picture looks")
	var game := HdFeed.new(); var row := PackedInt32Array([-16, 5, 48, 1])
	for x in range(-16, 32): row.append({0: 7, 1: 7, 15: 9}.get(x, 0))      # the game has every tile once
	row.append(0); game.lists = {"level_tiles": row.duplicate()}
	check(narrow.all_around(game.tiles_unlike(narrow.cells)).is_empty(), "what the game does not have beside its ring is no change")
	row[4 + 16 + 15] = 0; game.lists = {"level_tiles": row.duplicate()}
	var hit: Dictionary = narrow.all_around(game.tiles_unlike(narrow.cells))
	check(hit.get(Vector2i(15, 5), 1) == 0 and hit.get(Vector2i(-1, 5), 1) == 0 and hit.get(Vector2i(31, 5), 1) == 0 and not hit.has(Vector2i(0, 5)), "a block that is gone is gone on all sides: %s" % hit)
	c.fill = {}
	c.tileset = "kaigan"; c.cells = {Vector2i(15, 10): 272, Vector2i(15, 11): 256}
	all = w._with_sides(ground)
	check(not all.has(Vector2i(-1, 8)) and w._open_air.has(Vector2i(-1, 8)), "at the sea its sides stay open")
	check(all.get(Vector2i(-1, 10), 0) == HdWorld.SHORE and all.get(Vector2i(-1, 11), 0) == HdWorld.EARTH, "and the same land lies at the other side: %s" % [all.get(Vector2i(-1, 10), 0)])
	w.free()


func test_platforms_of_a_wheel() -> void:
	var Slabs := preload("res://scripts/core/hd/world/hd_slabs.gd")
	var half := func(x: float, y: float) -> PackedVector2Array: return PackedVector2Array([Vector2(x, y), Vector2(x + 16, y), Vector2(x + 16, y + 16), Vector2(x, y + 16)])
	var both: Array = Slabs.pairs_of([half.call(0, 0), half.call(100, 40), half.call(50, 90), half.call(16, 0), half.call(116, 40), half.call(66, 90)])
	check(both == [Rect2(0, 0, 32, 16), Rect2(100, 40, 32, 16), Rect2(50, 90, 32, 16)], "six halves are three platforms: %s" % [both])
	var Stand := preload("res://scripts/core/hd/world/hd_stand_ins.gd")
	check(Stand.PARTS.I_hatena_block[0] == "used@red" and "I_hatena_block" in Stand.WHOLE, "the red ? block that somebody has hit is one of ours, too")


func test_joints_of_blocks() -> void:
	var Things := preload("res://scripts/core/hd/world/hd_things.gd")
	check(Things.joints([Vector2i(3, 4), Vector2i(4, 4), Vector2i(3, 5), Vector2i(4, 5), Vector2i(4, 6), Vector2i(9, 9)]) == [Vector2i(4, 5)], "only where four blocks meet there is a hole to be filled")
	check(Things.joints([Vector2i(3, 4), Vector2i(4, 4), Vector2i(4, 5)]).is_empty(), "one of them is broken: nothing stays")
	var beside := {Vector2i(5, 5): 300, Vector2i(6, 5): 256, Vector2i(6, 6): 256, Vector2i(4, 5): 256}
	check(Things.meets(beside, Vector2i(5, 5), Vector2i.LEFT, {300: Vector2i.RIGHT}) and not Things.meets(beside, Vector2i(5, 5), Vector2i.RIGHT, {300: Vector2i.RIGHT}), "a lying pipe goes into the ground, but only where there is some beside both of its tiles")
	var Pipes := preload("res://scripts/core/hd/world/hd_loose_pipes.gd")
	check(Pipes.below(Vector2(1136, -3056)) == Vector2i(70, 191) and Pipes.below(Vector2(1136, -3055)) == Vector2i(70, 191), "the tile below the end of a pipe")


func test_walk() -> void:
	var a = load("res://scripts/core/hd/wii/actors.gd").new()
	for long: int in [3, 5, 8]:
		var r := {}
		var most := 0.0; var least := 1.0; var before := -1.0; var ends_right := true
		for i in long * 40:
			a._step = 1000 + i
			var p: float = a._walk(r, i / long % 8, 8)
			if i > long * 3:
				var by := fposmod(p - before + 0.5, 1.0) - 0.5
				most = maxf(most, by); least = minf(least, by)
				if i % long == 0: ends_right = ends_right and is_equal_approx(fposmod(p, 1.0), i / long % 8 / 8.0)
			before = p
		check(most - least < 0.002 and is_equal_approx(snappedf(most, 0.0001), snappedf(1.0 / 8.0 / long, 0.0001)), "a picture for %d steps: even, %.4f to %.4f" % [long, least, most])
		check(ends_right, "and in time with the DS")
	var stands := {}
	for i in 100: a._step = i; a._walk(stands, mini(i / 4, 5), 8)
	var here: float = a._walk(stands, 5, 8)
	a._step = 130
	check(is_equal_approx(a._walk(stands, 5, 8), here), "who stands still does not walk on")
	a.free()


## The engine draws the depth first and then only colours the dots whose depth is exactly the same. On one Radeon the two differed by a hair:
## holes in the leaves and hills of the map, with the background in them (report of 31 Dec). Without this pass the colours bring their own depth.
func test_no_holes() -> void:
	check(ProjectSettings.get_setting("rendering/driver/depth_prepass/enable") == false, "no depth pass of its own before the colours")


## The music in our menus is in the player's game file, and its first notes sound
func test_menu_music() -> void:
	if not RomStore.is_ready() and OS.get_environment("VD_ROM") != "": RomStore.load_rom_path(OS.get_environment("VD_ROM"))
	for i in 600:
		if RomStore.is_ready() or OS.get_environment("VD_ROM") == "": break
		await get_tree().process_frame
	if not RomStore.is_ready() and OS.get_environment("VD_ROM") != "": RomStore.load_rom_path(OS.get_environment("VD_ROM"))
	for i in 600:
		if RomStore.is_ready() or OS.get_environment("VD_ROM") == "": break
		await get_tree().process_frame
	if not RomStore.is_ready(): return
	check(PortSound.ensure_loaded() and PortSound._seq_names.has(MenuMusic.SONG), "the music of the menus is in the game file")
	var s := PortSound.new(); add_child(s); s.play_bgm(MenuMusic.SONG)
	var most := 0
	for i in 90:
		await get_tree().create_timer(0.02).timeout
		most = maxi(most, s._voices.filter(func(v: Dictionary) -> bool: return v.on).size())
	check(most > 1, "%d voices of it sound" % most)
	s.stop_bgm(false)
	check(s._voices.all(func(v: Dictionary) -> bool: return not v.on), "and it is silent at once when a game begins")
	s.queue_free()
