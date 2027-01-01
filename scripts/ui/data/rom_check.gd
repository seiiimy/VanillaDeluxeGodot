class_name RomCheck
## Finds out what a chosen file is and says it in plain words. Also keeps a private copy of the ROM for the core. The Chinese version
## (iQue) and the Japanese one are put into the order of the USA version here, see rom_versions.gd.

const CODE := "A2DE"

const BigZip := preload("res://scripts/core/hd/wii/big_zip.gd")

static var keep_path := "user://rom/nsmb.nds"
static var notes_path := "user://reports/rom.txt"


## {ok, key, args, bytes}. key is a UiText key, "" when the file is the exact USA game.
## key "rom.changed" may still be used when the player insists.
static func check(path: String) -> Dictionary:
	var name := path.get_file()
	if DirAccess.dir_exists_absolute(path):       # a folder with the game in it
		var inside := find_in(path)
		if inside == "":
			return _bad("rom.missing", [name])
		path = inside
		name = path.get_file()
	if not FileAccess.file_exists(path):
		return _bad("rom.missing", [name])
	var ext := path.get_extension().to_lower()
	var bytes: PackedByteArray
	if ext == "zip":
		bytes = _from_zip(path)
		if bytes.is_empty():
			return _bad("rom.archive", [name])
	elif ext in ["7z", "rar", "gz"]:
		return _bad("rom.archive", [name])
	else:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			return _bad("rom.missing", [name])
		if f.get_length() > 256 * 1024 * 1024:
			return _bad("rom.not_ds", [name])
		bytes = f.get_buffer(f.get_length())
	return check_bytes(bytes, name)


static func check_bytes(bytes: PackedByteArray, name: String) -> Dictionary:
	if bytes.size() < 0x200:
		return _bad("rom.small", [name])
	# Every DS game holds the same logo at 0xC0, so its checksum at 0x15C is always 0xCF56.
	if bytes.decode_u16(0x15C) != 0xCF56:
		return _bad("rom.not_ds", [name])
	if CampaignPack.looks_like_campaign(bytes, name):
		return _bad("rom.campaign", [name])
	var code := bytes.slice(0x0C, 0x10).get_string_from_ascii()
	if not code.begins_with("A2D"):
		return _bad("rom.other", [name])
	if RomVersions.OTHERS.has(code):
		if bytes.size() < 0x1000000: return _bad("rom.small", [name])
		var r := RomVersions.to_usa(bytes)
		keep_notes(r.notes)
		if not r.ok: return _bad("rom.version", [name])
		return {"ok": true, "key": "", "args": [name], "bytes": r.bytes, "from": code}
	if code != CODE:
		var where := "region." + code.right(1)
		return _bad("rom.region", [name, UiText.t(where if UiText.has(where) else "region.other")])
	if bytes.size() < 0x1000000:
		return _bad("rom.small", [name])
	var usa := RomVersions.usa(bytes)
	if usa.is_empty():
		if RomVersions.missing(bytes) > 8: return _bad("rom.mod", [name])
		# A translation or a mod: what it moved is found by its name, like in the other versions
		var r := RomVersions.to_usa(bytes)
		keep_notes(r.notes)
		return {"ok": false, "key": "rom.changed", "args": [name], "bytes": r.bytes if r.ok else bytes}
	return {"ok": true, "key": "", "args": [name], "bytes": usa}


