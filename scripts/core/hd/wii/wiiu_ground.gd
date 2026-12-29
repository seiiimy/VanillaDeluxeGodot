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
const VERSION := 2                              # 1: before 1.0.95, slopes without what hangs down below them
const FLOOR := 0x0b; const CEILING := 0x0c      # kinds of slope in the tile values, the second number is that of the DS
const UNDER := 10                               # the tile below a slope (or above, at a ceiling) that its grass hangs down over. Both games have it
const NEAR := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
const WORTH := [6, 5, 5, 5, 2, 2, 2, 2]

## Levels whose walls stand there without the ground behind them, out of sight
const HOLLOW := ["7-3"]

static var _kept := {}          # "root|level|area" -> this, or null
static var _lock := Mutex.new()

var cells := {}                 # of the example: cell -> id (slot << 8 | tile)
var slope := {}                 # of the example: cell -> kind of slope
var values := {}                # id -> value of the tile
var random := {}                # id -> [how many kinds of it there are, one after the other; where the game mixes them: in rows (1), in columns (2)]
var is_old := false             # read by a version that did not know the slopes yet
var _level := ""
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
	_level = level
	var f := FileAccess.open(path, FileAccess.READ)
	var d = f.get_var() if f else null
	if not d is Dictionary or d.get("version", 0) not in [1, VERSION]: return false
	is_old = d.version != VERSION
	cells = d.cells; slope = d.slope; random = d.random
	for i in 4:
		_names.append(str(i))
		if d.sheets[i].is_empty(): continue
		var img := Image.new()
		if img.load_webp_from_buffer(d.sheets[i]) != OK: return false
		_images[str(i)] = img
	return _learn()


func _open(bytes: PackedByteArray, level: String, area: int) -> bool:
	_level = level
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
	for id: int in random:
		for i in int(random[id][0]): _same[id + i] = id
	var cut := _cut_off(_level in HOLLOW)
	cut.merge(_loose())
	cut.merge(_strays())
	cut.merge(_straight())
	cut.merge(_covered(cut))
	for c: Vector2i in cells:
		if cut.has(c): continue
		if cells.has(c + Vector2i.RIGHT) and not cut.has(c + Vector2i.RIGHT): _beside[_kind(c) << 16 | _kind(c + Vector2i.RIGHT)] = true
		if cells.has(c + Vector2i.DOWN) and not cut.has(c + Vector2i.DOWN): _below[_kind(c) << 16 | _kind(c + Vector2i.DOWN)] = true
		if not cells.has(c + Vector2i.DOWN) and not cells.has(c + Vector2i.UP): continue       # thin things are something else
		_add(_wide, _far(cells, slope, c), c)
		_add(_close, _key(cells, slope, c), c)
	return not _close.is_empty()


## Cells of blocks that end in the open without an edge, because the game never shows that side: a tile from the inside of the ground
## at an open side, or although there are proper ones for these surroundings. hollow: also those with a tile of the other side.
func _cut_off(hollow: bool) -> Dictionary:
	var by := {}                      # signature -> tile -> how often
	for c: Vector2i in cells:
		var k := _key(cells, slope, c)
		if not by.has(k): by[k] = {}
		by[k][cells[c]] = by[k].get(cells[c], 0) + 1
	var full: Dictionary = by.get(127 << 15 | 127 << 8 | 255, {})
	var inside := {}
	var sum := 0
	for id: int in full: sum += full[id]
	for id: int in full:
		if full[id] * 100 >= sum: inside[id] = true
	var out := {}
	for c: Vector2i in cells:
		var k := _key(cells, slope, c)
		var all: Dictionary = by[k]
		if is_same(all, full): continue
		var most := 0
		for id: int in all:
			if not inside.has(id): most = maxi(most, all[id])
		var side: bool = k & 0xf0 != 0xf0 and not slope.has(c) and not slope.has(c + Vector2i.UP)
		if side and inside.has(cells[c]) or most >= 2 and (inside.has(cells[c]) or hollow and all[cells[c]] * 10 < most): out[c] = true
	return out


