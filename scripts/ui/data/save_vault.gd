class_name SaveVault
## Save data on disk: one 8 KB DS save per mode, with export, import and one step of undo.
## Layout and checksum follow core/game (save_blocks.cpp, WriteBackupBlockToBothHalves): two halves of 4 KB, each
## block starts at block number * 0x80 with a 16 bit checksum and the text "Mario2d".

const SIZE := 0x2000
const HALF := 0x1000
const MAGIC := [0x4d, 0x61, 0x72, 0x69, 0x6f, 0x32, 0x64, 0x00]
const FILES := [[2, 584], [7, 584], [12, 584]]       # the three files: [block number, size]
const OTHERS := [[0, 244], [17, 20]]                 # minigame records, settings
const VERSION_FILE := 0x30303037

static var folder := "user://saves"


static func path(mode: String) -> String:
	return "%s/%s/nsmb.sav" % [folder, mode]


static func _read(p: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else PackedByteArray()


## Keep the previous file until the staging file is closed and checked.
static func _write(p: String, bytes: PackedByteArray, suffix := ".new") -> bool:
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var pending := p + suffix
	var f := FileAccess.open(pending, FileAccess.WRITE)
	if f == null:
		return false
	var fine := f.store_buffer(bytes)
	f.flush()
	fine = fine and f.get_error() == OK and f.get_length() == bytes.size()
	f.close()
	# Small saves can be verified byte for byte. Never reread a large ROM here.
	if not fine or (bytes.size() <= SIZE and _read(pending) != bytes):
		return false
	return DirAccess.rename_absolute(pending, p) == OK


## These are the filenames left by the menu, the offline runner and its session backup.
## .old belongs to the player's explicit Undo command only.
const RECOVERY := [".new", ".tmp", ".bak"]


static func exists(p: String) -> bool:
	# The offline runner checks existence before reading a first-ever save.
	if not FileAccess.file_exists(p) and FileAccess.file_exists(p + ".award"):
		if not read_chip(p).is_empty(): return true
	return _exists(p)


static func _exists(p: String) -> bool:
	# A backup alone after deliberate file removal must not resurrect the run.
	if FileAccess.file_exists(p): return true
	if not FileAccess.file_exists(p + ".new") and not FileAccess.file_exists(p + ".tmp"): return false
	# A short first write with no other copy must not lock a fresh profile forever.
	for suffix: String in RECOVERY:
		if valid_chip(_chip_bytes(p + suffix)): return true
	return false


static func _chip_bytes(p: String) -> PackedByteArray:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null or f.get_length() > SIZE: return PackedByteArray()
	return f.get_buffer(f.get_length())


static func _slot_ok(b: PackedByteArray, index: int) -> bool:
	var k: Array = FILES[index]
	var d := block(b, k[0], k[1])
	if not d.is_empty(): return d.decode_u32(0) == VERSION_FILE
	for half in [0, HALF]:
		var start: int = half + k[0] * 128
		var part := b.slice(start, start + 10 + k[1])
		if part.count(255) + part.count(0) != part.size(): return false
	return true


static func valid_chip(b: PackedByteArray, shared := false) -> bool:
	if b.size() != SIZE or b.decode_u32(StoryProgress.BASE) == StoryProgress.NETWORK: return false
	for i in FILES.size():
		if not _slot_ok(b, i): return false
		var at := StoryProgress.BASE + i * StoryProgress.STRIDE
		if b.decode_u32(at) == StoryProgress.CREDIT and not StoryProgress._available(b, at): return false
	if shared:
		var d := block(b, FILES[0][0], FILES[0][1])
		return StoryProgress._valid(d) and (d[4] & 1) != 0
	return true


## A broken slot must not roll back a sibling's newer data, settings, or credit.
## Only replace that slot and its matching journal. Recover a damaged journal
## by itself only if the backup has the same slot and the same recorded checksum.
static func _recover_slots(original: PackedByteArray, prior: PackedByteArray) -> PackedByteArray:
	if original.size() != SIZE or find_start(original) < 0: return prior
	var out := original.duplicate()
	for i in FILES.size():
		var k: Array = FILES[i]
		var start := StoryProgress.BASE + i * StoryProgress.STRIDE
		if _slot_ok(original, i):
			if original.decode_u32(start) != StoryProgress.CREDIT or StoryProgress._available(original, start): continue
			if original.slice(start, start + 6) != prior.slice(start, start + 6): return PackedByteArray()
			if block(original, k[0], k[1]) != block(prior, k[0], k[1]): return PackedByteArray()
		else:
			var data := block(prior, k[0], k[1])
			if data.is_empty(): return PackedByteArray()
			put_block(out, k[0], data)
			# Preserve unrecognized extension bytes belonging to other tools.
			if original.decode_u32(start) != StoryProgress.CREDIT and not StoryProgress._available(original, start): continue
			if not StoryProgress._available(prior, start): continue
		for j in StoryProgress.STRIDE: out[start + j] = prior[start + j]
	return out


## A short primary may still have a complete first half, including all credit.
## Rebuild the missing DS mirrors from checksummed data before considering an
## older backup. Never promote a partially written staging file this way.
static func _complete_mirrors(original: PackedByteArray) -> PackedByteArray:
	if original.size() < HALF or original.size() >= SIZE or find_start(original) < 0: return original
	var out := blank()
	for i in original.size(): out[i] = original[i]
	for k in FILES + OTHERS:
		var data := block(original, k[0], k[1])
		if not data.is_empty(): put_block(out, k[0], data)
	return out


static func _preserve(p: String) -> bool:
	var original := _chip_bytes(p)
	var source := FileAccess.open(p, FileAccess.READ)
	if source == null or source.get_length() != original.size(): return false
	source.close()
	var damaged := p + ".corrupt-" + StoryProgress.run_id()
	return DirAccess.copy_absolute(p, damaged) == OK and _read(damaged) == original


## Personal saves trust a complete primary even if a newer staged write exists.
## An intentionally erased personal file must stay erased. Preserve the damaged
## original before promoting anything and keep the source intact during repair.
static func read_chip(p: String, shared := false) -> PackedByteArray:
	var original := _read_chip(p, shared)
	if shared or not FileAccess.file_exists(p + ".award"): return original
	return StoryProgress.recover_award(p, original)


static func _read_chip(p: String, shared: bool) -> PackedByteArray:
	if not _exists(p): return PackedByteArray()
	var present := FileAccess.file_exists(p)
	var bytes := _chip_bytes(p)
	if valid_chip(bytes, shared):
		# Only complete the specific write that was interrupted. A .new
		# file alone can be stale after an independent continuation.
		if shared and FileAccess.file_exists(p + ".new") and FileAccess.file_exists(p + ".pending"):
			var staged := _chip_bytes(p + ".new")
			if valid_chip(staged, true) and staged != bytes and _chip_bytes(p + ".bak") == bytes:
				if _chip_bytes(p + ".pending") == _story_transition(bytes, staged):
					if DirAccess.rename_absolute(p + ".new", p) != OK: return PackedByteArray()
					DirAccess.remove_absolute(p + ".pending")
					return staged
		return bytes
	var original := _complete_mirrors(bytes)
	if bytes.size() != original.size() and valid_chip(original, shared):
		return original if _preserve(p) and _write(p, original, ".recover") else PackedByteArray()
	var candidates: Array[String] = []
	for suffix: String in RECOVERY:
		if FileAccess.file_exists(p + suffix): candidates.append(p + suffix)
	candidates.sort_custom(func(a: String, b: String) -> bool: return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	for candidate in candidates:
		var prior := _chip_bytes(candidate)
		if not valid_chip(prior, shared): continue
		var next := prior if shared else _recover_slots(original, prior)
		if not valid_chip(next, shared): continue
		if present and not _preserve(p): return PackedByteArray()
		return next if _write(p, next, ".recover") else PackedByteArray()
	return PackedByteArray()


static func _story_transition(previous: PackedByteArray, next: PackedByteArray) -> PackedByteArray:
	var receipt := "VDS1".to_ascii_buffer()
	receipt.append_array(StoryProgress._digest(previous))
	receipt.append_array(StoryProgress._digest(next))
	return receipt


## Online saves can change repeatedly during a run. Keep the previous good
## snapshot separate from the pre-session undo copy.
static func store_chip(p: String, bytes: PackedByteArray, shared := false) -> bool:
	if not valid_chip(bytes, shared): return false
	var previous := read_chip(p, shared)
	if previous.is_empty() and exists(p): return false
	if previous == bytes: return true
	if not previous.is_empty() and not _write(p + ".bak", previous): return false
	var journal := shared and not previous.is_empty()
	if journal and not _write(p + ".pending", _story_transition(previous, bytes)): return false
	if not _write(p, bytes): return false
	if journal: DirAccess.remove_absolute(p + ".pending")
	return true


static func load_save(mode: String) -> PackedByteArray:
	return read_chip(path(mode))


static func store(mode: String, bytes: PackedByteArray) -> bool:
	return store_chip(path(mode), bytes)


static func blank() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SIZE)
	b.fill(0xFF)   # an unused DS save chip
	return b


## Nothing played yet. The block with Sound Mode and Button Layout does not count: it is there as soon as they were chosen.
static func is_blank(b: PackedByteArray) -> bool:
	if b.count(0xFF) == b.size() or b.count(0) == b.size():
		return true
	if b.size() != SIZE:
		return false
	var rest := b.duplicate()
	for half in [0, HALF]:
		for i in range(half + 17 * 0x80, half + 18 * 0x80):
			rest[i] = 0xFF
	return rest.count(0xFF) == SIZE


static func has_undo(mode: String) -> bool:
	return FileAccess.file_exists(path(mode) + ".old")


## Replaces the save and keeps the one before it.
static func _swap_in(mode: String, bytes: PackedByteArray) -> bool:
	if not valid_chip(bytes): return false
	var now := load_save(mode)
	var p := path(mode)
	if now.is_empty() and exists(p):
		# Explicit import/undo can replace a broken save. Keep the exact original
		# and the last usable Undo file instead of backing up a blank chip.
		return _preserve(p) and _write(p, bytes)
	if not _write(path(mode) + ".old", now if now.size() > 0 else blank()):
		return false
	return store(mode, bytes)


## Files with a save of the game in them: melonDS and flash cards (.sav), DeSmuME and DraStic (.dsv), RetroArch (.srm), Action Replay (.duc)
const ENDS := ["sav", "dsv", "srm", "duc"]

## The actions below return a UiText key that says what happened.
static func undo(mode: String) -> String:
	if not has_undo(mode):
		return "save.empty"
	var previous := _read(path(mode) + ".old")
	if not valid_chip(previous): return "save.broken"
	return "save.undone" if _swap_in(mode, previous) else "save.write"


static func erase(mode: String) -> String:
	return "save.erased" if _swap_in(mode, blank()) else "save.write"


static func export_to(mode: String, target: String) -> String:
	var b := load_save(mode)
	if is_blank(b):
		return "save.empty"
	if target.get_extension() == "":
		target += ".sav"
	return "save.exported" if _write(target, b) else "save.write"


static func import_from(mode: String, source: String) -> String:
	var b := _read(source)
	var r := read_foreign(b)
	if not valid_chip(r):
		return "save.bad" if find_start(b) < 0 else "save.broken"
	return "save.imported" if _swap_in(mode, r) else "save.write"


## Finds the 8 KB save inside a file of any size: where it begins, -1 = nowhere. Flash cards pad it, DeSmuME adds a tail, and an Action
## Replay file has 500 bytes before it.
static func find_start(b: PackedByteArray) -> int:
	for from: int in [0, 500]:
		for k in FILES + OTHERS:
			if _magic_at(b, from + k[0] * 0x80) or _magic_at(b, from + HALF + k[0] * 0x80):
				return from
	return -1


## A clean 8 KB save, or empty when no file block has a right checksum.
static func read_foreign(b: PackedByteArray) -> PackedByteArray:
	var from := find_start(b)
	if from < 0:
		return PackedByteArray()
	var out := b.slice(from, mini(b.size(), from + SIZE))
	out.resize(SIZE)
	for k in FILES:
		if not block(out, k[0], k[1]).is_empty():
			return out
	return PackedByteArray()


static func _magic_at(b: PackedByteArray, at: int) -> bool:
	return b.size() >= at + 10 and b.slice(at + 2, at + 10) == PackedByteArray(MAGIC)


static func checksum(data: PackedByteArray) -> int:
	var s := 0
	for m: int in MAGIC:
		s += m
	for v in data:
		s = (s << 1 & 0xfffe | s >> 15 & 1) ^ v
	return s & 0xffff


## One block, from the first half or else the second, as the game reads it. Empty when both are bad.
static func block(b: PackedByteArray, number: int, size: int) -> PackedByteArray:
	for half in [0, HALF]:
		var at: int = half + number * 0x80
		if at + 10 + size <= b.size() and _magic_at(b, at):
			var data := b.slice(at + 10, at + 10 + size)
			if checksum(data) == b.decode_u16(at):
				return data
	return PackedByteArray()


## Writes a block into both halves, as WriteBackupBlockToBothHalves does.
static func put_block(b: PackedByteArray, number: int, data: PackedByteArray) -> void:
	for half in [0, HALF]:
		var at: int = half + number * 0x80
		b.encode_u16(at, checksum(data))
		for i in 8:
			b[at + 2 + i] = MAGIC[i]
		for i in data.size():
			b[at + 10 + i] = data[i]


## An unused file, exactly as ResetSlotSaveBlock makes it.
static func empty_file() -> PackedByteArray:
	var d := PackedByteArray()
	d.resize(584)
	d.encode_u32(0, VERSION_FILE)
	d.encode_u32(0x0C, 5)                       # lives
	for world in 8:
		d[0x70 + world * 25] = 0xd0             # first course entry of each world
		d[0x138 + world * 30] = 0xd0            # first path of each world
	return d


## Changes one file of the three. The other two, the records and the settings stay. Undo brings the old save back.
static func _change_file(mode: String, number: int, data: PackedByteArray, source := -1) -> bool:
	var b := load_save(mode)
	if b.size() != SIZE:
		return false
	if not StoryProgress.move_credit(b, number, source):
		return false
	put_block(b, FILES[number][0], data)
	return _swap_in(mode, b)


static func erase_file(mode: String, number: int) -> bool:
	return _change_file(mode, number, empty_file())


static func copy_file(mode: String, from: int, to: int) -> bool:
	var data := block(load_save(mode), FILES[from][0], FILES[from][1])
	return not data.is_empty() and _change_file(mode, to, data, from)


## Room text for one slot, read by save_put_file in core/platform/host_save.cpp.
## An empty string selects a fresh game.
static func file_text(mode: String, number: int) -> String:
	return encode_story(load_save(mode), number)


# Fixed-width alternative for late-game saves where isolated zeros expand
# under run encoding. JSON-safe ASCII, same alphabet as host_save.cpp.
const STORY85 := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+-.:;<=>?@[]^_~"


static func _story_word(value: int, width: int) -> String:
	var digits := ""
	for i in width:
		digits = STORY85[value % 85] + digits
		value = floori(float(value) / 85.0)
	return digits


static func encode_story(chip: PackedByteArray, number: int) -> String:
	var d := block(chip, FILES[number][0], FILES[number][1])
	if d.size() != 584 or d.decode_u32(4) & 1 == 0:
		return ""
	var packed := PackedByteArray()
	var i := 0
	while i < d.size():
		packed.append(d[i])
		i += 1
		if packed[-1] != 0:
			continue
		var run := 1
		while i < d.size() and run < 255 and d[i] == 0:
			i += 1
			run += 1
		packed.append(run)
	var text := Marshalls.raw_to_base64(packed).replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")
	# 1 marker + 3 checksum digits + 145 words of 5 digits = 729 bytes.
	# The 900-byte room limit includes the campaign ID, camera and roster.
	# The native reader restores the fixed file version before checking the sum.
	if text.length() <= 729: return text
	if d.decode_u32(0) != VERSION_FILE: return text
	var dense := "!" + _story_word(checksum(d), 3)
	for offset in range(4, d.size(), 4):
		dense += _story_word(d.decode_u32(offset), 5)
	return dense


## The common game has saved: its first file becomes ours. An unused one is never taken.
static func take_file(mode: String, number: int, chip: PackedByteArray) -> bool:
	var d := block(chip, FILES[0][0], FILES[0][1])
	if d.size() != 584 or d.decode_u32(4) & 1 == 0:
		return false
	var b := load_save(mode)
	if b.size() != SIZE:
		b = blank()
	put_block(b, FILES[number][0], d)
	return store(mode, b)


## The three files for the menus: {used, world, lives, coins, score, stars (in hand), found (of 240), done, wall}
static func summary(b: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in FILES:
		var d := block(b, k[0], k[1])
		if d.is_empty() or d.decode_u32(0) != VERSION_FILE or not d.decode_u32(4) & 1:
			out.append({"used": false})
			continue
		out.append({"used": true, "done": (d.decode_u32(8) & 0x20) != 0, "lives": d.decode_u32(0x0C), "coins": d.decode_u32(0x10),
			"score": d.decode_u32(0x14), "found": d.decode_u32(0x18), "stars": maxi(0, d.decode_u32(0x18) - d.decode_u32(0x1C)), "world": d.decode_u32(0x20) + 1,
			"wall": d.decode_u32(0x38)})
	return out
