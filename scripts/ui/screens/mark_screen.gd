class_name MarkScreen
extends UiScreen
## The picture of a report: draw on it, or cut out the part that matters (wish of Jay and Seimy, 29 Dec). With the mouse one simply drags.
## With keys or a controller: OK on the picture, move the cross, OK sets the pen down and lifts it again.

const RED := Color8(255, 40, 60)
const STEP := 0.010               # of the width, per press
const KEPT := 12                  # steps that can be undone
const LEAST := 0.04               # a smaller part is no cut

var picture: Image
var done := Callable()            # gets the picture when the page closes
var tool := "draw"
var _undo: Array[Image] = []
var _tex: ImageTexture
var _way := PackedVector2Array()  # of the pen, 0 to 1 across and down the picture
var _pen := false                 # it is down
var _by_keys := false             # the cross is moved with keys
var _cross := Vector2(0.5, 0.5)
var _sheet := UiPart.new()


class Paper extends UiItem:
	func draw(d: MenuDraw, focused: bool) -> void:
		var c := MenuDraw.YELLOW if focused else Color8(12, 18, 50)
		d.line(Rect2(Vector2.ZERO, rect.size).grow(3.0), 6.0, 4.0, c, c)
	func pose(_focused: bool, _since: float, _now: float) -> Vector3: return Vector3(0, 0, 1)


static func make(from: Image, then: Callable) -> MarkScreen:
	var s := MarkScreen.new()
	s.picture = from.duplicate()
	s.done = then
	return s


func build() -> void:
	wall = false
	_sheet.draw_it = _draw_sheet
	add_child(_sheet)
	_new_picture()
	var paper := Paper.new()
	paper.id = "paper"; paper.press = _press
	add(paper)
	add(UiItem.make("draw", UiText.t("mark.draw"), Color8(200, 50, 60), func() -> void: _choose("draw")))
	add(UiItem.make("cut", UiText.t("mark.cut"), Color8(40, 120, 220), func() -> void: _choose("cut")))
	add(UiItem.make("undo", UiText.t("mark.undo"), Color8(90, 90, 100), undo))
	add(UiItem.make("done", UiText.t("mark.done"), Color8(70, 180, 40), _finish))
	item("undo").enabled = false
	_words()


func _words() -> void:
	prompts = [["updown", "hudmove.move"], ["accept", "mark.pen"], ["back", "cancel"]] if _by_keys else [["updown", "select"], ["accept", "ok"], ["back", "back"]]


func _new_picture() -> void:
	_tex = ImageTexture.create_from_image(picture)
	_sheet.queue_redraw()


func place() -> void:
	var room := Rect2(40, 62, V.x - 80, V.y - 62 - 150)
	var aspect := float(picture.get_width()) / picture.get_height()
	var s := Vector2(room.size.y * aspect, room.size.y) if room.size.x / room.size.y > aspect else Vector2(room.size.x, room.size.x / aspect)
	items[0].rect = Rect2(room.get_center() - s / 2.0, s)
	for i in range(1, 5): items[i].rect = Rect2(V.x / 2.0 - 470 + (i - 1) * 240, V.y - 138, 220, 56)
	_sheet.queue_redraw()


func paint(d: MenuDraw) -> void:
	d.rect(Rect2(Vector2.ZERO, V), Color(0, 0.02, 0.08, 0.94))
	d.text(UiText.t("mark.how.draw" if tool == "draw" else "mark.how.cut"), Vector2(V.x / 2.0, 32), 0.4, MenuDraw.GOLD, 1, 1, V.x - 80.0)


func _draw_sheet() -> void:
	var r := Rect2(items[0].rect.position * k, items[0].rect.size * k) if not items.is_empty() else Rect2()
	_sheet.draw_texture_rect(_tex, r, false)
	if tool == "cut" and _way.size() > 1:
		var c := _area(_way[0], _way[-1])
		var q := Rect2(r.position + c.position * r.size, c.size * r.size)
		for side: Rect2 in [Rect2(r.position, Vector2(r.size.x, q.position.y - r.position.y)), Rect2(r.position.x, q.end.y, r.size.x, r.end.y - q.end.y),
				Rect2(r.position.x, q.position.y, q.position.x - r.position.x, q.size.y), Rect2(q.end.x, q.position.y, r.end.x - q.end.x, q.size.y)]:
			_sheet.draw_rect(side, Color(0, 0, 0, 0.6))
		_sheet.draw_rect(q, Color.WHITE, false, maxf(2.0, 2.0 * k))
	elif _way.size() > 1:
		var line := PackedVector2Array()
		for p in _way: line.append(r.position + p * r.size)
		_sheet.draw_polyline(line, RED, _thick() * r.size.x, true)
	if _by_keys:
		var at := r.position + _cross * r.size
		for d: Vector2 in [Vector2(1, 0), Vector2(0, 1)]:
			_sheet.draw_line(at - d * 16.0 * k, at + d * 16.0 * k, Color.BLACK, 6.0 * k)
			_sheet.draw_line(at - d * 14.0 * k, at + d * 14.0 * k, RED if _pen else Color.WHITE, 3.0 * k)


