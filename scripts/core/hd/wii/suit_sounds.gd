extends RefCounted
## The real sounds of the Ice Flower, the Propeller Mushroom and the Super Acorn, out of the player's own Wii U files
## (content/CAFE/sound/cafe_redpro_sound.bfsar). The game keeps them as small pieces of music: notes, and instruments made of
## short recordings. Here they are played into plain sound once and kept in user://. Nothing of it comes with the program.
##
##   var s := SuitSounds.new()
##   s.open(bytes)                  false: not the sound archive of the game
##   s.sound("SE_PLY_MSSB_JUMP")    PackedVector2Array, RATE per second

const RATE := 32000
const LONGEST := 3.0              # seconds
const PLACE := "content/CAFE/sound/cafe_redpro_sound.bfsar"
const NAMES := ["SE_PLY_THROW_ICEBALL", "SE_OBJ_PNGN_ICE_FREEZE", "SE_OBJ_PNGN_ICE_BREAK", "SE_OBJ_PNGN_ICE_THAW", "SE_PLY_CHANGE_BIG", "SE_PLY_CHANGE_PRPL",
	"SE_PLY_CHANGE_MSSB", "SE_PLY_PRPL_JUMP", "SE_VOC_MA_PRPL_JUMP", "SE_VOC_LU_PRPL_JUMP", "SE_PLY_PRPL_FLY", "SE_PLY_PRPL_LETDOWN_SPIN",
	"SE_PLY_PRPL_LETDOWN_FAST", "SE_PLY_PRPL_LETDOWN_FAST_LAND", "SE_PLY_MSSB_JUMP", "SE_PLY_MSSB_FLYING", "SE_PLY_MSSB_FALL", "SE_PLY_MSSB_CATCHWALL",
	"SE_PLY_MSSB_WALLJUMP"]
const VOICES := ["SE_VOC_MA_PRPL_JUMP", "SE_VOC_LU_PRPL_JUMP"]      # a copy without one of the brothers is fine
## What a Toad says, for the Yellow one (KO) and the Blue one (KO2)
const TOADS := ["SE_VOC_KO_", "SE_VOC_KO2_"]
const TOAD_WORDS := ["JUMP_2ND", "JUMP_3RD", "WALL_KICK", "CLEAR_NORMAL", "DAMAGE_ELEC", "DAMAGE_FIRE", "ROPE_RELEASE", "CLIFF_UP", "CLIFF_DOWN", "ROPE_CATCH", "CANNON_SHOT", "PRPL_JUMP"]
const TOAD_MORE := ["CS_COURSE_IN_MULTI", "DAMAGE_EATEN"]      # since 1.0.95: a pack made before that is still good
const TOAD_NEW := ["FLOOR_FALL", "CANNON_SHOT_S", "GET_STAR", "QUAKE"]      # since 1.0.991: nothing of a brother's voice is left
## The Wii U game chooses between several recordings of a word each time. So many of each are made: NAME, NAME~2, NAME~3
const TAKES := 3
const ONE_TAKE := ["CANNON_SHOT", "GET_STAR"]                # of these there is only one
const PACK := "suit_sounds.bin"
const MARK := 0x31535644          # "DVS1"
## Attacks of the fastest settings, 127 down to 109
const ATTACK := [0, 1, 5, 14, 26, 38, 51, 63, 73, 84, 92, 100, 109, 115, 122, 127, 132, 137, 143]
const OPEN_VOICE := 1.0e9

var d := PackedByteArray()
var _tables := {}
var _names := {}                  # name -> number
var _files := {}                  # number -> [place, length]
var _waves := {}
var _chance := RandomNumberGenerator.new()


# ---------------------------------------------------------------- the pack of finished sounds

## Can these be used in place of the DS sounds? found: a dictionary with the names.
static func enough(found: Dictionary) -> bool: return NAMES.all(func(n: String) -> bool: return found.has(n) or n in VOICES)
## Made before the Toads had voices?
static func has_toads(found: Dictionary) -> bool: return TOADS.all(func(t: String) -> bool: return TOAD_WORDS.all(func(w: String) -> bool: return found.has(t + w)))
static func has_more(found: Dictionary) -> bool: return TOADS.all(func(t: String) -> bool: return TOAD_MORE.all(func(w: String) -> bool: return found.has(t + w)))
static func has_takes(found: Dictionary) -> bool: return TOADS.all(func(t: String) -> bool: return TOAD_NEW.all(func(w: String) -> bool: return found.has(t + w)) and found.has(t + "CLEAR_NORMAL~2"))
static func names() -> Array:
	var out := NAMES.duplicate()
	for t: String in TOADS:
		for w: String in TOAD_WORDS + TOAD_MORE + TOAD_NEW: out.append(t + w)
	return out
