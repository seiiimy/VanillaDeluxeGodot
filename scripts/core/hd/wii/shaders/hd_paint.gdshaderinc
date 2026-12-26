// Players 3 and 4: red and green cloth in yellow (1) or light blue (2). Skin, hair, eyes and white have other hues and stay. The same
// numbers as paint_cloth in core/hw/gfx3d_raster.inl and scripts/ui/kit/player_look.gd.
instance uniform float hd_paint : instance_index(6) = 0.0;

vec3 hd_cloth(vec3 c) {
	if (hd_paint < 0.5) return c;
	bool red = c.r > c.g && c.r > c.b;
	if (!red && (c.g <= c.r || c.g <= c.b)) return c;
	float one = red ? c.g : c.r, low = min(one, c.b), cloth = (red ? c.r : c.g) - low;
	float share = clamp((cloth - (red ? 0.224 : 0.078)) * 8.0, 0.0, 1.0);
	share *= 1.0 - smoothstep(0.9, 1.1, abs(one - c.b) * (red ? 6.0 : 2.0) / max(cloth, 0.001));
	vec3 to = hd_paint < 1.5 ? vec3(1.0, 0.80, 0.05) : vec3(0.35, 0.78, 1.0);
	return mix(c, min(low + min(cloth * (red ? 1.12 : 1.9), 1.0) * to, vec3(1.0)), share);
}
