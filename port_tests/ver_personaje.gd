extends Node
## Comprobación rápida de un personaje (CH=mario|luigi) con un poder (FORM) en un caso (CASE):
## idle, walk, jump, mega, star, dead, goal. Imprime "VP ch form case alto=… ok|ROTO" con la altura
## del esqueleto (unidades del modelo) y si algún hueso se fue lejos; con VP_SHOT=1 guarda un recorte.
var world: Node
var f := 0
var CH := ""
var FORM := ""
var CASE := ""
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	CH = OS.get_environment("CH"); FORM = OS.get_environment("FORM"); CASE = OS.get_environment("CASE")
	PortMarioView.character = CH
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _skel() -> Skeleton3D:
	var v: PortMarioView = world.mario.view
	for k in v._models:
		if v._models[k].root.visible:
			return v._models[k].skel
	return null
func _physics_process(_d: float) -> void:
	if world == null or world.get("mario") == null: return
	f += 1
	var m: PortMario = world.mario
	if f > 600: get_tree().quit()
	if f == 2:
		if FORM == "big": m.grow()
		elif FORM != "small": m.get_power(FORM)
		for e in get_tree().get_nodes_in_group("enemies"): e.queue_free()
	if f == 20:
		match CASE:
			"walk": Input.action_press("move_right")
			"jump": Input.action_press("jump")
			"mega": m.mega()
			"star": m.star()
			"dead": m.kill()
			"goal": m.start_goal(m.global_position.x + 24.0, m.global_position.y)
	var at: int = {"idle": 40, "walk": 50, "jump": 32, "mega": 120, "star": 40, "dead": 60, "goal": 140}.get(CASE, 40)
	if OS.get_environment("AT") != "": at = int(OS.get_environment("AT"))
	if f == at:
		var s := _skel()
		var lo := 1e9; var hi := -1e9; var far := 0.0
		if s:
			for i in s.get_bone_count():
				var g := s.get_bone_global_pose(i)
				lo = minf(lo, g.origin.y); hi = maxf(hi, g.origin.y)
				var p := s.get_bone_parent(i)
				if p >= 0:
					far = maxf(far, g.origin.distance_to(s.get_bone_global_pose(p).origin) / maxf(0.01, s.get_bone_rest(i).origin.length() + 0.5))
		print("VP %s %s %s alto=%.1f %s" % [CH, FORM, CASE, hi - lo, "ok" if far < 4.0 else "ROTO(%.1f)" % far])
		if OS.get_environment("VP_SHOT") == "1":
			var im := get_viewport().get_texture().get_image()
			var o: Vector2 = m.get_global_transform_with_canvas().origin * (float(im.get_width()) / get_viewport().get_visible_rect().size.x)
			var r := Rect2i(int(o.x) - 60, int(o.y) - 150, 120, 165).intersection(Rect2i(Vector2i.ZERO, im.get_size()))
			(im.get_region(r) if OS.get_environment("VP_FULL") == "" else im).save_png("/tmp/vp/%s_%s_%s.png" % [CH, FORM, CASE])
		get_tree().quit()
