class_name CampaignPack
extends RefCounted
## An optional, local campaign. Never make these bytes the base ROM, or start
## the stock native executable with data requiring different game code.
const BigZip := preload("res://scripts/core/hd/wii/big_zip.gd")
const MAX_SIZE := 256 * 1024 * 1024
const TYPES := ["nds", "srl"]
const OFFLINE_119 := "b1c496ab8dc339c6781f59827da058dd097225f3e64352997a7f4a2d079c996a"
const PATCH_119 := "5b19924953639e0327f058423484a102351144fb50de5744018f9c12cf637110"
const IMAGE_119 := "85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6"
const US_PATCH_NAME := "a2ddba012e5c3c2096d0be57cc273be5"
const PATCHES := ["xdelta", "xdelta3", "vcdiff", "7z"]
const INPUTS := ["nds", "srl", "zip", "xdelta", "xdelta3", "vcdiff", "7z"]
const NOTICE := "Some levels may not work yet."
static var folder := "user://campaigns/newer_ds"


static func _error(reason: String) -> Dictionary:
	return {"ok": false, "message": reason}


static func _fits(b: PackedByteArray, start: int, length: int) -> bool:
	return start >= 0x200 and length > 0 and start <= b.size() - length


static func _name_in_banner(data: PackedByteArray) -> bool:
	if data.size() < 0x200: return false
	if "NEWER" in data.slice(0, 12).get_string_from_ascii().to_upper(): return true
	var banner := data.decode_u32(0x68)
	if not _fits(data, banner, 0x840): return false
	# The first six language titles are each 128 UTF-16 code units.
	for lang in 6:
		var start := banner + 0x240 + lang * 0x100
		if "NEWER" in data.slice(start, start + 0x100).get_string_from_utf16().to_upper(): return true
	return false


static func looks_like_campaign(data: PackedByteArray, name: String) -> bool:
	if _name_in_banner(data): return true
	if data.size() < 512: return false
	# The file may have been renamed by the patcher or by the player.
	var count := data.decode_u32(0x4c) >> 3
	if count > NativeCampaign.BASE_FILES and inventory(data).get("markers", 0) >= 2: return true
	return "newer" in name.get_file().to_lower() and count > NativeCampaign.BASE_FILES


## An official multi-region patch collection can be used directly with a US
## base. Refuse other ambiguous selections instead of picking the first game.
static func _candidates(names: Array) -> Array:
	if names.size() <= 1: return names
	var roms := names.filter(func(item: String) -> bool: return item.get_extension().to_lower() in TYPES)
	if roms.size() == 1 and "newer" in str(roms[0]).get_file().to_lower(): return roms
	if not roms.is_empty(): return names
	var usa := names.filter(func(item: String) -> bool:
		return item.get_file().get_basename().to_lower() in ["us", "usa", US_PATCH_NAME] and item.get_extension().to_lower() in PATCHES)
	return usa if usa.size() == 1 else names


static func _read(path: String) -> Dictionary:
	if DirAccess.dir_exists_absolute(path):
		for nested in ["data/patches", "patches"]:
			var us := path.path_join(nested).path_join(US_PATCH_NAME + ".xdelta")
			if FileAccess.file_exists(us): return _read(us)
		var names := Array(DirAccess.get_files_at(path)).filter(func(n: String) -> bool:
			return not n.begins_with(".") and n.get_extension().to_lower() in INPUTS)
		names = _candidates(names)
		if names.size() != 1: return _error("Choose the patched game or its US patch inside this folder.")
		path = path.path_join(names[0])
	if not FileAccess.file_exists(path): return _error("Campaign file missing. Choose it again.")
	var ext := path.get_extension().to_lower()
	var data: PackedByteArray
	var name := path.get_file()
	if ext == "zip":
		var z := BigZip.new()
		if not z.open(path): return _error("Cannot open this ZIP.")
		var items := Array(z.files()).filter(func(n: String) -> bool:
			return n.get_extension().to_lower() in (TYPES + PATCHES) and not n.get_file().begins_with(".") and not n.begins_with("__MACOSX/"))
		items = _candidates(items)
		if items.size() != 1: return _error("Choose a ZIP with one patched DS game or its US patch.")
		name = items[0]
		var size := z.size_of(name)
		if size < 5 or size > MAX_SIZE: return _error("Unexpected size for a DS campaign.")
		data = z.read(name)
		if data.size() != size: return _error("Could not unpack this campaign.")
	elif ext in TYPES or ext in PATCHES:
		var f := FileAccess.open(path, FileAccess.READ)
		if not f or f.get_length() > MAX_SIZE: return _error("Cannot read this campaign or it exceeds 256 MB.")
		data = f.get_buffer(f.get_length())
	else:
		return _error("Choose the Windows .7z, a patched .nds, or a US patch.")
	return {"ok": true, "data": data, "name": name}


