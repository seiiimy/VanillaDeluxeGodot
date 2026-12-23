extends Node
var f := 0
var log := []
func _physics_process(_d: float) -> void:
	var w := get_tree().current_scene
	if w == null or w.get("mario") == null:
		return
	f += 1
	var m: PortMario = w.mario
	if f == 5:
		m.global_position = Vector2(2360, 440)
		w.camera._x = 2400
	if f == 60:
		Input.action_press("move_down")
	if f == 100:
		Input.action_release("move_down")
	if f == 420:
		m.global_position = Vector2(460, 190)
	if f == 421:
		for n in w.get_children():
			if n is PortWalker: print("walker ", n.global_position)
	if f == 440:
		Input.action_press("move_right")
	if f % 20 == 0: print(f, " wipe ", w.wipe.visible, " ", w.wipe.size, " ", w.wipe.progress, " ", w.wipe.is_inside_tree())
	log.append("%d a%d %.2f %.2f st%d" % [f, w.area, m.global_position.x, m.global_position.y, m.state])
	if f % 20 == 0:
		get_viewport().get_texture().get_image().save_png("/home/claude/test/pipe/p%04d.png" % f)
	if f >= 760:
		FileAccess.open("/home/claude/test/pipe/log.txt", FileAccess.WRITE).store_string("\n".join(log))
		get_tree().quit()
