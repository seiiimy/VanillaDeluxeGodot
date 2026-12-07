extends Node
var world: Node
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _physics_process(_d: float) -> void:
	f += 1
	if f < 10: return
	var v = world.mario.view
	var nm := {0: "pequeño", 1: "grande", 100: "fuego", 101: "hielo", 102: "hoja", 103: "martillo", 104: "hélice"}
	for k in v._models:
		var m: Dictionary = v._models[k]
		# Caja de todas las mallas visibles del modelo en reposo (espacio del modelo).
		var aabb := AABB()
		var first := true
		for mi in m.root.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree():
				continue
			var b: AABB = mi.global_transform * mi.get_aabb()
			aabb = b if first else aabb.merge(b)
			first = false
		print("%-9s alto registrado %.2f  min_y %.2f  caja visible %s" % [nm.get(k, str(k)), m.height, m.min_y, str(aabb.size.snapped(Vector3(0.01, 0.01, 0.01)))])
	get_tree().quit()
