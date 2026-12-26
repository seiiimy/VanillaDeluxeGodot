class_name PauseScreen
extends UiScreen
## The menu of this port, over the running game. The original pause menu (Start) is not touched: this one only stops the
## core from stepping while it is open.


const ROW := 62.0


func build() -> void:
	wall = false
	var ds := UiStyles.now() == UiStyles.ORIGINAL
	var leave := UiText.t("pause.leave.online" if app.online_with else "pause.leave")
	var list := [["resume", Color8(70, 180, 40), func(): app.resume()], ["look", Color8(220, 120, 40), func(): app.push(StyleScreen.make())],
			["options", Color8(110, 90, 210), func(): app.push(MainMenu.options())], ["controls", Color8(40, 160, 90), func(): app.push(MainMenu.controls())],
			["bug", Color8(210, 60, 60), func(): app.report_bug()],
			["menu", Color8(40, 150, 160), func(): _sure(leave, app.leave_game)],
			["quit", Color8(90, 90, 100), func(): _sure(leave, app.quit)]]
	if ds:              # its title has no way to what the DS game did not have: Deluxe mode, co-op, online
		list[5][0] = "title.ds"
		if app.online_with == null: list.insert(2, ["modes", Color8(40, 120, 220), func(): app.push(MainMenu.modes())])
	for e in list:
		add(UiItem.make(e[0], UiText.t("pause." + e[0]), e[1], e[2]))
	prompts = [["updown", "select"], ["accept", "ok"], ["back", "pause.resume"]]
	opened()


## At the title there is nothing to lose.
func _sure(question: String, act: Callable) -> void:
	if app.at_title() and app.online_with == null: act.call()
	else: app.push(AskScreen.ask(question, act))


func opened() -> void:
	item("look").label = UiText.t("pause.look") + ": " + UiStyles.title(UiStyles.now())


func _top() -> float:
	return V.y / 2.0 - (items.size() * ROW + 106.0) / 2.0 - 14.0


func place() -> void:
	for n in items.size():
		items[n].rect = Rect2(V.x / 2.0 - 220.0, _top() + 88.0 + n * ROW, 440, 52)


func paint(d: MenuDraw) -> void:
	var e := ease_out(now / 0.16)
	d.rect(Rect2(Vector2.ZERO, V), Color(0, 0.02, 0.08, 0.5 * e))
	var b := Rect2(V.x / 2.0 - 262.0, _top(), 524, items.size() * ROW + 106.0)
	d.window(b)
	if app.online_with:
		d.info(UiText.t("pause.online"), Rect2(V.x / 2.0 - 260.0, b.position.y - 58.0, 520, 46), 0.34, MenuDraw.GOLD)
	d.text(UiText.t("pause.title"), Vector2(V.x / 2.0, b.position.y + 48.0), 0.76, MenuDraw.ORANGE, 1, 1)


func back() -> void:
	UiSound.play("pause")
	app.resume()
