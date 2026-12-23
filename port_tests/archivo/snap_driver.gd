extends Node
# Teletransporta a Mario (TX, TY) y guarda capturas (solo pruebas locales).
var f := 0
func _physics_process(_d: float) -> void:
	var w := get_tree().current_scene
	if w == null or w.get("mario") == null:
		return
	f += 1
	var m: PortMario = w.mario
	if f == 3:
		m.global_position = Vector2(float(OS.get_environment("TX")), float(OS.get_environment("TY")))
		m.invulnerable = 999.0
		w.camera._x = m.global_position.x + 60
	if f in [40, 52, 64, 76]:
		get_viewport().get_texture().get_image().save_png("/home/claude/test/snap_%d.png" % f)
	if f >= 80:
		get_tree().quit()
