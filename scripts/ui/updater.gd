class_name Updater
extends Node
## Puts the newest version in the place of this one: loads the download of the release page (the same kind the player has, with or
## without DLSS 5), compares it with the checksum GitHub gives for it, unpacks it beside the program and changes the files.
##
##   why_not()              "" = it can be done here
##   begin(release)         release: the answer of GitHub, see NewVersion. Then look at state and progress()
##   swap()                 after READY: "" = done, the program has to end now and start again. Else the file that Windows did not give
##   tidy()                 at the next start: true when that is the new version. The old one goes away then, not earlier
##
## Windows lets a running program be renamed, not overwritten. So the old files move into a folder of their own, complete, and the new ones
## take their names. Until the new version stands in its menu the old one is still there and can be started from that folder.
## When one file cannot be moved, all go back and nothing has changed. Saves, options and the player's own files lie elsewhere (user://).

enum { IDLE, LOADING, CHECKING, READY, FAILED }

const PROGRAM := "Vanilla Deluxe.exe"
const NEEDED: Array[String] = [PROGRAM, "nsmb_core.exe", "nsmb_core.windows.x86_64.dll"]
const DLSS5 := "nvngx_dlssnr.dll"                 # only the large download has it
const HOME := "https://github.com/seiiimy/VanillaDeluxeGodot/releases/download/"
const WORK := "update"                            # beside the program, while it is loaded
const BEFORE := "previous version"
const LIST := "files.txt"                         # in both folders: what belongs to them. Without it a folder is not ours and stays
const STALLS := 40000                             # ms without a single byte

static var place := ""                            # tests: another folder than that of the program
static var home := HOME                           # tests: a server on this PC

var state := IDLE
var problem := ""                                 # after FAILED: a text of UiText, "" = it was stopped by the player
var size := 0                                     # bytes of the download
var files: Array[String] = []                     # what was unpacked, paths below the folder

var _thread: Thread
var _why := ""                                    # what the thread found wrong
var _sum := ""
var _got := 0
var _share := 0.0                                 # of checking and unpacking
var _checks := false
var _stop := false


static func campaign_beta() -> bool:
	return ProjectSettings.get_setting("application/config/custom_user_dir_name", "") == "VanillaDeluxe-CampaignBeta"


static func folder() -> String:
	# The stable updater replaces the entire game. Never cross release channels.
	if campaign_beta(): return ""
	if place != "": return place
	if not OS.has_feature("template") or OS.get_name() != "Windows" or OS.get_executable_path().get_file() != PROGRAM: return ""
	return OS.get_executable_path().get_base_dir()


static func why_not() -> String:
	var here := folder()
	if here == "": return "not here"
	var try := here.path_join("update.tmp")       # a folder of Windows, or a disk that cannot be written
	var f := FileAccess.open(try, FileAccess.WRITE)
	if f == null: return "no write access"
	f.close()
	DirAccess.remove_absolute(try)
	return ""


## The download for this player: {"url", "size", "sum", "name"}, {} = none that can be trusted.
static func pick(release: Dictionary) -> Dictionary:
	var large := FileAccess.file_exists(folder().path_join(DLSS5))
	var assets: Variant = release.get("assets", [])
	if not assets is Array: return {}
	for a: Variant in assets:
		if not a is Dictionary: continue
		var n := str(a.get("name", "")); var url := str(a.get("browser_download_url", "")); var sum := str(a.get("digest", ""))
		if not n.ends_with("-Windows-x64" + ("-DLSS5.zip" if large else ".zip")) or not n.is_valid_filename(): continue
		if not url.begins_with(home) or not sum.begins_with("sha256:") or sum.length() != 71 or not sum.substr(7).is_valid_hex_number(): continue
		return {"url": url, "size": int(a.get("size", 0)), "sum": sum.substr(7).to_lower(), "name": n}
	return {}


func begin(release: Dictionary) -> void:
	var want := pick(release)
	if want.is_empty() or want.size <= 0: return _fail("update.none")
	var work := folder().path_join(WORK)
	_remove(work)
	if DirAccess.make_dir_recursive_absolute(work) != OK: return _fail("update.disk")
	var d := DirAccess.open(work)
	if d == null or d.get_space_left() < want.size * 5: return _fail("update.disk")      # the download, what is in it, and the version before
	size = want.size
	_sum = want.sum
	_note(work, [want.name])
	state = LOADING
	_thread = Thread.new()
	_thread.start(_work.bind(want.url, work.path_join(want.name), work))


