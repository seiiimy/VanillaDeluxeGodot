class_name HudDs
## What the lower screen of the DS shows during a level, over the one wide picture and in the game's own pictures (MenuDsParts).
## Coins and time stand where the game has them, as far from the edges as on the DS. Everything is measured in dots of the DS.
##
##   level(d, area, p, hud)     area: the picture in screen pixels, p: screen pixels of one dot, hud: its HudView
##   map(d, area, p, hud)

const COIN := Vector2(13, 0)            # places of the game on the upper screen, from the left edge
const TIMES := Vector2(26, 0)
const COINS := Vector2(42, 0)
const CLOCK := 54.0                     # from the right edge
const TIME := 38.0
const HALF := 0.5                       # the things of the lower screen are as large as half of it
const FACE := 0.75                      # but a face beside a number: the DS has larger numbers there, and it is 1.3 times as high as they are
const SECOND := 17.0                    # line below the counters


## Whole screen pixels for every dot: with 5.6 of them, as in a window of 1080 lines, each edge was soft beside the sharp menus.
static func whole(p: float) -> float: return maxf(1.0, roundf(p))


## Coins and time. The wide picture comes without them.
static func counters(d: MenuDraw, area: Rect2, p: float, st: GameState, hud: HudView = null) -> void:
	var left := area.position
	var right := Vector2(area.end.x, area.position.y)
	if hud:                               # the player can move them
		left += hud.moved("coins", Rect2(left + Vector2(11, 0) * p, Vector2(49, 17) * p))
		if st.battle.is_empty(): right += hud.moved("time", Rect2(right + Vector2(-56, 0) * p, Vector2(44, 17) * p))
	MenuDsParts.put(d, "coin", left + COIN * p, p)
	MenuDsParts.put(d, "times", left + TIMES * p, p)
	MenuDsParts.number(d, st.coins, 2, left + COINS * p, p)
	if st.battle.is_empty():
		MenuDsParts.put(d, "clock", right + Vector2(-CLOCK, 0) * p, p)
		MenuDsParts.number(d, st.time, 3, right + Vector2(-TIME, 0) * p, p)


const MEGA := 3
static func level(d: MenuDraw, area: Rect2, p: float, hud: HudView) -> void:
	var st := hud.st
	var left := area.position
	var right := Vector2(area.end.x, area.position.y)
	if not st.battle.is_empty(): return _duel(d, area, p, hud)
	if hud.counters: counters(d, area, p, st, hud)
	var many := _face_step(area, p, st.crew.size()) * maxi(0, st.crew.size() - 1)
	_lives(d, left + Vector2(13, SECOND) * p + hud.moved("lives", Rect2(left + Vector2(11, SECOND) * p, Vector2(49 + many, 18) * p)), p, hud, _face_step(area, p, st.crew.size()))
	_stars(d, right + Vector2(-14.0, SECOND + 9.0) * p + hud.moved("stars", Rect2(right + Vector2(-68, SECOND) * p, Vector2(56, 18) * p)), p, hud)
	if st.has_course() and hud.road(): _road(d, Vector2(left.x + 13.0 * p, area.end.y - 20.0 * p) + hud.moved("road", Rect2(left.x + 7.0 * p, area.end.y - 32.0 * p, 124.0 * p, 28.0 * p)), p, hud)
	if st.has_course(): _name(d, area, p, hud)
	var middle := Vector2(area.get_center().x, area.position.y + 19.0 * p)
	var n := maxi(1, st.crew.size())
	var step := 36.0
	if n > 2:                            # between the lives and the Star Coins. In a narrow picture they are smaller
		var from := 60.0 + (n - 1) * _face_step(area, p, n)
		var to := area.size.x / p - 68.0
		step = minf(36.0, (to - from) / n)
		middle.x = area.position.x + clampf(area.size.x / p / 2.0, from + step * n / 2.0, to - step * n / 2.0) * p
	var who: Array = st.keys.get("players", [])
	if n == 1 and not who.is_empty() and int(who[0].get("power", 0)) == MEGA: middle = right + Vector2(-26.0, 66.0) * p       # his bar is up there in the middle
	middle += hud.moved("item", Rect2(middle - Vector2(18.0 + (n - 1) * step / 2.0, 18.0) * p, Vector2(36.0 + (n - 1) * step, 36.0) * p))
	for i in n: _item(d, middle + Vector2((i - (n - 1) / 2.0) * step * p, 0), p, hud, i, step / 36.0)


