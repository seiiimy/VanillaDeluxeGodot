extends Node3D
## Swaps the DS models of the players (body, head, loose cap) and of single things ("solo": Star Coins) for better ones out of the player's own files. The game says
## which model it draws, where, and which animation file, number and frame it plays; the better model plays the same.
## A player is swapped only if every part, the form and the animation are covered. Otherwise the DS model stays, whole.
##
## Models with the DS skeleton (Wii U) take the bones straight from the running game (live_pose.gd), so every movement is
## covered. Others play clips of the same name.
##
## from_ds: also takes the DS ROM's own models as replacement. HD_SWAP_TEST=1 turns it on, to test without other files.

const Library := preload("library.gd")
const Character := preload("character.gd")
const Feed := preload("res://scripts/core/hd/render/hd_feed.gd")
const Frozen := preload("frozen.gd")
const LivePose := preload("live_pose.gd")
const CarryPose := preload("carry_pose.gd")
const HammerParts := preload("hammer_parts.gd")

const MODEL := 12                 # numbers per row of d3_model, see core/ext/host/host_lists.cpp
const PAINT := 11                 # column of d3_model: player 3 (1, Yellow Toad) or player 4 (2, Blue Toad)
const POWER := 40                 # column of the "state" list
const FIRE := 2
const TOAD_SHELL := 1.2        # a Toad is wider than Mario: the shell of the DS was a small plate on the back (2-6, report of 29 Dec)
## Who has narrower shoulders than Mario gets a narrower shell, in hundredths. His arms stayed inside of it, and only those of Mario came out of the holes (report of 31 Dec)
const SIDES := {"luigi": 78, "toad": 83}
const SHELL_LIES := 3.2        # so much higher when he is in it: it is larger on all sides
const SHELL := 5
## Face pictures of the DS (mario_eye.1 open, 2 half, 3 closed, 4 hurt) -> number of the newer game's picture.
const FACES := {1: 0, 2: 1, 3: 2, 4: 5}
## How the bosses with a skeleton of their own stand while they wait.
const WAITS := {"koopa": "kp_wait", "koopa_jr": "lkp_wait"}

var library: Library
var carry := CarryPose.new()
var face_keys := Callable()       # (file, number) -> [[frame, face number], ...]
var clip_id := Callable()         # (file, number) -> [path, clip name], empty = unknown
var imported_only := false
var from_ds := OS.get_environment("HD_SWAP_TEST") != ""
var flat := true                  # a level: depth is pressed together. The world map is a real place
var map_power := 0                # on the world map the state list says nothing about the power, see step_on_map
var _fire := {}                   # DS picture of a cap -> it is that of a player with a Fire Flower
var swapped := 0                  # models swapped in the last step, for tests
var left := {}                    # why something was not swapped -> how often, for tests
var _palettes := {}               # DS body and palette -> true = fire colours
var _parts := {}                  # "key|n" -> {character, ...}
var _gear_revision := -1
var _hammer := {}                 # local equipment by body, null when incomplete


static func is_player(n: String) -> bool:
	return Library.entry(n).get("class", "") in ["SlotPlayer", "CapModel"] or Library.entry(n).get("solo", 0) == 1 or Library.Table.SAME_BONES.has(n) or Library.Table.BY_CLIPS.has(n)


## The same on a world map. pictures: the DS pictures by key, see HdPieces
func step_on_map(feed: HdFeed, pictures: Dictionary) -> void:
	map_power = FIRE if _has_fire(feed, pictures) else 0
	step(feed)


## The cap of a player with a Fire Flower is white, else it is red or green.
func _has_fire(feed: HdFeed, pictures: Dictionary) -> bool:
	var l := feed.lists
	var b: PackedInt32Array = l.d3_batch
	var names := String(l.get("d3_names", "")).split("\n")
	for i in range(0, b.size(), HdFeed.Batch.SIZE):
		var row := b[i + HdFeed.Batch.MODEL]
		if row < 0 or row >= names.size() or b[i + HdFeed.Batch.TEXTURE] < 0 or l.d3_model[row * 12 + PAINT] != 0: continue      # players 3 and 4 wear what the first one does
		if not names[row].get_slice("\t", 0) in ["mario_head_cap", "luigi_head_cap"]: continue
		var key: int = l.d3_tex[b[i + HdFeed.Batch.TEXTURE] * 3]
		if not _fire.has(key):
			var t: ImageTexture = pictures.get(key)
			if t == null: return false
			var img := t.get_image()
			var white := 0; var strong := 0; var all := 0
			for y in range(0, img.get_height(), 2):
				for x in range(0, img.get_width(), 2):
					var c := img.get_pixel(x, y)
					if c.a < 0.5: continue
					all += 1
					if minf(c.r, minf(c.g, c.b)) > 0.72: white += 1
					elif c.r > 0.55 and c.g < 0.25 or c.g > 0.45 and c.r < 0.3: strong += 1
			_fire[key] = white > strong and white * 8 > all      # not the white of an eye: that is on the same model, and it blinks
		if _fire[key]: return true
	return false


