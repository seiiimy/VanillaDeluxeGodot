extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var b := NsmbLevelBuilder.new(RomStore.get_file)
	var d := b.build()
	for q in d.qblocks: print("q ", q.cell * 16, " ", q.get("contents", ""))
	for q in d.bricks: if q.get("contents", "") != "": print("b ", q.cell * 16, " ", q.contents)
	get_tree().quit()
