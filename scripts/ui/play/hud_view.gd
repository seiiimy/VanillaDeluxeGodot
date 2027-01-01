class_name HudView
extends Control
## Everything the DS bottom screen shows during a level and on the map, small in the corners of the window: over the
## picture when it is wide, beside it when it is 4:3. In the design of the menu. It only reads GameState and draws.
## `areas` holds the clickable places in screen pixels.

## Centres of the eight world buttons on the original map screen (UI_O_1P_course_select_d.bnbl).
const WORLD_SPOTS := [Vector2i(23, 137), Vector2i(65, 137), Vector2i(107, 118), Vector2i(107, 158), Vector2i(149, 135), Vector2i(191, 116), Vector2i(191, 156), Vector2i(233, 135)]
const ITEM_SPOT := Vector2i(220, 156)      # centre of the item box (UI_O_1P_game_in_d.bnbl)
const FRAME := 1.0 / 60.0
const SIDE := 178.0            # units the corners need beside a 4:3 picture
const LocalItems := preload("res://scripts/port/mod_assets.gd")
const ITEMS := ["", "im_kinoko_02", "im_fireFlower_02", "im_shell_DS", "im_mameKinoko_02", "im_mega_DS"]
const PAUSE := [Color8(70, 180, 40), Color8(40, 120, 220), Color8(220, 120, 40), Color8(210, 50, 45)]      # Continue, map, options, leave
const EXTRAS := ["im_fireFlower_02", "im_iceFlower_02", "im_propeller_02", "im_acorn_02"]      # Deluxe mode: which flower it is
const EDGE := 26.0             # distance to the edges of the window
const HYBRID_RING := 44.0
const HYBRID_COLUMN := 64.0
const HYBRID_ROW := 62.0
const HYBRID_TOP := 10.0
const HYBRID_COIN_GAP := 40.0
const AIR := 14.0              # least distance to a picture beside the HUD

var st: GameState
var hammer_reserve: Texture2D
var how := "none"          # none, side, over, top: only coins and time, the rest is on the lower screen
var area := Rect2()        # the part of the screen the HUD may use, in screen pixels
var gap := 0.0             # free width beside the picture, in screen pixels
var taken := 0.0           # screen pixels at the top of the picture where the game itself draws coins and time
var counters := false      # coins and time are drawn here, because the picture does not have them
var friend := {}           # GameSource.connection()
var picking := -1: set = _pick          # world under the cursor in the world list, -1 when closed
var pick_at := -9.0
var menu_here := false     # a 3D style: the pause menu of the DS is drawn here
var areas := {}            # name -> Rect2
var measure := false      # a recorder asks for the places of this style, too, not only of those that the layout tests know
var parts := {}            # name of PARTS -> Rect2 in screen pixels, where it was drawn
const PARTS := ["lives", "stars", "coins", "time", "score", "name", "item", "road"]      # what can be moved, HudMoveScreen
var room := Rect2()        # both screens are shown: the free place for the items of three and four players. The DS shows only one
var below := Rect2()       # style Original Widescreen: where the lower screen lies over the picture right now
var now := 0.0
var star_at := [-9.0, -9.0, -9.0]
var item_at := -9.0        # last change of the item box
var item_gone := 0         # item that is flying out
var _kinds := [0, 0]       # which flower it was, and is
var life_at := -9.0
var coin_at := -9.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _pick(world: int) -> void:
	if (world < 0) != (picking < 0):
		pick_at = now
	picking = world


func happened(events: Array[String], old_item: int) -> void:
	for e in events:
		match e:
			"star0", "star1", "star2": star_at[int(e[4])] = now
			"item_new": item_at = now; item_gone = 0
			"item_used": item_at = now; item_gone = old_item; _kinds[0] = _kinds[1]
			"life": life_at = now
			"coin": coin_at = now


func _process(delta: float) -> void:
	now += delta
	if st and st.reserve > 0: _kinds[1] = st.reserve_kind
	if visible and (how != "none" or room.has_area()) and st:
		var sig := [UiStyles.now(), hammer_reserve, UiSettings.num("hudshow"), UiSettings.values.get("hudgone", {}).hash(), menu_here, st.page if menu_here else 0, room, friend.duplicate(), how, area, gap, taken, counters, picking, UiNav.picture_kind(), st.scene, st.sub, st.panel, st.wallpaper, st.world, st.node, st.lives, st.coins, st.score, st.time, st.star_coins.duplicate(),
			st.star_total, st.battle, st.progress, st.checkpoint, st.character, st.reserve, st.reserve_kind, st.reserve_ready, st.crew, st.look, st.alive, st.challenge, st.bonus, st.worlds.duplicate(), int(now / 10.0) if st.here > 1 else 0]
		if sig != _drawn or _moves():
			_drawn = sig
			queue_redraw()


var _drawn := []


## True while something in the HUD moves by itself.
func _moves() -> bool:
	return menu_here or picking >= 0 or not st.alive or (st.reserve_ready and st.reserve > 0) or st.crew.any(func(q: Dictionary) -> bool: return q.ready) or (st.time < 100 and st.scene == "level") \
		or now - maxf(maxf(maxf(star_at[0], star_at[1]), maxf(star_at[2], item_at)), maxf(maxf(life_at, coin_at), pick_at)) < 2.0


func _draw() -> void:
	draw_with(MenuDraw.on(self, 1.0))


func shown() -> bool:
	return st != null and how != "none" and st.scene in ["level", "map"]


## Who wants more of the picture: nothing is drawn during a level. A match, the menu of the game and what a friend does stay.
func hidden() -> bool:
	return UiSettings.num("hudshow") == 2 and st.scene == "level" and st.battle.is_empty() and not menu_here and picking < 0


