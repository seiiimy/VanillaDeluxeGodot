class_name StyleScreen
extends UiScreen
## The styles one below the other, and beside them a large picture of the chosen one: the beginning of World 1-1 as it looks there,
## with its own buttons or symbols on it (StylePreview). Shown once at the first start, later from the options and from the menu
## over the game.

const ROW := 63.0                # six of them stand between the two golden lines, with as much room above as below
const WORDS := 0.34

var first := false          # the player was never asked: there is no way back, only a choice


static func make(at_first := false) -> StyleScreen:
	var s := StyleScreen.new()
	s.first = at_first
	return s


func build() -> void:
	title = UiText.t("style.title")
	for i: int in UiStyles.ORDER:
		var b := UiItem.make(UiStyles.IDS[i], UiStyles.title(i), UiStyles.COLOURS[i], take.bind(i))
		b.scale = 0.52
		add(b)
	prompts = [["updown", "select"], ["accept", "ok"]]
	if not first: prompts.append(["back", "back"])


func first_focus() -> int:
	return UiStyles.ORDER.find(UiStyles.now())


func opened() -> void:
	face_part.queue_redraw()


func take(i: int) -> void:
	if UiStyles.why_not(i) != "":
		ask_files(app, "style.wiiu.ask", "back", func() -> void: take(i), i)
		return
	if not first: app.pop()
	app.choose_style(i)
	if first: app.front(true)
	if i == UiStyles.WIIU: ask_again(app)


## Asks for the files of the Wii U style. done is called when they could be read.
static func ask_files(app: UiApp, words: String, no: String, done: Callable, style := UiStyles.WIIU, same := "") -> void:
	var read := func(path: String) -> void:
		WiiUFiles.start(path)
		app.push(WiiUImport.new(func(r: Dictionary) -> void:
			if UiStyles.why_not(style) == "": done.call()
			else: app.push(AskScreen.tell(r.get("text", "")))))
	if same != "":                    # they are still where they were
		app.push(AskScreen.choose(UiText.t(words), [
			[UiText.t("start.same"), Color8(70, 180, 40), read.bind(same)],
			[UiText.t("start.again"), Color8(40, 120, 220), func(): ask_files(app, words, no, done, style)],
			[UiText.t(no), Color8(90, 90, 100), Callable()]], 2, UiStyles.title(style)))
		return
	app.push(AskScreen.choose(UiText.t(words), [
		[UiText.t("start.folder"), Color8(70, 180, 40), func(): app.pick_file("wii", read)],
		[UiText.t("start.zip"), Color8(40, 120, 220), func(): app.pick_file("zip", read)],
		[UiText.t(no), Color8(90, 90, 100), Callable()]], 2, UiStyles.title(style)))


## The files were chosen in an older version: what is new in the style needs them once more. Asked once, not in a game.
static func ask_again(app: UiApp) -> void:
	if app.game_running() or UiSettings.num("wiiu_asked") >= WiiUFiles.MADE_NOW or not WiiUFiles.is_older(): return
	UiSettings.put("wiiu_asked", WiiUFiles.MADE_NOW)
	UiSettings.save_file()
	ask_files(app, "style.wiiu.again", "style.wiiu.later", func() -> void: app.push(AskScreen.tell(UiText.t("style.wiiu.done"))), UiStyles.WIIU, WiiUFiles.source())


func _list_width() -> float: return clampf(V.x * 0.34, 320.0, 440.0)


## The picture is 16 : 9, as wide as there is room and never higher than the list.
func _picture() -> Rect2:
	var x := MenuDraw.M + _list_width() + 40.0
	var w := minf(V.x - MenuDraw.M - x, 258.0 * 16.0 / 9.0)
	return Rect2(x + (V.x - MenuDraw.M - x - w) / 2.0, y0() + MenuDraw.BAND_T, w, w * 9.0 / 16.0)


func place() -> void:
	for i in items.size(): items[i].rect = Rect2(MenuDraw.M, y0() + MenuDraw.BAND_T - 21.5 + i * ROW, _list_width(), 53.0)


func chosen() -> int: return UiStyles.ORDER[clampi(focus, 0, UiStyles.ORDER.size() - 1)]


## The picture changes with the choice, and appears as soon as it is there when it is still being made.
func animate() -> void:
	super()
	var beat := int(now * 4.0)
	if focus != _shown or _waits and beat != _beat: face_part.queue_redraw()
	_beat = beat

var _shown := -1
var _waits := false
var _beat := 0


func paint(d: MenuDraw) -> void:
	var r := _picture()
	d.card(r.grow(9.0), 22)
	_shown = focus
	_waits = StylePreview.draw(d, r, chosen())
	var box := Rect2(r.position.x - 9.0, r.end.y + 16.0, r.size.x + 18.0, 52.0)
	d.plate(box)
	var words := UiText.t("style." + UiStyles.IDS[chosen()] + ".info")
	var n := MenuDraw.lines_of(words, WORDS, box.size.x - 30.0).size()
	d.text_box(words, Vector2(box.get_center().x, box.get_center().y - n * 11.0), WORDS, box.size.x - 30.0, 22.0, MenuDraw.WHITE2, 1)
	d.text(UiText.t("style.hint"), Vector2(V.x / 2.0, y0() + 625), 0.38, MenuDraw.WHITE2, 1, 1, V.x - 200.0)


func back() -> void:
	if first: return
	UiSound.play("back")
	app.pop()
