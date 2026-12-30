class_name AskScreen
extends UiScreen
## A question with Yes and No, a message with OK, or a message with buttons of its own. The screen below stays visible.

const SC := 0.42
const ROW := 42.0
const W := 760.0
const W_LONG := 1080.0          # for a text that explains something
const APP_CONTROL := "windowsdefender://appbrowser"   # App & browser control in Windows Security

var text := ""
var head := ""
var choices: Array = []        # [[label, colour, what it does], ...]
var safe := 0                  # the choice that has the focus first, and that Back uses
var first := -1                # another one has the focus first


static func ask(question: String, on_yes: Callable) -> AskScreen:
	return choose(question, [[UiText.t("yes"), Color8(70, 180, 40), on_yes], [UiText.t("no"), Color8(210, 50, 45), Callable()]], 1)


static func tell(message: String) -> AskScreen:
	return choose(message, [[UiText.t("ok"), Color8(70, 180, 40), Callable()]])


## True when Windows or a virus scanner kept the game program from starting.
static func is_blocked(problem: String) -> bool:
	return problem.contains("Windows error ") or problem.contains(".exe is missing") or problem.contains(".dll is missing")


const FILE := "nsmb_core.exe"              # in the texts, or the other file it is about
static var test_alone := false              # tests


## Nothing of what belongs to the program is beside it. A virus scanner takes one file: here somebody has taken only the program out of the folder or the zip.
static func is_alone(problem: String) -> bool:
	if not problem.contains(" is missing"): return false
	return test_alone or not (FileAccess.file_exists(CoreNative.file_path(CoreNative.LIBRARY)) or FileAccess.file_exists(CoreNative.file_path(CoreNative.GAME)))


## The game did not start. When Windows or a virus scanner is the reason, this says so and what to do about it.
static func nostart(problem := "") -> AskScreen:
	var found := RegEx.create_from_string("Windows error (\\d+)").search(problem)
	var code := found.get_string(1).to_int() if found else 0
	var file := CoreNative.LIBRARY if problem.begins_with(CoreNative.LIBRARY) else FILE
	var fine := [UiText.t("ok"), Color8(70, 180, 40), Callable()]
	if code == 0 and is_alone(problem): return choose(UiText.t("start.alone"), [fine], 0, UiText.t("start.alone.head"))
	if code == 4551:                                       # Smart App Control of Windows 11
		return choose(UiText.t("start.control").replace(FILE, file), [[UiText.t("start.control.open"), Color8(40, 120, 220), func(): OS.shell_open(APP_CONTROL)], fine], 1, UiText.t("start.blocked"))
	if code in [2, 3, 5, 225, 226, 1260] or problem.contains(".exe is missing") or problem.contains(".dll is missing"):
		return choose(UiText.t("start.scanner").replace(FILE, file) + ("\n(Windows error %d)" % code if code else ""), [fine], 0, UiText.t("start.blocked"))
	if code in [193, 87, 1392]:                            # not a whole file any more
		return choose(UiText.t("start.broken") % file + "\n(Windows error %d)" % code, [fine])
	var needs := RegEx.create_from_string("it needs (.+) \\(Windows").search(problem)
	if code in [126, 127] and needs:
		return choose(UiText.t("start.needs") % needs.get_string(1) + "\n(Windows error %d)" % code, [fine])
	return tell(UiText.t("hud.nostart") + ("\n" + problem if problem != "" else ""))


static func choose(message: String, list: Array, safe_choice := 0, heading := "") -> AskScreen:
	var s := AskScreen.new()
	s.text = message
	s.choices = list
	s.safe = safe_choice
	s.head = heading
	return s


func build() -> void:
	wall = false
	for n in choices.size():
		var c: Array = choices[n]
		add(UiItem.make("choice%d" % n, c[0], c[1], func():
			app.pop()
			if c[2].is_valid():
				c[2].call()))


func first_focus() -> int:
	return first if first >= 0 else safe


func _wide() -> float: return W if text.length() < 220 else minf(W_LONG, V.x - 60.0)


func _box() -> Rect2:
	var wide := _wide()
	var h := MenuDraw.lines_of(text, SC, wide - 100.0).size() * ROW + 168.0 + (62.0 if head != "" else 0.0)
	return Rect2((V.x - wide) / 2.0, (V.y - h) / 2.0, wide, h)


func place() -> void:
	var wide := _wide()
	var b := _box()
	var w := 0.0
	for i in items:
		w = maxf(w, MenuDraw.text_w(i.label, i.scale) + 70.0)
	w = clampf(w, 190.0, (wide - 80.0) / items.size() - 30.0)
	for n in items.size():
		items[n].rect = Rect2(V.x / 2.0 + (n - (items.size() - 1) / 2.0) * (w + 36.0) - w / 2.0, b.end.y - 92.0, w, 58)


func paint(d: MenuDraw) -> void:
	var wide := _wide()
	var e := ease_out(now / 0.16)
	d.rect(Rect2(Vector2.ZERO, V), Color(0, 0.02, 0.08, 0.55 * e))
	var b := _box()
	d.window(b)
	var y := b.position.y + 34.0
	if head != "":
		d.text(head, Vector2(V.x / 2.0, y + 22.0), 0.62, MenuDraw.ORANGE, 1, 1, wide - 80.0)
		y += 62.0
	d.text_box(text, Vector2(V.x / 2.0, y), SC, wide - 100.0, ROW, MenuDraw.WHITE2, 1)


func back() -> void:
	UiSound.play("back")
	var c: Array = choices[safe]
	app.pop()
	if c[2].is_valid():
		c[2].call()
