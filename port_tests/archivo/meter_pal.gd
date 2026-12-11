extends Node
## Vuelca los estados de llenado del medidor con cada paleta (0..15) a /tmp/meter_pal.png
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var g := NdsRom.lz77(RomStore.get_file("/uiStudio/UI_O_1P_game_in_u_ncg.bin"))
	var p := NdsRom.lz77(RomStore.get_file("/uiStudio/UI_O_1P_game_in_o_ud_ncl.bin"))
	var img := Image.create_empty(32 * 7, 16 * 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.3, 0.3, 0.3))
	var steps := [0, 1, 3, 6, 10, 15, 20]
	for pal in 16:
		for k in steps.size():
			var t := PortHud.obj4(g, p, (104 + steps[k] * 8) * 32, 32, 16, pal)
			img.blit_rect(t.get_image(), Rect2i(0, 0, 32, 16), Vector2i(k * 32, pal * 16))
	img.save_png("/tmp/meter_pal.png")
	print("palette size ", p.size() / 32)
	get_tree().quit()
