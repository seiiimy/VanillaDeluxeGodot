extends SceneTree
## godot --headless --audio-driver Dummy --path . --script res://tools/check_wiiu_distance.gd
## Exercises the actual frustum and room bounds without importing Wii U files or rendering frames.

var failures := 0
var samples := 0


func _initialize() -> void:
	_run.call_deferred() # The HD scripts reference the project's autoloads.


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _run() -> void:
	var style = load("res://scripts/core/hd/world/style_N_wiiu.gd").new()
	var distance = load("res://scripts/core/hd/wii/wiiu_distance.gd").new()
	style.course = HdCourse.new()
	var first := Rect2i(256, 256, 512, 768)
	var second := Rect2i(2048, 512, 8192, 7680)
	style.course.views.assign([first, second])
	_check(style._zone_of(Vector3(512, -768, 1)) == Rect2(first), "First room")
	_check(style._zone_of(Vector3(2500, -800, 1)) == Rect2(second), "Second room")
	_check(style._zone_of(Vector3(1500, -800, 1)) == Rect2(second), "Between rooms lost the last wall")
	var viewport := SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	distance._camera = camera
	for key in ["toride", "toride_boss", "obakeyasiki"]:
		var name: String = style.DISTANCE[key]
		distance.place = style.VIEWS[""].merged(style.VIEWS[name], true)
		var wall: Array = distance.place.wall
		var lens := tan(deg_to_rad(distance.place.lens * 0.5))
		for size: Vector2i in [Vector2i(1024, 768), Vector2i(1680, 720), Vector2i(1920, 720), Vector2i(1280, 720)]:
			viewport.size = size
			var aspect := float(size.x) / size.y
			for height in [240.0, 192.0]:
				var away: float = height * 0.5 / lens
				distance._aim(Vector2(size), away)
				var projection := camera.get_camera_projection()
				var half_width: float = (away - wall[2]) / projection.x.x
				var label := "%s %s height %s" % [name, size, height]
				if height == 192.0 and size == Vector2i(1280, 720):
					_check(is_equal_approx(1.0 / projection.y.y, lens), label + " changed the standard lens")
				var previous := Vector2(-INF, -INF)
				for t in [0.0, 0.5, 1.0]:
					var p := Vector3(lerpf(second.position.x, second.end.x, t), -lerpf(second.end.y, second.position.y, t), HdCamera.distance_for(height))
					var offset: Vector2 = distance._along(p, Vector2.ZERO, Rect2(second), away, aspect)
					var center: float = distance.place.eye.x + offset.x
					_check(center - half_width >= wall[0] - 0.01 and center + half_width <= wall[1] + 0.01, label + " exposes the side of the wall")
					_check(offset.y >= 0.0 and offset.y <= distance.place.top, label + " exceeds the ceiling")
					_check(offset.x >= previous.x and offset.y >= previous.y, label + " reversed camera motion")
					previous = offset
					samples += 1
	viewport.free()
	distance.free()
	style.free()
	print("Wii U distance: %d camera samples, %d failures" % [samples, failures])
	quit(1 if failures else 0)
