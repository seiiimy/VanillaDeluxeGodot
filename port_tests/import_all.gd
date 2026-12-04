extends Node
## Importa todas las zonas del ROM con el mismo cargador y escribe OUT (CSV):
## zona, ok, ms, tamaño en tiles, sólidos, sprites, fondos, aproximaciones, error
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var out := FileAccess.open(OS.get_environment("OUT"), FileAccess.WRITE)
	out.store_line("zona,ok,ms,ancho,alto,solidos,sprites,fondos,aproximaciones")
	var ok := 0
	var names := RomStore.course_names()
	for n in names:
		var t0 := Time.get_ticks_usec()
		var cfg := NsmbLevelBuilder.config_for(n)
		var line := ""
		if cfg.is_empty():
			line = "%s,0,0,0,0,0,0,0,sin tileset" % n
		else:
			var b := NsmbLevelBuilder.new(RomStore.get_file)
			var d := b.build(cfg)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			var good: bool = d.get("terrain") != null and d.size_tiles.x > 0
			if good:
				ok += 1
			line = "%s,%d,%.0f,%d,%d,%d,%d,%d,%s" % [n, int(good), ms, d.size_tiles.x, d.size_tiles.y,
				d.solid_rects.size(), d.sprites.size(), cfg.backgrounds.size(), " / ".join(cfg.get("heuristics", []))]
		out.store_line(line)
	out.close()
	print("IMPORT %d/%d" % [ok, names.size()])
	get_tree().quit()
