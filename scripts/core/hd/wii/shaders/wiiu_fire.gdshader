shader_type spatial;
// The fire ball of the Wii U game: its picture, always towards the camera, turning by 20 degrees in every step of the game.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;

void vertex() {
	float a = -floor(TIME * 60.0) * 0.349;
	VERTEX.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
}

void fragment() {
	vec4 c = texture(picture, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
