class_name MainMenu
extends UiScreen
## Main menu: the approved concept v17 (New Super Mario Bros. Wii style) with the same pieces, places and movements,
## drawn at the real resolution of the window by MenuDraw. It is the front end of the running core:
## Title -> Select a Game -> Files (Vanilla or Deluxe) -> Choose a Player -> game. Also Mario Vs. Luigi, Options, Remap
## and Sound Test. The same options open from the menu over the game.
##
## A screen is a list of pieces (see _p). They slide in and out, but a new screen takes input at once.

const K := preload("res://scripts/port/menu/menu_kit.gd")
const P := preload("res://scripts/port/menu/menu_paint.gd")

enum S { TITLE, GAME, FILES, PLAYER, ONLINE, OPTIONS, REMAP, SOUND, LOOK, MINI, WITH, WHO, CLOTHES }

const M := MenuDraw.M
const BAND := MenuDraw.BAND_T
const MODES := [["story", Color8(70, 180, 40), "im_marioIcon_01"], ["quick", Color8(226, 74, 40), "globe"], ["mvl", Color8(30, 150, 110), "vs"],
	["mini", Color8(40, 150, 160), "im_star_02"], ["options", Color8(110, 90, 210), "im_kinoko_02"]]
const CATS := [["video", Color8(40, 120, 220)], ["audio", Color8(220, 120, 40)], ["controls", Color8(40, 160, 90)],
	["game", Color8(170, 60, 160)], ["cheats", Color8(200, 60, 60)], ["save", Color8(90, 90, 100)]]
const GAMES := ["vanilla", "deluxe", NativeCampaign.MODE]
const DELUXE_READY := true             # the Deluxe game mode (extra power-ups), not the Deluxe graphics
const SKINS := ["classic"]     # the choice shows itself as soon as there is a second one
const ROWS := 6                         # rows of a list on screen
const DIRS := [Vector2.ZERO, Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, -1)]
const LEAVE := 0.2
const LOGO := 3.7                        # units per DS pixel of the title logo

var state := S.TITLE
var from_game := false      # opened from the menu over the game: Back returns there
var root := -1              # the page it was opened with, where Back leaves
var sel := 0                # chosen button, file or player
var game := 0               # 0 Vanilla, 1 Deluxe (tab of the file screen)
var cat := 0
var row := 0
var skin := 0
var file := 0
var pieces: Array[Dictionary] = []
var _slide_counts := {}
var gone: Array[Dictionary] = []        # pieces of the last screen, sliding out
var files: Array[Dictionary] = []
var _gone_at := -9.0
var _enter := 0.0           # when this screen opened
var _sel_at := -9.0
var _press_at := -9.0
var _born := {}             # key -> time a "pop" piece appeared
var _header := ""
var _hints: Array = []
var _live := {}             # name -> 3D viewport
var _early := {}            # name -> [who, look]: figures of the DS that stand there while those of the Wii U game are being read
var _sizes := {}            # and the most pixels this page needs of it: one figure can stand on it more than once
var _old: Node2D         # parts of the last screen
var _new: Node2D
var _logo: Array[TextureRect] = []       # shadow and logo of the title
var _snd: PortSound
var _playing := ""
# Mario Vs. Luigi
var online := MenuOnline.new(self)
var look := MenuLook.new(self)
var clothes := MenuClothes.new(self)
# Remap
var controls_page := MenuControls.new(self)
var _say_text := ""


static func at_state(s: int) -> MainMenu:
	var m := MainMenu.new()
	m.state = s
	return m


static func options() -> MainMenu:
	var m := at_state(S.OPTIONS)
	m.from_game = true
	return m


## Over the running game: ways to play together. game: 0 Mario vs. Luigi, 1 co-op, 2 minigames.
static func together(which: int) -> MainMenu:
	var m := at_state(S.WITH)
	m.from_game = true
	m.root = S.WITH
	m.online.game = which
	return m


## Over the DS title: everything the DS game did not have.
static func modes() -> MainMenu:
	var m := at_state(S.GAME)
	m.from_game = true
	m.root = S.GAME
	return m


static func controls() -> MainMenu:
	var m := at_state(S.REMAP)
	m.from_game = true
	return m


func build() -> void:
	_old = Node2D.new()
	_new = Node2D.new()
	for n in [_old, _new]:
		add_child(n)
	move_child(face_part, -1)
	game = maxi(0, GAMES.find(UiSettings.mode())) if DELUXE_READY else 0
	if game == 2 and not CampaignPack.staged(): game = 0
	file = UiSettings.num("newer_file" if game == 2 else "file")
	skin = 0
	CoreInput.shared().devices_changed.connect(controls_page.changed)
	if RomStore.is_ready() and not from_game:
		for i in 2:
			var c := TextureRect.new()
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			c.material = MenuLogo.material() if i == 1 else null
			c.modulate.a = 1.0 if i == 1 else 0.5
			c.visible = false
			add_child(c)
			move_child(c, back_parts[2].get_index() + 1 + i)
			_logo.append(c)
	_load_files()
	if state == S.ONLINE:
		online.open()
	_show(state, false)
	if state == S.TITLE and RomStore.is_ready():
		for i in 2:
			_character(i, 300)
		_ahead = [[S.GAME, 0, 0], [S.FILES, file, 0], [S.PLAYER, 0, 0], [S.OPTIONS, 0, 0], [S.GAME, 4, 0], [S.GAME, 2, 0], [S.PLAYER, 1, 0], [S.OPTIONS, 0, 1], [S.OPTIONS, 0, 2], [S.OPTIONS, 0, 3], [S.OPTIONS, 0, 4], [S.OPTIONS, 0, 5], [S.REMAP, 0, 2]]


func _exit_tree() -> void:
	look.close()
	if online.p and not app.online_with:
		online.close()
	if CoreInput.shared().devices_changed.is_connected(controls_page.changed):
		CoreInput.shared().devices_changed.disconnect(controls_page.changed)


func place() -> void:
	_build()


func opened() -> void:
	_load_files()
	_build()


func _load_files() -> void:
	files = SaveVault.summary(SaveVault.load_save(GAMES[game]))


# --- Pieces -------------------------------------------------------------------------------------

## One moving part. `r`: its place in units (y from the top of the design). `slide`: where it comes from (index of DIRS).
## `anim`: "sel", "spin", "bob", "bob2", "pop", "pulse", "char", "tag" or "". `draw` gets a MenuDraw with (0, 0) at r's corner.
## `act`: called on a click. `hover`: called when the mouse comes over it.
func _p(r: Rect2, slide: int, anim: String, draw: Callable, act := Callable(), hover := Callable(), key := "") -> Dictionary:
	var n: int = _slide_counts.get(slide, 0)
	_slide_counts[slide] = n + 1
	var p := {"r": Rect2(r.position + Vector2(0, y0()), r.size), "slide": slide, "anim": anim, "draw": draw, "act": act, "hover": hover, "key": key, "n": n, "live": false, "watch": Callable(), "part": null, "sig": null}
	pieces.append(p)
	return p


func _show(s: int, animate := true) -> void:
	OwnColours.theirs = {}      # the menu shows the own ones. The game behind it asks again
	if animate and pieces.size() > 0:
		for q in gone:
			q.part.free()
		gone = pieces.duplicate()
		_gone_at = now
		for q in gone:
			q.part.reparent(_old, false)
			q.part.z_index = 0
		pieces.clear()
	state = s as S
	for p in back_parts:
		p.queue_redraw()
	if s == S.PLAYER:
		var who := UiSettings.num("newer_who" if game == 2 else "who")
		own_cameras = who == CorePlayer.OWN_CAMERAS
		sel = 1 if own_cameras else 0 if who >= CorePlayer.TOADS else clampi(who - 1, 0, 3)
		picked.clear()
	_enter = now
	_sel_at = now
	_say_text = ""
	_build()


## The pieces of the screen that is shown now.
func _fill() -> void:
	MenuDraw._k = k           # the widths of letters in whole dots depend on it
	_slide_counts.clear()
	_hints = []
	_header = ""
	match state:
		S.TITLE: _build_title()
		S.GAME: _build_game()
		S.FILES: _build_files()
		S.PLAYER: _build_player()
		S.WHO: _build_who()
		S.ONLINE: online.fill()
		S.MINI: _build_mini()
		S.WITH: _build_with()
		S.LOOK: look.fill()
		S.CLOTHES: clothes.fill()
		S.OPTIONS: _build_options()
		S.REMAP: controls_page.fill()
		S.SOUND: _build_sound()
	if state == S.TITLE or state == S.GAME:
		_p(Rect2(M, 662, 250, 44) if state == S.TITLE else Rect2(V.x - M - 510, 636, 290, 60), 0, "", func(d: MenuDraw):
			d.pill(UiText.t("bug.open") + "  F1", Color8(170, 50, 50), Rect2(0, 0, 250, 44) if state == S.TITLE else Rect2(0, 0, 290, 60), 0.4), func(): app.report_bug()).sig = ["bug", state]
		if NewVersion.found != "":
			var at := Rect2(M + 266, 662, 270, 44) if state == S.TITLE else Rect2(V.x - M - 290, 580, 290, 44)
			_p(at, 0, "", func(d: MenuDraw): d.pill(UiText.t("new.button") % NewVersion.found + "  F2", Color8(30, 120, 70), Rect2(Vector2.ZERO, at.size), 0.4), func(): app.ask_update()).sig = ["new", state, NewVersion.found]
	if state != S.TITLE:
		var w := 200.0
		_p(Rect2(V.x - M - w, 636, w, 60), 0, "", func(d: MenuDraw): d.pill(UiText.t("back"), Color8(50, 50, 55), Rect2(0, 0, w, 60)), back).sig = "back"


## While the title is shown: goes through the next screens once without showing them, so that their letters and pictures are
## ready before they are needed. One screen per drawn frame.
var _ahead := []


func _look_ahead() -> void:
	if _ahead.is_empty():
		return
	var keep := [state, sel, cat, row, pieces, _header, _hints]
	var next: Array = _ahead.pop_front()
	state = next[0]
	sel = next[1]
	cat = next[2]
	row = 0
	pieces = []
	_fill()
	var d := MenuDraw.recorder(k)
	draw_with(d)
	d.jobs["b"] = []          # the background out of focus
	MenuDraw.prepare(d.jobs)
	state = keep[0]
	sel = keep[1]
	cat = keep[2]
	row = keep[3]
	pieces = keep[4]
	_header = keep[5]
	_hints = keep[6]


## Makes the pieces again after a change. One with the same `sig` as before looks the same, so its drawing is kept.
func _build() -> void:
	var old := {}
	for p in pieces:
		if p.sig == null or old.has(p.sig):
			p.part.free()
		else:
			old[p.sig] = p.part
	pieces.clear()
	_fill()
	for i in pieces.size():
		var p := pieces[i]
		if p.sig != null:
			p.sig = str([state, k, V.x, p.sig])
		var part: UiPart = old.get(p.sig) if p.sig != null else null
		if part:
			old.erase(p.sig)
			_new.move_child(part, i)
		else:
			part = UiPart.new()
			_new.add_child(part)
			_new.move_child(part, i)
		part.draw_it = func():
			part.set_meta(&"figures", [])
			(p.draw as Callable).call(MenuDraw.on(part, k))
		p.part = part
	for part: UiPart in old.values():
		part.free()
	var shown := {}                           # figures on pieces that stay as they are. The others are switched on when they are drawn
	for p in pieces:
		for key: String in p.part.get_meta(&"figures", []): shown[key] = true
	for key: String in _live:
		if shown.has(key): continue
		_live[key].sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_sizes.erase(key)
	var keys := {}
	for p in pieces:
		if p.key != "":
			keys[p.key] = true
			if not _born.has(p.key):
				_born[p.key] = now
	for q: String in _born.keys():
		if not keys.has(q):
			_born.erase(q)
	face_part.queue_redraw()
	_pose_all()


func _moved() -> void:
	_sel_at = now
	UiSound.play("cursor")
	_build()


