extends RefCounted
## Materials of the distant views of the Wii U game. They still work like those of the Wii: up to eight steps that mix pictures,
## fixed colours and painted corner colours. Which step does what is written as plain text in the shader archive (.sharc)
## beside the model. This turns the steps into a shader of the engine.
##
## The light maps of the game are made while it runs and are not in the files: LIGHT stands in for them.

const HEAD := "shader_type spatial;\nrender_mode unshaded, shadows_disabled, fog_disabled, %s, %s;\n#include \"res://scripts/core/hd/wii/shaders/hd_char.gdshaderinc\"\n"
const LIGHT := "vec4(vec3(mix(0.62, 1.0, smoothstep(-0.6, 0.7, world_up))), 1.0)"
## The second map only adds light. Its size was measured against the running game: about the same over near and far ground.
const DARK := "vec4(0.13, 0.16, 0.15, 1.0)"
## Haze of the view, from the file beside the model (.baglenv): it takes only what the light maps light, not the sky and the clouds.
const HAZE := "\tfloat far = clamp((-VERTEX.z - air_from) / (air_to - air_from), 0.0, 1.0);\n\tprev.rgb = mix(prev.rgb, air.rgb, far * air.a);\n"
const KEYS := ["chan_", "tex_", "tev_", "stage", "swap_table"]


## Archive -> {program: {name: value}}. The names and values are strings, one after the other.
static func programs(d: PackedByteArray, wanted: Array) -> Dictionary:
	var out := {}
	var end := d.size()
	var words: Array[String] = []
	var from := -1
	var i := 32
	while i < end:                          # the text of the shaders themselves begins with a line of strokes
		var c := d[i]
		if c >= 32 and c < 127:
			if from < 0: from = i
		else:
			if from >= 0 and c == 0:
				var w := d.slice(from, i).get_string_from_ascii()
				if w.begins_with("//--"): break
				words.append(w)
			elif from >= 0 and i - from > 200: break
			from = -1
		i += 1
	var now := {}
	for k in words.size() - 1:
		var w := words[k]
		if w in wanted:
			now = {}
			out[w] = now
		elif KEYS.any(func(p: String) -> bool: return w.begins_with(p)) and not (now.has(w) and w.begins_with("tex_map") and not words[k + 1].begins_with("_a")):
			if not now.has(w) or w.begins_with("tex_map"): now[w] = words[k + 1]
	return out


## The numbers of a material are kept out of the code: the graphics card needs about a second for every new code, and most parts of a
## view differ only in their numbers.
static func _vec(v: Array, own: Array) -> String:
	own.append(Vector4(v[0], v[1], v[2], v[3]))
	return "k%d" % (own.size() - 1)


## One argument of a step: tex.rgb, reg0.aaa, konst_color.rgb, zero.rgb ..
static func _arg(s: String, colour: bool) -> String:
	s = s.replace("half_rgb", "vec3(0.5)")
	if s.begins_with("zero"): return "vec3(0.0)" if colour else "0.0"
	if s.begins_with("one"): return "vec3(1.0)" if colour else "1.0"
	if s.begins_with("konst_color"): return "kc"
	if s.begins_with("konst_alpha"): return "ka"
	return s


static func _konst(s: String, p: Dictionary, colour: bool, own: Array) -> String:
	if s.begins_with("konst_"):             # an eighth: konst_4_8.rgb
		var part := float(s.get_slice("_", 1)) / 8.0
		return _vec([part, part, part, part], own) + (".rgb" if colour else ".a")
	return "%s.%s" % [_vec(p.get(s.get_slice(".", 0), [1.0, 1.0, 1.0, 1.0]), own), s.get_slice(".", 1)]


static func _step(kind: String, n: int, o: Dictionary) -> String:
	var colour := kind == "color"
	var g := func(what: String) -> String: return o.get("stage_%s%d_%s" % [kind, n, what], "")
	var a := {}
	for k in ["a", "b", "c", "d"]: a[k] = _arg(g.call(k), colour)
	var one := "vec3(1.0)" if colour else "1.0"
	var mixed := "((%s - %s) * %s + %s * %s)" % [one, a.c, a.a, a.c, a.b]
	var sum := "(%s %s %s)" % [a.d, "-" if g.call("op") == "op_sub" else "+", mixed]
	var bias: String = g.call("bias")
	if "add_half" in bias: sum = "(%s + 0.5)" % sum
	elif "sub_half" in bias: sum = "(%s - 0.5)" % sum
	sum = "%s * %s" % [sum, {"scale_2": "2.0", "scale_4": "4.0", "divide_2": "0.5"}.get(g.call("scale"), "1.0")]
	return "clamp(%s, 0.0, 1.0)" % sum