func step(feed) -> void:
	if _gear_revision != HammerParts.Assets.gear_revision:
		_gear_revision = HammerParts.Assets.gear_revision
		_hammer.clear()
	swapped = 0
	for p in _parts.values(): p.character.visible = false; p.on = false
	var l: Dictionary = feed.lists
	var m: PackedInt32Array = l.get("d3_model", PackedInt32Array())
	if m.is_empty(): return
	var only_round := not (from_ds or library.available("wiiu") or library.available("wii"))      # no better files: only DS models that are made rounder
	var own_toads := library.available("toads")      # a file with nothing but the Toads
	var names := String(l.get("d3_names", "")).split("\n")
	if l.has("coop_carry"):
		carry.prepare(library)
		carry.apply(l, names, clip_id)
	if l.has("deluxe") and l.deluxe.size():
		carry.prepare(library)
		carry.suit_moves(l, names, clip_id, Frozen.rows(l, Frozen.PLAYER))
	carry.toad_moves(l, names, clip_id, Frozen.rows(l, Frozen.PLAYER) if l.has("deluxe") else {}, library, PAINT)
	if not from_ds: carry.door_moves(l, names, clip_id)
	var f: PackedFloat32Array = l.d3_model_f
	var bodies := []; var parts := []
	for i in m.size() / MODEL:
		var n := names[i].get_slice("\t", 0) if i < names.size() else ""
		var hybrid_model := imported_only and Library.Table.HYBRID_MODELS.has(n)
		if not (is_player(n) or hybrid_model) or only_round and not Library.entry(n).has("rounded") and not (own_toads and m[i * MODEL + PAINT] > 0): continue
		var r := {"row": i, "name": n, "now": _place(f, i * 24), "last": _place(f, i * 24 + 12), "anims": _anims(l, m, i)}
		if hybrid_model or Library.Table.SAME_BONES.has(n) or Library.Table.BY_CLIPS.has(n) or Library.entry(n).get("player", 0) or Library.entry(n).get("solo", 0): r.group = [r]; bodies.append(r)
		else: parts.append(r)
	for r in parts:                   # heads and caps belong to the nearest body, of several players to one of the same object and colours
		var best = null
		var how := INF
		for b in bodies:
			if Library.entry(b.name).get("player", 0) != 1: continue
			var far: float = b.now.origin.distance_to(r.now.origin)
			if m[b.row * MODEL + 2] != m[r.row * MODEL + 2] or m[b.row * MODEL + PAINT] != m[r.row * MODEL + PAINT]: far += 10000.0
			if far < how:
				how = far
				best = b
		if best:
			best.group.append(r)
			r.small = best.name.begins_with("s")      # there is only one cap: it is as large as the head it came from
	var state: PackedInt32Array = l.get("state", PackedInt32Array())
	var power := map_power if not flat else state[POWER] if state.size() > POWER else 0
	var powers := {}                  # several players: object -> what he wears
	var together: PackedInt32Array = l.get("coop_who", PackedInt32Array()) if flat else PackedInt32Array()
	for i in range(0, together.size() - 3, 4): powers[together[i]] = together[i + 2]
	for b in bodies: b.power = powers.get(m[b.row * MODEL + 2], power)
	var on_map := Frozen.rows(l, Frozen.ON_MAP) if not flat else {}      # Deluxe game mode: the map's own figure is white with every suit
	for b in bodies:
		var paint := m[b.row * MODEL + PAINT]
		b.worn = on_map.get(paint + 1 if paint > 0 else int(b.name.contains("luigi")), -1)
		if b.worn >= 0: b.power = b.worn & 255
	for b in bodies:
		if Library.entry(b.name).get("player", 0) == 1: _call_spare("luigi" if b.name.contains("luigi") else "mario")
	if together.size() > 8 or bodies.any(func(b: Dictionary) -> bool: return m[b.row * MODEL + PAINT] > 0): _call_toads(l.has("deluxe") and l.deluxe.size() > 0)
	var skins := _skins_of(l, bodies) if flat else {}      # on the map the palettes of the forms share one number
	var suits: Dictionary = Frozen.rows(l, Frozen.PLAYER)       # Deluxe game mode: what the fire form really is
	if l.has("deluxe") and l.deluxe.size():      # read the suits before the first one is picked up
		for b in bodies:
			for k in Library.Table.SUITS:
				for n: String in Library.Table.SUITS[k]:
					if n.begins_with(b.name.get_slice("_", 0)) or b.name.begins_with("small") and n.begins_with("mario") or b.name.begins_with("s_luigi") and n.begins_with("luigi"): library.prepare("%s@%d" % [n, k])
	var drawn := {}                   # the game leaves somebody who was hit out of every other picture
	var parts_now: PackedInt32Array = l.d3_batch
	var hit := {}                     # those the game colours in this step
	var star: PackedColorArray = feed.star_colours()
	var shining := {}                 # those with a Super Star
	for i in range(10, parts_now.size(), 20):
		drawn[parts_now[i]] = true
		if parts_now[i + 7] & 32: hit[parts_now[i]] = true
		if star.size() and Feed.is_star(parts_now, i - 10): shining[parts_now[i]] = true
	var flash: Color = HdPieces.fog_of(l) if not hit.is_empty() else Color(0, 0, 0, 0)
	var hide := {}; var used := {}
	var dressed := {}
	var rows := HdRow.of(feed) if flat else {}
	for b in bodies:
		if imported_only and feed.inside.has(m[b.row * MODEL + 2]): continue
		var ok := true
		for r in b.group:
			r.suit = (b.worn >> 8 if b.worn >= 0 else suits.get(m[b.row * MODEL + 2], 0)) if b.power == FIRE else 0
			r.paint = m[b.row * MODEL + PAINT]
			if r.name == "mario_shell": r.sides = SIDES.toad if r.paint > 0 else SIDES.luigi if bodies.any(func(o: Dictionary) -> bool: return m[o.row * MODEL + 2] == m[b.row * MODEL + 2] and "luigi" in o.name) else 100
			var why := _cover(r, b.power)
			if why != "": left[why] = left.get(why, 0) + 1; ok = false; break
		if not ok: continue
		var gone := not drawn.has(b.row)  # not in this picture, or
		# inside the blue shell the DS shows nothing of the player
		gone = gone or b.power == SHELL and _in_shell(b)
		var equipment = null
		if flat and not gone and b.power == SHELL and b.live and not b.toad and b.name in ["mario_model", "luigi_model"] and feed.newer and library.source_of(b.key) == "wiiu" and (imported_only or CoreOptions.deluxe_style().begins_with("N_wiiu")):
			if not _hammer.has(b.key):
				var original = library._ds_model(b.name)
				_hammer[b.key] = HammerParts.load_pair(b.name, library._models.get(b.key), original.data) if original else null
			equipment = _hammer[b.key]
			if equipment: dressed[m[b.row * MODEL + 2]] = true
		var now := _shift(feed, b.now.origin.z, false) if flat else Vector3.ZERO; var last := _shift(feed, b.last.origin.z, true) if flat else Vector3.ZERO
		if feed.inside.has(m[b.row * MODEL + 2]): now += feed.inside[m[b.row * MODEL + 2]]; last += feed.inside[m[b.row * MODEL + 2]]
		if b.name == "mario_shell" and m[b.row * MODEL + PAINT] > 0 and bodies.any(func(o: Dictionary) -> bool: return m[o.row * MODEL + 2] == m[b.row * MODEL + 2] and _in_shell(o)):
			now.y += SHELL_LIES; last.y += SHELL_LIES
		var hangs: bool = b.name.ends_with("_model") and b.anims.any(func(a: Dictionary) -> bool: return a.kind == "J.AC" and _by_hands(clip_id.call(a.file, a.index)))
		for r in b.group:
			r.grip = hangs and r.row == b.row
			r.grip_at = carry.grips.get(m[b.row * MODEL + 2], [])
			if r.name in ["mario_cap", "luigi_cap"] and Library.Table.SUITS.get(r.get("suit", 0), {}).has("mario_head_nocap"):
				hide[r.row] = true            # he wears a helmet, and keeps it on
				continue
			used[r.key] = used.get(r.key, 0) + 1
			var id := "%s|%d%s" % [r.key, used[r.key], "|small" if r.get("small", false) and r.name.ends_with("_cap") else "|bare" if r.toad and WITH_CAP.has(r.name) else "|toad" if r.name == "mario_shell" and r.paint > 0 else ""]      # bare: the DS counts its bones anew
			if equipment:
				id += "|%d|hammer" % _gear_revision
				if r.row == b.row: r.equipment = equipment
				if r.name in ["mario_cap", "luigi_cap"]:
					hide[r.row] = true
					continue
			hide[r.row] = true; r.id = id
			if r.live:
				var part_now := now; var part_last := last
				if r.row != b.row and b.has("id") and _parts.has(b.id) and _parts[b.id].get("live", false):
					var body_pose: LivePose = _parts[b.id].character
					if r.name in ["mario_cap", "luigi_cap"]:
						var bone := m[r.row * MODEL + 6] * 24
						part_last += body_pose.hand_shift(true, Vector3(l.d3_bone_f[bone + 21], l.d3_bone_f[bone + 22], l.d3_bone_f[bone + 23]))
						part_now += body_pose.hand_shift(false, Vector3(l.d3_bone_f[bone + 9], l.d3_bone_f[bone + 10], l.d3_bone_f[bone + 11]))
					else:
						part_last += body_pose.neck_shift[0]
						part_now += body_pose.neck_shift[1]
				_live(id, r, l, m, part_now, part_last, FIRE if skins.get(b.row, b.power == FIRE) else 0)
				_parts[id].character.set_instance_shader_parameter("hd_flash", flash if hit.has(r.row) else Color(0, 0, 0, 0))
				_shine(_parts[id].character, star if shining.has(r.row) else PackedColorArray())
				_note(_parts[id], m[r.row * MODEL + 2], feed)
				_parts[id].character.set_instance_shader_parameter("in_row", rows.get(m[b.row * MODEL + 2], Vector4.ZERO))
				if gone: _parts[id].character.visible = false
				continue
			if not _parts.has(id):
				var c := library.character(r.key)
				add_child(c)
				c.view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_parts[id] = {"character": c}
			var p: Dictionary = _parts[id]
			var alone := _alone(r, l, m, now, last)
			if alone.is_empty():
				p.on = true; p.key = r.key; p.name = r.name; p.clips = r.clips; p.more = Library.Table.BY_CLIPS.get(r.name, 0.0)
				p.now = r.now.translated(now); p.last = r.last.translated(last)
				if r.name == "koopa_jr":
					var down := on_belly(r.clips)
					p.now.origin.y -= down; p.last.origin.y -= down
				if Library.Table.LIES.has(r.name): _lies(p, r, l, m, now, last)
			else:
				p.home = null
				p = alone
			p.character.visible = not gone
			p.character.flash(flash if hit.has(r.row) else Color(0, 0, 0, 0))
			_shine(p.character.view, star if shining.has(r.row) else PackedColorArray())
			var kinds: Dictionary = Library.Table.BY_KIND.get(r.name, {})
			for k in kinds:                   # back to the model's own picture first: figures are used again
				for x in kinds[k]: p.character.picture(x, "_a0", kinds.get(m[r.row * MODEL + 3], {}).get(x, ""))
			_note(p, m[r.row * MODEL + 2], feed)
	for b in bodies:                  # parts the better body already has
		if b.name == "mario_shell" and dressed.has(m[b.row * MODEL + 2]):
			hide[b.row] = true
			if b.has("id"): _parts[b.id].character.visible = false
			continue
		var whole: String = Library.Table.INSIDE.get(b.name, "")
		if whole == "" or not hide.has(b.row): continue
		for o in bodies:
			if o.name == whole and hide.has(o.row) and o.now.origin.distance_to(b.now.origin) < 12.0:
				if b.has("id"): _parts[b.id].character.visible = false
	# Body dictionaries group themselves with their heads. In the Hybrid renderer the groups
	# are frame-local, so break the reference cycle even on a frame with no replacement.
	if imported_only:
		for body: Dictionary in bodies: body.erase("group")
	swapped = hide.size()
	if hide.is_empty(): return
	var q: PackedInt32Array = l.d3_batch
	for i in range(0, q.size(), 20):
		if hide.has(q[i + 10]): q[i + 6] = 4      # a kind that HdPieces leaves out
	l.d3_batch = q


