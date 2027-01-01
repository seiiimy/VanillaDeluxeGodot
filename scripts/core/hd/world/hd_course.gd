class_name HdCourse
extends RefCounted
## Reads one area of a course from the player's ROM files into a map of tile ids (16 x 16 pixel cells, y down, the ids of
## the game itself). The live game delivers the same ids, so the scenery does not care where the map comes from.
## files: a function that takes a path like "/course/A01_1.bin" and returns the bytes as stored in the ROM.
## tables: per kind ("unt", "unt_hd", "chk") the file names by tileset number, see RomStore.level_table.

## Number of a tileset -> colour of its common blocks (gBg1ScreenPaletteIndices, core/game/src/ov000/tile_map_view_display_layers.cpp)
const BLOCKS := {1: "blue", 3: "blue", 7: "orange", 17: "silver", 18: "silver", 23: "silver", 29: "blue", 31: "orange", 35: "blue", 36: "blue", 37: "orange", 38: "orange",
	39: "blue", 45: "blue", 47: "blue", 49: "blue", 58: "blue", 61: "blue", 73: "blue"}
const COMMON := ["/BG_unt/A_J_jyotyu.bin", "/BG_unt/A_J_jyotyu_hd.bin", ""]
const EXTRA := ["/BG_unt/I_S_nohara.bin", "/BG_unt/I_S_nohara_hd.bin", "/BG_chk/NoHaRaSubUnitChangeData.bin"]
const FIRST_ID := [0, 256, 1024]

var cells := {}          ## Vector2i -> tile id
var behaviour := {}      ## tile id -> the game's tile value (0 = not solid)
var tileset := ""        ## name of the ground tileset, "nohara" for grassland
var blocks := ""         ## colour of the common blocks, see HdTheme.with_blocks
var views: Array[Rect2i] = []  ## camera areas in level pixels
var turned: Array[Rect2i] = []  ## rooms lying turned over beside the real one: a ? switch turns that one over, and these are shown (World 8)
var start := Vector2(-1, -1)   ## where the level begins, level pixels, y down. x -1 = not known
var back := -1           ## picture numbers of the two backgrounds
var cave_from := -1.0    ## below this line of the level, y down, its background is a cave, see HdCave. -1 = it is the same everywhere
var front := -1
var pictures: HdPictures  ## for tiles without an own shape
var files := Callable()   ## reads a file of the player's ROM
var models: Array[String] = []  ## names of the DS models that its enemies and things need, those near the beginning first
var _objects := []

## Two levels of the desert have one tall background: open desert above, a cave below. Where it begins was measured in the running game: the
## picture goes up and down with the level one to one (2-4: its line 0 is line 272 of the level, 2-5: 256), and the cave begins in line 248.
const CAVES := {"B04_1": 520.0, "B05_2": 504.0, "B07_2": 507.0}


static func open(area: String, files: Callable, tables: Callable) -> HdCourse:
	var c := HdCourse.new()
	c.files = files
	var data: PackedByteArray = files.call("/course/%s.bin" % area)
	if data.size() < 112: return null
	var block := func(i: int) -> PackedByteArray:
		var at := data.decode_u32(i * 8)
		return data.slice(at, at + data.decode_u32(i * 8 + 4))
	var ground: PackedByteArray = block.call(3)
	var number := ground.decode_u16(4)
	var unit: String = tables.call("unt", number)
	c.blocks = BLOCKS.get(number, "")
	c.tileset = unit.get_file().get_basename().get_slice("_M_", 1)
	var sets := [COMMON, [unit, tables.call("unt_hd", number), tables.call("chk", number)], EXTRA]
	for i in 3:
		c._objects.append(_read_objects(NdsRom.lz77(files.call(sets[i][0])), NdsRom.lz77(files.call(sets[i][1]))))
		if sets[i][2] == "": continue
		var values := NdsRom.lz77(files.call(sets[i][2]))
		for k in values.size() / 4:
			var x := values.decode_u32(k * 4)
			if x: c.behaviour[FIRST_ID[i] + k] = x
	c.pictures = HdPictures.new(files, HdPictures.SETS.map(func(k): return tables.call(k, number)))
	c.back = (block.call(2) as PackedByteArray).decode_u16(2)
	c.cave_from = CAVES.get(area, -1.0)
	c.front = (block.call(4) as PackedByteArray).decode_u16(2)
	var view: PackedByteArray = block.call(7)
	for k in range(0, view.size() - 15, 16):
		c.views.append(Rect2i(view.decode_u16(k), view.decode_u16(k + 2), view.decode_u16(k + 4), view.decode_u16(k + 6)))
	var doors: PackedByteArray = block.call(5)          # 20 bytes each. The first one is the start of the level
	if doors.size() >= 20: c.start = Vector2(doors.decode_u16(0), doors.decode_u16(2))
	c.models = _models_of(block.call(6), c.start)
	c._place(files.call("/course/%s_bgdat.bin" % area))
	c._find_turned()
	c._fill_beside()
	c.behaviour[2001] = 0x80000   # HdFeed.RED_BLOCK
	c.behaviour[2002] = 0x20004   # HdFeed.BLUE_COIN
	if c.tileset == "obakeyasiki":   # steps that only a switch brings: the game takes them away at the start
		for at: Vector2i in c.cells.keys():
			if c.cells[at] in [436, 447]: c.cells.erase(at)
	return c


