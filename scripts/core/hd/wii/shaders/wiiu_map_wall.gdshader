shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Cliffs below the land. UV: along the shore and down.
#include "wiiu_map.gdshaderinc"
uniform sampler2D wall : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 wide = vec2(40.0, 46.0);
uniform float deep = 46.0;
uniform float mist = 0.0;
uniform vec3 below = vec3(1.0);
varying vec3 n;

void vertex() { n = NORMAL; }

void fragment() {
	vec3 c = texture(wall, UV / wide).rgb;
	float down = UV.y / deep;
	c *= sunlight(normalize(n)) * mix(0.62, 1.0, smoothstep(0.0, 0.32, down)) * mix(1.0, 0.86, smoothstep(0.55, 1.0, down));
	c = mix(c, below, mist * smoothstep(0.25, 0.9, down));
	ALBEDO = to_engine(c);
}