# What a player needs later: his other size, the head without a cap and the cap (at every goal), and how he loses a life. Read one after the
# other while he plays. Read only when the game asks for them, the DS figure stood there for a second (report of 27 Dec).
const SPARE := {
	"mario": ["small_head_nocap", "mario_head_nocap", "mario_cap", "mario_model", "mario_head_cap", "small_model", "small_head_cap", "s_m_dead_head", "m_dead_head", "m_dead_head_n"],
	"luigi": ["s_luigi_head_noc", "luigi_head_nocap", "luigi_cap", "luigi_model", "luigi_head_cap", "s_luigi_model", "s_luigi_head_c", "s_l_dead_head", "l_dead_head", "l_dead_head_n"],
}
var _spare := {}
func _call_spare(who: String) -> void:
	var n: int = _spare.get(who, 0)
	if n >= SPARE[who].size() or library.find(SPARE[who][0]).is_empty(): return
	if n > 0 and not library.is_ready(SPARE[who][n - 1]): return
	library.prepare(SPARE[who][n])
	_spare[who] = n + 1


# Reads the Toads as soon as more than two play or somebody plays alone as one, one after the other: whoever grows or takes a flower
# would be the figure of the DS until his other body is read
var _called := 0
func _call_toads(suits: bool) -> void:
	var all := ["small_model%0", "small_head_cap%0", "s_luigi_model%0", "s_luigi_head_c%0", "mario_model%0", "mario_head_cap%0", "luigi_model%0", "luigi_head_cap%0"]
	if suits: all += ["mario_model%2", "mario_head_cap%2", "luigi_model%2", "luigi_head_cap%2", "mario_model%3", "mario_head_cap%3", "luigi_model%3", "luigi_head_cap%3"]
	if _called >= all.size() or library.find(all[0]).is_empty(): return
	if _called == 0 or library.is_ready(all[_called - 1]):
		library.prepare(all[_called])
		_called += 1


