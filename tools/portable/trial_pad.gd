extends CanvasLayer
## Separate finger tracking allows direction, run and jump together.
const TAPS := {"run": Vector2(300, 174), "jump": Vector2(346, 156),
	"use_item": Vector2(277, 123), "pause": Vector2(350, 42)}
const LABELS := {"run": "RUN", "jump": "A", "use_item": "ITEM", "pause": "II"}
const CENTER := Vector2(54, 155)
var pad := Control.new()
var fingers := {}
var held := {}
var active := false
var on_map := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110
	add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.draw.connect(_draw_pad)
	pad.visible = false
	get_tree().scene_changed.connect(_scene)


func _scene() -> void:
	clear()
	var scene := get_tree().current_scene
	active = scene != null and scene.scene_file_path.get_file() in ["world_1_1.tscn", "world_map.tscn"]
	on_map = active and scene.scene_file_path.ends_with("world_map.tscn")
	pad.visible = active and (DisplayServer.is_touchscreen_available() or OS.has_feature("mobile"))


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		clear()
		if active and get_tree().current_scene:
			PortGame.save_all()
			if get_tree().current_scene.scene_file_path.ends_with("world_1_1.tscn"):
				get_tree().paused = true


func clear() -> void:
	fingers.clear()
	_sync()


func _input(e: InputEvent) -> void:
	if not active or not (e is InputEventScreenTouch or e is InputEventScreenDrag):
		return
	if e is InputEventScreenTouch and (not e.pressed or e.canceled):
		fingers.erase(e.index)
	else:
		fingers[e.index] = e.position * Vector2(384, 216) / pad.size.max(Vector2.ONE)
	_sync()


func _sync() -> void:
	var now := {}
	for p: Vector2 in fingers.values():
		var d := p - CENTER
		if d.length() < 58:
			if absf(d.x) > 10:
				now["move_right" if d.x > 0 else "move_left"] = true
			if absf(d.y) > 10:
				now["move_down" if d.y > 0 else "move_up"] = true
		for key in TAPS:
			if p.distance_to(TAPS[key]) < radius(key) + 4:
				now[key] = true
	if now == held:
		return
	var previous := held
	held = now
	for key in previous.keys() + now.keys():
		if previous.has(key) == now.has(key):
			continue
		# The simple pause screen has no optional artwork. A touch is an
		# edge, even if press and release both arrive between physics ticks.
		if key == "pause" and not on_map:
			if now.has(key):
				get_tree().paused = not get_tree().paused
			continue
		var event := InputEventAction.new()
		event.action = key if not on_map else ("ui_cancel" if key == "pause" else key.replace("move_", "ui_"))
		event.pressed = now.has(key)
		Input.parse_input_event(event)
	pad.queue_redraw()


func radius(key: String) -> float:
	return 21.0 if key in ["run", "jump"] else 14.0


func _draw_pad() -> void:
	pad.draw_set_transform(Vector2.ZERO, 0.0, pad.size / Vector2(384, 216))
	var dark := Color(0.04, 0.08, 0.16, 0.35)
	var bright := Color(1, 0.76, 0.26, 0.8)
	pad.draw_circle(CENTER, 42, dark)
	for key in ["move_right", "move_down", "move_left", "move_up"]:
		var angle := ["move_right", "move_down", "move_left", "move_up"].find(key) * PI / 2
		var d := Vector2.RIGHT.rotated(angle)
		var at := CENTER + d * 30
		pad.draw_colored_polygon(PackedVector2Array([at + d * 6, at - d * 5 + d.orthogonal() * 7,
			at - d * 5 - d.orthogonal() * 7]), bright if held.has(key) else Color.WHITE)
	for key in TAPS:
		var p: Vector2 = TAPS[key]
		pad.draw_circle(p, radius(key), bright if held.has(key) else dark)
		pad.draw_circle(p, radius(key), Color(1, 1, 1, 0.8), false, 1.0)
		var label: String = "BACK" if on_map and key == "pause" else LABELS[key]
		pad.draw_string(ThemeDB.fallback_font, p + Vector2(-20, 4), label,
			HORIZONTAL_ALIGNMENT_CENTER, 40, 8 if label.length() > 3 else 11)
