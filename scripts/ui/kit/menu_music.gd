class_name MenuMusic
extends Node
## The music of the DS menu in our menus (wish of 1 Jan 2027: they were silent). It is played out of the player's own game file by PortSound, like
## the sound test. Only while no game is open; as loud as the sounds of the menus, or off.

const SONG := "BGM_SELECT"          # what the DS plays in its own main menu
const QUIETER := 0.5            # beside the clicks of the menus, which stay in front

static var hush := false        # the sound test plays something

var app: Node                   # UiApp
var on := false
var _sound: PortSound


func wanted() -> bool:
	return UiSettings.num("menusong") == 1 and UiSettings.num("menuvol") > 0 and not hush and app.view.game == null and RomStore.is_ready()


func _process(_delta: float) -> void:
	var now := wanted()
	if now: PortSound.music_db = linear_to_db(UiSettings.num("menuvol") / 10.0 * QUIETER)
	if now == on: return
	on = now
	if DisplayServer.get_name() == "headless" or OS.get_environment("VD_MUTE") != "": return
	if not now:
		if _sound: _sound.stop_bgm(false)
		return
	if _sound == null:
		UiSound.wait()          # both work with the same tables
		_sound = PortSound.new()
		_sound.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_sound)
	_sound.play_bgm(SONG)