## Pieces of the middle at an open side, where a block ends behind another one or out of sight: the grass was cut off straight there (first step
## of 1-1, report of 29 Dec). Only where the example has a proper end for the same surroundings.
func _straight() -> Dictionary:
	var by := {}                      # signature and side -> [cells with an end, cells without]
	for c: Vector2i in cells:
		if slope.has(c) or slope.has(c + Vector2i.UP): continue
		var k := _key(cells, slope, c)
		for side in 2:
			if cells.has(c + (Vector2i.RIGHT if side else Vector2i.LEFT)): continue
			var name := k << 1 | side
			if not by.has(name): by[name] = [[], []]
			by[name][int(_is_full(_kind(c), side))].append(c)
	var out := {}
	for name: int in by:
		if by[name][0].is_empty(): continue
		for c: Vector2i in by[name][1]: out[c] = true
	return out


## Pieces that nearly always have ground at a side that is open here: where a block goes on behind another one, the example shows them as an end.
## Small floating blocks got them for their upper or lower edge, which was cut off straight then (3-1 and 3-4, reports of 29 Dec).
var _ends := {}                 # tile -> for each side [how often open, how often covered]
func _covered(cut: Dictionary) -> Dictionary:
	for c: Vector2i in cells:
		if cut.has(c): continue
		var id := _kind(c)
		if not _ends.has(id): _ends[id] = [[0, 0], [0, 0], [0, 0], [0, 0]]
		for i in 4: _ends[id][i][int(cells.has(c + SIDES[i]))] += 1
	var by := {}                      # signature -> [proper ones, so so, wrong ones]
	for c: Vector2i in cells:
		if cut.has(c) or slope.has(c) or slope.has(c + Vector2i.UP): continue
		var bad := 0
		for i in 4:
			var here := int(cells.has(c + SIDES[i])); var n: Array = _ends[_kind(c)][i]
			if n[1 - here] > n[here]: bad = maxi(bad, 2 if here == 0 and n[1] > n[0] * 2 else 1)
		var k := _key(cells, slope, c)
		if not by.has(k): by[k] = [[], [], []]
		by[k][bad].append(c)
	var out := {}
	for k: int in by:
		for c: Vector2i in by[k][2]: out[c] = true          # also without a proper one: the most similar surroundings are better then, see _nearest
		if not by[k][0].is_empty():
			for c: Vector2i in by[k][1]: out[c] = true
	return out


## How much this tile belongs to a place with these open sides: 1 always, 0 never
func _belongs(id: int, solid: Dictionary, c: Vector2i) -> float:
	if not _ends.has(id): return 1.0
	var least := 1.0
	for i in 4:
		var n: Array = _ends[id][i]
		least = minf(least, float(n[int(solid.has(c + SIDES[i]))]) / maxi(1, n[0] + n[1]))
	return least


var _full_sides := {}           # tile << 1 | side -> nothing of its outer border can be looked through
func _is_full(id: int, side: int) -> bool:
	var name := id << 1 | side
	if not _full_sides.has(name): _full_sides[name] = Array(_rim(id, CELL - EDGE - 1 if side else EDGE)).all(func(v: Vector4) -> bool: return v.w > 0.9)
	return _full_sides[name]


## End pieces that got into the middle, where two blocks lie over each other: they left a step there. An example with few ceilings has one of
## them for every four. So the left or right end of an edge is no middle of it, and what stands inside once or twice belongs to an edge.
func _strays() -> Dictionary:
	var count := {}; var most := 0             # tile -> its covered sides (up 8, left 4, right 2, down 1) -> how often
	for c: Vector2i in cells:
		var id := _kind(c); var m := _key(cells, slope, c) >> 4 & 15
		if not count.has(id): count[id] = {}
		count[id][m] = count[id].get(m, 0) + 1
		if m == 15: most = maxi(most, count[id][m])
	var out := {}; var all := {}; var bad := {}
	for c: Vector2i in cells:
		var here: Dictionary = count[_kind(c)]; var k := _key(cells, slope, c); var m := k >> 4 & 15
		if m == 15:
			var open: int = here.values().reduce(func(a: int, b: int) -> int: return a + b) - here[m]
			if here[m] * 20 <= most and here[m] * 4 < open: out[c] = true
		elif m & 6 == 6:
			all[k] = all.get(k, 0) + 1
			if here.get(m & ~4, 0) >= here[m] or here.get(m & ~2, 0) >= here[m]:
				if not bad.has(k): bad[k] = []
				bad[k].append(c)
	for k: int in bad:
		if bad[k].size() < all[k]:
			for c: Vector2i in bad[k]: out[c] = true
	return out


## Small blocks that stand alone: they are something else than ground.
const LOOSE := 12

