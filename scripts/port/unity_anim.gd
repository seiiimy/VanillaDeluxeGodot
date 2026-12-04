class_name PortUnityAnim
extends RefCounted
## Animaciones del Mario de Mario vs Luigi (importadas por tools/import_mod_assets.py) sobre el esqueleto
## de la DS. Cada fotograma trae, por hueso, el cambio respecto a la pose de enlace en el espacio del
## modelo; aquí se pasa a poses locales del esqueleto. Mismo uso que NitroAnim (has/frames/sample).

var _src := {}        # nombre -> [ {hueso: [12 floats]} ]
var _cache := {}      # nombre -> [ [Transform3D local por hueso] ]
var _names: Array = []
var _parents: Array = []
var _grest: Array = []
## Duración en fotogramas de la DS de cada animación (la de la ROM): el clip de MvL se estira a esa
## duración para que los cambios medidos en melonDS (finales de animación) sigan cayendo igual.
var rom_frames := {}


func setup(src: Dictionary, skel: Skeleton3D) -> void:
	_src = src
	for b in skel.get_bone_count():
		_names.append(skel.get_bone_name(b))
		_parents.append(skel.get_bone_parent(b))
		_grest.append(skel.get_bone_global_rest(b))


func has(name: String) -> bool:
	return _src.has(name)


func frames(name: String) -> int:
	if not _src.has(name):
		return 1
	return int(rom_frames.get(name, _src[name].size()))


func _locals(name: String, i: int) -> Array:
	if not _cache.has(name):
		_cache[name] = []
		_cache[name].resize(_src[name].size())
	var c: Array = _cache[name]
	if c[i] == null:
		var fr: Dictionary = _src[name][i]
		var g := []
		var out := []
		for b in _names.size():
			var gt: Transform3D = _grest[b]
			if fr.has(_names[b]):
				var m: Array = fr[_names[b]]
				var d := Transform3D(Basis(Vector3(m[0], m[4], m[8]), Vector3(m[1], m[5], m[9]), Vector3(m[2], m[6], m[10])), Vector3(m[3], m[7], m[11]))
				gt = d * gt
			g.append(gt)
			var p: int = _parents[b]
			out.append(g[p].affine_inverse() * gt if p >= 0 else gt)
		c[i] = out
	return c[i]


func sample(name: String, frame: float, rests: Array, _refs: Array = [], _ratio := 1.0) -> Array:
	if not _src.has(name):
		return rests
	var n: int = _src[name].size()
	var total := frames(name)
	var f := clampf(frame * float(n - 1) / float(maxi(total - 1, 1)), 0.0, float(n - 1))
	var i0 := int(floor(f))
	var i1 := mini(i0 + 1, n - 1)
	var t := f - i0
	var a := _locals(name, i0)
	if t <= 0.0001 or i0 == i1:
		return a
	var b := _locals(name, i1)
	var out := []
	for k in a.size():
		var x: Transform3D = a[k]
		var y: Transform3D = b[k]
		var q := x.basis.get_rotation_quaternion().slerp(y.basis.get_rotation_quaternion(), t)
		var s := x.basis.get_scale().lerp(y.basis.get_scale(), t)
		out.append(Transform3D(Basis(q).scaled(s), x.origin.lerp(y.origin, t)))
	return out
