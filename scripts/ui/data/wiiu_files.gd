class_name WiiUFiles
## The player's own New Super Mario Bros. U files for the Deluxe graphics (scripts/core/hd/wii reads them).
## The player points at a zip or at any folder: this class finds the game in it, copies the few files that are needed to
## user://wiiu once, checks them and remembers it. The zip or folder is only read. Encrypted dumps are never opened.
##
##   WiiUFiles.is_ours(path) quick: does this zip or folder look like the game?
##   WiiUFiles.check(path)   looks without copying or changing anything, may run on a thread
##   WiiUFiles.start(path)   zip, folder at any level, or a file in it. Works on a worker thread, returns at once
##   WiiUFiles.busy(), progress(), cancel()
##   WiiUFiles.result()      {key, text, ready, all, missing, root} when busy() is false
##   key: "" ready | "some" partly | "none" not this game | "locked" encrypted | "switch" files of the Switch game |
##        "broken" cannot be read | "space" disk full | "cancelled"

const NOTE := "user://wiiu_dir.txt"
const COPY := "user://wiiu"
const PART := "user://wiiu_part"          # until everything is there
const ACTORS := "content/Common/actor"
const LEVELS := "content/Common/course_res_pack"
const SOUND_FILE := "content/CAFE/sound/cafe_redpro_sound.bfsar"
const FIREBALL := preload("res://scripts/core/hd/wii/wiiu_fireball.gd")
const FIREBALL_CORE := "fireball_core.png"
const SOUNDS := "res://scripts/core/hd/wii/suit_sounds.gd"
const STYLE := "res://scripts/core/hd/world/style_N_wiiu.gd"      # the style that is made of these files
const MAPS := "res://scripts/core/hd/wii/wiiu_map_pack.gd"         # the world maps of that style
const MENU := "res://scripts/core/hd/wii/wiiu_menu_pack.gd"
const LIBRARY := "res://scripts/core/hd/wii/library.gd"
const ZIP := "res://scripts/core/hd/wii/big_zip.gd"
const REGION := "US/"
const LOCKED := ["app", "h3", "tmd", "tik", "wud", "wux", "wua", "wuhb", "nsp", "xci"]
const SEARCH := 4000                      # folders to look into at most

static var spare := 60 << 20              # bytes that must stay free on the disk
const MADE := 100 << 20                   # grounds, maps and menu pictures that are made out of the files
const MADE_BY := "made.txt"               # which kind of pack this is, and where the files came from
const MADE_NOW := 5                       # 2: since 1.0.5, with the world maps and the display. 3: with the faces of the Toads. 4: their voices and movements, the ice. Before 1.0.5 there was no such file. 5: slopes and edges of the ground, more words of the Toads, red ring, Bill Blaster
static var _task := -1
static var _stop := false
static var _share := 0.0
static var _result := {}


# ---------------------------------------------------------------- import

static func start(path: String) -> void:
	if busy(): return
	_stop = false
	_share = 0.0
	_result = {}
	_task = WorkerThreadPool.add_task(_run.bind(path), false, "Wii U files")


static func busy() -> bool:
	if _task < 0: return false
	if not WorkerThreadPool.is_task_completed(_task): return true
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	return false


static func progress() -> float: return _share
static func cancel() -> void: _stop = true
static func result() -> Dictionary: return {} if busy() else _result


static func _run(path: String) -> void:
	var r := _import(path.replace("\\", "/").trim_suffix("/"))
	if r.key not in ["cancelled", "space"]: _clear(PART)      # else the next try goes on where this one ended
	r.text = words(r)
	if not r.get("style", true): r.text = "Your files were read, but the Wii U style cannot be used with them. %s" % (
		"These parts of the game are not there: %s. Please choose a complete copy." % _some(r.lacks) if not r.lacks.is_empty() else "Its menus or levels could not be read. Please send a report with F1.")
	elif r.get("quiet", false): r.text += " The sounds of the new power-ups were not among them (content/CAFE/sound), so these keep the DS sounds."
	_result = r
	_share = 1.0


