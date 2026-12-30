shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://scripts/core/hd/render/shaders/hd_screen.gdshaderinc"
uniform sampler2D models : filter_linear, repeat_disable;
uniform sampler2D under : filter_nearest, repeat_disable;
// The models lie on clear black. At an edge the dot holds their colour times how much of it they cover, and that product then got the
// brightness curve of the screen. Used as a plain colour it gave every figure a rim (29 Dec; while the clear colour was white, a light one).
// So: take the curve off, divide by the cover, put the curve back.
vec3 off(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 on(vec3 c) { return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }
void fragment() {
	vec4 bg = texture(TEXTURE, UV);
	vec4 u = texture(under, UV);
	vec4 m = texture(models, UV);
	vec3 own = m.a > 0.004 ? on(clamp(off(m.rgb) / m.a, vec3(0.0), vec3(1.0))) : m.rgb;
	COLOR = vec4(lit(clamp(seen(bg.rgb) + (own - u.rgb) * (m.a * u.a), vec3(0.0), vec3(1.0)), vec3(0.0)), 1.0);      // only TEXTURE is read as light
}
