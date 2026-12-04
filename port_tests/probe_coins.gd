extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var b := NsmbLevelBuilder.new(RomStore.get_file)
	var d := b.build()
	var out := []
	for c in d.coins:
		out.append("%d %d" % [c.x * 16, c.y * 16])
	FileAccess.open("/home/claude/test/coins.txt", FileAccess.WRITE).store_string("\n".join(out))
	get_tree().quit()
