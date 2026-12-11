extends Node3D
# Renderiza un modelo grande para revisarlo (solo pruebas locales).
var f := 0
var skel: Skeleton3D
var model: NitroModel
var anim: NitroAnim
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var path := OS.get_environment("MODEL")
	var ovr := {}
	if OS.get_environment("OVR") != "":  # OVR=viejo=nuevo[;viejo2=nuevo2]
		for item in OS.get_environment("OVR").split(";"):
			var kv := item.split("=")
			ovr[kv[0]] = kv[1]
	model = RomStore.get_model(path, int(OS.get_environment("IDX")), ovr)
	skel = model.build()
	add_child(skel)
	var a := OS.get_environment("ANIM")
	if a != "":
		anim = RomStore.get_anim(a)
		print("anims ", anim.anims.keys())
	var aabb: AABB = (skel.get_child(0) as MeshInstance3D).get_aabb()
	print("aabb ", aabb)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(OS.get_environment("CSIZE")) if OS.get_environment("CSIZE") != "" else 50.0
	cam.position = Vector3(aabb.get_center().x, aabb.get_center().y, 100)
	var yaw := float(OS.get_environment("YAW"))
	var piv := Node3D.new(); add_child(piv); piv.rotation.y = -yaw
	cam.reparent(piv) if false else piv.add_child(cam)
	cam.position = Vector3(0, aabb.get_center().y, 100)
	skel.rotation.y = yaw
	cam.make_current()
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.3,0.5,0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color.WHITE
	add_child(env)
func _process(_d: float) -> void:
	f += 1
	if anim and f == 2:
		var name := OS.get_environment("ANAME")
		var rests := []
		for b in model.bones: rests.append(b.rest)
		var poses: Array = anim.sample(name, int(OS.get_environment("AFRAME")), rests)
		for i in poses.size():
			skel.set_bone_pose(i, poses[i])
	if f == 6:
		get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
		get_tree().quit()
