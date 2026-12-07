extends Node2D
## Captura ampliada de la vista de un enemigo (agente ENEMIGOS). MODEL, ANIMF, ANIM, ATTACH=ruta:hueso,
## FEET=1, FRAMES (fotograma de la animación a capturar), OUT.
var v: PortNitroSprite
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var bg := ColorRect.new(); bg.color = Color(0.2, 0.3, 0.5); bg.size = Vector2(800, 600); add_child(bg)
	var line := ColorRect.new(); line.color = Color(1, 1, 0); line.size = Vector2(800, 1); line.position = Vector2(0, 500); add_child(line)
	var mdl := RomStore.get_model(OS.get_environment("MODEL"))
	v = PortNitroSprite.new()
	var an := OS.get_environment("ANIM")
	v.setup(mdl, RomStore.get_anim(OS.get_environment("ANIMF")), 0.0, an if OS.get_environment("FEET") != "" else "")
	PortEnemy.grow_view(v, 8.0)
	if OS.get_environment("ATTACH") != "":
		var a := OS.get_environment("ATTACH").split(":")
		PortEnemy.attach_model(v, a[0], a[1])
	v.play(an, false)
	v.position = Vector2(400, 500)
	v.scale = Vector2(8, 8)
	add_child(v)
	var c := Camera2D.new(); c.position = Vector2(400, 300); add_child(c)
func _process(_d: float) -> void:
	f += 1
	if f == int(OS.get_environment("FRAMES")) + 3:
		get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
		get_tree().quit()
