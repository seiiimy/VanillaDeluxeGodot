extends Node
## Toca cada efecto en DS y luego en Wii (para grabarlo con --write-movie).
var snd
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	snd = PortSound.new()
	add_child(snd)
	await get_tree().process_frame
	for nm in OS.get_environment("NAMES").split(","):
		for wii in [false, true]:
			PortWiiSound.enabled = wii
			snd.play_se(nm)
			for i in 50:
				await get_tree().physics_frame
	get_tree().quit()