# Body row -> true if it is drawn in the fire colours. While the form changes, the game flickers between both, so its
# form alone is not enough: every palette of the DS is remembered with the form it belongs to. Only a form that has stayed for a while
# says so, and it says it again and again: a palette that was learned in the middle of a change would be wrong for good (big Mario kept
# the fire clothes, report of 27 Dec), and the game puts others into the same place later.
const CALM := 90                  # steps
var _forms := {}                  # DS body -> [form, steps it has stayed]
func _skins_of(l: Dictionary, bodies: Array) -> Dictionary:
	var out := {}
	for b in bodies:
		var f: Array = _forms.get(b.name, [-1, 0])
		_forms[b.name] = [b.power, f[1] + 1 if f[0] == b.power else 0]
	var q: PackedInt32Array = l.d3_batch
	var tex: PackedInt64Array = l.get("d3_tex", PackedInt64Array())
	for b in bodies:
		for i in range(0, q.size(), 20):
			if q[i + 10] != b.row or q[i + 5] < 0 or q[i + 5] * 3 + 2 >= tex.size(): continue
			var key := "%s|%d" % [b.name, tex[q[i + 5] * 3 + 2]]
			if _forms[b.name][1] >= CALM: _palettes[key] = b.power == FIRE
			out[b.row] = _palettes.get(key, b.power == FIRE)
			break
	return out


