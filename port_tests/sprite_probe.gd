extends Node2D
# Mide dónde quedan los pies del modelo respecto al origen del sprite (solo pruebas locales).
var spr: PortNitroSprite
var f := 0
func _ready() -> void:
	RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	RenderingServer.set_default_clear_color(Color(0, 0, 1))
	var m := RomStore.get_model("/enemy/nokonoko.nsbmd")
	spr = PortNitroSprite.new()
	spr.setup(m, RomStore.get_anim("/enemy/nokonoko.nsbca"), 0.0, "walk")
	spr.play("walk")
	spr.position = Vector2(192, 150)
	add_child(spr)
	var cam := Camera2D.new(); cam.position = Vector2(192, 108); add_child(cam); cam.make_current()
func _process(_d: float) -> void:
	f += 1
	if f > 5 and f % 4 == 0:
		var img := get_viewport().get_texture().get_image()
		var top := 999; var bot := -1
		for y in 216:
			for x in range(150, 234):
				var c := img.get_pixel(x, y)
				if not (c.b > 0.9 and c.r < 0.1 and c.g < 0.1):
					top = mini(top, y); bot = maxi(bot, y)
		print("frame ", f, " top ", top - 150, " bottom ", bot - 150)
	if f > 70:
		get_tree().quit()
