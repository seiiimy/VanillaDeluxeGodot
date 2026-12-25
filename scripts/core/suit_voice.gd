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
var _moves := {}                  # slot -> [move, step it began, player of the sound that goes on, next step for it]
var _pool: Array[AudioStreamPlayer] = []
var _last := 0


## A game begins. The sounds are read, or made once from the files, on another thread.
func begin(core: RefCounted, muted: bool) -> void:
	end()
	ready_now = false
	if core.has_method("set_suit_sounds"): core.set_suit_sounds(false)
	if muted or not core.has_method("set_suit_sounds") or _task != -1: return
	_task = WorkerThreadPool.add_task(func() -> void:
		var found := _find()
		_arrived.call_deferred(found))


func _arrived(found: Dictionary) -> void:
	if _task != -1: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_streams = found


func _exit_tree() -> void:
	if _task != -1: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


static func _find() -> Dictionary:
	var out: Dictionary = Sounds.read(Files.COPY.path_join(Sounds.PACK))
	if out.is_empty(): out = Sounds.read(OWN)
	if out.size() == Sounds.NAMES.size(): return out
	for root: String in [OS.get_environment("WIIU_DIR"), Files.root()]:      # a folder that is used where it is
		if root == "" or not FileAccess.file_exists(root.path_join(Sounds.PLACE)): continue
		if Sounds.make(FileAccess.get_file_as_bytes(root.path_join(Sounds.PLACE)), OWN): return Sounds.read(OWN)
	return {}


func end() -> void:
	for p in _pool: p.stop()
	_moves.clear()
	_heard.clear()


## Once per game step.
func step(core: RefCounted, volume: float) -> void:
	_step += 1
	if _streams.is_empty(): return
	if not ready_now:
		ready_now = true
		core.set_suit_sounds(true)
		return
	_last = Time.get_ticks_msec()
	var l: PackedInt32Array = core.get_lists().get("deluxe", PackedInt32Array())
	var now := {}
	for i in range(0, l.size() - 2, 3):
		if l[i] == 3: now[l[i + 2] >> 4 & 15] = [l[i + 2] & 15, l[i + 2] >> 8]
		elif l[i] == 4: _single(l[i + 1], l[i + 2], volume)
	for slot in 2:
		var is_now: Array = now.get(slot, [Move.NONE, 0])
		var had: Array = _moves.get(slot, [Move.NONE, 0, null, 0])
		var began: int = _step - int(is_now[1])
		if is_now[0] != had[0] or absi(began - int(had[1])) > NEAR:
			_stop(had[2])
			if had[0] == Move.DRILL and is_now[0] == Move.NONE: play("SE_PLY_PRPL_LETDOWN_FAST_LAND", volume)
			if is_now[0] == Move.FLY:
				play("SE_PLY_PRPL_JUMP", volume)
				play("SE_VOC_LU_PRPL_JUMP" if slot == 1 else "SE_VOC_MA_PRPL_JUMP", volume)
			elif not GOES_ON.has(is_now[0]):
				for n: String in STARTS.get(is_now[0], []): play(n, volume)
			had = [is_now[0], began, null, _step]
		if GOES_ON.has(is_now[0]) and _step >= had[3]:
			_stop(had[2])
			had[2] = play(GOES_ON[is_now[0]][0], volume)
			had[3] = _step + int(GOES_ON[is_now[0]][1])
		_moves[slot] = had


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
