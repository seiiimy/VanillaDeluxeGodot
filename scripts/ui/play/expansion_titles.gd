extends Control
## All timing comes from the native simulation, including after seeking or rollback.
const ROLL_TICKS := 0x3f48
const SHEETS := [Vector2i(256, 128), Vector2i(256, 128), Vector2i(256, 128),
	Vector2i(128, 32), Vector2i(256, 64), Vector2i(8, 8)]
# The eight scenery pairs used by the 1.19 staff roll. File numbers are
# graphics, palette, screen, in the same order as the native layer tables.
# Layer 1 index 30 has the no-screen sentinel and draws no distant layer.
const DISTANT := {
	48: [360, 522, 653], 12: [255, 435, 593], 67: [254, 434, 568],
	28: [265, 445, 603], 37: [248, 428, 586], 22: [364, 526, 658],
	51: [357, 519, 650],
}
const NEAR := {
	62: [372, 534, 666], 52: [292, 472, 630], 69: [144, 143, 145],
	2: [277, 457, 615], 37: [283, 463, 621], 74: [2096, 2095, 2097],
	73: [2093, 2092, 2094], 11: [376, 538, 670],
}
var _data := PackedByteArray()
var _files: Array = []
var _images: Dictionary = {}
var _widths: Dictionary = {}
var _cues: Array[Dictionary] = []
var _frame := 0
var _duration := 0
var _coins := 0
var _playable := false
var _scenes: Dictionary = {}
var _backdrops: Dictionary = {}
var _package: FileAccess
var _fat := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false


func present(data: PackedByteArray, tick: int, files: Array = [], coins := 0, playable := false) -> void:
	if tick <= 0 or data.is_empty():
		if _package:
			_package = null
			_backdrops.clear()
			_data = PackedByteArray()
		visible = false
		return
	if _data != data or _files != files:
		_data = data
		_files = files
		_frame = -1
		_parse()
		_images.clear()
		_widths.clear()
		_backdrops.clear()
		if not _cues.is_empty():
			_open_package()
			for slot in mini(files.size(), SHEETS.size()):
				_decode_sheet(slot, files[slot])
	visible = not _cues.is_empty()
	if visible and (_frame != tick or _coins != coins or _playable != playable):
		_playable = playable
		_coins = clampi(coins, 0, 999)
		_frame = tick
		queue_redraw()


# Read only the local campaign files referenced by the playing staff roll.
# If the active package changed after launch, keep the in-memory roll intact.
func _open_package() -> void:
	_package = null
	if CampaignPack.active_id() != CampaignPack.IMAGE_119: return
	var file := FileAccess.open(CampaignPack._pack_path(CampaignPack.IMAGE_119), FileAccess.READ)
	if not file or file.get_length() < 80: return
	file.seek(72)
	_fat = file.get_32()
	var table_size := file.get_32()
	if table_size < 2869 * 8 or _fat + table_size > file.get_length(): return
	_package = file
	if _read_asset(2848) != _data: _package = null


func _read_asset(index: int) -> PackedByteArray:
	if not _package: return PackedByteArray()
	_package.seek(_fat + index * 8)
	var start := _package.get_32()
	var end := _package.get_32()
	if start >= end or end > _package.get_length() or end - start > 32768: return PackedByteArray()
	_package.seek(start)
	return _package.get_buffer(end - start)


func _unpack(index: int, limit: int) -> PackedByteArray:
	var src := _read_asset(index)
	if src.size() < 4 or src[0] != 16: return PackedByteArray()
	var length := src.decode_u32(0) >> 8
	if length <= 0 or length > limit: return PackedByteArray()
	var data := NdsRom.lz77(src)
	if data.size() != length: return PackedByteArray()
	return data


