class_name UiStyles
## The five styles of the game. Each one is a look of the picture and the menus that belong to it. The game itself, its rules
## and the save data are the same in all of them.
##
##   ORIGINAL  the DS game as it is: its own title, menus and both screens, the exact picture. The pages only a PC needs
##             (options, controls, online) are drawn with the menu graphics of the DS game
##   WIDE      the same on one wide screen: the DS picture fills the window, what the lower screen shows lies over it, in the
##             game's own pictures
##   NEW_UI    the exact DS picture, wide and in one screen, with the menus of this project
##   WIIU      models, scenery and menu pictures out of the player's own New Super Mario Bros. U
##   DELUXE    the scenery and the menus of this project
##
## What a player changes inside a style (screens, scenery, ...) is kept for that style.

enum { ORIGINAL, NEW_UI, WIIU, DELUXE, WIDE }      # the numbers are in the settings files: new ones come at the end

const IDS := ["original", "new", "wiiu", "deluxe", "wide"]
const ORDER := [ORIGINAL, WIDE, NEW_UI, WIIU, DELUXE]      # as they are offered
const SKINS := ["ds", "", "wiiu", "", "ds"]            # drawing of the menus, see MenuDraw.skin
const COLOURS := [Color8(40, 150, 60), Color8(40, 120, 220), Color8(30, 160, 200), Color8(170, 60, 160), Color8(20, 140, 110)]
## What each style starts with. Only these settings belong to a style.
const FIRST := [
	{"graphics": 0, "layout": 3, "picture": 1, "classic": 0, "wall": 1},
	{"graphics": 0, "layout": 0, "picture": 0, "classic": 0, "wall": 0},
	{"graphics": 1, "layout": 0, "picture": 0, "classic": 0, "wall": 0, "scenery": "N_wiiu"},
	{"graphics": 1, "layout": 0, "picture": 0, "classic": 0, "wall": 0, "scenery": "clean"},
	{"graphics": 0, "layout": 0, "picture": 0, "classic": 0, "wall": 1}]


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
	return UiText.t("style.wiiu.files") if i == WIIU and not WiiUFiles.has_style() else ""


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
