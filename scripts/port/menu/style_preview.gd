class_name StylePreview
## What a style looks like, small, for the page that offers them: the picture of the whole screen at the beginning of World 1-1, and
## on it what belongs to that style. Both screens of the DS, the DS picture wide with the game's own symbols, or the buttons of the
## menus. Every part is the real one, see StylePicture and MenuDsParts.

const BUTTONS := [["menu.story", Color8(70, 180, 40), "im_marioIcon_01"], ["menu.mvl", Color8(40, 120, 220), "vs"], ["menu.mini", Color8(40, 150, 160), "im_star_02"]]
static var _hud: HudView


## Draws into 16 : 9. True while the picture is still being made: then draw it again a moment later.
static func draw(d: MenuDraw, r: Rect2, style: int) -> bool:
	if d.ci == null: return false
	var t := StylePicture.level(d.ci, style, true)
	match style:
		UiStyles.ORIGINAL: _both(d, r, t)
		UiStyles.WIDE: _wide(d, r, t)
		_: _menu(d, r, t, style)
	var ink := Color(0, 0.03, 0.12, 0.55)
	d.line(r, 0.0 if MenuDraw.skin == "ds" else 8.0, 1.5, ink, ink)
	return t == null and not StylePicture.gave_up(style)


## As on the screen: the upper one large, the lower one smaller beside it, black around them.
static func _both(d: MenuDraw, r: Rect2, t: Texture2D) -> void:
	d.rect(r, Color.BLACK)
	var a := r.size.x * 0.545
	var b := a * 0.75
	var gap := (r.size.x - a - b) / 3.0
	var up := Rect2(r.position + Vector2(gap, (r.size.y - a * 0.75) / 2.0), Vector2(a, a * 0.75))
	var low := Rect2(r.position + Vector2(gap * 2.0 + a, (r.size.y - b * 0.75) / 2.0), Vector2(b, b * 0.75))
	if t: _part(d, t, up, Rect2(StylePicture.SIDE / 342.0, 0, 256.0 / 342.0, 1))
	else: MenuSkinDs.view(d, up, 0)
	var below := StylePicture.lower()
	if below: _part(d, below, low, Rect2(0, 0, 1, 1))


static func _part(d: MenuDraw, t: Texture2D, r: Rect2, src: Rect2) -> void:
	d.ci.draw_texture_rect_region(t, d.px(r), Rect2(src.position * t.get_size(), src.size * t.get_size()), d.c(Color.WHITE), false, true)


static func _wide(d: MenuDraw, r: Rect2, t: Texture2D) -> void:
	if t: _part(d, t, r, Rect2(0, 0, 1, 1))
	else: MenuSkinDs.view(d, r, 0)
	if not MenuDsParts.usable(): return
	if _hud == null:
		_hud = HudView.new()
		var st := GameState.new()
		st.scene = "level"; st.world = 1; st.node = 1; st.lives = 5; st.coins = 12; st.time = 400; st.reserve = 1
		st.star_coins = [true, false, false]
		st.keys = {"star_coins": [], "reserve": 1, "progress": 0.0, "scene": "level"}
		_hud.st = st
		_hud.counters = true
	var box := d.px(r)
	HudDs.level(d, box, box.size.y / 192.0, _hud)


static func _menu(d: MenuDraw, r: Rect2, t: Texture2D, style: int) -> void:
	var worn := MenuDraw.skin
	var there := UiStyles.why_not(style) == ""
	if t: _part(d, t, r, Rect2(0, 0, 1, 1))
	else:
		MenuDraw.wear("")
		MenuBack.picture_of(d, r, 0, -1)
	MenuDraw.wear(UiStyles.SKINS[style] if there else "")
	var w := r.size.x * 0.56
	var h := r.size.y * 0.2
	for i in 3:
		var b := Rect2(r.position.x + r.size.x * 0.4, r.position.y + r.size.y * (0.1 + 0.27 * i), w, h)
		if style == UiStyles.WIIU and MenuDraw.skin != "wiiu": _silver(d, b, UiText.t(BUTTONS[i][0]), i == 0)
		else: d.button(UiText.t(BUTTONS[i][0]), BUTTONS[i][1], b, i == 0, h * 0.0098, BUTTONS[i][2] if style == UiStyles.WIIU else "")
	MenuDraw.wear(worn)


## Before the player's Wii U files are there: silver buttons of our own.
static func _silver(d: MenuDraw, r: Rect2, label: String, on_it: bool) -> void:
	var rad := r.size.y * 0.48
	d.soft(Rect2(r.position + Vector2(0, 3), r.size), rad, 8, Color(0, 0.05, 0.2, 0.4))
	if on_it: d.line(r.grow(3.0), rad + 3.0, 2.5, MenuDraw.YELLOW, MenuDraw.YELLOW)
	d.fill(r, rad, [[0.0, Color.WHITE], [0.55, Color8(226, 238, 244)], [1.0, Color8(176, 204, 218)]])
	d.text(label, r.get_center(), r.size.y * 0.0098, [Color8(70, 84, 104)], 1, 1, r.size.x - 20.0, Color(1, 1, 1, 0.0), 0.0)
