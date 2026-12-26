shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Level land with its paths. map: distance to the next path, place along it (as an angle), number of the path.
#include "wiiu_map.gdshaderinc"
uniform sampler2D top : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path : filter_linear_mipmap, repeat_enable;
uniform sampler2D line : filter_linear_mipmap, repeat_enable;
uniform sampler2D map : filter_linear, repeat_disable;
uniform sampler2D number : filter_nearest, repeat_disable;
uniform sampler2D state : filter_nearest, repeat_disable;
uniform sampler2D shade : filter_linear, repeat_disable;
uniform vec2 from;
uniform vec2 size;
uniform float wide = 150.0;
uniform float bright = 1.0;
uniform float closed = 0.25;
uniform vec3 edge = vec3(0.6, 1.0, 0.75);
uniform vec3 dark = vec3(0.35, 0.55, 0.5);
uniform float with_paths = 1.0;
varying vec3 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = (at.xz - from) / size;
	vec3 c = texture(top, at.xz / wide).rgb;
	vec4 m = textureLod(map, uv, 0.0);
	float d = m.r * 16.0;
	float dot_size = max(length(dFdx(at.xz)), length(dFdy(at.xz)));
	if (with_paths > 0.5 && d < 13.5) {
		float open = textureLod(state, vec2((textureLod(number, uv, 0.0).a * 255.0 + 0.5) / 64.0, 0.5), 0.0).r;
		vec2 p = vec2(atan(m.b * 2.0 - 1.0, m.g * 2.0 - 1.0) / 6.2831853, 0.875 + d * 0.0097);
		float lod = clamp(log2(dot_size * 2.8), 0.0, 3.0);
		vec4 t = textureLod(path, p, lod);
		float l = textureLod(line, p, lod).r;
		float a = t.a * (1.0 - smoothstep(11.5, 13.0, d));
		float rim = smoothstep(0.25, 0.6, l) * step(4.5, d);
		vec3 there = mix(t.rgb, mix(c, t.rgb, 0.5) * 0.8 + edge * 0.28, rim);
		c = mix(c, there, a * mix(mix(closed, 0.85, rim), 1.0, open));
	}
	c *= mix(dark, vec3(1.0), textureLod(shade, uv, 0.0).r);
	ALBEDO = to_engine(c * sunlight(vec3(0.0, 1.0, 0.0)) * bright);
}
