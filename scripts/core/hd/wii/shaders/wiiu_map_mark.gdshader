shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// The button in a level mark. Its colour says what the DS game thinks of the level.
#include "wiiu_map.gdshaderinc"
instance uniform vec4 colour = vec4(0.1, 0.1, 0.1, 1.0);
varying vec2 at;

void vertex() { at = VERTEX.xz / 24.0; }

void fragment() {
	float r = length(at);
	float g = mix(1.25, 0.45, smoothstep(0.1, 0.95, r)) + 0.35 * smoothstep(0.55, 0.0, length(at - vec2(-0.1, -0.25)));
	ALBEDO = to_engine(colour.rgb * g);
}
