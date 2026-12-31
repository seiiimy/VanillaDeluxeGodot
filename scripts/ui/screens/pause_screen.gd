class_name PauseScreen
extends UiScreen
## The menu of this port, over the running game: it stops the core from stepping while it is open. In the Original styles the menu of the DS
## (Start) is there beside it. In the others Start opens this one, and what only the DS menu had is in it: back to the map, and saving.


const ROW := 66.0
const WIDE := 440.0              # a button that has a line for itself
const HALF := 366.0              # one of two beside each other
const GAP := 26.0
const ONE_COLUMN := 5            # more buttons than that stand in two columns below the first one, else they lie too close together
var row := ROW
var note := 0.0                  # height of the line above the window, with others in the game


func build() -> void:
	wall = false
	var ds := UiStyles.is_ds(UiStyles.now())
	var open: OpenPlay = app.open_play
	var leave := UiText.t(app.leave_text())
	var list := [["resume", Color8(70, 180, 40), func(): app.resume()], ["look", Color8(220, 120, 40), func(): app.push(StyleScreen.make())],
			["options", Color8(110, 90, 210), func(): app.push(MainMenu.options())], ["controls", Color8(40, 160, 90), func(): app.push(MainMenu.controls())],
			["bug", Color8(210, 60, 60), func(): app.report_bug()],
			["menu", Color8(40, 150, 160), func(): _sure(leave, app.leave_game)],
			["quit", Color8(90, 90, 100), func(): _sure(leave, app.quit)]]
	if ds:              # its title has no way to what the DS game did not have: Deluxe mode, co-op, online
		list[5][0] = "front"
		if app.online_with == null: list.insert(2, ["modes", Color8(40, 120, 220), func(): app.push(MainMenu.modes())])
	if app.one_menu():
		if app.view.st.may & 1: list.insert(1, ["map", Color8(40, 120, 220), func(): _sure(UiText.t("pause.map.sure"), _ask.bind(CoreDsOptions.Wish.TO_MAP))])
		if app.view.st.may & 2: list.insert(1, ["save", Color8(40, 120, 220), _ask.bind(CoreDsOptions.Wish.SAVE)])
	if app.view.st.scene in ["level", "map"] and open.why_not() == "" and not open.is_guest():
		list.insert(1, ["join", Color8(30, 150, 110), func(): app.push(JoinScreen.new())])
	if app.can_change_who(): list.insert(1, ["who", Color8(230, 130, 30), _who])
	if app.can_states(): list.insert(1, ["states", Color8(200, 150, 20), func(): app.push(StateScreen.new())])
	if not app.leave_text() in ["pause.leave", "pause.leave.auto"]: note = 52.0
	row = minf(ROW, (MenuDraw.H - 106.0 - 136.0 - note) / _rows(list.size()))      # the line of the buttons below stays free, also in a 16:10 window
	for e in list:
		add(UiItem.make(e[0], UiText.t("pause." + e[0]), e[1], e[2]))
	prompts = [["updown", "select"], ["accept", "ok"], ["back", "pause.resume"]]
	opened()


## On the map he can become somebody else.
func _who() -> void:
	var names := ["name.mario", "name.luigi", "name.yellow", "name.blue"]
	app.push(AskScreen.choose(UiText.t("menu.who"), range(4).map(func(i: int) -> Array: return [UiText.t(names[i]), PlayerLook.COLOURS[i], func() -> void:
		CoreDsOptions.become(i)
		UiSettings.put("crew", i)      # and he stays that one: the next time alone, and when others join
		app.resume()]) + [[UiText.t("back"), Color8(90, 90, 100), Callable()]], 4))


## The game does it as soon as it runs again.
func _ask(what: CoreDsOptions.Wish) -> void:
	CoreDsOptions.ask(what)
	app.resume()


## At the title there is nothing to lose.
func _sure(question: String, act: Callable) -> void:
	if app.at_title() and app.online_with == null: act.call()
	else: app.push(AskScreen.ask(question, act))


func opened() -> void:
	item("look").label = UiText.t("pause.look") + ": " + UiStyles.title(UiStyles.now())
	if item("join"): item("join").label = UiText.t("pause.join") + ": " + UiText.t(JoinScreen.NAMES[clampi(app.open_play.who, 0, 2)])


static func _rows(n: int) -> int: return n if n <= ONE_COLUMN else 1 + ceili((n - 1) / 2.0)


func high() -> float: return _rows(items.size()) * row + 106.0


func _top() -> float:
	return maxf(V.y / 2.0 - high() / 2.0 - 14.0, 8.0 + note)


func place() -> void:
	var tall := minf(52.0, row - 6.0)                                   # many rows: lower buttons
	var two := items.size() > ONE_COLUMN
	for n in items.size():
		var line := n if not two else (n + 1) / 2
		var alone := not two or n == 0 or n == items.size() - 1 and n % 2 == 1
		var x := V.x / 2.0 - WIDE / 2.0 if alone else V.x / 2.0 - HALF - GAP / 2.0 if n % 2 == 1 else V.x / 2.0 + GAP / 2.0
		items[n].rect = Rect2(x, _top() + 88.0 + line * row + (52.0 - tall) / 2.0, WIDE if alone else HALF, tall)
		items[n].scale = 0.5 * clampf(tall / 42.0, 0.7, 1.0)


func paint(d: MenuDraw) -> void:
	var e := ease_out(now / 0.16)
	d.rect(Rect2(Vector2.ZERO, V), Color(0, 0.02, 0.08, 0.5 * e))
	var wide := WIDE if items.size() <= ONE_COLUMN else HALF * 2.0 + GAP
	var b := Rect2(V.x / 2.0 - wide / 2.0 - 42.0, _top(), wide + 84.0, high())
	d.window(b)
	if note > 0.0:
		d.info(UiText.t("pause.online"), Rect2(V.x / 2.0 - 260.0, b.position.y - 52.0, 520, 44), 0.34, MenuDraw.GOLD)
	d.text(UiText.t("pause.title"), Vector2(V.x / 2.0, b.position.y + 48.0), 0.76, MenuDraw.ORANGE, 1, 1)


func back() -> void:
	UiSound.play("pause")
	app.resume()
