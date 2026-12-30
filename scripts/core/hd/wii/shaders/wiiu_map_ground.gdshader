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
uniform sampler2D kinds : filter_nearest, repeat_disable;      // of each path: colour, and what it is made of: 0 plain, 0.5 boards, 1 stones
uniform sampler2D shade : filter_linear, repeat_disable;
uniform vec2 from;
uniform vec2 size;
uniform float wide = 150.0;
uniform vec3 bright = vec3(1.0);
uniform vec3 way = vec3(1.0);          // the same for the paths
uniform float mirror = 0.0;
uniform float rows = 1.0;              // so much of the picture is used, from its top on: the sand is pale there and orange below
uniform float closed = 0.25;
uniform vec3 edge = vec3(0.6, 1.0, 0.75);
uniform vec3 dark = vec3(0.35, 0.55, 0.5);
uniform float with_paths = 1.0;
uniform float tiles = 0.0;             // the paths on clouds are rows of coloured tiles
varying vec3 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float luck(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// Boards lie across a path, each a little different. rgb, a: is there one?
vec4 boards(vec3 colour, float along, float d, float soft) {
	float n = along * 8.0;
	float own = luck(vec2(floor(n), 3.0));
	float f = fract(n);
	float on = smoothstep(0.06 - soft, 0.10 + soft, f) * smoothstep(0.97 + soft, 0.93 - soft, f) * smoothstep(8.4 + own * 1.6 + 0.4, 8.4 + own * 1.6 - 0.4, d);
	return vec4(colour * (0.86 + 0.30 * own) * mix(1.22, 0.84, f), on);
}

// Round stones of different size, close together
vec4 stones(vec3 colour, vec2 p, float d) {
	p /= 5.2;
	float first = 9.0; float second = 9.0; float own = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 c = floor(p) + vec2(float(x), float(y));
		float r = length(c + 0.5 + 0.62 * (vec2(luck(c), luck(c + 7.3)) - 0.5) - p);
		if (r < first) { second = first; first = r; own = luck(c + 2.1); } else second = min(second, r);
	}
	float gap = smoothstep(0.05, 0.22, second - first);
	return vec4(colour * (0.78 + 0.5 * own) * mix(0.42, 1.12 - 0.35 * first, gap), smoothstep(9.2, 8.4, d + own * 0.8));
}

void fragment() {
	vec2 uv = (at.xz - from) / size;
	vec2 on_top = at.xz / wide;
	vec2 turned = (1.0 - abs(mod(on_top, 2.0) - 1.0)) * 0.99 + 0.005;
	vec3 c = rows < 1.0 ? textureGrad(top, turned * vec2(1.0, rows), dFdx(on_top) * vec2(1.0, rows), dFdy(on_top) * vec2(1.0, rows)).rgb * bright : textureGrad(top, mirror > 0.5 ? (1.0 - abs(mod(on_top, 2.0) - 1.0)) * 0.99 + 0.005 : on_top, dFdx(on_top), dFdy(on_top)).rgb * bright;
	vec4 m = textureLod(map, uv, 0.0);
	float d = m.r * 16.0;
	float dot_size = max(length(dFdx(at.xz)), length(dFdy(at.xz)));
	if (with_paths > 0.5 && d < 13.5) {
		float open = textureLod(state, vec2((textureLod(number, uv, 0.0).a * 255.0 + 0.5) / 64.0, 0.5), 0.0).r;
		vec2 p = vec2(atan(m.b * 2.0 - 1.0, m.g * 2.0 - 1.0) / 6.2831853, 0.875 + d * 0.0097);
		float lod = clamp(log2(dot_size * 2.8), 0.0, 3.0);
		if (tiles > 0.5) {
			float step_at = fract(p.x * 7.0);
			vec3 colour = textureLod(path, vec2(0.5, (floor(p.x * 7.0) + 0.5) / 14.0), 0.0).rgb * way;
			float on = smoothstep(0.08, 0.13, step_at) * smoothstep(0.92, 0.87, step_at) * smoothstep(8.2, 7.6, d);
			c = mix(c, mix(mix(colour, vec3(0.75), 0.55), colour, open), on * mix(0.6, 1.0, open));
		} else {
		vec4 t = textureLod(path, p, lod);
		vec4 inside = textureLod(path, vec2(at.x / 46.0, 0.845 + 0.06 * abs(fract(at.z / 13.0) * 2.0 - 1.0)), lod);      // in the middle the place along a path is not steady
		t = mix(t, inside, smoothstep(5.0, 2.5, d));
		t.rgb *= way;
		float l = textureLod(line, p, lod).r;
		float a = t.a * (1.0 - smoothstep(11.5, 13.0, d));
		float rim = smoothstep(0.25, 0.6, l) * step(4.5, d);
		vec3 there = mix(t.rgb, mix(c, t.rgb, 0.5) * 0.8 + edge * way * 0.28, rim);
		vec4 made = textureLod(kinds, vec2((textureLod(number, uv, 0.0).a * 255.0 + 0.5) / 64.0, 0.5), 0.0);
		if (made.a > 0.25) {
			vec4 b = made.a > 0.75 ? stones(made.rgb, at.xz, d) : boards(made.rgb, p.x, d, clamp(dot_size * 0.12, 0.0, 0.05));
			c = mix(c, c * 0.62, smoothstep(12.0, 8.0, d) * 0.6);          // they lie in the ground
			c = mix(c, b.rgb, b.a * mix(max(closed, 0.45), 1.0, open));
		} else c = mix(c, there, a * mix(mix(closed, 0.85, rim), 1.0, open));
		}
	}
	c *= mix(dark, vec3(1.0), textureLod(shade, uv, 0.0).r);
	ALBEDO = to_engine(c * sunlight(vec3(0.0, 1.0, 0.0)));
}