static func _import(path: String) -> Dictionary:
	var from := _source(path)
	if from.key != "": return _answer(from.key)
	var need := {}                        # archive -> true
	for a in needs().values():
		for n: String in a: need[n.to_lower()] = true
	for n: String in _table().get("NICE", []) + _table().get("HYBRID_ARCHIVES", []): need[n.to_lower()] = true
	var jobs := []                        # [name in the source, place below user://wiiu]
	for f: String in from.files:
		var n := f.get_file()
		if n.get_extension().to_lower() == "szs" and need.has(n.get_basename().to_lower()):
			jobs.append([f, "%s/%s" % [LEVELS if f.to_lower().contains("/course_res_pack/") else ACTORS, n]])
	if jobs.is_empty(): return _answer("none")
	for rel in style_files():                # ground and distance for the Wii U style. Without them only that style is missing
		var at := _where(from, rel)
		if at != "" and not jobs.any(func(j: Array) -> bool: return j[1] == "content/" + rel): jobs.append([at, "content/" + rel])
	var mark := PART + "/source.txt"      # what is already there from a try that was stopped is used again
	if not FileAccess.file_exists(mark) or FileAccess.get_file_as_string(mark) != path:
		_clear(PART)
		DirAccess.make_dir_recursive_absolute(PART)
		var m := FileAccess.open(mark, FileAccess.WRITE)
		if m == null or not m.store_string(path): return _answer("space")
		m.close()
	var zip = null
	if from.zip != "":
		zip = load(ZIP).new()
		if not zip.open(from.zip): return _answer("broken")
	var good := {}; var bad := ""
	var sizes := []; var sum := 0
	for j in jobs:
		sizes.append(zip.size_of(j[0]) if zip else _length(j[0]))
		sum += sizes[-1]
	var disk := DirAccess.open("user://")
	if disk == null or disk.get_space_left() < sum + MADE + spare: return _answer("space")
	for i in jobs.size():
		if _stop: return _answer("cancelled")
		if sizes[i] > 32 and _length(PART.path_join(jobs[i][1])) == sizes[i]:
			good[jobs[i][1].get_file().get_basename().to_lower()] = true
			_share = 0.95 * (i + 1) / jobs.size()
			continue
		var d: PackedByteArray = zip.read(jobs[i][0]) if zip else FileAccess.get_file_as_bytes(jobs[i][0])
		var kind := _kind(d)
		if kind != "": bad = kind
		else:
			var to: String = PART.path_join(jobs[i][1])
			DirAccess.make_dir_recursive_absolute(to.get_base_dir())
			var out := FileAccess.open(to + ".new", FileAccess.WRITE)      # a name of its own until it is whole
			if out == null or not out.store_buffer(d): return _answer("space")
			out.close()
			if DirAccess.rename_absolute(to + ".new", to) != OK: return _answer("space")
			good[jobs[i][1].get_file().get_basename().to_lower()] = true
		_share = 0.95 * (i + 1) / jobs.size()
	if good.is_empty(): return _answer(bad if bad != "" else "none")
	var fault := _try(PART)
	if fault != "": return _answer(fault)
	_make_sounds(from, zip)
	_make_fireball(from, zip)
	_make_menu(from, zip)
	_make_scenery(from, zip)
	_make_maps(from, zip)
	_clear(COPY)
	DirAccess.remove_absolute(mark)
	var by := FileAccess.open(PART.path_join(MADE_BY), FileAccess.WRITE)
	if by == null or not by.store_string("%d\n%s" % [MADE_NOW, path]): return _answer("space")
	by.close()
	if DirAccess.rename_absolute(PART, COPY) != OK or not _note(COPY): return _answer("space")
	var out := _count(good, COPY)
	out.quiet = not FileAccess.file_exists(COPY.path_join("suit_sounds.bin"))
	out.style = has_style()
	if not out.style: out.lacks = lacks(from)
	return out


# The sounds of the new suits. Not every copy of the files has them: then the DS sounds stay.
static func _make_sounds(from: Dictionary, zip: RefCounted) -> void:
	if from.sounds == "" or not ResourceLoader.exists(SOUNDS): return
	var s: GDScript = load(SOUNDS)
	var d: PackedByteArray = zip.read(from.sounds) if zip else FileAccess.get_file_as_bytes(from.sounds)
	if d.size(): s.make(d, PART.path_join(s.PACK))


