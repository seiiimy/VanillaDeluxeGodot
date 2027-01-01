class_name UiSettings
## The player's settings, one place for every screen. Frame rate, V-Sync, screens, scaling, volume and input timing belong
## to CoreOptions, so they are read from it and written to it. The rest is kept in user://settings.json. Nothing here
## ever changes gameplay.

static var path := "user://settings.json"

const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const FPS := [-1, 0, 60, 75, 90, 120, 144, 165, 240, 360]   # -1 monitor, 0 unlimited
const SHARES := [0, 200, 150, 125, 100, 85, 75, 60, 50, 40]   # percent of the 3D picture, 0 automatic. Above 100: drawn larger and made smaller, for finer edges


## "150 %  2880 x 1620": the real size in this window
static func share_words(share: int) -> String:
	if share == 0: return UiText.t("opt.render.0")
	var window := Vector2(DisplayServer.window_get_size()) if DisplayServer.get_name() != "headless" else Vector2(1920, 1080)
	var size := Vector2i(window * CoreOptions.share_of(share, window))
	return "%d %%  %d x %d" % [share, size.x, size.y]
const DEFAULTS := {
	"window": 0,        # 0 fullscreen, 1 borderless, 2 window
	"size": 0, "monitor": 0,
	"smooth": 0,        # with Fill: 1 blends the pixels
	"music": 10, "effects": 10, "mute": 0,
	"confirm": 0, "pics": 0, "pointer": 5,
	"wall": 0,          # beside the picture: 0 the wallpaper bought in the game, 1 black, 2 scenery
	"touch": 0,         # 0 large bottom screen, but stacked where something goes from one to the other, 1 same size, 2 stacked, 3 large bottom screen
	"boot": 0,          # 0 title screen, 1 straight into the last file
	"cl_m_cap": 0, "cl_m_shirt": 0, "cl_m_legs": 0, "cl_l_cap": 0, "cl_l_shirt": 0, "cl_l_legs": 0,      # clothes of Mario and Luigi, see OwnColours
	"crew": 0,                # who the first player was the last time: 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad
	"file": 0, "who": 0,      # last file, last choice (0 Mario, 1 Luigi, 2 to 4: so many players, 5: two with a camera each)
	"hudsize": 1,       # coins, lives and time during a level: 0 small, 1 as large as before, 2 large
	"hudshow": 0,       # 0 all of it, 1 without the way through the course, 2 nothing
	"hudgone": {"wiiu": ["name"]},      # what of the display is not shown: style -> parts, see HudView.gone. The Wii U game has no name of the course
	"hudmove": {},      # where the player has put parts of the display: style -> part -> [x, y], in heights of the picture. See HudView.part
	"split": 0,         # two views on one PC: 0 side by side, 1 one above the other
	"mic": 0,           # 1: the microphone is used in minigames that are played by blowing
	"nick": "",         # what the others read in online games, NameScreen
	"nicked": 0,        # it was asked for once
	"told": "",         # the newest version the player was asked about, see UiApp.ask_update
	"micgain": 5, "micname": "",       # how loud, and which one: "" is the one Windows uses
	"mode": "", "newer_file": 0, "newer_who": 0, "newer_crew": 0,
	"look": -1,         # style of picture and menus, see UiStyles. -1: not asked yet
	"look_wanted": -1,  # the same, as a launcher wrote it. See UiStyles.follow
	"autosave": 1,      # the map saves by itself. 0: only where the DS asks
	"viewkey": 0,       # the key for the style: 0 goes through all, 1 only between the last two
	"kept": {},         # what the player changed in each style
	"lang": 0,          # words of the menus: 0 like Windows, 1 English, 2 Simplified Chinese, 3 Spanish
	"styles_of": 0,     # which version the first settings of the styles are from, see UiStyles.renew
	"menuvol": 10,      # loudness of the sounds of our menus, not of the game
	"newver": 1,        # the main menu says when a new version is out, see NewVersion
	"discord": 1,       # friends on Discord see what is played, see DiscordStatus
	"showfps": 0,       # 1: pictures per second in a corner, in the menus and in the game
	"nametags": 1, "join": 0,          # who may join the own game while it runs: 0 nobody, 1 friends with the code, 2 anyone. See OpenPlay
	"rivals": 0,        # 1: whoever joins may also come as a rival
	"met": 0,           # the sentence about playing with strangers was read
	"cheat_lives": 0, "cheat_safe": 0, "cheat_time": 0, "cheat_jump": 0,        # see core/deluxe/deluxe.h
	"wiiu_asked": 0,    # the question for files that an older version read, see StyleScreen.ask_again
	"hinted": 0,        # the line that says how to open the menu of the PC version was shown
	"deluxe_told": 0,   # the note about the other power-ups was shown, once when the first Deluxe file starts
	"powers": 1,        # Deluxe files: 1 with the new power-ups, 0 only the original ones. Counts from the next start of a file
	"more": 0,          # options: 0 only what most players look for, 1 everything
}
const TOP := {"autosave": 1, "viewkey": 1, "window": 2, "size": 4, "monitor": 15, "smooth": 1, "music": 10, "effects": 10, "mute": 1, "confirm": 2, "pics": 4,
	"pointer": 10, "wall": 2, "touch": 3, "boot": 1, "file": 2, "who": 9, "crew": 3, "newer_crew": 3, "newer_file": 2, "newer_who": 9, "cl_m_cap": 14, "cl_m_shirt": 14, "cl_m_legs": 14, "cl_l_cap": 14, "cl_l_shirt": 14, "cl_l_legs": 14, "mic": 1, "micgain": 10, "hudsize": 2, "hudshow": 2, "split": 1, "look": 5, "look_wanted": 5, "powers": 1, "more": 1, "hinted": 1, "deluxe_told": 1, "wiiu_asked": 99, "menuvol": 10, "newver": 1, "discord": 1, "join": 2, "rivals": 1, "met": 1, "nicked": 1, "nametags": 1, "showfps": 1, "cheat_lives": 1, "cheat_safe": 1, "cheat_time": 1, "cheat_jump": 1, "lang": 3, "styles_of": 9999}

