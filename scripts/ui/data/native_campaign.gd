class_name NativeCampaign
extends RefCounted
## Read-only NitroFS adapter for player-supplied Newer DS data. The native port
## has its own compiled overlays. Never feed a patch's program to the boot code.
const MODE := "newer_ds"
const MARK := 0x324e4456  # VDN2 in a reserved header field of the private memory image
const FIRST := 131       # the overlays precede every ordinary file in the US layout
const BASE_FILES := 2088
const DIRECTORY_MASK := 0xfff
const PREFIX := 0x236000  # end of the US boot data and banner, rounded to 512
const US_SHA256 := "9f67fef1b4c73e966767f6153431ada3751dc1b0da2c70f386c14a5e3017f354"
const MAX_IMAGE := 256 * 1024 * 1024
const MARKERS := ["zc_levelpreview", "zf_newjyotyu", "zi_wsel", "zj_fsel"]
const STRIDES := [32, 24, 20, 20, 20, 20, 12, 16, 12, 8, 8, 16, 16, 16]


static func digest(data: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish().hex_encode()


static func _fits(data: PackedByteArray, off: int, size: int) -> bool:
	return off >= 512 and size > 0 and off <= data.size() - size


## Walk actual directory references. The public 1.17 file list kept the old
## directory count (20) even though it added subdirectories through 0xf03c.
static func _names(data: PackedByteArray, count: int) -> Dictionary:
	var fnt := data.decode_u32(0x40)
	var size := data.decode_u32(0x44)
	if not _fits(data, fnt, size) or size < 9 or size > 4194304: return {}
	var first := data.decode_u32(fnt)
	var dirs := first >> 3
	if dirs < 1 or dirs > 4096 or first > size or first % 8: return {}
	if data.decode_u16(fnt + 6) not in range(1, dirs + 1): return {}
	var pending := [0]
	var prefixes := {0: ""}
	var files := {}
	var used := {}
	var budget := size
	var pattern := RegEx.create_from_string("^[A-H][0-9]{2}_[0-9]+[.]bin$")
	var areas := {}
	var markers := {}
	while not pending.is_empty():
		var i: int = pending.pop_back()
		var p := fnt + data.decode_u32(fnt + 8 * i)
		var id := data.decode_u16(fnt + 8 * i + 4)
		if p < fnt + first: return {}
		while true:
			if p >= fnt + size or budget <= 0: return {}
			var length := data[p] & 127
			var directory := data[p] & 128
			p += 1
			if length == 0:
				if directory: return {}
				break
			budget -= length + 1
			if p + length + (2 if directory else 0) > fnt + size: return {}
			var name := data.slice(p, p + length).get_string_from_ascii()
			if name.is_empty() or "/" in name or "\\" in name or name in [".", ".."]: return {}
			var path: String = prefixes[i] + "/" + name
			if path.length() > 512 or used.has(path): return {}
			used[path] = true
			p += length
			if directory:
				var ref := data.decode_u16(p)
				var child := ref & DIRECTORY_MASK
				if ref < 0xf000 or child >= dirs or prefixes.has(child): return {}
				p += 2
				pending.append(child)
				prefixes[child] = path
				if i == 0:
					# Version 1.19 renamed the course preview directory.
					var key := "zc_levelpreview" if name.to_lower() == "zc_crsin" else name.to_lower()
					if key in MARKERS: markers[key] = true
			else:
				if id >= count or files.has(id): return {}
				files[id] = path
				if pattern.search(name): areas[id] = path
				id += 1
	return {"paths": files, "area_paths": areas, "markers": markers.size(), "dirs": dirs}


static func inventory(data: PackedByteArray) -> Dictionary:
	if data.size() < 512 or data.size() > MAX_IMAGE or data.decode_u16(0x15c) != 0xcf56: return {}
	var fat := data.decode_u32(0x48)
	var sizes := data.decode_u32(0x4c)
	var overlays := data.decode_u32(0x50)
	var ov_size := data.decode_u32(0x54)
	if not _fits(data, fat, sizes) or sizes % 8 or sizes > 65536 * 8: return {}
	if not _fits(data, overlays, ov_size) or ov_size % 32 or ov_size > 4096 * 32: return {}
	if not _fits(data, data.decode_u32(0x20), data.decode_u32(0x2c)): return {}
	var count := sizes >> 3
	for i in count:
		var start := data.decode_u32(fat + 8 * i)
		var end := data.decode_u32(fat + 8 * i + 4)
		if start > end or end > data.size(): return {}
	for i in (ov_size >> 5):
		if data.decode_u32(overlays + 32 * i + 24) >= count: return {}
	var index := _names(data, count)
	if index.is_empty() or index.area_paths.is_empty(): return {}
	for id: int in index.area_paths:
		if data.decode_u32(fat + 8 * id + 4) <= data.decode_u32(fat + 8 * id): return {}
	index.areas = index.area_paths.size()
	index.files = count
	index.overlays = ov_size >> 5
	return index


static func _file(data: PackedByteArray, id: int) -> PackedByteArray:
	var off := data.decode_u32(0x48) + id * 8
	return data.slice(data.decode_u32(off), data.decode_u32(off + 4))


## The script checks the same block boundaries read by the native course loader.
## Empty optional blocks are legal. Block 7 ends in a four-byte sentinel.
static func inspect_area(area: PackedByteArray) -> Dictionary:
	if area.size() < 112 or area.size() > 0x7000: return {}
	var previous := 112
	for block in STRIDES.size():
		var start := area.decode_u32(block * 8)
		var length := area.decode_u32(block * 8 + 4)
		if not length and block > 7: continue
		if start < previous or start > area.size() - length: return {}
		var payload := length - (4 if block == 6 else 0)
		if payload < 0 or payload % STRIDES[block]: return {}
		if block == 0 and length != 32: return {}
		if block == 6 and area.decode_u16(start + payload) != 0xffff: return {}
		previous = start + length
	var sprites := {}
	var off := area.decode_u32(48)
	for pos in range(off, off + area.decode_u32(52) - 4, 12):
		var id := area.decode_u16(pos)
		if id >= 0x146: return {} # The native loader has 326 kind records.
		sprites[id] = int(sprites.get(id, 0)) + 1
	return {"sprites": sprites, "entrances": area.decode_u32(44) / 20, "paths": area.decode_u32(76) / 8}


static func validate(data: PackedByteArray, base: PackedByteArray, info: Dictionary) -> String:
	if info.is_empty(): return "Incomplete DS file tables. Select the patched game again."
	if info.markers != MARKERS.size() or info.files <= BASE_FILES:
		return "This file lacks Newer DS campaign data. Choose the output of the official patcher."
	if data.size() + PREFIX + info.files * 8 + base.size() > MAX_IMAGE:
		return "This campaign is too large for the native game."
	if base.is_empty(): return "Choose your original game first, then add Newer DS."
	if digest(base) != US_SHA256: return "Newer DS needs the original US game as the base in this build."
	var stock := inventory(base)
	if stock.is_empty() or stock.area_paths != info.area_paths:
		return "The campaign uses a different course file layout."
	var changed := 0
	var actors := {}
	for id: int in stock.area_paths:
		var area := _file(data, id)
		var parsed := inspect_area(area)
		if parsed.is_empty(): return "Invalid course data in " + stock.area_paths[id]
		if area != _file(base, id): changed += 1
		for sprite: int in parsed.sprites:
			actors[sprite] = int(actors.get(sprite, 0)) + int(parsed.sprites[sprite])
	if changed == 0: return "No campaign levels were found. Choose the patched game."
	info.changed = changed
	info.sprites = actors
	return ""


## This temporary image exists only in process memory. The initial code data,
## overlay directory and program resources come exclusively from the verified
## base. Every named file is read from the matching campaign FAT, including
## course blocks, models, textures, effects, level previews and sound banks.
static func mount(base: PackedByteArray, data: PackedByteArray, expected: String) -> PackedByteArray:
	if expected.length() != 64 or digest(data) != expected: return PackedByteArray()
	var info := inventory(data)
	if validate(data, base, info) != "": return PackedByteArray()
	var bytes := base.slice(0, PREFIX)
	var old_fat := base.decode_u32(0x48)
	var fat := base.slice(old_fat, old_fat + FIRST * 8)
	fat.resize(info.files * 8)
	var src := data.decode_u32(0x48)
	for i in range(FIRST, info.files):
		fat.encode_u32(i * 8, PREFIX + data.decode_u32(src + i * 8))
		fat.encode_u32(i * 8 + 4, PREFIX + data.decode_u32(src + i * 8 + 4))
	bytes.append_array(data)
	bytes.resize((bytes.size() + 3) & ~3)
	bytes.encode_u32(0x48, bytes.size())
	bytes.append_array(fat)
	bytes.encode_u32(0x40, PREFIX + data.decode_u32(0x40))
	bytes.encode_u32(0x44, data.decode_u32(0x44))
	bytes.encode_u32(0x4c, fat.size())
	bytes.encode_u32(0x80, bytes.size())
	bytes.encode_u32(0x1ac, MARK)
	for i in 64: bytes[0x1b0 + i] = expected.unicode_at(i)
	return bytes