## o: names and values of the program. m: the material of bfres.gd with "params". Returns {shader, samplers: name -> texture number, numbers: k0, k1 ..}
static func build(o: Dictionary, m: Dictionary) -> Dictionary:
	var p: Dictionary = m.get("params", {})
	var code := HEAD % ["blend_mix", ["cull_disabled", "cull_front", "cull_back", "cull_disabled"][m.cull]]
	var samplers := {}
	var own := []
	var body := ""
	var count := int(o.get("tev_stage_num", "0"))
	if count < 1: return {}
	body += "\tvec4 prev = vec4(0.0), reg0 = %s, reg1 = %s, reg2 = %s;\n" % [_vec(p.get("tev_color0", [0.0, 0.0, 0.0, 0.0]), own), _vec(p.get("tev_color1", [0.0, 0.0, 0.0, 0.0]), own), _vec(p.get("tev_color2", [0.0, 0.0, 0.0, 0.0]), own)]
	body += "\tvec4 tex, ras; vec3 kc; float ka;\n"
	var corner := []
	for ch in 2:
		var flat: String = _vec(p.get("mat_color%d" % ch, [1.0, 1.0, 1.0, 1.0]), own)
		var rgb: String = "in_col.rgb" if String(o.get("chan_ctrl%d_color" % ch, "")).begins_with("vtx") else flat + ".rgb"
		var alpha: String = "in_col.a" if String(o.get("chan_ctrl%d_alpha" % ch, "")).begins_with("vtx") else flat + ".a"
		corner.append("vec4(%s, %s)" % [rgb, alpha])
	for n in count:
		var ras: String = o.get("stage%d_ras_order" % n, "")
		body += "\tras = %s;\n" % (corner[0] if ras.begins_with("color0") else corner[1] if ras.begins_with("color1") else "vec4(1.0)")
		var map := int(String(o.get("stage%d_tex_map_order" % n, "tex_map0")).trim_prefix("tex_map"))
		var at := int(String(o.get("stage%d_tex_coord_order" % n, "tex_coord0")).trim_prefix("tex_coord"))
		var slot := int(String(o.get("tex_map%d" % map, "_a%d" % map)).trim_prefix("_a"))
		var name: String = m.textures[slot].name if slot < m.textures.size() else ""
		if name.begins_with("lm_"): body += "\ttex = %s;\n" % (LIGHT if name.begins_with("lm_01") else DARK)
		elif name == "": body += "\ttex = vec4(1.0);\n"
		else:
			samplers["t%d" % slot] = slot
			var wrap: Array = m.textures[slot].wrap
			body += "\ttex = hd_tex(t%d, %s, ivec2(%d, %d));\n" % [slot, _place(o, p, at, own), wrap[0], wrap[1]]
		var swap: String = o.get("swap_table" + str(o.get("stage%d_tex_map_swap" % n, "0")), "rgba")
		if swap != "rgba" and swap.length() == 4: body += "\ttex = tex.%s;\n" % swap
		body += "\tkc = %s; ka = %s;\n" % [_konst(o.get("stage_color%d_konst" % n, "konst_8_8.rgb"), p, true, own), _konst(o.get("stage_alpha%d_konst" % n, "konst_8_8.a"), p, false, own)]
		var to_c: String = o.get("stage_color%d_out_reg" % n, "prev"); var to_a: String = o.get("stage_alpha%d_out_reg" % n, "prev")
		body += "\t{ vec3 c = %s; float a = %s; %s.rgb = c; %s.a = a; }\n" % [_step("color", n, o), _step("alpha", n, o), to_c, to_a]
	for s: String in samplers: code += "uniform sampler2D %s : filter_linear_mipmap_anisotropic, repeat_enable;\n" % s
	code += "uniform int hd_hidden = -1;\nuniform float hd_off = 0.0;\nvarying vec4 in_col;\nvarying vec2 uv0;\nvarying vec2 uv1;\nvarying float world_up;\n"
	code += "void vertex() {\n\tin_col = COLOR;\n\tuv0 = HD_UV0;\n\tuv1 = HD_UV1;\n\thd_skin(CUSTOM0, CUSTOM1, hd_hidden, VERTEX, NORMAL);\n\tworld_up = NORMAL.y;\n\tif (hd_off > 0.5) VERTEX = vec3(0.0);\n}\n"
	if m.cutout: body += "\tif (prev.a < %s.x) discard;\n" % _vec([m.alpha_ref, 0.0, 0.0, 0.0], own)
	for i in own.size(): code += "uniform vec4 k%d;\n" % i
	var lit := body.contains(LIGHT) or body.contains(DARK)
	if lit: code += "uniform vec4 air = vec4(0.0);\nuniform float air_from = 0.0;\nuniform float air_to = 1.0;\n"
	code += "void fragment() {\n" + body
	if lit: code += HAZE
	code += "\tALBEDO = hd_linear(prev.rgb);\n"
	if m.soft: code += "\tALPHA = prev.a;\n"
	return {"shader": code + "}\n", "samplers": samplers, "numbers": own}