## Where a piece is right now, how bright and how visible.
func _pose(p: Dictionary, leaving: bool) -> void:
	var r: Rect2 = p.r
	var pos := r.position
	var a := 1.0
	var dir: Vector2 = DIRS[p.slide]
	if leaving:
		var l := clampf((now - _gone_at) / LEAVE, 0.0, 1.0)
		pos += dir * 60.0 * l * l
		a = 1.0 - l
	elif p.slide != 0:
		var e := clampf((now - _enter - 0.03 * p.n) / 0.3, 0.0, 1.0)
		pos += dir * 60.0 * pow(1.0 - e, 3)
		a = clampf(e * 1.8, 0.0, 1.0)
	var light := 1.0
	var since := now - _sel_at
	match p.anim:
		"sel":     # the chosen one glows, rises when chosen and sinks when pressed
			light = 1.0 + 0.08 * (0.5 + 0.5 * sin(now * 3.5))
			if since < 0.3:
				pos.y -= 4.0 * sin(PI * since / 0.3)
				light += 0.18 * (1.0 - since / 0.3)
			if now - _press_at < 0.16:
				pos.y += 4.0 * sin(PI * (now - _press_at) / 0.16)
		"bob": pos.y -= sin(now * 5.0) * 3.0
		"bob2": pos.y += sin(now * 5.0) * 3.0
		"pulse": light = 1.0 + 0.15 * (0.5 + 0.5 * sin(now * 3.2))
		"pop":
			var age: float = now - _born.get(p.key, now)
			if age < 0.3:
				var e := age / 0.3
				pos.y -= 10.0 * pow(1.0 - e, 2)
				a = minf(a, clampf(e * 2.0, 0.0, 1.0))
				light = 1.0 + 0.35 * (1.0 - e)
		"char", "tag":
			if since < 0.4:
				pos.y -= 18.0 * sin(PI * since / 0.4)
	var still := absf(pos.x - r.position.x) + absf(pos.y - r.position.y) < 0.01
	(p.part as UiPart).pose((pos * k).round() if still else pos * k, light, a)      # sharp at rest, smooth when moving


func _pose_all() -> void:
	for p in gone:
		_pose(p, true)
	for p in pieces:
		_pose(p, false)
		if p.live:
			p.part.queue_redraw()
		elif (p.watch as Callable).is_valid():
			p.part.watch(p.watch.call())


## A figure of the DS stands on a piece only until the better one is read: then the piece is drawn once more.
func _change_figures() -> void:
	for key: String in _early.keys():
		if not MenuFigure.is_ready(_early[key][0], _early[key][1]): continue
		_early.erase(key)
		if _live.has(key): _live[key].sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for p in pieces:
			if p.part and key in p.part.get_meta(&"figures", []): p.part.queue_redraw()


func animate() -> void:
	if gone.size() > 0 and now - _gone_at >= LEAVE:
		for p in gone:
			p.part.free()
		gone.clear()
	_look_ahead()
	_change_figures()
	_pose_all()
	for v: Dictionary in _live.values():
		if v.sv.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_pose_character(v)
	if state == S.LOOK:
		look.animate()
	else:
		look.leave()
	_place_logo()
	move_back()
	if now - _enter < 0.3:
		face_part.queue_redraw()
	face_part.watch([UiNav.picture_kind(), size])


func draw_back(d: MenuDraw, what: String) -> void:
	if state == S.TITLE:
		MenuBack.draw_title(d, V, now, what)
	else:
		MenuBack.draw(d, V, now, what)


func draw_face(d: MenuDraw) -> void:
	if _header != "":
		var e := ease_out((now - _enter) / 0.22)
		d.alpha = e
		d.snap = e >= 1.0
		d.text(_header, Vector2(M - 40.0 * (1.0 - e), y0() + 78), 1.0, MenuDraw.ORANGE, 0, 1, 500 if state == S.FILES else 640)
		d.alpha = 1.0
		d.snap = true
	if _hints.size() > 0:
		d.hint(_hints.map(func(h): return [h[0], UiText.t(h[1])]), Vector2(M, y0() + 640))


func draw_with(d: MenuDraw) -> void:
	draw_face(d)
	for p in pieces:
		d.off = (p.r as Rect2).position
		(p.draw as Callable).call(d)
		d.off = Vector2.ZERO


# --- Title --------------------------------------------------------------------------------------

func _build_title() -> void:
	_p(Rect2(0, -y0(), V.x, V.y), 0, "", func(_d): pass, func(): _go(S.GAME, 0))
	_p(Rect2(V.x / 2.0 - 260, 520, 520, 64), 0, "", func(d: MenuDraw):
		var t := now - _enter - 1.1
		d.alpha = clampf(t / 0.3, 0.0, 1.0)
		d.light = 1.0
		d.pivot = Vector2(260, 32)
		d.zoom = 1.0 + 0.035 * sin(maxf(t, 0.0) * 3.2)
		d.text(UiText.t("title.press"), Vector2(260, 32), 0.6, MenuDraw.WHITE2, 1, 1, 520)
		d.zoom = 1.0).live = true
	if RomStore.is_ready() and MenuDraw.skin != "wiiu":
		_p(Rect2(V.x / 2.0 - 500, 150, 1000, 260), 0, "", func(d: MenuDraw):
			if not MenuLogo.broken: return
			d.text("NEW", Vector2(500, 40 - _drop()), 1.0, MenuDraw.GOLD, 1, 1)
			d.text("SUPER MARIO BROS.", Vector2(500, 150 - _drop()), 1.7, MenuDraw.WHITE2, 1, 1, 1000)).live = true
	if RomStore.is_ready() and MenuDraw.skin != "wiiu" and K.pieces() == K.TITLE_OBJS and not MenuLogo.broken:      # another logo brings its own
		_p(Rect2((V.x + MenuLogo.AREA.size.x * LOGO) / 2.0 + 8.0, 62 + 98 * LOGO, 40, 24), 0, "", func(d: MenuDraw):
			d.snap = false
			d.text("TM", Vector2(0, 12 - _drop()), 0.3, MenuDraw.WHITE2, 0, 1)).live = true
	_p(Rect2(V.x / 2.0 - 300, 640, 600, 30), 0, "", func(d: MenuDraw): d.text(UiText.t("title.by"), Vector2(300, 15), 0.36, MenuDraw.GOLD, 1, 1))
	_p(Rect2(V.x - 220, 14 - y0(), 200, 24), 0, "", func(d: MenuDraw): d.text(NewVersion.here().get_slice(" ", 0), Vector2(200, 12), 0.3, MenuDraw.WHITE2, 2, 1))      # so that everybody can say which one he has
	_p(Rect2(V.x / 2.0 - 200, 676, 400, 24), 0, "", func(d: MenuDraw): d.text("\u00a92006 Nintendo", Vector2(200, 12), 0.28, MenuDraw.WHITE2, 1, 1))
	if GfxNative.nvidia_folder() != "":           # NVIDIA's licence asks for this where a program with their DLSS starts
		_p(Rect2(V.x - 440, 676, 420, 24), 0, "", func(d: MenuDraw): d.text("NVIDIA RTX\u2122  |  uses the NVIDIA DLSS SDK", Vector2(420, 12), 0.22, MenuDraw.WHITE2, 2, 1))


## The logo falls down and bounces, as in the original. It only depends on the time, never on the frame rate.
func _place_logo() -> void:
	var on := state == S.TITLE
	for i in _logo.size():
		var c := _logo[i]
		c.visible = on
		if not on:
			continue
		if MenuLogo.broken and MenuDraw.skin != "wiiu":      # _build_title writes it
			c.visible = false
			continue
		if MenuDraw.skin == "wiiu":            # the logo of that game, falling the same way
			c.visible = i == 1
			c.material = null
			c.modulate.a = 1.0
			c.texture = MenuSkinWiiu.pic("logo")
			c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			if c.texture:
				var high := 760.0 * c.texture.get_height() / c.texture.get_width()
				c.size = Vector2(760, high) * k
				c.position = Vector2((V.x - 760.0) / 2.0, y0() + 60.0 - _drop()) * k
			continue
		c.texture = MenuLogo.texture(LOGO * k) if i == 1 else MenuLogo.shadow(LOGO * k)
		var s := MenuLogo.size * LOGO
		var drop := _drop()
		var at := Vector2((V.x - s.x) / 2.0, y0() + 62.0 - MenuLogo.PAD * LOGO - drop)
		c.size = s * k
		c.position = (at + (Vector2(3, 15) if i == 0 else Vector2.ZERO)) * k
		if i == 1:
			(c.material as ShaderMaterial).set_shader_parameter("shine", fmod(maxf(now - _enter - 1.6, 0.0), 5.0) / 0.9 * 1.3 - 0.15)


func _drop() -> float:
	return 430.0 * (1.0 - _bounce(clampf((now - _enter) / 1.1, 0.0, 1.0)))


static func _bounce(x: float) -> float:
	for step in [[1.0, 0.0, 0.0], [2.0, 1.5, 0.75], [2.5, 2.25, 0.9375], [2.75, 2.625, 0.984375]]:
		if x < step[0] / 2.75:
			return 7.5625 * pow(x - step[1] / 2.75, 2) + step[2]
	return 1.0


# --- 3D models of the ROM -----------------------------------------------------------------------

func _viewport(px: int, cam_size: float, cam_pos: Vector3, ambient: float, light: bool) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = Vector2i(px, px)
	sv.transparent_bg = true
	sv.own_world_3d = true
	if light:
		sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(sv)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = cam_size
	cam.position = cam_pos
	sv.add_child(cam)
	cam.make_current()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = ambient
	sv.add_child(env)
	if light:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = Vector3(-35, 25, 0)
		l.light_energy = 0.9
		sv.add_child(l)
	return sv


## Player model with its waiting animation. Camera of the concept: 34 units high, looking at 14. who: 0 to 3, the player, see PlayerLook
func _character(who: int, px: int, cam := 34.0, cam_y := 14.0) -> Dictionary:
	var look := PlayerLook.of(who)
	who = who & 1
	var name: String = ["mario", "luigi"][who]
	var key := "%s%.1f%s" % [name, cam, "" if look == 0 else "#%d" % look] + (" " + OwnColours.sign_of(who) if look == 0 and OwnColours.any(who) else "")
	px = maxi(px, _sizes.get(key, 0))
	_sizes[key] = px
	var v: Dictionary = _live.get(key, {})
	if _own_figures() or look > 0 and OwnToads.zip() != "" and StylePicture._can_draw():
		var own := _figure(who, look, px, cam, cam_y)
		if not own.is_empty(): return own
		if not MenuFigure.is_ready(who, look): _early[key] = [who, look]
	if v.is_empty():
		# The Toads of this project are small ones, and so are the brothers beside them. Toads out of the player's own files are big: then the brothers, too (Jay, 31 Dec)
		var size := 0 if look == 0 and OwnToads.zip() != "" else 1
		var body := RomStore.get_model("/player/%s_model_LZ.bin" % name, size)
		var head := RomStore.get_model("/player/%s_head_cap_LZ.bin" % name, size, {"@texmtx": 1})
		var anim := RomStore.get_anim("/player/pl_%s_LZ.bin" % name)
		if body == null or head == null or anim == null:
			return {}
		var sv := _viewport(px, cam, Vector3(0, cam_y, 100), 0.55, true)
		var skel := body.build()
		if look > 0: ToadFigure.dress(skel, look)
		sv.add_child(skel)
		var att := BoneAttachment3D.new()
		skel.add_child(att)
		att.bone_name = "face_1"
		att.add_child(head.build() if look == 0 else ToadFigure.head(look))
		if look == 0:
			OwnColours.paint(att, who, true)
			OwnColours.paint(skel, who, false)
		var wait := "wait" if who == 0 else "L_wait"
		v = {"sv": sv, "skel": skel, "anim": anim, "rests": body.bones.map(func(b): return b.rest), "name": wait,
			"frames": int(anim.anims[wait].frames) if anim.anims.has(wait) else 1, "key": key}
		_live[key] = v
	if v.sv.size.x != px:
		v.sv.size = Vector2i(px, px)
	return v