# Bowser Jr. in his shell: only the shell is there, on the bone the DS has for it. {} = he is not in it, or the files have no such model.
func _alone(r: Dictionary, l: Dictionary, m: PackedInt32Array, now: Vector3, last: Vector3) -> Dictionary:
	var h: Array = Library.Table.ALONE.get(r.name, [])
	if h.is_empty() or library.find(h[3]).is_empty(): return {}
	if not library.is_ready(h[3]): library.prepare(h[3])       # as soon as he is there, not when he needs it
	if not r.anims.any(func(a: Dictionary) -> bool: return a.kind == "J.AC" and a.frame >= h[1] and h[0] in clip_id.call(a.file, a.index)): return {}
	var ds = library._ds_model(r.name)
	if ds == null or not library.is_ready(h[3]) or library._models.get(h[3]) == null: return {}
	var id := "%s|%s" % [h[3], r.id]
	if not _parts.has(id):
		var c := library.character(h[3])
		add_child(c)
		c.view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_parts[id] = {"character": c, "alone": true}
	var p: Dictionary = _parts[id]
	var size: float = library.fit(r.key).basis.x.x * Library.Table.BY_CLIPS[r.name] * h[6]
	var b: PackedFloat32Array = l.d3_bone_f
	var at: int = (m[r.row * MODEL + 6] + ds.data.bone(h[2])) * 24
	var places := []
	for x in [[at, now], [at + 12, last]]:
		var o: int = x[0]
		var turn := Basis(Vector3(b[o], b[o + 1], b[o + 2]), Vector3(b[o + 3], b[o + 4], b[o + 5]), Vector3(b[o + 6], b[o + 7], b[o + 8])).orthonormalized() * Basis.from_euler(h[4] * PI / 180.0)
		places.append(Transform3D(turn.scaled(Vector3.ONE * size), Vector3(b[o + 9], b[o + 10], b[o + 11]) + x[1] + turn * h[5]))
	p.on = true; p.key = h[3]; p.name = h[3]
	p.now = places[0]; p.last = places[1]
	return p


# On a bone of the DS model instead of where the whole one is, see Table.LIES
func _lies(p: Dictionary, r: Dictionary, l: Dictionary, m: PackedInt32Array, now: Vector3, last: Vector3) -> void:
	var ds = library._ds_model(r.name)
	var bone: int = ds.data.bone(Library.Table.LIES[r.name]) if ds else -1
	if bone < 0: return
	var b: PackedFloat32Array = l.d3_bone_f
	var o := (m[r.row * MODEL + 6] + bone) * 24
	if b.size() < o + 24: return
	var rest: Transform3D = ds.data.bind[bone].affine_inverse()
	p.now = (Transform3D(Vector3(b[o], b[o + 1], b[o + 2]), Vector3(b[o + 3], b[o + 4], b[o + 5]), Vector3(b[o + 6], b[o + 7], b[o + 8]), Vector3(b[o + 9], b[o + 10], b[o + 11])) * rest).translated(now)
	o += 12
	p.last = (Transform3D(Vector3(b[o], b[o + 1], b[o + 2]), Vector3(b[o + 3], b[o + 4], b[o + 5]), Vector3(b[o + 6], b[o + 7], b[o + 8]), Vector3(b[o + 9], b[o + 10], b[o + 11])) * rest).translated(last)


func _note(p: Dictionary, object: int, feed) -> void:
	p.object = object
	p.home = feed.others.get(object)      # where the newest step has it, null in a game for one


