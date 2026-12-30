class_name HudMoveScreen
extends UiScreen
## The parts of the display can be put anywhere (wish of HOPETOONS): over a picture of the chosen style one sees the display as it is in a
## level. Choose a part, take it with OK, move it, put it down with OK. The mouse simply drags it. Every style keeps its own places.
## A part can be hidden, too (his second wish): here it stays, dark and with a cross, so that it can be found again.

const STEP := 8.0               # units per press, and per step while the button is held
const NAMES := {"lives": "hudmove.lives", "stars": "hudmove.stars", "coins": "hudmove.coins", "time": "hudmove.time", "score": "hudmove.score", "name": "hudmove.name", "item": "hudmove.item", "road": "hudmove.road"}

var held := ""                  # the part that is being moved
var _last := ""                 # the part chosen last: the button in the middle hides this one
var _before := []               # its place when it was taken, for Back
var _grab := Vector2.INF        # mouse: where it was taken, in screen pixels
var _hud := HudView.new()
var _shot := UiPart.new()
var _waits := true


## A part as something to choose: only its frame, the display itself is drawn below.
class Spot extends UiItem:
	var of: HudMoveScreen
	func draw(d: MenuDraw, focused: bool) -> void:
		var taken: bool = of.held == id
		var r := Rect2(Vector2.ZERO, rect.size)
		d.fill(r, 8.0, [[0.0, Color(0, 0.05, 0.2, 0.28 if focused else 0.10)], [1.0, Color(0, 0.05, 0.2, 0.28 if focused else 0.10)]])
		if HudView.gone(id):
			d.fill(r, 8.0, [[0.0, Color(0, 0.02, 0.08, 0.72)], [1.0, Color(0, 0.02, 0.08, 0.72)]])
			var m := r.get_center()
			for s: float in [-1.0, 1.0]: d.poly([m + Vector2(-11, -8 * s), m + Vector2(-8, -11 * s), m + Vector2(11, 8 * s), m + Vector2(8, 11 * s)], Color8(255, 120, 100))
		d.line(r, 8.0, 3.5 if focused else 1.5, Color8(120, 255, 90) if taken else MenuDraw.YELLOW if focused else Color(1, 1, 1, 0.7), Color8(120, 255, 90) if taken else MenuDraw.YELLOW if focused else Color(1, 1, 1, 0.7))
	func pose(_focused: bool, _since: float, _now: float) -> Vector3: return Vector3(0, 0, 1)


static func can() -> bool: return UiStyles.now() != UiStyles.ORIGINAL and UiSettings.num("layout") == 0


func build() -> void:
	wall = false
	var s := GameState.new()
	s.scene = "level"; s.world = 1; s.node = 1; s.lives = 5; s.coins = 12; s.time = 400; s.score = 12300; s.reserve = 1; s.progress = 0.3
	s.star_coins = [true, false, true]
	s.keys = {"star_coins": [], "reserve": 1, "progress": 0.3, "scene": "level", "time": 400}
	_hud.st = s
	_hud.counters = true
	_hud.how = "over"
	_hud.measure = true
	_shot.draw_it = _draw_shot
	add_child(_shot)
	move_child(_shot, 0)
	for n: String in HudView.PARTS:
		var i := Spot.new()
		i.id = n; i.of = self
		i.press = _take.bind(n)
		add(i)
	var again := UiItem.make("again", UiText.t("hudmove.reset"), Color8(200, 90, 40), _reset)
	var done := UiItem.make("done", UiText.t("hudmove.done"), Color8(70, 180, 40), func() -> void: app.pop())
	add(again); add(UiItem.make("hide", "", Color8(60, 100, 200), func() -> void: _hide(_last))); add(done)
	_last = HudView.PARTS[0]
	_words()


func _words() -> void:
	prompts = [["updown", "hudmove.move"], ["accept", "hudmove.put"], ["back", "cancel"]] if held != "" else [["updown", "select"], ["accept", "hudmove.take"], ["alt", "hudmove.show" if HudView.gone(_last) else "hudmove.hide"], ["back", "back"]]


func _exit_tree() -> void: _hud.free()


func _draw_shot() -> void:
	var d := MenuDraw.on(_shot, k)
	d.rect(Rect2(Vector2.ZERO, V), Color.BLACK)
	var t := StylePicture.level(_shot, UiStyles.now(), true)
	_waits = t == null and not StylePicture.gave_up(UiStyles.now())
	if t:
		var high := size.x / t.get_size().aspect()
		_shot.draw_texture_rect(t, Rect2(0, minf(0.0, size.y - high), size.x, maxf(high, size.y)), false)
	_hud.area = Rect2(Vector2.ZERO, size)
	_hud.size = size
	_hud.draw_with(MenuDraw.on(_shot, k))
	MenuDraw._k = k