## The Wii U style shows the figures of the Wii U game, and so does Deluxe when the player has them: then those play in it too.
func _own_figures() -> bool:
	return UiStyles.now() in [UiStyles.WIIU, UiStyles.DELUXE] and WiiUFiles.root() != "" and StylePicture._can_draw()


## Empty while they are still being read: until then the figure of the DS stands there.
func _figure(who: int, look: int, px: int, cam: float, cam_y: float) -> Dictionary:
	var key := "own %d %d %.1f" % [who, look, cam] + (" " + OwnColours.sign_of(who) if look == 0 and OwnColours.any(who) else "")
	var v: Dictionary = _live.get(key, {})
	if v.is_empty():
		var body := MenuFigure.make(who, look)
		if body == null: return {}
		var sv := _viewport(px, cam, Vector3(0, cam_y, 100), 0.55, true)
		sv.add_child(body)
		v = {"sv": sv, "own": body, "key": key}
		_live[key] = v
	if v.sv.size.x != px: v.sv.size = Vector2i(px, px)
	return v


func _pose_character(v: Dictionary) -> void:
	if v.has("own"):
		(v.own as MenuFigure).show_at(now * 60.0)
		return
	var poses: Array = v.anim.sample(v.name, int(now * 60.0) % v.frames, v.rests)
	for i in poses.size():
		v.skel.set_bone_pose(i, poses[i])


## Draws a player model at the real resolution. who: 0 to 3. `ground`: the point between the feet. `scale`: 1 = 1200 units picture.
func _draw_character(d: MenuDraw, who: int, ground: Vector2, scale: float, dim: bool) -> void:
	d.grad(Rect2(), Color.WHITE, Color.WHITE)
	for i in 3:      # soft shadow on the ground
		_ellipse(d, ground, Vector2(200, 13) * scale * (1.6 - i * 0.25), Color(0, 0, 0, 0.09))
	if d.ci == null:
		return
	var v := _character(who, maxi(8, roundi(1200 * scale * k)))
	if v.is_empty():
		return
	v.sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if d.ci is UiPart:
		var on_it: Array = d.ci.get_meta(&"figures", [])
		if not v.key in on_it: d.ci.set_meta(&"figures", on_it + [v.key])
	_pose_character(v)
	d.image(v.sv.get_texture(), Rect2(ground - Vector2(600, 1105) * scale, Vector2(1200, 1200) * scale), Color(0.55, 0.55, 0.6, 0.6) if dim else Color.WHITE)


func _ellipse(d: MenuDraw, at: Vector2, radius: Vector2, col: Color) -> void:
	var pts := []
	for i in 28:
		pts.append(at + Vector2.from_angle(i * TAU / 28.0) * radius)
	d.poly(pts, col)


# --- Select a Game ------------------------------------------------------------------------------

func _build_game() -> void:
	_header = UiText.t("menu.game")
	for i in MODES.size():
		_p(Rect2(M, BAND + i * 70, 470, 62), 1, "sel" if i == sel else "", func(d: MenuDraw):
			d.button(UiText.t("menu." + MODES[i][0]), MODES[i][1], Rect2(0, 0, 470, 62), i == sel, 0.54, MODES[i][2]),
			_accept, _hover.bind(i)).sig = [i, i == sel]
	var x := V.x - M - 640
	_p(Rect2(x, BAND - 4, 640, 276), 2, "pop", _draw_preview.bind(sel), Callable(), Callable(), "prev%d" % sel).live = true
	_p(Rect2(x, BAND + 286, 640, 60), 2, "", func(d: MenuDraw): d.info(UiText.t("menu.%s.info" % MODES[sel][0]), Rect2(0, 0, 640, 60)))
	_star_counter()
	_hints = [["updown", "select"], ["accept", "ok"]]


## Star Coins of the best file, out of 240.
func _star_counter() -> void:
	var n := 0
	for f in files:
		n = maxi(n, f.get("found", 0))
	var many := "x%03d" % n if n < 240 else "MAX"
	var tw := MenuDraw.text_w(many, 0.8)
	var w := 92.0 + tw + 12.0 + MenuDraw.text_w("/240", 0.42)
	_p(Rect2(V.x - M - w, 38, w, 80), 0, "", func(d: MenuDraw):
		var turn := fmod(now, 3.6) / 0.9          # turns once, then rests
		d.icon("im_collectionCoin_01", Vector2(38, 40), 78, Color.WHITE, absf(cos(turn * PI)) if turn < 1.0 else 1.0)
		d.text(many, Vector2(88, 40), 0.8, MenuDraw.ORANGE, 0, 1)
		d.text("/240", Vector2(98 + tw, 49), 0.42, MenuDraw.WHITE2, 0, 1)).live = true


## The small pictures are made of what the style itself is made of: DS symbols and the DS picture, Wii U, or the Deluxe scenery.
func _draw_preview(d: MenuDraw, i: int) -> void:
	MenuDraw.art = "ds" if UiStyles.now() in [UiStyles.NEW_UI, UiStyles.HYBRID] and MenuDsParts.usable() else ""
	_preview(d, i)
	MenuDraw.art = ""


func _preview(d: MenuDraw, i: int) -> void:
	var r := Rect2(10, 10, 620, 256)
	d.card(r.grow(10), 26)
	match MODES[i][0]:
		"story":
			if not MenuBack.picture_of(d, r, 0, UiStyles.now(), now):      # the real one has its own blocks
				for n in 3:
					d.icon("block" if n == 1 else "brick", Vector2(330 + n * 48, 92), 48)
				for n in 3:
					d.icon("im_coin_01", Vector2(482 + n * 46, 92 - 3.0 * sin(now * 3.0 + n)), 42, Color.WHITE, absf(cos(now * 2.6 + n * 0.5)) * 0.92 + 0.08)
			_draw_character(d, 0, Vector2(140, 232), 0.17, false)
		"quick":                               # one runs, the others float in
			MenuBack.view(d, r, 0, now)
			_draw_character(d, 0, Vector2(110, 236), 0.18, false)
			for n in 3:
				var c := Vector2(286 + n * 132, 128 + 9.0 * sin(now * 1.7 + n * 1.9))
				_draw_character(d, n + 1, c + Vector2(0, 48), 0.095, false)
				d.circle(c, 62, Color(0.75, 0.92, 1.0, 0.26))
				d.circle(c - Vector2(24, 26), 12, Color(1, 1, 1, 0.6))
		"mvl":
			MenuBack.view(d, r, 1, now)
			_draw_character(d, 0, Vector2(150, 236), 0.19, false)
			_draw_character(d, 1, Vector2(490, 236), 0.19, false)
			d.text("VS", Vector2(320, 132), 1.5, [Color8(255, 246, 130), Color8(255, 120, 0)], 1, 1)
		"mini":
			d.fill(r, 16, [[0.0, Color8(78, 200, 240)], [1.0, Color8(24, 104, 190)]])
			for n in 6:
				d.circle(Vector2(90 + n * 108, 210), 74, Color(1, 1, 1, 0.07))
			for n in 5:
				var h := 118.0 if n == 2 else 84.0
				var up := absf(sin(now * 2.2 + n * 0.8)) * 16.0
				d.soft(Rect2(74 + n * 115, 206, 72, 8), 4, 14, Color(0, 0.05, 0.2, 0.42 - up * 0.012))
				d.icon(["im_coin_01", "im_kinoko_02", "im_star_02", "im_fireFlower_02", "im_mameKinoko_02"][n], Vector2(110 + n * 115, 202 - h / 2.0 - up), h)
		"options":
			d.fill(r, 16, [[0.0, Color8(142, 124, 240)], [1.0, Color8(76, 62, 176)]])
			var tiles := [["video", _word("look") + ", " + _word("layout")], ["audio", UiText.t("opt.master") + " " + _word("master")],
				["controls", _device_word()], ["game", UiText.t("opt.lang") + ": " + _word("lang")]]
			for n in 4:
				var q := Rect2(28 + (n % 2) * 298, 28 + (n / 2) * 114, 286, 106)
				d.soft(Rect2(q.position + Vector2(0, 4), q.size), 16, 12, Color(0.05, 0, 0.2, 0.4))
				d.fill(q, 16, [[0.0, Color.WHITE], [1.0, Color8(226, 232, 246)]])
				d.bar(Rect2(q.position, Vector2(286, 44)), CATS[n][1], 1.0, 16)
				d.icon(tiles[n][0], q.position + Vector2(30, 22), 32)
				d.text(UiText.t("opt." + tiles[n][0]), q.position + Vector2(143, 22), 0.42, MenuDraw.WHITE2, 1, 1)
				d.text(tiles[n][1], q.position + Vector2(143, 76), 0.38, MenuDraw.INK, 1, 1, 262, Color(0, 0, 0, 0), 0.0)
	d.line(r.grow(10), 26, 10, Color.WHITE, Color8(222, 232, 246))
	d.line(r, 16, 2, Color(0, 0.1, 0.3, 0.35), Color(0, 0.1, 0.3, 0.12))


func _device_word() -> String:
	return CoreNames.KIND_NAMES[CoreInput.shared().devices[-1].kind]


## Word shown for a setting right now.
func _word(key: String) -> String:
	for c in CATS.size():
		for r in _rows_of(c):
			if r.id == key:
				return r.words[r.value]
	return ""


# --- Play Together ------------------------------------------------------------------------------

const WITH := [["with.online", Color8(40, 120, 220), "key"], ["with.versus", Color8(30, 150, 110), "vs"], ["with.coop", Color8(70, 180, 40), "im_marioIcon_01"],
	["with.mini", Color8(40, 150, 160), "im_star_02"]]


## Online, or one of the three ways to play together on this PC.
func _build_with() -> void:
	_header = UiText.t("with.title")
	for i in 4:
		var y := BAND + i * 78 + (0 if i == 0 else 40)
		_p(Rect2(M, y, 470, 70), 1, "sel" if i == sel else "", func(d: MenuDraw):
			d.button(UiText.t(WITH[i][0]), WITH[i][1], Rect2(0, 0, 470, 70), i == sel, 0.56, WITH[i][2]),
			_accept, _hover.bind(i)).sig = [i, i == sel]
	_p(Rect2(M, BAND + 80, 470, 34), 0, "", func(d: MenuDraw): d.text(UiText.t("with.here"), Vector2(235, 18), 0.4, MenuDraw.WHITE2, 1, 1)).sig = "here"
	var x := V.x - M - 640
	_p(Rect2(x, BAND - 4, 640, 276), 2, "pop", _draw_with.bind(sel), Callable(), Callable(), "with%d" % sel).live = true
	var words := UiText.t(WITH[sel][0] + ".info")
	_p(Rect2(x, BAND + 282, 640, 68), 2, "", func(d: MenuDraw):
		d.plate(Rect2(0, 0, 640, 68))
		MenuOnline._lines(d, words, Vector2(320, 34), 600, MenuDraw.WHITE2)).sig = words
	_hints = [["updown", "select"], ["accept", "ok"]]


func _draw_with(d: MenuDraw, i: int) -> void:
	if i == 3:
		_draw_mini(d, 3)
		return
	var r := Rect2(10, 10, 620, 256)
	d.card(r.grow(10), 26)
	if i == 2:
		MenuBack.view(d, r, 0, now)
		for n in 4: _draw_character(d, n, Vector2(130 + n * 120, 236), 0.18, false)
	else:                              # two pictures: two views, or two PCs
		for n in 2:
			var q := Rect2(10 + n * 312, 10, 308, 256)
			MenuBack.view(d, q, n if i == 0 else 1, now)
			_draw_character(d, n, Vector2(q.get_center().x, 236), 0.19, false)
		if i == 0:
			MenuOnline.draw_bars(d, Vector2(292, 74), 48.0, 4)
		else:
			d.text("VS", Vector2(320, 120), 1.2, [Color8(255, 246, 130), Color8(255, 120, 0)], 1, 1)
	d.line(r.grow(10), 26, 10, Color.WHITE, Color8(222, 232, 246))
	d.line(r, 16, 2, Color(0, 0.1, 0.3, 0.35), Color(0, 0.1, 0.3, 0.12))


