#[compute]
#version 450
// The colours of a look as a table: how every colour of the finished picture is changed. See hd_air.gd.
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict writeonly image3D to;
layout(push_constant) uniform Values {
	vec4 grade;        // contrast, saturation, exposure, vignette
	vec4 low;          // w: 1 = the picture holds amounts of light (HDR). The engine then asks with colours, but takes the answer for light
	vec4 high;
};

void main() {
	vec3 c = (vec3(gl_GlobalInvocationID) + 0.5) / vec3(imageSize(to)) * grade.z;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(l), c, grade.y);
	c = mix(c, c * c * (3.0 - 2.0 * c), grade.x - 1.0);
	c += low.rgb * (1.0 - smoothstep(0.0, 0.6, l)) * 0.35 + high.rgb * smoothstep(0.4, 1.0, l) * 0.35;
	c = clamp(c, 0.0, 1.0);
	if (low.w > 0.5) c = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	imageStore(to, ivec3(gl_GlobalInvocationID), vec4(c, 1.0));
}