## Cheats, in the order of their bits in core/deluxe/deluxe.h.
const CHEATS := ["cheat_lives", "cheat_safe", "cheat_time", "cheat_jump"]

static var values := {}
static var listeners: Array[Callable] = []


static func load_file() -> void:
	values = DEFAULTS.duplicate(true)
	if FileAccess.file_exists(path):
		var json := JSON.new()
		var v = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
		if v is Dictionary:
			for k in DEFAULTS:
				# A damaged or older file must never stop the game from starting.
				if TOP.has(k) and (v.get(k) is float or v.get(k) is int or v.get(k) is String and v[k].is_valid_int()):
					values[k] = clampi(int(v[k]), -1 if k in ["look", "look_wanted"] else 0, TOP[k])
			if v.get("mode") in ["vanilla", "deluxe"] or (v.get("mode") == NativeCampaign.MODE and CampaignPack.staged()):
				values.mode = v.mode
			if v.get("kept") is Dictionary:
				for id: String in UiStyles.IDS:
					var one = v.kept.get(id)
					if one is Dictionary: values.kept[id] = _kept(one)
			if v.get("hudmove") is Dictionary:
				for id: String in UiStyles.IDS:
					var one = v.hudmove.get(id)
					if not one is Dictionary: continue
					var good := {}
					for n: String in HudView.PARTS:
						var at = one.get(n)
						if at is Array and at.size() == 2 and (at[0] is float or at[0] is int) and (at[1] is float or at[1] is int): good[n] = [clampf(at[0], -4.0, 4.0), clampf(at[1], -1.0, 1.0)]
					if not good.is_empty(): values.hudmove[id] = good
			if v.get("hudgone") is Dictionary:
				for id: String in UiStyles.IDS:
					if v.hudgone.get(id) is Array: values.hudgone[id] = HudView.PARTS.filter(func(n: String) -> bool: return n in v.hudgone[id])
			if v.get("micname") is String:
				values.micname = v.micname
			if v.get("nick") is String:
				values.nick = v.nick.left(NameScreen.LONGEST)
			if v.get("told") is String: values.told = v.told.left(12)