## The player does not want to see this part in this style. A match against each other shows all it needs.
static func gone(id: String) -> bool:
	return id in UiSettings.values.get("hudgone", {}).get(UiStyles.IDS[clampi(UiStyles.now(), 0, UiStyles.IDS.size() - 1)], [])


const NOWHERE := Vector2(-100000, -100000)       # a part that is not shown is drawn there

## How far the player has moved a part, in screen pixels, and never out of the picture. box: where it stands by itself, in screen pixels.
func moved(id: String, box: Rect2) -> Vector2:
	var style: Dictionary = UiSettings.values.get("hudmove", {}).get(UiStyles.IDS[clampi(UiStyles.now(), 0, UiStyles.IDS.size() - 1)], {})
	var by := Vector2.ZERO
	if style.has(id) and st.battle.is_empty() and how != "side":
		by = Vector2(style[id][0], style[id][1]) * area.size.y
		by = by.clamp((area.position - box.position).min(Vector2.ZERO), (area.end - box.end).max(Vector2.ZERO)).round()
	if gone(id) and not measure and st.battle.is_empty(): return NOWHERE
	parts[id] = Rect2(box.position + by, box.size)
	return by


## What is drawn from now on belongs to this part. box: its place in units
func part(d: MenuDraw, id: String, box: Rect2) -> void:
	d.origin = area.position
	d.origin += moved(id, d.px(box))


func road() -> bool: return UiSettings.num("hudshow") == 0


## 1 = as large as it always was. With three and four players there is no room for more.
func share() -> float:
	return [0.75, 1.0, 1.0 if st != null and st.crew.size() > 2 else 1.3][UiSettings.num("hudsize")]


## Draws everything. The layout tests call this with a recorder.
func draw_with(d: MenuDraw) -> void:
	areas.clear()
	parts.clear()
	if how in ["none", "top"] and room.has_area() and st != null and st.scene == "level" and st.crew.size() > 2: HudDs.boxes(d, room, self)
	if not shown():
		return
	if hidden():
		if not friend.is_empty():
			d.origin = area.position
			d.k = unit(area.size, how, gap)
			_friend(d, area.size / d.k)
		return
	if how == "top":
		var p := area.size.y / 192.0
		if st.scene == "level" and counters: HudDs.counters(d, area, p, st)
		if not friend.is_empty():
			d.origin = area.position
			d.k = unit(area.size, how, gap)
			_friend(d, area.size / d.k, 5.0 * p / d.k)      # the items are on the strip below
		return
	if UiStyles.is_wide() and MenuDsParts.usable() and (d.ci or measure):      # the DS game's own pictures
		var dot := HudDs.whole(area.size.y / 192.0 * (share() if st.scene == "level" else 1.0))
		if st.scene == "map": HudDs.map(d, area, dot, self)
		else: HudDs.level(d, area, dot, self)
		if not friend.is_empty():
			d.origin = area.position
			d.k = unit(area.size, how, gap)
			_friend(d, area.size / d.k, 14.0 if st.scene == "map" else 40.0 * dot / d.k)      # below the items
		return
	d.halo = 0.75
	d.origin = area.position
	d.k = unit(area.size, how, gap)
	if st.scene == "level" and not menu_here: d.k = d.k * share() if how != "side" or gap <= 0.0 else minf(d.k * share(), gap / SIDE)
	var v := area.size / d.k
	var real := HudWiiu.usable()               # the display of the Wii U game, from its own files
	if st.scene == "map":
		if real and counters: HudWiiu.map(d, v, self)
		else: _map(d, v)
	else:
		if real: HudWiiu.level(d, v, self)
		else: _level(d, v)
	if not friend.is_empty():
		_friend(d, v)
	if menu_here: _pause(d, v)


## The pause menu of the game in the look of the style. The game itself moves the cursor and does what is chosen.
func _pause(d: MenuDraw, v: Vector2) -> void:
	var p: Array = st.page
	if p[0] == 2 or p[0] > 3: return                       # the options are on the lower screen, messages in the picture of the DS
	d.rect(Rect2(Vector2.ZERO, v), Color(0, 0.02, 0.08, 0.45))
	if p[0] == 0:
		var b := Rect2(v.x / 2.0 - 230.0, v.y / 2.0 - 196.0, 460, 392)
		d.window(b)
		for i in 4:
			var r := Rect2(b.position + Vector2(40, 30 + i * 86), Vector2(380, 72))
			d.button(UiText.t("stop.%d" % i), PAUSE[i], r, i == p[1], 0.56, "", i != 1 or p[2] != 0)
	else:
		var b := Rect2(v.x / 2.0 - 340.0, v.y / 2.0 - 130.0, 680, 260)
		d.window(b)
		d.text_box(UiText.t("stop.map" if p[0] == 1 else "stop.quit"), Vector2(v.x / 2.0, b.position.y + 34.0), 0.46, 600.0, 44.0, MenuDraw.WHITE2, 1)
		for i in 2:
			d.button(UiText.t("yes" if i == 0 else "no"), PAUSE[1 + i * 2], Rect2(v.x / 2.0 - 250.0 + i * 270.0, b.end.y - 104.0, 230, 72), i == p[3], 0.56)