func _layer(ids: Array, tile_base: int, palette_base: int, castle := false) -> Texture2D:
	if ids.size() != 3: return null
	var tiles := _unpack(ids[0], 20480)
	var colors := _unpack(ids[1], 1024)
	var layout := _unpack(ids[2], 8192)
	if tiles.is_empty() or colors.size() < 512 or layout.size() != 8192: return null
	if castle:
		# The castle screen addresses 768 consecutive tiles from 128 to
		# 895. It reuses the secondary tileset and both scenery banks.
		var first := _unpack(2868, 8192)
		var middle := _unpack(2865, 20480)
		if first.size() != 8192 or middle.size() != 20480 or tiles.size() != 20480: return null
		first.append_array(middle)
		first.append_array(tiles)
		tiles = first
	var palette := PackedColorArray()
	for i in (colors.size() >> 1):
		var c := colors.decode_u16(i * 2)
		palette.append(Color((c & 31) / 31.0, ((c >> 5) & 31) / 31.0, ((c >> 10) & 31) / 31.0))
	var columns := 32 if castle else 64
	var canvas := Image.create_empty(columns * 8, 192, false, Image.FORMAT_RGBA8)
	var stamps := {}
	for y in 24:
		for x in columns:
			var cell := layout.decode_u16(2 * ((40 + y) * 64 + x))
			var offset := ((cell & 1023) - tile_base) * 64
			var bank := ((cell >> 12) - palette_base) * 256
			if offset < 0 or offset + 64 > tiles.size() or bank < 0 or bank + 256 > palette.size(): continue
			if not stamps.has(cell):
				var stamp := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
				for pixel in 64:
					var index := int(tiles[offset + pixel])
					if index == 0 and not castle: continue
					stamp.set_pixel(pixel & 7, pixel >> 3, palette[bank + index])
				if cell & 1024: stamp.flip_x()
				if cell & 2048: stamp.flip_y()
				stamps[cell] = stamp
			canvas.blit_rect(stamps[cell], Rect2i(0, 0, 8, 8), Vector2i(x * 8, y * 8))
	return ImageTexture.create_from_image(canvas)


func _scenery(section: int, age: int, unit: float) -> void:
	if not _package or (section != 0 and not _scenes.has(section)): return
	if section == 0 and not _backdrops.has(0):
		_backdrops[0] = [_layer([2859, 2860, 2861], 256, 8), null]
	if not _backdrops.has(section):
		var scene: Dictionary = _scenes[section]
		if scene.ending:
			_backdrops[section] = [_layer([2862, 2863, 2864], 128, 8, true)]
		else:
			_backdrops[section] = [_layer(DISTANT.get(scene.far_id, []), 576, 10),
				_layer(NEAR.get(scene.near_id, []), 256, 8)]
	var layers: Array = _backdrops[section]
	for i in layers.size():
		var image: Texture2D = layers[i]
		if image == null: continue
		if layers.size() == 1:
			var extent := Vector2(256, 192) * unit
			draw_texture_rect(image, Rect2((size - extent) * 0.5, extent), false)
		else:
			var zoom := maxf(unit, size.y / 192.0)
			var width := 512 * zoom
			var left := -fposmod(age * (0.28 if i == 0 else 0.56), 512.0) * zoom
			while left < size.x:
				draw_texture_rect(image, Rect2(left, 0, width, size.y), false)
				left += width


# These six single-image BTX files have one A3I5 plane and a BGR555 palette.
# Check the offsets before reading any pixels from a player-provided file.
func _decode_sheet(slot: int, d: PackedByteArray) -> void:
	if d.size() < 164 or d.slice(0, 4).get_string_from_ascii() != "BTX0": return
	if d.decode_u32(16) != 20 or d.slice(20, 24).get_string_from_ascii() != "TEX0": return
	var dim: Vector2i = SHEETS[slot]
	var pixels := dim.x * dim.y
	var start := 20 + d.decode_u32(40)
	var pal := 20 + d.decode_u32(76)
	if start < 164 or start + pixels > pal or pal + 2 > d.size(): return
	var rgba := PackedByteArray()
	rgba.resize(4 * pixels)
	var widths := PackedInt32Array()
	widths.resize(128)
	for i in pixels:
		var b := int(d[start + i])
		var offset := pal + 2 * (b & 31)
		if offset + 2 > d.size(): return
		var color := d.decode_u16(offset)
		for channel in 3:
			rgba[i * 4 + channel] = int(((color >> (5 * channel)) & 31) * 255.0 / 31)
		rgba[i * 4 + 3] = int((b >> 5) * 255.0 / 7)
		if (slot == 1 or slot == 2) and b >= 32:
			var glyph := (i >> 12) * 16 + ((i & 255) >> 4)
			widths[glyph] = maxi(widths[glyph], (i & 15) + 1)
	_images[slot] = ImageTexture.create_from_image(Image.create_from_data(dim.x, dim.y, false, Image.FORMAT_RGBA8, rgba))
	if slot == 1 or slot == 2: _widths[slot] = widths


