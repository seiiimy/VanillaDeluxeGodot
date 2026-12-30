class_name NameTags
extends Control
## Online: the names the others gave themselves, over their figures. In the 3D styles they stand where the camera of the scene sees them, in the
## Original styles where the picture of the DS is. The own figure has none.

const HIGH := [17.0, 28.0, 28.0, 28.0, 14.0, 96.0]      # of a figure in dots, by its power: small, large, fire, shell, mini, mega
const COLOURS := [Color8(255, 120, 110), Color8(120, 230, 110), Color8(255, 226, 90), Color8(120, 190, 255)]

var view: PlayView
var _parts: Array[UiPart] = []


func _init(of: PlayView) -> void:
	view = of
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	for i in 4:
		var p := UiPart.new()
		p.draw_it = _draw_one.bind(i)
		p.visible = false
		add_child(p)
		_parts.append(p)


## names: place in the game -> name, "" for the own one and for those without
func show_names(names: Array) -> void:
	var there := [false, false, false, false]
	if view.st.scene == "level" and names.any(func(n: String) -> bool: return n != ""):
		for p: Dictionary in view.st.keys.get("players", []):
			var i := int(p.get("slot", 0))
			if i < 0 or i > 3 or i >= names.size() or names[i] == "" or p.get("away", false) or p.has("plays") and not p.plays and not p.get("returns", false): continue
			if not p.has("x") or not p.has("y"): continue
			var at := _spot(p)
			if at == Vector2.INF: continue
			there[i] = true
			_parts[i].position = at
			_parts[i].watch([names[i], unit(), MenuDraw.skin])
	for i in 4: _parts[i].visible = there[i]


func unit() -> float: return view.hud.d_unit()


## Above the head, on the screen
func _spot(p: Dictionary) -> Vector2:
	if not p.has("x"): return Vector2.INF
	var x: float = float(p.x) / 4096.0; var y: float = float(p.y) / 4096.0 + HIGH[clampi(int(p.get("power", 0)), 0, 5)] + 5.0
	if view.own:
		var c := get_viewport().get_camera_3d()
		if c == null: return Vector2.INF
		return c.unproject_position(Vector3(x, y, 0.0)) * view.get_viewport_rect().size / Vector2(get_viewport().get_visible_rect().size)
	var eye: Array = view.st.keys.get("eye", [])
	if eye.size() < 5 or int(eye[3]) <= 0 or not view.place.has("main"): return Vector2.INF
	var main: Rect2 = view.place.main
	var k: float = main.size.y / (float(eye[3]) / 4096.0)
	var out := Vector2(main.position.x + float(eye[4]) * main.size.y / 192.0 + (x - float(eye[0]) / 4096.0) * k, main.position.y + (-y - float(eye[1]) / 4096.0) * k)      # y goes up, the top of the picture is counted down
	return out if main.grow(-4.0).has_point(out) else Vector2.INF


func _draw_one(i: int) -> void:
	var name: String = _parts[i].seen[0]
	var d := MenuDraw.new()
	d.ci = _parts[i]
	d.k = unit()
	MenuDraw._k = d.k
	var size := 0.46 if MenuDraw.skin == "ds" else 0.27
	var w := MenuDraw.text_w(name, size) + 18.0
	var r := Rect2(-w / 2.0, -26.0, w, 26.0)
	d.plate(r, MenuDraw.DARK, 0.5)
	d.text(name, r.get_center(), size, [COLOURS[i], COLOURS[i]], 1, 1)