## Corrections (HdFeed.moves and held): the figure is drawn beside its newest place, or stands still while it may be gone.
func show_moment(feed, t0: float) -> void:
	for p in _parts.values():
		var t := t0
		var move: Vector3 = feed.moves.get(p.get("object", 0), Vector3.ZERO)
		if not p.on:
			if p.get("home") == null or not feed.held.has(p.object): continue
			t = 1.0; move = feed.held[p.object] - p.home
			p.character.visible = true
		if p.has("live"):
			p.character.position = move
			p.character.moment(t)
			continue
		var c: Character = p.character
		if p.has("alone"):
			c.transform = p.last.interpolate_with(p.now, t)
			c.position += move
			c.pose("", 0.0); c.blend("", 0.0, 0.0)
			continue
		c.transform = p.last.interpolate_with(p.now, t) * (library.fit(p.key) if p.more == 0.0 else Transform3D(Basis.from_scale(Vector3.ONE * p.more), Vector3.ZERO))
		c.position += move
		if Library.Table.PLACED.has(p.get("name", "")):
			var by: Array = Library.Table.PLACED[p.name]
			c.transform *= Transform3D(Basis(Vector3.UP, deg_to_rad(by[0])), Vector3.ZERO) * Transform3D(Basis.IDENTITY, by[1])
		c.pose("", 0.0); c.blend("", 0.0, 0.0)
		for i in mini(p.clips.size(), 2):
			var k: Array = p.clips[i]             # clip, last frame, frame, frames of the DS animation, share
			var from: float = k[1]
			if absf(k[2] - from) > k[3] * 0.5: from += k[3] if k[2] > from else -k[3]     # over the end of a loop
			var at := library.frame_for(p.key, k[0], fposmod(lerpf(from, k[2], t), k[3]), k[3])
			if i == 0:
				c.pose(k[0], at)
				if Library.Table.FEET.has(p.get("name", "")): c.translate_object_local(Vector3(0, -_lift(c, Library.Table.FEET[p.name]), 0))
				var own = c.model.clip(k[0])
				if own and own.textures.size(): c.values(k[0], at)      # eyes that blink
			else: c.blend(k[0], at, k[4])


# Finds model and clips. "" = covered, else the reason why not.
## At the goal the brothers show their heads without the cap. A Toad's cap is his head: it is the same model as before, and it is there already.
## Asked for by its other name it had to be read first, and for a moment he was the DS figure, then wore his everyday head on the body of a suit.
const WITH_CAP := {"mario_head_nocap": "mario_head_cap", "small_head_nocap": "small_head_cap", "luigi_head_nocap": "luigi_head_cap", "s_luigi_head_noc": "s_luigi_head_c"}

func _in_shell(b: Dictionary) -> bool:
	return b.name.ends_with("_model") and b.anims.any(func(a: Dictionary) -> bool: return a.kind == "J.AC" and "shell_in" in clip_id.call(a.file, a.index))


func _cover(r: Dictionary, power: int) -> String:
	# shell form: the body is the usual one, its blue shell is a model only the DS has and stays with hd_pieces.gd
	r.toad = r.paint > 0 and r.name != "mario_shell"      # his shell is Mario's, only larger: TOAD_SHELL
	r.suited = false
	var hybrid_model := imported_only and Library.Table.HYBRID_MODELS.has(r.name)
	var base: String = "h:" + r.name if hybrid_model else r.name
	var head: String = WITH_CAP.get(r.name, r.name)
	if r.toad:
		if Library.Table.toad_part(r.name) < 0: return "no Toad for " + r.name
		base = head + "%0"
		if library.find(base).is_empty(): return "no Toad in the files"      # the core draws one of our own
	if not library.is_ready(base):
		library.prepare(base)
		return "still reading"
	var rounded: bool = Library.entry(r.name).has("rounded")       # the DS model itself, only smoother
	var better: bool = library._models.get(base) != null and (library._models[base].data.source != "ds" or rounded)
	if not better and not from_ds or r.toad and not better: return "no model for " + base
	r.key = base + ("#fire" if power == FIRE and not better else "#%d" % r.sides if r.get("sides", 100) != 100 else "")
	if r.toad:
		var worn := "%s%%%d" % [head, r.suit]
		if r.suit >= 2 and Library.Table.TOAD.has(r.suit) and Library.Table.toad_part(r.name) < 2 and not library.find(worn).is_empty():
			if not library.is_ready(worn): library.prepare(worn)
			elif library._models.get(worn) != null and library._models[worn].data.source != "ds": r.key = worn; r.suited = true
	elif better and Library.Table.SUITS.get(r.suit, {}).has(r.name):
		var in_suit := "%s@%d" % [r.name, r.suit]
		if not library.is_ready(in_suit): library.prepare(in_suit)         # the usual body until it is read
		elif library._models.get(in_suit) != null: r.key = in_suit; r.suited = true
	if not library.is_ready(r.key):
		library.prepare(r.key)
		return "still reading"
	if library._models.get(r.key) == null: return "cannot read " + r.name
	if imported_only and library.source_of(r.key) != "wiiu": return "no imported Wii U model"
	r.live = false; r.enemy = false; r.by_clips = false
	var ds = library._ds_model(r.name)
	if better and (hybrid_model or Library.Table.BY_CLIPS.has(r.name) and not (rounded and library._models[r.key].data.source == "ds")): r.by_clips = true
	elif better and ds:
		var d = library._models[r.key].data
		var body: bool = Library.entry(r.name).get("player", 0) == 1
		r.live = (d.bone("skl_root") >= 0 and d.bone("face_1") >= 0) if body else d.source == "wiiu" or rounded
		r.enemy = Library.Table.SAME_BONES.has(r.name)
	if r.live: return ""
	if r.enemy: return "no Wii U model for " + r.name
	if better and power == FIRE and not r.by_clips: return "fire colours of another source"
	r.clips = []
	for a in r.anims:
		if a.kind != "J.AC": continue
		var id: Array = clip_id.call(a.file, a.index)
		if id.is_empty(): return "unknown animation %d #%d" % [a.file, a.index]
		var c := ""
		if better: c = library.clip_for(r.key, id[1])
		elif library._models[r.key].has_clip("%s#%d" % [id[0], a.index]): c = "%s#%d" % [id[0], a.index]
		if c == "": return "no clip for " + id[1]
		r.clips.append([c, a.last, a.frame, maxf(a.frames, 1.0), a.weight])
	if r.clips.is_empty() and r.by_clips and WAITS.has(r.name):      # the game has not started a movement yet: never the stiff pose the model was built in
		r.clips.append([WAITS[r.name], 0.0, 0.0, 1.0, 1.0])
	return ""