## All that is made: [name in the archive, take]
static func jobs() -> Array:
	var out := []
	for n: String in names():
		var takes := TAKES if TOADS.any(func(t: String) -> bool: return n.begins_with(t) and n.trim_prefix(t) not in ONE_TAKE) else 1
		for k in takes: out.append([n, k + 1])
	return out


## Reads the archive, makes all sounds, writes them to a file. true = done. Takes some seconds: for a worker thread.
static func make(archive: PackedByteArray, to: String) -> bool:
	var s: RefCounted = new()
	if not s.open(archive): return false
	var f := FileAccess.open(to + ".new", FileAccess.WRITE)
	if f == null: return false
	f.store_32(MARK)
	for job: Array in jobs():
		var n: String = job[0] if job[1] == 1 else "%s~%d" % job
		var v: PackedVector2Array = s.sound(job[0], job[1])
		if v.is_empty(): continue
		var b := PackedByteArray()
		b.resize(v.size() * 4)
		for i in v.size():
			b.encode_s16(i * 4, int(clampf(v[i].x, -1.0, 1.0) * 32767.0))
			b.encode_s16(i * 4 + 2, int(clampf(v[i].y, -1.0, 1.0) * 32767.0))
		f.store_pascal_string(n)
		f.store_32(b.size())
		if not f.store_buffer(b): return false
	f.close()
	return DirAccess.rename_absolute(to + ".new", to) == OK


## name -> AudioStreamWAV. Empty when the file is missing or damaged.
static func read(from: String) -> Dictionary:
	var out := {}
	var f := FileAccess.open(from, FileAccess.READ) if FileAccess.file_exists(from) else null
	if f == null or f.get_32() != MARK: return out
	while f.get_position() + 8 < f.get_length():
		var n := f.get_pascal_string()
		var size := f.get_32()
		if size > f.get_length() - f.get_position(): return {}
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.stereo = true
		w.mix_rate = RATE
		w.data = f.get_buffer(size)
		out[n] = w
	return out


# ---------------------------------------------------------------- the archive

func _h(b: PackedByteArray, o: int) -> int: return b[o] << 8 | b[o + 1]
func _s(b: PackedByteArray, o: int) -> int:
	var v := _h(b, o)
	return v - 65536 if v > 32767 else v
func _u(b: PackedByteArray, o: int) -> int: return b[o] << 24 | b[o + 1] << 16 | b[o + 2] << 8 | b[o + 3]
func _to(b: PackedByteArray, o: int) -> int: return _u(b, o + 4)


# Parts of a file: kind -> place
func _parts(b: PackedByteArray) -> Dictionary:
	var out := {}
	for i in _h(b, 0x10): out[_h(b, 0x14 + i * 12)] = _u(b, 0x18 + i * 12)
	return out


# Numbers of which only those with a set bit are there
func _some(b: PackedByteArray, o: int) -> Dictionary:
	var out := {}
	var bits := _u(b, o)
	o += 4
	for i in 32:
		if bits >> i & 1:
			out[i] = _u(b, o)
			o += 4
	return out


func _float(v: int) -> float:
	var b := PackedByteArray([0, 0, 0, 0])
	b.encode_u32(0, v)
	return b.decode_float(0)


