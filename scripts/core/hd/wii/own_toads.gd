class_name OwnToads
## The player's own Toads: a .zip with their models as .dae and .png, as model archives hand them out. Nothing of it is part of the game.
## Found beside the program (any .zip with "toad" in its name), or named by TOADS_ZIP or one line in user://toads_zip.txt. A copy stays in
## user://toads.zip, so it is still there after an update.
##
##   OwnToads.zip()          full path, "" = none
##   OwnToads.shape_file()   the same models for the DS picture (core/coop/coop_toad.cpp), made once: user://toads_shape.bin
##
## toads_shape.bin, all numbers 32 bits: "VDT1", words in all, pictures, shapes, stamp, 3 x 0. Pictures: width, height, first word. Shapes: first
## word, words, first word of 16 joints (place on the parent joint, x y z / 4096). A shape: picture slot (0 body, 1 head, 2 eyes) + 256 mirrored across + 512 down, corners, then
## four words for each corner: x y, z and joint, normal, place in the picture. All as the geometry engine of the DS takes it.

const NOTE := "user://toads_zip.txt"
const COPY := "user://toads.zip"
const SHAPE := "user://toads_shape.bin"
const NEEDS := ["KB_model.dae", "KH_model.dae", "SKB_model.dae", "SKH_model.dae"]
const MADE_NOW := 3
const HEAD_SCALE := 4.0                  # as in coop_toad.cpp: a corner reaches 8 units at most
const HIPS := 6.144287                   # of the brothers of the DS, both, big and small
## body or head, model, how much larger than on the DS (0 = by the hips)
const SHAPES := [["KB_model", 0.0], ["SKB_model", 0.0], ["KH_model", 1.8], ["SKH_model", 0.9834], ["PLKB_model", 0.0], ["PLKH_model", 1.8], ["MKB_model", 0.0], ["MKH_model", 1.8]]
const BONES := ["", "skl_root", "leg_l1", "leg_l2", "ankle_l1", "leg_r1", "leg_r2", "ankle_r1", "spin", "arm_l1", "arm_l2", "wrist_l1", "arm_r1", "arm_r2", "wrist_r1", "face_1"]
const SLOTS := {"mat_player_body": 0, "mat_player_hat": 1, "mat_player_eye": 2}

static var _zip := "?"


static func zip() -> String:
	if _zip != "?" and (_zip == "" or FileAccess.file_exists(_zip)): return _zip
	_zip = _find()
	return _zip


static func forget() -> void: _zip = "?"


static func _find() -> String:
	var note := FileAccess.get_file_as_string(NOTE).strip_edges() if FileAccess.file_exists(NOTE) else ""
	for p: String in [OS.get_environment("TOADS_ZIP"), note]:
		if p != "" and is_toads(p): return p
	var copy := ProjectSettings.globalize_path(COPY)
	if OS.has_feature("template"):
		var beside := OS.get_executable_path().get_base_dir()
		for f in DirAccess.get_files_at(beside):
			if f.get_extension().to_lower() != "zip" or not f.to_lower().contains("toad") or not is_toads(beside.path_join(f)): continue
			if FileAccess.get_md5(copy) != FileAccess.get_md5(beside.path_join(f)) and DirAccess.copy_absolute(beside.path_join(f), copy) != OK: return beside.path_join(f)
			break
	return copy if is_toads(copy) else ""


static func is_toads(path: String) -> bool:
	if not FileAccess.file_exists(path): return false
	var z := ZIPReader.new()
	if z.open(path) != OK: return false
	var names := Array(z.get_files()).map(func(f: String) -> String: return f.get_file())
	z.close()
	return NEEDS.all(func(n: String) -> bool: return n in names)


static func shape_file() -> String:
	var from := zip()
	if from == "": return ""
	var stamp := hash([MADE_NOW, FileAccess.get_md5(from)]) & 0x7fffffff
	var f := FileAccess.open(SHAPE, FileAccess.READ)
	if f and f.get_length() > 32 and f.get_buffer(20).to_int32_array()[4] == stamp: return ProjectSettings.globalize_path(SHAPE)
	f = null
	var words := make(from, stamp)
	if words.is_empty(): return ""
	f = FileAccess.open(SHAPE, FileAccess.WRITE)
	if f == null or not f.store_buffer(words.to_byte_array()): return ""
	f.close()
	return ProjectSettings.globalize_path(SHAPE)


## Pictures: for the Yellow Toad and then the Blue one the body and the head of each outfit (usual, fire, ice, propeller, acorn), then the eyes.
static func picture_names() -> PackedStringArray:
	var out := PackedStringArray()
	for yellow in [1, 0]:
		for outfit in 3: out.append_array(["player_body.%d" % (yellow * 3 + outfit), "player_head.%d" % (yellow * 3 + outfit)])
		for suit in ["pl", "m"]: out.append_array(["player_%sbody.%d" % [suit, yellow], "player_%shead.%d" % [suit, yellow]])
	out.append("player_eye.0")
	return out


