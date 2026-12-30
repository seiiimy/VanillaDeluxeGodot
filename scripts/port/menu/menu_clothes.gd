class_name MenuClothes
extends RefCounted
## Options, Game, Clothes: the colours of cap, shirt and overalls of Mario and Luigi, with both of them beside the list. See OwnColours.

const BAND := 224.0
const LEFT := 520.0
const PARTS := ["cl.cap", "cl.shirt", "cl.legs"]

var m: Variant            # MainMenu


func _init(menu: Variant) -> void: m = menu


func fill() -> void:
	m._header = UiText.t("opt.clothes")
	m.row = clampi(m.row, 0, 5)
	m._p(Rect2(m.M, BAND - 8, LEFT, 350), 1, "", func(d: MenuDraw): m._draw_panel(d, LEFT, 6, 0)).sig = "panel"
	for i in 6:
		var on: bool = i == m.row
		var number := OwnColours.number(i / 3, i % 3)
		var piece: Dictionary = m._p(Rect2(m.M + 14, BAND + 4 + i * 56, LEFT - 28, 60), 1, "pop" if on else "", _row.bind(i, number, on), Callable(), func(): m._hover(i), "cl%d.%d" % [i, number])
		piece.sig = [i, number, on]
		var left: float = piece.r.position.x
		piece.act = func():
			m.row = i
			change(-1 if m._last_mouse.x / m.k - left < 320.0 else 1)
	var x: float = m.M + LEFT + 24
	var w: float = m.V.x - m.M - x
	m._p(Rect2(x, BAND - 8, w, 350), 2, "", func(d: MenuDraw):
		d.card(Rect2(0, 0, w, 350), 26)
		d.fill(Rect2(10, 10, w - 20, 330), 16, [[0.0, Color8(150, 206, 250)], [1.0, Color8(226, 244, 255)]])
		for who in 2: m._draw_character(d, who, Vector2(w * (0.29 + 0.42 * who), 322), 0.44, false)).sig = ["figures", OwnColours.sign_of(0), OwnColours.sign_of(1), w]
	m._note(UiText.t("opt.clothes.help"))
	m._hints = [["updown", "menu.setting"], ["sides", "change"], ["alt", "look.reset"]]


func _row(d: MenuDraw, i: int, number: int, on: bool) -> void:
	var w := LEFT - 28
	m._row_back(d, on, true, w)
	d.text("%s: %s" % [UiText.t(PlayerLook.NAMES[i / 3]), UiText.t(PARTS[i % 3])], Vector2(20, 30), 0.38, MenuDraw.WHITE2, 0, 1, 190)
	var c := 350.0
	for s: float in [-1.0, 1.0]: d.triangle(Vector2(c + s * 124, 30), 9, Vector2(s, 0), MenuDraw.YELLOW if on else Color(1, 1, 1, 0.75), MenuDraw.LINE)
	if number > 0:
		d.circle(Vector2(c - 92, 30), 13, MenuDraw.LINE)
		d.circle(Vector2(c - 92, 30), 10, OwnColours.PALETTE[number])
	d.text(UiText.t(OwnColours.NAMES[number]), Vector2(c + (14 if number > 0 else 0), 30), 0.38, MenuDraw.GOLD if on else MenuDraw.WHITE2, 1, 1, 170)


func nav(a: StringName) -> void:
	match a:
		&"up", &"down":
			m.row = posmod(m.row + (1 if a == &"down" else -1), 6)
			m._moved()
		&"left": change(-1)
		&"right", &"accept": change(1)
		&"alt":
			for keys: Array in OwnColours.KEYS:
				for k: String in keys: UiSettings.put(k, 0)
			_done()


func change(step: int) -> void:
	UiSettings.put(OwnColours.KEYS[m.row / 3][m.row % 3], posmod(OwnColours.number(m.row / 3, m.row % 3) + step, OwnColours.PALETTE.size()))
	_done()


func _done() -> void:
	UiSound.play("cursor")
	if m.app.view.game and m.app.view.game.has_method("dress"): m.app.view.game.dress()      # the running game changes at once
	m._build()