## Online: signal bars with the friend's name, and the message of the game while it waits.
func _friend(d: MenuDraw, v: Vector2, top := 14.0) -> void:
	MenuDraw._k = d.k                        # the dots of the DS letters are as large as here, not as in the menus: the plate has to fit
	var size := 0.46 if MenuDraw.skin == "ds" else 0.3      # the letters of the DS have few sizes, the small one cannot be read
	if friend.get("sign", "") != "":         # the own game is open and nobody is here yet
		var sw := MenuDraw.text_w(friend.sign, size - 0.02) + 58.0
		var s := Rect2((v.x - sw) / 2.0, top, sw, 34)
		d.plate(s, MenuDraw.DARK, 0.5)
		d.icon("globe", Vector2(s.position.x + 24, s.get_center().y), 24)
		_hud_text(d, friend.sign, Vector2(s.position.x + 42, s.get_center().y), size - 0.02, MenuDraw.WHITE2)
		return
	var n := MenuOnline.quality(friend.ping, friend.loss)
	var word: String = friend.name if friend.get("whole", false) else MenuOnline.short(friend.name)
	if n in [1, 2]:
		word += ": " + UiText.t("online.quality%d" % n)
	var w := MenuDraw.text_w(word, size) + 78.0
	var r := Rect2((v.x - w) / 2.0, top if st.battle.is_empty() else maxf(top, 66.0), w, 38)      # Mario vs. Luigi has a sign of its own up there
	d.plate(r, MenuDraw.DARK, 0.6)
	MenuOnline.draw_bars(d, Vector2(r.position.x + 18, r.end.y - 9), 20.0, n)
	_hud_text(d, word, Vector2(r.position.x + 58, r.get_center().y), size, MenuDraw.WHITE2)
	if friend.message != "":
		var mw := MenuDraw.text_w(friend.message, 0.46) + 80.0
		_hud_info(d, friend.message, Rect2((v.x - mw) / 2.0, v.y / 2.0 - 32, mw, 64), 0.46)


## Screen pixels per unit. Beside a narrow gap the HUD gets smaller instead of covering the picture.
static func unit(size: Vector2, how_now: String, gap := 0.0) -> float:
	var k := minf(size.x / MenuDraw.W, size.y / MenuDraw.H)
	if size.x < size.y * 1.5:                  # nearly square windows: the HUD is over the picture, so keep it readable
		k = size.y / 960.0 * minf(1.0, size.x / size.y / 1.2)
	return k if how_now != "side" or gap <= 0.0 else minf(k, gap / SIDE)


func d_unit() -> float:
	return unit(area.size, how, gap)


# --- Level --------------------------------------------------------------------------------------

func _level(d: MenuDraw, v: Vector2) -> void:
	var top := EDGE + (taken / d.k if not counters and how == "over" else 0.0)
	var compact := UiStyles.now() == UiStyles.HYBRID
	var top_row := top + (HYBRID_TOP if compact else 16.0)
	var y := top_row
	var small := how == "side" and st.crew.size() > 2          # beside a 4:3 picture the number stands below them
	var step := 30.0 if small else 36.0
	if st.battle.is_empty():
		part(d, "lives", Rect2(EDGE, y - 20.0, 126.0 + step * maxi(0, st.crew.size() - 1), 78.0 if small else 40.0))
		for i in maxi(1, st.crew.size()):          # one supply of lives for all
			_draw_face_of(d, i, Vector2(EDGE + (16 if small else 22) + i * step, y - _pop(life_at) * 7.0), 30 if small else 38, _dim(i))
		if small: y += 38.0
		_hud_text(d, "x%02d" % st.lives, Vector2(EDGE + (2.0 if small else 52.0 + step * maxi(0, st.crew.size() - 1)), y), 0.5, MenuDraw.WHITE2, 0, 0.0, "number")
	if counters and st.battle.is_empty():
		y += HYBRID_COIN_GAP if compact else 46.0
		part(d, "coins", Rect2(EDGE, y - 20.0, 126, 40))
		_counter_icon(d, "im_coin_01", "hud_coin", Vector2(EDGE + 22, y - _pop(coin_at) * 7.0), 36)
		_hud_text(d, "x%02d" % st.coins, Vector2(EDGE + 52, y), 0.5, MenuDraw.WHITE2, 0, 0.0, "number")
	d.origin = area.position
	if not st.battle.is_empty():
		y = _battle(d, y)
	elif _stars() > 0:
		y += 48.0
		part(d, "stars", Rect2(EDGE, y - 20.0, 132, 40))
		for i in 3:
			var got: bool = st.star_coins[i]
			d.icon("im_collectionCoin_01" if got else "im_collectionOff_00", Vector2(EDGE + 21 + i * 44, y), 38, Color.WHITE)
			var g := (float(st.panel[i]) / 4096.0 if not st.panel.is_empty() else _star_scale(i)) if got else 1.0
			if g > 1.0:
				d.icon("im_collectionCoin_01", Vector2(EDGE + 21 + i * 44, y), 38 * g)
	if st.has_course() or (compact and st.battle.is_empty()):
		y += 42.0
		part(d, "name", Rect2(EDGE, y - 14.0, 150, 28))
		_hud_text(d, level_name(), Vector2(EDGE + 2, y), 0.32, MenuDraw.WHITE2, 0, SIDE - EDGE - 10 if how == "side" else 300.0, "title")
	if compact: _compact_reserves(d, y + 24.0)
	var right := v.x - EDGE
	y = top_row
	if counters and st.battle.is_empty():
		var hurry := st.time < 100 and st.scene == "level" and st.knows("time")
		part(d, "time", Rect2(right - 106.0, y - 20.0, 106, 40))
		var tw := _hud_text(d, "%03d" % st.time, Vector2(right, y), 0.5, [Color8(255, 190, 170), Color8(255, 84, 60)] if hurry and fmod(now, 0.8) < 0.4 else MenuDraw.WHITE2, 2, 0.0, "number").x
		_counter_icon(d, "im_timer_00", "hud_clock", Vector2(right - tw - 24, y), 36)
		y += 44.0
	part(d, "score", Rect2(right - 160.0, y - 16.0, 160, 32))
	_hud_text(d, "%08d" % st.score, Vector2(right, y), 0.4, MenuDraw.WHITE2, 2, _room(d), "number")
	d.origin = area.position
	if st.has_course() and road():
		part(d, "road", Rect2(EDGE, v.y - EDGE - 44.0, 150 if how == "side" else 230, 44))
		_course(d, Rect2(EDGE, v.y - EDGE - 62, 150 if how == "side" else 230, 62))
	elif not st.battle.is_empty(): duel_course(d, v)
	elif not compact and st.battle.is_empty() and not st.has_course():
		d.text(level_name(), Vector2(EDGE, v.y - EDGE - 14), 0.36, MenuDraw.WHITE2, 0, 1, SIDE - EDGE - 10 if how == "side" else 300.0)
	d.origin = area.position
	if st.challenge:
		_hud_info(d, UiText.t("hud.challenge"), Rect2(EDGE, v.y - EDGE - 118, 150, 38), 0.3, MenuDraw.GOLD)
	if not compact: _items(d, Vector2(right, v.y - EDGE - 88.0))   # existing styles keep their boxes in the lower corner


