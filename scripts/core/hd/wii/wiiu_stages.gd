extends RefCounted
## Materials of the distant views of the Wii U game. They still work like those of the Wii: up to eight steps that mix pictures,
## fixed colours and painted corner colours. Which step does what is written as plain text in the shader archive (.sharc)
## beside the model. This turns the steps into a shader of the engine.
##
## The light maps of the game are made while it runs and are not in the files: LIGHT stands in for them.

## The clothes of the brothers, with every suit: in the player's own colours, see OwnColours. His face, eyes and hair are no clothes.
static func is_cloth(material: String) -> bool:
	return material == "mat_P" or material.begins_with("mat_player") and not ["eye", "face", "hair"].any(func(w: String) -> bool: return material.contains(w))

## The head of the acorn suit is one piece: its cap is in the same picture as the face. Only its strong red is cloth, not the shade in
## the ear and beside the hair.
const ACORN_CAP := "\ttex.rgb = mix(tex.rgb, hd_dress(tex.rgb), smoothstep(0.78, 0.88, 1.0 - min(tex.g, tex.b) / max(tex.r, 0.02)));\n"
static func _is_acorn(m: Dictionary) -> bool:
	return m.name == "mat_player_face" and m.textures.any(func(t: Variant) -> bool: return String(t.name if t is Dictionary else t).begins_with("player_mhead"))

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
	code += "void vertex() {\n\tin_col = COLOR;\n\tuv0 = HD_UV0;\n\tuv1 = HD_UV1;\n\thd_skin(CUSTOM0, CUSTOM1, hd_hidden, VERTEX, NORMAL);\n\tworld_up = NORMAL.y;\n\tif (hd_off > 0.5) VERTEX = vec3(0.0);\n\tPOSITION = row_place(PROJECTION_MATRIX, VIEW_MATRIX, MODELVIEW_MATRIX * vec4(VERTEX, 1.0), IN_SHADOW_PASS);\n}\n"
	if m.cutout: body += "\tif (prev.a < %s.x) discard;\n" % _vec([m.alpha_ref, 0.0, 0.0, 0.0], own)
	for i in own.size(): code += "uniform vec4 k%d;\n" % i
	var lit := body.contains(LIGHT) or body.contains(DARK)
	if lit: code += "uniform vec4 air = vec4(0.0);\nuniform float air_from = 0.0;\nuniform float air_to = 1.0;\n"
	code += "void fragment() {\n" + body
	if lit: code += HAZE
	# The old renderer (OpenGL) writes the colours of a picture inside the picture as they are: made linear they came out nearly black
	code += "\tALBEDO = prev.rgb;\n" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "\tALBEDO = hd_linear(prev.rgb);\n"
	if m.soft: code += "\tALPHA = prev.a;\n"
	return {"shader": code + "}\n", "samplers": samplers, "numbers": own}


# ---------------------------------------------------------------- figures

## Figures are drawn with the same steps, and their light maps are known: the game makes them from its light settings (env_pack: p_ for
## players, e_ enemies, b_ bosses, i_ items, mo_ objects of the level, lm_default). The first one is a single light that goes half around
## (Half-Lambert, squared: measured against pictures of the game) and has a reddish shade, the second one the gloss: a narrow light and a rim. Read there: directions, colours, 8th power.
## letter: [to the light, to the gloss]
const FIGURE_LIGHT := {"p": [Vector3(0.25, 0.5, 1.0), Vector3(0.5, 0.5, 1.0)], "i": [Vector3(0.25, 0.5, 1.0), Vector3(0.5, 0.5, 1.0)],
	"e": [Vector3(-0.25, 0.5, 1.0), Vector3(-0.5, 0.5, 1.0)], "b": [Vector3(-0.25, 0.5, 1.0), Vector3(-0.5, 0.5, 1.0)], "mo": [Vector3(-0.25, 0.5, 1.0), Vector3(-0.5, 0.5, 1.0)]}
