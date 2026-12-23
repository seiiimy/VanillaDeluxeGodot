extends Node
var snd
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	snd = PortSound.new()
	add_child(snd)
	await get_tree().process_frame
	for name in OS.get_environment("SES").split(","):
		snd.play_se(name)
		var out := []
		for i in 14:
			await get_tree().physics_frame
			for v in snd._voices:
				if v.on and v.wave.get("src", -1) == 3459180:
					out.append("%d:%d" % [i, int(v.rate)])
		print(name, " ", out)
		snd.stop_se(name)
		for v in snd._voices:
			v.on = false
	get_tree().quit()
