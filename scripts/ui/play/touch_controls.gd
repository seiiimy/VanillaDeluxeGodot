extends Control
## Touch controls share the native button words with pad and keyboard input.
## A finger stays with its original control until release. A screen resize,
## menu or loss of focus clears all held buttons and the DS stylus.
const BUTTONS := {"A": 1, "B": 2, "Start": 8, "Select": 4, "R": 256, "L": 512, "X": 1024, "Y": 2048}
var points := {}
var touches := {}
var bits := 0
var active := false
var collapsed := false
var radius := 0.0
var stylus := -1
var play: PlayView
var panels: Array[Rect2] = []


static func safe_bounds(screen: Vector2, window: Vector2, usable: Rect2) -> Rect2:
	var full := Rect2(Vector2.ZERO, window)
	if screen.x <= 0 or screen.y <= 0 or not usable.has_area(): return full
	var k := window / screen
	var inner := full.intersection(Rect2(usable.position * k, usable.size * k))
	return inner if inner.has_area() else full


## A full-height or full-width internal cutout separates two displays.
## Edge notches and camera holes stay on the ordinary safe-area path.
## Output uses local coordinates after the safe-area offset is applied.
static func split_panels(screen: Vector2, window: Vector2, area: Rect2, cutouts: Array) -> Array[Rect2]:
	if screen.x <= 0 or screen.y <= 0 or not area.has_area(): return []
	var scale := window / screen
	for reported in cutouts:
		var cut := Rect2(reported)
		var part := area.intersection(Rect2(cut.position * scale, cut.size * scale))
		if not part.has_area(): continue
		var start := (part.position - area.position).floor()
		var finish := (part.end - area.position).ceil()
		var limit := area.size.floor()
		if part.size.y >= area.size.y - 1 and start.x >= limit.x * 0.25 and finish.x <= limit.x * 0.75:
			return [Rect2(0, 0, start.x, limit.y), Rect2(finish.x, 0, limit.x - finish.x, limit.y)]
		if part.size.x >= area.size.x - 1 and start.y >= limit.y * 0.25 and finish.y <= limit.y * 0.75:
			return [Rect2(0, 0, limit.x, start.y), Rect2(0, finish.y, limit.x, limit.y - finish.y)]
	return []


static func geometry(area: Rect2, split: Array[Rect2] = []) -> Dictionary:
	if split.size() == 2 and split[1].position.y > 0:
		var controls := geometry(split[1])
		controls.Menu = split[0].position + Vector2.ONE * 1.3 * controls.r
		controls.Pad = Vector2(split[0].end.x - 1.3 * controls.r, controls.Menu.y)
		return controls
	var r := minf(area.size.x / 17.0, area.size.y / 10.8)
	if split.size() == 2:
		r = minf(r, minf(split[0].size.x, split[1].size.x) / 8.5)
	var x := area.position.x + 3.2 * r
	var y := area.end.y - 3.2 * r
	var other := area.end.x - 3.2 * r
	var left := split[0].end.x if split.size() == 2 else area.get_center().x
	var right := split[1].position.x if split.size() == 2 else left
	return {"r": r, "stick": Vector2(x, y), "X": Vector2(other, y - 1.88 * r),
		"Y": Vector2(other - 1.88 * r, y), "B": Vector2(other, y + 1.88 * r),
		"A": Vector2(other + 1.88 * r, y), "L": Vector2(x, y - 4.1 * r),
		"R": Vector2(other, y - 4.1 * r), "Start": Vector2(right + 1.05 * r, area.end.y - 1.35 * r),
		"Select": Vector2(left - 1.05 * r, area.end.y - 1.35 * r),
		"Menu": Vector2(area.position.x + 1.3 * r, area.position.y + 1.3 * r),
		"Pad": Vector2(area.end.x - 1.3 * r, area.position.y + 1.3 * r)}


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(reflow)
	reflow()


func reflow() -> void:
	clear()
	points = geometry(Rect2(Vector2.ZERO, size), panels)
	radius = points.r
	queue_redraw()


func clear() -> void:
	touches.clear()
	bits = 0
	CoreInput.shared().touch_bits = 0
	if stylus >= 0 and play != null: play.click(Vector2(-1, -1), false)
	stylus = -1
	queue_redraw()


func set_active(on: bool) -> void:
	if on != active:
		active = on
		if not on: clear()
	visible = active


static func stick(v: Vector2) -> int:
	var held := 0
	if absf(v.x) > 0.48: held |= 16 if v.x > 0 else 32
	if absf(v.y) > 0.48: held |= 128 if v.y > 0 else 64
	return held


func _nearest(at: Vector2) -> String:
	var best := ""
	var distance := 1.15 * radius
	for item: String in points:
		if item in ["r", "stick"] or (collapsed and item not in ["Pad", "Menu"]): continue
		var d := at.distance_to(points[item])
		if d < distance:
			distance = d
			best = item
	if best == "" and not collapsed and at.distance_to(points.stick) < 2.85 * radius: return "stick"
	return best


func feed(id: int, at: Vector2, down: bool, drag: bool) -> void:
	if not active or radius <= 0: return
	if not down:
		touches.erase(id)
		if stylus == id:
			stylus = -1
			if play != null: play.click(at, false)
	elif not drag:
		if panels.size() == 2 and not panels[0].has_point(at) and not panels[1].has_point(at):
			return
		var tag := _nearest(at)
		if tag == "Pad":
			clear()
			collapsed = not collapsed
			return
		if tag == "Menu":
			clear()
			if play != null: get_parent().call("open_menu")
			return
		if tag == "":
			if stylus == -1 and play != null:
				play.click(at, true)
				if panels.is_empty() or play.mouse_down or play.many.visible: stylus = id
			return
		touches[id] = [tag, 0]
	elif id == stylus and play != null:
		play.set_mouse(at)
	if touches.has(id):
		var key: String = touches[id][0]
		touches[id][1] = stick((at - points.stick) / radius) if key == "stick" else BUTTONS.get(key, 0)
	bits = 0
	for button: Array in touches.values(): bits |= int(button[1])
	CoreInput.shared().touch_bits = bits
	queue_redraw()


func _draw() -> void:
	if radius <= 0: return
	var font := ThemeDB.fallback_font
	for key: String in points:
		if key == "r" or (collapsed and key not in ["Pad", "Menu"]): continue
		var pos: Vector2 = points[key]
		var on := (bits & int(BUTTONS.get(key, 0))) != 0
		var r := radius * (2.6 if key == "stick" else 0.94)
		draw_circle(pos, r, Color(0.01, 0.06, 0.14, 0.46) if not on else Color(0.0, 0.52, 0.95, 0.84), true, -1, true)
		draw_arc(pos, r, 0, TAU, 48, Color(1, 1, 1, 0.62), maxf(1, radius * 0.045), true)
		if key == "stick":
			for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				var center := pos + dir * radius * 1.65
				var cross := dir.orthogonal() * radius * 0.48
				draw_colored_polygon(PackedVector2Array([center + dir * radius * 0.55, center - dir * radius * 0.25 + cross, center - dir * radius * 0.25 - cross]), Color.GOLD if bits & stick(dir) else Color.WHITE)
		else:
			var px := int(radius * (0.47 if key.length() > 1 else 0.84))
			draw_string(font, pos + Vector2(-r, px * 0.33), key, HORIZONTAL_ALIGNMENT_CENTER, r * 2, px, Color.WHITE)
