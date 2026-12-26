extends RefCounted
## Ground tiles out of the levels of the player's Wii U game. Every level packs its tiles in an order of its own, so nothing is
## known by number. Instead one of its areas is laid out as the game does it, and that example is asked: which tile lies where
## the neighbours look like this? The DS level gets the tile with the same neighbours, on the same kind of slope.
##
##   var g = of("1-1", 1)          null when the file is not there. May run on a worker thread, kept for the next level
##   g.pick(solid, slopes)          cell -> id for a whole DS level. solid: cell -> true, slopes: cell -> kind of slope
##   g.sheet(id), g.spot(id)        picture and place of a tile in it

const Packs := preload("packs.gd")
const Gx2 := preload("gx2_texture.gd")

const FOLDER := "course_res_pack/%s.szs"        # beside the folder "actor"
const READY := "scenery"                        # beside "content": what make() wrote
const CELL := 64                                # 60 for the tile and 2 around it
const EDGE := 2.0
const VERSION := 1
const FLOOR := 0x0b; const CEILING := 0x0c      # kinds of slope in the tile values, the second number is that of the DS
const NEAR := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
const WORTH := [6, 5, 5, 5, 2, 2, 2, 2]

static var _kept := {}          # "root|level|area" -> this, or null
static var _lock := Mutex.new()

var cells := {}                 # of the example: cell -> id (slot << 8 | tile)
var slope := {}                 # of the example: cell -> kind of slope
var values := {}                # id -> value of the tile
var random := {}                # id -> [how many tiles after it look different, in a row (1) or below each other (2)]
var _names: Array[String] = []
var _packs := {}                # name -> files
var _images := {}               # name -> Image
var _textures := {}
var _wide := {}                 # signature of 24 neighbours -> {cell of the example: true}
var _close := {}                # signature of 8 neighbours -> {cell: true}


static func of(root: String, level: String, area: int) -> RefCounted:
	var key := "%s|%s|%d" % [root, level, area]
	_lock.lock()
	if not _kept.has(key):
		var g = new()
		var ready := root.get_base_dir().get_base_dir().path_join(READY)
		var path := root.path_join(FOLDER % level)
		var good: bool = g._load(ready, level, area)
		if not good and FileAccess.file_exists(path): good = g._open(FileAccess.get_file_as_bytes(path), level, area)
		_kept[key] = g if good else null
	var out = _kept[key]
	_lock.unlock()
	return out


static func _u16(d: PackedByteArray, o: int) -> int: return d[o] << 8 | d[o + 1]
static func _s16(d: PackedByteArray, o: int) -> int:
	var v := _u16(d, o)
	return v - 65536 if v > 32767 else v
static func _u32(d: PackedByteArray, o: int) -> int: return d[o] << 24 | d[o + 1] << 16 | d[o + 2] << 8 | d[o + 3]


## Reads a level and keeps what is needed of it: the example and its pictures.
static func make(read: Callable, folder: String, level: String, area: int) -> bool:
	var g = new()
	var d: PackedByteArray = read.call("Common/" + FOLDER % level)
	if d.is_empty() or not g._open(d, level, area): return false
	DirAccess.make_dir_recursive_absolute(folder)
	var sheets := []
	for i in 4:
		var img: Image = g._images.get(g._names[i]) if i == 0 or g.cells.values().any(func(id: int) -> bool: return id >> 8 == i) else null
		sheets.append(img.save_webp_to_buffer(true, 0.93) if img else PackedByteArray())
	var f := FileAccess.open(folder.path_join("%s_%d.bin" % [level, area]), FileAccess.WRITE)
	return f != null and f.store_var({"version": VERSION, "cells": g.cells, "slope": g.slope, "random": g.random, "sheets": sheets})


func _load(folder: String, level: String, area: int) -> bool:
	var path := folder.path_join("%s_%d.bin" % [level, area])
	if not FileAccess.file_exists(path): return false
	var f := FileAccess.open(path, FileAccess.READ)
	var d = f.get_var() if f else null
	if not d is Dictionary or d.get("version") != VERSION: return false
	cells = d.cells; slope = d.slope; random = d.random
	for i in 4:
		_names.append(str(i))
		if d.sheets[i].is_empty(): continue
		var img := Image.new()
		if img.load_webp_from_buffer(d.sheets[i]) != OK: return false
		_images[str(i)] = img
	return _learn()