## Hybrid only: reserve rings sit below the left-hand counters and course name.
## Each ring keeps its own binding and hit area; the side HUD wraps after two players.
func _compact_reserves(d: MenuDraw, top: float) -> void:
	if st.crew.is_empty() and not st.knows("reserve") and st.reserve == 0: return
	var n := maxi(1, st.crew.size())
	var cols := mini(n, 2 if how == "side" else 4)
	part(d, "item", Rect2(EDGE, top, HYBRID_RING + (cols - 1) * HYBRID_COLUMN, HYBRID_RING + (ceili(float(n) / cols) - 1) * HYBRID_ROW))
	for i in n:
		var m := Vector2(EDGE + HYBRID_RING / 2.0 + (i % cols) * HYBRID_COLUMN, top + HYBRID_RING / 2.0 + (i / cols) * HYBRID_ROW)
		var q: Dictionary = st.crew[i] if i < st.crew.size() else {}
		_compact_reserve(d, m, i, q)


func _compact_reserve(d: MenuDraw, m: Vector2, i: int, q: Dictionary) -> void:
	var radius := HYBRID_RING / 2.0
	var r := Rect2(m - Vector2.ONE * radius, Vector2.ONE * HYBRID_RING)
	var reserve: int = q.get("reserve", st.reserve)
	var kind: int = q.get("kind", st.reserve_kind)
	var ready: bool = q.get("ready", st.reserve_ready)
	var mine: int = q.get("mine", 0)
	var dim := _dim(i)
	# Keep the scenery visible through the ring, with a very small dark edge for contrast against the sky.
	d.line(r.grow(1.0), radius + 1.0, 3.6, Color(0, 0, 0, 0.35 * dim.a), Color(0, 0, 0, 0.35 * dim.a))
	d.line(r, radius, 2.2, Color(1, 1, 1, dim.a), Color(1, 1, 1, dim.a * 0.9))
	if reserve > 0:
		var h := HYBRID_RING * 0.67
		var own_panel: bool = not st.panel.is_empty() and (q.is_empty() or int(q.get("slot", 0)) == 0)
		if own_panel:
			_item_icon(d, reserve, kind, m, h * clampf(float(st.panel[3]) / 4096.0, 0.0, 1.08), dim, float(st.panel[4]) * TAU / 65536.0)
		else:
			var pulse := 1.0 + 0.06 * maxf(0.0, sin(now * 6.0)) if ready else 1.0
			_item_icon(d, reserve, kind, m, h * pulse, dim)
	if st.crew.size() > 1:
		_draw_face_of(d, i, m - Vector2(radius * 0.73, radius * 0.73), 18.0, dim)
	# A player without a binding, or on another PC, never gets a misleading button label.
	if reserve > 0 and ready and mine >= 0:
		var device := UiNav.picture_kind()
		var word: String = str(UiPads.words(device).get("touch", "")).replace("\u00a0", " ") if q.is_empty() else UiPads.item_word(mine)
		if word != "":
			var pad := device != "keys" if q.is_empty() else not UiPads.on_keys(mine)
			var at := m + Vector2(radius * 0.74, radius * 0.52)
			var k := minf(18.0 / 42.0, 32.0 / MenuDraw._key_w(word))
			_word_key(d, word, at, 18.0, pad, 32.0)
			r = r.merge(Rect2(at - Vector2(MenuDraw._key_w(word) * k / 2.0, 0.0), Vector2(MenuDraw._key_w(word) * k, 42.0 * k)))
	areas["item" if i == 0 else "item%d" % (i + 1)] = d.px(r)


## The stored items. at: right end of the row, height of the middle of the boxes. Several players: each has his own, with his face
## beside it. Beside a 4:3 picture they stand one above the other.
func _items(d: MenuDraw, at: Vector2) -> void:
	var n := st.crew.size()
	part(d, "item", Rect2(at - Vector2(92.0 if n < 2 else 204.0 if n == 2 else 92.0 * n, 46), Vector2(92.0 if n < 2 else 204.0 if n == 2 else 92.0 * n, 92)))
	if n < 3:
		_item(d, at - Vector2(46, 0))
		if n == 2:
			_box(d, at - (Vector2(158, 0) if how == "over" else Vector2(46, 136)), 1, 1.0)
			_draw_face_of(d, 0, at - Vector2(84, 40), 32)
		return
	# three and four: smaller and as low as the keys below them allow, so that they cover little of the level
	for i in n: _box(d, at - (Vector2(36.0 + (n - 1 - i) * 92.0, -30.0) if how == "over" else Vector2(46.0, (n - 1 - i) * 114.0)), i, 0.74 if how == "over" else 0.8)