func open(archive: PackedByteArray) -> bool:
	d = archive
	if d.size() < 0x1000 or d.slice(0, 4).get_string_from_ascii() != "FSAR" or _h(d, 4) != 0xfeff: return false
	var p := _parts(d)
	if not p.has_all([0x2000, 0x2001, 0x2002]): return false
	var text: int = p[0x2000] + 8 + _to(d, p[0x2000] + 8)
	var info: int = p[0x2001] + 8
	for i in 8:
		var k := _h(d, info + i * 8)
		if k == 0: continue
		var t := info + _to(d, info + i * 8)
		var list := PackedInt64Array()
		if k in [0x2100, 0x2101, 0x2103, 0x2106]:
			for j in _u(d, t): list.append(t + _to(d, t + 4 + j * 8))
		_tables[k] = list
	if not _tables.has_all([0x2100, 0x2101, 0x2103, 0x2106]): return false
	var wanted := {}
	for n: String in names(): wanted[n] = true
	for i in _tables[0x2100].size():
		var o: int = _tables[0x2100][i] + 0x14
		if not _u(d, o) & 1: continue
		var e := text + 4 + (_u(d, o + 4) & 0xffffff) * 12
		var n := d.slice(text + _u(d, e + 4), text + _u(d, e + 4) + mini(_u(d, e + 8), 64)).get_string_from_ascii()
		if wanted.has(n): _names[n] = i
	var all: PackedInt64Array = _tables[0x2106]
	for i in all.size():
		if _h(d, all[i]) != 0x220c: continue
		var q := all[i] + _to(d, all[i])
		if _u(d, q + 4) != 0xffffffff: _files[i] = [p[0x2002] + 8 + _u(d, q + 4), _u(d, q + 8)]
	for i: int in _files.keys(): _group(_files[i][0])
	return enough(_names)


# Files that are only inside of a group
func _group(at: int) -> void:
	if d.slice(at, at + 4).get_string_from_ascii() != "FGRP": return
	var place := {}
	for i in _h(d, at + 0x10): place[_h(d, at + 0x14 + i * 12)] = at + _u(d, at + 0x18 + i * 12)
	var kinds := place.keys()
	kinds.sort()
	var info: int = place[kinds[0]] + 8
	for j in _u(d, info):
		var r := info + _to(d, info + 4 + j * 8)
		if _u(d, r + 8) != 0xffffffff and not _files.has(_u(d, r)): _files[_u(d, r)] = [place[kinds[1]] + 8 + _u(d, r + 8), _u(d, r + 12)]


func _file(i: int) -> PackedByteArray: return d.slice(_files[i][0], _files[i][0] + _files[i][1])


# ---------------------------------------------------------------- recordings

func _wave(archive: int, n: int) -> Dictionary:
	var key := "%d %d" % [archive & 0xffffff, n]
	if _waves.has(key): return _waves[key]
	var f: Array = _files[_u(d, _tables[0x2103][archive & 0xffffff])]
	var at: int = f[0]
	var place := []
	for i in _h(d, at + 0x10): place.append(at + _u(d, at + 0x18 + i * 12))
	place.sort()
	var e: int = place[0] + 8 + 4 + n * 12
	var from: int = place[-1] + 8 + _u(d, e + 4)
	_waves[key] = _recording(d.slice(from, from + _u(d, e + 8)))
	return _waves[key]


func _recording(b: PackedByteArray) -> Dictionary:
	var p := _parts(b)
	var info: int = p[0x7000] + 8
	var data: int = p[0x7001] + 8
	var count := _u(b, info + 12)
	var out := {"rate": _u(b, info + 4), "loop": b[info + 1] != 0, "from": _u(b, info + 8), "count": count, "sides": []}
	for c in _u(b, info + 20):
		var ci := info + 20 + _to(b, info + 24 + c * 8)
		var at := data + _to(b, ci)
		var v := PackedFloat32Array()
		v.resize(count)
		match b[info]:
			2:
				var k := ci + _to(b, ci + 8)
				var y1 := _s(b, k + 34); var y2 := _s(b, k + 36)
				var n := 0
				while n < count:
					var scale := 1 << (b[at] & 15)
					var c1 := _s(b, k + (b[at] >> 4) * 4); var c2 := _s(b, k + (b[at] >> 4) * 4 + 2)
					for j in mini(14, count - n):
						var x := b[at + 1 + (j >> 1)]
						x = x & 15 if j & 1 else x >> 4
						if x > 7: x -= 16
						var y := clampi((x * scale * 2048 + 1024 + c1 * y1 + c2 * y2) >> 11, -32768, 32767)
						y2 = y1; y1 = y
						v[n] = y / 32768.0
						n += 1
					at += 8
			1:
				for j in count: v[j] = _s(b, at + j * 2) / 32768.0
			_:
				for j in count: v[j] = (b[at + j] - 256 if b[at + j] > 127 else b[at + j]) / 128.0
		out.sides.append(v)
	return out