# --- Minigames ----------------------------------------------------------------------------------

const MINI := ["mini.1", "mini.2", "mini.3", "mini.4"]
const MINI_INFO := ["mini.1.info", "mini.many.info", "mini.3.info", "mini.3.info"]


func _build_mini() -> void:
	_header = UiText.t("menu.mini")
	for i in MINI.size():
		_p(Rect2(M, BAND + i * 86, 470, 76), 1, "sel" if i == sel else "", func(d: MenuDraw):
			d.button(UiText.t(MINI[i]), ConsolesView.COLOURS[i], Rect2(0, 0, 470, 76), i == sel, 0.58),
			_accept, _hover.bind(i)).sig = [i, i == sel]
	var x := V.x - M - 640
	_p(Rect2(x, BAND - 4, 640, 276), 2, "pop", _draw_mini.bind(sel), Callable(), Callable(), "mini%d" % sel).live = true
	var words := UiText.t(MINI_INFO[sel])
	_p(Rect2(x, BAND + 282, 640, 68), 2, "", func(d: MenuDraw):
		d.plate(Rect2(0, 0, 640, 68))
		MenuOnline._lines(d, words, Vector2(320, 34), 600, MenuDraw.WHITE2)).sig = words
	_hints = [["updown", "select"], ["accept", "ok"]]


## The consoles of the players, each with his number and what he plays with.
func _draw_mini(d: MenuDraw, i: int) -> void:
	var r := Rect2(10, 10, 620, 256)
	d.card(r.grow(10), 26)
	d.fill(r, 16, [[0.0, Color8(78, 200, 240)], [1.0, Color8(24, 104, 190)]])
	var n := i + 1
	var step := 620.0 / n
	for p in n:
		var c := Vector2(10 + step * (p + 0.5), 116.0 - 5.0 * sin(now * 2.0 + p))
		var w := 124.0
		for s in 2:
			var q := Rect2(c.x - w / 2.0, c.y - 88.0 + s * 90.0, w, 86)
			d.soft(q, 10, 14, Color(0, 0.05, 0.2, 0.4))
			d.rrect(q, 10, ConsolesView.COLOURS[p])
			d.rrect(q.grow(-8), 5, Color8(20, 26, 50))
			d.icon([["im_star_02", "im_kinoko_02"], ["im_fireFlower_02", "im_coin_01"], ["im_mameKinoko_02", "im_star_02"], ["im_coin_01", "im_fireFlower_02"]][p][s], q.get_center(), 48)
		d.text("%dP" % (p + 1), Vector2(c.x, 224), 0.4, MenuDraw.WHITE2, 1, 1)
		if n > 1:
			d.text(_hand_of(p, n), Vector2(c.x, 250), 0.24, MenuDraw.WHITE2, 1, 1, step - 12)
	d.line(r.grow(10), 26, 10, Color.WHITE, Color8(222, 232, 246))
	d.line(r, 16, 2, Color(0, 0.1, 0.3, 0.35), Color(0, 0.1, 0.3, 0.12))


## Name of the device a player would have in a game for `players`.
func _hand_of(player: int, players: int) -> String:
	var input := CoreInput.shared()
	var keep := input.party
	input.party = players
	var word := ConsolesView.owner_of(player)
	input.party = keep
	return word


# --- Select a File ------------------------------------------------------------------------------

func _build_files() -> void:
	_header = UiText.t("menu.files")
	if DirAccess.dir_exists_absolute(StoryProgress.directory(GAMES[game])):
		_p(Rect2((V.x - 300.0) * 0.5, BAND + 357, 300, 56), 0, "", func(d: MenuDraw):
			d.pill("↓  Co-op stories", Color8(25, 134, 167), Rect2(0, 0, 300, 56), 0.46, true), _stories).sig = ["stories", game]
	var gap := (V.x - 2 * M - 3 * 356) / 2.0
	for i in 3:
		_p(Rect2(M + i * (356 + gap), BAND + 1, 356, 336), 3, "sel" if i == sel else "", _draw_file.bind(i), _accept, _hover.bind(i)).sig = [i, i == sel, game, files[i]]
	var count := 3 if CampaignPack.staged() else 2
	var widths: Array[float] = [175.0, 262.0, 180.0]
	var x: float = V.x - M - widths[0] - widths[1] - 16.0
	if count == 3: x -= widths[2] + 16.0
	var info := UiText.t("mode." + GAMES[game] + ".info")
	_p(Rect2(M, BAND - 59, V.x - 2 * M, 46), 0, "", func(d: MenuDraw):
		d.info(info, Rect2(0, 0, V.x - 2 * M, 46), 0.38)).sig = ["mode_info", game, V.x]
	for i in count:
		var w: float = widths[i]
		_p(Rect2(x, 44, w, 62), 0, "", func(d: MenuDraw):
			d.pill(UiText.t("mode." + GAMES[i]), [Color8(70, 180, 40), Color8(150, 60, 190), Color8(15, 129, 166)][i], Rect2(0, 0, w, 62), 0.46, i == game), _choose_game.bind(i)).sig = ["game", i, i == game, count]
		x += w + 16.0
	_hints = [["sides", "menu.file"], ["accept", "menu.start"], ["tabs", "menu.which"], ["alt", "menu.erase"], ["alt2", "menu.copy"]]


func _stories() -> void:
	var mode: String = GAMES[game]
	var entries := StoryProgress.history(mode)
	if entries.is_empty():
		_say("No saved co-op stories yet.")
		return
	_story_at(mode, entries, 0)


func _story_at(mode: String, entries: Array[Dictionary], index: int) -> void:
	var entry := entries[index]
	var stamp := Time.get_datetime_string_from_unix_time(int(entry.time), true).left(16)
	var label := "%s    ·    World %d    ·    %d Star Coins\n%s UTC" % [UiText.t("mode." + mode), entry.world, entry.found, stamp]
	var choices := [
		["Solo", Color8(70, 168, 50), func(): app.continue_story(mode, entry.path)],
		["Host", Color8(30, 135, 210), func():
			online.open()
			online.game = 1
			online.deluxe = mode == "deluxe"
			online.newer = mode == NativeCampaign.MODE
			online.file = 0
			online.shared_source = entry.path
			_go(S.ONLINE, 0)]]
	if entries.size() > 1:
		choices.append(["Next", Color8(130, 77, 190), _story_at.bind(mode, entries, (index + 1) % entries.size())])
	choices.append(["Back", Color8(94, 105, 128), Callable()])
	app.push(AskScreen.choose(label, choices, choices.size() - 1, "Co-op stories   %d / %d" % [index + 1, entries.size()]))


func _draw_file(d: MenuDraw, i: int) -> void:
	var on := i == sel
	var f: Dictionary = files[i]
	var all := Rect2(0, 0, 356, 336)
	d.card(all, 26, on)
	d.fill(all.grow(-8), 18, [[0.0, Color8(44, 128, 244)], [1.0, Color8(22, 190, 170)]] if on else [[0.0, Color8(112, 160, 214)], [1.0, Color8(120, 186, 176)]])
	d.fill(Rect2(8, 8, 340, 46), 18, [[0.0, Color(1, 1, 1, 0.34)], [1.0, Color(1, 1, 1, 0.05)]], 0)
	if game == 1 and not DELUXE_READY:
		d.icon("lock", Vector2(178, 150), 84)
		d.text(UiText.t("later"), Vector2(178, 232), 0.52, MenuDraw.WHITE2, 1, 1, 300)
	elif f.used:
		var q := Rect2(26, 70, 304, 172)
		d.soft(q.grow(5), 14, 10, Color(0, 0.08, 0.3, 0.45))
		MenuBack.view(d, q, f.world - 1)
		d.line(q.grow(5), 15, 5, Color.WHITE, Color8(222, 234, 248))
		d.text(UiText.t("mode.world") % f.world, Vector2(328, 38), 0.54, MenuDraw.WHITE2, 2, 1, 240)
		d.plate(Rect2(20, 256, 316, 58), MenuDraw.DARK, 0.5, 16)
		d.icon("im_marioIcon_01", Vector2(52, 285), 34)
		d.text("x%02d" % f.lives, Vector2(80, 285), 0.42, MenuDraw.WHITE2, 0, 1)
		var part := "%d%%" % roundi(f.found / 2.4)
		var tight := MenuDraw.text_w(str(f.stars), 0.42) + MenuDraw.text_w(part, 0.42) > 112.0      # 240 and 100% were one word
		var from := 160.0 if tight else 174.0
		d.icon("im_collectionCoin_01", Vector2(from, 285), 32 if tight else 38)
		d.text(str(f.stars), Vector2(from + (21.0 if tight else 26.0), 285), 0.35 if tight else 0.42, MenuDraw.WHITE2, 0, 1)
		d.text(part, Vector2(324 if tight else 322, 285), 0.35 if tight else 0.42, MenuDraw.GOLD, 2, 1)
	else:
		d.fill(Rect2(26, 70, 304, 172), 14, [[0.0, Color(0, 0.1, 0.3, 0.2)], [1.0, Color(0, 0.1, 0.3, 0.12)]])
		d.line(Rect2(26, 70, 304, 172), 14, 3, Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.3))
		d.text(UiText.t("mode.new"), Vector2(178, 156), 0.95, MenuDraw.GREEN, 1, 1, 290)
	d.text(str(i + 1), Vector2(28, 38), 0.72, MenuDraw.GOLD, 0, 1)


func _choose_game(i: int) -> void:
	if i != game:
		game = i
		_load_files()
		_moved()


func _erase_file() -> void:
	if not files[sel].used or (game == 1 and not DELUXE_READY):
		UiSound.play("no")
		return
	var n := sel
	app.push(AskScreen.ask(UiText.t("menu.erase.sure") % (n + 1), func():
		_say(UiText.t("menu.erased") % (n + 1) if SaveVault.erase_file(GAMES[game], n) else UiText.t("save.write"))
		_load_files()
		_build()))


func _copy_file() -> void:
	if not files[sel].used:
		UiSound.play("no")
		return
	for n in 3:
		if not files[n].used:
			_say(UiText.t("menu.copied") % (n + 1) if SaveVault.copy_file(GAMES[game], sel, n) else UiText.t("save.write"))
			UiSound.play("decide")
			_load_files()
			_build()
			return
	_say(UiText.t("menu.nofree"))
	UiSound.play("no")


# --- Choose a Player ----------------------------------------------------------------------------

## First how many play, then everybody chooses who he is, as in New Super Mario Bros. U Deluxe. What a player chose is really his: his
## controller moves that character (CoreInput.places).
const CHOICES := 4              # players
var own_cameras := false        # two players, each with a picture of his own
var picked: Array[int] = []     # who the players before this one chose: 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad
const NAMES := ["name.mario", "name.luigi", "name.yellow", "name.blue"]
const APART := [0.0, 1.0, 2.2, 3.55]            # places of the figures in a row: the Toads have wide caps

