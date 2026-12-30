// For what is laid over the finished picture. With HDR the engine keeps amounts of light in it, not the colours of an ordinary screen: worked out
// with those, a little glow turned every dark place grey (report of 30 Dec). So: seen() before the work, lit() behind it.
uniform bool linear_2d = false;      // Viewport.use_hdr_2d

vec3 seen(vec3 c) {
	if (!linear_2d) return c;
	c = clamp(c, 0.0, 1.0);
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}
// was: the picture before. What is brighter than white stays that.
vec3 lit(vec3 c, vec3 was) {
	if (!linear_2d) return c;
	c = clamp(c, 0.0, 1.0);
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)) + max(was - 1.0, vec3(0.0));
}
