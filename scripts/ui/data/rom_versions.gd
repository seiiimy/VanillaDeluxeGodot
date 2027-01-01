class_name RomVersions
## Other versions of the DS game. The port is made from the code of the USA version, and that code knows its files by their number. The
## Chinese version (iQue, A2DC) and the Japanese one (A2DJ) have the same files with other texts, pictures and fonts, in another order. When the player chooses one,
## it is put into the order of the USA version once, and the result is what the game keeps and starts. Files are found by their names.
##
##   var r := RomVersions.to_usa(bytes)      {ok, bytes, notes}. notes: what was not found, for reports\rom.txt. Slow: use a thread
##
## What lies inside the program of the DS game (menu and text archives, some packed pictures) has other places and sizes there. It gets a
## list of its own behind the files: core/platform/sys_romdata.cpp reads it.

const OTHERS := {"A2DC": "iQue, China", "A2DJ": "Japan"}
const UNTRIED := ["A2DJ"]               # made ready without such a game at hand: the player is told so, and asked to report what is wrong
const LIST := "res://data/ds_names.json"
const FILES := 1957                      # of the USA version, without the parts of the program
const MARK := 0x1f8                      # in the header, free in every DS game: "VDX1" and the place of the list
const MADE := 4                          # which state of to_usa() made a file, in row MADE_ROW of the list. 2: with the pictures of the minigames (1.0.96), 3: without filler (1.0.98), 4: with the places of the letters (1.0.992)
const MADE_ROW := 1000                   # the core looks for its rows by number and passes over this one
## Tables of the first program part, see RomStore.OV0_TABLES. They keep their distances in every version, so the first one leads to all.
const TABLE_FIRST := "unt_hd"
const TABLE_ROWS := 76
## Numbers of the packed pictures in the list: 3 + place in kData (sys_romdata.cpp). The buttons hang on one table of 44 pointers.
const BUTTONS := [27, 22, 35, 30, 17, 33, 34, 29, 28, 24, 25, 8, 32, 31, 39, 38, 36, 19, 7, 5, 23, 26, 13, 21, 6, 14, 14, 14, 14, 20, 20, 20, 20, 20, 20, 20,
	10, 9, 11, 16, 12, 18, 15, 37]


static func to_usa(rom: PackedByteArray) -> Dictionary:
	rom = tidy(rom)                      # the new parts have the same places then, whoever copied the game
	var notes := PackedStringArray()
	var out := {"ok": false, "bytes": PackedByteArray(), "notes": notes}
	var from := NdsRom.new()
	if from.open(rom) != "": return out
	var list = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if not list is Dictionary: return out
	notes.append("game code %s, %d bytes, sum %s" % [from.game_code, rom.size(), _sum(rom)])
	# ---- which file is which
	var mine := {}                       # check number of the name -> path
	for p: String in from._paths: mine[number(p)] = p
	for p: String in from._paths:        # the folder of the region may have any name
		for n in _elsewhere(p): if not mine.has(n): mine[n] = p
	var first: int = list.first
	var paths := PackedStringArray()     # in the order of the USA version, "" = this version has no such file
	for n in list.files: paths.append(mine.get(int(n), ""))
	var lost := 0
	for i in paths.size():
		if paths[i] == "": lost += 1; notes.append("file %d of the USA version is not there" % i)
	notes.append("%d files, %d of %d found" % [from._paths.size(), paths.size() - lost, paths.size()])
	if lost > paths.size() / 20: return out
	var whole := StreamPeerBuffer.new()  # everything new goes behind the old file
	whole.big_endian = false
	var base := rom.size()
	var put := func(d: PackedByteArray) -> int:
		while whole.get_position() & 511: whole.put_u8(0)
		var at := base + whole.get_position()
		whole.put_data(d)
		return at
	# ---- where the files are
	var fat := PackedByteArray()
	fat.resize((first + paths.size()) * 8)
	var old_fat := NdsRom.u32(rom, 0x48); var parts := NdsRom.u32(rom, 0x54) / 32
	for i in paths.size():
		if paths[i] == "": continue
		var id: int = from._paths[paths[i]]
		var a := NdsRom.u32(rom, old_fat + id * 8); var b := NdsRom.u32(rom, old_fat + id * 8 + 4)
		if a > b or b > rom.size():
			notes.append("the file ends too early, %s is not whole" % paths[i])
			return out
		var want: Array = list.packs.get(str(int(list.files[i])), [])
		if not want.is_empty():          # an archive: its files have numbers, too
			var pack := rom.slice(a, b)
			var sorted := _sort_archive(pack, want, notes, paths[i])
			if sorted != pack: a = put.call(sorted); b = a + sorted.size()
		fat.encode_u32((first + i) * 8, a); fat.encode_u32((first + i) * 8 + 4, b)
	# ---- the program parts. Only the first one is read by number, for its tables of level pictures
	var table := PackedByteArray()
	table.resize(first * 32)
	for k in mini(parts, first):
		for x in 32: table[k * 32 + x] = rom[NdsRom.u32(rom, 0x50) + k * 32 + x]
		var id := table.decode_u32(k * 32 + 24)
		for x in 8: fat[k * 8 + x] = rom[old_fat + id * 8 + x]
		table.encode_u32(k * 32 + 24, k)
	var levels := _level_tables(from, paths, first, notes)
	if levels.is_empty(): return out
	var at: int = put.call(levels)
	fat.encode_u32(0, at); fat.encode_u32(4, at + levels.size())
	table.encode_u32(8, levels.size()); table.encode_u32(28, 0)
	# ---- what is inside the program
	var inside := _inside(from, list, notes)
	if not (inside.has(0) and inside.has(1) and inside.has(2)): return out
	for i in KINDS.message.size():       # without its texts and fonts the game does not start
		if KINDS.message[i] != "" and not _has_file(inside[1], i): notes.append("no text or font for file %d" % i); return out
	var rows := PackedInt32Array([inside.size() + 1, MADE_ROW, MADE, 0])
	for n: int in inside: rows.append_array(PackedInt32Array([n, put.call(inside[n]), inside[n].size()]))
	var places: int = put.call(rows.to_byte_array())
	var names := _name_table(paths, first)
	var names_at: int = put.call(names); var fat_at: int = put.call(fat); var table_at: int = put.call(table)
	put.call(PackedByteArray())
	var bytes := rom.duplicate()
	bytes.append_array(whole.data_array)
	for i in 4: bytes[0x0c + i] = "A2DE".unicode_at(i); bytes[MARK + i] = "VDX1".unicode_at(i)
	bytes.encode_u32(MARK + 4, places)
	for v in [[0x40, names_at], [0x44, names.size()], [0x48, fat_at], [0x4c, fat.size()], [0x50, table_at], [0x54, table.size()]]: bytes.encode_u32(v[0], v[1])
	notes.append("decides the game: %s" % [play_parts(bytes)])       # the USA version: course 54a72fc3, enemy f8dbf3f6, map 66e48d47, player 58ed9764, obj 68912767, BG_chk d1c8d9e8, BG_unt ebf7423d, BG_pnl 025cf03f, music 0149f01b. What is another number there is why the two cannot play together
	out.ok = true
	out.bytes = bytes
	return out