func _build_player() -> void:
	_header = UiText.t("menu.player")
	var ground := MenuDraw.MID1 - 90
	var step := minf(300.0, (V.x - 60.0) / CHOICES)
	for i in range(CHOICES).filter(func(n: int) -> bool: return n != sel) + [sel]:       # the chosen one stands in front
		var on: bool = i == sel
		var many: int = i + 1
		var cx: float = V.x / 2.0 + (i - 1.5) * step
		if on:
			_p(Rect2(cx - 300, 191, 600, 399), 0, "", func(d: MenuDraw): _glow(d, Vector2(300, 180)))
		var big: float = [0.36, 0.33, 0.29, 0.25][i] if on else [0.3, 0.26, 0.23, 0.2][i]
		var gap: float = [0.0, 106.0, 84.0, 68.0][i] if on else [0.0, 82.0, 58.0, 44.0][i]
		var row: float = gap * APART[i]
		var x := func(p: int) -> float: return 200.0 + gap * APART[p] - row / 2.0 - (maxf(0.0, cx + row / 2.0 + 330.0 * big - V.x + 12.0) if on else 0.0)      # nobody stands outside
		_p(Rect2(cx - 200, 200, 400, 380), 0, "char" if on else "", func(d: MenuDraw):
			for p in range(many - 1, -1, -1): _draw_character(d, p, Vector2(x.call(p), ground - 200), big, not on))
		_p(Rect2(cx - step / 2.0, 200, step, 380), 0, "", func(_d: MenuDraw): pass, _accept if on else _hover.bind(i), _hover.bind(i))
		var name: String = UiText.t(["menu.one", "menu.two", "menu.three", "menu.four"][i])
		if on: _p(Rect2(cx - 125, 512, 250, 70), 3, "pop", _draw_plate.bind(name), Callable(), Callable(), "plate%d_%d" % [i, skin])
		else: _p(Rect2(cx - step / 2.0 + 8, 520, step - 16, 56), 3, "", func(d: MenuDraw): d.info(name, Rect2(0, 0, step - 16, 56), 0.5), Callable(), _hover.bind(i))
	if sel > 0:                                # who plays with what, as in the minigames
		_hands(sel + 1)
		var w := _hand_width()
		if sel == 1:                           # one picture for both, or one for each
			var word := UiText.t("menu.cameras.own" if own_cameras else "menu.cameras.one")
			_p(Rect2(V.x / 2.0 + w + 24.0, 580, minf(300.0, V.x / 2.0 - w - 24.0 - M), 46), 3, "", func(d: MenuDraw):
				d.pill(word, Color8(120, 70, 200) if own_cameras else Color8(40, 120, 220), Rect2(0, 0, minf(300.0, V.x / 2.0 - w - 24.0 - M), 46), 0.42, true), _turn_cameras).sig = word
		_note(UiText.t("menu.own.info" if sel == 1 and own_cameras else "menu.both.info"))
	_hints = [["sides", "menu.players"], ["updown", "menu.cameras"], ["accept", "ok"]] if sel == 1 else [["sides", "menu.players"], ["accept", "ok"]]


func _hand_width() -> float: return minf(290.0, (V.x - 2 * M - 30.0) / 4.0)

func _hands(players: int) -> void:
	var w := _hand_width()
	for p in players:
		_p(Rect2(V.x / 2.0 + (p - players / 2.0) * (w + 10.0) + 5.0, 590, w, 44), 2, "", _draw_hand.bind(p, players, w)).live = true


## So many play, as chosen on the page before.
func crew() -> int: return _crew
var _crew := 1


## How many can be chosen. One alone is Mario or Luigi, as in the original, or one of the Toads.
func _choice() -> int: return 4 if _crew == 1 else maxi(_crew, 2)


func _build_who() -> void:
	var there := _choice()
	_header = UiText.t("menu.who") if _crew == 1 else UiText.t("menu.who.of") % (picked.size() + 1)
	var ground := MenuDraw.MID1 - 90
	var step := minf(300.0, (V.x - 60.0) / there)
	for i in range(there).filter(func(n: int) -> bool: return n != sel) + [sel]:
		var on: bool = i == sel
		var by := picked.find(i)               # the player who has him already
		var cx: float = V.x / 2.0 + (i - (there - 1) / 2.0) * step
		if on: _p(Rect2(cx - 300, 191, 600, 399), 0, "", func(d: MenuDraw): _glow(d, Vector2(300, 180)))
		_p(Rect2(cx - 200, 200, 400, 380), 0, "char" if on else "", func(d: MenuDraw): _draw_character(d, i, Vector2(200, ground - 200), 0.36 if on else 0.3, not on and by < 0))
		_p(Rect2(cx - step / 2.0, 200, step, 380), 0, "", func(_d: MenuDraw): pass, _accept if on else _hover.bind(i), _hover.bind(i))
		var name := UiText.t(NAMES[i])
		if on: _p(Rect2(cx - 125, 512, 250, 70), 3, "pop", _draw_plate.bind(name), Callable(), Callable(), "plate%d_%d" % [i, skin])
		else: _p(Rect2(cx - step / 2.0 + 8, 520, step - 16, 56), 3, "", func(d: MenuDraw): d.info(name, Rect2(0, 0, step - 16, 56), 0.5), Callable(), _hover.bind(i))
		if by >= 0 or on:
			var p := by if by >= 0 else picked.size()
			_p(Rect2(cx - 40, 193, 80, 46), 4, "tag" if by < 0 else "", func(d: MenuDraw):
				d.bar(Rect2(0, 0, 80, 46), PlayerLook.COLOURS[p] if _crew > 1 else Color8(220, 40, 40))
				d.text("%dP" % (p + 1), Vector2(40, 23), 0.5, MenuDraw.WHITE2 if _crew > 1 else MenuDraw.ORANGE, 1, 1))
	if _crew > 1: _hands(_crew)
	_hints = [["sides", "menu.char"], ["accept", "menu.start" if picked.size() == _crew - 1 else "ok"]]

	if sel < 2: _hints.append(["alt", "opt.clothes"])


func _to_clothes() -> void:
	UiSound.play("decide")
	clothes.who = sel
	clothes.from_who = sel
	_go(S.CLOTHES, 0)


## The next one who is free, from here on.
func _free_from(at: int) -> int:
	for n in _choice():
		if not picked.has((at + n) % _choice()): return (at + n) % _choice()
	return 0


## Number of a player in his colour, and his controller. The one who has none is told to connect one: that is possible at any time.
func _draw_hand(d: MenuDraw, player: int, players: int, w: float) -> void:
	var input := CoreInput.shared()
	var keep := input.party
	input.party = players
	var pad := ConsolesView.device_of(player)
	input.party = keep
	d.plate(Rect2(0, 0, w, 44), MenuDraw.DARK, 0.85, 16)
	d.bar(Rect2(4, 4, 52, 36), PlayerLook.COLOURS[player], 1.0, 12)
	d.text("%dP" % (player + 1), Vector2(30, 22), 0.36, MenuDraw.WHITE2, 1, 1)
	d.text(UiText.t("menu.nopad") if pad == null else UiText.t("menu.keys") if pad.kind == CoreNames.KEYBOARD else pad.name, Vector2(66, 22), 0.32, MenuDraw.GOLD if pad == null else MenuDraw.WHITE2, 0, 1, w - 78)


func _turn_cameras() -> void:
	own_cameras = not own_cameras
	UiSound.play("move")
	_build()


func _glow(d: MenuDraw, at: Vector2) -> void:
	d.soft(Rect2(at - Vector2(130, 130), Vector2(260, 260)), 130, 250, Color(1.0, 0.93, 0.5, 0.5))


func _draw_plate(d: MenuDraw, name: String) -> void:
	d.plate(Rect2(0, 0, 250, 70))
	if skin == 0:
		d.text(name, Vector2(125, 35), 0.62, MenuDraw.GOLD, 1, 1, 230)
	else:
		d.text("%s, %s" % [name, UiText.t("skin." + SKINS[skin])], Vector2(125, 24), 0.44, MenuDraw.WHITE2, 1, 1, 230)
		d.text(UiText.t("later"), Vector2(125, 52), 0.3, MenuDraw.GREY, 1, 1, 230)


func _skins(who: int, cx: float) -> void:
	var top := 385.0 - (4 * 62 + 3 * 10) / 2.0
	_p(Rect2(cx - 20, top - 32, 40, 24), 0, "bob", func(d: MenuDraw): d.triangle(Vector2(20, 12), 14, Vector2.UP, MenuDraw.YELLOW, Color8(80, 50, 0)), _step_skin.bind(-1))
	_p(Rect2(cx - 20, top + 4 * 72 - 2, 40, 24), 0, "bob2", func(d: MenuDraw): d.triangle(Vector2(20, 12), 14, Vector2.DOWN, MenuDraw.YELLOW, Color8(80, 50, 0)), _step_skin.bind(1))
	for i in 4:
		_p(Rect2(cx - 31, top + i * 72, 62, 62), 0, "pop" if i == skin else "", func(d: MenuDraw):
			d.soft(Rect2(0, 3, 62, 62), 14, 12, Color(0, 0, 0, 0.4))
			if i == skin:
				d.chosen(Rect2(-3, -3, 68, 68), 17)
			d.bar(Rect2(2, 2, 58, 58), [Color8(210, 40, 44), Color8(40, 150, 60)][who] if i == 0 else Color8(78, 86, 112), 1.0, 13)
			d.icon(["im_marioIcon_01", "im_luijiIcon_01"][who] if i == 0 else "lock", Vector2(31, 31), 38),
			func(): _set_skin(i), Callable(), "skin%d" % i if i == skin else "")


func _step_skin(d: int) -> void:
	_set_skin(posmod(skin + d, SKINS.size()))


func _set_skin(i: int) -> void:
	if i != skin:
		skin = i
		_moved()


# --- Options ------------------------------------------------------------------------------------

## What most players look for. The rest comes with the last row, More Options, and what does not count now is left out until then.
const FEW := {"video": ["look", "style", "quality", "render", "classic", "layout", "window", "fps"], "audio": ["master", "music", "effects", "menuvol", "mute", "mic"], "game": ["clothes", "lang", "nick", "join", "powers", "rom", "campaign", "cheevo", "wiiu", "discord"]}

func _rows_of(c: int) -> Array[Dictionary]:
	var all := _all_rows(c)
	var few: Array = FEW.get(CATS[c][0], [])
	if few.is_empty(): return all
	var open := UiSettings.num("more") == 1
	var out: Array[Dictionary] = []
	for r in all:
		if open or r.id in few and r.on and (r.id != "layout" or UiSettings.num("graphics") == 0): out.append(r)      # the 3D styles have one picture
	out.append({"id": "more", "label": UiText.t("opt.more"), "words": [UiText.t("opt.more.%d" % int(open))], "value": 0, "on": true, "act": _more, "note": UiText.t("opt.more.help")})
	return out


func _more() -> void:
	UiSettings.put("more", 1 - UiSettings.num("more"))
	row = 0 if UiSettings.num("more") == 1 else _rows_of(cat).size() - 1
	_moved()