## World and course, small below the lives: the lower screen of the DS says it, and that is not seen here.
static func _name(d: MenuDraw, area: Rect2, p: float, hud: HudView) -> void:
	var was := [d.origin, d.k]
	var word := hud.level_name()
	d.k = p * 192.0 / MenuDraw.H
	MenuDraw._k = d.k
	var at := Vector2(13.0, SECOND + 25.0) * p
	d.origin = area.position + hud.moved("name", Rect2(area.position + at - Vector2(2.0, 6.0) * p, Vector2(MenuDraw.text_w(word, 0.46) * d.k + 4.0 * p, 12.0 * p)))
	d.text(word, at / d.k, 0.46, MenuDraw.WHITE2, 0, 1)
	d.origin = was[0]
	d.k = was[1]


## Both screens are shown, and the lower one of the DS has a place for one item only: a ring for each player in the free part of the window.
static func boxes(d: MenuDraw, room: Rect2, hud: HudView) -> void:
	var n := hud.st.crew.size()
	var row := room.size.x >= room.size.y
	var cell := minf(room.size.x / n, room.size.y) if row else minf(room.size.x, room.size.y / n)
	var p := minf(cell / 40.0, 5.0)            # a ring is 32 dots, and his face stands beside it
	for i in n:
		var step := (i - (n - 1) / 2.0) * p * 40.0
		_item(d, room.get_center() + (Vector2(step, 0) if row else Vector2(0, step)), p, hud, i)


## The larger free place beside the lower screen: below it, or at its side.
static func free_place(view: Vector2, main: Rect2, sub: Rect2, n: int) -> Rect2:
	var best := Rect2()
	var size := 0.0
	var all := main.merge(sub)
	for r: Rect2 in [Rect2(sub.position.x, sub.end.y, sub.size.x, view.y - sub.end.y), Rect2(sub.end.x, sub.position.y, view.x - sub.end.x, sub.size.y),
			Rect2(all.position.x, all.end.y, all.size.x, view.y - all.end.y), Rect2(0, all.position.y, all.position.x, all.size.y)]:
		if r.size.x <= 0.0 or r.size.y <= 0.0 or r.grow(-1).intersects(main) or r.grow(-1).intersects(sub): continue
		var cell := maxf(minf(r.size.x / n, r.size.y), minf(r.size.x, r.size.y / n))
		if cell > size + 1.0:
			size = cell
			best = r
	return best if size >= 30.0 else Rect2()


static func _face_step(area: Rect2, p: float, n: int) -> float: return 12.0 if n > 2 and area.size.x / p < 300.0 else 15.0


## A face with the left upper corner of its 24 x 24 dots at a place.
static func _face(d: MenuDraw, who: int, corner: Vector2, p: float, look := 0, mod := Color.WHITE) -> void:
	MenuDsParts.put(d, PlayerLook.name_of("head", who, look), corner + MenuDsParts.middle("head0") * p, p, mod)


## at: the corner of the line. A face stands in the middle of 24 x 24 dots around (7, 9). Cross and number stand below those of the coins.
static func _lives(d: MenuDraw, at: Vector2, p: float, hud: HudView, each := 15.0) -> void:
	var st := hud.st
	var q := whole(p * FACE)
	var corner := at + Vector2(7.0, 9.0) * p - Vector2(12.0, 12.0) * q
	var step := each * maxi(0, st.crew.size() - 1)
	if st.crew.is_empty(): _face(d, st.character, corner, q, st.look)
	for i in st.crew.size(): _face(d, st.crew[i].character, corner + Vector2(i * each, 0) * p, q, st.crew[i].look, hud._dim(i))
	MenuDsParts.put(d, "times", at + Vector2(TIMES.x - COIN.x + step, 0) * p, p)
	MenuDsParts.number(d, st.lives, 2, at + Vector2(COINS.x - COIN.x + step, 0) * p, p)