## Mario vs. Luigi: where both of them and the Big Star are, as on the line of the lower screen (GitHub #56). The own player above it, the other one below.
func duel_course(d: MenuDraw, v: Vector2) -> void:
	if st.track.size() < 3 or not road(): return
	var long := 150.0 if how == "side" else 260.0
	var road_at := Rect2(EDGE + 4.0, v.y - EDGE - 38.0, long - 8.0, 10.0)
	d.soft(road_at.grow(3), 8, 8, Color(0, 0, 0, 0.45))
	d.rrect(road_at.grow(2.5), 7.5, MenuDraw.LINE)
	d.fill(road_at, 5, [[0.0, Color8(74, 88, 134)], [1.0, Color8(104, 120, 170)]])
	var place := func(part: float) -> float: return road_at.position.x + 5.0 + (road_at.size.x - 10.0) * part
	for i in range(st.track.size() - 1, 1, -1):
		if st.track[i] >= 0.0: d.icon("im_star_02", Vector2(place.call(st.track[i]), road_at.get_center().y - 1.0), 30 if i == 2 else 24)
	_draw_face(d, st.character ^ 1, 0, Vector2(place.call(st.track[1]), road_at.get_center().y + 20.0), 26)
	if st.alive or fmod(now, 8 * FRAME) >= 4 * FRAME: _draw_face(d, st.character, st.look, Vector2(place.call(st.track[0]), road_at.get_center().y - 21.0), 28)


## Mario vs. Luigi: who has how many Big Stars, a row of places for each, and how many tries.
func _battle(d: MenuDraw, y: float) -> float:
	var goal := clampi(int(st.battle[2]), 1, 10)
	var here := y
	for who in 2:
		here = y + who * 46.0
		_draw_face(d, st.character ^ who, 0, Vector2(EDGE + 22, here), 34)
		for i in goal:
			var got: bool = i < int(st.battle[who])
			d.icon("im_star_02", Vector2(EDGE + 64 + i * (38 if goal <= 5 else 28), here), 34 if goal <= 5 else 26, Color.WHITE if got else Color(0.1, 0.12, 0.25, 0.55))
		if not st.tries.is_empty(): _hud_text(d, "x%02d" % st.tries[who], Vector2(EDGE + 64 + goal * (38 if goal <= 5 else 28) - 6.0, here), 0.4, MenuDraw.WHITE2, 0, 0.0, "number")
	return here  # Last baseline: Hybrid places its reserves below both players.


## These are HUD lines only. Menus, pause prompts and control binding pictures
## continue using MenuDraw directly. Retain their old space and alignment:
## the imported letters keep their proportions and only shrink if necessary.
static func hybrid_font(s: String, preferred: String) -> String:
	if UiStyles.now() != UiStyles.HYBRID or not MenuSkinWiiu.usable(): return ""
	if HudWiiu.has_line(preferred, s): return preferred
	if preferred != "text" and HudWiiu.has_line("text", s): return "text"
	return ""


func _hud_text(d: MenuDraw, s: String, at: Vector2, scale: float, cols: Array, align := 0, max_w := 0.0, preferred := "text") -> Vector2:
	var line := MenuSkinWiiu.plain(s)
	if preferred == "number" and s.begins_with("x"): line = "\u00d7" + s.substr(1)
	var font := hybrid_font(line, preferred)
	if font == "": return d.text(s, at, scale, cols, align, 1, max_w)
	var w := MenuDraw.text_w(s, scale)
	var cap := MenuDraw.CAP * MenuDraw.EM * scale
	if max_w > 0.0 and w > max_w:
		cap *= max_w / w
		scale *= max_w / w
		w = max_w
	HudWiiu.say(d, font, line, at, HudWiiu.hybrid_size(font, scale), cols, align, 0.0, w)
	return Vector2(w, cap)


func _hud_info(d: MenuDraw, s: String, r: Rect2, scale: float, cols := MenuDraw.WHITE2) -> void:
	d.plate(r)
	_hud_text(d, s, r.get_center(), scale, cols, 1, r.size.x - 40.0)


## Hybrid uses the same imported coin and clock textures as Wii U mode, with the
## existing New UI positions and sizes. Each icon falls back independently.
func _counter_icon(d: MenuDraw, normal: String, imported: String, at: Vector2, h: float) -> void:
	if UiStyles.now() == UiStyles.HYBRID and MenuSkinWiiu.folder() != "":
		var t := MenuSkinWiiu.pic(imported)
		if t:
			d.image(t, Rect2(at - Vector2.ONE * h / 2.0, Vector2.ONE * h))
			return
	d.icon(normal, at, h)


## Hybrid uses imported Wii U life and player portraits where available.
## Menus, numbers and other icons still use the New UI drawing. An incomplete import is fine.
static func hybrid_face(character: int, look: int) -> Texture2D:
	if UiStyles.now() != UiStyles.HYBRID or MenuSkinWiiu.folder() == "": return null
	return MenuSkinWiiu.pic(PlayerLook.name_of("hud_face", character, look))


func _draw_face(d: MenuDraw, character: int, look: int, at: Vector2, h: float, mod := Color.WHITE) -> void:
	var t := hybrid_face(character, look)
	if t == null:
		d.icon(PlayerLook.icon(character, look), at, h, mod)
		return
	var face_size := Vector2(h * float(t.get_width()) / t.get_height(), h)
	d.image(t, Rect2(at - face_size / 2.0, face_size), mod)