static func inventory(data: PackedByteArray) -> Dictionary:
	return NativeCampaign.inventory(data)


static func _pack_path(id: String) -> String:
	return folder.path_join("packages").path_join(id + ".nds")


## A single, atomically replaced pointer activates a complete installation.
## An interrupted copy or a different version leaves the previous one intact.
static func active_id() -> String:
	var path := folder.path_join("current.txt")
	if not FileAccess.file_exists(path): return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() != 64: return ""
	var id := f.get_buffer(64).get_string_from_ascii()
	if id.length() != 64 or not id.is_valid_hex_number(false): return ""
	return id if FileAccess.file_exists(_pack_path(id)) else ""


static func staged() -> bool:
	return active_id() != ""


static func mode_of(settings: Dictionary) -> String:
	if settings.get("mode", "") != "coop": return "vanilla"
	if settings.has("newer"): return NativeCampaign.MODE
	return "deluxe" if settings.get("files", "") == "deluxe" or settings.get("deluxe", false) else "vanilla"


static func mismatch(settings: Dictionary, id: String) -> String:
	if not settings.has("newer"): return ""
	if settings.get("mode", "") != "coop" or settings.get("deluxe", false):
		return "That room has incompatible campaign settings."
	if id == "": return "Install Newer DS before joining this room."
	if id != settings.newer: return "Everyone needs the same Newer DS version. Check which patch the host used."
	return ""


static func mounted(base: PackedByteArray, id: String) -> PackedByteArray:
	if id.is_empty() or id != active_id(): return PackedByteArray()
	var f := FileAccess.open(_pack_path(id), FileAccess.READ)
	if not f or f.get_length() > MAX_SIZE: return PackedByteArray()
	return NativeCampaign.mount(base, f.get_buffer(f.get_length()), id)


static func stage(path: String, required_id := "") -> Dictionary:
	var read := _read(path)
	if not read.ok: return read
	var data: PackedByteArray = read.data
	var base := SaveVault._read(RomCheck.keep_path)
	if str(read.name).get_extension().to_lower() in PATCHES:
		if NativeCampaign.digest(base) != NativeCampaign.US_SHA256:
			return _error("Choose the original US game before adding a patch.")
		var source_id := NativeCampaign.digest(data)
		if str(read.name).get_extension().to_lower() == "7z" and source_id != OFFLINE_119:
			return _error("Choose the Newer DS 1.19 Windows download or a patched .nds file.")
		if not CoreNative.available(): return _error("The native importer is unavailable. Choose your patched .nds instead.")
		var importer: RefCounted = ClassDB.instantiate(&"NsmbCore")
		if not importer.has_method(&"apply_campaign_patch"):
			return _error("This version needs the patched .nds from newerteam.com/ds/.")
		data = importer.call(&"apply_campaign_patch", base, data)
		if source_id in [OFFLINE_119, PATCH_119] and NativeCampaign.digest(data) != IMAGE_119:
			return _error("The 1.19 patch did not match the official output. Your previous installation is unchanged.")
		if data.is_empty():
			return _error("This patch is damaged, compressed or for another version. Choose the .nds from the official patcher instead.")
	var info := inventory(data)
	if info.is_empty(): return _error("The campaign has incomplete or invalid DS data.")
	var digest := NativeCampaign.digest(data)
	if digest == NativeCampaign.US_SHA256: return _error("That is your base game. Choose the patched Newer DS copy.")
	var problem := NativeCampaign.validate(data, base, info)
	if problem != "": return _error(problem)
	if required_id != "" and digest != required_id:
		return _error("This file does not match the room. Your current campaign is unchanged.")
	var dest := _pack_path(digest)
	if not FileAccess.file_exists(dest) or FileAccess.get_sha256(dest) != digest:
		if not SaveVault._write(dest, data): return _error("Could not store the campaign. Check free space.")
	if not SaveVault._write(folder.path_join("current.txt"), digest.to_ascii_buffer()):
		return _error("Could not select this campaign. The previous copy is still active.")
	return {"ok": true, "sha256": digest, "areas": info.areas, "changed": info.changed, "sprites": info.sprites,
		"message": "Newer DS added to Select a File. It has its own saves. " + NOTICE}