# Optional, authentic particle artwork. Keep the small decoded texture in the
# local import, never ship the particle archive. Older imports can read their
# original extracted folder (or ZIP) without changing anything on disk.
static func _fireball_from(from: Dictionary, zip: RefCounted) -> Image:
	var at := _where(from,FIREBALL.BANK)
	if at == "": return null
	return FIREBALL.image(zip.read(at) if zip else FileAccess.get_file_as_bytes(at))


static func _make_fireball(from: Dictionary, zip: RefCounted) -> void:
	var im := _fireball_from(from,zip)
	if im: im.save_png(PART.path_join(FIREBALL_CORE))


static func fireball_image(folder: String) -> Image:
	var at := folder.path_join(FIREBALL_CORE)
	if FileAccess.file_exists(at):
		var im := Image.load_from_file(at)
		if im and im.get_size() == Vector2i(128,128): return im
	at = folder.path_join("content").path_join(FIREBALL.BANK)
	if FileAccess.file_exists(at): return FIREBALL.image(FileAccess.get_file_as_bytes(at))
	# The imported directory can be used without its source; in that case DS
	# remains. Do not automatically re-import or alter the user's files.
	var parent_path := FileAccess.get_file_as_string(folder.path_join(MADE_BY)).get_slice("\n",1).strip_edges() if FileAccess.file_exists(folder.path_join(MADE_BY)) else ""
	if parent_path == "" or not (FileAccess.file_exists(parent_path) or DirAccess.dir_exists_absolute(parent_path)): return null
	var from := _source(parent_path)
	if from.key != "": return null
	if from.zip == "": return _fireball_from(from,null)
	var zip = load(ZIP).new()
	return _fireball_from(from,zip) if zip.open(from.zip) else null


## Where the files came from, "" when that is not there any more.
static func source() -> String:
	if root() == "": return ""
	var path := FileAccess.get_file_as_string(root().path_join(MADE_BY)).get_slice("\n", 1).strip_edges()
	return path if path != "" and (FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)) else ""


## The sound file out of the place the files once came from, when it is still there. For files that were read by an older version.
static func sound_archive() -> PackedByteArray:
	var path := source()
	if path == "": return PackedByteArray()
	var from := _source(path)
	if from.sounds == "": return PackedByteArray()
	if from.zip == "": return FileAccess.get_file_as_bytes(from.sounds)
	var zip = load(ZIP).new()
	return zip.read(from.sounds) if zip.open(from.zip) else PackedByteArray()


# Pictures and letters for the menus of the Wii U style.
static func _make_menu(from: Dictionary, zip: RefCounted) -> void:
	if not ResourceLoader.exists(MENU): return
	(load(MENU) as GDScript).call("make", func(rel: String) -> PackedByteArray:
		var at := _where(from, rel)
		if at == "" or _stop: return PackedByteArray()
		return zip.read(at) if zip else FileAccess.get_file_as_bytes(at), PART.path_join("menu"))


# The grounds of the Wii U style, ready to use. One reader for all threads, so they take turns.
static func _make_scenery(from: Dictionary, zip: RefCounted) -> void:
	if ResourceLoader.exists(STYLE): (load(STYLE) as GDScript).call("make", _in_turn(from, zip), PART.path_join("scenery"))


static func _in_turn(from: Dictionary, zip: RefCounted) -> Callable:
	var turn := Mutex.new()
	return func(rel: String) -> PackedByteArray:
		var at := _where(from, rel)
		if at == "" or _stop: return PackedByteArray()
		turn.lock()
		var d: PackedByteArray = zip.read(at) if zip else FileAccess.get_file_as_bytes(at)
		turn.unlock()
		return d


# The world maps of the Wii U style. A copy of the game without them keeps the maps of the other styles.
static func _make_maps(from: Dictionary, zip: RefCounted) -> void:
	if not ResourceLoader.exists(MAPS): return
	var folder := PART.path_join("map")
	if not (load(MAPS) as GDScript).call("make", _in_turn(from, zip), folder): _clear(folder)


## Distant views the Wii U style shows, below content/.
static func style_files() -> Array[String]:
	var out: Array[String] = []
	if not ResourceLoader.exists(STYLE): return out
	var c: Dictionary = (load(STYLE) as GDScript).get_script_constant_map()
	for v: String in c.DISTANCE.values():
		var n: String = "Common/distant_view/dv_%s.szs" % v
		if not n in out: out.append(n)
	return out


