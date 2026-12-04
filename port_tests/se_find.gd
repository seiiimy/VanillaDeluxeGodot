extends Node
## Busca qué efectos de sonido usan ondas de un tamaño dado (WANT=n1,n2 bytes PCM decodificados).
var snd
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	snd = PortSound.new()
	add_child(snd)
	await get_tree().process_frame
	snd.ensure_loaded()
	var want := OS.get_environment("WANT").split(",")
	for name in snd._sar_names.keys():
		if not String(name).begins_with("SE_"):
			continue
		snd.play_se(name)
		var sizes := []
		for i in 10:
			await get_tree().process_frame
			for v in snd._voices:
				if v.on and not sizes.has(v.wave.get("src", -1)):
					sizes.append(v.wave.get("src", -1))
		if name.begins_with("SE_PLY_JUMP"): print("CAL ", name, " ", sizes)
		for w in want:
			if sizes.has(int(w)):
				print("HIT ", name, " ", sizes)
		snd.stop_se(name)
		for v in snd._voices:
			v.on = false
	get_tree().quit()
