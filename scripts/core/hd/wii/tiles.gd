extends RefCounted
## Pictures of the common tiles out of the level files of the player's Wii U game: pieces of broken bricks, and the
## question block, brick and used block. Only what is asked for is cut out, nothing is kept on the disk.

const Packs := preload("packs.gd")
const Gx2 := preload("gx2_texture.gd")
const Paint := preload("wiiu_paint.gd")

const LEVEL := "course_res_pack/1-1.szs"        # beside the folder "actor"
const SET := "Pa0_jyotyu"
const UNDERGROUND := "Pa0_jyotyu_chika"
const CELL := 64                                # 60 for the tile and 2 around it
## name -> [file, column, row] in cells, or [file, frame] of a moving picture (128 x 128 each)
const NAMES := {
	"piece.0": ["Pa0_jyotyu", 7, 2], "piece.1": ["Pa0_jyotyu", 8, 2], "piece.2": ["Pa0_jyotyu", 9, 2],
	"used": ["Pa0_jyotyu", 18, 1],
}

const PIECES := ["piece.0", "piece.1", "piece.2"]      # of a broken brick

var path := ""
var _sheets := {}
var _files := {}


## actor: the folder with the characters, as Library.folder_of() gives it.
static func open(actor: String) -> RefCounted:
	var t = new()
	t.path = actor.get_base_dir().path_join(LEVEL)
	return t if FileAccess.file_exists(t.path) else null


func has_image(n: String) -> bool: return NAMES.has(n)


func image(n: String, _pal := "", set_name := SET) -> Image:
	var at: Array = NAMES[n]
	var s := sheet(set_name if at[0] == SET else at[0], set_name)
	return s.get_region(Rect2i(at[1] * CELL, at[2] * CELL, CELL, CELL)) if s else null


## Only the Hybrid brick and used-block overlays vary with the DS area palette. Keep its question
## block artwork as it was. For blue use the original underground Wii U art with the same DS-blue
## paint used by the existing Wii U style (the raw underground artwork is grey/brown).
func hybrid_faces() -> Dictionary:
	var out := {}
	for name in ["hatena_anime", "block_anime", "used"]:
		var img: Image = image(name) if name == "used" else sheet(name)
		if _face_ok(img, name): out[name] = img
	for pal in ["blue", "orange", "silver"]:
		for name in ["block_anime", "used"]:
			var art: String = "brick" if name == "block_anime" else "used"
			var paint: Array = Paint.BLOCKS_BY_PLACE[pal].get(art, [])
			if paint.is_empty(): continue
			var img: Image = out.get(name)
			if pal == "blue":
				var underground: Image = image(name, "", UNDERGROUND) if name == "used" else sheet(name, UNDERGROUND)
				if _face_ok(underground, name): img = underground
			if not _face_ok(img, name): continue
			var tinted := Paint.paint_image(img, paint[0])
			if _face_ok(tinted, name): out[pal + ":" + name] = tinted
	return out


static func _face_ok(img: Image, name: String) -> bool:
	return img != null and img.get_size() == Vector2i(CELL, CELL if name == "used" else CELL * 16)


## A whole picture file of the tile set, null if it is not there.
func sheet(n: String, set_name := SET) -> Image:
	var key := set_name + "/" + n
	if _sheets.has(key): return _sheets[key]
	_sheets[key] = null
	if not _files.has(set_name):
		var all := Packs.files(Packs.unpack(FileAccess.get_file_as_bytes(path)))
		_files[set_name] = Packs.files(Packs.unpack(all[set_name])) if all.has(set_name) else {}
	var d: PackedByteArray = _files[set_name].get("BG_tex/%s.gtx" % n, PackedByteArray())
	if d.size() < 64 or d.slice(0, 4).get_string_from_ascii() != "Gfx2": return null
	var o := _u(d, 4); var s := -1
	while o + 32 <= d.size():                    # blocks: 11 describes the picture, 12 holds it
		var head := _u(d, o + 4); var kind := _u(d, o + 16)
		if head < 32: break
		if kind == 11: s = o + head
		elif kind == 12 and s >= 0:
			_sheets[key] = Gx2.decode(d, o + head, _u(d, s + 4), _u(d, s + 8), _u(d, s + 60), _u(d, s + 20), _u(d, s + 48), _u(d, s + 52), d.slice(s + 0x84, s + 0x88))
			break
		o += head + _u(d, o + 20)
	return _sheets[key]


static func _u(d: PackedByteArray, o: int) -> int: return d[o] << 24 | d[o + 1] << 16 | d[o + 2] << 8 | d[o + 3]
