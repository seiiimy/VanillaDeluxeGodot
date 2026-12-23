extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var snd := PortSound.new()
	add_child(snd)
	snd.play_bgm(OS.get_environment("BGM"))
	var f := FileAccess.open("/tmp/port_vtrace.txt", FileAccess.WRITE)
	var acc := 0.0
	var fr := 0
	var ids := {}
	var nid := 0
	for i in 192 * 6:
		snd._sound_frame()
		acc += PortSound.FRAME
		if acc >= 1.0 / 60.0:
			acc -= 1.0 / 60.0
			fr += 1
			var line := str(fr)
			for k in snd._voices.size():
				var v = snd._voices[k]
				if v.on:
					if not ids.has(v):
						ids[v] = nid
						nid += 1
					snd._apply_voice(k)
					line += " %d:%d:%d:%.1f" % [ids[v], v.track.prog, v.key, snd._players[k].volume_db]
			f.store_line(line)
	get_tree().quit()
