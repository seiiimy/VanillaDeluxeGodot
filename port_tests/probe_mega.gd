extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var b := NsmbLevelBuilder.new(RomStore.get_file)
	var d := b.build(NsmbLevelBuilder.LEVEL_1_1_BONUS)
	var cs := []
	for c in d.coins: cs.append(Vector2(c) * 16)
	print("coins ", cs)
	print("view3 ", d.view, " size ", d.size_tiles)
	var d1 := b.build()
	print("view1 ", d1.view, " size ", d1.size_tiles)
	for q in d.qblocks: print("q ", q)
	for q in d.bricks: print("brick ", q)
	for c in b._last_cells if b.get("_last_cells") else []: pass
	for s in d.sprites: print("spr ", s)
	get_tree().quit()