## Beaten, Bowser Jr. lies on his belly. That of the Wii U model is flatter than the one of the DS, and he hung over the ground (3-Castle, report of
## 30 Dec). clips: as in _cover. How many dots he lies deeper
static func on_belly(clips: Array) -> float:
	for c: Array in clips:
		if "lose_1" in c[0]: return 3.4 * smoothstep(4.0, 14.0, c[2])
		if "lose_2" in c[0]: return 3.4 * (1.0 - smoothstep(c[3] - 24.0, c[3] - 8.0, c[2]))
	return 0.0


# A part that follows the DS bones. Its face, colours and cap are those of the DS model it replaces.
## Movements in which the hands hold something above the head: a rope, an edge
static func _by_hands(clip: Array) -> bool:
	return clip.any(func(n: Variant) -> bool: return n is String and (n.begins_with("monkey_") or n.begins_with("hang_") or n == "jump_hang"))


func _live(id: String, r: Dictionary, l: Dictionary, m: PackedInt32Array, now: Vector3, last: Vector3, power: int) -> void:
	if not _parts.has(id):
		var e := Library.entry(r.name)
		var body: bool = e.get("player", 0) == 1
		var c := LivePose.new()
		var ds = library._ds_model(r.name)
		var by := 0.0
		if r.enemy: by = Library.Table.SAME_BONES[r.name].get("size", -1.0)
		elif not body:                      # heads and caps were made in the size of their body
			if e.has("rounded"): by = 1.0 / TOAD_SHELL if r.name == "mario_shell" and r.get("paint", 0) > 0 else 1.0
			elif e.get("solo", 0): by = 1.0 / library.fit(r.key).basis.x.x
			else: by = 0.9834 if r.name.begins_with("s_") or r.name.begins_with("small") or r.name.ends_with("_cap") and not e.has("bone") and r.get("small", false) else 1.8
		c.on_feet = r.toad and body and r.name.begins_with("s")      # the big ones stand right as they are
		c.setup(library._models[r.key], ds.data, not body and not r.enemy and not e.has("rounded"), by, Library.Table.SAME_BONES.get(r.name, {}).get("names", {}))
		if r.has("equipment"): HammerParts.attach(c, r.equipment)
		add_child(c)
		_parts[id] = {"character": c, "live": true, "look": ""}
		c.own_root = r.toad and not body
		if e.has("bone") and not r.toad:  # with a cap the hair under it is not shown
			c.hide_part("mat_player_hat", e.get("bare", 0) == 1 or id.ends_with("|hammer"))
			c.hide_part("mat_player_hair", e.get("bare", 0) != 1)
	var p: Dictionary = _parts[id]
	p.on = true; p.key = r.key
	var c: LivePose = p.character
	c.visible = true
	if r.suited and r.suit == 2: _propeller(c, r, l)
	_tint(c, l, r.row)
	if not r.enemy: OwnColours.put_on(c, -1 if r.toad or power == FIRE and not r.suited or "shell" in r.name else 1 if "luigi" in r.name or r.name.begins_with("l_") or r.name.begins_with("s_l_") else 0, Library.entry(r.name).get("player", 0) != 1)
	c.grip = r.get("grip", false)
	c.grip_at = r.get("grip_at", [])
	c.pose(l.d3_bone_f, m[r.row * MODEL + 6] * 24, last, now)
	if r.enemy:
		var by: Array = Library.Table.SAME_BONES[r.name].get("by_param", [])
		if by.is_empty(): return
		var look: Dictionary = by[1].get(_param_of(l, m[r.row * MODEL + 2]) & by[0], {})
		if p.look == str(look): return
		p.look = str(look)
		for one in by[1].values():
			for x in one: c.picture(x, look.get(x, ""))
		return
	var face := 5 if r.name.contains("dead") else 0
	for a in r.anims:
		if a.kind != "M.PT" and a.kind != "M.TP": continue
		for k in face_keys.call(a.file, a.index):
			if k[0] <= a.frame + 0.01: face = FACES.get(k[1], 0)
	var look := "%d|%d|%d|%d" % [face, power, r.suit, r.paint]
	if p.look == look: return
	p.look = look
	c.picture("mat_player_eye", "player_eye.%d" % face)
	if r.toad:
		var yellow: int = 1 if r.paint == 1 else 0
		var worn: Array = Library.Table.TOAD[r.suit if r.suited else 0]
		var number := yellow if r.suited else yellow * 3 + (0 if power != FIRE else 2 if r.suit == Library.Table.ICE else 1)
		c.picture("mat_player_body", worn[4] % number)
		c.picture("mat_player_hat", worn[5] % number)
		return
	if r.suited: return
	var skin := 0 if power != FIRE else 2 if r.suit == Library.Table.ICE else 1
	c.picture("mat_player_body", "player_body.%d" % skin)
	for x in ["mat_player_face", "mat_player_hair", "mat_player_hat"]: c.picture(x, "player_head.%d" % skin)


