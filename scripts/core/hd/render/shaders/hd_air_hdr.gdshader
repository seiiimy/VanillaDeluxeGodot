shader_type canvas_item;
// hd_air.gdshader for HDR: it cannot simply be added there, see hd_screen.gdshaderinc.
render_mode unshaded, blend_disabled;
#include "res://scripts/core/hd/render/shaders/hd_screen.gdshaderinc"
uniform sampler2D over : filter_linear, repeat_disable;
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec4 o = textureLod(over, SCREEN_UV, 0.0);
	COLOR = vec4(lit(seen(c) * (1.0 - o.a) + o.rgb, c), 1.0);
}
