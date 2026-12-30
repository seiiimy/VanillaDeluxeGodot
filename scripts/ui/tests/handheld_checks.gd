extends Node
## Run without a game image using the companion scene, or call from the full UI suite.
const Pad := preload("res://scripts/ui/play/touch_controls.gd")


func _ready() -> void:
	var failures := check()
	for failure in failures: push_error(failure)
	print("Handheld checks completed with %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


static func check() -> Array[String]:
	var errors: Array[String] = []
	for stacked in [false, true]:
		var screen := Vector2(1800, 2784) if stacked else Vector2(2784, 1800)
		var window := screen * 0.5
		var safe := Pad.safe_bounds(screen, window, Rect2(Vector2(20, 40), screen - Vector2(50, 100)))
		var notch := Rect2i(0, 500, 100, 80)
		if not Pad.split_panels(screen, window, safe, [notch, Rect2i(), Rect2i(720, 0, 70, 100)]).is_empty():
			errors.append("edge cutout treated as a hinge")
		var cut := Rect2i(0, 1350, 1800, 84) if stacked else Rect2i(1350, 0, 84, 1800)
		var pair := Pad.split_panels(screen, window, safe, [notch, cut])
		if pair.size() != 2:
			errors.append("missing panels")
			continue
		var gap := Rect2(Vector2(cut.position) * 0.5 - safe.position, Vector2(cut.size) * 0.5)
		if pair[0].merge(pair[1]) != Rect2(Vector2.ZERO, safe.size) or pair[0].intersects(gap) or pair[1].intersects(gap):
			errors.append("bad panel bounds")
		if stacked and (pair[0].end.y != 655 or pair[1].position.y != 697): errors.append("horizontal gap")
		if not stacked and (pair[0].end.x != 665 or pair[1].position.x != 707): errors.append("vertical gap")
		var play := PlayView.new()
		play.set_anchors_preset(Control.PRESET_TOP_LEFT)
		play.many.visible = false
		play.panels = pair
		play.size = safe.size
		play.arrange()
		for scale_mode in 3:
			var plan := PlayView.plan_panels(safe.size, pair, Vector2(448, 192), Vector2(256, 192), scale_mode)
			if not pair[0].encloses(plan.main) or not pair[1].encloses(plan.sub): errors.append("picture overlaps hinge")
		var pad := Pad.new()
		pad.play = play
		pad.panels = pair
		pad.size = safe.size
		pad.reflow()
		pad.set_active(true)
		var p := pad.points
		for key in p:
			if key == "r": continue
			var radius := pad.radius * (2.6 if key == "stick" else 0.94)
			if not pair[0].grow(-radius).has_point(p[key]) and not pair[1].grow(-radius).has_point(p[key]):
				errors.append("unsafe button " + key)
		pad.feed(0, p.stick + Vector2.RIGHT * pad.radius, true, false)
		pad.feed(1, p.Y, true, false)
		pad.feed(2, p.A, true, false)
		if CoreInput.shared().touch_bits != (16 | 2048 | 1): errors.append("multitouch run and jump")
		pad.reflow()
		if CoreInput.shared().touch_bits != 0: errors.append("stuck touch after resizing")
		pad.feed(0, p.Pad, true, false)
		pad.feed(1, gap.get_center(), true, false)
		pad.feed(2, play.place.main.get_center(), true, false)
		if not pad.collapsed or pad.stylus != -1: errors.append("false stylus press")
		pad.feed(3, play.place.sub.get_center(), true, false)
		if not play.mouse_down or play.mouse_at != Vector2(128, 96): errors.append("stylus mapping")
		pad.feed(3, play.place.sub.position, true, true)
		if play.mouse_at != Vector2.ZERO: errors.append("stylus drag")
		pad.feed(3, gap.get_center(), false, false)
		if play.mouse_down or pad.stylus != -1: errors.append("stylus release in gap")
		pad.feed(3, play.place.sub.get_center(), true, false)
		pad.reflow()
		if play.mouse_down or pad.stylus != -1: errors.append("stuck stylus after resizing")
		pad.panels = []
		pad.reflow()
		if pad.points != Pad.geometry(Rect2(Vector2.ZERO, safe.size)): errors.append("single-screen reflow")
		pad.free()
		play.free()
	return errors
