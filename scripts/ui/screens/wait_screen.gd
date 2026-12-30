class_name WaitScreen
extends UiScreen
## On the way into a running game, and while a lost connection is made again: what happens now, and a way out. OpenPlay opens and closes it.

const FACES := ["im_marioIcon_01", "im_luijiIcon_01", "im_toadIcon_01", "im_toadIcon_02"]

var open: OpenPlay
var again := false               # he was in the game already
var words := ""
var more := ""
var part := -1.0
var _most := 1.0


static func for_game(of: OpenPlay) -> WaitScreen:
	var s := WaitScreen.new()
	s.open = of
	s.again = of.seen.get("was_in", false)
	return s


func build() -> void:
	wall = not again
	if wall: title = UiText.t("menu.quick" if app.online_with is NetProviderVisit else "online.title")
	if again: add(UiItem.make("alone", UiText.t("wait.alone"), Color8(40, 120, 220), func() -> void: open.link.command("visit alone")))
	add(UiItem.make("leave", UiText.t("wait.leave" if again else "cancel"), Color8(210, 50, 45), leave))
	prompts = [["accept", "ok"], ["back", "wait.leave" if again else "cancel"]]
	_tell()


func first_focus() -> int: return items.size() - 1 if not again else 0
func lively() -> bool: return true
func place() -> void: buttons(items, V, y0())


func paint(d: MenuDraw) -> void:
	if again: d.rect(Rect2(Vector2.ZERO, V), Color(0, 0.02, 0.08, 0.5 * ease_out(now / 0.16)))
	var here := 0
	for n: Variant in open.seen.get("names", []): here += int(str(n) != "")
	board(d, V, y0(), now, words, more, clampi(here, 1, 3), part)


func _process(delta: float) -> void:
	super(delta)
	_tell()


func _tell() -> void:
	var s := open.seen
	var names: Array = s.get("names", [])
	var name := open.name_of(names[0], 0) if names.size() > 0 and str(names[0]) != "" else ""
	part = -1.0
	more = ""
	match str(s.get("state", "")):
		"again":
			words = UiText.t("wait.again")
			more = UiText.t("wait.again.more")
		"too_long":
			words = UiText.t("wait.long")
			more = UiText.t("wait.long.more")
		"waiting":
			words = UiText.t("wait.menu") % name if s.get("stands", false) and name != "" else UiText.t("wait.in")
			more = UiText.t("wait.menu.more") if s.get("stands", false) else ""
		_:
			words = UiText.t("wait.join") % name if name != "" else UiText.t("wait.in")
			var behind := float(s.get("behind", 0))
			_most = maxf(_most, behind)
			if _most > 60.0 and behind > 0.0:
				more = UiText.t("wait.join.more")
				part = 1.0 - behind / _most


func leave() -> void:
	app.leave_game()


func back() -> void:
	if again: app.push(AskScreen.ask(UiText.t("wait.leave.sure"), leave))
	else:
		UiSound.play("back")
		leave()


# ---------------------------------------------------------------- the same look for searching, joining and connecting again
const W := 880.0

static func buttons(items: Array[UiItem], v: Vector2, top: float) -> void:
	var gap := 14.0 if items.size() > 3 else 28.0
	var edge := 40.0 if items.size() > 3 else 84.0               # between a word and the ends of its button, both together
	var scale := 0.48
	var room := W - 50.0 - gap * (items.size() - 1) - edge * items.size()
	var words_long := 0.0
	for i in items: words_long += MenuDraw.text_w(i.label, scale)
	if words_long > room: scale *= room / words_long              # long words: smaller letters in all of them, never up to the edge
	var wide := PackedFloat32Array()
	var x := v.x + gap
	for i in items:
		wide.append(maxf(MenuDraw.text_w(i.label, scale) + edge, 128.0 if items.size() > 3 else 200.0))
		x -= wide[-1] + gap
	x /= 2.0
	for n in items.size():
		items[n].scale = scale
		items[n].rect = Rect2(x, top + 490.0, wide[n], 60)
		x += wide[n] + gap


## A window with the four faces, who is there in colour, and one or two sentences. part: how much is done, below 0 = nothing to show.
static func board(d: MenuDraw, v: Vector2, top: float, t: float, words_: String, more_: String, there: int, part_: float) -> void:
	var b := Rect2((v.x - W) / 2.0, top + 190.0, W, 384.0)
	d.window(b)
	for n in 4:
		var on := n <= there
		var up := 12.0 * maxf(0.0, sin(t * 3.4 - n * 0.7))
		var at := Vector2(v.x / 2.0 + (n - 1.5) * 128.0, b.position.y + 82.0)
		d.circle(at, 50.0, Color(1, 1, 1, 0.10 if not on else 0.2))
		d.icon(FACES[n], at - Vector2(0, up), 76, Color.WHITE if on else Color(0.05, 0.08, 0.2, 0.55))
	d.text(words_, Vector2(v.x / 2.0, b.position.y + 176.0), 0.56, MenuDraw.ORANGE, 1, 1, W - 80.0)
	if part_ >= 0.0:
		var r := Rect2(v.x / 2.0 - 220.0, b.position.y + 262.0, 440.0, 16.0)
		d.rrect(r, 8.0, Color(0, 0, 0, 0.45))
		d.rrect(Rect2(r.position, Vector2(maxf(16.0, r.size.x * clampf(part_, 0.0, 1.0)), r.size.y)), 8.0, Color8(96, 220, 70))
	if more_ != "":
		var lines := MenuDraw.lines_of(more_, MenuDraw.whole(0.38), W - 100.0).size()
		d.text_box(more_, Vector2(v.x / 2.0, b.position.y + 208.0 - (4.0 if part_ >= 0.0 else 0.0) + (10.0 if lines == 1 else 0.0)), MenuDraw.whole(0.38), W - 100.0, 36.0, MenuDraw.WHITE2, 1)
