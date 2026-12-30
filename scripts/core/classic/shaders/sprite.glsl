#[vertex]
#version 450
// Sprites as squares, back to front, into a picture of the output's size.
layout(set = 0, binding = 0, std430) readonly buffer Block { uint b[]; };
layout(set = 0, binding = 2) uniform sampler2D pixels;
layout(push_constant) uniform Push { vec2 to_clip; float k; float t; vec2 cam; float zoom; float origin; vec2 snap; int at; uint pick; vec2 atlas_size; float pixels; float no_counters; float middle; } p;
layout(location = 0) out vec2 uv;
layout(location = 1) flat out vec4 rect;
layout(location = 2) flat out float alpha;
layout(location = 3) flat out vec3 eyes;
int I(int n) { return int(b[p.at + gl_InstanceIndex * 24 + n]); }
float F(int n) { return uintBitsToFloat(b[p.at + gl_InstanceIndex * 24 + n]); }
// Find both pale eye strips in the current frame, in atlas coordinates.
// A stomp, a different pose or a custom palette may have no pair at all.
vec3 eyePair(ivec2 origin) {
	int left = 32, right = 0, count = 0;
	for (int x = 6; x < 26; ++x) {
		vec4 ink = texelFetch(pixels, origin + ivec2(x,19), 0);
		if (ink.a > .9 && ink.b > .46 && ink.b > ink.r * .80) {
			left = min(left,x);
			right = max(right,x);
			count++;
		}
	}
	if (count < 3 || count > 7 || right-left < 4 || right-left > 8) return vec3(0);
	float center = .5 * float(left+right+1);
	float facing = center < 16. ? 1. : -1.;
	float y = texelFetch(pixels,origin+ivec2(16,13),0).a > .5 ? 19. : 19.7;
	return vec3(vec2(origin)+vec2(center,y),facing);
}
void main() {
	uint flags = uint(I(10));
	uint kind = (uint(I(11)) & 3u) | ((flags & 4u) != 0u ? 4u : 0u);  // priority, see-through
	bool mask = (flags & 8u) != 0u;
	if (p.pick == 8u ? !mask : mask || kind != p.pick) { gl_Position = vec4(2, 2, 0, 1); return; }
	vec2 now = vec2(I(4), I(5)) / 4096., before = vec2(I(6), I(7)) / 4096., at = mix(before, now, p.t);
	bool screen = (flags & 1u) != 0u;
	// Coins and time of the game, when the player's own counters stand at the borders of the wide picture
	if (p.no_counters > 0. && screen && now.y + float(I(9)) <= p.no_counters && abs(now.x + float(I(8)) * .5 - 128.) > 32.) { gl_Position = vec4(2, 2, 0, 1); return; }
	at = screen ? at : (at - p.cam) / p.zoom;
	at.x += screen ? p.middle : p.origin;  // the menu, "Mario Clear" and the like hang on the middle of the wide picture, also at the end of a zone
	vec2 box = vec2(I(8), I(9)), size = vec2(I(2), I(3));  // the box is on the screen: when the camera zooms, the DS has already made the sprite smaller
	vec2 o = at * p.k + (screen ? vec2(0) : p.snap);
	bool affine = (flags & 2u) != 0u;
	if (!affine && p.pixels <= 0.) o = floor(o + .5);  // whole output pixels: always equally sharp
	eyes = vec3(0);
	if (p.pixels < 0. && I(22) == 0x53 && I(2) == 32 && I(3) == 32)
		eyes = eyePair(ivec2(I(0),I(1)));
	vec2 c = vec2(gl_VertexIndex & 1, gl_VertexIndex >> 1);
	float grow = affine ? 0. : .5;   // DS pixels around it, for the soft rim
	vec2 e = c * (box + 2. * grow) - grow;
	uv = e;
	if (affine) {
		vec4 m = mix(vec4(F(16), F(17), F(18), F(19)), vec4(F(12), F(13), F(14), F(15)), p.t);  // pa pb pc pd
		vec2 d = e - box * .5;
		uv = vec2(m.x * d.x + m.y * d.y, m.z * d.x + m.w * d.y) + size * .5;
	}
	uv += vec2(I(0), I(1));
	rect = vec4(vec2(I(0), I(1)) - .5, vec2(I(0), I(1)) + size + .5);
	alpha = affine ? -F(20) : F(20);
	gl_Position = vec4((o + e * p.k) * p.to_clip - 1., 0, 1);
}
#[fragment]
#version 450
layout(set = 0, binding = 1) uniform sampler2D atlas;
layout(set = 0, binding = 2) uniform sampler2D pixels;
layout(push_constant) uniform Push { vec2 to_clip; float k; float t; vec2 cam; float zoom; float origin; vec2 snap; int at; uint pick; vec2 atlas_size; float pixels_on; float pad; float middle; } p;
layout(location = 0) in vec2 uv;
layout(location = 1) flat in vec4 rect;
layout(location = 2) flat in float alpha;
layout(location = 3) flat in vec3 eyes;
layout(location = 0) out vec4 result;
float oval(vec2 point, vec2 radius, float w) {
	float d = (length(point/radius)-1.) * min(radius.x,radius.y);
	return 1.-smoothstep(-w,w,d);
}
vec3 detail(vec2 at, vec3 base) {
	float w = max(.06,.62/p.k);
	// The distant eye is narrower. Keep the original walk, direction and silhouette.
	for (int i = 0; i < 2; ++i) {
		vec2 q = at - (i == 0 ? vec2(-1.98,.14) : vec2(2.,0.));
		q.x += q.y*.13;
		float width = i == 0 ? 1.02 : 1.52;
		float outer = oval(q,vec2(width+.22,2.55),w);
		base = mix(base,vec3(.22,.09,.035),outer);
		base = mix(base,mix(vec3(1.,.99,.95),vec3(.79,.72,.67),smoothstep(.4,2.4,q.y)),oval(q,vec2(width,2.32),w));
		vec2 pupil = q + vec2(.31,-.33);
		base = mix(base,vec3(.095,.055,.045),oval(pupil,vec2(width*.47,1.36),w));
		base = mix(base,vec3(1.),oval(pupil+vec2(.12,.61),vec2(.23),w));
	}
	float x = clamp(at.x,-2.8,3.85);
	float y = -1.14 - .5*abs(x+.25);
	float brow = length(at-vec2(x,y));
	return mix(base,vec3(.16,.065,.035),1.-smoothstep(.49-w,.49+w,brow));
}
void main() {
	if (any(lessThan(uv, rect.xy)) || any(greaterThan(uv, rect.zw))) discard;
	float much = abs(alpha);
	if (p.pixels_on > 0. && alpha > 0.) {  // not turned: hard dots on the same places as those of the backgrounds
		if (any(lessThan(uv, rect.xy + .5)) || any(greaterThanEqual(uv, rect.zw - .5))) discard;
		result = texelFetch(pixels, ivec2(floor(uv)), 0) * much;
	} else if (p.pixels_on > 0.) {
		vec2 e = uv - .5, f = fract(e), w = max(fwidth(uv), 1e-4);
		e = floor(e) + clamp((f - .5) / w + .5, 0., 1.) + .5;
		result = texture(pixels, e / p.atlas_size) * much;
	} else result = texture(atlas, uv / p.atlas_size) * much;
	if (eyes.z != 0. && result.a > .01) {
		vec2 at = (uv-eyes.xy)*vec2(eyes.z,1.);
		result.rgb = detail(at,result.rgb/result.a)*result.a;
	}
}