# A Super Star: its colours change with every step.
static func _shine(c: GeometryInstance3D, star: PackedColorArray) -> void:
	if star.is_empty() and not c.get_meta("shines", false): return
	c.set_meta("shines", not star.is_empty())
	for i in 3: c.set_instance_shader_parameter(["hd_star_low", "hd_star_mid", "hd_star_high"][i], Color(0, 0, 0, 0) if star.is_empty() else star[i])


# The game lets a player flash: green shortly before the Mega Mushroom ends, in all colours with a star, black behind a door.
static func _tint(c: GeometryInstance3D, l: Dictionary, row: int) -> void:
	var t: PackedFloat32Array = l.get("d3_tint", PackedFloat32Array())
	var now := Color(t[row * 3], t[row * 3 + 1], t[row * 3 + 2]) if t.size() >= row * 3 + 3 else Color.WHITE
	if c.get_meta("tint", Color.WHITE) == now: return
	c.set_meta("tint", now)
	c.set_instance_shader_parameter("hd_tint", now)


# The propeller on the helmet: fast while its wearer goes up or floats with it, else it runs out.
func _propeller(c: LivePose, r: Dictionary, l: Dictionary) -> void:
	var turn := int(l.get("state", PackedInt32Array([0]))[0])
	var steps := clampi(turn - int(c.get_meta("turn", turn - 1)), 0, 4)
	c.set_meta("turn", turn)
	if steps == 0: return
	var flies: bool = absf(r.now.origin.y - r.last.origin.y) > 0.3
	var speed: float = move_toward(c.get_meta("speed", 0.0), 0.9 if flies else 0.0, (0.2 if flies else 0.02) * steps)
	c.set_meta("speed", speed)
	c.spin = Vector2(fposmod(c.spin.y, TAU), fposmod(c.spin.y, TAU) + speed * steps)


# How far the lower foot is above its place when the figure stands.
static func _lift(c: Character, feet: Array) -> float:
	var now := INF; var still := INF
	for n: String in feet:
		var i := c.model.data.bone(n)
		if i < 0: return 0.0
		now = minf(now, c.bone_place(n).origin.y); still = minf(still, c.model.data.bind[i].origin.y)
	return maxf(now - still, 0.0)


# What the level data says about an object of the game.
static func _param_of(l: Dictionary, id: int) -> int:
	var o: PackedInt32Array = l.get("w_object", PackedInt32Array())
	if id != 0:
		for i in range(0, o.size(), Feed.Obj.SIZE):
			if o[i + Feed.Obj.ID] == id: return o[i + Feed.Obj.PARAM]
	return 0


static func _place(f: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(Vector3(f[o], f[o + 1], f[o + 2]), Vector3(f[o + 3], f[o + 4], f[o + 5]), Vector3(f[o + 6], f[o + 7], f[o + 8]), Vector3(f[o + 9], f[o + 10], f[o + 11]))


static func _anims(l: Dictionary, m: PackedInt32Array, i: int) -> Array:
	var out := []
	for k in m[i * MODEL + 8]:
		var o := (i * 6 + k) * 4; var g := (i * 6 + k) * 3
		out.append({"kind": l.d3_anim.slice(o, o + 1).to_byte_array().get_string_from_ascii(), "file": l.d3_anim[o + 1], "index": l.d3_anim[o + 2],
			"frames": float(l.d3_anim[o + 3]), "frame": l.d3_anim_f[g], "last": l.d3_anim_f[g + 1], "weight": l.d3_anim_f[g + 2]})
	return out


# Large distances in depth are pressed together as in HdFeed.depth, by the same amount for all parts of one player.
static func _shift(feed, z: float, last: bool) -> Vector3:
	var o: Vector3 = feed.piece_offset(last)
	var d := z + o.z
	o.z += 5.0 + (-1.0 if d < 0.0 else 1.0) * 7.0 * (1.0 - exp(-absf(d) / 110.0)) - d
	return o
