extends Node
var snd
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	snd = PortSound.new()
	add_child(snd)
func _process(_d: float) -> void:
	f += 1
	if f == 10:
		if OS.get_environment("BGM") != "":
			snd.play_bgm(OS.get_environment("BGM"))
		else:
			snd.play_se(OS.get_environment("SE"))
	if f == 10 + int(OS.get_environment("STOP")):
		snd.stop_se(OS.get_environment("SE"))
	if f % 10 == 0:
		for v in snd._voices:
			if v.on:
				print("V ", f, " key", v.key, " base", v.base, " rate", v.rate, " len", v.wave.stream.data.size(), " fmt", v.wave.stream.format, " loop", v.wave.stream.loop_begin, "-", v.wave.stream.loop_end, " env", v.env, " sw", v.sweep, "/", v.sweep_cnt, "/", v.sweep_len, " vol", snd._players[snd._voices.find(v)].volume_db, " ps", snd._players[snd._voices.find(v)].pitch_scale)
	if f > int(OS.get_environment("LEN") if OS.get_environment("LEN") != "" else "200"):
		get_tree().quit()