static func _kept(d: Dictionary) -> Dictionary:
	var out := {}
	for k: String in ["layout", "picture", "classic", "wall"]:
		if d.get(k) is float or d.get(k) is int: out[k] = clampi(int(d[k]), 0, 4 if k == "layout" else 3)
	if d.get("scenery") is String: out.scenery = d.scenery
	return out


## The cheats that are on, for the core.
static func cheats() -> int:
	var bits := 0
	for i in CHEATS.size(): bits |= num(CHEATS[i]) << i
	return bits


static func save_file() -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(values, "\t"))
	f.close()
	return DirAccess.rename_absolute(path + ".new", path) == OK


## Everything back to the first values, also in CoreOptions.
static func set_defaults() -> void:
	var look: int = values.get("look", -1)
	values = DEFAULTS.duplicate(true)
	CoreOptions.reset()
	if look >= 0: UiStyles.use(look)        # the style stays, with what it starts with


static func num(key: String) -> int:
	if values.is_empty():
		load_file()
	match key:
		"fps":
			match CoreOptions.fps_mode():
				CoreOptions.Fps.MONITOR: return 0
				CoreOptions.Fps.UNLIMITED: return 1
			for i in range(2, FPS.size()):
				if FPS[i] >= CoreOptions.fps_cap():
					return i
			return FPS.size() - 1
		"vsync": return 0 if CoreOptions.vsync() else 1
		"layout": return clampi(CoreOptions.layout(), 0, 4)      # 0 to 2 as CoreOptions.Layout, 3 one large and one small, 4 both in widescreen
		"scale": return 0 if CoreOptions.sharp() else 1 + int(values.smooth)
		"micdev": return maxi(0, CoreMic.shared().names().find(values.micname))
		"master": return roundi(CoreOptions.volume() * 10.0)
		"music": return CoreOptions.music()
		"effects": return CoreOptions.effects()
		"dssound": return CoreDsOptions.sound_row()
		"dsbuttons": return CoreDsOptions.buttons_row()
		"late": return 1 if CoreOptions.late_input() else 0
		"adapter": return 0 if CoreOptions.adapter() else 1
		"graphics": return CoreOptions.graphics()
		"quality": return CoreOptions.deluxe_quality()
		"render":
			if CoreOptions.fits_itself():
				return 0
			for i in range(SHARES.size() - 1, 0, -1):      # the automatic one has more steps than the list
				if SHARES[i] >= CoreOptions.deluxe_share():
					return i
			return SHARES.find(100)
		"dlss": return CoreOptions.upscale()
		"neural": return CoreOptions.neural()
		"rays": return CoreOptions.rays()
		"hdr": return int(CoreOptions.hdr())
		"driver": return int(CoreOptions.d3d12())
		"style": return maxi(0, MenuLook.styles().find(MenuLook.read(CoreOptions.deluxe_style())[""]))
		"classic": return int((CoreOptions as GDScript).call("classic_look")) if classic_looks() else 0
		"dots": return 0 if CoreOptions.dots() else 1
		"picture": return 0 if CoreOptions.classic_wide() else 1
		"response": return CoreOptions.run_ahead()
		"lowdelay": return CoreOptions.low_delay()
	return int(values.get(key, 0))


static func mode() -> String:
	if values.is_empty():
		load_file()
	return values.mode