## The full name of a file below content/, "" when this copy of the game does not have it. The letters lie in a folder with the name of the region:
## US here, another one in a European or Japanese copy. Without them only the menus were missing, but then the style could not be chosen (issue 55).
static func _where(from: Dictionary, rel: String) -> String:
	var at := ""
	if from.zip != "": at = from.names.get(rel.to_lower(), "")
	else:
		at = from.root.path_join("content").path_join(rel)
		if not FileAccess.file_exists(at): at = ""
	if at == "" and rel.begins_with(REGION): at = _in_region(from, rel.trim_prefix(REGION))
	return at


static func _in_region(from: Dictionary, below: String) -> String:
	if from.zip != "":
		var names: Array = from.names.keys()
		names.sort()
		for part: String in [below, below.get_file()]:       # the same place in another region, then the same name anywhere
			for n: String in names: if n.ends_with("/" + part.to_lower()): return from.names[n]
		return ""
	var top: String = from.root.path_join("content")
	var next := [top]
	for depth in 3:                         # content/EU/font, content/EU/English/font
		var deeper := []
		for d: String in next:
			for n in DirAccess.get_directories_at(d):
				var here := d.path_join(n)
				if FileAccess.file_exists(here.path_join(below)): return here.path_join(below)
				if here != top.path_join("Common") and here != top.path_join("CAFE"): deeper.append(here)
		next = deeper
	return ""


