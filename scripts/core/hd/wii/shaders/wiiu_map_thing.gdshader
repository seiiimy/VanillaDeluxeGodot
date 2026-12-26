shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Things out of the Wii U map with the light that is baked into them there. UV2: place in the baked pictures.
#include "wiiu_map.gdshaderinc"
uniform sampler2D picture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao : filter_linear, repeat_disable, hint_default_white;
uniform sampler2D lit : filter_linear, repeat_disable, hint_default_black;
uniform vec3 power = vec3(0.0);
uniform vec3 dark = vec3(0.0);
uniform float baked = 0.0;
uniform float cut = 0.0;
uniform float dim = 1.0;
uniform ivec2 wrap = ivec2(1);      // 0 stop at the edge, 1 repeat, 2 mirror
varying vec3 n;

void vertex() { n = normalize(mat3(MODEL_MATRIX) * NORMAL); }

float place(float x, int how) { return how == 2 ? 1.0 - abs(mod(x, 2.0) - 1.0) : how == 0 ? clamp(x, 0.004, 0.996) : x; }

void fragment() {
	vec4 a = textureGrad(picture, vec2(place(UV.x, wrap.x), place(UV.y, wrap.y)), dFdx(UV), dFdy(UV));
	if (a.a < cut) discard;
	float o = mix(1.0, texture(ao, UV2).r, baked);
	vec4 l = texture(lit, UV2) * baked;
	ALBEDO = to_engine(a.rgb * (sunlight(n) * mix(dark, vec3(1.0), o) + l.rgb * l.a * power) * dim);
}
