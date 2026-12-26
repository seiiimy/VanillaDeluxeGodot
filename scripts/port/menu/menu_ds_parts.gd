class_name MenuDsParts
## Pictures of the DS game itself, for what a page of the PC version or the one wide screen has to show: its coin, its clock, its
## numbers, the faces, the ring with the item, the Star Coins, "W 1-1". Put together from the player's ROM with the same lists of
## sprites the game uses for its lower screen (core/game/src/ov054), so every dot is the original one.
##
##   image("coin")                          the picture, one pixel for each dot of the DS
##   put(d, "coin", at, p)                  draws it. at: screen pixels of its middle point on the DS, p: screen pixels for a dot
##   number(d, 399, 3, at, p)               the white numbers of the upper screen

const UP := "/uiStudio/UI_O_1P_game_in_u_ncg.bin"
const LOW := "/uiStudio/UI_O_1P_game_in_d_ncg.bin"
const COLOURS := "/uiStudio/UI_O_1P_game_in_o_ud_ncl.bin"
const BACK := ["/uiStudio/d_2d_UI_O_1P_game_in_b_d_ncg.bin", "/uiStudio/d_2d_UI_O_1P_game_in_b_d_ncl.bin"]
const COURSES := ["/uiStudio/d_2d_UI_O_1P_coursemap_d_nsc.bin", "/uiStudio/d_2d_UI_O_1P_coursemap_obake_d_nsc.bin", "/uiStudio/d_2d_UI_O_1P_coursemap_boss_d_nsc.bin"]
const COURSE := Rect2i(16, 60, 224, 30)      # the road with the castle at its end, on the lower screen
const ROAD := [20.0, 212.0]                  # where it begins, and its length: 212 dots for a whole course (sub_screen_panel.cpp)

## A sprite in the lists of the game: two words, [place and shape, tile and colours]. The first one lies on top.
const SPRITES := {
	"head0": [[0x41e000f4, 0x7076], [0x01f080f4, 0x707a], [0x01e04004, 0x707c], [0x01f00004, 0x707e]],
	"head1": [[0x41e000f4, 0x707f], [0x01f080f4, 0x7083], [0x01e04004, 0x7085], [0x01f00004, 0x7087]],
	"cross": [[0x41f600f8, 0x72], [0x41f700f9, 0x72]],
	"star": [[0x81f000f0, 0x51b4]],
	"ring": [[0xb0000000, 0x51c8], [0xa1e00000, 0x51c8], [0x900000e0, 0x51c8], [0x81e000e0, 0x51c8]],
	"none": [[0x41e840fc, 0x198], [0x000840fc, 0x19c]],
	"item1": [[0xc1e000e0, 0x9088]], "item2": [[0xc1e000e0, 0xa0c8]], "item3": [[0xc1e000e0, 0xb108]], "item4": [[0x81f000f0, 0xc188]], "item5": [[0xc1e000e0, 0xd148]],
	"arrow": [[0x41f80000, 0x31d8]],
	"flag": [[0x81f380e0, 0x11e8]],
	"score": [[0x8003400b, 0x66], [0x4023000b, 0x6e]],
	"world": [[0x400700f7, 0x105e], [0x41e700f7, 0x1062], [0x400800f8, 0x105e], [0x41e800f8, 0x1062]]}
## Which course it is, behind "W 1-". The number is the game's own for the kind of course.
const NODES := {1: 0x601a, 2: 0x601e, 3: 0x6022, 4: 0x6026, 5: 0x602a, 6: 0x602e, 7: 0x6032, 8: 0x6036, 9: 0x61dc, 10: 0x61e0, 11: 0x61e4,
	12: 0x804e, 13: 0x8016, 14: 0x805a, 15: 0x8042, 16: 0x8052, 21: 0x8016, 22: 0x803a}
const HOLE := Color8(173, 165, 140)
const SIZES := [[Vector2i(8, 8), Vector2i(16, 16), Vector2i(32, 32), Vector2i(64, 64)], [Vector2i(16, 8), Vector2i(32, 8), Vector2i(32, 16), Vector2i(64, 32)],
	[Vector2i(8, 16), Vector2i(8, 32), Vector2i(16, 32), Vector2i(32, 64)]]
