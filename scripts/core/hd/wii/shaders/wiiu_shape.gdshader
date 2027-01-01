shader_type spatial;
// Fixed things out of the Wii U files between scenery whose light is painted in: a soft light from above on the left, as in those pictures.
render_mode unshaded, cull_disabled, shadows_disabled;
uniform ivec2 wrap = ivec2(1, 1);      // 0 stop at the edge, 1 repeat, 2 mirror
uniform sampler2D picture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 cloth = vec4(0.0);         // a flag: what lies under the picture on it, a = 1
uniform vec4 glow : source_color = vec4(0.0);  // turns into this colour, as much as a says
uniform bool cut = false;               // has holes where the picture has
uniform float wave = 0.0;               // and how far it blows, its pole is x = 0

void vertex() {
	if (wave > 0.0) VERTEX.z += sin(TIME * 5.0 + VERTEX.x * 0.20) * wave * clamp(-VERTEX.x / 30.0, 0.0, 1.0);
}

float at_edge(float v, int mode) {
	return mode == 0 ? clamp(v, 0.004, 0.996) : mode == 2 ? clamp(1.0 - abs(1.0 - mod(v, 2.0)), 0.004, 0.996) : v;
}

void fragment() {
	vec4 c = textureGrad(picture, vec2(at_edge(UV.x, wrap.x), at_edge(UV.y, wrap.y)), dFdx(UV), dFdy(UV));
	if (cloth.a > 0.5) c = vec4(mix(cloth.rgb, c.rgb, c.a), 1.0);
	if (cut && c.a < 0.5) discard;
	c.rgb = mix(c.rgb, glow.rgb * (0.35 + 0.9 * max(c.r, max(c.g, c.b))), glow.a);
	float light = clamp(dot(normalize(NORMAL), normalize(vec3(-0.42, 0.62, 0.66))), 0.0, 1.0);
	ALBEDO = c.rgb * (0.70 + 0.42 * light);
}