## The frames stand where the parts were drawn.
func place() -> void:
	_hud.area = Rect2(Vector2.ZERO, size)
	_hud.draw_with(MenuDraw.recorder(k))
	MenuDraw._k = k
	for i in items:
		if i.id in HudView.PARTS:
			var r: Rect2 = _hud.parts.get(i.id, Rect2())
			i.rect = Rect2(r.position / k, r.size / k).grow(4.0) if r.has_area() else Rect2()
	for n in 3: item(["again", "hide", "done"][n]).rect = Rect2(V.x / 2.0 - 390.0 + n * 265.0, V.y / 2.0 - 6.0, 250, 54)
	item("hide").label = UiText.t("hudmove.show" if HudView.gone(_last) else "hudmove.hide") + ": " + UiText.t(NAMES[_last])


func paint(d: MenuDraw) -> void:
	var f := focused()
	var words: String = UiText.t(NAMES[f.id]) if f and NAMES.has(f.id) else UiText.t("hudmove.title")
	var w := maxf(320.0, MenuDraw.text_w(words, 0.6) + 80.0)
	d.info(words, Rect2(V.x / 2.0 - w / 2.0, V.y / 2.0 - 84.0, w, 58), 0.6, MenuDraw.GOLD if held != "" else MenuDraw.WHITE2)


func animate() -> void:
	super()
	if _waits and int(now * 4.0) != int((now - 0.02) * 4.0): _shot.queue_redraw()


# --- Moving -------------------------------------------------------------------------------------

func _mine() -> Dictionary:
	var all: Dictionary = UiSettings.values.hudmove
	var id: String = UiStyles.IDS[UiStyles.now()]
	if not all.has(id): all[id] = {}
	return all[id]


func _take(n: String) -> void:
	if held == n:
		_put_down()
		return
	held = n
	_before = (_mine().get(n, []) as Array).duplicate()
	_again()


## Not shown in a level any more, or again.
func _hide(n: String) -> void:
	if not NAMES.has(n) or not UiSettings.values.has("hudgone"): return
	var id: String = UiStyles.IDS[UiStyles.now()]
	var list: Array = (UiSettings.values.hudgone.get(id, []) as Array).duplicate()
	if n in list: list.erase(n)
	else: list.append(n)
	UiSettings.values.hudgone[id] = list
	UiSettings.save_file()
	_again()


func set_focus(n: int, sound := true) -> void:
	var was := _last
	super(n, sound)
	if focused() and NAMES.has(focused().id): _last = focused().id
	if was != _last: _again()


func _put_down() -> void:
	held = ""
	_grab = Vector2.INF
	UiSettings.save_file()
	_again()


func _by(px: Vector2) -> void:
	var had: Rect2 = _hud.parts.get(held, Rect2())
	if not had.has_area(): return
	var box := Rect2(had.position + px, had.size)          # it stops at the edges of the picture
	box.position = box.position.clamp(Vector2.ZERO, (size - box.size).max(Vector2.ZERO))
	var old: Array = _mine().get(held, [0.0, 0.0])
	var far := (box.position - had.position) / size.y
	_mine()[held] = [snappedf(old[0] + far.x, 0.0001), snappedf(old[1] + far.y, 0.0001)]
	_again()


func _again() -> void:
	_words()
	place()
	_shot.queue_redraw()
	face_part.queue_redraw()
	for i in items: if i.part: i.part.queue_redraw()


func _reset() -> void:
	UiSettings.values.hudmove.erase(UiStyles.IDS[UiStyles.now()])
	UiSettings.values.hudgone[UiStyles.IDS[UiStyles.now()]] = ["name"] if UiStyles.now() == UiStyles.WIIU else []
	held = ""
	UiSettings.save_file()
	_again()


func nav(a: StringName, again := false) -> void:
	var way: Vector2 = {&"left": Vector2.LEFT, &"right": Vector2.RIGHT, &"up": Vector2.UP, &"down": Vector2.DOWN}.get(a, Vector2.ZERO)
	if a == &"alt" and held == "":
		UiSound.play("decide")
		_hide(_last)
		return
	if held == "" or way == Vector2.ZERO:
		super(a, again)
		return
	_by(way * (STEP * 2.0 if again else STEP) * k)


func back() -> void:
	UiSound.play("back")
	if held == "":
		app.pop()
		return
	if _before.is_empty(): _mine().erase(held)
	else: _mine()[held] = _before
	held = ""
	_grab = Vector2.INF
	_again()


func mouse_move(px: Vector2) -> void:
	if _grab == Vector2.INF:
		if held == "": super(px)
		return
	_by(px - _grab)
	_grab = px


func mouse_down(px: Vector2) -> void:
	var n := item_at(px / k)
	if n >= 0 and items[n].id in HudView.PARTS:
		if held != items[n].id:
			held = ""
			set_focus(n, false)
			_take(items[n].id)
		_grab = px
		return
	if held != "": _put_down()
	super(px)


func mouse_up() -> void:
	if _grab != Vector2.INF: _put_down()
