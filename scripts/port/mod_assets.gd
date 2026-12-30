class_name PortModAssets
## Recursos de la copia del jugador de Mario vs Luigi y de MiiBumm's Mega Item Mod (flor de hielo y
## Super Hoja), extraídos con `tools/import_mod_assets.py`. No van en el proyecto: se leen en tiempo
## de ejecución, igual que la ROM. Carpeta: variable MOD_ASSETS, user://mod_assets o mod_assets/
## del proyecto (ignorada por git y fuera de las exportaciones).

static var _tex := {}
static var _json := {}
## Personaje del jugador: con Luigi ("luigi/"), las piezas del cuerpo se leen de mod_assets/luigi/
## (las mismas que las de Mario y con sus nombres; las saca import_mod_assets.py). Sin fallback a Mario.
static var character_dir := ""
static var _root := ""
const CHAR_FILES := ["mmim_large", "mmim_small", "mmim_body_", "mvl_all", "mvl_eyes", "mvl_head", "mvl_cap"]
## Piezas propias de cada personaje si las hay (si no, las de Mario): casco de hélice y pañuelo de Luigi.
const CHAR_OPTIONAL := ["mmim_polygon0_001", "scarf", "mmim_hammer_helmet", "mmim_hammer_shell"]


static func _char(name: String) -> String:
	if character_dir == "":
		return name
	for p in CHAR_FILES:
		if name.begins_with(p):
			return character_dir + name
	for p in CHAR_OPTIONAL:
		if name.begins_with(p) and root() != "" and FileAccess.file_exists(root().path_join(character_dir + name)):
			return character_dir + name
	return name


static func root() -> String:
	var env := OS.get_environment("MOD_ASSETS")
	# Predeterminado: junto al proyecto (mod_assets/), en user://, o donde GENERAR.bat los deja
	# (generar_mod_assets/mod_assets, hermana o madre del proyecto).
	if env != "" and FileAccess.file_exists(env.path_join("ice_flower.png")):
		return env
	if _root != "":
		return _root
	# Si hay varias copias (p. ej. una vieja en user://), la más reciente: GENERAR.bat reescribe todo.
	var proj := ProjectSettings.globalize_path("res://")
	var best := ""
	var best_t := -1
	for d in [OS.get_user_data_dir().path_join("mod_assets"), proj.path_join("mod_assets"),
			proj.path_join("../generar_mod_assets/mod_assets"), proj.path_join("../../generar_mod_assets/mod_assets")]:
		var f := String(d).path_join("ice_flower.png")
		if FileAccess.file_exists(f) and int(FileAccess.get_modified_time(f)) > best_t:
			best = d
			best_t = int(FileAccess.get_modified_time(f))
	_root = best
	return best


static func available() -> bool:
	return root() != ""


static func tex(name: String) -> Texture2D:
	name = _char(name)
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = null
	var p := root().path_join(name)
	if root() != "" and FileAccess.file_exists(p):
		var img := Image.load_from_file(p)
		if img:
			t = ImageTexture.create_from_image(img)
	_tex[name] = t
	return t


## Expansion accessories can be installed on their own. Never change
## character_dir while the two player models are being prepared.
const HAMMER_HOME := "user://campaigns/newer_ds/gear"
static var gear_revision := 0
const HammerZip := preload("res://scripts/core/hd/wii/big_zip.gd")


static func _hammer_roots() -> Array[String]:
	var paths: Array[String] = []
	var marker := HAMMER_HOME.path_join("active.txt")
	if FileAccess.file_exists(marker):
		var active := FileAccess.open(marker, FileAccess.READ)
		if active and active.get_length() == 64:
			var key := active.get_buffer(64).get_string_from_ascii()
			if key.length() == 64 and key.is_valid_hex_number(false):
				paths.append(HAMMER_HOME.path_join(key))
	for folder: String in [OS.get_environment("MOD_ASSETS"), "user://mod_assets",
			OS.get_executable_path().get_base_dir().path_join("mod_assets"),
			ProjectSettings.globalize_path("res://mod_assets"), root()]:
		if folder == "" or folder in paths: continue
		paths.append(folder)
		if folder.get_file() == "mod_assets": paths.append(folder + ".zip")
	return paths