func _loose() -> Dictionary:
	var out := {}
	var seen := {}
	for c: Vector2i in cells:
		if seen.has(c): continue
		var part := [c]
		seen[c] = true
		var i := 0
		while i < part.size():
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = part[i] + d
				if cells.has(n) and not seen.has(n):
					seen[n] = true
					part.append(n)
			i += 1
		if part.size() < LOOSE:
			for q: Vector2i in part: out[q] = true
	return out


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


## Which tile of the example every cell of a DS level gets. Neighbours stay neighbours, or are at least tiles that lie beside each other
## somewhere in the example: so stones, cracks and drapes that go over several tiles stay whole.
func pick(solid: Dictionary, slopes: Dictionary, only := {}) -> Dictionary:
	var from := {}
	var out := {}
	var lists := {}
	var order := (only if not only.is_empty() else solid).keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	_tops(from, out, order, solid, slopes)
	for c: Vector2i in order:
		if not solid.has(c) or from.has(c): continue
		var list := _list(solid, slopes, c)
		leaning.erase(c)
		if list.is_empty() and slopes.get(c, 0) & 63 == UNDER:          # an example without this slope: plain ground
			var level := slopes.duplicate()
			level.erase(c)
			list = _list(solid, level, c)
			if list.is_empty(): list = _nearest(solid, level, c)
		if list.is_empty(): list = _nearest(solid, slopes, c)
		if list.is_empty() and slopes.has(c):
			list = _nearest({c: true, c + Vector2i.LEFT: true, c + Vector2i.RIGHT: true, c + Vector2i.DOWN: true, c + Vector2i(-1, 1): true, c + Vector2i(1, 1): true} if slopes[c] < 64
				else {c: true, c + Vector2i.LEFT: true, c + Vector2i.RIGHT: true, c + Vector2i.UP: true, c + Vector2i(-1, -1): true, c + Vector2i(1, -1): true}, {}, c)
			leaning[c] = true
		if list.is_empty(): continue
		var got := _fitting(list, from.get(c + Vector2i.LEFT, NONE), from.get(c + Vector2i.UP, NONE), absi(c.x * 7919 + c.y * 104729))
		from[c] = got
		out[c] = _kind(got)
		if not leaning.has(c) and not (solid.has(c + Vector2i.UP) and solid.has(c + Vector2i.LEFT) and solid.has(c + Vector2i.RIGHT) and solid.has(c + Vector2i.DOWN)): lists[c] = list
	_smooth(out, lists)
	_whole(out, solid, slopes)
	_close_up(out, solid, slopes)
	_mend(out, solid, slopes)
	for c: Vector2i in out:
		if random.has(out[c]): out[c] += absi(hash(c)) % int(random[out[c]][0])        # the kinds lie side by side in the picture
	return out


func _list(solid: Dictionary, slopes: Dictionary, c: Vector2i) -> Dictionary:
	var list: Dictionary = _wide.get(_far(solid, slopes, c), {})
	if not list.is_empty(): return list
	var k := _key(solid, slopes, c)
	return _inside() if k == FULL else _close.get(k, {})


## What stands inside the ground, for a place whose wider surroundings the example does not have. Castle walls have a light rim that goes over
## two tiles: the second one has ground on all sides, too, and stood as a bright bar in the middle of a wall (2-Castle, report of 29 Dec).
var _deep_inside := {}
func _inside() -> Dictionary:
	if not _deep_inside.is_empty(): return _deep_inside
	var all: Dictionary = _close.get(FULL, {})
	var count := {}                   # tile -> [how often it has ground on all sides, how often two tiles of it]
	for c: Vector2i in all:
		if not count.has(_kind(c)): count[_kind(c)] = [0, 0]
		count[_kind(c)][0] += 1
		if _far(cells, slope, c) == (FULL << 16 | 0xffff): count[_kind(c)][1] += 1
	for c: Vector2i in all:
		if count[_kind(c)][1] * 4 >= count[_kind(c)][0]: _deep_inside[c] = true
	if _deep_inside.is_empty(): _deep_inside = all
	return _deep_inside


## The upper edges first, each from its left end to its right one at once: of all ways to go along it the one with the fewest places where
## two tiles do not go together. Grass and snow hang down over two tiles, so each step is a tile and the one below it.
func _tops(from: Dictionary, out: Dictionary, order: Array, solid: Dictionary, slopes: Dictionary) -> void:
	var run: Array[Vector2i] = []
	var steps := []
	for c: Vector2i in order + [NONE]:
		if not run.is_empty() and c != run.back() + Vector2i.RIGHT:
			_along(run, steps, from, out)
			run.clear(); steps.clear()
		if c == NONE or not solid.has(c) or solid.has(c + Vector2i.UP) or slopes.has(c): continue
		var step := _steps(solid, slopes, c)
		if step.is_empty(): continue
		run.append(c)
		steps.append(step)


