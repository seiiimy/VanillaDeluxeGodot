class_name UiStyles
## The six styles of the game. Each one is a look of the picture and the menus that belong to it. The game itself, its rules
## and the save data are the same in all of them.
##
##   ORIGINAL  the DS game as it is: its own title, menus and both screens, dot for dot. In levels and on the map both are in
##             widescreen (PlayView.strip), the options have the two 4:3 screens, too. The pages only a PC needs (options, controls,
##             online) are drawn with the menu graphics of the DS game
##   WIDE      the same on one wide screen: the DS picture fills the window, what the lower screen shows lies over it, in the
##             game's own pictures
##   HYBRID   the Original + New UI presentation with available imported Wii U models and interactive block faces
##   NEW_UI    the DS picture redrawn in HD, wide and in one screen, with the menus of this project
##   WIIU      models, scenery and menu pictures out of the player's own New Super Mario Bros. U
##   DELUXE    the scenery and the menus of this project
##
## What a player changes inside a style (screens, scenery, ...) is kept for that style.

enum { ORIGINAL, NEW_UI, WIIU, DELUXE, WIDE, HYBRID }      # the numbers are in the settings files: new ones come at the end

const IDS := ["original", "new", "wiiu", "deluxe", "wide", "hybrid"]
const ORDER := [ORIGINAL, WIDE, NEW_UI, HYBRID, WIIU, DELUXE]      # as they are offered
const SKINS := ["ds", "", "wiiu", "", "ds", ""]            # drawing of the menus, see MenuDraw.skin
const COLOURS := [Color8(40, 150, 60), Color8(40, 120, 220), Color8(30, 160, 200), Color8(170, 60, 160), Color8(20, 140, 110), Color8(28, 142, 156)]
## What each style starts with. Only these settings belong to a style.
const FIRST := [
	{"graphics": 0, "layout": 4, "picture": 0, "classic": 0, "wall": 0},
	{"graphics": 0, "layout": 0, "picture": 0, "classic": 2, "wall": 0},
	{"graphics": 1, "layout": 0, "picture": 0, "classic": 2, "wall": 0, "scenery": "N_wiiu"},
	{"graphics": 1, "layout": 0, "picture": 0, "classic": 2, "wall": 0, "scenery": "clean"},
	{"graphics": 0, "layout": 0, "picture": 0, "classic": 0, "wall": 1},
	{"graphics": 0, "layout": 0, "picture": 0, "classic": 2, "wall": 0}]


## Before 1.0.6 Original showed two 4:3 screens on black, and Original + New UI the single dots of the DS. Who never changed that gets
## what these styles start with now. A choice of the player's own stays.
const BEFORE_106 := {"original": {"layout": 3, "picture": 1, "classic": 0, "wall": 1}, "new": {"layout": 0, "picture": 0, "classic": 0, "wall": 0}}
static func renew() -> void:
	if UiSettings.num("styles_of") >= 106: return
	UiSettings.values.styles_of = 106
	var kept: Dictionary = UiSettings.values.get("kept", {})
	for id: String in BEFORE_106:
		var old: Dictionary = BEFORE_106[id]
		var first: Dictionary = FIRST[IDS.find(id)]
		if kept.has(id) and old.keys().all(func(k: String) -> bool: return int(kept[id].get(k, old[k])) == old[k]):
			for k: String in old: kept[id][k] = first[k]
		if chosen() == IDS.find(id) and old.keys().all(func(k: String) -> bool: return UiSettings.num(k) == old[k]):
			for k: String in old: UiSettings.put(k, first[k])


## -1 as long as the player was never asked.
static func chosen() -> int:
	return UiSettings.num("look")


## A PC that is too slow for the 3D picture gets the DS picture (GfxFit): the menus go with it.
static func now() -> int:
	var i := chosen()
	if i < 0: return ORIGINAL
	return NEW_UI if i in [WIIU, DELUXE] and CoreOptions.graphics() == CoreOptions.Graphics.CLASSIC else i


## Styles that open with the title of the DS game itself and have its menus.
static func is_ds(i: int) -> bool: return i == ORIGINAL or i == WIDE


## One wide screen, and the lower screen of the DS over it.
static func is_wide() -> bool: return now() == WIDE and UiSettings.num("layout") == 0


static func title(i: int) -> String: return UiText.t("style." + IDS[i])


## "" or what is missing.
static func why_not(i: int) -> String:
	return UiText.t("style.wiiu.files") if ((i == WIIU and not WiiUFiles.has_style()) or (i == HYBRID and WiiUFiles.root() == "")) else ""


## A launcher writes the style it wants into the settings while the game is closed (recomplauncher.json). Called at the start.
static func follow() -> void:
	var i := UiSettings.num("look_wanted")
	if i >= 0 and i != chosen() and why_not(i) == "": use(i)


static func use(i: int) -> void:
	var old := chosen()
	var kept: Dictionary = UiSettings.values.get("kept", {})
	if old >= 0: kept[IDS[old]] = _read()
	UiSettings.values.kept = kept
	UiSettings.values.look = i
	UiSettings.values.look_wanted = i
	var want: Dictionary = (FIRST[i] as Dictionary).merged(kept.get(IDS[i], {}), true)
	want.graphics = FIRST[i].graphics          # that is the style itself
	for key: String in want:
		if key == "scenery":
			if i != WIIU or HdTheme.styles().has(want[key]): CoreOptions.set_deluxe_style(want[key])
		else: UiSettings.put(key, int(want[key]))
	dress()
	UiSettings.save_file()
	for l in UiSettings.listeners:
		if l.is_valid(): l.call("look")


## Before 1.0.4 there were no styles: what the player had goes on under its new name.
static func had() -> int:
	return DELUXE if CoreOptions.graphics() == CoreOptions.Graphics.DELUXE else NEW_UI


## For those who only want to go between two (wish of 30 Dec): the one before, or the DS game when there was none
static func other(from: int, before: int) -> int:
	if before != from and before in ORDER and why_not(before) == "": return before
	return next(from) if from == ORIGINAL else ORIGINAL


static func next(from: int) -> int:
	for n in range(1, ORDER.size()):
		var i: int = ORDER[(ORDER.find(from) + n) % ORDER.size()]
		if why_not(i) == "": return i
	return from


## Gives the menus the drawing of the style.
static func dress() -> void:
	MenuDraw.wear(SKINS[now()])


static func _read() -> Dictionary:
	var out := {"scenery": CoreOptions.deluxe_style()}
	for key in ["layout", "picture", "classic", "wall"]: out[key] = UiSettings.num(key)
	return out
