extends Node
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var b := NsmbLevelBuilder.new(RomStore.get_file)
	var d := b.build()
	for r in d.solid_rects:
		var rr := Rect2(Vector2(r.position) * 16, Vector2(r.size) * 16)
		if rr.intersects(Rect2(2940, 300, 90, 180)): print("solid ", rr)
	for q in d.qblocks: if Rect2(Vector2(q.cell)*16, Vector2(16,16)).intersects(Rect2(2940, 300, 90, 180)): print("q ", q)
	for q in d.bricks: if Rect2(Vector2(q.cell)*16, Vector2(16,16)).intersects(Rect2(2940, 300, 90, 180)): print("brick ", q)
	for poly in d.slopes:
		var bb := Rect2(poly[0], Vector2.ZERO)
		for v in poly: bb = bb.expand(v)
		if bb.intersects(Rect2(2940, 300, 90, 180)): print("slope ", poly)
	get_tree().quit()
