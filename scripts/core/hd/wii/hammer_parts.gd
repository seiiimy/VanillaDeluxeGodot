extends RefCounted
## The optional MMIM export stores rigid accessories in DS model rest space.
## Bind both to the imported body so they use the same pose texture, lighting,
## network corrections and interpolation as the wearer.

const Assets := preload("res://scripts/port/mod_assets.gd")
const Model := preload("model.gd")
const Data := preload("model_data.gd")
const Pictures := preload("ds_model.gd")
const Pose := preload("live_pose.gd")


static func load_pair(body: String, target: Model, ds: Data) -> Model:
	if not target or not target.data or not ds: return null
	var files := Assets.hammer_parts(body)
	if files.is_empty(): return null
	var src := ds.bone("skl_root")
	var dst := target.data.bone("skl_root")
	if src < 0 or dst < 0 or is_zero_approx(ds.bind[src].origin.y): return null
	var ratio := target.data.bind[dst].origin.y / ds.bind[src].origin.y
	if not is_finite(ratio) or ratio <= 0.0: return null
	var result := Model.new()
	var data := Data.new()
	result.data = data
	data.bone_name = target.data.bone_name
	var pictures := Pictures.new()
	data.texture_source = pictures
	for part: String in ["helmet", "shell"]:
		var bone := "face_1" if part == "helmet" else "spin"
		var a := ds.bone(bone)
		var b := target.data.bone(bone)
		if a < 0 or b < 0 or b > 255: return null
		var raw: Dictionary = files[part].raw
		var rest := target.data.bind[b] * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * ratio), Vector3.ZERO) * ds.bind_inv[a]
		var index := data.surfaces.size()
		var surface := _surface(raw, rest, b, index)
		if surface.is_empty(): return null
		pictures._images.append(files[part].image)
		data.materials.append({"name": part, "kind": "plain", "soft": false, "two_sided": true,
			"textures": [{"name": str(index), "palette": "", "wrap": [1, 1]}]})
		data.surfaces.append(surface)
	# The wearer already owns the pose table.
	result._make_materials()
	result._make_mesh()
	return result


static func _numbers(row: Variant, count: int) -> bool:
	if not row is Array or row.size() != count: return false
	for n in row:
		if not (n is float or n is int) or not is_finite(n) or absf(n) > 100000.0: return false
	return true


static func _surface(raw: Dictionary, rest: Transform3D, bone: int, material: int) -> Dictionary:
	if not raw.get("v") is Array or not raw.get("uv") is Array or not raw.get("f") is Array: return {}
	if raw.v.is_empty() or raw.v.size() > 65536 or raw.uv.size() != raw.v.size() or raw.f.is_empty() or raw.f.size() > 131072: return {}
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var bones := PackedByteArray()
	var weights := PackedByteArray()
	var indices := PackedInt32Array()
	for i in raw.v.size():
		var v = raw.v[i]
		var t = raw.uv[i]
		if not _numbers(v, 3) or not _numbers(t, 2): return {}
		pos.append(rest * Vector3(v[0], v[1], v[2]))
		uv.append(Vector2(t[0], 1.0 - t[1]))
		bones.append_array([bone, 0, 0, 0])
		weights.append_array([255, 0, 0, 0])
	for face in raw.f:
		if not _numbers(face, 3): return {}
		for k in [0, 2, 1]:
			var i := int(face[k])
			if i < 0 or i >= pos.size() or i != face[k]: return {}
			indices.append(i)
	return {"name": raw.bone, "pos": pos, "nrm": PackedVector3Array(), "col": PackedColorArray(), "uv": [uv],
		"uv_set": PackedInt32Array([0]), "bones": bones, "weights": weights, "idx": indices,
		"material": material, "bone": bone, "order": 0, "soft": false}


static func attach(wearer: Pose, equipment: Model) -> void:
	# Keep the library mesh unchanged for other seats and the original campaign.
	var combined: ArrayMesh = wearer.model.mesh.duplicate()
	var first := combined.get_surface_count()
	for i in equipment.mesh.get_surface_count():
		combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, equipment.mesh.surface_get_arrays(i),
			[], {}, equipment.mesh.surface_get_format(i))
	wearer.mesh = combined
	for i in wearer.materials.size():
		wearer.set_surface_override_material(i, wearer.materials[i])
	for i in equipment.materials.size():
		var mat: ShaderMaterial = equipment.materials[i].duplicate()
		mat.set_shader_parameter("hd_pose", wearer._table)
		wearer.set_surface_override_material(first + i, mat)
