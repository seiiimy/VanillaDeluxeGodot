class_name PlayerLook
## Four players, two figures: players 1 and 2 are Mario and Luigi, players 3 and 4 the same two in other colours, as the yellow and
## the blue Toad of the later games. A look is 0 for the colours of the figure itself, 1 for player 3 (yellow), 2 for player 4 (light blue).
##
##   PlayerLook.of(3)                   look of player 4 (players count from 0)
##   PlayerLook.icon(0, 1)              name of the picture of his face, for MenuDraw.icon: "im_marioIcon_01#1"
##   PlayerLook.paint(image, 1)         any picture in these colours
##
## The DS picture does it in core/hw/gfx3d_raster.inl (paint_cloth), the better models in hd_paint.gdshaderinc: the same numbers.

const COLOURS := [Color8(226, 44, 44), Color8(52, 176, 60), Color8(244, 178, 20), Color8(48, 120, 230)]      # of the players, as in the minigames
const FACES := ["im_marioIcon_01", "im_luijiIcon_01"]
const CLOTH := [[256, 205, 13], [90, 200, 256]]
const MARK := "#"                   # in the name of a picture: the look comes behind it


static func of(player: int) -> int: return clampi(player - 1, 0, 2)


## Which of the two figures. first: the one of player 1
static func figure(player: int, first := 0) -> int: return first ^ (player & 1)


static func icon(character: int, look := 0) -> String: return marked(FACES[character], look)


static func marked(name: String, look: int) -> String: return name if look == 0 else "%s%s%d" % [name, MARK, look]


static func bare(name: String) -> String: return name.get_slice(MARK, 0)


static func look_in(name: String) -> int: return int(name.get_slice(MARK, 1)) if MARK in name else 0


## Red and green cloth in the colour of the look. Skin, hair, eyes and white stay.
static func paint(from: Image, look: int) -> Image:
	if from == null or look < 1: return from
	var img: Image = from.duplicate()
	if img.is_compressed(): img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var px := img.get_data()
	var to: Array = CLOTH[look - 1]
	for i in range(0, px.size(), 4):
		var r := px[i]
		var g := px[i + 1]
		var b := px[i + 2]
		var red := r > g and r > b
		if not red and (g <= r or g <= b): continue
		var one := g if red else r
		var low := mini(one, b)
		var cloth := (r if red else g) - low
		var share := mini((cloth - (57 if red else 20)) * 8, 256)           # nearly black or grey: not cloth
		if share <= 0 or absi(one - b) * (6 if red else 2) > cloth: continue
		var much := mini(cloth * (287 if red else 486) >> 8, 255)
		px[i] = r + ((mini(low + (much * to[0] >> 8), 255) - r) * share >> 8)
		px[i + 1] = g + ((mini(low + (much * to[1] >> 8), 255) - g) * share >> 8)
		px[i + 2] = b + ((mini(low + (much * to[2] >> 8), 255) - b) * share >> 8)
	return Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, px)


static var _made := {}               # picture and look -> texture

## The same for a texture. Kept, so that it is made once.
static func texture(from: Texture2D, look: int) -> Texture2D:
	if from == null or look < 1: return from
	var key := "%d %d" % [from.get_instance_id(), look]
	if not _made.has(key):
		if _made.size() > 64: _made.clear()
		var img := paint(from.get_image(), look)
		if img: img.generate_mipmaps()
		_made[key] = [from, ImageTexture.create_from_image(img) if img else from]       # the first one is kept: its number stays taken
	return _made[key][1]


## A figure made of the ROM's model (NitroModel.build) in these colours.
static func dress(skeleton: Node, look: int) -> void:
	if look < 1: return
	for m: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
			if mat and mat.albedo_texture: mat.albedo_texture = texture(mat.albedo_texture, look)