## Rows of a category: {id, label, words, value, on, note, act}. `act` is set on rows that open something.
func _all_rows(c: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var add_row := func(id: String, words: Array, on := true, act := Callable(), note := ""):
		out.append({"id": id, "label": UiText.t("opt." + id), "words": words, "value": clampi(UiSettings.num(id), 0, maxi(0, words.size() - 1)) if act.is_null() else 0,
			"on": on, "act": act, "note": UiText.t("opt.%s.help" % id) if note == "" else note})
	var t := func(keys: Array) -> Array: return keys.map(UiText.t)
	var tens := range(11).map(func(n): return "%d / 10" % n)
	match CATS[c][0]:
		"video":
			add_row.call("look", [UiStyles.title(UiStyles.now())], true, func(): app.push(StyleScreen.make()))
			add_row.call("viewkey", t.call(["opt.viewkey.0", "opt.viewkey.1"]))
			var deluxe := UiSettings.num("graphics") == 1
			var only := "" if deluxe else UiText.t("opt.only.3d")                # why these rows are grey
			var own_scenery := deluxe and UiStyles.now() == UiStyles.DELUXE        # the Wii U style has its own
			add_row.call("style", MenuLook.styles().map(MenuLook.title), own_scenery)
			if out[-1].value < out[-1].words.size() and CoreOptions.deluxe_style().contains("="):
				out[-1].words[out[-1].value] = MenuLook.word(CoreOptions.deluxe_style())
			add_row.call("mix", [UiText.t("opt.open")], own_scenery, func(): _go(S.LOOK, 0))
			add_row.call("quality", t.call(["opt.quality.0", "opt.quality.1", "opt.quality.2", "opt.quality.3"]), deluxe, Callable(), only)
			var hybrid := UiStyles.now() == UiStyles.HYBRID
			# One shared Render Resolution choice. In Hybrid the DS screen may be letterboxed or stacked;
			# percentages refer to its actual course picture, and remembered DLSS only affects Deluxe.
			var shares := UiSettings.SHARES.map(UiSettings.share_words)
			if hybrid: shares = UiSettings.SHARES.map(func(p: int): return UiText.t("opt.render.0") if p == 0 else "%d %%" % p)
			add_row.call("render", shares, hybrid or deluxe and CoreOptions.upscale() == 0, Callable(), "" if hybrid else only)
			# Only what this PC can really do. Nothing is said about features the card or the build does not have.
			# The one exception: a card that could, with a newer driver.
			var no_dlss := GfxUpscale.why_not_now()
			if no_dlss == GfxUpscale.WAIT:
				if "NVIDIA" in GfxCard.name(): add_row.call("dlss", [UiText.t("opt.dlss.wait")], false, Callable(), only if only != "" else UiText.t("opt.ready.soon"))
			elif no_dlss == "" or GfxUpscale.worth_telling(no_dlss):
				var why := no_dlss if no_dlss != "" else UiText.t("opt.ready.soon") if GfxReady.waiting() or CoreOptions.upscale() > 0 and GfxUpscale.is_preparing() else GfxUpscale.trouble
				add_row.call("dlss", t.call(["off", "opt.dlss.1", "opt.dlss.2", "opt.dlss.3", "opt.dlss.4"]) if no_dlss == "" else [UiText.t("off")], deluxe and no_dlss == "", Callable(), only if only != "" else why)
			var no_neural := GfxUpscale.neural_why_not() if no_dlss == "" else no_dlss
			if no_neural == "" or no_dlss == "" and GfxUpscale.worth_telling(no_neural):
				add_row.call("neural", t.call(["off", "opt.neural.1", "opt.neural.2", "opt.neural.3"]) if no_neural == "" else [UiText.t("off")], deluxe and CoreOptions.upscale() > 0 and no_neural == "",
					Callable(), only if only != "" else no_neural if no_neural != "" else GfxUpscale.neural_trouble())
			if HdRtx.possible():
				add_row.call("rays", t.call(["off", "opt.rays.1", "opt.rays.2", "opt.rays.3"]), deluxe, Callable(), only if only != "" else UiText.t("opt.ready.soon") if GfxReady.waiting() else "")
			if CoreOptions.hdr() or GfxHdr.on_screen(): add_row.call("hdr", t.call(["off", "on"]), true, Callable(), "" if CoreOptions.hdr() == GfxHdr.started() else UiText.t("opt.hdr.next"))
			if CoreOptions.d3d12() or GfxCard.name().contains("AMD") and not GfxStart.is_small():      # with HDR it is Direct3D 12 anyway
				add_row.call("driver", ["Vulkan", "Direct3D 12"], not CoreOptions.hdr(), Callable(), "" if CoreOptions.hdr() or CoreOptions.d3d12() == GfxStart.uses_d3d12() else UiText.t("opt.hdr.next"))
			add_row.call("dots", t.call(["opt.dots.0", "opt.dots.1"]), deluxe, Callable(), only)
			if UiSettings.classic_looks():
				add_row.call("classic", t.call(["opt.classic.0", "opt.classic.1", "opt.classic.2", "opt.classic.3"]))
				add_row.call("picture", t.call(["opt.picture.0", "opt.picture.1"]), UiSettings.num("layout") in [0, 4])
			elif not deluxe and RenderingServer.get_rendering_device() == null:      # old cards: the row was missing, and players looked for the wide picture (report of 31 Dec)
				add_row.call("picture", [UiText.t("opt.picture.1")], false, Callable(), UiText.t("opt.picture.card"))
			add_row.call("layout", t.call(["opt.layout.one", "opt.layout.stack", "opt.layout.side", "opt.layout.big", "opt.layout.wide"]))
			add_row.call("scale", t.call(["opt.scale.pixel", "opt.scale.fill", "opt.scale.smooth"]))
			add_row.call("window", t.call(["opt.window.full", "opt.window.border", "opt.window.window"]))
			add_row.call("size", UiSettings.SIZES.map(func(s: Vector2i): return "%d x %d" % [s.x, s.y]), UiSettings.num("window") == 2)
			add_row.call("fps", UiSettings.FPS.map(func(f: int): return UiText.t("opt.fps.monitor") if f < 0 else (UiText.t("opt.fps.max") if f == 0 else UiText.t("opt.fps.n") % f)))
			add_row.call("vsync", t.call(["on", "off"]))
			add_row.call("showfps", t.call(["off", "on"]))
			if DisplayServer.get_screen_count() > 1:
				add_row.call("monitor", range(1, DisplayServer.get_screen_count() + 1).map(str))
		"audio":
			add_row.call("master", tens)
			add_row.call("music", tens, UiSettings.SPLIT_SOUND, Callable(), "" if UiSettings.SPLIT_SOUND else UiText.t("opt.split.later"))
			add_row.call("effects", tens, UiSettings.SPLIT_SOUND, Callable(), "" if UiSettings.SPLIT_SOUND else UiText.t("opt.split.later"))
			add_row.call("menuvol", tens)
			add_row.call("dssound", t.call(["opt.dssound.0", "opt.dssound.1", "opt.dssound.2"]), CoreDsOptions.can_change())
			add_row.call("mute", t.call(["opt.mute.play", "opt.mute.quiet"]))
			add_row.call("mic", t.call(["off", "on"]))
			var mic_on := UiSettings.num("mic") == 1
			add_row.call("micdev", Array(CoreMic.shared().names()).map(func(n: String) -> String: return UiText.t("opt.mic.default") if n == "Default" else n), mic_on)
			add_row.call("micgain", tens, mic_on)
			add_row.call("mictest", [UiText.t("opt.mic.try")], mic_on, func(): CoreMic.shared().testing = 0.0 if CoreMic.shared().testing > 0.0 else 20.0)
			if not from_game:
				add_row.call("soundtest", [UiText.t("opt.open")], true, func(): _go(S.SOUND, 0))
		"controls":
			add_row.call("remap", [UiText.t("opt.open")], true, func(): controls_page.show_tab(0); _go(S.REMAP, 0))
			if state != S.REMAP:
				return out          # everything else is on that page
			add_row.call("dsbuttons", t.call(["opt.dsbuttons.0", "opt.dsbuttons.1"]), CoreDsOptions.can_change())
			add_row.call("confirm", t.call(["opt.auto", "opt.confirm.bottom", "opt.confirm.right"]))
			add_row.call("pics", t.call(["opt.auto", "opt.pics.xbox", "opt.pics.nintendo", "opt.pics.playstation", "opt.pics.keys"]))
			add_row.call("pointer", tens)
			var game_there := CoreNative.available()
			add_row.call("response", t.call(["opt.response.0", "opt.response.1", "opt.response.2", "opt.response.3"]), game_there, Callable(), "" if game_there else UiText.t("opt.missing"))
			var low := FileAccess.file_exists(CoreNative.file_path("nsmb_gfx.windows.x86_64.dll"))
			add_row.call("lowdelay", t.call(["off", "on", "opt.lowdelay.boost"]), low, Callable(), "" if low else UiText.t("opt.missing"))
			add_row.call("late", t.call(["off", "on"]), UiSettings.num("vsync") == 0)
			add_row.call("adapter", t.call(["on", "off"]))
		"game":
			add_row.call("clothes", [UiText.t("opt.open")], true, func(): _go(S.CLOTHES, 0))
			add_row.call("wall", t.call(["opt.wall.paper", "opt.wall.black", "opt.wall.scene"]))
			add_row.call("hudsize", t.call(["opt.hudsize.0", "opt.hudsize.1", "opt.hudsize.2"]))
			add_row.call("hudshow", t.call(["opt.hudshow.0", "opt.hudshow.1", "opt.hudshow.2"]))
			add_row.call("hudmove", [UiText.t("opt.open")], HudMoveScreen.can(), func(): app.push(HudMoveScreen.new()))
			add_row.call("split", t.call(["opt.split.side", "opt.split.over"]))
			add_row.call("touch", t.call(["opt.touch.auto", "opt.touch.even", "opt.touch.stack", "opt.touch.big"]))
			add_row.call("join", t.call(["join.0", "join.1", "join.2"]))
			add_row.call("powers", t.call(["off", "on"]))
			add_row.call("boot", t.call(["opt.boot.title", "opt.boot.last"]))
			add_row.call("lang", t.call(["opt.lang.auto", "opt.lang.en", "opt.lang.zh", "opt.lang.es"]))
			add_row.call("nick", [UiSettings.values.nick if UiSettings.values.nick != "" else UiText.t("none")], true, func(): app.push(NameScreen.make()))
			add_row.call("nametags", t.call(["off", "on"]))
			add_row.call("cheevo", [UiText.t("on" if app.cheevos.on else "off")], true, func(): app.push(CheevoScreen.make(app.cheevos)))
			add_row.call("rom", [UiText.t("change")], true, _change_rom)
			add_row.call("campaign", [UiText.t("opt.open")], true, _campaign_guide)
			if CampaignPack.staged():
				out[-1].label = UiText.t("opt.campaign.update")
				out[-1].note = UiText.t("opt.campaign.update.help")
			add_row.call("wiiu", [UiText.t("opt.wii.no" if WiiUFiles.root() == "" else "opt.wii.yes")], true, _choose_wiiu)
			add_row.call("wii", [UiText.t("opt.wii.yes" if PortWiiAssets.available() else "opt.wii.no")], true, _choose_wii)
			add_row.call("newver", t.call(["off", "on"]))
			if DiscordStatus.can(): add_row.call("discord", t.call(["off", "on"]))
		"cheats":
			for k: String in UiSettings.CHEATS: add_row.call(k, t.call(["off", "on"]), app.online_with == null)
		"save":
			var b := SaveVault.load_save(GAMES[game])
			add_row.call("which", t.call(["mode.vanilla", "mode.deluxe", "mode.newer_ds"] if CampaignPack.staged() else ["mode.vanilla", "mode.deluxe"]))
			out[0].value = game
			add_row.call("export", [UiText.t("save.go")], not SaveVault.is_blank(b), _export)
			var alone: bool = app.online_with == null         # the save data rests during an online game
			add_row.call("import", [UiText.t("save.go")], alone, _import)
			add_row.call("undo", [UiText.t("save.undo.do")], alone and SaveVault.has_undo(GAMES[game]), func(): _sure("save.undo.sure", func(): _changed(SaveVault.undo(GAMES[game]))))
			add_row.call("erase", [UiText.t("save.erase.do")], alone and not SaveVault.is_blank(b), func(): _sure("save.erase.sure", func(): _changed(SaveVault.erase(GAMES[game]))))
			add_row.call("autosave", t.call(["off", "on"]))
	return out


func _build_options() -> void:
	_header = UiText.t("menu.options")
	var rows := _rows_of(cat)
	row = clampi(row, 0, rows.size() - 1)
	_categories(CATS.map(func(c): return [UiText.t("opt." + c[0]), c[1], c[0]]), cat, _choose_cat)
	_list(rows.size(), func(d: MenuDraw, n: int, w: float): _draw_row(d, rows[n], n == row, w), func(n: int, x: float, w: float): _click_row(rows[n], n, x, w),
		func(n: int): return "row%d_%d_%d" % [cat, n, rows[n].value], Callable(), true)
	_note(rows[row].note)
	_hints = [["updown", "menu.setting"], ["sides", "change"], ["tabs", "tabs"]]


## Buttons down the left side, for categories and for devices.
func _categories(list: Array, chosen: int, act: Callable) -> void:
	var step := minf(72.0, 352.0 / list.size())          # never lower than the panel beside them
	var h := minf(58.0, step - 7.0)
	for i in list.size():
		_p(Rect2(M, BAND - 2 + i * step, 300, h), 1, "sel" if i == chosen else "", func(d: MenuDraw): d.button(list[i][0], list[i][1], Rect2(0, 0, 300, h), i == chosen, 0.46, list[i][2]), act.bind(i)).sig = ["cat", i, i == chosen, list[i]]


func _list_x() -> float:
	return M + 340


## The panel with up to six rows on screen.
func _list(count: int, draw: Callable, click: Callable, key: Callable, watch := Callable(), row_moves := false) -> void:
	var x := _list_x()
	var w := V.x - M - x
	var top := _top_row(count)
	_p(Rect2(x, BAND - 8, w, 350), 0, "", func(d: MenuDraw): _draw_panel(d, w, count, top)).sig = ["panel", w, count, top]
	for i in mini(ROWS, count):
		var n := top + i
		var p := _p(Rect2(x + 14, BAND + 4 + i * 56, w - 28, 60), 2, "pop" if n == row else "", func(d: MenuDraw): draw.call(d, n, w - 28), Callable(), func(): _hover(n), key.call(n) if n == row else "")
		p.live = n == row and row_moves
		if watch.is_valid():
			p.watch = watch.bind(n)
		elif n != row:
			p.sig = ["row", cat, n, key.call(n)]
		var left: float = p.r.position.x
		p.act = func(): click.call(n, _last_mouse.x / k - left, w - 28)
	if top > 0:
		_p(Rect2(x + w / 2.0 - 20, BAND - 20, 40, 22), 0, "bob", func(d: MenuDraw): d.triangle(Vector2(20, 11), 12, Vector2.UP, MenuDraw.YELLOW, Color8(80, 50, 0)), _roll.bind(-3))
	if top + ROWS < count:
		_p(Rect2(x + w / 2.0 - 20, BAND + 334, 40, 22), 0, "bob2", func(d: MenuDraw): d.triangle(Vector2(20, 11), 12, Vector2.DOWN, MenuDraw.YELLOW, Color8(80, 50, 0)), _roll.bind(3))


## See-through panel of a list, with a mark that shows which part of it is visible.
func _draw_panel(d: MenuDraw, w: float, count: int, top: int) -> void:
	var r := Rect2(0, 0, w, 350)
	d.soft(Rect2(0, 6, w, 350), 26, 24, Color(0, 0.03, 0.1, 0.4))
	d.fill(r, 26, [[0.0, Color(0.80, 0.92, 1.0, 0.34)], [1.0, Color(0.70, 0.86, 1.0, 0.2)]])
	d.line(r, 26, 2, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.25))
	if count > ROWS:
		var h := 310.0
		d.rrect(Rect2(w - 10, 20, 5, h), 2.5, Color(0, 0.05, 0.2, 0.35))
		d.rrect(Rect2(w - 10, 20 + h * top / count, 5, h * ROWS / count), 2.5, Color(1, 1, 1, 0.9))