## Names of menu_icons.gd that the DS game has a picture for.
const ICONS := {"im_marioIcon_01": "head0", "im_luijiIcon_01": "head1", "im_coin_01": "coin", "im_timer_00": "clock", "im_collectionCoin_01": "star",
	"im_kinoko_02": "item1", "im_fireFlower_02": "item2", "im_shell_DS": "item3", "im_mameKinoko_02": "item4", "im_mega_DS": "item5",
	"im_iceFlower_02": "item2x1", "im_propeller_02": "item2x2", "im_acorn_02": "item2x3", "flag": "flag", "castle": "castle"}

static var _sheet := {}       # file -> bytes
static var _parts := {}       # name -> [Image, middle point in it]
static var _tex := {}         # name|times -> texture
static var _icon := {}        # name -> texture without empty borders


static func refresh() -> void:
	_sheet.clear()
	_parts.clear()
	_tex.clear()
	_icon.clear()


static func usable() -> bool: return RomStore.is_ready()


static func knows_extras() -> bool: return not _extras.is_empty()
static var _extras := []      # Deluxe mode: the pictures of the Ice Flower, the Propeller Mushroom and the Super Acorn, 64 x 64

## The core makes them for its lower screen (core/deluxe/deluxe_pictures.cpp). d: its answer, one below the other.
static func learn(d: PackedByteArray) -> void:
	if d.size() != 3 * 64 * 64 * 4: return
	_extras.clear()
	for i in 3: _extras.append(Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, d.slice(i * 16384, (i + 1) * 16384)))
	for all: Dictionary in [_parts, _tex, _icon]:
		for n: String in all.keys():
			if n.begins_with("item2x") or n in ["im_iceFlower_02", "im_propeller_02", "im_acorn_02"]: all.erase(n)


static func _file(path: String) -> PackedByteArray:
	if not _sheet.has(path): _sheet[path] = NdsRom.lz77(RomStore.get_file(path))
	return _sheet[path]


static func colour(v: int) -> Color:
	return Color8((v & 31) << 3 | (v & 31) >> 2, (v >> 5 & 31) << 3 | (v >> 5 & 31) >> 2, (v >> 10 & 31) << 3 | (v >> 10 & 31) >> 2)


## One sprite into a picture. Tiles follow each other, 16 colours.
static func _stamp(img: Image, sheet: String, at: Vector2i, size: Vector2i, tile: int, row: int, across := false, down := false) -> void:
	var g := _file(sheet)
	var p := _file(COLOURS)
	for y in size.y:
		for x in size.x:
			var o := (tile + y / 8 * (size.x / 8) + x / 8) * 32 + y % 8 * 4 + x % 8 / 2
			if o >= g.size(): return
			var n := g[o] >> (4 * (x % 2)) & 15
			var c := (row * 16 + n) * 2
			if n == 0 or c + 1 >= p.size(): continue
			img.set_pixelv(at + Vector2i(size.x - 1 - x if across else x, size.y - 1 - y if down else y), colour(p.decode_u16(c)))


## A list of the game: [picture, its middle point].
static func _list(list: Array, sheet := LOW) -> Array:
	var all := Rect2i()
	var parts := []
	for e: Array in list:
		var low: int = e[0] & 0xffff
		var high: int = e[0] >> 16 & 0xffff
		var y := (low & 255) - (256 if low & 255 >= 128 else 0)
		var x := (high & 511) - (512 if high & 511 >= 256 else 0)
		var r := Rect2i(Vector2i(x, y), SIZES[low >> 14][high >> 14])
		parts.append([r, e[1] & 1023, e[1] >> 12 & 15, high & 0x1000 != 0, high & 0x2000 != 0])
		all = r if parts.size() == 1 else all.merge(r)
	var img := Image.create_empty(maxi(1, all.size.x), maxi(1, all.size.y), false, Image.FORMAT_RGBA8)
	parts.reverse()
	for q: Array in parts: _stamp(img, sheet, q[0].position - all.position, q[0].size, q[1], q[2], q[3], q[4])
	return [img, -all.position]


