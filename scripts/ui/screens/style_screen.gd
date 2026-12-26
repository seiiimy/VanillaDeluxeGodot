class_name StyleScreen
extends UiScreen
## The four styles side by side, each with a small picture of its own menu. Shown once at the first start, later from the options
## and from the menu over the game.

const WORDS := 0.34
const CARD_H := 372.0

var first := false          # the player was never asked: there is no way back, only a choice


static func make(at_first := false) -> StyleScreen:
	var s := StyleScreen.new()
	s.first = at_first
	return s


func build() -> void:
	title = UiText.t("style.title")
	for i in UiStyles.IDS.size():
		var n := i
		var c := StyleCard.new()
		c.id = UiStyles.IDS[i]
		c.which = i
		c.label = UiStyles.title(i)
		c.color = UiStyles.COLOURS[i]
		c.press = func(): take(n)
		add(c)
	prompts = [["sides", "select"], ["accept", "ok"]]
	if not first: prompts.append(["back", "back"])


func first_focus() -> int:
	return UiStyles.now()


func opened() -> void:
	face_part.queue_redraw()


func take(i: int) -> void:
	if UiStyles.why_not(i) != "":
		app.push(AskScreen.choose(UiText.t("style.wiiu.ask"), [
			[UiText.t("start.folder"), Color8(70, 180, 40), func(): app.pick_file("wii", _read)],
			[UiText.t("start.zip"), Color8(40, 120, 220), func(): app.pick_file("zip", _read)],
			[UiText.t("back"), Color8(90, 90, 100), Callable()]], 2, UiStyles.title(i)))
		return
	if not first: app.pop()
	app.choose_style(i)
	if first: app.front(true)


func _read(path: String) -> void:
	WiiUFiles.start(path)
	app.push(WiiUImport.new(func(r: Dictionary) -> void:
		if UiStyles.why_not(UiStyles.WIIU) == "": take(UiStyles.WIIU)
		else: app.push(AskScreen.tell(r.get("text", "")))))


func place() -> void:
	var gap := 22.0
	var w := (V.x - MenuDraw.M * 2.0 - gap * 3.0) / 4.0
	for i in items.size():
		items[i].rect = Rect2(MenuDraw.M + i * (w + gap), y0() + 196.0, w, CARD_H)


func paint(d: MenuDraw) -> void:
	d.text(UiText.t("style.hint"), Vector2(V.x / 2.0, y0() + 603), 0.38, MenuDraw.WHITE2, 1, 1, V.x - 200.0)


func back() -> void:
	if first: return
	UiSound.play("back")
	app.pop()


## A card draws its picture in the skin of its own style.
class StyleCard extends UiItem:
	var which := 0

	func draw(d: MenuDraw, focused: bool) -> void:
		var r := Rect2(Vector2.ZERO, rect.size)
		d.card(r, 22, focused)
		var pic := Rect2(12, 12, r.size.x - 24, 190)
		var there := UiStyles.why_not(which) == ""
		var worn := MenuDraw.skin
		MenuDraw.wear(UiStyles.SKINS[which] if which != UiStyles.WIIU or there else "")
		d.sample(pic, which)
		MenuDraw.wear(worn)
		if MenuDraw.skin == "wiiu": d.plate(Rect2(14, 208, r.size.x - 28, r.size.y - 222), MenuDraw.DARK, 0.9)
		d.text(label, Vector2(r.size.x / 2.0, 232), 0.46, MenuDraw.GOLD if focused else MenuDraw.WHITE2, 1, 1, r.size.x - 24)
		d.text_box(UiText.t("style." + id + ".info"), Vector2(r.size.x / 2.0, 256), 0.31, r.size.x - 44, 28, MenuDraw.WHITE2 if there else MenuDraw.GREY, 1)