## What was found in another version of the game: only names, numbers and sizes. It goes with a bug report.
static func keep_notes(notes: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(notes_path.get_base_dir())
	var f := FileAccess.open(notes_path, FileAccess.WRITE)
	if f: f.store_string("\n".join(notes) + "\n")


static func message(r: Dictionary) -> String:
	return "" if r.key == "" else UiText.t(r.key) % r.args


static func _bad(key: String, args: Array) -> Dictionary:
	return {"ok": false, "key": key, "args": args, "bytes": PackedByteArray()}


static func _from_zip(path: String) -> PackedByteArray:
	var z := BigZip.new()
	var inside := find_in(path)
	return z.read(inside) if inside != "" and z.open(path) else PackedByteArray()


## The DS game in a zip (its name inside) or in a folder (whole path, also a zip there), "" when there is none.
static func find_in(path: String) -> String:
	if DirAccess.dir_exists_absolute(path):
		for f in DirAccess.get_files_at(path):
			if f.get_extension().to_lower() == "nds": return path.path_join(f)
		for f in DirAccess.get_files_at(path):
			if f.get_extension().to_lower() == "zip" and find_in(path.path_join(f)) != "": return path.path_join(f)
		return ""
	var z := BigZip.new()
	if path.get_extension().to_lower() != "zip" or not z.open(path): return ""
	for f in z.files():
		if f.get_extension().to_lower() == "nds" and not f.get_file().begins_with("."): return f
	return ""


## Reads the pictures and sounds for the menus and keeps the ROM. Returns "" or a UiText key.
## Runs on a worker thread, so nothing here touches the scene.
static func take(bytes: PackedByteArray) -> String:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		Thread.set_thread_safety_checks_enabled(false)   # RomStore is a node, but only its data is used here
	RomStore.load_rom_bytes(bytes)
	if not RomStore.is_ready():
		return "rom.extract"
	DirAccess.make_dir_recursive_absolute(keep_path.get_base_dir())
	var f := FileAccess.open(keep_path + ".new", FileAccess.WRITE)
	if f == null:
		return "rom.store"
	f.store_buffer(bytes)
	var fine := f.get_error() == OK
	f.close()
	if not fine or DirAccess.rename_absolute(keep_path + ".new", keep_path) != OK:
		return "rom.store"
	return ""


## The kept copy was made by an older version that did not find all of it, or keeps it in another form than other PCs: it is made once more from
## itself. False: ask the player.
static func mend() -> bool:
	if not FileAccess.file_exists(keep_path) or RomVersions.is_whole(keep_path) and RomVersions.fits(keep_path) and RomVersions.made(keep_path) >= RomVersions.MADE: return false
	var kept := FileAccess.get_file_as_bytes(keep_path)
	if RomVersions.missing(kept) > 8: return false
	var before := RomVersions.restored(kept)      # what to_usa() has sorted once cannot be sorted again
	var usa := RomVersions.usa(before)
	if usa.size(): return take(usa) == "" and remembered()
	var r := RomVersions.to_usa(before if before.size() else kept)
	keep_notes(r.notes)
	return r.ok and take(r.bytes) == "" and remembered()


## The picture of the DS menu out of the player's ROM, for the task bar: 32 x 32 dots in 16 colours, the first one clear. null: there is none.
static func icon() -> Image:
	var f := FileAccess.open(keep_path, FileAccess.READ)
	if f == null: return null
	f.seek(0x68)
	var at := f.get_32()
	if at == 0 or at + 0x240 > f.get_length(): return null
	f.seek(at + 0x20)
	var dots := f.get_buffer(0x200)
	var colours := f.get_buffer(0x20)
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for i in 1024:                       # in pieces of 8 x 8
		var n := dots[i / 2] >> 4 if i & 1 else dots[i / 2] & 15
		if n == 0: continue
		var c := colours.decode_u16(n * 2)
		image.set_pixel(i / 64 % 4 * 8 + i % 8, i / 256 * 8 + i % 64 / 8, Color((c & 31) / 31.0, (c >> 5 & 31) / 31.0, (c >> 10 & 31) / 31.0))
	image.resize(256, 256, Image.INTERPOLATE_NEAREST)      # else Windows blurs it
	return image


## True when the next start can go on without asking.
static func remembered() -> bool:
	return FileAccess.file_exists(keep_path) and RomStore.is_ready() and RomVersions.is_whole(keep_path) and RomVersions.fits(keep_path)