## The first row that is seen. With keys and controllers the chosen row stays near the middle. With the mouse the list stands still under the
## pointer, else it ran away as soon as the pointer moved (video of 28 Dec): only the wheel and the two arrows move it.
func _top_row(count: int, seen := ROWS, before := 2) -> int:
	_rows_there = count
	_rows_seen = seen
	_rows_before = before
	if _held < 0: return clampi(row - before, 0, maxi(0, count - seen))
	_held = clampi(_held, 0, maxi(0, count - seen))
	if row < _held or row >= _held + seen: _held = clampi(row - before, 0, maxi(0, count - seen))
	return _held


var _held := -1             # first row, while the mouse is used. -1: it follows the chosen row
var _rows_there := 0
var _rows_seen := ROWS      # of them on the screen, and how many of those before the chosen one: the page of the buttons shows more
var _rows_before := 2


func _roll(by: int) -> void:
	var top := _top_row(_rows_there, _rows_seen, _rows_before)
	var to := clampi(top + by, 0, maxi(0, _rows_there - _rows_seen))
	if to == top: return
	row += to - top                # the line under the pointer
	_held = to
	_moved()


## Help for the chosen row, in the free part of the upper band.
func _note(s: String) -> void:
	var x := maxf(_list_x(), 44 + MenuDraw.text_size(_header, 1.0).x + 40)
	var w := V.x - M - x
	var lines := MenuDraw.lines_of(s, 0.34, w - 44)
	var wide := 0.0
	for l in lines:
		wide = maxf(wide, MenuDraw.text_w(l, 0.34))
	var h := lines.size() * 32.0 + 22.0
	wide += 48.0
	_p(Rect2(V.x - M - wide, 75.0 - h / 2.0, wide, h), 0, "", func(d: MenuDraw):
		d.plate(Rect2(0, 0, wide, h), MenuDraw.DARK, 0.62, 20)
		d.text_box(s, Vector2(24, 11), 0.34, w - 44, 32, MenuDraw.WHITE2, 0))


func _draw_row(d: MenuDraw, r: Dictionary, on: bool, w: float) -> void:
	_row_back(d, on, r.on, w)
	d.text(r.label, Vector2(26, 30), 0.42, MenuDraw.WHITE2 if r.on else MenuDraw.GREY, 0, 1, w - 350)
	var x := w - 26 - 290
	var m := x + 145.0
	var arrows: bool = r.on and r.words.size() > 1
	if arrows:
		var push := 4.0 * maxf(0.0, 1.0 - (now - _sel_at) / 0.12) if on else 0.0
		for s: float in [-1.0, 1.0]:
			d.triangle(Vector2(m + s * (134.0 + (push if s == _turn else 0.0)), 30), 9, Vector2(s, 0), MenuDraw.YELLOW if on else Color(1, 1, 1, 0.75), MenuDraw.LINE)
	elif r.act.is_valid() and r.on:
		d.triangle(Vector2(m + 134.0 + (2.0 * sin(now * 5.0) if on else 0.0), 30), 9, Vector2.RIGHT, MenuDraw.YELLOW if on else Color(1, 1, 1, 0.75), MenuDraw.LINE)
	var cols: Array = (MenuDraw.GOLD if on else MenuDraw.WHITE2) if r.on else MenuDraw.GREY
	if r.get("id", "") == "mictest" and CoreMic.shared().is_open:      # how loud it is now, green when it counts as blowing
		var b := CoreMic.shared().breath
		var q := Rect2(m - 104, 20, 208, 20)
		d.rrect(q.grow(2), 8, MenuDraw.LINE)
		d.fill(q, 7, [[0.0, Color8(56, 66, 100)], [1.0, Color8(74, 86, 124)]])
		if b.peak > 2:
			d.fill(Rect2(q.position, Vector2(maxf(14.0, q.size.x * b.peak / 127.0), 20)), 7, [[0.0, Color8(170, 250, 120)], [1.0, Color8(40, 170, 50)]] if b.level > 0 else [[0.0, Color8(255, 246, 130)], [1.0, Color8(255, 176, 10)]])
	elif r.get("id", "") in LEVELS:
		for i in 10:
			var q := Rect2(m - 104 + i * 17.5, 19, 13, 22)
			d.rrect(q.grow(1.5), 5, MenuDraw.LINE)
			if i < r.value and r.on:
				d.fill(q, 4, [[0.0, Color8(255, 246, 130)], [1.0, Color8(255, 176, 10)]] if on else [[0.0, Color.WHITE], [1.0, Color8(196, 210, 236)]])
			else:
				d.fill(q, 4, [[0.0, Color8(56, 66, 100)], [1.0, Color8(74, 86, 124)]])
		d.text(str(r.value), Vector2(m + 100, 30), 0.38, cols, 1, 1)
	else:
		d.text(r.words[r.value], Vector2(m, 30), 0.4, cols, 1, 1, 234)


const LEVELS := ["master", "music", "effects", "menuvol", "pointer", "micgain"]        # settings with a level from 0 to 10
var _turn := 1.0            # last direction a value was changed in


func _row_back(d: MenuDraw, on: bool, enabled: bool, w: float) -> void:
	if on:
		d.chosen(Rect2(0, 0, w, 60), 22)
	d.plate(Rect2(4, 4, w - 8, 52), Color8(26, 44, 96) if enabled else Color8(58, 64, 84), 0.94 if on else 0.8, 19)


func _click_row(r: Dictionary, n: int, x: float, w: float) -> void:
	_held = _top_row(_rows_there, _rows_seen, _rows_before)
	row = n
	if r.act.is_valid() or r.words.size() < 2:
		_use_row(r, 0)
	elif x > w - 330:
		_use_row(r, -1 if x < w - 26 - 145 else 1)


## dir 0: accept.
func _use_row(r: Dictionary, dir: int) -> void:
	if not r.on:
		UiSound.play("no")
		_say(r.note)
		return
	if r.act.is_valid():
		if dir == 0:
			_press_at = now
			UiSound.play("decide")
			r.act.call()
		return
	if r.words.size() < 2:
		return
	_turn = -1.0 if dir < 0 else 1.0
	var v := posmod(r.value + (dir if dir != 0 else 1), r.words.size())
	if r.id in LEVELS:       # these stop at the ends
		v = clampi(r.value + (dir if dir != 0 else 1), 0, 10)
	if v == r.value:
		UiSound.play("no")
		return
	if r.id == "join" and v == OpenPlay.ANYONE and UiSettings.num("met") == 0:      # said once, before strangers can come
		OpenPlay.ask_first(app, func() -> void: UiSettings.put("join", v); _moved())
		return
	if r.id == "which":
		game = v
		_load_files()
	else:
		UiSettings.put(r.id, v)
	_moved()


func _choose_cat(c: int) -> void:
	if state == S.OPTIONS and c != cat:
		cat = c
		row = 0
		_moved()


func _campaign_guide() -> void:
	var info := UiText.t("opt.campaign.update.help" if CampaignPack.staged() else "campaign.guide")
	var prompt := AskScreen.choose(info, [
		[UiText.t("campaign.choose"), Color8(70, 170, 52), func(): app.pick_file("campaign", app.add_campaign)],
		[UiText.t("back"), Color8(40, 120, 220), Callable()]], 1, "Newer DS Beta")
	prompt.first = 0
	app.push(prompt)


func _change_rom() -> void:
	app.push(AskScreen.ask(UiText.t("opt.rom.sure"), func():
		var s := FirstStart.new()
		s.can_leave = true
		app.push(s)))


func _choose_wiiu() -> void:
	var now_root := WiiUFiles.root()
	if now_root == "":
		app.push(AskScreen.choose(UiText.t("opt.wiiu.help"), [[UiText.t("wiiu.folder"), Color8(70, 180, 40), func(): app.pick_file("wii", take_wiiu)],
			[UiText.t("wiiu.zip"), Color8(40, 120, 220), func(): app.pick_file("zip", take_wiiu)],
			[UiText.t("back"), Color8(90, 90, 100), Callable()]], 0, UiText.t("opt.wiiu")))
		return
	app.push(AskScreen.choose(_wiiu_words(WiiUFiles.check(now_root)), [[UiText.t("ok"), Color8(70, 180, 40), Callable()],
		[UiText.t("wiiu.other"), Color8(40, 120, 220), func(): app.pick_file("wii", take_wiiu)],
		[UiText.t("wiiu.stop"), Color8(210, 50, 45), func(): WiiUFiles.forget(); _build(); _say(UiText.t("wiiu.stopped"))]], 0, UiText.t("opt.wiiu")))


## A chosen folder or zip: copies what is needed while a screen shows how far it is, then says what was found.
func take_wiiu(path: String) -> void:
	if path == "": return
	WiiUFiles.start(path)
	app.push(WiiUImport.new(_wiiu_done))


func _wiiu_done(r: Dictionary) -> void:
	var fine: bool = r.get("key", "none") in ["", "some"]
	UiSound.play("decide" if fine else "no")
	_build()
	app.push(AskScreen.choose(r.get("text", ""), [[UiText.t("ok"), Color8(70, 180, 40), Callable()]], 0, UiText.t("wiiu.found" if fine else "wiiu.not_found")))