func bytes() -> int: return _got


## 0 to 1, over loading, checking and unpacking
func progress() -> float:
	match state:
		LOADING: return 0.85 * clampf(float(_got) / maxi(size, 1), 0.0, 1.0)
		CHECKING: return 0.85 + 0.15 * _share
		READY: return 1.0
	return 0.0


## The player does not want it any more.
func stop() -> void: _stop = true


func _process(_delta: float) -> void:
	if _thread == null: return
	if _checks and state == LOADING: state = CHECKING
	if _thread.is_alive(): return
	_thread.wait_to_finish()
	_thread = null
	if _stop: _fail("")
	elif _why != "": _fail(_why)
	else: state = READY


func _exit_tree() -> void:
	_stop = true
	if _thread: _thread.wait_to_finish()
	_thread = null


func _fail(why: String) -> void:
	state = FAILED
	problem = why
	if folder() != "": _remove(folder().path_join(WORK))


# ---------------------------------------------------------------- in the thread

func _work(url: String, zip: String, work: String) -> void:
	_why = _load(url, zip)
	if _why != "" or _stop: return
	_checks = true
	_check(zip, work)


# HTTPRequest cannot be used: to stop it, it waits for the next piece, and on a dead line that never comes
func _load(url: String, zip: String) -> String:
	for hop in 8:                                 # GitHub sends one on to the server that has the file
		if not url.begins_with("https://") and not url.begins_with(home): return "update.net"
		var safe := url.begins_with("https://")
		var rest := url.get_slice("://", 1)
		var host := rest.get_slice("/", 0)
		var port := int(host.get_slice(":", 1)) if ":" in host else 443 if safe else 80
		var web := HTTPClient.new()
		web.read_chunk_size = 1 << 18
		if web.connect_to_host(host.get_slice(":", 0), port, TLSOptions.client() if safe else null) != OK: return "update.net"
		if not _wait(web, [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]) or web.get_status() != HTTPClient.STATUS_CONNECTED: return "update.net"
		if web.request(HTTPClient.METHOD_GET, rest.substr(host.length()), ["User-Agent: VanillaDeluxe", "Accept: application/octet-stream"]) != OK: return "update.net"
		if not _wait(web, [HTTPClient.STATUS_REQUESTING]) or not web.has_response(): return "update.net"
		var code := web.get_response_code()
		if code in [301, 302, 303, 307, 308]:
			var next := ""
			for h in web.get_response_headers(): if h.to_lower().begins_with("location:"): next = h.substr(9).strip_edges()
			if next.begins_with("/"): next = url.left(url.length() - rest.length() + host.length()) + next
			url = next
			continue
		if code != 200: return "update.net"
		var out := FileAccess.open(zip, FileAccess.WRITE)
		if out == null: return "update.disk"
		var since := Time.get_ticks_msec()
		while web.get_status() == HTTPClient.STATUS_BODY and not _stop:
			web.poll()
			var part := web.read_response_body_chunk()
			if part.is_empty():
				if Time.get_ticks_msec() - since > STALLS: return "update.net"
				OS.delay_msec(2)
				continue
			since = Time.get_ticks_msec()
			if not out.store_buffer(part): return "update.disk"
			_got += part.size()
			if _got > size: return "update.broken"
		out.close()
		return "" if _got == size or _stop else "update.net"
	return "update.net"


func _wait(web: HTTPClient, during: Array) -> bool:
	var since := Time.get_ticks_msec()
	while web.get_status() in during and not _stop:
		web.poll()
		if Time.get_ticks_msec() - since > STALLS: return false
		OS.delay_msec(5)
	return not _stop


