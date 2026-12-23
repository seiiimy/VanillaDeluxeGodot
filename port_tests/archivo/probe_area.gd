extends Node
func _ready() -> void:
	var a := OS.get_environment("AREA").split(",")
	var R := Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var b := NsmbLevelBuilder.new(RomStore.get_file)
	var d := b.build()
	for r in d.solid_rects:
		var rr := Rect2(Vector2(r.position) * 16, Vector2(r.size) * 16)
		if rr.intersects(R): print("solid ", rr)
	for q in d.qblocks: if Rect2(Vector2(q.cell)*16, Vector2(16,16)).intersects(R): print("q ", q)
	for q in d.bricks: if Rect2(Vector2(q.cell)*16, Vector2(16,16)).intersects(R): print("brick ", q)
	for poly in d.slopes:
		var bb := Rect2(poly[0], Vector2.ZERO)
		for v in poly: bb = bb.expand(v)
		if bb.intersects(R): print("slope ", poly)
	get_tree().quit()