static func _thick() -> float: return 0.006
static func _area(a: Vector2, b: Vector2) -> Rect2: return Rect2(a.min(b), (a - b).abs())


# --- The pen ------------------------------------------------------------------------------------

func _down(at: Vector2) -> void:
	_pen = true
	_way = PackedVector2Array([at])


func _go(at: Vector2) -> void:
	at = at.clamp(Vector2.ZERO, Vector2.ONE)
	if tool == "cut" and _way.size() > 1: _way[1] = at
	elif not at.is_equal_approx(_way[-1]): _way.append(at)
	_sheet.queue_redraw()


func _lift() -> void:
	_pen = false
	var way := _way
	_way = PackedVector2Array()
	if tool == "cut":
		var c := _area(way[0], way[-1])
		if c.size.x >= LEAST and c.size.y >= LEAST:
			_keep()
			var s := Vector2(picture.get_size())
			picture = picture.get_region(Rect2i(Vector2i(c.position * s), Vector2i((c.size * s).max(Vector2.ONE))))
			_cross = Vector2(0.5, 0.5)
			place()
			face_part.queue_redraw()
	elif way.size() > 1:
		_keep()
		stamp(picture, way)
	_new_picture()


func _keep() -> void:
	_undo.append(picture.duplicate())
	if _undo.size() > KEPT: _undo.pop_front()
	item("undo").enabled = true


## A red line into the picture itself. way: 0 to 1 across and down.
static func stamp(img: Image, way: PackedVector2Array) -> void:
	var s := Vector2(img.get_size())
	var r := maxi(1, roundi(_thick() * s.x * 0.5))
	for i in way.size() - 1:
		var a := way[i] * s; var b := way[i + 1] * s
		var n := maxi(1, ceili(a.distance_to(b) / maxf(1.0, r * 0.5)))
		for q in n + 1:
			var p := Vector2i(a.lerp(b, float(q) / n))
			for y in range(-r, r + 1):
				var w := int(sqrt(float(r * r - y * y)))
				img.fill_rect(Rect2i(p.x - w, p.y + y, w * 2 + 1, 1), RED)


func undo() -> void:
	if _undo.is_empty(): return
	picture = _undo.pop_back()
	item("undo").enabled = not _undo.is_empty()
	place()
	_new_picture()


func _choose(what: String) -> void:
	tool = what
	_way = PackedVector2Array()
	_sheet.queue_redraw()
	face_part.queue_redraw()


func _finish() -> void:
	if done.is_valid(): done.call(picture)
	app.pop()


# --- Input --------------------------------------------------------------------------------------

func _press() -> void:
	if not _by_keys: _by_keys = true
	elif _pen: _lift()
	else: _down(_cross)
	_words()
	_sheet.queue_redraw()
	face_part.queue_redraw()


func nav(a: StringName, again := false) -> void:
	var way: Vector2 = {&"left": Vector2.LEFT, &"right": Vector2.RIGHT, &"up": Vector2.UP, &"down": Vector2.DOWN}.get(a, Vector2.ZERO)
	if not _by_keys or way == Vector2.ZERO:
		super(a, again)
		return
	way.y *= float(picture.get_width()) / picture.get_height()
	_cross = (_cross + way * STEP * (2.0 if again else 1.0)).clamp(Vector2.ZERO, Vector2.ONE)
	if _pen: _go(_cross)
	_sheet.queue_redraw()


func back() -> void:
	UiSound.play("back")
	if _pen:
		_pen = false
		_way = PackedVector2Array()
	elif _by_keys: _by_keys = false
	else:
		app.pop()
		return
	_words()
	_sheet.queue_redraw()
	face_part.queue_redraw()


func _on_paper(px: Vector2) -> Vector2: return (px / k - items[0].rect.position) / items[0].rect.size


func mouse_down(px: Vector2) -> void:
	var at := _on_paper(px)
	if not Rect2(0, 0, 1, 1).has_point(at):
		super(px)
		return
	if _by_keys:
		_by_keys = false
		_words()
		face_part.queue_redraw()
	set_focus(0, false)
	_down(at)


func mouse_move(px: Vector2) -> void:
	if _pen and not _by_keys: _go(_on_paper(px))
	elif not _by_keys: super(px)


func mouse_up() -> void:
	if _pen and not _by_keys: _lift()