## What the Wii U style needs and this copy of the game does not have: files below content/. Asked after reading, when the style still cannot be used.
static func lacks(from: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if ResourceLoader.exists(MENU):
		var c: Dictionary = (load(MENU) as GDScript).get_script_constant_map()
		for f: String in c.PICTURES.keys() + c.FONTS.values(): if not f in c.EXTRA and _where(from, f) == "": out.append(f)
	if ResourceLoader.exists(STYLE):
		var c: Dictionary = (load(STYLE) as GDScript).get_script_constant_map()
		for at: Array in c.GROUND.values():
			var f := LEVELS.trim_prefix("content/").path_join("%s.szs" % at[0])
			if not f in out and _where(from, f) == "": out.append(f)
	return out


## Can the Wii U style be used? Files that were read before 1.0.4 have to be chosen once more.
static func has_style() -> bool:
	return root() != "" and FileAccess.file_exists(root().path_join("menu/menu.json")) and FileAccess.file_exists(root().path_join("scenery/1-1_1.bin"))


## The Wii U style works, but the files were read by an older version: what is new in it is missing.
static func is_older() -> bool:
	return has_style() and FileAccess.get_file_as_string(root().path_join(MADE_BY)).get_slice("\n", 0).to_int() < MADE_NOW


# Where the game is: {key, zip (path or ""), files (full names), root}. Changes nothing.
static func _source(path: String) -> Dictionary:
	var out := {"key": "none", "zip": "", "files": [], "root": "", "sounds": "", "names": {}}
	if FileAccess.file_exists(path):
		if path.get_extension().to_lower() == "zip": return _in_zip(path)
		if path.get_extension().to_lower() in LOCKED:
			out.key = "locked"
			return out
		path = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(path): return out
	var at := find(path)
	if at != "":
		for d in [ACTORS, LEVELS]:
			if not DirAccess.dir_exists_absolute(at.path_join(d)): continue
			for f in DirAccess.get_files_at(at.path_join(d)): out.files.append(at.path_join(d).path_join(f))
		out.key = ""; out.root = at
		out.sounds = at.path_join(SOUND_FILE) if FileAccess.file_exists(at.path_join(SOUND_FILE)) else _sounds_near(path, at)
		return out
	for f in DirAccess.get_files_at(path):    # a folder with the zip in it
		if f.get_extension().to_lower() == "zip":
			var z := _in_zip(path.path_join(f))
			if z.key == "": return z
			if z.key == "locked": out.key = "locked"
		elif f.get_extension().to_lower() in LOCKED: out.key = "locked"
	return out


# The sound file when it does not lie where the game has it: beside the chosen folder, or somewhere in it
static func _sounds_near(path: String, at: String) -> String:
	var todo := [[at, 4], [path, 4]]; var seen := {}; var looked := 0
	while todo.size() and looked < 400:
		var one: Array = todo.pop_front()
		if seen.has(one[0]) or not DirAccess.dir_exists_absolute(one[0]): continue
		seen[one[0]] = true; looked += 1
		for f in DirAccess.get_files_at(one[0]):
			if f.to_lower() == SOUND_FILE.get_file().to_lower(): return one[0].path_join(f)
		if one[1] > 0:
			for d in DirAccess.get_directories_at(one[0]): todo.append([one[0].path_join(d), one[1] - 1])
	return ""


static func _in_zip(path: String) -> Dictionary:
	var out := {"key": "none", "zip": path, "files": [], "root": path, "sounds": "", "names": {}}
	var z = load(ZIP).new()
	if not z.open(path):
		out.key = "broken"
		return out
	var here := "/" + ACTORS.to_lower() + "/"; var levels := "/" + LEVELS.to_lower() + "/"
	var found := false
	for f: String in z.files():
		var low := "/" + f.to_lower()
		if f.ends_with("/"): continue
		var below := low.find("/content/")
		if below >= 0: out.names[low.substr(below + 9)] = f
		if low.contains(here): out.files.append(f); found = true
		elif low.contains(levels): out.files.append(f)
		elif low.ends_with("/" + SOUND_FILE.get_file().to_lower()): out.sounds = f        # wherever it lies in there
		elif f.get_extension().to_lower() in LOCKED: out.key = "locked"
	if found: out.key = ""
	return out


static func _length(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	return f.get_length() if f else 0


# "" = a file as the Wii U game has it.
static func _kind(d: PackedByteArray) -> String:
	if d.size() < 32: return "broken"
	return "" if d.slice(0, 4).get_string_from_ascii() in ["Yaz0", "SARC", "FRES"] else "locked"


# Reads one small model for real, with the code the game uses. "" = it can be used.
static func _try(folder: String) -> String:
	if not ResourceLoader.exists(LIBRARY): return ""
	var lib = load(LIBRARY)
	var fault := "broken"
	for f in DirAccess.get_files_at(folder.path_join(ACTORS)):
		if f.get_basename().to_lower() not in ["i_kinoko", "kuribo", "i_star", "mariomdl"]: continue
		var inside: Dictionary = lib._contents(folder.path_join(ACTORS).path_join(f))
		for n in inside:
			var d: PackedByteArray = lib.Packs.unpack(inside[n])
			if d.size() > 8 and d.slice(0, 8).get_string_from_ascii() == "FRES    ": return "switch"     # its mark in the Switch game
			var r = lib._reader(d)
			if r and r.model_names().size() and r.model(r.model_names()[0]) != null: return ""
	return fault


static func _clear(folder: String) -> void:       # only ever the two folders of this class
	if folder != COPY and folder != PART and not folder.begins_with(COPY + "/") and not folder.begins_with(PART + "/"): return
	if not DirAccess.dir_exists_absolute(folder): return
	for f in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder): _clear(folder.path_join(d))
	DirAccess.remove_absolute(folder)


# ---------------------------------------------------------------- answers

static func _answer(key: String, at := "") -> Dictionary:
	return {"key": key, "root": at, "ready": 0, "all": needs().size(), "files": 0, "missing": PackedStringArray()}


static func _count(good: Dictionary, at: String) -> Dictionary:
	var out := _answer("", at)
	out.files = good.size()
	var list := needs()
	for n: String in list:
		if list[n].all(func(a: String) -> bool: return good.has(a.to_lower())): out.ready += 1
		else: out.missing.append(n)
	out.key = "" if out.ready == out.all else "some"
	return out


## What to tell the player.
static func words(r: Dictionary) -> String:
	match r.key:
		"": return "Your files are ready: all %d characters and objects were found. The next level uses them." % r.all
		"some": return "Your files are ready, but only %d of %d characters and objects were found. Missing: %s. These keep the DS look." % [r.ready, r.all, _some(r.missing)]
		"none": return "New Super Mario Bros. U was not found here. Choose the folder that has \"content\", \"code\" and \"meta\" in it, or a zip of it."
		"locked": return "These files are still packed (.wua, .wux, .wud or .app). The game needs your own copy unpacked: a folder, or a zip of it, with the three folders \"code\", \"content\" and \"meta\" in it. A dump made with Dumpling on the Wii U looks like that."
		"switch": return "These files are from the Switch version. Only the Wii U version can be used."
		"broken": return "The files could not be read. The zip or the folder may be damaged or incomplete."
		"space": return "The files could not be saved. Please check that there is about 300 MB of free disk space."
		"cancelled": return "Stopped. Choose the same files again to go on."
	return ""


static func _some(names: PackedStringArray) -> String:
	if names.size() <= 6: return ", ".join(names)
	return "%s and %d more" % [", ".join(names.slice(0, 5)), names.size() - 5]


## Character or object -> the archives it needs, all of them.
static func needs() -> Dictionary: return _table().get("NEEDS", {})


static func _table() -> Dictionary:
	if not ResourceLoader.exists(LIBRARY): return {}
	return (load(LIBRARY) as GDScript).get_script_constant_map().Table.get_script_constant_map()


# ---------------------------------------------------------------- folders

## Quick: does this zip or folder look like the game?
static func is_ours(path: String) -> bool:
	return _source(path.replace("\\", "/").trim_suffix("/")).key == ""


## The folder that holds content/: the chosen one, one above it, or one somewhere inside it. "" when there is none.
static func find(path: String) -> String:
	path = path.replace("\\", "/").trim_suffix("/")
	var up := path
	for i in 5:
		if up == "": break
		if DirAccess.dir_exists_absolute(up.path_join(ACTORS)): return up
		if up.get_base_dir() == up: break
		up = up.get_base_dir()
	var next := [path]
	var seen := 0
	for depth in 4:                       # one level after the other, so the nearest one wins
		var below := []
		for d: String in next:
			for n in DirAccess.get_directories_at(d):
				seen += 1
				if seen > SEARCH: return ""
				if n.begins_with(".") or n.begins_with("$"): continue
				if DirAccess.dir_exists_absolute(d.path_join(n).path_join(ACTORS)): return d.path_join(n)
				below.append(d.path_join(n))
		next = below
	return ""


## The folder in use, "" when none was chosen or it is gone.
## Every picture and every letter of the Wii U style asks for this, about 80 times for one look of the display. With a file opened and read each time the
## display took 24 ms, once a second and for two seconds after every coin (report of 30 Dec: it stutters at the first block). So the answer is kept.
static func root() -> String:
	var now := Time.get_ticks_msec()
	if now - _root_ms >= ROOT_KEPT_MS:
		_root = _read_root()
		_root_ms = now
	return _root


const ROOT_KEPT_MS := 1000         # somebody can take the folder away while the game runs
const LONG_AGO := -1000000
static var _root := ""
static var _root_ms := LONG_AGO


static func _read_root() -> String:
	if not FileAccess.file_exists(NOTE): return ""
	var r := FileAccess.get_file_as_string(NOTE).strip_edges()
	return r if DirAccess.dir_exists_absolute(r.path_join(ACTORS)) else ""


## Uses a folder where it is, without a copy. A zip is unpacked first: that is start(), ask busy().
static func use(path: String) -> bool:
	if path.get_extension().to_lower() == "zip":
		start(path)
		return true
	return _note(path)


static func _note(folder: String) -> bool:
	var f := FileAccess.open(NOTE, FileAccess.WRITE)
	var fine := f != null and f.store_string(folder)
	if f: f.close()
	_root_ms = LONG_AGO
	return fine


static func _no_note() -> void:
	if FileAccess.file_exists(NOTE): DirAccess.remove_absolute(NOTE)
	_root_ms = LONG_AGO


static func forget() -> void:
	_no_note()
	_clear(COPY)
	_clear(PART)
	_root_ms = LONG_AGO


## Looks at a zip or folder without copying or changing anything: {key, text, ready, all, missing, files, root}.
## root is the folder that holds content/, or the zip. A zip is judged by its names, only start() reads the files.
static func check(path: String) -> Dictionary:
	var from := _source(path.replace("\\", "/").trim_suffix("/"))
	var out := _answer(from.key)
	if from.key == "":
		var good := {}
		for f: String in from.files:
			if from.zip == "":
				var h := FileAccess.open(f, FileAccess.READ)
				if h == null or _kind(h.get_buffer(32) if h.get_length() >= 32 else h.get_buffer(4) + PackedByteArray(range(28))) != "": continue
			good[f.get_file().get_basename().to_lower()] = true
		out = _answer("locked", from.root) if good.is_empty() else _count(good, from.root)
	out.text = words(out)
	return out