## False when a file that to_usa() made has no texts or fonts: up to 1.0.5 they were not found when the folder of the region had another
## name, and the game stopped at its start. RomCheck.mend() puts that right.
static func is_whole(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 0x200: return false
	f.seek(MARK)
	if f.get_buffer(4).get_string_from_ascii() != "VDX1": return true
	f.seek(f.get_32())
	var count := f.get_32()
	if count > 64: return false
	var rows := f.get_buffer(count * 12)
	var made := 1
	for i in rows.size() / 12: if rows.decode_u32(i * 12) == MADE_ROW: made = rows.decode_u32(i * 12 + 4)
	if made < 2 and _has_empty_pictures(f): return false
	for i in rows.size() / 12:
		if rows.decode_u32(i * 12) != 1: continue
		f.seek(rows.decode_u32(i * 12 + 4))
		var pack := f.get_buffer(rows.decode_u32(i * 12 + 8))
		if _archive_names(pack).is_empty(): return false
		for k in KINDS.message.size():
			if KINDS.message[k] != "" and not _has_file(pack, k): return false
		return true
	return false


# A file in one of the archives of the minigames is empty: up to 1.0.95 their folder of the region was not found.
static func _has_empty_pictures(f: FileAccess) -> bool:
	f.seek(0x48)
	var fat := f.get_32()
	var list = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if not list is Dictionary: return false
	for i in list.files.size():
		if not list.packs.has(str(int(list.files[i]))): continue
		f.seek(fat + (int(list.first) + i) * 8)
		var a := f.get_32(); var b := f.get_32()
		f.seek(a)
		if b - a < 32 or f.get_buffer(4).get_string_from_ascii() != "NARC": continue
		f.seek(a + 24)
		var count := f.get_16()
		f.seek(a + 28)
		for k in mini(count, 200): if f.get_32() == f.get_32(): return true
	return false


## The game as it was before to_usa(): that only writes behind it and into its header. What it wrote over there follows from the order in which every DS
## game is put together: program, its table of parts, second program, names, places. Empty when something does not fit.
static func restored(kept: PackedByteArray) -> PackedByteArray:
	if not is_made(kept): return PackedByteArray()
	var rom := kept.duplicate()
	var whole := 0x20000 << rom[0x14]
	if whole > 0 and rom.size() > whole: rom.resize(whole)
	var u := func(o: int) -> int: return rom.decode_u32(o) if o >= 0 and o + 4 <= rom.size() else -1
	var second: int = u.call(0x30) + u.call(0x3c); var program: int = u.call(0x20) + u.call(0x2c)
	for names: int in [(second + 3) & ~3, (second + 511) & ~511]:
		if names + 8 > rom.size(): continue
		var folders := rom.decode_u16(names + 6); var first := rom.decode_u16(names + 4)
		if folders == 0 or folders > 4096 or u.call(names) != folders * 8 or first == 0: continue
		var end := names; var files := 0
		for k in folders:
			var o: int = names + u.call(names + k * 8); var id := rom.decode_u16(names + k * 8 + 4)
			while o < rom.size() and rom[o] != 0:
				if rom[o] & 128 == 0: id += 1
				o += 1 + (rom[o] & 127) + (2 if rom[o] & 128 else 0)
			end = maxi(end, o + 1); files = maxi(files, id)
		for places: int in [(end + 3) & ~3, (end + 511) & ~511]:
			if places + files * 8 > rom.size(): continue
			var good := files > first
			for k in files: if u.call(places + k * 8) > u.call(places + k * 8 + 4) or u.call(places + k * 8 + 4) > rom.size() or u.call(places + k * 8) < program: good = false; break
			if not good: continue
			for parts: int in [program, program + 12, (program + 3) & ~3, (program + 15) & ~3, (program + 511) & ~511, (program + 12 + 511) & ~511]:
				if range(first).all(func(k: int) -> bool: return u.call(parts + k * 32) == k and u.call(parts + k * 32 + 24) < first):
					for v in [[0x40, names], [0x44, end - names], [0x48, places], [0x4c, files * 8], [0x50, parts], [0x54, first * 32], [MARK, 0], [MARK + 4, 0]]: rom.encode_u32(v[0], v[1])
					return rom
	return PackedByteArray()


## How many files of the USA version this game does not have, by name. A translation has them all. A mod that brings its own levels has thrown some
## away and put others in their places: the port asks for them by number, and the game ends without a word (report of 29 Dec: 139 were gone).
static func missing(rom: PackedByteArray) -> int:
	var from := NdsRom.new()
	var list = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if from.open(rom) != "" or not list is Dictionary: return 0
	var there := {}
	for p: String in from._paths: there[number(p)] = true
	return list.files.filter(func(n: Variant) -> bool: return not there.has(int(n))).size()


## The kept game has as many files as the USA version. Up to 1.0.94 a mod with others could be kept, too.
static func fits(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 0x200: return false
	f.seek(0x4c)
	var rows := f.get_32() / 8
	f.seek(0x54)
	return rows == FILES + f.get_32() / 32


## The same game copied by two programs is not the same file: behind the last part stands filler, or nothing, and the first 2 KB of the program are
## readable in one and in the console's cipher in the other. The port never looks at either. But online every PC goes on with the memory of the
## host, and in it is written where the files lie: so all must have the same places, and a room compares same_game() (Discord, 30 Dec 2026).
const USA_GAME := "d872222617978fcdacc24b2c4692f1a05ea8d675"
const USA_SIZE := 0x2000000
const CIPHER := [0x4000, 0x4800]


## Where the last part of the game ends. All of the file when that is not clear.
static func _end(rom: PackedByteArray) -> int:
	if rom.size() < CIPHER[1] or is_made(rom): return rom.size()
	var end := rom.decode_u32(0x80); var fat := rom.decode_u32(0x48); var rows := rom.decode_u32(0x4c) / 8
	if end < CIPHER[1] or rows > 65536 or fat + rows * 8 > rom.size(): return rom.size()
	for i in rows: end = maxi(end, rom.decode_u32(fat + i * 8 + 4))
	return mini(end, rom.size())


## The game without filler, up to the next 512 bytes.
static func tidy(rom: PackedByteArray) -> PackedByteArray:
	var end := _end(rom)
	return _filled(rom.slice(0, end), end + 511 & ~511)


static func _filled(rom: PackedByteArray, size: int) -> PackedByteArray:
	if size <= rom.size(): return rom
	var rest := PackedByteArray()
	rest.resize(size - rom.size())
	rest.fill(255)
	rom.append_array(rest)
	return rom


## The number two PCs compare before they play together.
static func same_game(rom: PackedByteArray) -> String:
	var d := rom.slice(0, _end(rom))
	for i in range(CIPHER[0], mini(CIPHER[1], d.size())): d[i] = 0
	return _sum(d)


## What decides how the game goes: levels, enemies and their movements, players, the rules of the tiles, and the notes of the music, because Koopas dance to
## it. Texts, pictures, menus and voices may be others. With the same numbers here a USA and a Japanese game are the same game online (Seimy, 31 Dec 2026).
const PLAY_FOLDERS := ["course", "enemy", "map", "player", "obj", "BG_chk", "BG_unt", "BG_pnl"]

static func play_parts(rom: PackedByteArray) -> Dictionary:
	var out := {}
	var from := NdsRom.new()
	if from.open(rom) != "": return out
	var files := {}                      # folder -> [[number of the name, path]]. The order of the files is another one in each version
	for p: String in from._paths:
		var folder := p.trim_prefix("/").get_slice("/", 0)
		if folder in PLAY_FOLDERS:
			if not files.has(folder): files[folder] = []
			files[folder].append([number(p), p])
	for folder: String in PLAY_FOLDERS:
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA1)
		var list: Array = files.get(folder, [])
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for f: Array in list:
			var d := _shape_of(from.get_file(f[1]))
			var head := PackedByteArray(); head.resize(16); head.encode_s64(0, f[0]); head.encode_s64(8, d.size())
			h.update(head)
			if d.size(): h.update(d)
		out[folder] = h.finish().hex_encode().left(8)
	out["music"] = _notes_of(from.get_file("/sound_data.sdat"))
	return out


## A model without its pictures: another paint changes nothing in the game. A file of pictures only is empty here
static func _shape_of(d: PackedByteArray) -> PackedByteArray:
	if d.size() < 0x18: return d
	match d.slice(0, 4).get_string_from_ascii():
		"BTX0": return PackedByteArray()
		"BMD0":
			for i in d.decode_u16(0xe):
				var at := d.decode_u32(0x10 + i * 4) if 0x14 + i * 4 <= d.size() else d.size()
				if at + 8 <= d.size() and d.slice(at, at + 4).get_string_from_ascii() == "MDL0": return d.slice(at, mini(at + d.decode_u32(at + 4), d.size()))
	return d


## The pieces of music in a sound archive, without the instruments
static func _notes_of(sdat: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA1)
	if sdat.size() > 0x28 and sdat.slice(0, 4).get_string_from_ascii() == "SDAT":
		var fat := sdat.decode_u32(0x20)
		if fat + 12 <= sdat.size():
			for i in mini(sdat.decode_u32(fat + 8), (sdat.size() - fat - 12) / 16):
				var at := sdat.decode_u32(fat + 12 + i * 16); var size := sdat.decode_u32(fat + 16 + i * 16)
				if size > 4 and at + size <= sdat.size() and sdat.slice(at, at + 4).get_string_from_ascii() == "SSEQ": h.update(sdat.slice(at, at + size))
	return h.finish().hex_encode().left(8)


## The same of the USA version
const USA_PLAY := {"course": "54a72fc3", "enemy": "c44deed6", "map": "6754f27f", "player": "58ed9764", "obj": "68912767", "BG_chk": "d1c8d9e8", "BG_unt": "ebf7423d", "BG_pnl": "025cf03f", "music": "0149f01b"}
## The other versions that Nintendo made have the same levels. When these are equal to the last byte, a small difference in a model or in the music does not
## keep two players apart: both PCs compare the game itself all the time they play, and say so when it goes another way.
const LEVELS := ["course", "BG_chk", "BG_unt"]

static func same_play(rom: PackedByteArray) -> String:
	var parts := play_parts(rom)
	if (is_made(rom) or OTHERS.has(rom.slice(0xc, 0x10).get_string_from_ascii())) and LEVELS.all(func(k: String) -> bool: return parts.get(k, "") == USA_PLAY[k]): parts = USA_PLAY
	return _sum(JSON.stringify(parts, "", true).to_utf8_buffer()) if not parts.is_empty() else same_game(rom)


## The USA version as every PC keeps it, when this is that game, however it was copied. Else empty.
static func usa(rom: PackedByteArray) -> PackedByteArray:
	return _filled(rom.slice(0, _end(rom)), USA_SIZE) if same_game(rom) == USA_GAME else PackedByteArray()


## Which state of to_usa() made the kept file. MADE when it did not come from there.
static func made(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 0x200: return MADE
	f.seek(MARK)
	if f.get_buffer(4).get_string_from_ascii() != "VDX1": return MADE
	f.seek(f.get_32())
	for i in mini(f.get_32(), 64):
		var row := f.get_buffer(12)
		if row.size() == 12 and row.decode_u32(0) == MADE_ROW: return row.decode_u32(4)
	return 1


## Made by to_usa().
static func is_made(rom: PackedByteArray) -> bool: return rom.size() > 0x200 and rom.slice(MARK, MARK + 4).get_string_from_ascii() == "VDX1"


static func _sum(d: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA1)
	h.update(d)
	return h.finish().hex_encode()


## Check number of a name (FNV-1a), as in tools/names/make_ds_names.py. A folder of three capital letters is the region and counts as USA.
static func number(path: String) -> int:
	var parts := path.trim_prefix("/").split("/")
	for i in parts.size() - 1:
		var p := parts[i]
		if p.length() == 3 and p == p.to_upper() and p != p.to_lower() and p.is_valid_ascii_identifier() and not "_" in p and not p[1].is_valid_int() and not p[2].is_valid_int(): parts[i] = "USA"
	var h := 0x811c9dc5
	for c in "/".join(parts).to_ascii_buffer(): h = (h ^ c) * 0x01000193 & 0xffffffff
	return h


const REGIONS := ["USA", "US"]          # the archives of the minigames call it US: up to 1.0.95 their pictures were not found in the Japanese version
## The numbers this file would have if one of its folders were the region of the USA version.
static func _elsewhere(path: String) -> PackedInt64Array:
	var out := PackedInt64Array()
	var parts := path.trim_prefix("/").split("/")
	for i in parts.size() - 1:
		for region: String in REGIONS:
			var other := parts.duplicate()
			other[i] = region
			out.append(number("/".join(other)))
	return out


## What the files of these archives are, by number. A font or a text file with another name is still the font: a game that asks for a file
## that is not there stops at once.
const KINDS := {"message": ["", "", "bmg", "nftr", "nftr", ""]}

static func _same_kind(order: PackedInt32Array, names: PackedStringArray, kinds: Array, notes: PackedStringArray, title: String) -> void:
	for i in mini(order.size(), kinds.size()):
		if order[i] >= 0 or kinds[i] == "": continue
		var all := range(names.size()).filter(func(k: int) -> bool: return names[k].get_extension().to_lower() == kinds[i])
		var free := all.filter(func(k: int) -> bool: return not k in order)
		if all.is_empty(): continue
		var by_name := func(a: int, b: int) -> bool: return names[a].get_file().naturalnocasecmp_to(names[b].get_file()) < 0
		all.sort_custom(by_name); free.sort_custom(by_name)
		order[i] = free[0] if free.size() else all[0]
		notes.append("%s: file %d is %s" % [title, i, names[order[i]]])


# ---------------------------------------------------------------- names
## The table of names: folders with their first file number, then per folder the names.
static func _name_table(paths: PackedStringArray, first: int) -> PackedByteArray:
	var folders := [""]                  # number - 0xf000 -> path
	var starts := {"": first}
	var inside := {"": []}               # folder -> [name, is a folder]
	var now := ""
	for i in paths.size():
		var p := paths[i]
		var folder := p.get_base_dir().trim_prefix("/") if p != "" else now       # what is missing keeps its number
		if p == "": p = "missing_%d" % i
		if not inside.has(folder):
			var up := ""
			for part in folder.split("/"):
				var whole := part if up == "" else up + "/" + part
				if not inside.has(whole):
					inside[whole] = []
					folders.append(whole)
					inside[up].append([part, true])
				up = whole
		if not starts.has(folder): starts[folder] = first + i
		inside[folder].append([p.get_file(), false])
		now = folder
	var head := StreamPeerBuffer.new(); var body := StreamPeerBuffer.new()
	for n in folders.size():
		var folder: String = folders[n]
		head.put_u32(folders.size() * 8 + body.get_position())
		head.put_u16(starts.get(folder, first))
		head.put_u16(folders.size() if n == 0 else 0xf000 + folders.find(folder.get_base_dir()))
		for one: Array in inside[folder]:
			var name: PackedByteArray = one[0].to_ascii_buffer()
			body.put_u8(name.size() | (128 if one[1] else 0))
			body.put_data(name)
			if one[1]: body.put_u16(0xf000 + folders.find(one[0] if folder == "" else folder + "/" + one[0]))
		body.put_u8(0)
	return head.data_array + body.data_array


# Names of an archive (NARC): [path, ...] by number, and where its table of places is.
static func _archive_names(d: PackedByteArray) -> Array:
	if d.size() < 16 or d.slice(0, 4).get_string_from_ascii() != "NARC": return []
	var o := 16; var at := {}
	while o + 8 <= d.size():
		at[d.slice(o, o + 4).get_string_from_ascii()] = o
		var size := d.decode_u32(o + 4)
		if size < 8: break
		o += size
	if not (at.has("BTAF") and at.has("BTNF")): return []
	var out := {}
	var from: int = at.BTNF + 8
	var todo := [[0xf000, ""]]
	while todo.size():
		var one: Array = todo.pop_back()
		var row: int = from + (one[0] & 0xfff) * 8
		var p := from + d.decode_u32(row); var id := d.decode_u16(row + 4)
		while p < d.size() and d[p]:
			var n := d[p] & 127
			var name := d.slice(p + 1, p + 1 + n).get_string_from_ascii()
			p += 1 + n
			if d[p - n - 1] & 128: todo.append([d.decode_u16(p), one[1] + name + "/"]); p += 2
			else: out[id] = one[1] + name; id += 1
	var names := PackedStringArray()
	names.resize(out.size())
	for i: int in out: if i < names.size(): names[i] = out[i]
	return [names, at.BTAF + 12]


## The files of an archive in the order of the USA version. Most have it already, then it stays as it is.
static func _sort_archive(d: PackedByteArray, want: Array, notes: PackedStringArray, title: String) -> PackedByteArray:
	var got := _archive_names(d)
	if got.is_empty(): notes.append("%s is no archive" % title); return d
	var mine := {}
	for i in got[0].size(): mine[number(got[0][i])] = i
	for i in got[0].size():
		for n in _elsewhere(got[0][i]): if not mine.has(n): mine[n] = i
	var order := PackedInt32Array()
	for n in want: order.append(mine.get(int(n), -1))
	_same_kind(order, got[0], KINDS.get(title, []), notes, title)
	var plain: bool = got[0].size() >= order.size()
	for i in order.size():
		if order[i] < 0: notes.append("%s: file %d is not there" % [title, i])
		if order[i] != i: plain = false
	if plain: return d
	notes.append("%s: %d files, another order" % [title, got[0].size()])
	var out := d.duplicate()
	var row: int = got[1]
	var count: int = got[0].size()
	if order.size() > count: return _grow_archive(d, order, row, count)
	for i in order.size():
		var k := order[i]
		out.encode_u32(row + i * 8, d.decode_u32(row + k * 8) if k >= 0 else 0)
		out.encode_u32(row + i * 8 + 4, d.decode_u32(row + k * 8 + 4) if k >= 0 else 0)
	return out


static func _has_file(d: PackedByteArray, i: int) -> bool:
	var row: int = _archive_names(d)[1] + i * 8
	return row + 8 <= d.size() and d.decode_u32(row + 4) > d.decode_u32(row)


# Fewer files than the USA version: the table of places gets longer. The game never asks an archive for a name.
static func _grow_archive(d: PackedByteArray, order: PackedInt32Array, row: int, count: int) -> PackedByteArray:
	var fresh := PackedByteArray()
	fresh.resize(order.size() * 8)
	for i in order.size():
		if order[i] < 0: continue
		for x in 8: fresh[i * 8 + x] = d[row + order[i] * 8 + x]
	var out := d.slice(0, row) + fresh + d.slice(row + count * 8)
	out.encode_u32(row - 8, 12 + fresh.size())
	out.encode_u16(row - 4, order.size())
	out.encode_u32(8, out.size())
	return out


# ---------------------------------------------------------------- tables of level pictures
## The first program part with nothing but the tables RomStore reads, at the places of the USA version and with its file numbers. Only the
## lower half of an entry is the number.
static func _level_tables(from: NdsRom, paths: PackedStringArray, first: int, notes: PackedStringArray) -> PackedByteArray:
	var part := from.get_overlay(0)
	var kind := {}                       # number in the table -> path, only the level pictures
	var parts := NdsRom.u32(from.data, 0x54) / 32
	for p: String in from._paths:
		if p.begins_with("/BG_"): kind[from._paths[p] - parts] = p
	var ours: Dictionary = RomStore.OV0_TABLES
	var at := -1
	var o := 0
	while at < 0 and o + TABLE_ROWS * 4 <= part.size():
		var row := 0
		while row < TABLE_ROWS and String(kind.get(part.decode_u16(o + row * 4), "")).ends_with("_hd.bin"): row += 1
		if row == TABLE_ROWS and String(kind.get(part.decode_u16(o + TABLE_ROWS * 4), "")).begins_with("/BG_unt/"): at = o
		o += 4
	if at < 0:
		notes.append("the tables of level pictures were not found")
		return PackedByteArray()
	notes.append("tables of level pictures at %x" % at)
	var number_of := {}
	for i in paths.size(): number_of[paths[i]] = i
	var size := 0
	for k: String in ours: size = maxi(size, ours[k] + TABLE_ROWS * 4)
	var out := PackedByteArray()
	out.resize(size)
	for k: String in ours:
		for row in TABLE_ROWS:
			var place: int = at + ours[k] - ours[TABLE_FIRST] + row * 4
			var path: String = kind.get(part.decode_u16(place), "") if place + 4 <= part.size() else ""
			out.encode_u32(ours[k] + row * 4, number_of.get(path, 0xffff - first))
	return out


# ---------------------------------------------------------------- inside the program
static func _inside(from: NdsRom, list: Dictionary, notes: PackedStringArray) -> Dictionary:
	var out := {}
	var main := from.get_program()
	if main.is_empty(): notes.append("the program could not be unpacked"); return out
	for i in range(0, main.size() - 16, 4):
		var word := main.decode_u32(i)
		if word == 0x4352414e:           # NARC
			var size := main.decode_u32(i + 8)
			if size > 16 and i + size <= main.size():
				var pack := main.slice(i, i + size)
				var names := _archive_names(pack)
				if names.is_empty() or names[0].is_empty(): continue
				for k in 2:
					var title: String = ["menu", "message"][k]
					if names[0][0].begins_with(title + "/") and not out.has(k):
						out[k] = _sort_archive(pack, list.packs[title], notes, title)
						notes.append("%s archive: %d bytes at %x: %s" % [title, size, i, ", ".join(names[0])])
		elif word == 0x54414453 and not out.has(2):      # SDAT, the table of all sounds
			var size := main.decode_u32(i + 8)
			if size > 64 and i + size <= main.size(): out[2] = main.slice(i, i + size); notes.append("sound table: %d bytes at %x" % [size, i])
	# pictures: a packed block says what it is by its size
	_one_picture(main, NdsRom.u32(from.data, 0x28), 3072, 0, out, notes)
	var start := _packed(from.get_overlay(1))
	var four := []
	for i in start.size() - 3:           # tiles, map, tiles, map
		if start[i + 1][1] == 2048 and start[i + 3][1] == 2048 and start[i][1] > 2048 and start[i + 2][1] > 2048: four = start.slice(i, i + 4); break
	for i in four.size(): out[3 + 1 + i] = four[i][2]
	if four.is_empty(): notes.append("pictures of the start-up screen not found, %d packed blocks" % start.size())
	_buttons(from, out, notes)
	_one_picture(from.get_overlay(128), from.overlay_address(128), 3744, 40, out, notes)
	_one_picture(from.get_overlay(130), from.overlay_address(130), 4096, 41, out, notes)
	var pieces := logo(from)
	if pieces.is_empty(): notes.append("the pieces of the title logo were not found")
	else:
		out[LOGO] = _logo_row(pieces)
		notes.append("title logo: " + ", ".join(pieces.map(func(p: Array) -> String: return "%d,%d %s" % [p[0], p[1], (p[2] as PackedByteArray).hex_encode()])))
	var letters := words(from)
	if letters.is_empty(): notes.append("the places of the letters in the minigames were not found")
	else:
		out[WORDS] = _words_row(letters)
		notes.append("letters of %d words, pieces: %s" % [letters.size(), ", ".join(letters.keys().map(func(k: int) -> String: return "%d: %d" % [k, letters[k].size() / 8]))])
	return out


const LOGO := 45                         # its number in the list, see core/platform/sys_romdata.cpp
## The logo of the title is cut into pieces of the size a DS can draw. How is said by tables in the program (part 9), not in a file, and the Japanese logo
## has other pieces (report of 30 Dec). Nine times [x, y, pieces of 8 bytes]: "New", "SUPER" and "MARIO BROS." each before and after its pictures are
## exchanged, then the trade mark, the line with the year and what lies on top of the three. x, y: added to the place in UI_O_menu_title_logo_u.bncl.
## Empty: not found, or not to be trusted.
static func logo(from: NdsRom) -> Array:
	var d := from.get_overlay(9); var base := from.overlay_address(9)
	var to := func(o: int) -> int:       # where the pointer at o leads to in this part, -1 = nowhere
		var v := d.decode_u32(o) - base
		return v if v >= 0 and v <= d.size() - 8 and v & 3 == 0 else -1
	var found := []
	for o in range(0, d.size() - 72, 4): # six rows: place 2, 2, 1, 1, 0, 0, pointer, 0, x, y, 0
		if range(6).all(func(k: int) -> bool: return d.decode_u32(o + k * 12) == 2 - k / 2 and to.call(o + k * 12 + 4) >= 0 and d[o + k * 12 + 8] == 0 and d[o + k * 12 + 11] == 0): found.append(o)
	if found.size() != 1: return []
	var out := []; var starts := []
	for k in 6: out.append([d.decode_s8(found[0] + k * 12 + 9), d.decode_s8(found[0] + k * 12 + 10), to.call(found[0] + k * 12 + 4)])
	for k in 3: starts.append(d.decode_u32(found[0] + k * 24 + 4))
	var lists := []                      # the list with all pieces begins with those of the three words
	for o in range(0, d.size() - 24, 4):
		if range(3).all(func(k: int) -> bool: return d.decode_u32(o + k * 4) == starts[k]) and range(3, 6).all(func(k: int) -> bool: return to.call(o + k * 4) >= 0): lists.append(o)
	if lists.size() != 1: return []
	for v in [[4, 1], [3, 0], [5, 3]]: out.append([v[1], 0, to.call(lists[0] + v[0] * 4)])
	for p: Array in out:
		var end: int = p[2]
		while end <= d.size() - 8 and end < p[2] + 64 * 8 and d.decode_u16(end + 6) != 0xffff: end += 8
		if end > d.size() - 8 or d.decode_u16(end + 6) != 0xffff: return []
		p[2] = d.slice(p[2], end + 8)
	return out


# For the core: nine times where the pieces begin, x and y. Then the pieces
static func _logo_row(pieces: Array) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(pieces.size() * 8)
	for i in pieces.size():
		out.encode_u32(i * 8, out.size()); out.encode_s16(i * 8 + 4, pieces[i][0]); out.encode_s16(i * 8 + 6, pieces[i][1])
		out.append_array(pieces[i][2])
	return out


## The same for the menus: [x, y, wide, high, tile, colours, behind] as MenuKit.TITLE_OBJS has it.
static func logo_objs(from: NdsRom) -> Array:
	const SIZES := [[[8, 8], [16, 16], [32, 32], [64, 64]], [[16, 8], [32, 8], [32, 16], [64, 32]], [[8, 16], [8, 32], [16, 32], [32, 64]]]
	var places := from.get_file("/uiStudio/UI_O_menu_title_logo_u.bncl")
	var pieces := logo(from); var out := []
	if places.size() < 56 or pieces.is_empty(): return out
	for v: Array in [[6, 3], [7, 4], [8, 5], [0, 2], [2, 1], [4, 0]]:
		var d: PackedByteArray = pieces[v[0]][2]
		var at := Vector2i(places.decode_u16(8 + v[1] * 8) & 0xfff, places.decode_u16(10 + v[1] * 8) & 0xfff) + Vector2i(pieces[v[0]][0], pieces[v[0]][1])
		for i in range(0, d.size(), 8):
			var a := d.decode_u16(i); var b := d.decode_u16(i + 2); var c := d.decode_u16(i + 4)
			if a >> 14 == 3: return []
			var size: Array = SIZES[a >> 14][b >> 14]
			out.append([at.x + (b & 511) - (512 if b & 256 else 0), at.y + (a & 255) - (256 if a & 128 else 0), size[0], size[1], (c & 1023) * 4, c >> 12, 0 if v[0] >= 6 else 1])
	return out


# All packed blocks of a program part: [place, size when unpacked, bytes]
static func _packed(d: PackedByteArray) -> Array:
	var out := []
	var o := 0
	while o + 8 < d.size():
		if d[o] == 0x10:
			var n := NdsRom.lz77_length(d, o)
			if n > 12:
				out.append([o, d.decode_u32(o) >> 8, d.slice(o, o + n)])
				o += (n + 3) & ~3
				continue
		o += 4
	return out


static func _one_picture(d: PackedByteArray, base: int, size: int, n: int, out: Dictionary, notes: PackedStringArray) -> void:
	var at := {}                         # address -> block of this size
	for o in range(0, d.size() - 8, 4):
		if d.decode_u32(o) != size << 8 | 0x10: continue
		var long := NdsRom.lz77_length(d, o)
		if long > 12: at[base + o] = d.slice(o, o + long)
	var used := []
	if at.size() > 1:                    # somebody points at the right one
		for o in range(0, d.size() - 4, 4):
			var v := d.decode_u32(o)
			if at.has(v) and not v in used: used.append(v)
	else: used = at.keys()
	if used.size() == 1: out[3 + n] = at[used[0]]
	else: notes.append("picture %d: %d of size %d found" % [n, used.size(), size])


const WORDS := 46
## The words of the minigames (HIGH SCORE, TIME UP!) are pictures, one for each kind 3..46, and lists say where their letters are in them. The Japanese
## words are others, TIME OVER, and with the lists of the USA version their letters were cut and lay on each other (reports of 30 Dec and 1 Jan). The
## lists hang on 33 pointers in a row in part 127, for these kinds. {kind: pieces of 8 bytes}. Empty: not found, or a word has letters outside its list.
const WORD_KINDS := [40, 8, 26, 2, 12, 20, 44, 45, 24, 39, 41, 42, 5, 21, 6, 13, 10, 27, 3, 14, 7, 22, 11, 15, 18, 4, 23, 9, 19, 43, 16, 25, 17]
static func words(from: NdsRom) -> Dictionary:
	var d := from.get_overlay(127); var base := from.overlay_address(127)
	var pictures := _button_table(d, base)
	if pictures.size() < BUTTONS.size(): return {}
	var drawn := {}                      # kind -> the tiles with something in them
	for k: int in WORD_KINDS:
		if k < 3: continue
		var tiles := NdsRom.lz77(d.slice(pictures[k - 3])); drawn[k] = []
		for i in tiles.size() / 32: if tiles.slice(i * 32, i * 32 + 32).count(0) < 32: drawn[k].append(i)
	var run := []
	for o in range(0, d.size() - 4, 4):
		run.append(_pieces(d, d.decode_u32(o) - base))
		if run.size() > WORD_KINDS.size(): run.pop_front()
		if run.size() < WORD_KINDS.size() or run.any(func(p: PackedByteArray) -> bool: return p.is_empty()): continue
		if not range(WORD_KINDS.size()).all(func(i: int) -> bool: return WORD_KINDS[i] < 3 or _covers(run[i], drawn[WORD_KINDS[i]])): continue
		var out := {}
		for i in WORD_KINDS.size(): if WORD_KINDS[i] >= 3: out[WORD_KINDS[i]] = run[i]
		return out
	return {}


# A list of pieces at this place of a program part, up to its end mark. Empty: there is none
static func _pieces(d: PackedByteArray, at: int) -> PackedByteArray:
	if at < 0 or at & 3: return PackedByteArray()
	for o in range(at, mini(at + 32 * 8, d.size() - 7), 8):
		var mark := d.decode_u16(o + 6)
		if mark == 0xffff: return d.slice(at, o + 8)
		if mark != 0: break
	return PackedByteArray()


# Do these pieces show every one of these tiles? The pictures are 32 tiles wide
static func _covers(pieces: PackedByteArray, tiles: Array) -> bool:
	const WIDE := [[1, 2, 4, 8], [2, 4, 4, 8], [1, 1, 2, 4]]; const HIGH := [[1, 2, 4, 8], [1, 1, 2, 4], [2, 4, 4, 8]]
	var shown := {}
	for o in range(0, pieces.size(), 8):
		var shape := pieces.decode_u16(o) >> 14; var size := pieces.decode_u16(o + 2) >> 14; var first := pieces.decode_u16(o + 4) & 1023
		if shape == 3: return false
		for y: int in HIGH[shape][size]: for x: int in WIDE[shape][size]: shown[first + y * 32 + x] = true
	return tiles.all(func(t: int) -> bool: return shown.has(t))


# For the core: 47 times where the pieces of this kind begin, 0 = none. Then the pieces
static func _words_row(letters: Dictionary) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(47 * 4)
	for k: int in letters:
		out.encode_u32(k * 4, out.size()); out.append_array(letters[k])
	return out


# The pictures of the kinds 3..46: one table with pointers to packed blocks
static func _button_table(d: PackedByteArray, base: int) -> Array:
	var best := []; var run := []
	for o in range(0, d.size() - 4, 4):
		var v := d.decode_u32(o) - base
		if v >= 0 and v + 8 < d.size() and v & 3 == 0 and d[v] == 0x10 and d.decode_u32(v) >> 8 in [2048, 4096]:
			run.append(v)
			if run.size() > best.size(): best = run.duplicate()
		else: run = []
	return best


static func _buttons(from: NdsRom, out: Dictionary, notes: PackedStringArray) -> void:
	var d := from.get_overlay(127)
	var best := _button_table(d, from.overlay_address(127))
	if best.size() != BUTTONS.size():
		notes.append("touch buttons: %d in the table, %d expected" % [best.size(), BUTTONS.size()])
		if best.size() < BUTTONS.size(): return
	for i in BUTTONS.size():
		var n := NdsRom.lz77_length(d, best[i])
		if n > 12: out[3 + BUTTONS[i]] = d.slice(best[i], best[i] + n)
		else: notes.append("touch button %d is broken" % i)