## Of the players who are shown together, in their order. With one it is the own one.
func _draw_face_of(d: MenuDraw, i: int, at: Vector2, h: float, mod := Color.WHITE) -> void:
	if i < st.crew.size(): _draw_face(d, st.crew[i].character, st.crew[i].look, at, h, mod)
	else: _draw_face(d, st.character, st.look, at, h, mod)


## Of three and four: who has lost and floats back is pale.
func _dim(i: int) -> Color:
	return Color(1, 1, 1, 0.45) if st.crew.size() > 2 and i < st.crew.size() and not st.crew[i].plays else Color.WHITE


func level_name() -> String:
	var n := st.node
	var last: String = str(n) if n in range(1, 9) else {9: "A", 10: "B", 11: "C", 12: UiText.t("node.ghost"), 13: UiText.t("node.tower"), 14: UiText.t("node.castle"),
		21: UiText.t("node.tower") + " 2", 22: UiText.t("node.castle")}.get(n, "")
	return UiText.t("mode.world") % st.world + ("-" + last if last.length() == 1 else ("" if last == "" else " " + last))


## How far the player is: start, checkpoint flag, castle.
func _course(d: MenuDraw, r: Rect2) -> void:
	var y := r.end.y - 10.0
	var road := Rect2(r.position.x + 4, y - 5, r.size.x - 30, 10)
	d.soft(road.grow(3), 8, 8, Color(0, 0, 0, 0.45))
	d.rrect(road.grow(2.5), 7.5, MenuDraw.LINE)
	d.fill(road, 5, [[0.0, Color8(74, 88, 134)], [1.0, Color8(104, 120, 170)]])
	var span := road.size.x
	# Several in one picture take turns, ten seconds each: his face, and how far he is (wish of 31 Dec 2026)
	var here: Array = st.crew.filter(func(q: Dictionary) -> bool: return q.mine >= 0 and q.plays) if st.here > 1 else []
	var who: Dictionary = here[int(now / 10.0) % here.size()] if here.size() > 1 else {"way": st.progress, "character": st.character, "look": st.look}
	if who.way > 0.0:
		d.fill(Rect2(road.position, Vector2(maxf(10.0, span * who.way), 10)), 5, [[0.0, Color8(255, 248, 150)], [1.0, Color8(255, 178, 10)]])
	if st.checkpoint >= 0.0:
		d.icon("flag", Vector2(road.position.x + span * st.checkpoint + 6, y - 14), 28)
	d.icon("castle", Vector2(r.end.x - 12, y - 8), 32)
	if st.alive or fmod(now, 8 * FRAME) >= 4 * FRAME:
		_draw_face(d, who.character, who.look, Vector2(road.position.x + maxf(4.0, span * who.way), y - 5), 28)


static func item_pic(what: int, kind: int) -> String: return EXTRAS[kind] if what == 2 else ITEMS[what]


## Reserve item in a round frame. It grows in, wobbles now and then and flies up when used, as in the original.
func _frame(d: MenuDraw, m: Vector2, full: bool, s := 1.0) -> Rect2:
	var r := Rect2(m - Vector2(46, 46) * s, Vector2(92, 92) * s)
	if not full:                 # an empty place: only its ring, the level stays visible in it
		d.circle(m, 40 * s, Color(0.05, 0.12, 0.32, 0.26))
		d.line(r.grow(-2 * s), 44 * s, 5.5 * s, Color(1, 1, 1, 0.8), Color(0.86, 0.91, 1.0, 0.8))
		return r
	d.soft(Rect2(r.position + Vector2(0, 4), r.size), 46 * s, 14, Color(0, 0, 0, 0.45))
	d.fill(r, 46 * s, [[0.0, Color.WHITE], [1.0, Color8(196, 212, 238)]])
	d.line(r, 46 * s, 1.5, Color8(60, 74, 120), Color8(28, 36, 74))
	d.fill(r.grow(-6 * s), 40 * s, [[0.0, Color8(28, 52, 124)], [1.0, Color8(56, 108, 190)]])
	d.line(r.grow(-6 * s), 40 * s, 2, Color(0, 0.03, 0.15, 0.55), Color(1, 1, 1, 0.25))
	d.fill(Rect2(m.x - 28 * s, m.y - 37 * s, 56 * s, 26 * s), 13 * s, [[0.0, Color(1, 1, 1, 0.32)], [1.0, Color(1, 1, 1, 0.02)]])
	return r


## The item of one of several players. s: how large. The button is only named for those who sit here.
func _box(d: MenuDraw, m: Vector2, i: int, s: float) -> void:
	var q := st.crew[i]
	var r := _frame(d, m, q.reserve > 0, s)
	if q.reserve > 0:
		if q.slot == 0 and not st.panel.is_empty():      # the game tells how that of player 1 moves
			_item_icon(d, q.reserve, q.kind, m + Vector2(0, float(st.panel[5]) * MenuDraw.H / 192.0), 58.0 * s * float(st.panel[3]) / 4096.0, Color.WHITE, float(st.panel[4]) * TAU / 65536.0)
		else: _item_icon(d, q.reserve, q.kind, m, 58.0 * s * (1.0 + 0.09 * maxf(0.0, sin(now * 6.0)) if q.ready else 1.0))
	_draw_face_of(d, i, m + Vector2(-34, -37) * s, 32 if s == 1.0 else 29, _dim(i))
	areas["item" if i == 0 else "item%d" % (i + 1)] = d.px(r)
	if q.ready and q.mine >= 0:
		var word := UiPads.item_word(q.mine)
		if word != "":
			_word_key(d, word, m + Vector2(0, 46.0 * s + 3.0), 32.0 if s == 1.0 else 27.0, not UiPads.on_keys(q.mine), 120.0 if s == 1.0 else 86.0)