const LevelModels := preload("res://scripts/core/hd/wii/level_models.gd")
static func _models_of(things: PackedByteArray, from: Vector2) -> Array[String]:
	var far := {}                     # model -> how far from the beginning, tiles
	for k in range(0, things.size() - 11, 12):
		var type := things.decode_u16(k)
		if type == 0xffff: break
		if not LevelModels.OF.has(type): continue
		var away := Vector2(things.decode_u16(k + 2), things.decode_u16(k + 4)).distance_to(from / 16.0) if from.x >= 0.0 else float(k)
		for n: String in LevelModels.OF[type]: far[n] = minf(far.get(n, INF), away)
	var out: Array[String] = []
	out.assign(far.keys())
	out.sort_custom(func(a: String, b: String) -> bool: return far[a] < far[b])
	return out


## The same from the running game: tileset = name like "nohara", ids and values row by row from the cell at, as in
## WideTile.tile and WideTile.behaviour of core/hw/wide.h.
static func from_tiles(name: String, at: Vector2i, cols: int, ids: PackedInt32Array, values: PackedInt32Array, view: Rect2i) -> HdCourse:
	var c := HdCourse.new()
	c.tileset = name
	c.views = [view]
	for i in ids.size():
		if ids[i] == 0: continue
		c.cells[at + Vector2i(i % cols, i / cols)] = ids[i]
		if values[i]: c.behaviour[ids[i]] = values[i]
	return c


## A camera area with exactly the same solid cells once more beside it, turned over, where no camera goes.
func _find_turned() -> void:
	for v in views:
		var other := Rect2i(v.position + Vector2i(v.size.x, 0), v.size)
		if v.size.x > 1024 or views.any(func(w: Rect2i) -> bool: return w.intersects(other)): continue
		var from := v.position / 16; var size := v.size / 16
		var same := 0; var all := 0
		for y in size.y: for x in size.x:
			var here := cells.has(from + Vector2i(x, y))
			if here: all += 1
			if here and cells.has(from + Vector2i(size.x * 2 - 1 - x, size.y - 1 - y)): same += 1
		if all > 20 and same * 10 >= all * 9: turned.append(other)


## A level that is a ring sideways: its ends are laid on again on the other side, as far as a wide picture can look.
const BEYOND := 40
var ring := 0

func make_ring(width: int) -> void:
	ring = width
	for c: Vector2i in cells.keys():
		if c.x < 0 or c.x >= width: continue
		for k in range(-ceili(float(BEYOND) / width), ceili(float(BEYOND) / width) + 1):      # a ring can be narrower than that: 8-6 has 16 tiles
			var at := c.x + k * width
			if k != 0 and at >= -BEYOND and at < width + BEYOND: cells[Vector2i(at, c.y)] = cells[c]


## About the middle of the picture at the start of the level: inside the camera zone of that place.
func first_view() -> Vector2:
	if start.x < 0.0: return Vector2(-1, -1)
	for z in views:
		if not Rect2(z).has_point(start): continue
		var half := Vector2(minf(128.0, z.size.x / 2.0), minf(96.0, z.size.y / 2.0))
		return start.clamp(Vector2(z.position) + half, Vector2(z.end) - half)
	return start


