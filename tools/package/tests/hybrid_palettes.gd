extends Node
# VD_ROM=<your DS ROM> WIIU_DIR=<your imported Wii U files> godot --headless res://tools/package/tests/hybrid_palettes.tscn
const Tiles = preload("res://scripts/core/hd/wii/tiles.gd")
const Library = preload("res://scripts/core/hd/wii/library.gd")
const Paint = preload("res://scripts/core/hd/wii/wiiu_paint.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",label)
		failures += 1

func _ready() -> void: call_deferred("_test")

func _test() -> void:
	var bytes := FileAccess.get_file_as_bytes(OS.get_environment("VD_ROM"))
	var rom := NdsRom.new()
	if rom.open(bytes) != "":
		printerr("Set VD_ROM to a valid DS ROM")
		get_tree().quit(2); return
	var h := HybridView.new()
	add_child(h)
	h.open(bytes)
	h.actors.set_process(false)
	if not h.actors.library.available("wiiu"):
		printerr("Set WIIU_DIR to your imported Wii U files")
		h.queue_free(); await get_tree().process_frame; get_tree().quit(2); return
	var expected := {"A01_1":"", "A02_1":"blue", "A02_2":"", "A02_3":"blue", "E01_1":"silver", "H05_1":"orange"}
	for area in expected:
		check(HybridView.area_block_palette(rom.get_file("/course/%s.bin" % area)) == expected[area], area+" reads original area header palette")
	check(HybridView.area_block_palette(PackedByteArray()) == "unknown","missing header retains DS brick art")
	for pal in ["", "blue", "orange", "silver","unknown"]:
		check(HybridView.block_key("hatena_anime",pal) == "hatena_anime","question animation does not change")
	for i in [34,35,41,45,104,105,106]:
		check(HybridView.coin_tile(i) == "x:coin","palette changes cannot turn a gold coin into a brick")
	var tiler = Tiles.open(Library.folder_of("wiiu",h.actors.library._roots.wiiu))
	if not tiler:
		printerr("No imported course_res_pack/1-1.szs")
		h.queue_free(); await get_tree().process_frame; get_tree().quit(2); return
	var faces: Dictionary = tiler.hybrid_faces()
	for name in ["block_anime","used","hatena_anime","blue:block_anime","blue:used","orange:block_anime","silver:block_anime","silver:used"]:
		check(faces.has(name),name+" decoded from genuine Wii U import")
	if not faces.has("blue:block_anime"):
		h.queue_free(); await get_tree().process_frame; get_tree().quit(1); return
	var underground: Image = tiler.sheet("block_anime",Tiles.UNDERGROUND)
	check(underground != null,"actual underground alternate texture is present in the import")
	if underground:
		check(underground.get_data() != (faces.block_anime as Image).get_data(),"underground texture differs from standard art")
		var painted := Paint.paint_image(underground,Paint.BLUE[0])
		check((faces["blue:block_anime"] as Image).get_data() == painted.get_data(),"uses genuine underground art plus exact Wii U/DS palette")
	var avg: Image = faces["blue:block_anime"].duplicate()
	avg.resize(1,1,Image.INTERPOLATE_LANCZOS)
	var p := avg.get_pixel(0,0)
	print("Blue animated texture average: ",p)
	check(p.b > p.r*1.2 and p.b > p.g,"underground brick really looks blue")
	check((faces.hatena_anime as Image).get_data() == tiler.sheet("hatena_anime").get_data(),"original question animation unchanged byte for byte")
	var late := Time.get_ticks_msec() + 45000
	while h._tiles_task >= 0 and not WorkerThreadPool.is_task_completed(h._tiles_task) and Time.get_ticks_msec() < late:
		await get_tree().process_frame
	h._tiles_ready()
	if not h.tile_textures.has("blue:block_anime"):
		printerr("Hybrid's tile worker did not finish")
		get_tree().quit(1); return
	print("Hybrid blue textures ready")
	var block := PackedByteArray()
	block.resize(256+128*4+96)
	block.encode_u32(32,256)
	# BG2 is the authentic DS level layer; other scrolling backgrounds are scenery.
	var layer := 256+2*128
	for n in 4:
		var base := 256+n*128
		block.encode_s32(base,1)
		block.encode_s32(base+4,4 if n == 2 else 2)
		block.encode_s32(base+16,1)
	block.encode_s32(layer+24,1)
	var raw := PackedInt32Array()
	var loaded = h.actors.library.character("x:coin",true)
	check(loaded != null,"genuine gold model available for cell mask")
	if loaded: loaded.free()
	# The production layer reads cells, selects face, and reuses the same palette in hit history and subsequent frames.
	h.feed.area_name = "A02_1"
	h.feed.lists = {"level_tiles":PackedInt32Array([0,0,5,1,80,24,64,1,34,0])}
	h._blocks_and_coins(block,raw)
	check(h.stage_count == 3 and h._active_cells.get(Vector2i.ZERO) == "blue:block_anime","main 1-2 brick uses blue actor sheet")
	check(h.tiles[0].texture == h.tile_textures["blue:block_anime"],"actual drawn brick uses blue texture")
	check(h.tiles[1].texture == h.tile_textures["blue:used"] and h.tiles[1].region_rect.position.y == 2.0,"used block blue, never selects animation frame out of range")
	check(h.tile_mask == PackedInt32Array([0,0,5,1,0,0,2,1,1,1,0,1]),"only actual brick, used, question and gold coin cells masked, on authentic level layer 2")
	# Model shader uses the same header, indexing the exact level coordinate. Adjacent scenery and
	# other hardware layers stay entirely untouched, even when the hardware tile map has wrapped.
	block.encode_s32(layer+64,-32*4096); block.encode_s32(layer+68,-16*4096)
	var translated := HybridView.mask_for_cells(block,h.feed.lists.level_tiles,Vector2.ZERO)
	check(translated.slice(4,7) == PackedInt32Array([32,16,2]),"whole-cell wrap offset taken from the native layer, never another background")
	check(HybridView.mask_cell_index(h.tile_mask,Vector2i(-1,0)) == -1 and HybridView.mask_cell_index(h.tile_mask,Vector2i(5,0)) == -1,"adjacent/outside cells are not masked")
	for cell in [Vector2i(0,0),Vector2i(2,0),Vector2i(3,0),Vector2i(4,0)]:
		var k := HybridView.mask_cell_index(h.tile_mask,cell)
		check(k >= 7 and h.tile_mask[k] == (0 if cell.x == 3 else 1),"exact cropped cell "+str(cell))
	block.encode_s32(layer+64,0); block.encode_s32(layer+68,0)
	# Imported replacements missing or a frame without a confidently mapped ground layer must
	# leave every corresponding native pixel alone.
	var saved_tex: Texture2D = h.tile_textures["blue:block_anime"]
	h.tile_textures.erase("blue:block_anime")
	h._blocks_and_coins(block,raw)
	check(h.stage_count == 2 and h.tile_mask[7] == 0 and h.tile_mask[8] == 1 and h.tile_mask[10] == 0,"missing blue brick leaves that native cell and neighbors untouched")
	h.tile_textures["blue:block_anime"] = saved_tex
	block.encode_s32(layer+64,4096)
	h._blocks_and_coins(block,raw)
	check(h.stage_count == 0 and h.tile_mask.is_empty(),"uncertain sub-tile alignment retains all native art; no doubled static overdraw")
	block.encode_s32(layer+64,0)
	h._blocks_and_coins(block,raw)
	# A hit sprite must hide its exact native quad and the used-block tile beneath it, only while
	# the actual bounce replacement exists. Encode the genuine ClassicSprite wire layout.
	var group := 256+128*4
	block.encode_u32(36,1); block.encode_u32(40,group)
	block.encode_s32(group+8,16); block.encode_s32(group+12,16)
	block.encode_s32(group+20,-2*4096); block.encode_s32(group+32,16); block.encode_s32(group+36,16)
	block.encode_s32(group+44,1); block.encode_u32(group+84,77); block.encode_float(group+80,1.0)
	raw.resize(HdSprites.Col.SIZE)
	raw[HdSprites.Col.OBJECT] = 77; raw[HdSprites.Col.KIND] = 0xf0
	raw[HdSprites.Col.Y] = -2*4096; raw[HdSprites.Col.LAST_Y] = -2*4096
	raw[HdSprites.Col.W] = 16; raw[HdSprites.Col.H] = 16
	raw[HdSprites.Col.BOX_W] = 16; raw[HdSprites.Col.BOX_H] = 16; raw[HdSprites.Col.PRIORITY] = 1
	h.actors.small._look[777] = {"box":Rect2i(0,0,16,16),"full":1.0,"white":0,"most":0.0}
	h.feed.step += 1
	h.feed.lists = {"level_tiles":PackedInt32Array([0,0,5,1,24,24,64,1,34,0]),"w_sprite_key":PackedInt64Array([777])}
	h._blocks_and_coins(block,raw)
	check(h.bounce_count == 1 and block.decode_float(group+80) == 0.0,"actual bounce hides exactly its OAM quad")
	check(h.tile_mask[7] == 1 and h.tiles[0].texture == saved_tex and h.tile_mask[10] == 0,"bouncing blue brick masks used base while leaving adjacent ordinary tile")
	raw.clear()
	block.encode_u32(36,0)
	h.feed.step += 1
	h.feed.lists = {"level_tiles":PackedInt32Array([0,0,5,1,24,24,64,1,34,0])}
	h._blocks_and_coins(block,raw)
	check(h.bounce_count == 0 and h.tile_mask[7] == 1 and h.tiles[0].texture == h.tile_textures["blue:used"],"after hit ends the correctly masked static used block returns")
	h.feed.step += 1
	h.feed.lists = {"level_tiles":PackedInt32Array([0,0,5,1,80,24,64,1,34,0])}
	h._blocks_and_coins(block,raw)
	h.feed.step += 1
	h.feed.lists = {"level_tiles":PackedInt32Array([0,0,5,1,0,24,64,1,34,0])}
	h._blocks_and_coins(block,raw)
	check(h._gone_cells.get(Vector2i.ZERO,[""])[0] == "blue:block_anime","hit-bounce retains blue brick's animation key")
	h.feed.area_name = "A02_2"
	h.feed.step += 1
	h.feed.lists = {"level_tiles":PackedInt32Array([0,0,5,1,80,24,64,1,34,0])}
	h._blocks_and_coins(block,raw)
	check(h.tiles[0].texture == h.tile_textures.block_anime,"pipe or area switch restores normal bricks")
	check(h._gone_cells.is_empty(),"old-area blue hit state was cleared")
	for key in ["x:coin","x:coin_blue","x:coin_red"]:
		var c = h.actors.library.character(key,true)
		check(c != null,key+" genuine import")
		if not c: continue
		c.free()
		for f in [0.0,0.25,0.5,0.75]:
			var centre := Vector3(8,-8,0)
			h.feed.time = f
			h.coin_counts.clear()
			check(h._coin(centre,key),key+" actual imported coin visual")
			var coin: Node3D = h.coins[key][0]
			var box: AABB = coin.transform * (h._coin_bounds[key] as AABB)
			check(box.position.y >= -15.501 and box.end.y <= -0.499,key+" fits original 16px cell with half-pixel clearance")
			check(absf(box.get_center().y-centre.y)<0.001,key+" stays centred during its original rotation")
	print("Hybrid palette and coin tests: %d checks, %d failures" % [checks,failures])
	h.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