static func make(from: String, stamp := 0) -> PackedInt32Array:
	var z = load("res://scripts/core/hd/wii/dae.gd").open(from)
	if z == null: return PackedInt32Array()
	var names := picture_names()
	var table := PackedInt32Array(); var body := PackedInt32Array()
	var start := 8 + names.size() * 3 + SHAPES.size() * 3
	var sizes := []
	for n in names:
		var img: Image = z.image(n)
		if img == null: return PackedInt32Array()
		if not (_two(img.get_width()) and _two(img.get_height())):
			img = img.duplicate()
			img.resize(64, 64)
		sizes.append(img.get_size())
		table.append_array([img.get_width(), img.get_height(), start + body.size()])
		var px := img.get_data()
		var dots := PackedInt32Array()
		dots.resize(px.size() / 4)
		for i in dots.size(): dots[i] = px[i * 4] << 16 | px[i * 4 + 1] << 8 | px[i * 4 + 2]
		body.append_array(_bold(dots, img.get_width()) if n.begins_with("player_eye") else dots)
	for s in SHAPES:
		var m = z.model(s[0])
		if m == null: return PackedInt32Array()
		var is_head: bool = s[1] > 0.0
		var hips: int = m.bone("skl_root")
		if not is_head and hips < 0: return PackedInt32Array()
		var size: float = s[1] * HEAD_SCALE if is_head else m.bind[hips].origin.y / HIPS
		var joints := PackedInt32Array()
		joints.resize(48)
		var number := {}                      # joint of the model -> joint of the DS
		for i in m.bone_name.size():
			var k := 0 if is_head else BONES.find(m.bone_name[i])
			var p: int = m.bone_parent[i]
			if k < 0: k = number.get(p, 1)        # one more joint than the DS has: it goes with its parent
			elif not is_head and k > 1 and p >= 0:
				var at: Vector3 = (m.bind[p].affine_inverse() * m.bind[i]).origin / size
				for a in 3: joints[k * 3 + a] = roundi(at[a] * 4096.0)
			number[i] = k
		var words := PackedInt32Array()
		for surface: Dictionary in m.surfaces:
			var slot: int = SLOTS.get(m.materials[surface.material].name, -1)
			if slot < 0: continue
			var pic: Vector2i = sizes[20 if slot == 2 else slot + (6 if s[0].begins_with("PL") else 8 if s[0].begins_with("M") else 0)]
			var on: Array = m.materials[surface.material].textures[0].wrap if m.materials[surface.material].textures.size() else [1, 1]
			words.append_array([slot | int(on[0] == 2) << 8 | int(on[1] == 2) << 9, surface.idx.size()])
			for i in range(0, surface.idx.size() - 2, 3):
				for c in [0, 2, 1]:                 # the DS counts the corners the other way round
					var v: int = surface.idx[i + c]
					var best := 0
					for w in range(1, 4): if surface.weights[v * 4 + w] > surface.weights[v * 4 + best]: best = w
					var b: int = surface.bones[v * 4 + best]
					var rest: Transform3D = m.bind[0 if is_head else b]
					if not is_head and BONES.find(m.bone_name[b]) < 0: rest = m.bind[_known(m, b)]
					var turn := rest.basis.inverse()
					var q: Vector3 = (turn * (surface.pos[v] - rest.origin) + (rest.origin if is_head else Vector3.ZERO)) / size
					var n: Vector3 = (turn * surface.nrm[v]).normalized()
					var x := _fixed(q.x); var y := _fixed(q.y); var h := _fixed(q.z)
					var uv: Vector2 = surface.uv[0][v]
					words.append_array([_whole(x & 0xffff | (y & 0xffff) << 16), h & 0xffff | number[b] << 16,
						_unit(n.x) | _unit(n.y) << 10 | _unit(n.z) << 20, _whole(_place(uv.x * pic.x) | _place(uv.y * pic.y) << 16)])
		if words.is_empty(): return PackedInt32Array()
		table.append_array([start + body.size(), words.size(), start + body.size() + words.size()])
		body.append_array(words)
		body.append_array(joints)
	var out := PackedInt32Array([0x31544456, start + body.size(), names.size(), SHAPES.size(), stamp, 0, 0, 0])
	out.append_array(table)
	out.append_array(body)
	return out


## The whole face is about twelve dots wide on the DS: the eye would fall between them, so it gets a little wider.
static func _bold(dots: PackedInt32Array, w: int) -> PackedInt32Array:
	var out := dots.duplicate()
	var r := maxi(1, w * 3 / 64)
	for i in dots.size():
		var c := dots[i]
		if maxi(c >> 16 & 255, maxi(c >> 8 & 255, c & 255)) > 100: continue
		var x := i % w; var y := i / w
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var at := (y + dy) * w + x + dx
				if dx * dx + dy * dy <= r * r and x + dx >= 0 and x + dx < w and at >= 0 and at < dots.size(): out[at] = c
	return out


static func _known(m: RefCounted, b: int) -> int:
	while b > 0 and BONES.find(m.bone_name[b]) < 0: b = m.bone_parent[b]
	return maxi(b, 0)


static func _two(n: int) -> bool: return n >= 8 and n <= 1024 and n & (n - 1) == 0
static func _fixed(v: float) -> int: return clampi(roundi(v * 4096.0), -32768, 32767)
static func _unit(v: float) -> int: return clampi(roundi(v * 511.0), -511, 511) & 1023
static func _place(v: float) -> int: return clampi(roundi(v * 16.0), -32768, 32767) & 0xffff
static func _whole(v: int) -> int: return v - 0x100000000 if v > 0x7fffffff else v
