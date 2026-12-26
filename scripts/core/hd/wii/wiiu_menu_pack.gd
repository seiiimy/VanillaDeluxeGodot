extends RefCounted
## Makes the small pack the Wii U style of the menus needs (menu_skin_wiiu.gd), once, while the player's files are read: pictures out
## of the layout archives and two of the game's fonts, as they are. It stays in the player's own folder.
##
##   make(read, folder)      read: function (path below content/) -> bytes, empty when it is not there

const Packs := preload("packs.gd")
const Gx2 := preload("gx2_texture.gd")
const Layout := preload("wiiu_layout.gd")

const INFO := "menu.json"
const VERSION := 1
## archive -> pictures, under the names menu_skin_wiiu.gd uses
const PICTURES := {
	"Common/layout/Common.szs": {"button": "KumoFrameBtn40MLR_00^t", "button_shade": "KumoFrameBtn40MSLR_00^s", "card_top": "KumoBtn70LT_00^t", "card_low": "KumoBtn70LU_00^t",
		"card_shade": "BtnShadow70LT_00^s", "cursor": "Cursol_01^k", "window_top": "WinFrameT_01^t", "window_low": "WinFrameU_01^t", "window_dot": "WinFrameDot_00^t", "window_shade": "WinShadow_00^t",
		"head": "CmnIndexBaseT_00^t", "foot": "CmnIndexBaseU_00^t", "guide_left": "GuideBase_00^f", "arrow": "ArrowBtn_00^q",
		"file1": "FileNum_00^q", "file2": "FileNum_01^q", "file3": "FileNum_02^q",
		"im_marioIcon_01": "MarioIcon_80x80^l", "im_luijiIcon_01": "LuijiIcon_80x80^l", "im_star_02": "Star_00^l", "im_kinoko_02": "Kinoko_00^l", "im_fireFlower_02": "FireFlower_00^l",
		"im_mameKinoko_02": "MameKinoko_00^l", "im_propeller_02": "Propeller_00^l", "im_iceFlower_02": "IceFlower_00^l", "im_acorn_02": "NutKinoko_00^l", "im_coin_01": "Coin40x40^q", "im_collectionCoin_01": "StarCoin_40x40^l",
		"key_a": "DRCAbtnIcon_00^q", "key_b": "DRCBbtnIcon_00^q", "key_x": "DRCXbtnIcon_00^q", "key_y": "DRCYbtnIcon_00^q", "im_timer_00": "TimerIcon_34x34^t", "hud_bar": "GuideBtnBaseOff_00^l"},
	"Common/layout/Game.szs": {"hud_face0": "MarioIcon_48x48^q", "hud_face1": "LuijiIcon_48x48^l", "hud_star_off": "StarCoinBase_64x64^t", "hud_coin": "Coin40x40^l", "hud_clock": "TimerIcon_34x34^k"},
	"Common/layout/Title.szs": {"logo": "wiiMario_Title_logo_00^l", "field": "NoharaBG_00^o"}}
const FONTS := {"text": "US/font/redpro_MessageFontOutline_42.szs", "title": "US/font/redpro_MarioFontOutline_86.szs", "number": "US/font/redpro_MarioNumberFont.szs"}
## Only the display during the game needs these: without them it looks as before, and the menus still come from the game
const EXTRA := ["Common/layout/Game.szs", "US/font/redpro_MarioNumberFont.szs"]
const FIRST := 32
const LAST := 255


