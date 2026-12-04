extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var m := RomStore.get_model("/enemy/nokonoko.nsbmd")
	var a := RomStore.get_anim("/enemy/nokonoko.nsbca")
	var rests := []
	for b in m.bones: rests.append(b.rest)
	print("rest ", m.posed_bounds(rests))
	for f in [0, 8, 16, 24]:
		print("walk ", f, " ", m.posed_bounds(a.sample("walk", f, rests)))
	for i in m.bones.size():
		print(i, " ", m.bones[i].name, " parent ", m.bones[i].parent, " rest ", rests[i].origin, " walk0 ", a.sample("walk", 0, rests)[i].origin)
	get_tree().quit()
