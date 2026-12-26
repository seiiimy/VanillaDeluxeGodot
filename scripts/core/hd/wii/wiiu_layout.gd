extends RefCounted
## Pictures of the menus of the Wii U game, out of the player's own layout archives (content/Common/layout/*.szs).

const Packs := preload("packs.gd")
const Gx2 := preload("gx2_texture.gd")
## Kind of picture in a .bflim -> kind of surface of the graphics chip, and how its parts become red, green, blue and alpha (4: none, 5: full)
const KINDS := {0x00: [0x01, [0, 0, 0, 5]], 0x01: [0x01, [5, 5, 5, 0]], 0x02: [0x02, [0, 0, 0, 1]], 0x03: [0x07, [0, 0, 0, 1]], 0x05: [0x08, [0, 1, 2, 5]], 0x08: [0x0b, [0, 1, 2, 3]],
	0x09: [0x1a, [0, 1, 2, 3]], 0x0c: [0x31, [0, 1, 2, 3]], 0x0d: [0x32, [0, 1, 2, 3]], 0x0e: [0x33, [0, 1, 2, 3]], 0x0f: [0x34, [0, 0, 0, 5]], 0x10: [0x34, [5, 5, 5, 0]],
	0x11: [0x35, [0, 0, 0, 1]], 0x14: [0x1a, [0, 1, 2, 3]], 0x15: [0x31, [0, 1, 2, 3]], 0x16: [0x32, [0, 1, 2, 3]], 0x17: [0x33, [0, 1, 2, 3]]}

static var _packs := {}          # archive -> files


static func files(root: String, archive: String) -> Dictionary:
	var path := root.path_join("layout/%s.szs" % archive)
	if not _packs.has(path): _packs[path] = Packs.files(Packs.unpack(FileAccess.get_file_as_bytes(path))) if FileAccess.file_exists(path) else {}
	return _packs[path]


## name as in the archive without folder and ending, for example "MarioIcon_00^q"
static func picture(root: String, archive: String, name: String) -> Image:
	return decode(files(root, archive).get("lyt_root/timg/%s.bflim" % name, PackedByteArray()))


static func decode(d: PackedByteArray) -> Image:
	var n := d.size()
	if n < 0x28 or d.slice(n - 0x28, n - 0x24).get_string_from_ascii() != "FLIM": return null
	var w := d[n - 0xc] << 8 | d[n - 0xb]; var h := d[n - 0xa] << 8 | d[n - 9]
	var kind: Array = KINDS.get(d[n - 6], [])
	if kind.is_empty(): return null
	var mode := d[n - 5] & 0x1f; var turn := (d[n - 5] >> 5) << 8
	var block: bool = kind[0] >= 0x31
	var bits := Gx2.element_bits(kind[0])
	var ew := ceili(w / 4.0) if block else w
	var step := 32 if mode == 4 else 8           # rows are filled up to whole tiles
	var pitch := ceili(ew / float(step)) * step
	if mode == 4 and bits < 32 and not block: pitch = maxi(pitch, 32)
	return Gx2.decode(d, 0, w, h, pitch, kind[0], mode, turn, PackedByteArray(kind[1]))