static func make(read: Callable, folder: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	var info := {"version": VERSION, "fonts": {}}
	for archive: String in PICTURES:
		var d: PackedByteArray = read.call(archive)
		if d.is_empty():
			if archive in EXTRA: continue
			return false
		var files := Packs.files(Packs.unpack(d))
		for n: String in PICTURES[archive]:
			var img := Layout.decode(files.get("lyt_root/timg/%s.bflim" % PICTURES[archive][n], PackedByteArray()))
			if img == null and n == "im_acorn_02": continue          # newer than the rest: ours takes its place
			if img == null: return false
			img.fix_alpha_edges()
			if img.save_png(folder.path_join(n + ".png")) != OK: return false
	for n: String in FONTS:
		var d: PackedByteArray = read.call(FONTS[n])
		if d.is_empty():
			if FONTS[n] in EXTRA: continue
			return false
		var f := _font(Packs.unpack(d))
		if f.is_empty() or (f.image as Image).save_png(folder.path_join("font_%s.png" % n)) != OK: return false
		f.erase("image")
		info.fonts[n] = f
	var out := FileAccess.open(folder.path_join(INFO), FileAccess.WRITE)
	return out != null and out.store_string(JSON.stringify(info))


static func _u16(d: PackedByteArray, o: int) -> int: return d[o] << 8 | d[o + 1]
static func _u32(d: PackedByteArray, o: int) -> int: return d[o] << 24 | d[o + 1] << 16 | d[o + 2] << 8 | d[o + 3]


## The first sheet of a font (.bffnt) with the places and widths of the Latin letters.
static func _font(d: PackedByteArray) -> Dictionary:
	if d.size() < 64: return {}
	if d.slice(0, 4).get_string_from_ascii() == "SARC":
		var inside := Packs.files(d)
		if inside.is_empty(): return {}
		d = inside.values()[0]
	if d.slice(0, 4).get_string_from_ascii() != "FFNT": return {}
	var map := {}; var wide := {}; var sheet := {}
	var p := _u16(d, 6)
	while p + 8 <= d.size():
		var size := _u32(d, p + 4)
		match d.slice(p, p + 4).get_string_from_ascii():
			"TGLP":
				sheet = {"cell": [d[p + 8], d[p + 9]], "base": _u16(d, p + 16), "kind": _u16(d, p + 18), "cols": _u16(d, p + 20), "rows": _u16(d, p + 22), "w": _u16(d, p + 24), "h": _u16(d, p + 26), "at": _u32(d, p + 28)}
			"CWDH":
				var first := _u16(d, p + 8)
				for i in mini(_u16(d, p + 10) - first + 1, 400): wide[first + i] = [d[p + 16 + i * 3] - (256 if d[p + 16 + i * 3] > 127 else 0), d[p + 18 + i * 3]]
			"CMAP":
				var from := _u16(d, p + 8); var to := _u16(d, p + 10); var how := _u16(d, p + 12)
				if from <= LAST:
					if how == 0:
						for c in range(from, mini(to, LAST) + 1): map[c] = _u16(d, p + 20) + c - from
					elif how == 1:
						for c in range(from, mini(to, LAST) + 1):
							var g := _u16(d, p + 20 + (c - from) * 2)
							if g != 0xffff: map[c] = g
					elif how == 2:
						for k in _u16(d, p + 20):
							var c := _u16(d, p + 22 + k * 4)
							if c <= LAST: map[c] = _u16(d, p + 24 + k * 4)
		if size < 8: break
		p += size
	if sheet.is_empty() or map.is_empty(): return {}
	var img: Image
	if sheet.kind == 0xc:                 # one value for both: up to the middle it is the black edge, above it the letter
		img = Gx2.decode(d, sheet.at, sheet.w, sheet.h, sheet.w / 4, 0x34, 4, 0, PackedByteArray([0, 0, 0, 0]))
		if img == null: return {}
		img.convert(Image.FORMAT_RGBA8)
		var px := img.get_data()
		for i in range(0, px.size(), 4):
			var v := px[i]
			var ink := maxi(v - 128, 0) * 2
			px[i] = ink; px[i + 1] = ink; px[i + 2] = ink; px[i + 3] = mini(v * 2, 255)
		img = Image.create_from_data(sheet.w, sheet.h, false, Image.FORMAT_RGBA8, px)
	else: img = Gx2.decode(d, sheet.at, sheet.w, sheet.h, sheet.w, 0x1a, 4, 0)
	if img == null: return {}
	img.flip_y()                           # sheets of letters are stored upside down
	var letters := {}
	var per: int = sheet.cols * sheet.rows
	for c: int in map:
		if c < FIRST or map[c] >= per: continue
		var w: Array = wide.get(map[c], [0, sheet.cell[0]])
		letters[str(c)] = [map[c] % int(sheet.cols), map[c] / int(sheet.cols), w[0], w[1]]
	# Height of a capital letter without its edge: from the brightness, the edge is black
	var cap := [999, 0]
	var at: Array = letters.get(str("H".unicode_at(0)), letters.values()[0])
	for y in sheet.cell[1]:
		for x in sheet.cell[0]:
			var q := img.get_pixel(at[0] * (sheet.cell[0] + 1) + x + 1, at[1] * (sheet.cell[1] + 1) + y + 1)
			if q.a > 0.5 and q.r > 0.5: cap = [mini(cap[0], y), maxi(cap[1], y)]
	return {"image": img, "cell": sheet.cell, "size": [sheet.w, sheet.h], "letters": letters, "cap": cap}