static func discover(beside: String) -> String:
	if staged(): return ""
	var inbox := beside.path_join("Campaigns")
	for path in [inbox.path_join("Newer DS"), inbox.path_join("newer_ds"), inbox]:
		if not DirAccess.dir_exists_absolute(path): continue
		for nested in ["data/patches", "patches"]:
			var us := str(path).path_join(nested).path_join(US_PATCH_NAME + ".xdelta")
			if FileAccess.file_exists(us): return us
		for file in DirAccess.get_files_at(path):
			if not file.begins_with(".") and file.get_extension().to_lower() in INPUTS: return path
	# Migrate the earlier preview's local copy without scanning the player's drives.
	var previous := folder.path_join("campaign.nds")
	if FileAccess.file_exists(previous): return previous
	var matches: Array = []
	for file in DirAccess.get_files_at(beside):
		if not file.begins_with(".") and "newer" in file.to_lower() and file.get_extension().to_lower() in INPUTS:
			matches.append(file)
	matches = _candidates(matches)
	return beside.path_join(matches[0]) if matches.size() == 1 else ""


## Copy only the known cosmetic files. The user may have a whole mod
## collection in this folder. Keep it separate from the campaign image.
const Gear := preload("res://scripts/port/mod_assets.gd")
const GearModel := preload("res://scripts/core/hd/wii/hammer_parts.gd")


static func is_gear(path: String) -> bool:
	return path.get_file().to_lower() in ["mod_assets", "mod_assets.zip", "hammer.zip"]


static func install_gear(path: String) -> String:
	var z: BigZip
	if not DirAccess.dir_exists_absolute(path):
		z = BigZip.new()
		if not z.open(path): return "invalid"
	var files := {}
	for which: String in ["mario_model", "luigi_model", "icon"]:
		for prefix: String in ["", "mod_assets/"]:
			var parts := Gear._hammer_source(path, z, prefix, which)
			if parts.is_empty(): continue
			if which == "icon":
				files["reserve_hammer.png"] = parts.icon.save_png_to_buffer()
				break
			var complete := {}
			for part: String in ["helmet", "shell"]:
				var raw: Dictionary = parts[part].raw
				if GearModel._surface(raw, Transform3D.IDENTITY, 0, 0).is_empty(): return "invalid"
				var stem := ("luigi/" if which == "luigi_model" else "") + "mmim_hammer_" + part
				complete[stem + ".json"] = JSON.stringify(raw, "", true, true).to_utf8_buffer()
				complete[stem + ".png"] = parts[part].image.save_png_to_buffer()
			files.merge(complete)
			break
	if files.is_empty(): return "invalid"
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for name: String in files:
		if files[name].is_empty(): return "invalid"
		hash.update(name.to_utf8_buffer())
		hash.update(files[name])
	var id := hash.finish().hex_encode()
	var home := Gear.HAMMER_HOME.path_join(id)
	for name: String in files:
		if not SaveVault._write(home.path_join(name), files[name]): return "storage"
	if not SaveVault._write(Gear.HAMMER_HOME.path_join("active.txt"), id.to_ascii_buffer()): return "storage"
	return "icon" if files.size() == 1 else "installed"