const FIGURE_MAPS := """
vec3 hd_seen(vec3 n) { return vec3(n.xy, sqrt(max(1.0 - dot(n.xy, n.xy), 0.0))); }      // the map is a ball seen from the front
vec4 hd_map_1(vec3 n, vec3 to) { float half_way = clamp(dot(n, to) * 0.5 + 0.5, 0.0, 1.0); return vec4(mix(vec3(0.375, 0.25, 0.25), vec3(1.0), half_way * half_way), 1.0); }
vec4 hd_map_2(vec3 n, vec3 to) { return vec4(vec3(0.0625 * pow(max(dot(n, to), 0.0), 8.0) + 0.25 * pow(1.0 - n.z, 2.0) * 0.75), 1.0); }
"""

static func has_steps(m: Dictionary) -> bool:
	return int(m.get("steps", {}).get("tev_stage_num", "0")) > 0 and m.textures.any(func(t: Dictionary) -> bool: return t.name.begins_with("lm_0"))


## m: a material of bfres.gd with "steps", its program. The same answer as Gx2Material.build().
static func figure(m: Dictionary) -> Dictionary:
	var o: Dictionary = m.steps
	var p: Dictionary = m.get("params", {})
	var code: String = "shader_type spatial;\nrender_mode %s, blend_mix, depth_draw_opaque, ambient_light_disabled, specular_disabled;\n" % ["cull_disabled", "cull_front", "cull_back", "cull_disabled"][m.cull]
	code += "#include \"res://scripts/core/hd/wii/shaders/hd_char.gdshaderinc\"\n"
	code += "global uniform float hd_rays;\n" + FIGURE_MAPS
	var samplers := {}
	var own := []
	var body := "\tvec4 prev = vec4(0.0), reg0 = %s, reg1 = %s, reg2 = %s;\n" % [_vec(p.get("tev_color0", [1.0, 1.0, 1.0, 1.0]), own), _vec(p.get("tev_color1", [0.0, 0.0, 0.0, 0.0]), own), _vec(p.get("tev_color2", [0.0, 0.0, 0.0, 0.0]), own)]
	body += "\tvec4 tex, ras, seen = vec4(1.0); vec3 kc; float ka;\n\tvec3 ball = hd_seen(normalize(NORMAL));\n"
	var corner := []
	for ch in 2:
		var flat: String = _vec(p.get("mat_color%d" % ch, [1.0, 1.0, 1.0, 1.0]), own)
		var rgb: String = "in_col.rgb" if String(o.get("chan_ctrl%d_color" % ch, "")).begins_with("vtx") else flat + ".rgb"
		var alpha: String = "in_col.a" if String(o.get("chan_ctrl%d_alpha" % ch, "")).begins_with("vtx") else flat + ".a"
		corner.append("vec4(%s, %s)" % [rgb, alpha])
	var main := -1                          # the picture that can be exchanged: faces, colours of a suit
	for i in m.textures.size():
		if main < 0 and m.textures[i].role == "color" and not m.textures[i].name.begins_with("lm_"): main = i
	var count := int(o.tev_stage_num)
	for n in count:
		var ras: String = o.get("stage%d_ras_order" % n, "")
		body += "\tras = %s;\n" % (corner[0] if ras.begins_with("color0") else corner[1] if ras.begins_with("color1") else "vec4(1.0)")
		var map := int(String(o.get("stage%d_tex_map_order" % n, "tex_map0")).trim_prefix("tex_map"))
		var at := int(String(o.get("stage%d_tex_coord_order" % n, "tex_coord0")).trim_prefix("tex_coord"))
		var slot := int(String(o.get("tex_map%d" % map, "_a%d" % map)).trim_prefix("_a"))
		var name: String = m.textures[slot].name if slot < m.textures.size() else ""
		if name.begins_with("lm_0"):
			var to: Array = FIGURE_LIGHT.get(name.substr(5), FIGURE_LIGHT.mo)
			var second := name.begins_with("lm_02")
			var d: Vector3 = to[1 if second else 0].normalized()
			body += "\ttex = hd_map_%d(ball, (VIEW_MATRIX * vec4(%f, %f, %f, 0.0)).xyz);\n" % [2 if second else 1, d.x, d.y, d.z]
		elif name == "": body += "\ttex = vec4(1.0);\n"
		elif o.get("tex_coord%d_src_param" % at, "") == "src_nrm":      # a picture of what is mirrored, laid on the ball
			samplers["t_%d" % slot] = slot
			body += "\ttex = texture(t_%d, vec2(ball.x, -ball.y) * 0.5 + 0.5);\n" % slot
		else:
			var called := "t_color" if slot == main else "t_%d" % slot
			samplers[called] = slot
			var wrap: Array = m.textures[slot].wrap
			body += "\ttex = hd_tex(%s, %s, ivec2(%d, %d));\n" % [called, _place(o, p, at, own), wrap[0], wrap[1]]
			if slot == main:
				body += "\tseen = tex;\n" + ("\ttex.rgb = hd_dress(tex.rgb);\n" if is_cloth(String(m.name)) else ACORN_CAP if _is_acorn(m) else "") + "\ttex.rgb *= hd_tint.rgb;\n"
		var swap: String = o.get("swap_table" + str(o.get("stage%d_tex_map_swap" % n, "0")), "rgba")
		if swap != "rgba" and swap.length() == 4: body += "\ttex = tex.%s;\n" % swap
		body += "\tkc = %s; ka = %s;\n" % [_konst(o.get("stage_color%d_konst" % n, "konst_8_8.rgb"), p, true, own), _konst(o.get("stage_alpha%d_konst" % n, "konst_8_8.a"), p, false, own)]
		var to_c: String = o.get("stage_color%d_out_reg" % n, "prev"); var to_a: String = o.get("stage_alpha%d_out_reg" % n, "prev")
		body += "\t{ vec3 c = %s; float a = %s; %s.rgb = c; %s.a = a; }\n" % [_step("color", n, o), _step("alpha", n, o), to_c, to_a]
	# Most solid figures leave the alpha empty at the end: then the one of the picture says where the holes are.
	var last := "stage_alpha%d_" % (count - 1)
	var empty: bool = ["a", "b", "c", "d"].all(func(k: String) -> bool: return String(o.get(last + k, "zero.a")).begins_with("zero"))
	var alpha := "seen.a" if empty else "prev.a"
	for s: String in samplers: code += "uniform sampler2D %s : filter_linear_mipmap_anisotropic, repeat_enable;\n" % s
	code += "uniform int hd_hidden = -1;\nuniform float hd_off = 0.0;\nvarying vec4 in_col;\nvarying vec2 uv0;\nvarying vec2 uv1;\n"
	code += "void vertex() {\n\tin_col = COLOR;\n\tuv0 = HD_UV0;\n\tuv1 = HD_UV1;\n\thd_skin(CUSTOM0, CUSTOM1, hd_hidden, VERTEX, NORMAL);\n\tif (hd_off > 0.5) VERTEX = vec3(0.0);\n\tPOSITION = row_place(PROJECTION_MATRIX, VIEW_MATRIX, MODELVIEW_MATRIX * vec4(VERTEX, 1.0), IN_SHADOW_PASS);\n}\n"
	var values := {"hd_crisp": 0.6}
	for i in own.size():
		code += "uniform vec4 k%d;\n" % i
		values["k%d" % i] = own[i]
	if m.cutout: body += "\tif (%s < %f) discard;\n" % [alpha, m.alpha_ref]
	code += "void fragment() {\n" + body
	if not body.contains("tex.rgb *= hd_tint.rgb"): code += "\tprev.rgb *= hd_tint.rgb;\n"      # its colour does not come from a picture: a coin
	code += "\tprev.rgb = hd_star_paint(mix(prev.rgb, hd_flash.rgb, hd_flash.a), NORMAL);\n"
	# This is the finished colour. Rays know it by the name of this value and leave it nearly as it is, see OWN_LIGHT in rtx_trace.glsl.
	code += "\tALBEDO = vec3(0.0); ROUGHNESS = 1.0; SPECULAR = 0.0;\n\tEMISSION = hd_linear(prev.rgb) * mix(1.0, 0.98, hd_rays);\n"
	if m.soft: code += "\tALPHA = clamp(%s, 0.0, 1.0) * (1.0 + hd_m.w);\n" % alpha
	else: code += "\tif (hd_faded(FRAGCOORD.xy)) discard;\n"
	return {"shader": code + "}\n", "uniforms": values, "samplers": samplers, "sets": [0], "lit": true, "soft": m.soft}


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