static func put(key: String, v: Variant) -> void:
	if (key != "mode" and num(key) == int(v)) or (key == "mode" and mode() == v):
		return
	match key:
		"lang":
			UiText.choose(v)
			MenuDraw.other_language()
		"fps":
			if FPS[v] > 0:
				CoreOptions.set_fps_cap(FPS[v])
			CoreOptions.set_fps_mode(CoreOptions.Fps.CAP if FPS[v] > 0 else (CoreOptions.Fps.MONITOR if FPS[v] < 0 else CoreOptions.Fps.UNLIMITED))
		"vsync": CoreOptions.set_vsync(v == 0)
		"layout": CoreOptions.set_layout(v)
		"scale":
			values.smooth = 1 if v == 2 else 0
			CoreOptions.set_sharp(v == 0)
		"micdev": values.micname = CoreMic.shared().names()[v] if v > 0 else ""
		"master": CoreOptions.set_volume(v / 10.0)
		"music": CoreOptions.set_music(v)
		"effects": CoreOptions.set_effects(v)
		"dssound": CoreDsOptions.set_sound_row(v)
		"dsbuttons": CoreDsOptions.set_buttons_row(v)
		"late": CoreOptions.set_late_input(v == 1)
		"adapter": CoreOptions.set_adapter(v == 0)
		"graphics": CoreOptions.set_graphics(v)
		"quality": CoreOptions.set_deluxe_quality(v)
		"render":
			if v == 0: CoreOptions.let_it_fit()
			else: CoreOptions.set_deluxe_share(SHARES[v])
		"dlss": CoreOptions.set_upscale(v)
		"neural": CoreOptions.set_neural(v)
		"rays": CoreOptions.set_rays(v)
		"hdr":
			CoreOptions.set_hdr(v == 1)
			CoreOptions.set_hdr_asked()
			GfxStart.settle()
		"driver":
			CoreOptions.set_d3d12(v == 1)
			GfxStart.settle()
		"style": CoreOptions.set_deluxe_style(MenuLook.styles()[v])
		"classic": (CoreOptions as GDScript).call("set_classic_look", v)
		"dots": CoreOptions.set_dots(v == 0)
		"picture": CoreOptions.set_classic_wide(v == 0)
		"response": CoreOptions.set_run_ahead(v)
		"lowdelay": CoreOptions.set_low_delay(v)
		_: values[key] = v
	apply(key)
	for l in listeners:
		if l.is_valid():
			l.call(key)


# --- Applying -----------------------------------------------------------------------------------

## True only when the UI is the program itself. In tests and previews the window is left alone.
static var owns_window := false


## Applies one setting, or all of them.
static func apply(key := "") -> void:
	UiNav.confirm = ["auto", "bottom", "right"][num("confirm")]
	UiNav.pictures = ["auto", "xbox", "nintendo", "playstation", "keys"][num("pics")]
	if not owns_window:
		return
	if key in ["", "window", "size", "monitor"] and DisplayServer.get_name() != "headless":
		_apply_window()
	if key in ["", "window", "monitor", "fps", "vsync"]:
		CoreOptions.apply_frame_options()     # in the menus no runner does it


static func handheld() -> bool:
	return OS.has_feature("ios") or OS.has_feature("android")


static func _apply_window() -> void:
	if handheld(): return
	var screen := mini(num("monitor"), DisplayServer.get_screen_count() - 1)
	var kind := num("window")
	DisplayServer.window_set_min_size(Vector2i(852, 480))
	if kind == 0:
		if DisplayServer.window_get_current_screen() != screen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_current_screen(screen)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, kind == 1)
	if kind == 1:
		DisplayServer.window_set_position(DisplayServer.screen_get_position(screen))
		DisplayServer.window_set_size(DisplayServer.screen_get_size(screen))
		return
	var area := DisplayServer.screen_get_usable_rect(screen)
	var want: Vector2i = (SIZES[num("size")] as Vector2i).min(area.size)
	DisplayServer.window_set_size(want)
	DisplayServer.window_set_position(area.position + (area.size - want) / 2)


# --- For other parts ----------------------------------------------------------------------------

## Turn on when the core can set music and effects apart. Until then the two rows are shown as coming later.
const SPLIT_SOUND := true


## True when the game can draw the Classic picture in other looks: scripts/core/classic is there and CoreOptions has
## classic_look() and set_classic_look(), 0 original pixels, 1 smooth, 2 redrawn, 3 pixels with sharp 3D (ClassicDraw.Look).
static func classic_looks() -> bool:
	return ClassicDraw.available() and ResourceLoader.exists("res://scripts/core/classic/classic_draw.gd") \
		and (CoreOptions as GDScript).get_script_method_list().any(func(f: Dictionary) -> bool: return f.name == "set_classic_look")
