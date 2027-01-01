extends Node
## Plays the original sounds of the Ice Flower, the Propeller Mushroom and the Super Acorn when the player has Wii U files
## (hd/wii/suit_sounds.gd makes them). What happens comes from the core, list "deluxe": moves and single sounds, each with the
## number of steps since it began. A step that is run again online tells the same sound again, so each is known by its step.
## Without the files nothing is played here, and the core plays the nearest sounds the DS has.

const Sounds := preload("res://scripts/core/hd/wii/suit_sounds.gd")
const Files := preload("res://scripts/ui/data/wiiu_files.gd")
enum Move { NONE, FLY, FLOAT, DRILL, GLIDE, PUSH, ROLL, SAIL, CLING }
const OWN := "user://" + Sounds.PACK
const NEAR := 8                   # steps: the same sound told again after a correction
const LATE := 12                  # an older one is not played any more
const FADE := 0.05                # seconds
const GAIN := 1.2                 # about as loud as the DS sounds they stand beside
## Sounds of a move: at its start, and again and again while it goes on [name, steps between]
const STARTS := {Move.PUSH: ["SE_PLY_MSSB_JUMP"], Move.SAIL: ["SE_PLY_MSSB_FALL"], Move.CLING: ["SE_PLY_MSSB_CATCHWALL"]}
const GOES_ON := {Move.FLY: ["SE_PLY_PRPL_FLY", 7], Move.FLOAT: ["SE_PLY_PRPL_LETDOWN_SPIN", 32], Move.DRILL: ["SE_PLY_PRPL_LETDOWN_FAST", 240], Move.GLIDE: ["SE_PLY_MSSB_FLYING", 170], Move.SAIL: ["SE_PLY_MSSB_FALL", 16]}
const SINGLE := {1: "SE_PLY_THROW_ICEBALL", 2: "SE_OBJ_PNGN_ICE_FREEZE", 3: "SE_OBJ_PNGN_ICE_BREAK", 4: "SE_OBJ_PNGN_ICE_THAW", 6: "SE_PLY_MSSB_WALLJUMP"}
const WEAR := {1: "SE_PLY_CHANGE_BIG", 2: "SE_PLY_CHANGE_PRPL", 3: "SE_PLY_CHANGE_MSSB"}

static var told := Callable()     # tests and the recorder: told.call(name, started)

var ready_now := false
var _streams := {}
var _task := -1
var _step := 0
var _heard := {}                  # what -> step it belongs to
var _moves := {}                  # slot -> [move, its age in steps, player of the sound that goes on, age at which it comes again]
var _pool: Array[AudioStreamPlayer] = []
var _last := 0


## A game begins. The sounds are read, or made once from the files, on another thread.
func begin(core: RefCounted, muted: bool) -> void:
	end()
	ready_now = false
	if core.has_method("set_suit_sounds"): core.set_suit_sounds(false)
	if core.has_method("set_toad_voices"): core.set_toad_voices(false)
	if muted or not core.has_method("set_suit_sounds") or _task != -1: return
	_task = WorkerThreadPool.add_task(func() -> void:
		_found.call_deferred(_have())          # what is there already is heard at once, better ones come when they are made
		_arrived.call_deferred(_find()))


func _found(found: Dictionary) -> void:
	if _streams.is_empty() and _worth(found) > 0: _streams = found


func _arrived(found: Dictionary) -> void:
	if _task != -1: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_streams = found
	if ready_now: ready_now = false        # the core is told again what there is


func _exit_tree() -> void:
	if _task != -1: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


static var _tried := false
static func _worth(found: Dictionary) -> int: return 0 if not Sounds.enough(found) else 1 if not Sounds.has_toads(found) else 2 if not Sounds.has_more(found) else 3 if not Sounds.has_takes(found) else 4


static func _have() -> Dictionary:
	var out: Dictionary = Sounds.read(Files.COPY.path_join(Sounds.PACK))
	if _worth(out) < 4:
		var own := Sounds.read(OWN)
		if _worth(own) > _worth(out): out = own
	return out


static func _find() -> Dictionary:
	var out := _have()
	if _worth(out) == 4 or _worth(out) >= 2 and _tried: return out
	_tried = true                 # once: a copy of the game may lack the newest words for ever
	for root: String in [OS.get_environment("WIIU_DIR"), Files.root()]:      # a folder that is used where it is
		if root == "" or not FileAccess.file_exists(root.path_join(Sounds.PLACE)): continue
		if Sounds.make(FileAccess.get_file_as_bytes(root.path_join(Sounds.PLACE)), OWN): return Sounds.read(OWN)
	var d: PackedByteArray = Files.sound_archive()          # files that were read before the game used their sounds
	return Sounds.read(OWN) if d.size() and Sounds.make(d, OWN) else out if Sounds.enough(out) else {}      # a pack without the newest words is better than none


func end() -> void:
	for p in _pool: p.stop()
	_moves.clear()
	_heard.clear()