func _item(d: MenuDraw, m: Vector2) -> void:
	if not st.knows("reserve") and st.reserve == 0:
		return
	var f := (now - item_at) / FRAME
	var full := st.reserve > 0 or f < 40.0
	var r := _frame(d, m, full)
	var h := 58.0
	if not st.panel.is_empty():                # exactly as the game moves it: it grows in, wobbles, and turns while it flies up
		if st.reserve > 0:
			_item_icon(d, st.reserve, st.reserve_kind, m + Vector2(0, float(st.panel[5]) * MenuDraw.H / 192.0), h * float(st.panel[3]) / 4096.0, Color.WHITE, float(st.panel[4]) * TAU / 65536.0)
	elif item_gone > 0 and f < 31.0:
		var up := maxf(0.0, f - 10.0)
		_item_icon(d, item_gone, _kinds[0], m - Vector2(0, up * 13.0), h * (0.8 + 0.2 * absf(f - 5.0) / 5.0 if f < 10.0 else 1.0), Color(1, 1, 1, clampf((31.0 - f) / 6.0, 0.0, 1.0)))
	elif st.reserve > 0:
		var g := 1.2 * f / 15.0 if f < 15.0 else (1.2 - 0.04 * (f - 15.0) if f < 20.0 else 1.0)
		if st.reserve_ready and f > 20.0:
			g *= 1.0 + 0.09 * maxf(0.0, sin(fmod(now, 1.9) * 9.0)) * (1.0 if fmod(now, 1.9) < 0.7 else 0.0)
		if g > 0.05:
			_item_icon(d, st.reserve, st.reserve_kind, m, h * g)
	areas["item"] = d.px(r)
	if st.reserve_ready:
		_key(d, "touch", Vector2(m.x, m.y + 50), 34.0, 1)


static func hammer_for(item: int, newer: bool, style: int) -> Texture2D:
	if item != 3 or not newer or style != UiStyles.DELUXE: return null
	return LocalItems.hammer_icon()


func reserve_texture(item: int, style: int) -> Texture2D:
	if item != 3 or not st.keys.get("newer", false): return null
	var optional := hammer_for(item, true, style)
	return optional if optional else hammer_reserve


func _item_icon(d: MenuDraw, item: int, kind: int, at: Vector2, h: float, mod := Color.WHITE, angle := 0.0) -> void:
	var what: String = item_pic(item, kind)
	var t := reserve_texture(item, UiStyles.now())
	if not t and (d.ci == null or is_zero_approx(angle)):
		d.icon(what, at, h, mod)
		return
	if h < 2.0 or d.ci == null: return
	var w := h * t.get_width() / t.get_height() if t else MenuDraw.icon_w(what, h)
	if not t: t = MenuDraw.pic(what, maxi(4, roundi(h * d.k)))
	if t:
		var s := Vector2(w, h) * d.k
		draw_set_transform(d.at_px(at), angle)
		draw_texture_rect(t, Rect2(-s / 2.0, s), false, d.c(mod))
		draw_set_transform_matrix(Transform2D.IDENTITY)


## Button picture `h` units high. align: 0 left, 1 centre.
func _key(d: MenuDraw, what: String, at: Vector2, h: float, align := 0) -> void:
	var keep := d.origin
	var kk := d.k
	d.origin += at * kk
	d.k = kk * h / 42.0
	d.key(what, Vector2(-d.key_width(what) * align / 2.0, 0))
	d.k = kk
	d.origin = keep


## The button of one of several players, on a key as in the help bar. at: middle of its upper edge, h: height, most: how wide it may get.
func _word_key(d: MenuDraw, word: String, at: Vector2, h: float, pad: bool, most: float) -> void:
	var wide := MenuDraw._key_w(word)
	var q := minf(h / 42.0, most / wide)
	var keep := d.origin
	var kk := d.k
	d.origin += at * kk
	d.k = kk * q
	d.one_key(word, Vector2(-wide / 2.0, 0), pad)
	d.k = kk
	d.origin = keep


## 0..1..0 in a quarter second.
func _pop(since: float) -> float:
	var x := (now - since) / 0.25
	return sin(PI * x) if x > 0.0 and x < 1.0 else 0.0


## Growth of a Star Coin that was just taken: four pulses of 20 frames, up to 1.5 times, as in the original
## (gCollectiblePulseScales in sub_screen_panel.cpp).
func _star_scale(i: int) -> float:
	var f: float = (now - star_at[i]) / FRAME
	if f < 0.0 or f >= 80.0:
		return 1.0
	var g := fmod(f, 20.0)
	return 1.0 + 0.05 * (g + 1.0 if g < 10.0 else 20.0 - g)


func _stars() -> int:
	return 3 if st.knows("star_coins") and not st.bonus else 0


## On the map: the Star Coins of the level he stands on, as the lower screen of the DS shows them. Not on signs, houses and the start.
func stars_on_map() -> bool:
	return _stars() > 0 and counters and picking < 0 and (st.node in range(1, 15) or st.node in [21, 22]) and not gone("stars")


# --- World map ----------------------------------------------------------------------------------

const DS_NAME := 24.0        # rows of the DS picture: the name of the world ends there

