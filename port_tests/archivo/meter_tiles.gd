extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var g := NdsRom.lz77(RomStore.get_file("/uiStudio/UI_O_1P_game_in_u_ncg.bin"))
	var p := NdsRom.lz77(RomStore.get_file("/uiStudio/UI_O_1P_game_in_o_ud_ncl.bin"))
	var total := g.size() / 32
	print("tiles ", total)
	var cols := 32
	var rows := (total - 260) / cols + 1
	var img := Image.create_empty(cols * 8, rows * 8 * 1, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.4, 0.4, 0.4))
	for t in range(260, total):
		var tex := PortHud.obj4(g, p, t * 32, 8, 8, int(OS.get_environment("PAL")))
		img.blit_rect(tex.get_image(), Rect2i(0, 0, 8, 8), Vector2i(((t - 260) % cols) * 8, ((t - 260) / cols) * 8))
	img.save_png("/tmp/tiles_%s.png" % OS.get_environment("PAL"))
	get_tree().quit()