static func _make(name: String) -> Array:
	if name.begins_with("item2x"):
		var kind := name.trim_prefix("item2x").to_int() - 1
		return [_extras[kind], Vector2i(32, 32)] if kind < _extras.size() else _list(SPRITES["item2"])
	if name.begins_with("node") or name.begins_with("place"):        # placeN: the number of the world
		var kind := name.trim_prefix("node").trim_prefix("place").to_int()
		var a2: int = NODES.get(kind, 0)
		if a2 == 0: return [null, Vector2i.ZERO]
		return _list([[0x41f700f7, a2], [0x41f800f8, a2 + (4 if kind in [16, 22] else 0)]])
	if name.begins_with("up"): return _one(UP, name.trim_prefix("up").to_int() * 4, Vector2i(8, 16), 0)
	if name.begins_with("low"): return _list([[0x000080f8, name.trim_prefix("low").to_int() * 2], [0x000180f9, name.trim_prefix("low").to_int() * 2]])
	if name.begins_with("course"): return _course(name.trim_prefix("course").to_int())
	match name:
		"coin": return _one(UP, 44, Vector2i(16, 16), 3)
		"times": return _one(UP, 40, Vector2i(16, 16), 0)
		"clock": return _one(UP, 48, Vector2i(16, 16), 6)
		"castle":
			var c := _course(0)
			if c[0] == null: return c
			var road: Image = c[0]
			return [road.get_region(Rect2i(road.get_width() - 20, 0, 20, road.get_height())), Vector2i.ZERO]
		"hole":                                          # the place of a Star Coin that is still missing, in the colour it has there
			var full := image("star")
			var img := Image.create_empty(full.get_width(), full.get_height(), false, Image.FORMAT_RGBA8)
			for y in full.get_height():
				for x in full.get_width():
					if full.get_pixel(x, y).a > 0.0: img.set_pixel(x, y, HOLE)
			return [img, Vector2i(16, 16)]
	return _list(SPRITES[name]) if SPRITES.has(name) else [null, Vector2i.ZERO]


static func _one(sheet: String, tile: int, size: Vector2i, row: int) -> Array:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	_stamp(img, sheet, Vector2i.ZERO, size, tile, row)
	return [img, Vector2i.ZERO]


## The road of a course: without the grey field and the wall behind it.
static func _course(kind: int) -> Array:
	var img := MenuWall.compose(BACK[0], BACK[1], COURSES[clampi(kind, 0, 2)], true)
	return [img.get_region(COURSE), Vector2i.ZERO] if img else [null, Vector2i.ZERO]


## "head0#1": in the colours of player 3, see PlayerLook.
static func image(name: String) -> Image:
	if not _parts.has(name):
		_parts[name] = _make(PlayerLook.bare(name))
		_parts[name][0] = PlayerLook.paint(_parts[name][0], PlayerLook.look_in(name))
	return _parts[name][0]


static func middle(name: String) -> Vector2:
	image(name)
	return Vector2(_parts[name][1])


## With `times` pixels for a dot, so that lines stay sharp at any size.
static func texture(name: String, times: int) -> Texture2D:
	var key := "%s|%d" % [name, times]
	if not _tex.has(key):
		var img := image(name)
		if img == null: return null
		img = img.duplicate()
		img.resize(img.get_width() * times, img.get_height() * times, Image.INTERPOLATE_NEAREST)
		_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]


static func put(d: MenuDraw, name: String, at: Vector2, p: float, mod := Color.WHITE) -> void:
	if d.ci == null: return
	var t := texture(name, clampi(ceili(p - 0.01), 1, 16))
	if t == null: return
	var size := Vector2(image(name).get_size()) * p
	d.ci.draw_texture_rect(t, Rect2(at - middle(name) * p, size), false, d.c(mod))


## The white numbers. at: left upper corner of the first one, as the game places them, 8 dots each.
static func number(d: MenuDraw, value: int, places: int, at: Vector2, p: float, mod := Color.WHITE) -> void:
	var s := ("%0" + str(places) + "d") % value
	for i in s.length(): put(d, "up" + s[i], at + Vector2(i * 8.0 * p, 0), p, mod)


## For MenuDraw.pic: the same picture under the name the menus use, without empty borders. null: the DS game has none.
static func icon(name: String) -> Texture2D:
	if not ICONS.has(name) or not usable(): return null
	if not _icon.has(name):
		_icon[name] = null
		var img := image(ICONS[name])
		var used := img.get_used_rect() if img else Rect2i()
		if used.has_area():
			img = img.get_region(used)
			img.resize(img.get_width() * 8, img.get_height() * 8, Image.INTERPOLATE_NEAREST)
			img.generate_mipmaps()
			_icon[name] = ImageTexture.create_from_image(img)
	return _icon[name]
