class_name MenuClothes
extends RefCounted
## Options, Game, Clothes, and Y on the page Choose a Character: the colours of cap, shirt and overalls. A page for each brother: the first line turns it. See OwnColours.

const BAND := 224.0
const LEFT := 520.0
const PARTS := ["cl.cap", "cl.shirt", "cl.legs"]
const ROWS := 4           # who, and his three parts

var m: Variant            # MainMenu
var who := 0              # whose page
var from_who := -1        # came from the page Choose a Character: who was chosen there


func _init(menu: Variant) -> void: m = menu


func fill() -> void:
	m._header = "%s: %s" % [UiText.t("opt.clothes"), UiText.t(PlayerLook.NAMES[who])]
	m.row = clampi(m.row, 0, ROWS - 1)
	var high := 26.0 + ROWS * 64.0
	m._p(Rect2(m.M, BAND - 8, LEFT, high), 1, "", func(d: MenuDraw): d.card(Rect2(0, 0, LEFT, high), 26)).sig = ["panel", who]
	for i in ROWS:
		var on: bool = i == m.row
		var number := OwnColours.own(who, i - 1) if i > 0 else 0
		var piece: Dictionary = m._p(Rect2(m.M + 14, BAND + 4 + i * 64, LEFT - 28, 60), 1, "pop" if on else "", _row.bind(i, number, on), Callable(), func(): m._hover(i), "cl%d.%d.%d" % [who, i, number])
		piece.sig = [who, i, number, on]
		var left: float = piece.r.position.x
		piece.act = func():
			m.row = i
			change(-1 if m._last_mouse.x / m.k - left < 320.0 else 1)
	var x: float = m.M + LEFT + 24
	var w: float = m.V.x - m.M - x
	m._p(Rect2(x, BAND - 8, w, 350), 2, "", func(d: MenuDraw):
		d.card(Rect2(0, 0, w, 350), 26)
		d.fill(Rect2(10, 10, w - 20, 330), 16, [[0.0, Color8(150, 206, 250)], [1.0, Color8(226, 244, 255)]])
		m._draw_character(d, who, Vector2(w * 0.5, 326), 0.5, false)).sig = ["figure", who, OwnColours.sign_of(who), w]
	m._note(UiText.t("opt.clothes.help"))
	m._hints = [["updown", "menu.setting"], ["sides", "change"], ["alt", "look.reset"]]


func _row(d: MenuDraw, i: int, number: int, on: bool) -> void:
	var w := LEFT - 28
	m._row_back(d, on, true, w)
	d.text(UiText.t(PARTS[i - 1] if i > 0 else "menu.char"), Vector2(20, 30), 0.38, MenuDraw.WHITE2, 0, 1, 190)
	var c := 350.0
	for s: float in [-1.0, 1.0]: d.triangle(Vector2(c + s * 124, 30), 9, Vector2(s, 0), MenuDraw.YELLOW if on else Color(1, 1, 1, 0.75), MenuDraw.LINE)
	if number > 0:
		d.circle(Vector2(c - 92, 30), 13, MenuDraw.LINE)
		d.circle(Vector2(c - 92, 30), 10, OwnColours.PALETTE[number])
	d.text(UiText.t(OwnColours.NAMES[number] if i > 0 else PlayerLook.NAMES[who]), Vector2(c + (14 if number > 0 else 0), 30), 0.38, MenuDraw.GOLD if on else MenuDraw.WHITE2, 1, 1, 170)


func nav(a: StringName) -> void:
	match a:
		&"up", &"down":
			m.row = posmod(m.row + (1 if a == &"down" else -1), ROWS)
			m._moved()
		&"left": change(-1)
		&"right", &"accept": change(1)
		&"alt":
			for k: String in OwnColours.KEYS[who]: UiSettings.put(k, 0)
			_done()


func change(step: int) -> void:
	if m.row == 0: who = 1 - who
	else: UiSettings.put(OwnColours.KEYS[who][m.row - 1], posmod(OwnColours.own(who, m.row - 1) + step, OwnColours.PALETTE.size()))
	_done()


func _done() -> void:
	UiSound.play("cursor")
	if m.app.view.game and m.app.view.game.has_method("dress"): m.app.view.game.dress()      # the running game changes at once
	if m.app.open_play: m.app.open_play.renamed()                                            # and with those who play along
	m._build()
