extends Node
## Compara cada animación de los mods (MvL y MMIM) con la de la ROM del mismo nombre: ángulo máximo
## entre huesos (en grados) a lo largo del clip, y altura de los pies. Salida: /tmp/anim_compare.txt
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
	var out := PackedStringArray()
	for small in [false, true]:
		var model: Dictionary = v._models[PortMario.Size.SMALL if small else PortMario.Size.BIG]
		var srcs := {"mvl": v._mvl_anim_small if small else v._mvl_anim, "mmim": v._mmim_anim_small if small else v._mmim_anim}
		var names := {}
		for rom in v._anims:
			for n in rom.anims.keys():
				names[n] = rom
		for src in srcs:
			var ua: PortUnityAnim = srcs[src]
			if ua == null: continue
			for key in ua._src.keys():
				var short := PortUnityAnimator.short_name(String(key))
				if small and short.begins_with("small_"): short = short.trim_prefix("small_")
				var rn: String = ("s_" + short) if small and names.has("s_" + short) else short
				if not names.has(rn): continue
				var rom = names[rn]
				var nr: int = rom.frames(rn)
				var worst := 0.0
				var worst_bone := ""
				for k in 5:
					var t := float(k) / 4.0
					var a: Array = rom.sample(rn, t * (nr - 1), model.rests, model.refs, model.ratio)
					var b: Array = ua.sample(String(key), t * (ua.frames(String(key)) - 1), model.rests)
					for i in mini(a.size(), b.size()):
						var qa: Quaternion = (a[i] as Transform3D).basis.get_rotation_quaternion()
						var qb: Quaternion = (b[i] as Transform3D).basis.get_rotation_quaternion()
						var ang := rad_to_deg(qa.angle_to(qb))
						if ang > worst:
							worst = ang
							worst_bone = model.skel.get_bone_name(i)
				out.append("%s\t%s\t%s\t%.1f\t%s" % ["small" if small else "large", src, String(key), worst, worst_bone])
	FileAccess.open("/tmp/anim_compare.txt", FileAccess.WRITE).store_string("\n".join(out))
	print("hecho ", out.size())
	get_tree().quit()
