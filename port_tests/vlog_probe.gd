extends Node
var snd
var f := 0
var acc := 0.0
var out: FileAccess
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	snd = PortSound.new()
	add_child(snd)
	snd.play_bgm(OS.get_environment("BGM"))
	out = FileAccess.open("/tmp/pv.txt", FileAccess.WRITE)
	for i in 600:
		acc += 1.0 / 60.0
		while acc >= PortSound.FRAME:
			acc -= PortSound.FRAME
			snd._sound_frame()
		f += 1
		var line := str(f)
		for k in snd._voices.size():
			var v = snd._voices[k]
			if v.on:
				snd._apply_voice(k)
				var p: AudioStreamPlayer = snd._players[k]
				var hz: float = float(p.stream.mix_rate) * p.pitch_scale
				line += " %d:%.0f:%.1f:%d" % [k, hz, p.volume_db, v.wave.stream.data.size()]
		out.store_line(line)
	out.close()
	get_tree().quit()