static func _hammer_file(folder: String, archive: HammerZip, name: String, limit: int) -> PackedByteArray:
	if archive:
		var size := archive.size_of(name)
		if size <= 0 or size > limit: return PackedByteArray()
		var data := archive.read(name, limit)
		return data if data.size() == size else PackedByteArray()
	var path := folder.path_join(name)
	if not FileAccess.file_exists(path): return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() <= 0 or file.get_length() > limit: return PackedByteArray()
	return file.get_buffer(file.get_length())


static func _hammer_image(data: PackedByteArray) -> Image:
	if data.size() < 33 or data.slice(0, 8).hex_encode() != "89504e470d0a1a0a": return null
	if data.slice(12, 16).get_string_from_ascii() != "IHDR": return null
	for offset in [16, 20]:
		var pixels := data.slice(offset, offset + 4)
		pixels.reverse()
		var side := pixels.decode_u32(0)
		if side < 1 or side > 2048: return null
	var image := Image.new()
	if image.load_png_from_buffer(data) != OK or image.is_empty(): return null
	return image


static func _hammer_source(folder: String, z: HammerZip, prefix: String, which: String) -> Dictionary:
	if which == "icon":
		for file in ["reserve_hammer.png", "hammer_suit.png"]:
			var icon := _hammer_image(_hammer_file(folder, z, prefix + file, 1048576))
			if icon: return {"icon": icon}
		return {}
	var pair := {}
	for part: String in ["helmet", "shell"]:
		var stem := prefix + ("luigi/" if which == "luigi_model" else "") + "mmim_hammer_" + part
		var bytes := _hammer_file(folder, z, stem + ".json", 8388608)
		if bytes.is_empty(): return {}
		var json_data := JSON.new()
		if json_data.parse(bytes.get_string_from_utf8()) != OK or not json_data.data is Dictionary: return {}
		var raw: Dictionary = json_data.data
		if raw.get("space") != "model" or raw.get("bone") != ("face_1" if part == "helmet" else "spin"): return {}
		var image := _hammer_image(_hammer_file(folder, z, stem + ".png", 4194304))
		if not image: return {}
		pair[part] = {"raw": raw, "image": image}
	return pair


static func gear_changed() -> void:
	gear_revision += 1
	_tex.erase("newer/hammer")


static func hammer_parts(which: String) -> Dictionary:
	for folder in _hammer_roots():
		if folder.get_extension().to_lower() == "zip":
			if not FileAccess.file_exists(folder): continue
			var z := HammerZip.new()
			if not z.open(folder): continue
			for prefix in ["", "mod_assets/"]:
				var packed := _hammer_source(folder, z, prefix, which)
				if not packed.is_empty(): return packed
		else:
			var loose := _hammer_source(folder, null, "", which)
			if not loose.is_empty(): return loose
	return {}


static func hammer_icon() -> Texture2D:
	const KEY := "newer/hammer"
	if not _tex.has(KEY):
		var files := hammer_parts("icon")
		_tex[KEY] = ImageTexture.create_from_image(files.icon) if files.has("icon") else null
	return _tex[KEY]


## Sonido de los mods (sfx/<nombre>.wav), o null si no está.
static func sfx(name: String) -> AudioStream:
	var key := "sfx/" + name
	if not _tex.has(key):
		var p := root().path_join(key + ".wav")
		_tex[key] = AudioStreamWAV.load_from_file(p) if root() != "" and FileAccess.file_exists(p) else null
	return _tex[key]


static func json(name: String) -> Variant:
	name = _char(name)
	if not _json.has(name):
		var p := root().path_join(name)
		_json[name] = JSON.parse_string(FileAccess.get_file_as_string(p)) if root() != "" and FileAccess.file_exists(p) else null
	return _json[name]