## at: middle of the right one's right edge.
static func _stars(d: MenuDraw, at: Vector2, p: float, hud: HudView) -> void:
	if hud._stars() == 0: return
	for i in 3:
		var spot := at + Vector2(-8.0 - (2 - i) * 18.0, 0) * p
		var got: bool = hud.st.star_coins[i]
		MenuDsParts.put(d, "hole", spot, whole(p * HALF))
		if not got: continue
		var g := float(hud.st.panel[i]) / 4096.0 if not hud.st.panel.is_empty() else hud._star_scale(i)
		if g > 0.0: MenuDsParts.put(d, "star", spot, whole(p * HALF) * g)


## Mario vs. Luigi. As on the DS: Mario's Big Stars and tries on the left, Luigi's on the right. How many coins there are the game says itself in the
## middle, so the ring with the item hangs on the right. Below: the line of the lower screen with both of them and the Big Star.
static func _duel(d: MenuDraw, area: Rect2, p: float, hud: HudView) -> void:
	var st := hud.st
	var right := Vector2(area.end.x, area.position.y)
	if hud.counters:                      # else the picture is the one of the DS and has them
		for figure in 2:
			var who := st.character ^ figure     # 0 the own player
			var goal := 2 if int(st.battle[who]) > 9 else 1
			var at := area.position if figure == 0 else right - Vector2(72.0, 0) * p
			MenuDsParts.put(d, "bigstar", at + Vector2(21.0, 8.0) * p, whole(p * HALF))
			MenuDsParts.put(d, "times", at + Vector2(26.0, 0) * p, p)
			MenuDsParts.number(d, int(st.battle[who]), goal, at + Vector2(42.0, 0) * p, p)
			_face(d, figure, at + Vector2(21.0, SECOND + 10.0) * p - Vector2(12.0, 12.0) * whole(p * FACE), whole(p * FACE))
			if st.tries.is_empty(): continue
			MenuDsParts.put(d, "times", at + Vector2(26.0, SECOND + 1.0) * p, p)
			MenuDsParts.number(d, st.tries[who], 1 if st.tries[who] < 10 else 2, at + Vector2(42.0, SECOND + 1.0) * p, p)
	if hud.road() and st.track.size() > 2: _duel_road(d, Vector2(area.position.x + 13.0 * p, area.end.y - 28.0 * p), p, hud)
	_item(d, area.end - Vector2(26.0, 26.0) * p, p, hud, 0)


static func _duel_road(d: MenuDraw, at: Vector2, p: float, hud: HudView) -> void:
	const LONG := 209.0                   # of the line, sub_screen_panel.cpp
	var st := hud.st
	var q := whole(p * HALF)
	MenuDsParts.put(d, "duelroad", at, q)
	for i in range(st.track.size() - 1, 1, -1):
		if st.track[i] >= 0.0: MenuDsParts.put(d, "bigstar", at + Vector2(8.0 + LONG * st.track[i], 8.0) * q, q)
	for who in [1, 0]:
		if who == 0 and not st.alive and fmod(hud.now, 8 * HudView.FRAME) < 4 * HudView.FRAME: continue
		var figure: int = st.character ^ who
		MenuDsParts.put(d, "duel%d" % figure, at + Vector2(8.0 + LONG * st.track[who], -9.0 if figure == 0 else 25.0) * q, q)


