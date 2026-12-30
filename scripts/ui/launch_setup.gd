class_name LaunchSetup
extends Node
## Set-up without a window, for launchers. It takes the same files as the first start and with the same checks:
##
##   "Vanilla Deluxe.exe" --headless --prepare "--game=PATH.nds" ["--wiiu=FOLDER OR ZIP"]
##
## It prints "progress 0.4 text" as it goes and "wrong-input game text" or "wrong-input wiiu text" about a file that cannot be
## used. Exit code 0: the game can start. What is there already is not done again, so after an update it ends at once, also
## without --game. It may be ended at any time: every part is written under another name first and goes on the next time.
## Without --prepare, --game=PATH is the DS game for the first start.

const DONE := "user://prepared.json"     # what was taken: {"game": stamp, "wiiu": stamp}

var _wiiu := ""
var _taken := {}


static func asked() -> bool:
	return "--prepare" in OS.get_cmdline_args()


## The value of --name=value, "" without it. Only this form: the engine takes a lone path for a scene of its own.
static func value(option: String) -> String:
	for a in OS.get_cmdline_args():
		if a.begins_with(option + "="):
			return a.substr(option.length() + 1).replace("\\", "/")
	return ""


func _ready() -> void:
	set_process(false)
	_begin.call_deferred()


func _begin() -> void:
	if FileAccess.file_exists(DONE):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DONE))
		if v is Dictionary:
			_taken = v
	_say(0.0, "Looking for the files")
	var problem := _take_game(value("--game"))
	if problem != "":
		_wrong("game", problem)
		return
	var requested := value("--campaign")
	var explicit := requested != ""
	if not explicit and OS.has_feature("template"):
		requested = CampaignPack.discover(OS.get_executable_path().get_base_dir())
	if requested != "":
		_say(0.28, "Checking the separate campaign")
		var campaign := CampaignPack.stage(requested)
		if not campaign.ok and explicit:
			_wrong("campaign", campaign.message)
			return
		_say(0.29, campaign.message if campaign.ok else "Skipped optional expansion. " + str(campaign.message))
	_wiiu = value("--wiiu")
	# A newer version may use more of these files, so it reads them once more
	if _wiiu == "" or _taken.get("wiiu", "") == _stamp(_wiiu, true) and WiiUFiles.root() != "":
		_finish()
		return
	WiiUFiles.start(_wiiu)
	set_process(true)


var _shown := -1

func _process(_delta: float) -> void:
	if WiiUFiles.busy():
		var percent := roundi(WiiUFiles.progress() * 100.0)
		if percent != _shown:
			_shown = percent
			_say(0.3 + 0.69 * WiiUFiles.progress(), "Reading the Wii U files")
		return
	set_process(false)
	var r := WiiUFiles.result()
	if r.get("key", "none") in ["", "some"]:
		_taken.wiiu = _stamp(_wiiu, true)
		_finish()
	elif r.get("key") == "space":           # nothing is wrong with the files
		_stop(r.text)
	else:
		_wrong("wiiu", r.get("text", ""))


## "" or what is wrong.
func _take_game(path: String) -> String:
	if RomCheck.remembered() and (path == "" or _taken.get("game", "") == _stamp(path)):
		return ""
	var again := path == ""                  # a new version reads the kept copy once more
	if again:
		path = RomCheck.keep_path
		if not FileAccess.file_exists(path):
			return "Choose your own New Super Mario Bros. for Nintendo DS (USA, Japan or iQue)."
	_say(0.05, "Checking your DS game")
	var r := RomCheck.check(path)
	if r.key != "" and not (again and r.key == "rom.changed"):       # the player has said yes to the kept one
		return RomCheck.message(r)
	_say(0.15, "Getting the game ready")
	var key := RomCheck.take(r.bytes)
	if key != "":
		return UiText.t(key) % r.args if "%s" in UiText.t(key) else UiText.t(key)
	if not again:
		_taken.game = _stamp(path)
	return ""


## Tells one file from another without reading it.
static func _stamp(path: String, with_version := false) -> String:
	var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	return "%s|%d|%d%s" % [path, f.get_length() if f else 0, FileAccess.get_modified_time(path) if f else 0,
		"|" + str(ProjectSettings.get_setting("application/config/version", "")) if with_version else ""]


func _finish() -> void:
	var f := FileAccess.open(DONE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_taken))
		f.close()
	_say(1.0, "Ready to play" + (" · Newer DS installed" if CampaignPack.staged() else ""))
	get_tree().quit()


func _say(share: float, text: String) -> void:
	print("progress %.2f %s" % [share, text])


func _wrong(input: String, why: String) -> void:
	print("wrong-input %s %s" % [input, why.replace("\n", " ")])
	get_tree().quit(1)


func _stop(why: String) -> void:
	print(why.replace("\n", " "))
	get_tree().quit(1)