## A room as wide as the picture of the DS, with a wall from top to bottom on a side: in a wide picture the wall goes on behind it. There the
## level has nothing, so one saw a single row of stones and the wallpaper again (report of 28 Dec, the house of Toadsworth).
const ROOM := 288
const ON := 10                  # cells
const STONE := 27               # the common block that is always solid: their numbers are not in the list of values
var fill := {}                  # cells that only the wide picture has

func _fill_beside() -> void:
	for v: Rect2i in views:
		if v.size.x > ROOM: continue
		var top := v.position.y >> 4; var end := (v.end.y + 15) >> 4
		for side: int in [-1, 1]:
			var x := v.position.x >> 4 if side < 0 else ((v.end.x + 15) >> 4) - 1
			var wall := func(at: int) -> bool:
				for y in range(top, end):
					var id: int = cells.get(Vector2i(at, y), 0)
					if id != STONE and behaviour.get(id, 0) == 0: return false
				return true
			if not wall.call(x):              # it stands just outside of the picture of the DS
				x += side
				if not wall.call(x): continue
			while wall.call(x + side): x += side
			for n in range(1, ON + 1):
				for y in range(top, end):
					var c := Vector2i(x + side * n, y)
					if cells.has(c) or views.any(func(o: Rect2i) -> bool: return o.has_point(c * 16 + Vector2i(8, 8))): continue
					fill[c] = cells[Vector2i(x, y)]
	cells.merge(fill)


## The same change of a tile at every place that shows it.
func all_around(changes: Dictionary) -> Dictionary:
	for c: Vector2i in fill: changes.erase(c)         # the game has nothing there
	if ring == 0: return changes
	var out := {}
	# The game has its tiles once. Beside them it has nothing, and that is no change: the ground of 8-6 went away and came back with every look at it, so it
	# was there or not by chance, most of all after a change of the look (reports of 1 Jan 2027)
	for c: Vector2i in changes:
		if c.x < 0 or c.x >= ring: continue
		for k in range(-ceili(float(BEYOND) / ring), ceili(float(BEYOND) / ring) + 1):
			var at := c.x + k * ring
			if at >= -BEYOND and at < ring + BEYOND: out[Vector2i(at, c.y)] = changes[c]
	return out


func _place(list: PackedByteArray) -> void:
	for i in range(0, list.size() - 9, 10):
		var type := list.decode_u16(i)
		if type == 0xffff: break
		if type == 0x1fff: continue
		var at := Vector2i(list.decode_s16(i + 2), list.decode_s16(i + 4))   # may begin left of the level or above it
		var size := Vector2i(list.decode_u16(i + 6), list.decode_u16(i + 8))
		if size.x >= 0x1000 or size.y >= 0x1000: continue
		var kind := mini(type >> 12, 2)
		if type & 0xfff >= _objects[kind].size(): continue
		var o: Dictionary = _objects[kind][type & 0xfff]
		if o.head: _put_slope(o, Rect2i(at, size))
		else: _put_block(o.rows[0], Rect2i(at, size))


# An object is a list of rows, a row a list of [flags, id]. Flag 1: this part repeats sideways, 2: this row repeats downwards,
# 4: stands once. head 0x80 to 0x83 is a slope: rows[0] are its steps, rows[1] what lies on one side of a step, rows[2] on the other.
# The newer games write 0x90 to 0x93: there rows[1] lies below each step, or above it at a ceiling (_put_leaning).
static func _read_objects(data: PackedByteArray, starts: PackedByteArray) -> Array:
	var out := []
	for o in starts.size() / 4:
		var i := starts.decode_u16(o * 4)
		var head := data[i] if i < data.size() and data[i] & 0xec == 0x80 else 0
		var rows := [[], [], []]
		var part := 0
		var row := []
		while i < data.size() and data[i] != 0xff:
			if data[i] == 0xfe:
				rows[part].append(row)
				row = []
				i += 1
			elif data[i] & 0x80:
				part = {0x84: 1, 0x85: 2}.get(data[i], 0)
				rows[part] = []
				row = []
				i += 1
			else:
				row.append([data[i], data[i + 1] | data[i + 2] << 8])
				i += 3
		out.append({"head": head, "rows": rows})
	return out


func _put(at: Vector2i, id: int) -> void:
	if at.x < 0 or at.y < 0 or at.x >= 0x200 or at.y >= 0x100: return
	if id >= 1 and id <= 6: return   # only marks the place, the tile stays
	cells[at] = id