func _open(bytes: PackedByteArray, level: String, area: int) -> bool:
	var all := Packs.files(Packs.unpack(bytes))
	var inner := Packs.files(Packs.unpack(all.get(level, PackedByteArray())))
	var course: PackedByteArray = inner.get("course/course%d.bin" % area, PackedByteArray())
	if course.size() < 120: return false
	var names := course.slice(_u32(course, 0), _u32(course, 0) + 128)
	var layout := HdCourse.new()            # both games lay out their levels in the same way
	for i in 4:
		var n := names.slice(i * 32, i * 32 + 32).get_string_from_ascii()
		_names.append(n)
		_packs[n] = Packs.files(Packs.unpack(all[n])) if n != "" and all.has(n) else {}
		var starts: PackedByteArray = _packs[n].get("BG_unt/%s_hd.bin" % n, PackedByteArray())
		var turned := PackedByteArray()      # numbers the other way round, and 6 bytes each instead of 4
		turned.resize(starts.size() / 6 * 4)
		for k in starts.size() / 6: turned.encode_u16(k * 4, _u16(starts, k * 6))
		layout._objects.append(HdCourse._read_objects(_packs[n].get("BG_unt/%s.bin" % n, PackedByteArray()), turned))
		for k in starts.size() / 6:          # some objects are one tile that comes in several kinds
			var kinds := starts[k * 6 + 5]
			var o: Dictionary = layout._objects[i][k]
			if kinds & 15 > 1 and kinds >> 4 and o.rows[0].size() == 1 and o.rows[0][0].size() == 1: random[o.rows[0][0][0][1] & 0x3ff] = [kinds & 15, kinds >> 4]
		var chk: PackedByteArray = _packs[n].get("BG_chk/d_bgchk_%s.bin" % n, PackedByteArray())
		for k in chk.size() / 8: values[i << 8 | k] = [chk[k * 8], chk[k * 8 + 2], chk[k * 8 + 4]]
	var list: PackedByteArray = inner.get("course/course%d_bgdatL1.bin" % area, PackedByteArray())
	for i in range(0, list.size() - 15, 16):
		var type := _u16(list, i)
		if type == 0xffff: break
		var slot := type >> 12
		var at := Vector2i(_s16(list, i + 2), _s16(list, i + 4)); var size := Vector2i(_u16(list, i + 6), _u16(list, i + 8))
		if slot > 3 or type & 0xfff >= layout._objects[slot].size() or size.x > 0x400 or size.y > 0x200: continue
		var o: Dictionary = layout._objects[slot][type & 0xfff]
		if o.head: layout._put_slope(o, Rect2i(at, size))
		else: layout._put_block(o.rows[0], Rect2i(at, size))
	for c: Vector2i in layout.cells:
		var id: int = layout.cells[c] & 0x3ff
		var v: Array = values.get(id, [0, 0, 0])
		if id < 256 or v[2] != 1: continue           # blocks, pictures, planks one can jump through
		cells[c] = id
		if v[0] in [FLOOR, CEILING]: slope[c] = v[1] | (64 if v[0] == CEILING else 0)
	for id: int in cells.values(): _image(_names[id >> 8])
	_image(_names[0])
	return _learn()


func _learn() -> bool:
	if cells.is_empty(): return false
	for c: Vector2i in cells:
		if not cells.has(c + Vector2i.DOWN) and not cells.has(c + Vector2i.UP): continue       # thin things are something else
		_add(_wide, _far(cells, slope, c), c)
		_add(_close, _key(cells, slope, c), c)
	return not _close.is_empty()


static func _add(into: Dictionary, key: int, c: Vector2i) -> void:
	if not into.has(key): into[key] = {}
	into[key][c] = true


## The eight neighbours, the own slope and that of the cell above.
static func _key(solid: Dictionary, slopes: Dictionary, c: Vector2i) -> int:
	var k: int = slopes.get(c, 127)
	k = k << 7 | int(slopes.get(c + Vector2i.UP, 127))
	for n: Vector2i in NEAR: k = k << 1 | int(solid.has(c + n))
	return k


static func _far(solid: Dictionary, slopes: Dictionary, c: Vector2i) -> int:
	var k := _key(solid, slopes, c)
	for y in range(-2, 3):
		for x in range(-2, 3):
			if absi(x) == 2 or absi(y) == 2: k = k << 1 | int(solid.has(c + Vector2i(x, y)))
	return k