## The road of the course with the face on it, half as large as on the lower screen.
static func _road(d: MenuDraw, at: Vector2, p: float, hud: HudView) -> void:
	var st := hud.st
	var q := whole(p * HALF)
	MenuDsParts.put(d, "course0", at, q)
	if st.checkpoint >= 0.0: MenuDsParts.put(d, "flag", at + Vector2(4.0 + 212.0 * st.checkpoint, 24.0) * q, q)
	if st.alive or fmod(hud.now, 8 * HudView.FRAME) >= 4 * HudView.FRAME:
		var x := 4.0 + 212.0 * clampf(st.progress, 0.0, 1.0)
		MenuDsParts.put(d, "arrow", at + Vector2(x, 6.0) * q, q)
		_face(d, st.character, at + Vector2(x - 11.0, -18.0) * q, q, st.look)


## The ring with the item that is kept. It grows, wobbles and flies up exactly as the game moves it.
static func _item(d: MenuDraw, m: Vector2, p: float, hud: HudView, who: int, size := 1.0) -> void:
	var st := hud.st
	var q := whole(p * HALF * size)
	var what: int = st.reserve if st.crew.is_empty() else st.crew[who].reserve
	var kind: int = st.reserve_kind if st.crew.is_empty() else st.crew[who].kind
	var pic := "item%d" % what + ("x%d" % kind if kind > 0 else "")
	MenuDsParts.put(d, "ring", m, q)
	if what == 0: MenuDsParts.put(d, "none", m, q)
	if what > 0 and d.ci:
		var g := 1.0; var turn := 0.0; var up := 0.0
		if who == 0 and not st.panel.is_empty():
			g = float(st.panel[3]) / 4096.0
			turn = float(st.panel[4]) * TAU / 65536.0
			up = float(st.panel[5])
		var texture := hud.reserve_texture(what, UiStyles.WIDE)
		var center := m + Vector2(0, up) * q
		if not is_zero_approx(turn):
			d.ci.draw_set_transform(center, turn)
			center = Vector2.ZERO
		if texture:
			var extent := texture.get_size() * q * g
			d.ci.draw_texture_rect(texture, Rect2(center - extent * 0.5, extent), false, d.c(Color.WHITE))
		else:
			MenuDsParts.put(d, pic, center, q * g)
		if not is_zero_approx(turn): d.ci.draw_set_transform(Vector2.ZERO)
	if not st.crew.is_empty(): _face(d, st.crew[who].character, m + Vector2(-38.0, -36.0) * q, q, st.crew[who].look, hud._dim(who))
	hud.areas["item" if who == 0 else "item%d" % (who + 1)] = Rect2(m - Vector2(32, 32) * q, Vector2(64, 64) * q)


static func map(d: MenuDraw, area: Rect2, p: float, hud: HudView) -> void:
	if hud.picking >= 0 and hud.below.has_area():      # the lower screen lies over the map: which of its worlds is chosen
		var q := hud.below.size.y / 192.0
		for i in 8:
			hud.areas["world%d" % i] = Rect2(hud.below.position + (Vector2(HudView.WORLD_SPOTS[i]) - Vector2(21, 19)) * q, Vector2(42, 38) * q)
		var spot := hud.below.position + Vector2(HudView.WORLD_SPOTS[hud.picking]) * q
		MenuDsParts.put(d, "arrow", spot + Vector2(0, -34.0 - 3.0 * absf(sin(hud.now * 5.0))) * q, q)
		return
	_lives(d, Vector2(area.end.x - 58.0 * p, area.position.y + 5.0 * p), p, hud)
	if hud.friend.is_empty() or hud.friend.get("message", "") == "":
		var word := UiText.t("hud.worlds")             # the button that opens the list of the worlds
		var k := p * 192.0 / MenuDraw.H
		d.origin = area.position
		d.k = k
		var v := area.size / k
		var at := Vector2(v.x - 26.0 - MenuDraw.text_w(word, 0.36), 112.0)
		d.text(word, at, 0.36, MenuDraw.WHITE2, 0, 1)
		var kw := d.key_width("touch") * 34.0 / 42.0
		hud._key(d, "touch", Vector2(at.x - kw - 10.0, at.y - 17.0), 34.0)
		hud.areas["worlds"] = d.px(Rect2(at.x - kw - 14.0, at.y - 22.0, v.x - at.x + kw + 14.0, 44.0))