func _parse() -> void:
	_cues.clear()
	_scenes.clear()
	var cues: Array[Dictionary] = []
	var cursor := 0
	var clock := 0
	var header := ""
	var body := ""
	# Commands describe a presentation. No overlay code is loaded or run.
	while cursor + 4 <= _data.size():
		var count := int(_data[cursor])
		var op := int(_data[cursor + 1])
		if count < 4 or cursor + count > _data.size(): return
		var cue := {"at": clock, "op": op}
		var frames := 1
		match op:
			1: frames += _data.decode_u16(cursor + 2)
			2:
				if count < 6: return
				cue.section = int(_data[cursor + 4])
				if count >= 10:
					_scenes[cue.section] = {"far_id": int(_data[cursor + 6]), "near_id": int(_data[cursor + 7]),
						"ending": _data[cursor + 9] != 0}
			3, 27: frames = 32
			4: frames = 106
			5, 6, 7, 8: frames = 18
			10, 12, 13, 15, 16: frames = 31
			11, 14:
				var length := int(_data[cursor + 2])
				if length > count - 3: return
				var value := _data.slice(cursor + 3, cursor + 3 + length).get_string_from_ascii().strip_edges()
				if op == 11: header = value
				else: body = value
			28, 29: frames = 17
			30, 31: frames = 16
			34:
				if cues.is_empty() or clock <= 0: return
				_duration = clock
				_cues = cues
				return
		if op == 12: cue.text = header
		if op == 15: cue.text = body
		if op in [2, 3, 4, 5, 6, 7, 8, 10, 12, 13, 15, 16, 25, 26, 27, 28, 29, 30, 31]:
			cues.append(cue)
		clock += frames
		cursor += count


func _line(value: String, slot: int, center: Vector2, unit: float, alpha: float) -> void:
	if alpha <= 0 or value.is_empty(): return
	var ink := Color(1, 1, 1, alpha)
	if not _images.has(slot):
		var font := ThemeDB.fallback_font
		var px := maxi(1, int(unit * (12 if slot == 1 else 11)))
		px = mini(px, maxi(1, int(px * size.x * 0.9 / maxf(1, font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x))))
		draw_string(font, Vector2(0, center.y + px * 0.35), value, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, ink)
		return
	var widths: PackedInt32Array = _widths[slot]
	var total := 0
	var glyphs := PackedInt32Array()
	for i in value.length():
		var glyph := clampi(value.unicode_at(i) - 32, 0, 95)
		glyphs.append(glyph)
		total += maxi(5, widths[glyph])
	var scale := minf(unit, size.x * 0.9 / maxf(1, total))
	var x := center.x - total * scale * 0.5
	for glyph in glyphs:
		var cell := Rect2((glyph % 16) * 16, (glyph >> 4) * 16, 16, 16)
		draw_texture_rect_region(_images[slot], Rect2(x, center.y - scale * 8, 16 * scale, 16 * scale), cell, ink)
		x += maxi(5, widths[glyph]) * scale


func _card(slot: int, fallback: String, center: Vector2, scale: float, alpha: float) -> void:
	if scale <= 0 or alpha <= 0: return
	if not _images.has(slot):
		_line(fallback, 1, center, scale * 1.5, alpha)
		return
	var extent := Vector2(SHEETS[slot]) * scale
	draw_texture_rect(_images[slot], Rect2(center - extent * 0.5, extent), false, Color(1, 1, 1, alpha))


func _counter(center: Vector2, unit: float, alpha: float) -> void:
	if alpha <= 0: return
	var digits := str(_coins)
	if not _images.has(4):
		_line("x " + digits, 1, center, unit, alpha)
		return
	var left := center.x - (digits.length() + 1) * 10 * unit
	for i in digits.length() + 1:
		var src := Rect2(0, 24, 24, 24) if i == 0 else Rect2((digits.unicode_at(i - 1) - 48) * 24, 0, 24, 24)
		draw_texture_rect_region(_images[4], Rect2(left + i * 20 * unit, center.y - 12 * unit, 24 * unit, 24 * unit), src, Color(1, 1, 1, alpha))