var _known := {}                # surroundings -> [cells of the example, their tiles, the tiles below them]

func _steps(solid: Dictionary, slopes: Dictionary, c: Vector2i) -> Array:
	var low := c + Vector2i.DOWN
	var under := _key(solid, slopes, low) if solid.has(low) and not slopes.has(low) else -1
	var name := [_far(solid, slopes, c), under]
	if _known.has(name): return _known[name]
	var at := []; var upper := []; var lower := []; var seen := {}
	for e: Vector2i in _list(solid, slopes, c):
		var a := _kind(e)
		var b := _kind(e + Vector2i.DOWN) if under >= 0 and cells.has(e + Vector2i.DOWN) and _key(cells, slope, e + Vector2i.DOWN) == under else -1
		if seen.has(a << 16 | b & 0xffff): continue
		seen[a << 16 | b & 0xffff] = true
		at.append(e); upper.append(a); lower.append(b)
	if lower.any(func(x: int) -> bool: return x >= 0):          # those that say nothing about the tile below only when there is nothing better
		for i in range(at.size() - 1, -1, -1):
			if lower[i] >= 0: continue
			at.remove_at(i); upper.remove_at(i); lower.remove_at(i)
	_known[name] = [at, upper, lower, _known.size()] if not at.is_empty() else []
	return _known[name]


func _along(run: Array[Vector2i], steps: Array, from: Dictionary, out: Dictionary) -> void:
	var before: Array[Vector2i] = []            # the ways up to here: what they cost, the last step. The best one first
	var back := []
	for i in run.size():
		var here: Array = steps[i]
		var now: Array[Vector2i] = []; var via := PackedInt32Array()
		var luck := hash(run[i])
		var last: Array = steps[i - 1] if i > 0 else []
		for k in here[0].size():
			var least := 0; var best := 0
			if i > 0:
				var known: Dictionary = _between(last, here, k)
				least = 1 << 40
				for w: Vector2i in before:
					if w.x >= least: break
					if not known.has(w.y): known[w.y] = _cost(last[1][w.y], here[1][k]) + (_cost(last[2][w.y], here[2][k]) if last[2][w.y] >= 0 and here[2][k] >= 0 else 0)
					if w.x + known[w.y] < least:
						least = w.x + known[w.y]
						best = w.y
			now.append(Vector2i(least + absi(luck ^ (k * 7919)) % 40, k))      # among equals it changes
			via.append(best)
		now.sort()
		var lowest := now[0].x
		for k in now.size(): now[k].x -= lowest
		before = now
		back.append(via)
	var k := before[0].y
	for i in range(run.size() - 1, -1, -1):
		var e: Vector2i = steps[i][0][k]
		from[run[i]] = e
		out[run[i]] = steps[i][1][k]
		if steps[i][2][k] >= 0:
			from[run[i] + Vector2i.DOWN] = e + Vector2i.DOWN
			out[run[i] + Vector2i.DOWN] = steps[i][2][k]
		k = back[i][k]


var _links := {}                # number of a list of steps << 16 | that of the next one -> for each step of it: step before -> cost

func _between(last: Array, here: Array, k: int) -> Dictionary:
	var name: int = last[3] << 16 | here[3]
	if not _links.has(name):
		var all := []
		for i in here[0].size(): all.append({})
		_links[name] = all
	return _links[name][k]


var _gaps := {}                 # tile << 16 | the one on its right -> see below
var _rims := {}                 # tile -> colours along its left and its right side

## How badly the picture of a tile goes on in that of the one on its right, 0 for not at all. That two stood beside each other in the example
## says little: where blocks lie over each other there, one is cut off.
func _gap(a: int, b: int) -> int:
	var name := a << 16 | b
	if _gaps.has(name): return _gaps[name]
	for id: int in [a, b]: if not _rims.has(id): _rims[id] = [_rim(id, EDGE), _rim(id, CELL - EDGE - 1)]
	var one: PackedVector4Array = _rims[a][1]; var two: PackedVector4Array = _rims[b][0]
	var sum := 0.0
	for i in mini(one.size(), two.size()): sum += (one[i] - two[i]).length()
	var d := sum * 4000.0 / maxi(one.size(), 1)
	_gaps[name] = int(d)
	return _gaps[name]


