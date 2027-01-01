class_name OwnColours
## The colours a player gives to the clothes of Mario and Luigi: cap, shirt and overalls. Only the picture: the game does not know them. Online they
## travel in front of the name (tag), and everybody sees each brother in the colours of the one who plays him.
##
## Nothing is painted over: the red or green cloth and the blue one keep their folds and lights and get another colour. Skin, hair, gloves and shoes
## stay. In the fire suit the cloth that stays red (or green) goes along with the shirt.
##   3D figures: put_on(node, who, head)      hd_dress in scripts/core/hd/wii/shaders/hd_char.gdshaderinc
##   DS figures: line() goes to the game      own_cloth in core/hw/gfx3d_raster.inl. paint() for those in the menus

enum Part { CAP, SHIRT, LEGS }
const KEYS := [["cl_m_cap", "cl_m_shirt", "cl_m_legs"], ["cl_l_cap", "cl_l_shirt", "cl_l_legs"]]
# 0 = as it always was
const PALETTE := [Color(0, 0, 0, 0), Color("e8201c"), Color("ff7a12"), Color("ffcf1a"), Color("7ed321"), Color("1f9e3c"), Color("19c2b0"), Color("4db8ff"), Color("2350d8"),
	Color("7a3fe0"), Color("ff6fb5"), Color("8a5228"), Color("f4f4f4"), Color("8d929c"), Color("26262b")]
const NAMES := ["cl.usual", "cl.red", "cl.orange", "cl.yellow", "cl.lime", "cl.green", "cl.teal", "cl.sky", "cl.blue", "cl.purple", "cl.pink", "cl.brown", "cl.white", "cl.grey", "cl.black"]


## Whoever plays a brother on another PC: 0 Mario, 1 Luigi -> [cap, shirt, legs]
static var theirs := {}


static func number(who: int, part: int) -> int: return theirs[who & 1][part] if theirs.has(who & 1) else own(who, part)
static func own(who: int, part: int) -> int: return clampi(UiSettings.num(KEYS[who & 1][part]), 0, PALETTE.size() - 1)
static func colour(who: int, part: int) -> Color: return PALETTE[number(who, part)]
static func any(who: int) -> bool: return number(who, 0) + number(who, 1) + number(who, 2) > 0
## The own ones as six letters behind a sign that no name can have. "" = as they always were
static func tag() -> String:
	var out := ""
	for who in 2: for part in 3: out += char(97 + own(who, part))
	return NetLink.SIGN + out if out != "aaaaaa" else ""


## who: place -> figure (0 Mario, 1 Luigi, 2 and 3 the Toads), [] = as the places are. first and count: the places of this PC. dresses: place -> tag of
## everybody who is there, "" = as he always was. true = something is different now
static func meet(who: Array, first: int, count: int, dresses: Dictionary) -> bool:
	var now := {}
	var figure := func(place: int) -> int: return int(who[place]) if who.size() == 4 and place < 4 else place
	for place: int in dresses:
		var f: int = figure.call(place)
		if place >= first and place < first + count or f > 1 or now.has(f): continue
		var t: String = dresses[place]
		now[f] = range(3).map(func(k: int) -> int: return clampi(t.unicode_at(f * 3 + k) - 97, 0, PALETTE.size() - 1) if t.length() == 6 else 0)
	for place in range(first, first + count): now.erase(figure.call(place))      # whoever plays the same brother here sees his own
	if now == theirs: return false
	theirs = now
	return true


## Changes when any of them does.
static func sign_of(who: int) -> String: return "%d.%d.%d" % [number(who, 0), number(who, 1), number(who, 2)]


## For the game: six colours as numbers, -1 = as it always was.
static func line() -> String:
	var out := PackedStringArray()
	for who in 2:
		for part in 3: out.append(str(colour(who, part).to_rgba32() >> 8 & 0xffffff) if number(who, part) > 0 else "-1")
	return "dress " + " ".join(out)


## A figure of the Wii U game. who: 0 Mario, 1 Luigi, -1 somebody else.
static func put_on(node: GeometryInstance3D, who: int, head: bool) -> void:
	var a := colour(who, Part.CAP if head else Part.SHIRT) if who >= 0 else Color(0, 0, 0, 0)
	var b := colour(who, Part.LEGS) if who >= 0 and not head else Color(0, 0, 0, 0)
	if node.get_meta("cloth", [Color(0, 0, 0, 0), Color(0, 0, 0, 0)]) == [a, b]: return
	node.set_meta("cloth", [a, b])
	node.set_instance_shader_parameter("hd_cloth", a)
	node.set_instance_shader_parameter("hd_legs", b)


## One dot of a picture, the same rule as in the shader and in the game.
static func dye(c: Color, cloth: Color, legs: Color) -> Color:
	var hi := maxf(c.r, maxf(c.g, c.b))
	if hi < 0.02: return c
	var lo := minf(c.r, minf(c.g, c.b))
	var s := (hi - lo) / hi
	var to := Color(0, 0, 0, 0)
	var share := 0.0
	var full := 1.0
	if cloth.a > 0.0:
		var red := smoothstep(0.55, 0.72, s) * (1.0 - smoothstep(0.12, 0.24, (c.g - c.b) / hi)) * (1.0 if hi == c.r else 0.0)
		var green := smoothstep(0.35, 0.55, s) * smoothstep(0.04, 0.14, (c.g - maxf(c.r, c.b)) / hi)
		share = maxf(red, green)
		to = cloth
		full = 0.86 if red > green else 0.66
	if legs.a > 0.0:
		var blue := smoothstep(0.35, 0.55, s) * smoothstep(0.05, 0.16, (c.b - maxf(c.r, c.g)) / hi)
		if blue > share:
			share = blue
			to = legs
			full = 0.72
	if share <= 0.0: return c
	var k := clampf(s / 0.85, 0.0, 1.0)
	var light := minf(hi / full, 1.25)
	var out := Color(minf(1.0, light * lerpf(1.0, maxf(to.r, 0.05), k)), minf(1.0, light * lerpf(1.0, maxf(to.g, 0.05), k)), minf(1.0, light * lerpf(1.0, maxf(to.b, 0.05), k)), c.a)
	return Color(lerpf(c.r, out.r, share), lerpf(c.g, out.g, share), lerpf(c.b, out.b, share), c.a)


## A DS figure of a menu (nitro_model.gd): its pictures are made again in these colours.
static func paint(root: Node, who: int, head: bool) -> void:
	if not any(who): return
	var a := colour(who, Part.CAP if head else Part.SHIRT)
	var b := colour(who, Part.LEGS) if not head else Color(0, 0, 0, 0)
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		for i in m.mesh.get_surface_count() if m.mesh else 0:
			var mat: Material = m.get_surface_override_material(i) if m.get_surface_override_material(i) else m.mesh.surface_get_material(i)
			if not mat is BaseMaterial3D or (mat as BaseMaterial3D).albedo_texture == null: continue
			var img: Image = (mat as BaseMaterial3D).albedo_texture.get_image()
			if img == null: continue
			img = img.duplicate()
			if img.is_compressed(): img.decompress()
			for y in img.get_height():
				for x in img.get_width(): img.set_pixel(x, y, dye(img.get_pixel(x, y), a, b))
			var own: BaseMaterial3D = mat.duplicate()
			own.albedo_texture = ImageTexture.create_from_image(img)
			m.set_surface_override_material(i, own)
