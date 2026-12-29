extends RefCounted
## The Wii U game has one tower, one castle and one kind of cave, the DS game has its own: a purple tower, a castle of grey stone in blue
## halls, red earth. Where they are too far apart the picture of the Wii U game keeps its drawing and its light and gets the colours of the
## place it stands for (wish of 28 Dec: the levels could not be recognised).
##
## A paint is a list of [a colour of the Wii U picture, what it becomes]. A dot takes the nearest of them, by hue and not by brightness,
## and mixtures lie in between. Brightness stays, times that of the new colour against the old one.

const BLUE := [["8a4a34", "3f7fd6"]]      # below the ground the bricks are blue, in the DS game as in the first one of all
## The DS has its ? blocks, bricks and ledges in other colours in some places (HdCourse.BLOCKS): blue below the ground and in towers, grey, orange
const WHITE := ["ffffff", "ffffff"]
const BLOCKS_BY_PLACE := {
	"blue": {"question": [["f0c000", "3c9cf0"], WHITE], "brick": BLUE, "used": [["7a4208", "35629e"]], "ledge": [["b98a50", "46a4e0"]],
		"stone": [["9a9ba4", "4c9cd6"], ["ffffff", "c2ecff"]], "metal": [["9a9ba4", "4c9cd6"], ["ffffff", "c2ecff"]], "pyramid": [["9a9ba4", "6f8cc4"], ["ffffff", "dfeaff"], ["2b3aa8", "6f8cc4"]]},
	"orange": {"question": [["f0c000", "f58c2c"], WHITE], "brick": [["8a4a34", "c8640f"]]},
	"silver": {"question": [["f0c000", "b9bcb2"], WHITE], "brick": [["8a4a34", "8c8786"]], "used": [["7a4208", "80847a"]], "ledge": [["b98a50", "aaa6a8"]]}}

const MOST := 4
const CODE := "
uniform int paints = 0;
uniform vec3 paint_from[4];
uniform vec3 paint_to[4];
uniform float paint_power = 1.0;
vec3 repaint(vec3 c) {
	if (paints == 0) return c;
	vec3 h = c / (c.r + c.g + c.b + 0.002);
	vec3 t = vec3(0.0);
	float s = 0.0;
	for (int i = 0; i < paints; i++) {
		vec3 d = h - paint_from[i];
		float w = exp(-dot(d, d) * 60.0) + 0.00001;
		t += paint_to[i] * w;
		s += w;
	}
	return pow(max(dot(c, vec3(0.2126, 0.7152, 0.0722)), 0.0), paint_power) * t / s;
}
"


static func light(c: Color) -> float: return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722


## A single paint pair (all the brick/used-block palettes) reduces to target tint times luminance.
## Prepaint a sprite sheet on a worker, preserving alpha and every animation frame; same mapping as CODE.
static func paint_image(image: Image, pair: Array) -> Image:
	var a := Color(pair[0]).srgb_to_linear()
	var b := Color(pair[1]).srgb_to_linear()
	var result := image.duplicate() as Image
	if result.is_compressed() and result.decompress() != OK: return null
	result.convert(Image.FORMAT_RGBA8)
	for y in result.get_height():
		for x in result.get_width():
			var c := result.get_pixel(x,y)
			if c.a == 0.0: continue
			var k := light(c.srgb_to_linear()) / maxf(light(a), 0.0001)
			var tint := Color(b.r*k,b.g*k,b.b*k,c.a).linear_to_srgb()
			result.set_pixel(x,y,Color(clampf(tint.r,0.0,1.0),clampf(tint.g,0.0,1.0),clampf(tint.b,0.0,1.0),c.a))
	return result


## Gives a material (its shader has CODE in it) this paint. [] takes it away. power below 1: dark things come up, as when night becomes day
static func give(m: ShaderMaterial, paint: Array, power := 1.0) -> void:
	var from := PackedVector3Array(); var to := PackedVector3Array()
	for p: Array in paint.slice(0, MOST):
		var a := Color(p[0]).srgb_to_linear(); var b := Color(p[1]).srgb_to_linear()
		var sum := a.r + a.g + a.b + 0.002
		from.append(Vector3(a.r, a.g, a.b) / sum)
		to.append(Vector3(b.r, b.g, b.b) / maxf(pow(light(a), power), 0.0001))
	from.resize(MOST); to.resize(MOST)
	m.set_shader_parameter("paints", mini(paint.size(), MOST))
	m.set_shader_parameter("paint_from", from)
	m.set_shader_parameter("paint_to", to)
	m.set_shader_parameter("paint_power", power)
