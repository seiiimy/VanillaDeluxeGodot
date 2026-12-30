class_name StoryProgress
extends RefCounted
## Each network game uses a disposable save chip. The core publishes a map
## snapshot and a record of this session's clears in its unused DS blocks.
## Never put a peer's whole save into a personal slot. See core/coop/story_progress.h.

const BASE := 18 * 128
const STRIDE := 208
const COURSES := 200
const SNAP := BASE + 256
const SIZE := 584
const NETWORK := 0x314e4456  # VDN1
const CREDIT := 0x31504456   # VDP1
const OFF := -1

var mode: String
var target: int
var path: String
var problem := Callable()
var _backup := false
var _warned := false
var _last := PackedByteArray()


static func run_id() -> String:
	return "%08x%08x" % [randi(), randi()]


static func directory(campaign: String) -> String:
	return SaveVault.path(campaign).get_base_dir().path_join("stories")


## The history screen may stay open while a file is moved or a write is
## interrupted. Revalidate at selection time for both Solo and Host.
static func continuation(campaign: String, source: String) -> PackedByteArray:
	if source.get_base_dir().simplify_path() != directory(campaign).simplify_path(): return PackedByteArray()
	if source.get_extension() != "sav": return PackedByteArray()
	return SaveVault.read_chip(source, true)


static func history(campaign: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var root := directory(campaign)
	if not DirAccess.dir_exists_absolute(root): return entries
	var seen := {}
	for file in DirAccess.get_files_at(root):
		file = file.trim_suffix(".new").trim_suffix(".tmp")
		if not file.ends_with(".sav") or seen.has(file): continue
		seen[file] = true
		var source := root.path_join(file)
		var chip := SaveVault.read_chip(source, true)
		if chip.size() != SaveVault.SIZE: continue
		var info: Dictionary = SaveVault.summary(chip)[0]
		if info.used:
			entries.append({"path": source, "world": info.world, "found": info.found, "time": FileAccess.get_modified_time(source)})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time > b.time)
	return entries


static func preference(campaign: String, suggested := 0) -> int:
	var cfg := ConfigFile.new()
	var p := SaveVault.folder.path_join("credit.cfg")
	if FileAccess.file_exists(p) and cfg.load(p) == OK and cfg.has_section_key(campaign, "file"):
		return clampi(int(cfg.get_value(campaign, "file")), OFF, 2)
	return clampi(suggested, 0, 2)


static func set_preference(campaign: String, file: int) -> bool:
	var cfg := ConfigFile.new()
	var p := SaveVault.folder.path_join("credit.cfg")
	if FileAccess.file_exists(p) and cfg.load(p) != OK: return false
	cfg.set_value(campaign, "file", clampi(file, OFF, 2))
	return SaveVault._write(p, cfg.encode_to_text().to_utf8_buffer())


func _init(campaign: String, story: String, file: int) -> void:
	mode = campaign
	target = file if file in [0,1,2] else OFF
	if story.length() != 16 or not story.is_valid_hex_number(false): story = run_id()
	path = directory(mode).path_join(story + ".sav")
	# Never overwrite an independently continued run, even on an invitation replay.
	if SaveVault.exists(path): path = unused_story(path)


static func unused_story(source: String) -> String:
	var next := source.get_base_dir().path_join(run_id() + ".sav")
	while SaveVault.exists(next):
		next = source.get_base_dir().path_join(run_id() + ".sav")
	return next


static func _checksum(data: PackedByteArray, start: int) -> int:
	var result := 0
	for i in COURSES: result = (result * 31 + data[start + i]) & 65535
	return result


static func _available(chip: PackedByteArray, at: int) -> bool:
	if chip.decode_u32(at) == CREDIT:
		return chip.decode_u16(at + 4) == _checksum(chip, at + 8)
	# Extra data from other tools is never ours to replace.
	for i in STRIDE:
		if chip[at + i] not in [0, 255]: return false
	return true


static func move_credit(chip: PackedByteArray, dest: int, source := -1) -> bool:
	var at := BASE + dest * STRIDE
	var src := BASE + source * STRIDE
	var has_source := source >= 0 and chip.decode_u32(src) == CREDIT
	if not has_source and chip.decode_u32(at) != CREDIT: return true
	if not _available(chip, at) or (has_source and not _available(chip, src)): return false
	for i in STRIDE: chip[at + i] = chip[src + i] if has_source else 255
	return true


static func _valid(file: PackedByteArray) -> bool:
	return file.size() == SIZE and file.decode_u32(0) == SaveVault.VERSION_FILE and file.decode_u32(0x20) < 8 and file.decode_u32(0x28) < 25


## Only award what happened in this session. The position in the personal
## file is independent, including when a player helps a friend in a later world.
static func credited(chip: PackedByteArray, number: int, record: PackedByteArray) -> PackedByteArray:
	if number < 0 or number > 2 or chip.size() != SaveVault.SIZE or record.size() != COURSES: return PackedByteArray()
	var out := chip.duplicate()
	var idx: int = SaveVault.FILES[number][0]
	var data := SaveVault.block(out, idx, SIZE)
	if data.is_empty():
		for half in [0, SaveVault.HALF]:
			for k in SIZE + 10:
				if out[half + idx * 128 + k] not in [0,255]: return PackedByteArray()
		data = SaveVault.empty_file()
	if not _valid(data): return PackedByteArray()
	var at := BASE + number * STRIDE
	if not _available(out, at): return PackedByteArray()
	if out.decode_u32(at) != CREDIT:
		for i in STRIDE: out[at + i] = 0
		out.encode_u32(at, CREDIT)
	var changed := false
	for i in COURSES:
		var earned := record[i]
		if earned == 0: continue
		if (earned & 24) == 0: return PackedByteArray()
		var offset := at + 8 + i
		# Cannon nodes have no Star Coins. Never combine two destinations
		# into a third world if an incompatible record is encountered.
		if (earned | out[offset]) & 128:
			if (earned & 31) != 8 or i >= (earned >> 5) * 25: return PackedByteArray()
			if out[offset] != 0 and out[offset] != earned: return PackedByteArray()
		var new_bits := earned & ~out[offset]
		if new_bits == 0: continue
		changed = true
		out[offset] |= earned
		var coins := (earned & 7) & ~data[0x70 + i]
		data[0x70 + i] |= coins
		for bit in 3:
			if coins & (1 << bit): data.encode_u32(0x18, data.decode_u32(0x18) + 1)
	if not changed: return chip
	data[4] |= 1
	out.encode_u16(at + 4, _checksum(out, at + 8))
	SaveVault.put_block(out, idx, data)
	return out