# ---------------------------------------------------------------- instruments

# Which part of an instrument is for this key or strength. [place, kind], kind 0 = none
func _pick(b: PackedByteArray, o: int, kind: int, v: int) -> Array:
	match kind:
		0x6000: return [o + _to(b, o), _h(b, o)]
		0x6001:
			var n := _u(b, o)
			for i in n:
				var r := o + 4 + (n + 3 & ~3) + i * 8
				if v <= b[o + 4 + i]: return [o + _to(b, r), _h(b, r)]
		0x6002:
			if v >= b[o] and v <= b[o + 1]:
				var r := o + 4 + (v - b[o]) * 8
				return [o + _to(b, r), _h(b, r)]
	return [0, 0]


func _instrument(b: PackedByteArray, number: int, key: int, strength: int) -> Dictionary:
	var info: int = _parts(b)[0x5800] + 8
	var waves := info + _to(b, info)
	var list := info + _to(b, info + 8)
	if number >= _u(b, list) or _h(b, list + 4 + number * 8) == 0: return {}
	var i := list + _to(b, list + 4 + number * 8)
	var by_key := _pick(b, i + _to(b, i), _h(b, i), key)
	if by_key[1] == 0: return {}
	var by_strength := _pick(b, by_key[0] + _to(b, by_key[0]), _h(b, by_key[0]), strength)
	if by_strength[1] == 0: return {}
	var o: int = by_strength[0]
	var out := _voice_of(b, waves, _u(b, o), _some(b, o + 4))
	var more := _some(b, o + 4)
	if more.has(9):
		var e: int = o + more[9]
		e += _to(b, e)
		out.env = [b[e], b[e + 1], b[e + 2], b[e + 3], b[e + 4]]
	return out


func _voice_of(b: PackedByteArray, waves: int, n: int, more: Dictionary) -> Dictionary:
	return {"wave": _wave(_u(b, waves + 4 + n * 8), _u(b, waves + 8 + n * 8)), "key": more.get(0, 60) & 127, "volume": more.get(1, 127) & 255,
		"pan": more.get(2, 64) & 127, "pitch": _float(more.get(3, 0x3f800000)), "env": [127, 127, 127, 127, 127]}


# ---------------------------------------------------------------- one sound

## take: which of its recordings, where it has several
func sound(name: String, take := 1) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not _names.has(name): return out
	_chance.seed = take
	var row: int = _tables[0x2100][_names[name]]
	var b := _file(_u(d, row))
	var o := row + _to(d, row + 0xc)
	out.resize(int((LONGEST + 1.0) * RATE))
	if _h(d, row + 0xc) == 0x2203:
		var bank := _file(_u(d, _tables[0x2101][_u(d, o + _to(d, o) + 4) & 0xffffff]))
		var place := _parts(b).values()
		place.sort()
		var played := _play(b, place[0] + 8, _some(d, o + 0xc).get(0, 0))
		var last := {}
		var voices := []
		for n: Dictionary in played.notes:         # a tied note goes on with the voice of the one before
			var had = last.get(n.track)
			if had != null and n.tie and had[0].tie and absf(had[-1].at + had[-1].time - n.at) < 1e-6: had.append(n)
			else:
				last[n.track] = [n]
				voices.append(last[n.track])
		for v: Array in voices:
			var i := _instrument(bank, v[0].program, v[0].key, v[0].strength)
			if not i.is_empty(): _voice(out, i, v, played.curves)
	else:
		var info: int = _parts(b)[0x6800] + 8
		var waves := info + _to(b, info)
		var list := info + _to(b, info + 8)
		var w := list + _to(b, list + 4 + _u(d, o) * 8)
		var own := _some(b, w + _to(b, w))
		var notes := w + _to(b, w + 16)
		for j in _u(b, notes):
			var n := notes + _to(b, notes + 4 + j * 8)
			var i := _voice_of(b, waves, _u(b, n), _some(b, n + 4))
			i.pitch *= _float(own.get(1, 0x3f800000))
			_voice(out, i, [{"at": 0.0, "time": OPEN_VOICE, "key": i.key, "strength": 127}], {})
	var gain := pow(d[row + 8] / 127.0, 2)
	var end := 0
	for i in out.size():
		out[i] *= gain
		if absf(out[i].x) + absf(out[i].y) > 1e-4: end = i
	out.resize(mini(out.size(), end + 200))
	return out


