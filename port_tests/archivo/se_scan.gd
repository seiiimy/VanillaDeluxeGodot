extends Node
## Recorre un SSAR por índice (SAR=29 ...) y dice qué índices usan las ondas WANT (offsets en el SDAT).
var snd
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	snd = PortSound.new()
	add_child(snd)
	await get_tree().process_frame
	snd.ensure_loaded()
	var want := OS.get_environment("WANT").split(",")
	var sar := int(OS.get_environment("SAR"))
	for idx in int(OS.get_environment("N")):
		snd.play_se_at([sar, idx])
		var srcs := []
		for i in 10:
			await get_tree().process_frame
			for v in snd._voices:
				if v.on and not srcs.has(v.wave.get("src", -1)):
					srcs.append(v.wave.get("src", -1))
		for w in want:
			if srcs.has(int(w)):
				print("HIT ", sar, ":", idx, " ", srcs)
		for v in snd._voices:
			v.on = false
		snd._seqs.clear()
	get_tree().quit()
