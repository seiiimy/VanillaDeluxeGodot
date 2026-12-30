// The DS game's own 3D models, drawn with modern light. Shared by hd_piece_solid, _cut and _soft.
// Positions: CUSTOM0 = one step ago. now_place and last_place move both into the level, now_place.w = moment 0..1.
#include "hd_character_light.gdshaderinc"
#include "res://scripts/core/hd/render/shaders/hd_row.gdshaderinc"
instance uniform vec4 now_place : instance_index(0) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 last_place : instance_index(1) = vec4(0.0);
instance uniform vec4 star_low : instance_index(2) = vec4(0.0);       // Super Star: colours from dark to light, a = 1 while he has one
instance uniform vec4 star_mid : instance_index(3) = vec4(0.0);
instance uniform vec4 star_high : instance_index(4) = vec4(0.0);

uniform sampler2D picture : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 wrap = vec4(0.0);        // x y: 0 stop at the edge, 1 repeat, 2 mirror. z: 1 = has a picture
uniform vec4 flash = vec4(0.0);       // the game colours what was hit (Bosses, a Bob-omb before it blows up). a = how much
uniform float lit = 1.0;              // 0: the game chose the final colour itself (effects)
uniform float soft = 0.0;             // 1: a Toad of core/coop/coop_toad.cpp. In place of a place in a picture his corners have their shadow, 0..255 / 16
uniform float air = 0.0;              // 1: smoke, dust and sparks. They are always smooth, square dots do not belong into the air of a 3D picture
uniform float sand = 0.0;             // 1: quicksand in the red earth of the Wii U style, see HdPieces.SAND
uniform float rough = 0.62;
global uniform float hd_dots;         // 1: pictures of the DS keep their square dots (CoreOptions.dots)
uniform float shine = 0.06;           // little, or the sky colours the clean reds and blues

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

float wrap_one(float x, float how, float edge) {
	if (how < 0.5) return clamp(x, edge, 1.0 - edge);
	if (how < 1.5) return x;
	return clamp(1.0 - abs(1.0 - mod(x, 2.0)), edge, 1.0 - edge);
}

// The dots of the DS as they are: each one a clean square, its edges one dot of the screen wide, so nothing crawls when it moves.
vec2 sharp_dots(vec2 uv, vec2 size, vec2 dx, vec2 dy) {
	vec2 p = uv * size, wide = max(abs(dx * size) + abs(dy * size), vec2(0.0001));
	vec2 seam = floor(p + 0.5);
	return (seam + clamp((p - seam) / wide, vec2(-0.5), vec2(0.5))) / size;
}