## One bad place is worse than several that are not quite right.
func _cost(a: int, b: int) -> int:
	var d := _gap(a, b)
	return d + d * d / 100


func _rim(id: int, x: float) -> PackedVector4Array:
	var out := PackedVector4Array()
	var img := _image(_names[id >> 8]); var t := id & 255
	if img == null or img.is_compressed(): return out
	for y in range(int(EDGE) + 1, CELL - int(EDGE), 4):
		var c := img.get_pixel(t % 32 * CELL + int(x), t / 32 * CELL + y)
		out.append(Vector4(c.r * c.a, c.g * c.a, c.b * c.a, c.a))
	return out


## Inside the ground: a shell, a bone or a big stone goes over several tiles. One that was begun and not finished showed half of it, cut off
## straight (picture by Seimy, 28 Dec). So a thing stands there with all of its tiles, or there is plain earth.
const FULL := 127 << 15 | 127 << 8 | 255
const SIDES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var _plain := {}                # tile that is often inside the ground -> how often
var _things := {}               # tile of a thing -> where its other tiles lie, seen from it: place -> tile

func _whole(out: Dictionary, solid: Dictionary, slopes: Dictionary) -> void:
	if _plain.is_empty(): _learn_things()
	if _things.is_empty(): return
	var torn := []; var taken := {}
	for c: Vector2i in out:
		if not _things.has(out[c]): continue
		var rest: Dictionary = _things[out[c]]
		if rest.keys().all(func(d: Vector2i) -> bool: return out.get(c + d, -1) == rest[d]): taken[c] = true
		elif SIDES.all(func(d: Vector2i) -> bool: return solid.has(c + d)): torn.append(c)
	torn.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for c: Vector2i in torn:                    # with room for all of it, it is finished
		if taken.has(c) or not _things.has(out[c]): continue
		var rest: Dictionary = _things[out[c]]
		if not rest.keys().all(func(d: Vector2i) -> bool: return _far(solid, slopes, c + d) == (FULL << 16 | 0xffff) and out.has(c + d) and _free(taken, c + d)): continue
		for d: Vector2i in rest:
			out[c + d] = rest[d]
			taken[c + d] = true
	torn = torn.filter(func(c: Vector2i) -> bool: return not taken.has(c))
	for turn in 2:
		for c: Vector2i in torn:
			var near := SIDES.map(func(d: Vector2i) -> int: return out.get(c + d, -1))
			var best := -1; var least := 99
			for id: int in _plain:
				var n := _seams(id, near)
				if n < least or n == least and _plain[id] > _plain[best]:
					least = n
					best = id
			out[c] = best


## Where rocks lie over each other in the example, the upper edge of one stands in the middle of another, and one can look through beside it. Here
## nothing lies behind it. So a place with ground on all sides gets a tile without holes.
func _close_up(out: Dictionary, solid: Dictionary, slopes: Dictionary) -> void:
	if _plain.is_empty(): _learn_things()
	var full := _plain.keys().filter(func(id: int) -> bool: return not _has_holes(id))
	if full.is_empty(): return
	for c: Vector2i in out:
		if _key(solid, slopes, c) != FULL or not _has_holes(out[c]): continue
		var near := SIDES.map(func(d: Vector2i) -> int: return out.get(c + d, -1))
		var best := -1; var least := 1 << 30
		for id: int in full:
			var n := _seams(id, near) * 200 + (_gap(near[0], id) if near[0] >= 0 else 0) + (_gap(id, near[1]) if near[1] >= 0 else 0)
			if n < least:
				least = n
				best = id
		out[c] = best


var _drops := {}                # upper tile << 16 | the one below it -> how badly the picture goes on, like _gap

func _drop(a: int, b: int) -> int:
	var name := a << 16 | b
	if _drops.has(name): return _drops[name]
	for id: int in [a, b]: if not _brims.has(id): _brims[id] = [_brim(id, EDGE), _brim(id, CELL - EDGE - 1)]
	var one: PackedVector4Array = _brims[a][1]; var two: PackedVector4Array = _brims[b][0]
	var sum := 0.0
	for i in mini(one.size(), two.size()): sum += (one[i] - two[i]).length()
	_drops[name] = int(sum * 4000.0 / maxi(one.size(), 1))
	return _drops[name]