## Which tile of the example every cell of a DS level gets. Where the example has the same surroundings, neighbours stay
## neighbours: so stones and cracks that go over several tiles stay whole.
func pick(solid: Dictionary, slopes: Dictionary, only := {}) -> Dictionary:
	var from := {}
	var out := {}
	var order := (only if not only.is_empty() else solid).keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for c: Vector2i in order:
		if not solid.has(c): continue
		var list: Dictionary = _wide.get(_far(solid, slopes, c), {})
		if list.is_empty(): list = _close.get(_key(solid, slopes, c), {})
		leaning.erase(c)
		if list.is_empty(): list = _nearest(solid, slopes, c)
		if list.is_empty() and slopes.has(c):
			list = _nearest({c: true, c + Vector2i.LEFT: true, c + Vector2i.RIGHT: true, c + Vector2i.DOWN: true, c + Vector2i(-1, 1): true, c + Vector2i(1, 1): true} if slopes[c] < 64
				else {c: true, c + Vector2i.LEFT: true, c + Vector2i.RIGHT: true, c + Vector2i.UP: true, c + Vector2i(-1, -1): true, c + Vector2i(1, -1): true}, {}, c)
			leaning[c] = true
		if list.is_empty(): continue
		var got := Vector2i.MAX
		for side: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
			if from.has(c + side) and list.has(from[c + side] - side):
				got = from[c + side] - side
				break
		if got == Vector2i.MAX:
			if not _list_of.has(list): _list_of[list] = list.keys()
			got = _list_of[list][absi(c.x * 7919 + c.y * 104729) % list.size()]
		from[c] = got
		var id: int = cells[got]
		if random.has(id):
			var kinds: Array = random[id]
			var n := absi(hash(c)) % int(kinds[0])
			id += n * (16 if kinds[1] == 2 else 1)
		out[c] = id
	return out


var _list_of := {}
## Cells on a kind of slope the example does not have: they got a tile of level ground, to be drawn leaning.
var leaning := {}
var _guessed := {}
func _nearest(solid: Dictionary, slopes: Dictionary, c: Vector2i) -> Dictionary:
	var key := _key(solid, slopes, c)
	if _guessed.has(key): return _guessed[key]
	var best := {}; var least := 1 << 30
	for k: int in _close:
		var d := 0
		if k >> 15 != key >> 15: d += 60                   # another slope: only when there is nothing else
		if (k >> 8 & 127) != (key >> 8 & 127): d += 8
		for i in 8:
			if (k ^ key) >> (7 - i) & 1: d += WORTH[i]
		if d < least: least = d; best = _close[k]
	_guessed[key] = best if least < 60 else {}
	return _guessed[key]


# --- Pictures -----------------------------------------------------------------------------------

func _image(n: String) -> Image:
	if _images.has(n): return _images[n]
	_images[n] = picture(_packs.get(n, {}).get("BG_tex/%s.gtx" % n, PackedByteArray()))
	return _images[n]


## A picture file of the Wii U (.gtx), null when it cannot be read.
static func picture(d: PackedByteArray) -> Image:
	if d.size() < 64 or d.slice(0, 4).get_string_from_ascii() != "Gfx2": return null
	var o := _u32(d, 4); var s := -1
	while o + 32 <= d.size():                    # blocks: 11 describes the picture, 12 holds it
		var head := _u32(d, o + 4); var kind := _u32(d, o + 16)
		if head < 32: break
		if kind == 11: s = o + head
		elif kind == 12 and s >= 0:
			var img := Gx2.decode(d, o + head, _u32(d, s + 4), _u32(d, s + 8), _u32(d, s + 60), _u32(d, s + 20), _u32(d, s + 48), _u32(d, s + 52), d.slice(s + 0x84, s + 0x88))
			if img: img.fix_alpha_edges()
			return img
		o += head + _u32(d, o + 20)
	return null


func texture(slot: int) -> Texture2D:
	if not _textures.has(slot):
		var img := _image(_names[slot])
		_textures[slot] = ImageTexture.create_from_image(img) if img else null
	return _textures[slot]


## Place of a tile in its picture, 0 to 1.
static func spot(id: int) -> Rect2:
	var t := id & 255
	return Rect2((t % 32 * CELL + EDGE) / 2048.0, (t / 32 * CELL + EDGE) / 512.0, (CELL - EDGE * 2) / 2048.0, (CELL - EDGE * 2) / 512.0)
