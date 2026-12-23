extends Node
## Toca efectos con los sonidos del Wii y los vuelca a WAV (OUT_DIR) para escucharlos.
var snd
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	snd = PortSound.new()
	add_child(snd)
	await get_tree().process_frame
	for nm in OS.get_environment("NAMES").split(","):
		var t0 := Time.get_ticks_msec()
		snd.play_se(nm)
		var info := []
		for i in 6:
			await get_tree().physics_frame
			for v in snd._voices:
				if v.on:
					info.append("%s@%d" % [v.wave.get("rate", 0), v.key])
		print("PROBE ", nm, " wii=", PortWiiSound.wants(nm), " voces=", info.slice(0, 6), " ms=", Time.get_ticks_msec() - t0)
		for v in snd._voices:
			v.on = false
		snd._seqs.clear()
	get_tree().quit()
