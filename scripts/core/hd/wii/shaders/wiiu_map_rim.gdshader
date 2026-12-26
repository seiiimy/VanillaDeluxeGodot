shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// What hangs over the edge of the land: leaves of grass, snow, sand. COLOR.r: how bright.
#include "wiiu_map.gdshaderinc"
uniform sampler2D top : filter_linear_mipmap, repeat_enable;
uniform float wide = 150.0;
uniform vec3 bright = vec3(1.0);
uniform vec3 deep = vec3(0.55, 0.75, 0.62);
varying vec3 at;
varying vec3 n;

void vertex() {
	at = VERTEX;
	n = NORMAL;
}

void fragment() {
	vec3 c = texture(top, at.xz / wide).rgb;
	c *= mix(deep * COLOR.r, vec3(1.0), COLOR.r) * sunlight(normalize(n)) * bright;
	ALBEDO = to_engine(c);
}