var _brims := {}                # tile -> colours along its upper and its lower side
func _brim(id: int, y: float) -> PackedVector4Array:
	var out := PackedVector4Array()
	var img := _image(_names[id >> 8]); var t := id & 255
	if img == null or img.is_compressed(): return out
	for x in range(int(EDGE) + 1, CELL - int(EDGE), 4):
		var c := img.get_pixel(t % 32 * CELL + x, t / 32 * CELL + int(y))
		out.append(Vector4(c.r * c.a, c.g * c.a, c.b * c.a, c.a))
	return out


## At the end: where the picture still breaks off between two tiles, another tile for the same surroundings that goes on better. Cracks and stones ended
## in the middle of a wall, because each row is chosen from the left to the right.
const BREAKS := 700
func _mend(out: Dictionary, solid: Dictionary, slopes: Dictionary) -> void:
	var kinds := {}
	var look: Array = out.keys()
	for turn in 2:
		var again := {}
		for c: Vector2i in look:
			if not out.has(c) or leaning.has(c) or slopes.has(c) or slopes.has(c + Vector2i.UP) or _things.has(out[c]): continue
			var l: int = out.get(c + Vector2i.LEFT, -1); var r: int = out.get(c + Vector2i.RIGHT, -1); var u: int = out.get(c + Vector2i.UP, -1); var d: int = out.get(c + Vector2i.DOWN, -1)
			var now := _breaks(out[c], l, r, u, d)
			if now.x < BREAKS: continue
			var key := _key(solid, slopes, c)
			if not kinds.has(key):
				var all := {}
				for e: Vector2i in (_inside() if key == FULL else _close.get(key, _nearest(solid, slopes, c))): if not _things.has(_kind(e)): all[_kind(e)] = true
				kinds[key] = all.keys()
			var best: int = out[c]; var least := now.y * 3 / 4; var own := _belongs(out[c], solid, c) - 0.1
			for id: int in kinds[key]:
				var n := _breaks(id, l, r, u, d).y
				if n < least and _belongs(id, solid, c) >= own: least = n; best = id
			if best == out[c]: continue
			out[c] = best
			for n: Vector2i in SIDES: again[c + n] = true
		look = again.keys()
		if look.is_empty(): return


## The worst break around this tile, and all of them together: one bad place counts more than several small ones
func _breaks(id: int, l: int, r: int, u: int, d: int) -> Vector2i:
	var all := [_gap(l, id) if l >= 0 else 0, _gap(id, r) if r >= 0 else 0, _drop(u, id) if u >= 0 else 0, _drop(id, d) if d >= 0 else 0]
	var sum := 0
	for v: int in all: sum += v + v * v / 500
	return Vector2i(all.max(), sum)


var _holes := {}                # tile -> one can look through some of it

func _has_holes(id: int) -> bool:
	if _holes.has(id): return _holes[id]
	var img := _image(_names[id >> 8]); var t := id & 255; var n := 0
	if img != null and not img.is_compressed():
		for y in range(int(EDGE), CELL - int(EDGE), 2):
			for x in range(int(EDGE), CELL - int(EDGE), 2): n += int(img.get_pixel(t % 32 * CELL + x, t / 32 * CELL + y).a < 0.5)
	_holes[id] = n > 3
	return _holes[id]


static func _free(taken: Dictionary, c: Vector2i) -> bool:
	for y in range(-1, 2):
		for x in range(-1, 2):
			if taken.has(c + Vector2i(x, y)): return false
	return true


