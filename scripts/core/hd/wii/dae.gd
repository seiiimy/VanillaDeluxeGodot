extends RefCounted
## Models of a .zip with COLLADA files (.dae) and .png pictures, as model archives hand them out: the player's own file, read when it is needed.
## Gives the same plain data as bfres.gd. Nothing of it is part of the game.
##
##   var z := Dae.open("C:/.../Toads.zip")      null = no such models in it
##   z.model_names()                            the .dae files, without the ending
##   z.model("KB_model")                        model_data.gd
##   z.image("player_body.3")                   its pictures

const Data := preload("model_data.gd")

var others := []                          # as the other readers have it
var _zip := ""
var _files := {}                          # "KB_model.dae" -> path in the zip
var _images := {}
var _lock := Mutex.new()


static func open(path: String) -> RefCounted:
	var z := ZIPReader.new()
	if z.open(path) != OK: return null
	var r = load("res://scripts/core/hd/wii/dae.gd").new()
	r._zip = path
	for f in z.get_files():
		if f.get_extension().to_lower() in ["dae", "png"]: r._files[f.get_file()] = f
	z.close()
	return r if not r.model_names().is_empty() else null


func model_names() -> Array:
	var out := []
	for f: String in _files: if f.ends_with(".dae"): out.append(f.get_basename())
	return out


func clips() -> Dictionary: return {}      # the movements come from the running game


func _bytes(file: String) -> PackedByteArray:
	if not _files.has(file): return PackedByteArray()
	var z := ZIPReader.new()
	if z.open(_zip) != OK: return PackedByteArray()
	var out := z.read_file(_files[file])
	z.close()
	return out


func image(n: String, _pal := "") -> Image:
	_lock.lock()
	var had = _images.get(n)
	_lock.unlock()
	if had != null: return had
	var img := Image.new()
	var raw := _bytes(n + ".png")
	if raw.is_empty() or img.load_png_from_buffer(raw) != OK: return null
	img.convert(Image.FORMAT_RGBA8)
	_lock.lock()
	_images[n] = img
	_lock.unlock()
	return img


func model(n: String) -> Data:
	var tree := _parse(_bytes(n + ".dae"))
	if tree.is_empty(): return null
	var m := Data.new()
	m.name = n
	m.source = "wiiu"
	m.texture_source = self
	var scene := _first(tree, "visual_scene")
	if scene.is_empty(): return null
	_bones(m, scene, -1)
	if m.bone_name.is_empty(): return null
	m.make_bind()
	var ids := {}
	_ids(tree, ids)
	var shown := {}                           # picture of a material: the first one that it names
	for c in _all(tree, "controller"):
		var skin := _first(c, "skin")
		var g: Dictionary = ids.get(str(skin.get("source", "")).trim_prefix("#"), {})
		if skin.is_empty() or g.is_empty(): continue
		for t in _all(g, "triangles"):
			if t.get("material", "") == "mat_P": continue      # the badge of another power-up
			var s := _surface(m, ids, skin, t)
			if s.is_empty(): return null
			var name: String = t.get("material", "")
			if not shown.has(name):
				shown[name] = m.materials.size()
				var pic := _picture_of(ids, name)
				m.materials.append({"name": name, "kind": "gx2", "soft": false, "cutout": false, "cull": 0, "alpha_ref": 0.5, "corner_colors": true, "textures": [{"name": pic, "palette": "", "wrap": _wrap_of(ids, name), "role": "color"}] if pic != "" else []})
			s.material = shown[name]
			m.surfaces.append(s)
	return m if not m.surfaces.is_empty() else null


# ---------------------------------------------------------------- the parts of the file

func _bones(m: Data, at: Dictionary, parent: int) -> void:
	for n: Dictionary in at["<"]:
		if n[">"] != "node": continue
		var me := parent
		if n.get("type", "") == "JOINT":
			var t := _matrix(_floats(_first(n, "matrix", false).get("text", "")), 0)
			me = m.bone_name.size()
			m.bone_name.append(n.get("name", n.get("sid", "")))
			m.bone_parent.append(parent)
			m.bone_scale.append(t.basis.get_scale())
			m.bone_rot.append(Vector3.ZERO)
			m.bone_quat.append(t.basis.orthonormalized().get_rotation_quaternion())
			m.bone_pos.append(t.origin)
			m.bone_comp.append(0)
			m.bone_billboard.append(0)
			m.bone_shown.append(1)
		_bones(m, n, me)