## Once per drawn picture with new steps. steps: how many the game made since the last time, more than one when drawing is slow.
func step(core: RefCounted, volume: float, steps := 1) -> void:
	_step += steps
	if _streams.is_empty(): return
	if not ready_now:
		ready_now = true
		core.set_suit_sounds(true)
		if core.has_method("set_toad_voices"): core.set_toad_voices(Sounds.has_toads(_streams))
		return
	_last = Time.get_ticks_msec()
	var lists: Dictionary = core.get_lists()
	if Sounds.has_toads(_streams): _toads(lists.get("voices", PackedInt32Array()), volume)
	var l: PackedInt32Array = lists.get("deluxe", PackedInt32Array())
	var now := {}
	for i in range(0, l.size() - 2, 3):
		if l[i] == 3: now[l[i + 2] >> 4 & 15] = [l[i + 2] & 15, l[i + 2] >> 8]
		elif l[i] == 4: _single(l[i + 1], l[i + 2], volume)
	for slot in 4:
		var is_now: Array = now.get(slot, [Move.NONE, 0])
		var had: Array = _moves.get(slot, [Move.NONE, 0, null, 0])
		var age: int = is_now[1]                  # counted by the game, so nothing can drift when pictures are left out
		if is_now[0] != had[0] or age < int(had[1]) - NEAR:
			_stop(had[2])
			if had[0] == Move.DRILL and is_now[0] == Move.NONE: play("SE_PLY_PRPL_LETDOWN_FAST_LAND", volume)
			if is_now[0] == Move.FLY:
				play("SE_PLY_PRPL_JUMP", volume)
				var who := _who(core, slot)
				var toad: String = Sounds.TOADS[who - TOAD] + "PRPL_JUMP" if who >= TOAD else ""
				play(_take(toad) if _streams.has(toad) else "SE_VOC_LU_PRPL_JUMP" if who == 1 else "SE_VOC_MA_PRPL_JUMP", volume)
			elif not GOES_ON.has(is_now[0]):
				for n: String in STARTS.get(is_now[0], []): play(n, volume)
			had = [is_now[0], age, null, age]
		had[1] = age
		if GOES_ON.has(is_now[0]) and age >= had[3]:
			_stop(had[2])
			had[2] = play(GOES_ON[is_now[0]][0], volume)
			had[3] = age + int(GOES_ON[is_now[0]][1])
		_moves[slot] = had


const TOAD := 8                   # as CorePlayer.TOADS: 8 the Yellow Toad, 9 the Blue one

## Alone somebody can play as Luigi or a Toad, too: then he is player 1. 0 Mario, 1 Luigi, from TOAD on a Toad
static func _who(core: RefCounted, slot: int) -> int:
	if slot >= 2: return TOAD + slot - 2
	for p: Dictionary in core.get_state().get("players", []) if core.has_method("get_state") else []:
		if int(p.get("slot", -1)) == slot:
			var look := int(p.get("look", 0))
			return TOAD + look - 1 if look > 0 else int(p.get("character", slot & 1))
	return slot & 1


# What the Toads say: rows of 2, see coop_voice_list in core/coop/coop_voices.cpp. The numbers are those of Voice there
const WORDS := {1: "JUMP_2ND", 2: "JUMP_3RD", 3: "WALL_KICK", 4: "CLEAR_NORMAL", 5: "DAMAGE_ELEC", 6: "DAMAGE_FIRE", 7: "ROPE_RELEASE", 8: "CLIFF_UP", 9: "CLIFF_DOWN", 10: "ROPE_CATCH", 11: "CANNON_SHOT", 12: "CS_COURSE_IN_MULTI", 13: "DAMAGE_EATEN",
	14: "FLOOR_FALL", 15: "CANNON_SHOT_S", 16: "GET_STAR", 17: "QUAKE"}
const OLDER := {"CS_COURSE_IN_MULTI": "ROPE_RELEASE", "DAMAGE_EATEN": "DAMAGE_FIRE", "FLOOR_FALL": "CLIFF_DOWN", "CANNON_SHOT_S": "CANNON_SHOT", "GET_STAR": "JUMP_3RD", "QUAKE": "DAMAGE_ELEC"}      # what comes nearest in an older pack
func _toads(l: PackedInt32Array, volume: float) -> void:
	for i in range(0, l.size() - 1, 2):
		var at := _step - l[i + 1]
		var what := l[i] | 1 << 24                    # not one of the sounds of the suits
		if l[i + 1] > LATE or absi(at - int(_heard.get(what, -1000))) <= NEAR: continue
		_heard[what] = at
		var who: String = Sounds.TOADS[clampi((l[i] >> 8 & 255) - 1, 0, 1)]; var word: String = WORDS.get(l[i] & 255, "")
		play(_take(who + (word if _streams.has(who + word) else OLDER.get(word, word))), volume)


var _took := {}                   # word -> the recording that was heard last
## One of the recordings of a word, never the same twice in a row
func _take(name: String) -> String:
	var all := [name]
	for k in range(2, Sounds.TAKES + 1):
		if _streams.has("%s~%d" % [name, k]): all.append("%s~%d" % [name, k])
	if all.size() > 1: all.erase(_took.get(name, ""))
	_took[name] = all.pick_random()
	return _took[name]


func _single(what: int, ago: int, volume: float) -> void:
	var at := _step - ago
	if ago > LATE or absi(at - int(_heard.get(what, -1000))) <= NEAR: return
	_heard[what] = at
	play(WEAR.get(what >> 8 & 255, "") if what & 255 == 5 else SINGLE.get(what & 255, ""), volume)


func play(name: String, volume: float) -> AudioStreamPlayer:
	if not _streams.has(name) or volume <= 0.0: return null
	var p: AudioStreamPlayer = null
	for q in _pool:
		if not q.playing: p = q; break
	if p == null:
		p = AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	p.stream = _streams[name]
	p.volume_linear = volume * GAIN
	p.stream_paused = false
	p.play()
	if told.is_valid(): told.call(name, true)
	p.set_meta("name", name)
	return p


func _stop(p: AudioStreamPlayer) -> void:
	if p == null or not is_instance_valid(p) or not p.playing: return
	if told.is_valid(): told.call(p.get_meta("name"), false)
	var t := create_tween()
	t.tween_property(p, "volume_linear", 0.0, FADE)
	t.tween_callback(p.stop)


## The game stands still: so do its sounds.
func _process(_d: float) -> void:
	var still := Time.get_ticks_msec() - _last > 150
	for p in _pool:
		if p.playing and p.stream_paused != still: p.stream_paused = still