# How loud a voice is, once per ms. let_go: ms, when the note ends
func _loudness(count: int, let_go: float, e: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var k: int = 127 - e[0]
	var attack := pow((ATTACK[k] if k < ATTACK.size() else 255 - e[0]) / 256.0, 0.2) if k != 0 else 0.0
	var decay := _fall(e[1]); var release := _fall(e[4])
	var hold: float = 40.0 * log(e[2] / 127.0) / log(10.0) if e[2] > 0 else -90.4
	var wait: float = pow(e[3] + 1.0, 2) / 4.0 if e[3] > 0 else 0.0
	var db := -90.4
	var top := -1
	for i in count:
		if i >= let_go: db -= release
		elif top < 0:
			db *= attack
			if db > -0.03: db = 0.0; top = i
		elif i - top >= wait and db > hold: db = maxf(hold, db - decay)
		if db <= -90.0 and i > 3 and (top >= 0 or i >= let_go): break
		out.append(pow(10.0, db / 20.0))
	return out


func _fall(v: int) -> float:             # dB per ms
	if v >= 127: return 65535.0
	if v == 126: return 24.0
	return (v * 2 + 1) / 640.0 if v < 50 else 12.0 / (126 - v)


func _curve(curves: Dictionary, track: int, what: String, at: float, otherwise: float) -> float:
	var v := otherwise
	for c: Array in curves.get("%d %s" % [track, what], []):          # [from when, to, time it takes]
		if at < c[0]: break
		v = c[1] if c[2] <= 0.0 else lerpf(v, c[1], clampf((at - c[0]) / c[2], 0.0, 1.0))
	return v


func _voice(out: PackedVector2Array, i: Dictionary, notes: Array, curves: Dictionary) -> void:
	var first: Dictionary = notes[0]
	var w: Dictionary = i.wave
	var env: Array = i.env.duplicate()
	var sequence := first.has("track")
	if sequence:
		for k in 4:
			if first.shape[k] >= 0: env[[0, 1, 2, 4][k]] = first.shape[k]
	var from := int(first.at * RATE)
	var ms := int((out.size() - from) * 1000.0 / RATE)
	var last: Dictionary = notes[-1]
	var loud := _loudness(ms, (last.at + last.time - first.at) * 1000.0, env)
	var pan := clampf(((first.pan if sequence else 64) + i.pan - 64) / 127.0, 0.0, 1.0)
	var left: PackedFloat32Array = w.sides[0]; var right: PackedFloat32Array = w.sides[-1]
	var place := 0.0
	var n := 0
	var gain := 0.0; var step := 0.0
	var count: int = w.count
	for k in mini(out.size() - from, (loud.size() - 1) * RATE / 1000):
		if k & 31 == 0:                       # pitch and volume once per ms
			var t: float = first.at + float(k) / RATE
			while n + 1 < notes.size() and t >= notes[n + 1].at: n += 1
			var e: Dictionary = notes[n]
			var key := float(e.key)
			gain = pow(e.strength / 127.0, 2) * pow(i.volume / 127.0, 2)
			if sequence:
				var slide: float = (e.slide_from - e.key if e.slides else 0.0) + e.sweep / 64.0
				if slide != 0.0:
					var time: float = minf(e.time, LONGEST) if e.slide_time == 0 else e.slide_time * e.slide_time * absf(slide) * 0.00015625
					key += slide * clampf(1.0 - (t - e.at) / maxf(time, 0.001), 0.0, 1.0)
				key += _curve(curves, e.track, "bend", t, 0.0)
				if e.wobble > 0 and e.wobbles == 0: key += e.wobble / 128.0 * e.wobble_range * sin(TAU * e.wobble_speed * 0.390625 * (t - first.at))
				gain *= pow(_curve(curves, e.track, "volume", t, 127.0) / 127.0, 2) * pow(_curve(curves, e.track, "volume2", t, 127.0) / 127.0, 2)
			step = pow(2.0, (key - i.key) / 12.0) * i.pitch * w.rate / RATE
		if place >= count:
			if not w.loop: return
			place = w.from + fmod(place - w.from, count - w.from)
		var a := int(place)
		var b: int = a + 1 if a + 1 < count else (w.from if w.loop else a)
		var g := gain * lerpf(loud[k * 1000 / RATE], loud[mini(k * 1000 / RATE + 1, loud.size() - 1)], fmod(k * 1000.0 / RATE, 1.0))
		out[from + k] += Vector2(lerpf(left[a], left[b], place - a) * cos(pan * PI / 2.0), lerpf(right[a], right[b], place - a) * sin(pan * PI / 2.0)) * g
		place += step


# ---------------------------------------------------------------- the notes

class Track:
	var number := 0
	var at := 0
	var wait := 0
	var on := true
	var program := 0
	var transpose := 0
	var bend_range := 2
	var volume := 127.0
	var pan := 64
	var shape := [-1, -1, -1, -1]            # attack, decay, sustain, release, -1 = as the instrument has it
	var waits := true
	var back := []
	var loops := []
	var answer := true
	var sweep := 0
	var slide_from := 60
	var slides := false
	var slide_time := 0
	var tie := false
	var wobble := 0
	var wobble_speed := 16
	var wobbles := 0
	var wobble_range := 1
	var own := {}


var _b: PackedByteArray
var _base := 0

func _byte(k: Track) -> int:
	k.at += 1
	return _b[_base + k.at - 1]

func _short(k: Track) -> int:
	k.at += 2
	return _s(_b, _base + k.at - 2)

func _length(k: Track) -> int:
	var v := 0
	while true:
		var c := _byte(k)
		v = v << 7 | c & 127
		if not c & 128: break
	return v


# {notes, curves} of a piece. Its commands are those of the DS, with a few more.
func _play(b: PackedByteArray, base: int, start: int) -> Dictionary:
	_b = b; _base = base
	var notes := []
	var curves := {}
	var numbers := {0: 127}                   # the game says here how fast the player glides
	var tempo := 120; var beat := 48
	var first := Track.new()
	first.at = start
	var tracks: Array[Track] = [first]
	var now := 0.0
	while now < LONGEST and tracks.any(func(t: Track) -> bool: return t.on):
		var tick := 60.0 / (tempo * beat)
		var i := 0
		while i < tracks.size():
			var k := tracks[i]
			i += 1
			if not k.on: continue
			if k.wait > 0: k.wait -= 1
			for guard in 500:
				if not k.on or k.wait > 0: break
				var c := _byte(k)
				var go := true
				if c == 0xa2: go = k.answer; c = _byte(k)
				var from := 0
				if c == 0xa0 or c == 0xa1: from = c; c = _byte(k)
				if c >= 0xa3 and c <= 0xa5:            # a value that is reached after some time
					var how := c
					c = _byte(k)
					var to := 0
					if how == 0xa3: to = _byte(k)
					elif how == 0xa4:
						var x := _short(k); var y := _short(k)
						to = _chance.randi_range(mini(x, y), maxi(x, y))
					else: to = _number(k, numbers, _byte(k))
					var time := _short(k) * tick
					if not go: continue
					if c == 0xc1: _add(curves, k, "volume", now, to, time)
					elif c == 0xd5: _add(curves, k, "volume2", now, to, time)
					elif c == 0xc4: _add(curves, k, "bend", now, (to - 256 if to > 127 else to) * k.bend_range / 127.0, time)
					continue
				if c < 0x80:
					var strength := _byte(k)
					var long := _value(k, from, 2, numbers)
					if not go: continue
					notes.append({"at": now, "time": long * tick if long > 0 else OPEN_VOICE, "track": k.number, "key": c + k.transpose, "strength": strength,
						"program": k.program, "tie": k.tie, "pan": k.pan, "shape": k.shape.duplicate(), "sweep": k.sweep, "slides": k.slides, "slide_from": k.slide_from,
						"slide_time": k.slide_time, "wobble": k.wobble, "wobble_speed": k.wobble_speed, "wobbles": k.wobbles, "wobble_range": k.wobble_range})
					k.slide_from = c + k.transpose
					if k.waits: k.wait = long
				elif c == 0x80 or c == 0x81:
					var v := _value(k, from, 2, numbers)
					if not go: continue
					if c == 0x80: k.wait = v
					else: k.program = v
				elif c <= 0x8a:
					var number := _byte(k) if c == 0x88 else 0
					var to := _byte(k) << 16 | _byte(k) << 8 | _byte(k)
					if not go: continue
					if c == 0x88:
						tracks = tracks.filter(func(t: Track) -> bool: return t.number != number)
						var t := Track.new()
						t.number = number; t.at = to
						tracks.append(t)
						i = tracks.find(k) + 1
					elif c == 0x89: k.at = to
					else: k.back.append(k.at); k.at = to
				elif c == 0xf0:
					var what := _byte(k)
					if what > 0x95: _short(k); continue
					var n := _byte(k)
					var v := _value(k, from, 1, numbers)
					if go: _sum(k, numbers, what, n, v)
				elif c >= 0xe0 and c <= 0xef:
					var v := _value(k, from, 1, numbers)
					if not go: continue
					if c == 0xe1: tempo = maxi(1, v)
					elif c == 0xe3: k.sweep = v
				elif c == 0xfe: _short(k)
				elif c == 0xfd:
					if go and k.back.size(): k.at = k.back.pop_back()
				elif c == 0xff:
					if go: k.on = false
				elif c == 0xfc:
					if k.loops.size():
						var l: Array = k.loops[-1]
						if l[1] == 1: k.loops.pop_back()
						else:
							if l[1] > 0: l[1] -= 1
							k.at = l[0]
				elif c == 0xfb: k.shape = [-1, -1, -1, -1]
				else:
					var v := _value(k, from, 0, numbers)
					var s := v - 256 if v > 127 and from == 0 else v
					if not go: continue
					match c:
						0xb0: beat = maxi(1, v)
						0xc0: k.pan = v
						0xc1: _add(curves, k, "volume", now, v, 0.0)
						0xc3: k.transpose = s
						0xc4: _add(curves, k, "bend", now, s * k.bend_range / 127.0, 0.0)
						0xc5: k.bend_range = v
						0xc7: k.waits = v != 0
						0xc8: k.tie = v != 0
						0xc9: k.slide_from = s + k.transpose; k.slides = true
						0xca: k.wobble = v
						0xcb: k.wobble_speed = v
						0xcc: k.wobbles = v
						0xcd: k.wobble_range = v
						0xce: k.slides = v != 0
						0xcf: k.slide_time = v
						0xd0, 0xd1, 0xd2, 0xd3: k.shape[c - 0xd0] = v
						0xd4: k.loops.append([k.at, v])
						0xd5: _add(curves, k, "volume2", now, v, 0.0)
		now += tick
	return {"notes": notes, "curves": curves}


func _add(curves: Dictionary, k: Track, what: String, now: float, to: float, time: float) -> void:
	var key := "%d %s" % [k.number, what]
	if not curves.has(key): curves[key] = []
	curves[key].append([now, to, time])


func _number(k: Track, all: Dictionary, n: int) -> int: return k.own.get(n, -1) if n >= 32 and n < 48 else all.get(n, 0)


# The last number of a command. kind 0 byte, 1 short, 2 as long as needed. from: 0xa0 by chance, 0xa1 a stored number
func _value(k: Track, from: int, kind: int, all: Dictionary) -> int:
	if from == 0xa0:
		var x := _short(k); var y := _short(k)
		return _chance.randi_range(mini(x, y), maxi(x, y))
	if from == 0xa1: return _number(k, all, _byte(k))
	return _byte(k) if kind == 0 else _short(k) if kind == 1 else _length(k)


func _sum(k: Track, all: Dictionary, what: int, n: int, v: int) -> void:
	var o := _number(k, all, n)
	match what:
		0x80: o = v
		0x81: o += v
		0x82: o -= v
		0x83: o *= v
		0x84: o = o / v if v else o
		0x85: o = o << v if v >= 0 else o >> -v
		0x86: o = _chance.randi_range(mini(0, v), maxi(0, v))
		0x90: k.answer = o == v; return
		0x91: k.answer = o >= v; return
		0x92: k.answer = o > v; return
		0x93: k.answer = o <= v; return
		0x94: k.answer = o < v; return
		0x95: k.answer = o != v; return
		_: return
	if n >= 32 and n < 48: k.own[n] = o
	else: all[n] = o