# One row, count tiles wide from x on. from_right: what stands once is counted from the right end.
func _put_row(row: Array, x: int, y: int, count: int, from_right := false) -> void:
	var n := row.size()
	if n == 0: return
	var first := 0
	while first < n and row[first][0] & 1 == 0: first += 1
	if first < n:   # a repeating part, with a start and an end
		var last := first
		while last < n and row[last][0] & 1: last += 1
		for k in count:
			var t: int
			if k < first: t = k
			elif k < count - (n - last) or last == n: t = first + (k - first) % (last - first)
			else: t = last + (k - maxi(first, count - (n - last))) % (n - last)
			_put(Vector2i(x + k, y), row[t][1])
		return
	var tiles := row.duplicate()
	if from_right: tiles.reverse()
	var start := 0
	while start < n and tiles[start][0] == 4: start += 1
	var end := start   # tiles between start and end repeat
	while end < n and tiles[end][0] != 4: end += 1
	var stop := count - (n - end)
	for k in count:
		var t := k
		if k >= start:
			if start == n: break
			t = start + (k - start) % (end - start) if end == n or k < stop else end + k - maxi(start, stop)
		if t >= n: break
		_put(Vector2i(x + (count - 1 - k if from_right else k), y), tiles[t][1])


func _put_block(rows: Array, box: Rect2i) -> void:
	var n := rows.size()
	var again := func(r: Array) -> bool: return r.is_empty() or r[0][0] & 2 != 0
	var first := 0
	while first < n and not again.call(rows[first]): first += 1
	var last := first
	while last < n and again.call(rows[last]): last += 1
	for y in box.size.y:
		var r := y % maxi(n, 1)
		if first < n:
			if y < first: r = y
			elif y < box.size.y - (n - last): r = first + (y - first) % (last - first)
			else: r = last + y - maxi(first, box.size.y - (n - last))
		if r < n: _put_row(rows[r], box.position.x, box.position.y + y, box.size.x)


# The slopes of the newer games: as many steps as go in, each with its second row right behind it, on the side of the ground.
func _put_leaning(o: Dictionary, box: Rect2i) -> void:
	var step: Array = o.rows[0]; var behind: Array = o.rows[1]
	var wide: int = step[0].size(); var high := step.size()
	var falls: bool = o.head & 2; var from_right: bool = o.head & 1
	for n in mini(box.size.x / wide, (box.size.y - behind.size()) / high):
		var x := box.size.x - wide * (n + 1) if from_right else wide * n
		var y := behind.size() + high * n if falls else box.size.y - behind.size() - high * (n + 1)
		for part: Array in [[behind, y - behind.size() if falls else y + high], [step, y]]:
			for i in part[0].size():
				for k in part[0][i].size(): _put(box.position + Vector2i(x + k, part[1] + i), part[0][i][k][1])


# head 0x80: climbs from the lower left, 0x81 from the lower right, 0x82 falls from the upper left, 0x83 from the upper right.
func _put_slope(o: Dictionary, box: Rect2i) -> void:
	var step: Array = o.rows[0]
	if step.is_empty() or step[-1].is_empty(): return
	if o.head & 0x10:
		_put_leaning(o, box)
		return
	var wide: int = step[-1].size()
	var up: bool = o.head < 0x82
	var from_right: bool = o.head & 1
	var x := box.size.x - wide if from_right else 0
	var done := 0
	while done < box.size.y:
		for i in step.size():   # counted from the end the slope starts at
			var y := box.size.y - 1 - done - i if up else done + i
			if y < 0 or y >= box.size.y: break
			var row: Array = step[step.size() - 1 - i if up else i]
			for k in row.size():
				if x + k >= 0 and x + k < box.size.x: _put(box.position + Vector2i(x + k, y), row[k][1])
			for side in 2:   # 1: where the slope began, 2: ahead of it
				var rows: Array = o.rows[side + 1]
				if rows.is_empty(): continue
				var fill: Array = rows[posmod(-1 - i, rows.size()) if up else i % rows.size()]
				var left := (side == 1) == from_right
				var count := x if left else box.size.x - x - wide
				if count > 0: _put_row(fill, box.position.x if left else box.position.x + maxi(x + wide, 0), box.position.y + y, mini(count, box.size.x), side == 1 and from_right)
		x += -wide if from_right else wide
		done += step.size()