// The pictures of the DS are small. Shown larger they get smooth curves between their dots, and where two colours meet a clean edge as wide
// as one dot of the screen, like hd_tex in ../../wii/shaders/hd_char.gdshaderinc: soft shading stays soft, lines and spots stay sharp.
vec4 smooth_picture(vec2 uv) {
	vec2 size = vec2(textureSize(picture, 0));
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	vec2 rim = 0.5 / size;
	float texels = max(length(dx * size), length(dy * size));      // dots of the picture per dot of the screen
	vec4 plain = textureGrad(picture, vec2(wrap_one(uv.x, wrap.x, rim.x), wrap_one(uv.y, wrap.y, rim.y)), dx, dy);
	float big = clamp((1.0 - texels) * 2.0, 0.0, 1.0);
	if (big <= 0.0) return plain;
	if (hd_dots > 0.5 && air < 0.5) {
		vec2 q = sharp_dots(uv, size, dx, dy);
		return mix(plain, textureLod(picture, vec2(wrap_one(q.x, wrap.x, rim.x), wrap_one(q.y, wrap.y, rim.y)), 0.0), big);
	}
	vec2 at = uv * size - 0.5;
	vec2 f = fract(at), c = floor(at) + 0.5;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0, w3 = f * f * f / 6.0;
	vec2 w1 = 2.0 / 3.0 - 0.5 * f * f * (2.0 - f), w2 = 1.0 - w0 - w1 - w3;
	vec4 sum = vec4(0.0), lo = vec4(10.0), hi = vec4(-10.0);
	float low = 10.0, high = -10.0;
	vec4 dots[16];
	float weights[16];
	for (int i = 0; i < 16; i++) {
		int x = i & 3, y = i >> 2;
		weights[i] = (x == 0 ? w0.x : x == 1 ? w1.x : x == 2 ? w2.x : w3.x) * (y == 0 ? w0.y : y == 1 ? w1.y : y == 2 ? w2.y : w3.y);
		vec2 p = (c + vec2(float(x - 1), float(y - 1))) / size;
		dots[i] = textureLod(picture, vec2(wrap_one(p.x, wrap.x, rim.x), wrap_one(p.y, wrap.y, rim.y)), 0.0);
		sum += dots[i] * weights[i];
		float l = dot(dots[i], vec4(0.3, 0.55, 0.15, 0.5));
		if (l < low) { low = l; lo = dots[i]; }
		if (l > high) { high = l; hi = dots[i]; }
	}
	vec4 axis = hi - lo;
	float len = dot(axis, axis);
	if (len > 0.08) {
		// Two groups of dots, the light and the dark ones, each with its own shading, and a clean line between them
		vec4 dark = vec4(0.0), light = vec4(0.0);
		float share = 0.0;
		for (int i = 0; i < 16; i++) {
			if (dot(dots[i] - lo, axis) > len * 0.5) { light += dots[i] * weights[i]; share += weights[i]; }
			else dark += dots[i] * weights[i];
		}
		if (share > 0.001 && share < 0.999) {
			float wide = clamp(texels * 0.75, 0.06, 0.5);
			float at_line = clamp(dot(sum - lo, axis) / len, 0.0, 1.0);
			sum = mix(sum, mix(dark / (1.0 - share), light / share, smoothstep(0.5 - wide, 0.5 + wide, at_line)), smoothstep(0.08, 0.25, len));
		}
	}
	return mix(plain, sum, big);
}

void vertex() {
	VERTEX = mix(CUSTOM0.xyz + last_place.xyz, VERTEX + now_place.xyz, now_place.w);
	COLOR.rgb = to_linear(COLOR.rgb);
	POSITION = row_place(PROJECTION_MATRIX, VIEW_MATRIX, MODELVIEW_MATRIX * vec4(VERTEX, 1.0), IN_SHADOW_PASS);
}

// The picture is painted with these colours by the light that falls on it, as on the DS.
vec3 star_paint(vec3 picture_now, vec3 normal) {
	float light = clamp(dot(normalize(normal), normalize(vec3(-0.35, 0.6, 0.72))) * 0.55 + 0.5, 0.0, 1.0);
	return picture_now * to_linear(mix(mix(star_low.rgb, star_mid.rgb, smoothstep(0.1, 0.5, light)), star_high.rgb, smoothstep(0.5, 0.9, light)));
}

// Darker and warmer where a round thing turns away, as the figures of the newer games are painted
vec3 turned_away(vec3 albedo, vec3 normal, vec3 view) {
	return soft > 0.5 ? albedo * mix(vec3(0.40, 0.33, 0.34), vec3(1.0), pow(clamp(dot(normal, view), 0.0, 1.0), 0.55)) : albedo;
}

void shade(inout vec3 albedo, inout float alpha, vec2 uv, vec4 color) {
	vec4 t = wrap.z > 0.5 ? smooth_picture(uv) : vec4(1.0);
	albedo = mix(t.rgb * color.rgb, to_linear(flash.rgb), flash.a);
	alpha = t.a * color.a;
	if (sand > 0.5) albedo = mix(vec3(0.30, 0.050, 0.014), vec3(0.88, 0.37, 0.18), smoothstep(0.05, 0.80, dot(albedo, vec3(0.3, 0.55, 0.15))));
	if (soft > 0.5) {
		float s = pow(1.0 - 0.62 * clamp(uv.x * float(textureSize(picture, 0).x) * 16.0 / 255.0, 0.0, 1.0), 2.2);
		albedo *= vec3(s, pow(s, 1.12), pow(s, 1.14));
	}
}