static func _place(o: Dictionary, p: Dictionary, n: int, own: Array) -> String:
	var uv := "uv1" if o.get("tex_coord%d_src_param" % n, "src_tex0") == "src_tex1" else "uv0"
	var name: String = o.get("tex_coord%d_mtx" % n, "")
	if not p.has(name): return uv
	var r := preload("tev.gd").layer_matrix(p[name].scale, p[name].turn, p[name].move, p[name].mode)
	return "vec2(dot(vec3(%s, 1.0), %s.xyz), dot(vec3(%s, 1.0), %s.xyz))" % [uv, _vec([r[0].x, r[0].y, r[0].z, 0.0], own), uv, _vec([r[1].x, r[1].y, r[1].z, 0.0], own)]


static var _shaders := {}               # code -> Shader

## Gives a finished model (bare) the materials of its archive. all: from programs()
## air: from haze(), {} for none
static func dress(model: RefCounted, all: Dictionary, air := {}) -> void:
	for i in model.data.surfaces.size():
		var s: Dictionary = model.data.surfaces[i]
		var m: Dictionary = model.data.materials[s.material]
		var made := build(all.get(m.get("program", m.name), {}), m)
		var mat: ShaderMaterial = model.materials[i]
		if made.is_empty():                 # as painted, without light
			model.own_material(i).set_shader_parameter("hd_glow", 1.0)
			continue
		var code: String = made.shader
		for k in 2:
			var at: int = s.uv_set.find(k)
			code = code.replace("HD_UV%d" % k, ["vec2(0.0)", "UV", "UV2", "CUSTOM2.xy", "CUSTOM2.zw"][mini(at + 1, 4)])
		if not _shaders.has(code):
			_shaders[code] = Shader.new()
			_shaders[code].code = code
		mat.shader = _shaders[code]
		for k in made.numbers.size(): mat.set_shader_parameter("k%d" % k, made.numbers[k])
		if not air.is_empty() and code.contains("uniform vec4 air"):
			mat.set_shader_parameter("air", air.colour)
			mat.set_shader_parameter("air_from", air.from)
			mat.set_shader_parameter("air_to", air.to)
		for t: String in made.samplers:
			mat.set_shader_parameter(t, model.texture(m.textures[made.samplers[t]].name))


## The haze in a .baglenv: one list of settings after the other, each [length, kind, name as a number, value], numbers the other way
## round than in the rest of the game. The last one that is switched on counts. {} when there is none.
static func haze(d: PackedByteArray) -> Dictionary:
	var out := {}
	var now := {}
	var i := 48
	while i + 12 <= d.size():
		var size := d.decode_u32(i)
		var kind := d.decode_u32(i + 4)
		var name := d.decode_u32(i + 8)
		if size == 13 and kind == 0 and name == 0xf3a0c832: now = {"on": d[i + 12] != 0}
		elif size == 16 and kind == 1 and name == 0x5eb87a8b: now.from = d.decode_float(i + 12)
		elif size == 16 and kind == 1 and name == 0x38b17551: now.to = d.decode_float(i + 12)
		elif size == 28 and kind == 6 and name == 0xa79767ed:
			now.colour = Vector4(d.decode_float(i + 12), d.decode_float(i + 16), d.decode_float(i + 20), 1.0)
			if now.get("on", false) and now.has("from") and now.has("to") and now.to > now.from: out = now
		else:
			i += 1
			continue
		i += size
	return out