# Is it the file of the release page, and what is in it
func _check(zip: String, work: String) -> void:
	var f := FileAccess.open(zip, FileAccess.READ)
	if f == null or f.get_length() != size:
		_why = "update.broken"
		return
	var c := HashingContext.new()
	c.start(HashingContext.HASH_SHA256)
	while f.get_position() < size and not _stop:
		c.update(f.get_buffer(mini(4 << 20, size - f.get_position())))
		_share = 0.3 * f.get_position() / size
	f.close()
	if _stop: return
	if c.finish().hex_encode() != _sum:
		_why = "update.broken"
		return
	var z := ZIPReader.new()
	if z.open(zip) != OK:
		_why = "update.broken"
		return
	var names: Array[String] = []
	for n in z.get_files(): if not n.ends_with("/"): names.append(n)
	var top := names[0].get_slice("/", 0) + "/" if not names.is_empty() else ""        # everything lies in one folder
	if not names.all(func(n: String) -> bool: return n.begins_with(top)): top = ""
	var made: Array[String] = []
	for n in names:
		var to := n.trim_prefix(top)
		if not _fine(to) or names.size() > 400:
			_why = "update.broken"
			break
		made.append(to)
	if _why == "" and not NEEDED.all(func(n: String) -> bool: return n in made): _why = "update.broken"
	if _why == "":
		_note(work, [zip.get_file()] + made.map(func(n: String) -> String: return "new/" + n))
		for i in names.size():
			if _stop: break
			var at := work.path_join("new").path_join(made[i])
			DirAccess.make_dir_recursive_absolute(at.get_base_dir())
			var data := z.read_file(names[i])
			var out := FileAccess.open(at, FileAccess.WRITE)
			if out == null or not out.store_buffer(data) and data.size() > 0:
				_why = "update.disk"
				break
			out.close()
			_share = 0.3 + 0.7 * (i + 1) / names.size()
	z.close()
	files = made


# A path inside the folder and nowhere else
static func _fine(n: String) -> bool:
	return n != "" and not n.begins_with("/") and not "\\" in n and not ":" in n and not ".." in n and n.length() < 180


## Changes the files. Afterwards nothing may be read out of the program's own file any more: it is the new one.
func swap() -> String:
	if state != READY: return "?"
	var here := folder()
	var before := here.path_join(BEFORE)
	_remove(before)
	DirAccess.make_dir_recursive_absolute(before)
	_note(before, files)
	var done := []                                # [from, to]
	for n in files:
		var steps := [[here.path_join(n), before.path_join(n)]] if FileAccess.file_exists(here.path_join(n)) else []
		steps.append([here.path_join(WORK).path_join("new").path_join(n), here.path_join(n)])
		for s: Array in steps:
			if _move(s[0], s[1]):
				done.append(s)
				continue
			done.reverse()
			for back: Array in done: _move(back[1], back[0])
			_remove(before)
			_fail("")
			return n
	_remove(here.path_join(WORK))
	return ""


static func _move(from: String, to: String) -> bool:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	for i in 15:                                  # a virus scanner looks into a new file for a moment
		if not FileAccess.file_exists(to) and DirAccess.rename_absolute(from, to) == OK: return true
		OS.delay_msec(100)
	return false


static func tidy() -> bool:
	var here := folder()
	if here == "": return false
	var was := FileAccess.file_exists(here.path_join(BEFORE).path_join(LIST))
	_remove(here.path_join(BEFORE))
	_remove(here.path_join(WORK))
	return was


## True when the version before is still there: this start is the first one of a new version.
static func is_fresh() -> bool: return folder() != "" and FileAccess.file_exists(folder().path_join(BEFORE).path_join(LIST))


static func _note(at: String, names: Array) -> void:
	var f := FileAccess.open(at.path_join(LIST), FileAccess.WRITE)
	if f: f.store_string("\n".join(names))


## Takes away the files that are on its list, then the folders that are empty. Anything else in it is not ours.
static func _remove(at: String) -> void:
	if not FileAccess.file_exists(at.path_join(LIST)): return
	var dirs := {}
	var left := PackedStringArray()
	for n in FileAccess.get_file_as_string(at.path_join(LIST)).split("\n", false):
		if not _fine(n): continue
		var file := at.path_join(n)
		if FileAccess.file_exists(file) and DirAccess.remove_absolute(file) != OK: left.append(n)      # still in use: the next start does it
		var d := n.get_base_dir()
		while d != "":
			dirs[d] = true
			d = d.get_base_dir()
	if not left.is_empty():
		_note(at, left)
		return
	var order := dirs.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	for d: String in order: DirAccess.remove_absolute(at.path_join(d))
	DirAccess.remove_absolute(at.path_join(LIST))
	DirAccess.remove_absolute(at)