func _surface(m: Data, ids: Dictionary, skin: Dictionary, t: Dictionary) -> Dictionary:
	var place := {}; var wide := 1
	for i in _all(t, "input"):
		var src: Dictionary = ids.get(str(i.get("source", "")).trim_prefix("#"), {})
		if src.get(">", "") == "vertices": src = ids.get(str(_first(src, "input").get("source", "")).trim_prefix("#"), {})
		var off := int(i.get("offset", "0"))
		wide = maxi(wide, off + 1)
		if not place.has(i.semantic): place[i.semantic] = [off, _floats(_first(src, "float_array").get("text", "")), int(_first(src, "accessor").get("stride", "3"))]
	if not place.has("VERTEX") or not place.has("NORMAL"): return {}
	# who holds each place, and how much
	var joints: PackedStringArray = []
	var parts := _first(skin, "vertex_weights")
	var strength := PackedFloat32Array(); var o_joint := 0; var o_weight := 1
	for i in _all(parts, "input"):
		var src: Dictionary = ids.get(str(i.get("source", "")).trim_prefix("#"), {})
		if i.semantic == "JOINT":
			o_joint = int(i.offset)
			joints = str(_first(src, "Name_array").get("text", "")).replace("\n", " ").split(" ", false)
		elif i.semantic == "WEIGHT":
			o_weight = int(i.offset)
			strength = _floats(_first(src, "float_array").get("text", ""))
	var bone := []
	for j in joints: bone.append(m.bone(j))
	if joints.is_empty() or -1 in bone: return {}
	var each := _floats(_first(parts, "vcount").get("text", "")); var v := _floats(_first(parts, "v").get("text", ""))
	var held := []; var at := 0
	for c in each:
		var list := []
		for k in int(c):
			list.append([strength[int(v[at + o_weight])], bone[int(v[at + o_joint])]])
			at += 2
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		held.append(list.slice(0, 4))
	var out := {"name": t.get("material", ""), "pos": PackedVector3Array(), "nrm": PackedVector3Array(), "col": PackedColorArray(), "uv": [PackedVector2Array()], "uv_set": PackedInt32Array([0]),
		"bones": PackedByteArray(), "weights": PackedByteArray(), "idx": PackedInt32Array(), "material": 0, "bone": 0, "order": 0, "soft": false}
	var p := _floats(_first(t, "p").get("text", ""))
	var seen := {}
	for i in range(0, p.size() - wide + 1, wide):
		var key := p.slice(i, i + wide)
		var n = seen.get(key)
		if n == null:
			n = out.pos.size()
			seen[key] = n
			out.pos.append(_v3(place.VERTEX, p[i + place.VERTEX[0]]))
			out.nrm.append(_v3(place.NORMAL, p[i + place.NORMAL[0]]).normalized())
			if place.has("COLOR"):
				var c := _v3(place.COLOR, p[i + place.COLOR[0]])
				out.col.append(Color(c.x, c.y, c.z))
			else: out.col.append(Color.WHITE)
			var uv := Vector2.ZERO
			if place.has("TEXCOORD"):
				var q: int = int(p[i + place.TEXCOORD[0]]) * place.TEXCOORD[2]
				uv = Vector2(place.TEXCOORD[1][q], 1.0 - place.TEXCOORD[1][q + 1])
			out.uv[0].append(uv)
			var list: Array = held[int(p[i + place.VERTEX[0]])]
			var left := 255; var sum := 0.0
			for h in list: sum += h[0]
			for k in 4:
				var w := 0
				if k < list.size(): w = left if k == list.size() - 1 else mini(left, roundi(255.0 * list[k][0] / maxf(sum, 1e-6)))
				left -= w
				out.bones.append(list[k][1] if k < list.size() else 0)
				out.weights.append(w)
		out.idx.append(n)
	var idx: PackedInt32Array = out.idx           # the order of the corners as the engine wants it
	for i in range(0, idx.size() - 2, 3):
		var a: Vector3 = out.pos[idx[i]]
		if (out.pos[idx[i + 2]] - a).cross(out.pos[idx[i + 1]] - a).dot(out.nrm[idx[i]] + out.nrm[idx[i + 1]] + out.nrm[idx[i + 2]]) < 0.0:
			var x := idx[i + 1]
			idx[i + 1] = idx[i + 2]; idx[i + 2] = x
	out.idx = idx
	out.bone = m.bone_name.find(joints[0])
	return out


