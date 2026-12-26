// Shared by the parts of the Wii U world map. That game works in the numbers of its pictures, without a change to light values: so does
// this, and only the finished colour is turned into the engine's.
uniform vec3 sun_to = vec3(-0.54, -0.64, -0.54);
uniform vec3 sun_high = vec3(1.0);
uniform vec3 sun_low = vec3(0.42, 0.62, 0.78);

vec3 to_engine(vec3 c) {
	c = clamp(c, vec3(0.0), vec3(1.0));
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// Light from one side, coloured shade on the other.
vec3 sunlight(vec3 n) { return mix(sun_low, sun_high, clamp(dot(n, -normalize(sun_to)) * 0.5 + 0.5, 0.0, 1.0)); }