func _map(d: MenuDraw, v: Vector2) -> void:
	var y := EDGE + 16.0
	# With the level he stands on, as the DS writes it at the top. Where its picture is shown it does so itself
	# In a tall window ours lies on that picture, and the two names lay on each other (30 Dec): then there is only the one of the DS, and the rest begins below it
	var below := not counters and how != "side" and picking < 0 and not measure
	if below: y = area.size.y * DS_NAME / 192.0 / d.k - 48.0 + 20.0
	else: _hud_text(d, level_name() if counters and picking < 0 else UiText.t("mode.world") % st.world, Vector2(EDGE, y), 0.5, MenuDraw.ORANGE, 0, _room(d), "title")
	if stars_on_map():
		y += 44.0
		for i in 3: d.icon("im_collectionCoin_01" if st.star_coins[i] else "im_collectionOff_00", Vector2(EDGE + 20 + i * 38, y), 33, Color.WHITE)
	y += 48.0
	_draw_face(d, st.character, st.look, Vector2(EDGE + 22, y), 38)
	_hud_text(d, "x%02d" % st.lives, Vector2(EDGE + 52, y), 0.5, MenuDraw.WHITE2, 0, 0.0, "number")
	if st.star_total >= 0 and counters:        # the DS picture shows them itself
		y += 46.0
		d.icon("im_collectionCoin_01", Vector2(EDGE + 22, y), 38)
		_hud_text(d, "x%d" % st.star_total, Vector2(EDGE + 52, y), 0.5, MenuDraw.WHITE2, 0, 0.0, "number")
	_hud_text(d, "%08d" % st.score, Vector2(v.x - EDGE, EDGE + 16.0), 0.4, MenuDraw.WHITE2, 2, _room(d), "number")
	if picking >= 0:
		_worlds(d, v)
		return
	var word := UiText.t("hud.worlds")
	var w := MenuDraw.text_w(word, 0.36)
	var x := v.x - EDGE - w
	var at := Vector2(x, v.y - EDGE - 17)
	_hud_text(d, word, at, 0.36, MenuDraw.WHITE2)
	var kw := d.key_width("touch") * 34.0 / 42.0
	_key(d, "touch", Vector2(x - kw - 10, at.y - 17), 34.0)
	areas["worlds"] = d.px(Rect2(x - kw - 14, at.y - 22, w + kw + 18, 44))


## The world list: eight small views at the bottom of the screen.
func _worlds(d: MenuDraw, v: Vector2) -> void:
	var step := minf(122.0, (v.x - 2.0 * EDGE - 40.0) / 8.0)
	var size := Vector2(step - 16.0, (step - 16.0) * 0.82)
	var box := Rect2(0, 0, step * 8.0 + 28.0, size.y + 98.0)
	var e := UiScreen.ease_out((now - pick_at) / 0.18)
	box.position = Vector2((v.x - box.size.x) / 2.0, v.y - EDGE - box.size.y + (1.0 - e) * 40.0)
	d.alpha = e
	d.card(box, 28)
	d.fill(box.grow(-7), 22, [[0.0, Color8(40, 66, 138)], [1.0, Color8(22, 34, 82)]])
	if st.wallpaper > 0:                       # the wallpaper of the lower screen, as behind the buttons on the DS
		var inner := box.grow(-7)
		var dot := inner.size.y / 112.0        # units per dot, the lower 112 lines
		d.photo(MenuWall.strip(st.wallpaper), inner, 22, Rect2(0, 80.0 / 192.0, inner.size.x / dot / 1024.0, 112.0 / 192.0), MenuWall.SHADE)
	d.text(UiText.t("hud.map"), Vector2(box.get_center().x, box.position.y + 32), 0.4, MenuDraw.ORANGE, 1, 1)
	for i in 8:
		var r := Rect2(box.position.x + 22 + i * step, box.position.y + 62, size.x, size.y)
		var on := i == picking
		if on:
			d.chosen(r.grow(8), 18)
		d.rrect(r.grow(4), 14, Color.WHITE if st.worlds[i] else Color8(120, 130, 164))
		if st.worlds[i]:
			MenuBack.view(d, r, i, now)
			d.line(r.grow(4), 14, 4.5, Color.WHITE, Color8(222, 234, 248))
			for q in 3:                    # every course, every Star Coin, every path
				var there: bool = st.done[i] >> q & 1
				d.star(Vector2(r.get_center().x + (q - 1) * size.x * 0.27, r.end.y - size.y * 0.13), size.x * 0.115, MenuDraw.YELLOW if there else Color(0.1, 0.13, 0.26, 0.75), MenuDraw.LINE if there else Color(0, 0, 0, 0))
			d.text(str(i + 1), r.get_center() - Vector2(0, size.y * 0.1), 0.62, MenuDraw.GOLD if on else MenuDraw.WHITE2, 1, 1)
			if i == st.world - 1:
				d.triangle(Vector2(r.get_center().x, r.position.y - 12 - 3.0 * absf(sin(now * 4.0))), 9, Vector2.DOWN, MenuDraw.YELLOW, MenuDraw.LINE)
		else:
			d.fill(r, 10, [[0.0, Color8(62, 72, 108)], [1.0, Color8(44, 52, 84)]])
			d.icon("lock", r.get_center(), 34, Color(1, 1, 1, 0.75))
		areas["world%d" % i] = d.px(r.grow(6))
	d.alpha = 1.0


## Room for a line between the edge of the window and the picture beside the HUD. 0: no limit.
func _room(d: MenuDraw) -> float:
	return gap / d.k - EDGE - AIR if how == "side" else 0.0


## Name of the clickable place at a screen position.
func area_at(at: Vector2) -> String:
	for name in areas:
		if (areas[name] as Rect2).has_point(at):
			return name
	return ""