func _fail(reason: String) -> bool:
	if not _warned and problem.is_valid(): problem.call(reason)
	_warned = true
	return false


# The shared story and the personal save are separate atomic writes. Stage
# the earned bits first so interruption between them cannot lose the award.
# Never stage a peer's chip or trust a filename supplied by a receipt.
const AWARD_HEADER := 88
const AWARD_LENGTH := AWARD_HEADER + COURSES + 32


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()


func _stage_award(dest: String, personal: PackedByteArray, shared: PackedByteArray, record: PackedByteArray) -> bool:
	var note := "VDA1".to_ascii_buffer()
	note.append(target)
	note.append(1 if FileAccess.file_exists(dest) else 0)
	note.append(0)
	note.append(0)
	note.append_array(path.get_file().get_basename().to_ascii_buffer())
	note.append_array(_digest(personal))
	note.append_array(_digest(shared))
	note.append_array(record)
	note.append_array(_digest(note))
	return note.size() == AWARD_LENGTH and SaveVault._write(dest + ".award", note)


static func recover_award(dest: String, original: PackedByteArray) -> PackedByteArray:
	var pending := dest + ".award"
	var note := SaveVault._chip_bytes(pending)
	if note.size() != AWARD_LENGTH or note.slice(0, 4).get_string_from_ascii() != "VDA1": return original
	if note[4] > 2 or note[5] > 1 or _digest(note.slice(0, AWARD_LENGTH - 32)) != note.slice(AWARD_LENGTH - 32): return original
	var id := note.slice(8, 24).get_string_from_ascii()
	if id.length() != 16 or not id.is_valid_hex_number(false): return original
	if original.is_empty() and SaveVault._exists(dest): return original
	var personal := SaveVault.blank() if original.is_empty() else original
	# A successful commit, deliberate erase, import or changed personal file
	# invalidates this transaction. Never replay it into the replacement.
	if bool(note[5]) != FileAccess.file_exists(dest) or _digest(personal) != note.slice(24, 56):
		DirAccess.remove_absolute(pending)
		return original
	var source := dest.get_base_dir().path_join("stories").path_join(id + ".sav")
	var shared := SaveVault.read_chip(source, true)
	if shared.is_empty() or _digest(shared) != note.slice(56, AWARD_HEADER):
		# The shared commit itself did not finish, or the run was replaced.
		return original
	var next := credited(personal, note[4], note.slice(AWARD_HEADER, AWARD_HEADER + COURSES))
	if next.is_empty() or not SaveVault.valid_chip(next): return original
	if not original.is_empty() and not SaveVault._write(dest + ".bak", original): return original
	if not SaveVault._write(dest, next): return original
	DirAccess.remove_absolute(pending)
	return next


func receive(chip: PackedByteArray) -> bool:
	if chip.size() != SaveVault.SIZE or chip.decode_u32(BASE) != NETWORK or chip[BASE + 4] != 1: return true
	var data := chip.slice(SNAP, SNAP + SIZE)
	if not _valid(data) or (data[4] & 1) == 0: return _fail("Could not read the shared story.")
	var copy := SaveVault.blank()
	SaveVault.put_block(copy, SaveVault.FILES[0][0], data)
	# A player can continue a confirmed snapshot in another game window.
	# Reserve a separate history entry before tying any personal award to it.
	var forked := false
	if SaveVault.exists(path):
		var current := SaveVault.read_chip(path, true)
		if current != copy and (current.is_empty() or current != _last):
			path = unused_story(path)
			_last = PackedByteArray()
			forked = true
	var dest := SaveVault.path(mode)
	var record := chip.slice(BASE + 8, BASE + 8 + COURSES)
	var award := target != OFF and record.count(0) != COURSES
	var expected := PackedByteArray()
	var problem_text := ""
	if award:
		var personal := SaveVault.load_save(mode)
		if personal.is_empty() and not SaveVault.exists(dest): personal = SaveVault.blank()
		expected = credited(personal, target, record)
		if expected.is_empty():
			problem_text = "Could not safely update your personal file."
		elif personal == expected:
			award = false
		elif not _backup and not SaveVault._write(dest + ".old", personal):
			problem_text = "Could not back up your personal file."
		else:
			_backup = true
			if not _stage_award(dest, personal, copy, record):
				problem_text = "Could not record pending personal credit."
	if copy != _last or not FileAccess.file_exists(path):
		if not SaveVault.store_chip(path, copy, true): return _fail("Could not save the shared story. Check free space.")
		_last = copy
		if forked and problem.is_valid(): problem.call("Another copy changed. Your adventure is saved separately in Co-op stories.")
	if problem_text != "": return _fail("Shared story saved. " + problem_text)
	if award:
		# Use the same exact-match path during normal play and crash recovery.
		var saved := SaveVault.load_save(mode)
		if saved != expected:
			return _fail("Shared story saved. Personal save failed.")
	_warned = false
	return true