func _wiiu_words(r: Dictionary) -> String:
	if r.key in ["none", "locked"]:
		return UiText.t("wiiu." + r.key)
	var s := UiText.t("wiiu.count") % [r.ready, r.all]
	if r.key == "some":
		s += "\n" + UiText.t("wiiu.some")
	return s + "\n" + UiText.t("wiiu.when")


func _choose_wii() -> void:
	app.pick_file("wii", func(path: String):
		var root := WiiFiles.find(path)
		if root == "":
			app.push(AskScreen.tell(UiText.t("opt.wii.bad")))
			return
		WiiFiles.use(root)
		_build()
		_say(UiText.t("opt.wii.done")))


func _export() -> void:
	app.pick_file("save_out", func(path: String): _say(UiText.t(SaveVault.export_to(GAMES[game], path))))


func _import() -> void:
	app.pick_file("save_in", import_path)


func import_path(path: String) -> void:
	_sure("save.import.sure", func(): _changed(SaveVault.import_from(GAMES[game], path)))


func _running() -> bool:
	return app.game_running() and app.mode_now == GAMES[game]


func _sure(key: String, yes: Callable) -> void:
	var text := UiText.t(key) % UiText.t("mode." + GAMES[game])
	if _running():
		text += "\n" + UiText.t("save.restart")
	app.push(AskScreen.ask(text, yes))


func _changed(key: String) -> void:
	_load_files()
	_build()
	# While the game runs, its own copy of the save would win. So it starts again with the new one.
	if _running() and key in ["save.imported", "save.erased", "save.undone"]:
		app.restart_game()
	app.toast(UiText.t(key))


# --- Sound Test ---------------------------------------------------------------------------------

var _song_list: Array[String] = []


func _songs() -> Array[String]:
	if _song_list.is_empty() and PortSound.ensure_loaded():
		for n in PortSound._seq_names:
			if String(n).begins_with("BGM_"):
				_song_list.append(n)
		_song_list.sort()
	return _song_list


func _build_sound() -> void:
	_header = UiText.t("menu.sound")
	var songs := _songs()
	row = clampi(row, 0, maxi(0, songs.size() - 1))
	_categories(CATS.map(func(c): return [UiText.t("opt." + c[0]), c[1], c[0]]), 1, _choose_cat)
	_list(songs.size(), func(d: MenuDraw, n: int, w: float): _draw_row(d, {"label": songs[n].substr(4).capitalize(), "words": [UiText.t("menu.playing") if songs[n] == _playing else UiText.t("menu.play")],
		"value": 0, "on": true, "act": back}, n == row, w), func(n: int, _x: float, _w: float):
		row = n
		_play_song(),
		func(n: int): return "song%d_%s" % [n, _playing])
	_hints = [["updown", "menu.song"], ["accept", "menu.play"]]


func _play_song() -> void:
	var songs := _songs()
	if songs.is_empty():
		return
	if _playing == songs[row]:
		_stop_song()
	else:
		_playing = songs[row]
		if DisplayServer.get_name() != "headless":
			if _snd == null:
				UiSound.wait()               # both work with the same tables
				_snd = PortSound.new()
				_snd.process_mode = Node.PROCESS_MODE_ALWAYS
				add_child(_snd)
			_snd.play_bgm(_playing)
	_build()


func _stop_song() -> void:
	if _snd:
		_snd.stop_bgm(false)
	_playing = ""


# --- Input --------------------------------------------------------------------------------------

func grab(e: InputEvent) -> bool:
	if state == S.ONLINE and online.grab(e):
		return true
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_V and e.is_command_or_control_pressed() and not from_game:
		return online.quick()          # an invitation from a friend, on any page
	return state == S.REMAP and controls_page.grab(e)


func _go(s: int, new_sel := -1) -> void:
	_press_at = now
	if new_sel >= 0:
		sel = new_sel
		row = new_sel
	_show(s)


func _hover(i: int) -> void:
	if state in [S.OPTIONS, S.REMAP, S.SOUND, S.LOOK, S.CLOTHES]:
		_held = _top_row(_rows_there, _rows_seen, _rows_before)
		if i != row:
			row = i
			_moved()
	elif i != sel:
		sel = i
		_moved()


func _accept() -> void:
	_press_at = now
	match state:
		S.GAME:
			UiSound.play("decide")
			match sel:
				0: _go(S.FILES, file)
				1: app.quick_play()
				2: _go(S.WITH, 0)
				3: _go(S.MINI, 0)
				4:
					cat = 0
					_go(S.OPTIONS, 0)
		S.MINI:
			UiSound.play("decide")
			app.start_minigames(sel + 1)
		S.WITH:
			UiSound.play("decide")
			match sel:
				0:
					online.open()
					_go(S.ONLINE, 0)
				1: app.start_versus()
				2:
					var key := "newer_who" if game == 2 else "who"
					if UiSettings.num(key) < 2: UiSettings.put(key, 2)
					_go(S.FILES, file)
				3: _go(S.MINI, 1)
		S.FILES:
			if game == 1 and not DELUXE_READY:
				UiSound.play("no")
				_say(UiText.t("mode.deluxe.info"))
				return
			UiSound.play("decide")
			file = sel
			_go(S.PLAYER)
		S.PLAYER:
			UiSound.play("decide")
			_crew = sel + 1
			picked.clear()
			var last := UiSettings.num("newer_crew" if game == 2 else "crew")      # who the first one was the last time
			_go(S.WHO, mini(last, _choice() - 1))
		S.WHO:
			if picked.has(sel):
				UiSound.play("no")
				return
			UiSound.play("decide")
			picked.append(sel)
			if picked.size() < _crew:
				sel = _free_from(0)
				_build()
				return
			UiSettings.put("newer_crew" if game == 2 else "crew", picked[0])
			var places: Array[int] = []
			if _crew > 1: places.assign(picked)
			app.start_file(GAMES[game], file, [0, 1, CorePlayer.TOADS, CorePlayer.TOADS + 1][picked[0]] if _crew == 1 else CorePlayer.OWN_CAMERAS if _crew == 2 and own_cameras else _crew, places)


func nav(a: StringName, _repeat := false) -> void:
	_held = -1
	var step := {&"left": -1, &"up": -1, &"right": 1, &"down": 1}
	var side := a in [&"left", &"right"]
	if a == &"back":
		back()
		return
	match state:
		S.TITLE:
			if a == &"accept":
				UiSound.play("decide")
				_go(S.GAME, 0)
		S.GAME:
			if step.has(a) and not side:
				sel = posmod(sel + step[a], MODES.size())
				_moved()
			elif a == &"accept":
				_accept()
		S.MINI, S.WITH:
			if step.has(a) and not side:
				sel = posmod(sel + step[a], 4)
				_moved()
			elif a == &"accept":
				_accept()
		S.FILES:
			if a == &"down" and DirAccess.dir_exists_absolute(StoryProgress.directory(GAMES[game])):
				_stories()
			elif side:
				sel = posmod(sel + step[a], 3)
				_moved()
			elif a in [&"tab_prev", &"tab_next"]:
				_choose_game(posmod(game + (-1 if a == &"tab_prev" else 1), 3 if CampaignPack.staged() else 2))
			elif a == &"accept":
				_accept()
			elif a == &"alt":
				_erase_file()
			elif a == &"alt2":
				_copy_file()
		S.PLAYER:
			if side:
				sel = posmod(sel + step[a], CHOICES)
				_moved()
			elif step.has(a):
				if sel == 1: _turn_cameras()
			elif a == &"accept":
				_accept()
		S.WHO:
			if side:
				sel = posmod(sel + step[a], _choice())
				_moved()
			elif a == &"accept":
				_accept()
			elif a == &"alt" and sel < 2: _to_clothes()
		S.ONLINE:
			online.nav(a)
		S.LOOK:
			look.nav(a)
		S.CLOTHES:
			clothes.nav(a)
		S.OPTIONS:
			var rows := _rows_of(cat)
			if side:
				_use_row(rows[row], step[a])
			elif step.has(a):
				row = posmod(row + step[a], rows.size())
				_moved()
			elif a in [&"tab_prev", &"tab_next"]:
				_choose_cat(posmod(cat + (1 if a == &"tab_next" else -1), CATS.size()))
			elif a == &"accept":
				_use_row(rows[row], 0)
		S.REMAP:
			controls_page.nav(a)
		S.SOUND:
			if step.has(a) and not side:
				row = posmod(row + step[a], maxi(1, _songs().size()))
				_moved()
			elif a == &"accept":
				_play_song()


func back() -> void:
	if state != S.TITLE:
		UiSound.play("back")
	if state == root:
		app.pop()
		return
	match state:
		S.TITLE: app.push(AskScreen.ask(UiText.t("menu.quit.sure"), app.quit))
		S.GAME: _go(S.TITLE)
		S.FILES: _go(S.GAME, 0)
		S.MINI: _go(S.GAME, 3)
		S.WITH: _go(S.GAME, 2)
		S.PLAYER: _go(S.FILES, file)
		S.WHO:
			if picked.is_empty(): _go(S.PLAYER)
			else:
				sel = picked.pop_back()
				_build()
		S.ONLINE:
			online.back()
		S.LOOK:
			UiSettings.save_file()
			cat = 0
			_go(S.OPTIONS, 2)
		S.CLOTHES when clothes.from_who >= 0:
			UiSettings.save_file()
			var again := clothes.from_who
			clothes.from_who = -1
			_go(S.WHO, again)
		S.CLOTHES:
			UiSettings.save_file()
			cat = 3
			_go(S.OPTIONS, maxi(0, _rows_of(3).find_custom(func(r: Dictionary) -> bool: return r.id == "clothes")))
		S.OPTIONS:
			if not UiSettings.save_file():
				app.toast(UiText.t("save.write"))
			if from_game and root < 0:
				app.pop()
			else:
				_go(S.GAME, 4)
		S.REMAP:
			if controls_page.back():
				return
			if from_game and root < 0 and cat != 2:
				app.pop()
			else:
				cat = 2
				_go(S.OPTIONS, 0)
		S.SOUND:
			_stop_song()
			cat = 1
			_go(S.OPTIONS, 4)


func _say(text: String) -> void:
	_say_text = text
	app.toast(text)


func piece_at(px: Vector2) -> Dictionary:
	var at := px / k
	for i in range(pieces.size() - 1, -1, -1):
		if (pieces[i].r as Rect2).has_point(at) and ((pieces[i].act as Callable).is_valid() or (pieces[i].hover as Callable).is_valid()):
			return pieces[i]
	return {}


func mouse_move(px: Vector2) -> void:
	if px.is_equal_approx(_last_mouse):
		return
	_last_mouse = px
	var p := piece_at(px)
	if not p.is_empty() and (p.hover as Callable).is_valid():
		p.hover.call()


func mouse_down(px: Vector2) -> void:
	_last_mouse = px
	var p := piece_at(px)
	if not p.is_empty() and (p.act as Callable).is_valid():
		p.act.call()


func mouse_wheel(d: int) -> void:
	if (state in [S.OPTIONS, S.SOUND] or (state == S.REMAP and controls_page.tab != MenuControls.Tab.PLAYERS)) and _rows_there > _rows_seen: _roll(d)
	elif state in [S.OPTIONS, S.REMAP, S.SOUND, S.LOOK, S.CLOTHES, S.GAME]:
		nav(&"down" if d > 0 else &"up")


func _process(delta: float) -> void:
	super(delta)
	online.poll()
	if state == S.OPTIONS and CATS[cat][0] == "audio":
		CoreMic.shared().step(delta, false, UiSettings.values.micname, UiSettings.num("micgain"))
	elif CoreMic.shared().testing > 0.0 or (CoreMic.shared().is_open and app.view.game == null):
		CoreMic.shared().testing = 0.0
		CoreMic.shared().close()
	if state == S.REMAP:
		controls_page.animate(delta)