func _fireworks(age: int, stop: int, unit: float) -> void:
	# Local seeded sequence keeps the presentation stable across seeks. Keep
	# the bursts off the central tower and let the final trails burn out.
	var rng := RandomNumberGenerator.new()
	rng.seed = 2848
	var born := 0
	while born <= age and born < stop:
		var style := rng.randi_range(0, 5)
		var x := rng.randi_range(0, 159)
		if x >= 80: x += 49
		var y := rng.randi_range(25 if x >= 16 and x <= 192 else 0, 88)
		var phase := (age - born) / 48.0
		born += rng.randi_range(15, 34)
		if phase >= 1: continue
		var origin := size * 0.5 + Vector2(x - 104, 8 - y) * unit
		var ink := Color.from_hsv(style / 6.0, 0.66, 1.0, 1.0 - phase)
		var count := 12 + 4 * (style % 3)
		for j in count:
			var ray := Vector2.from_angle(j * TAU / count + style)
			var radius := 22.0 if style >= 3 and j % 2 == 0 else 34.0
			var delta := ray * (radius * phase * (2.0 - phase)) + Vector2.DOWN * (20 * phase * phase)
			var point := origin + delta * unit
			draw_line(point - ray * 3.0 * unit, point, ink, unit)
			draw_circle(point, unit * (1.8 - phase), ink.lightened(0.4))


func _draw() -> void:
	if _cues.is_empty() or size.x < 1 or size.y < 1: return
	var t := mini(_duration - 1, _frame - 1 if _playable else int(float(_frame) * _duration / ROLL_TICKS))
	var section := 0
	var scene_age := 0
	var title := ""
	var names := ""
	var heading := 0.0
	var body := 0.0
	var logo := 0.0
	var drop := 0.0
	var flash := 0.0
	var darkness := 0.0
	var bounce := 0.0
	var counter := 0.0
	var bursts := -1
	var stop := 0
	for cue in _cues:
		if cue.at > t: break
		var age := t - int(cue.at)
		var a := minf((age + 1) / 31.0, 1.0)
		match int(cue.op):
			2:
				section = cue.section
				scene_age = age
			3: logo = a
			4:
				drop = age * 3.0
				if age >= 106: logo = 0
			5: flash = -minf(age / 16.0, 1.0)
			6: flash = minf(age / 16.0, 1.0) - 1.0
			7: flash = minf(age / 16.0, 1.0)
			8: flash = 1.0 - minf(age / 16.0, 1.0)
			10:
				heading = 1.0 - a
				body = 1.0 - a
			12:
				title = cue.text
				heading = a
			13: heading = 1.0 - a
			15:
				names = cue.text
				body = a
			16: body = 1.0 - a
			25:
				bursts = age
				stop = age + 1
			26:
				stop = bursts - age
				if age >= 48: bursts = -1
			27: darkness = a
			28, 29:
				var phase := mini(age + 1, 16)
				if cue.op == 29: phase = 16 - phase
				bounce = phase * (832 - 36 * phase) / 4096.0
			30: counter = minf((age + 1) / 16.0, 1.0)
			31: counter = 1.0 - minf((age + 1) / 16.0, 1.0)
	var ink := Color.from_hsv(fmod(0.55 + 0.087 * section, 1.0), 0.66, 0.22)
	var screen := Rect2(Vector2.ZERO, size)
	var center := size * 0.5
	var unit := minf(size.x / 256.0, size.y / 192.0)
	if not _playable or section == 0:
		draw_rect(screen, ink.darkened(0.46))
		for i in range(36):
			var x := fposmod(i * 79.0 * unit + t * unit * (0.04 + 0.02 * (i % 3)), size.x)
			var y := fposmod(i * 37.0 * unit, size.y)
			draw_circle(Vector2(x, y), unit * (1 + i % 3), ink.lightened(0.13))
		_scenery(section, scene_age, unit)
		if section > 0 and section != 9:
			draw_rect(screen, Color(0.015, 0.025, 0.07, 0.36))
	_card(0, "NEWER DS", center + Vector2.DOWN * (drop * unit), unit, logo)
	var headers := title.split("\n", false)
	for i in headers.size():
		_line(headers[i], 1, center + Vector2.DOWN * ((-66 + i * 16) * unit), unit, heading)
	var lines := names.split("\n", false)
	for i in lines.size():
		_line(lines[i], 2, center + Vector2.DOWN * ((22 + (i - (lines.size() - 1) * 0.5) * 15) * unit), unit, body)
	_counter(center, unit, counter)
	if bursts >= 0: _fireworks(bursts, stop, unit)
	if darkness > 0:
		if _images.has(5):
			draw_texture_rect(_images[5], screen, false, Color(1, 1, 1, darkness))
		else:
			draw_rect(screen, Color(0, 0, 0, darkness))
	_card(3, "THE END", center + Vector2.UP * 32 * unit, unit * bounce, 1.0)
	if flash != 0:
		var tint := Color.WHITE if flash > 0 else Color.BLACK
		tint.a = absf(flash)
		draw_rect(screen, tint)
