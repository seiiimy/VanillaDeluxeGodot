class_name SaveStates
## Save states: the whole running game in a file, eight places per campaign.
##
##     SaveStates.save(bytes, "vanilla", 3, {"place": "World 1-3"}, picture)      "" or the key of a text that says what went wrong
##     SaveStates.look("vanilla", 3)       what is in a place, {} = nothing
##     SaveStates.bytes("vanilla", 3)      for NsmbCore.state_load(). Empty when the file is damaged or was not made here
##
## The core makes the bytes and takes them back (core/ext/host/host_state.cpp). They hold addresses and stacks of the running
## program. So a state fits only to the version that made it, and one from somebody else could make the game do anything: every
## file is signed with a random number that never leaves this PC, and a file without the right signature is not opened.

const PLACES := 8
const MAGIC := "VDSTATE1"
const LARGEST := 16 << 20
const PICTURE := Vector2i(320, 180)
## LINK_STATE_* of core/ext/link.h
const WHY := {1: "state.busy", 2: "state.not_here", 3: "state.not_kept", 4: "state.damaged", 5: "state.version", 6: "state.rom", 7: "state.other", 8: "state.damaged"}

static var folder := "user://core/states"


static func path(mode: String, n: int) -> String: return "%s/%s_%d.state" % [folder, mode if mode in ["deluxe", "newer_ds"] else "vanilla", n]


static func version() -> String: return str(ProjectSettings.get_setting("application/config/version", ""))


static func _sign(data: PackedByteArray) -> PackedByteArray:
	var file := folder + "/key"
	var key := FileAccess.get_file_as_bytes(file) if FileAccess.file_exists(file) else PackedByteArray()
	if key.size() != 32:
		key = Crypto.new().generate_random_bytes(32)
		DirAccess.make_dir_recursive_absolute(folder)
		var f := FileAccess.open(file, FileAccess.WRITE)
		if f == null: return PackedByteArray()
		f.store_buffer(key)
		f.close()
	var h := HMACContext.new()
	if h.start(HashingContext.HASH_SHA256, key) != OK or h.update(data) != OK: return PackedByteArray()
	return h.finish()


static func _part(b: PackedByteArray) -> PackedByteArray:
	var size := PackedByteArray()
	size.resize(4)
	size.encode_u32(0, b.size())
	return size + b


static func save(state: PackedByteArray, mode: String, n: int, info: Dictionary, picture: Image) -> String:
	if state.size() < 64: return WHY.get(state[0] if state.size() == 1 else 0, "state.not_kept")
	var pic := PackedByteArray()
	if picture:
		var small := picture.duplicate() as Image
		small.convert(Image.FORMAT_RGB8)
		small.resize(PICTURE.x, PICTURE.y, Image.INTERPOLATE_LANCZOS)
		pic = small.save_jpg_to_buffer(0.85)
	var head := info.duplicate()
	head.merge({"time": int(Time.get_unix_time_from_system()), "version": version(), "size": state.size()}, true)
	var all := MAGIC.to_ascii_buffer() + _part(JSON.stringify(head).to_utf8_buffer()) + _part(pic) + _part(state.compress(FileAccess.COMPRESSION_ZSTD))
	var mark := _sign(all)
	if mark.size() != 32: return "state.not_kept"
	DirAccess.make_dir_recursive_absolute(folder)
	var to := path(mode, n)
	var f := FileAccess.open(to + ".new", FileAccess.WRITE)
	if f == null: return "state.not_kept"
	f.store_buffer(all)
	f.store_buffer(mark)
	var good := f.get_error() == OK
	f.close()
	if not good or DirAccess.rename_absolute(to + ".new", to) != OK: return "state.not_kept"
	return ""


## [head, picture, packed state], or [] when this is no file of this PC.
static func _open(file: String) -> Array:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null or f.get_length() < MAGIC.length() + 44 or f.get_length() > LARGEST: return []
	var all := f.get_buffer(f.get_length() - 32)
	var mark := f.get_buffer(32)
	if all.slice(0, MAGIC.length()) != MAGIC.to_ascii_buffer(): return []
	if not Crypto.new().constant_time_compare(_sign(all), mark): return []
	var parts := []
	var at := MAGIC.length()
	for i in 3:
		if at + 4 > all.size(): return []
		var size := all.decode_u32(at)
		if size > all.size() - at - 4: return []
		parts.append(all.slice(at + 4, at + 4 + size))
		at += 4 + size
	var head = JSON.parse_string((parts[0] as PackedByteArray).get_string_from_utf8())
	return [head, parts[1], parts[2]] if head is Dictionary else []


## What stands in the menu: place, players, time, version, fits (this version made it), picture (Texture2D or null). {} = nothing is there,
## {"damaged": true} = a file that cannot be used.
static func look(mode: String, n: int) -> Dictionary:
	if not FileAccess.file_exists(path(mode, n)): return {}
	var a := _open(path(mode, n))
	if a.is_empty(): return {"damaged": true}
	var out: Dictionary = a[0]
	out.fits = str(out.get("version", "")) == version()
	out.picture = null
	var i := Image.new()
	if not (a[1] as PackedByteArray).is_empty() and i.load_jpg_from_buffer(a[1]) == OK: out.picture = ImageTexture.create_from_image(i)
	return out


static func bytes(mode: String, n: int) -> PackedByteArray:
	var a := _open(path(mode, n))
	if a.is_empty(): return PackedByteArray()
	var size := int(a[0].get("size", 0))
	if size <= 0 or size > LARGEST: return PackedByteArray()
	return (a[2] as PackedByteArray).decompress(size, FileAccess.COMPRESSION_ZSTD)


static func remove(mode: String, n: int) -> void:
	if FileAccess.file_exists(path(mode, n)): DirAccess.remove_absolute(path(mode, n))
