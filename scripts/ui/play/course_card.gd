class_name CourseCard
extends Control
## "World 2-5" between the map and a level, in the 3D styles: in the letters of the style, with the head of whoever plays. The DS writes it
## in its own letters and always with one of the brothers, also for a Toad, so in the middle of everything one was back on the DS.
## It lies over the picture of the game for as long as the game shows its own one.

const IN := 0.18          # seconds until it is all there

var hud: HudView
var _since := -1.0
var _sig := []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func show_now(on: bool) -> void:
	if on and not visible: _since = Time.get_ticks_msec() / 1000.0
	visible = on
	if on: queue_redraw()


func _process(_d: float) -> void:
	if not visible: return
	var sig := [size, hud.level_name(), hud.st.lives, hud.st.character, hud.st.look, faces(hud.st), _light() < 1.0]
	if sig != _sig or _light() < 1.0: queue_redraw()
	_sig = sig


func _light() -> float: return clampf((Time.get_ticks_msec() / 1000.0 - _since) / IN, 0.0, 1.0)


func _draw() -> void:
	var d := MenuDraw.on(self, UiScreen.scale_for(size))
	paint(d, size / d.k)


## Everybody who plays together. Nobody stands in the level yet, so up to 1.0.991 it was always one head (wish of 1 Jan 2027)
static func faces(st: GameState) -> Array:
	if st.crew.size() > 1: return st.crew.map(func(q: Dictionary) -> Array: return [q.character, q.look])
	return st.heads if st.heads.size() > 1 else [[st.character, st.look]]


func paint(d: MenuDraw, v: Vector2) -> void:
	d.rect(Rect2(Vector2.ZERO, v), Color.BLACK)
	d.alpha = _light() if _since >= 0.0 else 1.0
	var st := hud.st
	var mid := v / 2.0
	var row := mid.y + 62.0
	var who := faces(st)
	var left := mid.x - 62.0 - (who.size() - 1) * 30.0
	if HudWiiu.usable():
		HudWiiu.say(d, "title", hud.level_name(), Vector2(mid.x, mid.y - 44.0), Vector2(62, 74), HudWiiu.PLAIN, 1, 2.0, v.x - 120.0)
		for i in who.size(): HudWiiu._face(d, who[i][0], Vector2(left + i * 60.0, row), who[i][1], 1.3)
		HudWiiu.say(d, "title", "\u00d7", Vector2(mid.x + 4.0 + (who.size() - 1) * 30.0, row + 6.0), HudWiiu.NUMBER * 1.2, HudWiiu.PLAIN, 1)
		HudWiiu.say(d, "number", "%d" % st.lives, Vector2(mid.x + 40.0 + (who.size() - 1) * 30.0, row + 6.0), HudWiiu.NUMBER * 1.2)
	else:
		d.text(hud.level_name(), Vector2(mid.x, mid.y - 44.0), 1.15, MenuDraw.ORANGE, 1, 1, v.x - 120.0)
		for i in who.size(): d.icon(PlayerLook.icon(who[i][0], who[i][1]), Vector2(left + i * 60.0, row), 66.0)
		d.text("\u00d7 %d" % st.lives, Vector2(mid.x - 14.0 + (who.size() - 1) * 30.0, row), 0.86, MenuDraw.WHITE2, 0, 1)
	d.alpha = 1.0