## Which tiles inside the example belong together: they are rare, and have nearly always the same one beside them.
func _learn_things() -> void:
	var count := {}; var most := 0
	for c: Vector2i in _close.get(FULL, {}): count[_kind(c)] = count.get(_kind(c), 0) + 1
	for id: int in count: most = maxi(most, count[id])
	for id: int in count: if count[id] * 6 >= most: _plain[id] = count[id]
	var all := {}; var deep := {}; var sides := {}          # tile -> how often, whether far inside, side -> neighbour -> how often
	for c: Vector2i in cells:
		var id := _kind(c)
		if _plain.has(id): continue
		all[id] = all.get(id, 0) + 1
		if not deep.has(id) and _far(cells, slope, c) == (FULL << 16 | 0xffff): deep[id] = true
		if not sides.has(id): sides[id] = {}
		for d: Vector2i in SIDES:
			if not sides[id].has(d): sides[id][d] = {}
			sides[id][d][_kind(c + d)] = sides[id][d].get(_kind(c + d), 0) + 1
	var with := {}
	for id: int in deep:
		with[id] = {}
		for d: Vector2i in SIDES:
			for n: int in sides[id][d]:
				if deep.has(n) and sides[id][d][n] * 5 >= all[id] * 4 and sides[n][-d].get(id, 0) * 5 >= all[n] * 4: with[id][d] = n
	for id: int in with:
		if with[id].is_empty(): continue
		var rest := {Vector2i.ZERO: id}
		var look := [Vector2i.ZERO]
		while not look.is_empty() and rest.size() <= 40:
			var at: Vector2i = look.pop_back()
			for d: Vector2i in with[rest[at]]:
				if rest.has(at + d): continue
				rest[at + d] = with[rest[at]][d]
				look.append(at + d)
		_things[id] = rest


const ROUNDS := 2
var _beside := {}               # tile << 16 | the one on its right: they stand like this somewhere in the example
var _below := {}                # tile << 16 | the one below it
var _kinds := {}                # list of cells -> its different tiles


## At the edges, where it is seen: when a tile does not go with its neighbours, another one with the same surroundings that does.
func _smooth(out: Dictionary, lists: Dictionary) -> void:
	var look: Array = lists.keys()
	for i in ROUNDS:
		var again := {}
		for c: Vector2i in look:
			if not lists.has(c): continue
			var near := [out.get(c + Vector2i.LEFT, -1), out.get(c + Vector2i.RIGHT, -1), out.get(c + Vector2i.UP, -1), out.get(c + Vector2i.DOWN, -1)]
			var least := _seams(out[c], near)
			if least == 0: continue
			var list: Dictionary = lists[c]
			if not _kinds.has(list):
				var all := {}
				for e: Vector2i in list: all[_kind(e)] = true
				_kinds[list] = all.keys()
			for id: int in _kinds[list]:
				var n := _seams(id, near)
				if n < least:
					least = n
					out[c] = id
					for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]: again[c + d] = true
			if least > 0: again[c] = true
		look = again.keys()
		if look.is_empty(): return


func _seams(id: int, near: Array) -> int:
	return int(near[0] >= 0 and not _beside.has(near[0] << 16 | id)) + int(near[1] >= 0 and not _beside.has(id << 16 | near[1])) \
		+ int(near[2] >= 0 and not _below.has(near[2] << 16 | id)) + int(near[3] >= 0 and not _below.has(id << 16 | near[3]))


const NONE := Vector2i.MAX
const ANY := -2
var _places := {}               # list of cells -> [tile on the left, tile above] -> those of them that have these


## Which cell of the list goes on best where the neighbours on the left and above were taken from.
func _fitting(list: Dictionary, left: Vector2i, up: Vector2i, chance: int) -> Vector2i:
	var a := _kind(left) if left != NONE else -1
	var b := _kind(up) if up != NONE else -1
	if left != NONE and list.has(left + Vector2i.RIGHT) and _kind(left + Vector2i(1, -1)) == b: return left + Vector2i.RIGHT
	if up != NONE and list.has(up + Vector2i.DOWN) and _kind(up + Vector2i(-1, 1)) == a: return up + Vector2i.DOWN
	if not _places.has(list): _places[list] = _by_sides(list)
	var by: Dictionary = _places[list]
	for want: Vector2i in [Vector2i(a, b), Vector2i(ANY, b), Vector2i(a, ANY)]:
		if want.x == -1 and want.y == ANY or want.x == ANY and want.y == -1 or not by.has(want): continue
		return by[want][chance % by[want].size()]
	return by[Vector2i(ANY, ANY)][chance % list.size()]


func _by_sides(list: Dictionary) -> Dictionary:
	var out := {}
	for c: Vector2i in list:
		var a := _kind(c + Vector2i.LEFT); var b := _kind(c + Vector2i.UP)
		for k: Vector2i in [Vector2i(a, b), Vector2i(a, ANY), Vector2i(ANY, b), Vector2i(ANY, ANY)]:
			if not out.has(k): out[k] = []
			out[k].append(c)
	return out


## The tile of a cell of the example, -1 for none. All kinds of one tile count as the same.
func _kind(c: Vector2i) -> int:
	var id: int = cells.get(c, -1)
	return _same.get(id, id)


var _same := {}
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
