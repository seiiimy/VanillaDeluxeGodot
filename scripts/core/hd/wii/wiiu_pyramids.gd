extends RefCounted
## The desert of the DS game has pyramids behind it, that of the Wii U game broken statues and columns. The levels are those of the DS: so the
## dunes, the sky and the clouds of the Wii U scene stay, its statues go, and pyramids stand behind the dunes.

const STATUES := ["Kohaku1", "Stone1", "mt_hashira", "mt_lift_moaidon", "mt_dansou"]
## Where they stand in that scene: [x, y of the foot, z, height, turn in degrees]. The camera begins at x -3870 and goes along with the level.
const SMALL := [[-5500, -700, -11900, 1560, 24], [-3250, -700, -12300, 1340, 28], [-900, -700, -11900, 1500, 22], [1600, -700, -12300, 1320, 30], [3900, -700, -11900, 1560, 25], [6400, -700, -12300, 1380, 24], [8800, -700, -11900, 1500, 26]]
const LARGE := [[-1450, -900, -10900, 3000, 36], [6200, -900, -10900, 3000, 36]]
const CODE := "shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform vec3 lit : source_color = vec3(0.93, 0.58, 0.20);
uniform vec3 dark : source_color = vec3(0.64, 0.33, 0.08);       // the DS has its right side in the shade (2-5, report of 29 Dec)
uniform vec3 haze : source_color = vec3(0.98, 0.78, 0.42);
uniform float rows = 24.0;
uniform float far = 0.0;
float any_of(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 9371.7); }
void fragment() {
	vec2 p = vec2(UV.x * rows * 0.5, UV.y * rows);
	float row = floor(p.y);
	p.x += 0.5 * mod(row, 2.0) + 0.23 * any_of(vec2(row, 3.0));
	vec2 id = vec2(floor(p.x), row);
	vec2 in_stone = fract(p);
	vec2 soft = fwidth(p) * 1.2 + vec2(0.02, 0.04);
	float gap = min(smoothstep(0.0, soft.x + 0.03, min(in_stone.x, 1.0 - in_stone.x)), smoothstep(0.0, soft.y + 0.05, in_stone.y));
	gap = mix(1.0, gap, clamp(1.4 - 2.0 * fwidth(p.y), 0.0, 1.0));
	vec3 c = mix(dark, lit, COLOR.r) * (0.93 + 0.13 * any_of(id));
	c *= 0.94 + 0.12 * smoothstep(0.55, 0.95, in_stone.y);
	c *= mix(0.62, 1.0, gap);
	c = mix(c, haze, clamp(far + 0.55 * pow(1.0 - UV.y, 2.5), 0.0, 0.9));
	ALBEDO = c;
}"


## The parts of a scene with these materials are not drawn.
static func leave_out(view: MeshInstance3D, data: RefCounted, names: Array) -> void:
	var none := ShaderMaterial.new()
	none.shader = Shader.new()
	none.shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nvoid fragment() { discard; }"
	for i in mini(data.surfaces.size(), view.get_surface_override_material_count()):
		if data.materials[data.surfaces[i].material].name in names: view.set_surface_override_material(i, none)


## Hides the statues of the scene and gives it pyramids. view: its mesh, data: its model data, sky: [colour above, colour at the horizon] in place of its own
static func dress(port: Node, view: MeshInstance3D, data: RefCounted, large: bool, sky := []) -> void:
	leave_out(view, data, STATUES)
	if sky.size() == 2:
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled, fog_disabled;\nuniform vec3 above : source_color;\nuniform vec3 low : source_color;\nvoid fragment() { float y = 1.0 - SCREEN_UV.y; ALBEDO = mix(low, above, smoothstep(0.36, 0.78, y)); }"
		m.set_shader_parameter("above", sky[0]); m.set_shader_parameter("low", sky[1])
		for i in mini(data.surfaces.size(), view.get_surface_override_material_count()):
			if data.materials[data.surfaces[i].material].name == "mt_sky": view.set_surface_override_material(i, m)
	var shader := Shader.new()
	shader.code = CODE
	for p: Array in SMALL + (LARGE if large else []):
		var m := MeshInstance3D.new()
		m.mesh = _mesh()
		m.position = Vector3(p[0], p[1], p[2])
		m.rotation.y = -deg_to_rad(p[4])      # so its right side is the one in the shade
		m.scale = Vector3.ONE * float(p[3])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var own := ShaderMaterial.new()
		own.shader = shader
		own.set_shader_parameter("rows", 26.0 if p[3] > 1500 else 9.0)
		own.set_shader_parameter("far", 0.12 if p[3] > 1500 else 0.42)
		m.material_override = own
		port.add_child(m)


# One high, twice as wide. UV: along a side from its middle, and up. COLOR.r: how much light it gets
static func _mesh() -> ArrayMesh:
	var pos := PackedVector3Array(); var uv := PackedVector2Array(); var col := PackedColorArray()
	for k in 4:
		var turn := Basis(Vector3.UP, PI / 2.0 * k)
		var light: float = [1.0, 0.0, 0.3, 0.8][k]
		for v: Array in [[Vector3(-1, 0, 1), Vector2(-1, 0)], [Vector3(0, 1, 0), Vector2(0, 1)], [Vector3(1, 0, 1), Vector2(1, 0)]]:
			pos.append(turn * v[0]); uv.append(v[1]); col.append(Color(light, light, light))
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = pos; all[Mesh.ARRAY_TEX_UV] = uv; all[Mesh.ARRAY_COLOR] = col
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	return mesh
