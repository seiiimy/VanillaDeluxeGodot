shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// What lies around the land. kind: 0 water, 1 sand that flows, 2 poison, 3 deep ice, 4 mist, 5 clouds, 6 lava. shore.g grows towards the land.
#include "wiiu_map.gdshaderinc"
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform sampler2D shore : filter_linear, repeat_disable;
uniform int kind = 0;
uniform vec3 deep = vec3(0.1, 0.1, 0.7);
uniform vec3 light = vec3(0.4, 0.5, 1.0);
uniform vec2 from;
uniform vec2 size;
varying vec3 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float bump(vec2 p) { return sin(p.x + sin(p.y * 0.7) * 1.3) * sin(p.y + sin(p.x * 0.6) * 1.1) * 0.5 + 0.5; }

void fragment() {
	vec2 p = at.xz;
	float land = texture(shore, (p - from) / size).g;
	vec3 c;
	float t = TIME;
	if (kind == 0 || kind == 2 || kind == 3) {
		vec2 sway = vec2(sin(p.y * 0.045 + t * 0.6), cos(p.x * 0.05 + t * 0.5)) * 3.0;
		vec3 a = texture(cells, (p + sway + vec2(t * 1.6, t * 0.7)) / 120.0).rgb;
		vec3 b = texture(cells, (p.yx * vec2(1.0, -1.0) - sway + vec2(-t * 1.1, t * 1.3)) / 170.0).rgb;
		float web = clamp((a.g + b.g) * 0.5 / 0.45, 0.0, 1.0);
		c = mix(deep, light, smoothstep(0.35, 0.95, web) * 0.75);
		c = mix(c, light, smoothstep(0.12, 0.55, land) * (kind == 0 ? 0.35 : 0.25));
		if (kind != 3) {
			float wave = sin(t * 0.9 + p.x * 0.05 + p.y * 0.04) * 0.016 + sin(p.x * 0.33 + p.y * 0.21 + t * 0.7) * 0.012;
			float foam = smoothstep(0.022, 0.0, abs(land + wave - 0.40)) * 0.6 + smoothstep(0.50, 0.54, land + wave * 1.4);
			c = mix(c, mix(vec3(1.0), light, kind == 2 ? 0.45 : 0.08), clamp(foam, 0.0, 1.0) * 0.92);
		}
	} else if (kind == 1) {
		float s = sin((p.y + sin(p.x * 0.02 + t * 0.15) * 14.0 + sin(p.x * 0.05) * 5.0 + t * 2.0) * 0.32) * 0.5 + 0.5;
		c = mix(deep, light, s * 0.7) * mix(1.0, 0.72, smoothstep(0.2, 0.6, land));
	} else if (kind == 4) {
		c = mix(deep, light, bump(p * 0.03 + t * 0.05) * 0.5);
	} else if (kind == 5) {
		c = mix(deep, light, bump(p * 0.035 + vec2(t * 0.04, 0.0)) * 0.6 + bump(p * 0.08 + 4.0) * 0.4);
	} else {
		vec2 sway = vec2(sin(p.y * 0.05 + t * 0.3), cos(p.x * 0.04 + t * 0.25)) * 5.0;
		float s = bump((p + sway) * 0.06 + vec2(t * 0.08, -t * 0.05)) * bump((p.yx - sway) * 0.043 - t * 0.04);
		c = mix(deep * 0.55, deep, smoothstep(0.02, 0.2, s));
		c = mix(c, light, smoothstep(0.25, 0.75, s));
		c = mix(c, vec3(1.0, 0.95, 0.6), smoothstep(0.38, 0.5, land));
	}
	ALBEDO = to_engine(c);
}
