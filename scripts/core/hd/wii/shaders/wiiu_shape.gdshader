shader_type spatial;
// Fixed things out of the Wii U files between scenery whose light is painted in: a soft light from above on the left, as in those pictures.
render_mode unshaded, cull_disabled, shadows_disabled;
uniform ivec2 wrap = ivec2(1, 1);      // 0 stop at the edge, 1 repeat, 2 mirror
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

float at_edge(float v, int mode) {
	return mode == 0 ? clamp(v, 0.004, 0.996) : mode == 2 ? clamp(1.0 - abs(1.0 - mod(v, 2.0)), 0.004, 0.996) : v;
}

void fragment() {
	vec4 c = textureGrad(picture, vec2(at_edge(UV.x, wrap.x), at_edge(UV.y, wrap.y)), dFdx(UV), dFdy(UV));
	if (c.a < 0.5) discard;
	float light = clamp(dot(normalize(NORMAL), normalize(vec3(-0.42, 0.62, 0.66))), 0.0, 1.0);
	ALBEDO = c.rgb * (0.70 + 0.42 * light);
}
