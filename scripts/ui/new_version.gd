class_name NewVersion
extends Node
## Asks GitHub once at the start which version is the newest. When it is newer than this one, the main menu asks whether it should be put in
## (Updater), and says so until then. F2 asks again. Nothing is sent but the question, and nothing is loaded before the player says yes.
## Options, Game, New Versions switches it off. Without an answer nothing happens.

const ADDRESS := "https://api.github.com/repos/seiiimy/VanillaDeluxeGodot/releases/latest"
const PAGE := "https://github.com/seiiimy/VanillaDeluxeGodot/releases/latest"

static var found := ""         # the newer version, "" = none
static var release := {}       # what GitHub said about it
static var opened := 0         # for tests

var said := Callable()         # gets the version when there is one
var _address := ADDRESS


static func here() -> String: return str(ProjectSettings.get_setting("application/config/version", ""))


## 1.0.9 < 1.0.91 < 1.0.92 < 1.1: number by number
static func newer(a: String, b: String) -> bool:
	var x := _numbers(a); var y := _numbers(b)
	if x.is_empty() or y.is_empty(): return false
	for i in maxi(x.size(), y.size()):
		var p: int = x[i] if i < x.size() else 0
		var q: int = y[i] if i < y.size() else 0
		if p != q: return p > q
	return false


static func _numbers(v: String) -> Array[int]:
	var out: Array[int] = []
	for p in v.trim_prefix("v").get_slice(" ", 0).split("."):
		if not p.is_valid_int(): return []
		out.append(int(p))
	return out


func _ready() -> void:
	var test := OS.get_environment("VD_UPDATE_TEST")      # a server on this PC and nothing else
	if test.begins_with("http://127.0.0.1:"):
		_address = test + "/latest"
		Updater.home = test + "/"
	elif DisplayServer.get_name() == "headless" or OS.get_environment("VD_LEAD") != "" or UiSettings.num("newver") == 0: return       # tests ask nobody
	ask()


func ask() -> void:
	if Updater.campaign_beta(): return
	var http := HTTPRequest.new()
	http.timeout = 10.0
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200: answer(body.get_string_from_utf8()))
	add_child(http)
	if http.request(_address, ["Accept: application/vnd.github+json", "User-Agent: VanillaDeluxe"]) != OK: http.queue_free()


func answer(text: String) -> void:
	var d: Variant = JSON.parse_string(text)
	if not d is Dictionary or not d.get("tag_name") is String or d.get("draft", false) or d.get("prerelease", false): return
	var v: String = d.tag_name.trim_prefix("v")
	if v.length() > 12 or not newer(v, here()): return
	found = v
	release = d
	if said.is_valid(): said.call(v)


static func open() -> void:
	opened += 1
	if found != "" and DisplayServer.get_name() != "headless": OS.shell_open(PAGE)
