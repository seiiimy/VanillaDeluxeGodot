extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var b := NsmbLevelBuilder.new(RomStore.get_file)
	b.build()
	for obj in [56, 72, 73, 0, 10]:
		var r: Dictionary = b._render_object(1, obj, 2, 1)
		for c in r.cells:
			print("obj ", obj, " cell ", c, " id ", r.cells[c], " beh ", "%08x" % b._behavior(r.cells[c]), " kind ", b._kind(r.cells[c]))
	get_tree().quit()