# How that picture goes on beyond its border, across and down: 0 stops, 1 again from the start, 2 the other way round. Half of the head with the ears
# is the other half mirrored: read as 1, Toad had a dark cheek when he looked to the left (report of 29 Dec)
func _wrap_of(ids: Dictionary, material: String) -> Array:
	var e: Dictionary = ids.get(str(_first(ids.get(material, {}), "instance_effect").get("url", "")).trim_prefix("#"), {})
	var s := _first(e, "sampler2D")
	return ["wrap_s", "wrap_t"].map(func(n: String) -> int: return {"CLAMP": 0, "BORDER": 0, "MIRROR": 2}.get(str(_first(s, n).get("text", "")).strip_edges().to_upper(), 1))


# material -> effect -> picture. The files name them all, the first is the usual one
func _picture_of(ids: Dictionary, material: String) -> String:
	var e: Dictionary = ids.get(str(_first(ids.get(material, {}), "instance_effect").get("url", "")).trim_prefix("#"), {})
	for i in _all(e, "init_from"):
		var img: Dictionary = ids.get(str(i.text).strip_edges(), {})
		var f := str(_first(img, "init_from").get("text", "")).strip_edges().uri_decode().get_file()
		if _files.has(f): return f.get_basename()
	return {"mat_player_body": "player_body.0", "mat_player_eye": "player_eye.0", "mat_player_hat": "player_head.0"}.get(material, "")


static func _v3(from: Array, n: float) -> Vector3:
	var q: int = int(n) * from[2]
	return Vector3(from[1][q], from[1][q + 1], from[1][q + 2])


static func _matrix(f: PackedFloat32Array, o: int) -> Transform3D:
	if f.size() < o + 12: return Transform3D.IDENTITY
	return Transform3D(Basis(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10])), Vector3(f[o + 3], f[o + 7], f[o + 11]))


static func _floats(s: String) -> PackedFloat32Array: return PackedFloat32Array(Array(s.replace("\n", " ").replace("\r", " ").replace("\t", " ").split_floats(" ", false)))


# ---------------------------------------------------------------- the file as a tree: {">": name, "<": [children], "text": words, attributes}

static func _parse(raw: PackedByteArray) -> Dictionary:
	var x := XMLParser.new()
	if raw.is_empty() or x.open_buffer(raw) != OK: return {}
	var top := {">": "", "<": []}
	var open_ones := [top]
	while x.read() == OK:
		match x.get_node_type():
			XMLParser.NODE_ELEMENT:
				var n := {">": x.get_node_name(), "<": []}
				for i in x.get_attribute_count(): n[x.get_attribute_name(i)] = x.get_attribute_value(i)
				open_ones[-1]["<"].append(n)
				if not x.is_empty(): open_ones.append(n)
			XMLParser.NODE_ELEMENT_END: if open_ones.size() > 1: open_ones.pop_back()
			XMLParser.NODE_TEXT: open_ones[-1]["text"] = open_ones[-1].get("text", "") + x.get_node_data()
	return top


static func _ids(at: Dictionary, out: Dictionary) -> void:
	for n: Dictionary in at["<"]:
		if n.has("id"): out[n.id] = n
		_ids(n, out)


static func _all(at: Dictionary, name: String) -> Array:
	var out := []
	for n: Dictionary in at.get("<", []):
		if n[">"] == name: out.append(n)
		out.append_array(_all(n, name))
	return out


static func _first(at: Dictionary, name: String, deep := true) -> Dictionary:
	for n: Dictionary in at.get("<", []): if n[">"] == name: return n
	if deep:
		for n: Dictionary in at.get("<", []):
			var f := _first(n, name)
			if not f.is_empty(): return f
	return {}
