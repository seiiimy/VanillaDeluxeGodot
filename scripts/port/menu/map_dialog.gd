class_name MapDialog
extends Node2D
## Cuadro de mensaje del mapa (cartel de Monedas Estrella), como el original:
## - texto de /script/course.bmg (6: "You need 5 Star Coins…", 10: "You don't have enough…",
##   0/1: Yes/No), fuente del ARM9 (NitroFont);
## - marco y flechas de /uiStudio/UI_O_menu_common_window_o_u_ncg.bin (esquina redondeada 20,
##   borde 21/24, relleno 25, flecha 0+1), relleno negro y borde blanco al 60 % (MEDIDO: mezcla
##   0,4 del fondo);
## MEDIDO en melonDS (capturas fotograma a fotograma): cuadro x 13..242, y 39..152; líneas desde
## y 59 cada 19 px, centradas; Yes centrado en x 80 y No en 175 (y 126), flechas a 6 px del texto;
## abre creciendo desde 0,48 en 4 f (SE_SYS_WINDOW_OPEN) y el texto sale al quinto; al elegir, el
## texto se va y encoge en 4 f (SE_SYS_WINDOW_CLOSE). Empieza en "No".
signal closed(choice: int)   # 0 = Yes, 1 = No / sin opciones
signal saving   # "Save?" → Yes: el mapa guarda mientras se ve "Saving..."
## MEDIDO (melonDS): tras Yes en "Save?" el mismo cuadro pasa a "Saving..." ~130 f y luego a
## "Saved." con el botón A (tiles 68-71, en x 207 y 127) hasta que se pulsa A. Una línea sola va
## arriba en y 88 (centrada en x).
var save_mode := false
var _saving := -1
var _a_icon := false

const BOX := Rect2i(13, 39, 230, 114)
const NCG := "/uiStudio/UI_O_menu_common_window_o_u_ncg.bin"
const SCALES := [0.48, 0.62, 0.74, 0.85, 1.0]
var _lines: PackedStringArray = []
var _options: Array = []
var _sel := 1
var _t := 0
var _closing := -1
var _frame: Sprite2D
var _text: Sprite2D
var _arrow_r: Texture2D
var _arrow_l: Texture2D
var _a_tex: Image


static func message(index: int) -> String:
	var d := RomStore.get_file("/script/course.bmg")
	if d.size() < 64:
		return ""
	var inf := 32
	var dat := inf + NdsRom.u32(d, inf + 4) + 8
	var es := NdsRom.u16(d, inf + 10)
	var off := NdsRom.u32(d, inf + 16 + index * es)
	var s := ""
	var j := dat + off
	while j + 1 < d.size():
		var c := NdsRom.u16(d, j)
		if c == 0:
			break
		if c == 0x1A:   # código: 1A len tipo… (tipo 6 = número del juego: aquí siempre 5)
			var ln: int = d[j + 2]
			if ln == 6:
				s += "5"
			j += ln
			continue
		s += char(c)
		j += 2
	return s


func setup(text: String, options: Array) -> void:
	_lines = text.split("\n")
	_options = options
	_sel = 1 if options.size() > 1 else 0


func _ready() -> void:
	z_index = 50
	var ncg := RomStore.get_file(NCG)
	ncg = NdsRom.lz77(ncg)
	_frame = Sprite2D.new()
	_frame.centered = true
	_frame.texture = ImageTexture.create_from_image(_box_image(ncg))
	_frame.position = Vector2(BOX.position) + Vector2(BOX.size) / 2.0
	add_child(_frame)
	var ar := Image.create(8, 16, false, Image.FORMAT_RGBA8)
	_tile(ar, ncg, 0, 0, 0, false, false)
	_tile(ar, ncg, 1, 0, 8, false, false)
	_arrow_r = ImageTexture.create_from_image(ar)
	ar.flip_x()
	_arrow_l = ImageTexture.create_from_image(ar)
	var ai := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for k in 4:
		_tile(ai, ncg, 68 + k, 8 * (k % 2), 8 * (k / 2), false, false)
	_a_tex = ai
	_text = Sprite2D.new()
	_text.centered = false
	_text.visible = false
	add_child(_text)
	_redraw()
	_frame.scale = Vector2.ONE * SCALES[0]
	PortSound.se("SE_SYS_WINDOW_OPEN")


func _tile(img: Image, ncg: PackedByteArray, t: int, x0: int, y0: int, fx: bool, fy: bool) -> void:
	for y in 8:
		for x in 8:
			var v := (ncg[t * 32 + y * 4 + x / 2] >> (4 * (x & 1))) & 15
			if v == 0:
				continue
			var c := Color(0, 0, 0, 0.6) if v == 1 else Color(1, 1, 1, 0.6)
			if t <= 1:
				c = Color.WHITE
			elif t >= 68:   # botón A: blanco con la letra negra, opaco
				c = Color.WHITE if v == 15 else Color.BLACK
			img.set_pixel(x0 + (7 - x if fx else x), y0 + (7 - y if fy else y), c)


func _box_image(ncg: PackedByteArray) -> Image:
	var w := BOX.size.x
	var h := BOX.size.y
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	# las esquinas (20) y los bordes (21 arriba, 24 izquierda) se reflejan; el resto es relleno (25)
	for ty in range(0, h, 8):
		for tx in range(0, w, 8):
			var top := ty == 0
			var bot := ty + 8 >= h
			var lef := tx == 0
			var rig := tx + 8 >= w
			var t := 25
			if (top or bot) and (lef or rig):
				t = 20
			elif top or bot:
				t = 21
			elif lef or rig:
				t = 24
			var x0 := mini(tx, w - 8)
			var y0 := mini(ty, h - 8)
			_tile(img, ncg, t, x0, y0, rig, bot)
	return img


func _redraw() -> void:
	var img := Image.create(256, 192, false, Image.FORMAT_RGBA8)
	var f := NitroFont.shared()
	if f:
		var y0 := 59 if not _options.is_empty() else 88 - (_lines.size() - 1) * NitroFont.LINE / 2
		for i in _lines.size():
			var ln := _lines[i]
			f.draw(img, ln, (256 - f.width(ln)) / 2, y0 + NitroFont.LINE * i)
		if _a_icon:
			img.blend_rect(_a_tex, Rect2i(0, 0, 16, 16), Vector2i(207, 127))
		var cx := [80, 175]
		for k in _options.size():
			var o: String = _options[k]
			var w := f.width(o)
			var x0: int = cx[k] - w / 2
			f.draw(img, o, x0, 126)
			if k == _sel:
				img.blend_rect(_arrow_r.get_image(), Rect2i(0, 0, 8, 16), Vector2i(x0 - 12, 125))
				img.blend_rect(_arrow_l.get_image(), Rect2i(0, 0, 8, 16), Vector2i(x0 + w + 4, 125))
	_text.texture = ImageTexture.create_from_image(img)


## Entrada (la pasa el mapa): izquierda/derecha cambian, A acepta, B = No.
func input(action: String) -> void:
	if _t < SCALES.size() or _closing >= 0 or _saving >= 0:
		return
	if _a_icon:
		if action == "ui_accept":
			PortSound.se("SE_SYS_DECIDE")
			_sel = 0
			_close()
		return
	if save_mode and action == "ui_accept" and _sel == 0:
		PortSound.se("SE_SYS_DECIDE")
		_lines = PackedStringArray([message(11)])
		_options = []
		_saving = 130
		_redraw()
		saving.emit()
		return
	if action in ["ui_left", "ui_right"] and _options.size() > 1:
		var n := 0 if action == "ui_left" else 1
		if n != _sel:
			_sel = n
			PortSound.se("SE_SYS_CURSOR")
			_redraw()
	elif action == "ui_accept":
		PortSound.se("SE_SYS_DECIDE")
		_close()
	elif action == "ui_cancel":
		_sel = _options.size() - 1 if _options.size() > 1 else 0
		PortSound.se("SE_SYS_BACK")
		_close()


func _close() -> void:
	_closing = 0
	_text.visible = false
	PortSound.se("SE_SYS_WINDOW_CLOSE")


func _physics_process(_d: float) -> void:
	if _closing >= 0:
		_closing += 1
		var k: int = SCALES.size() - 1 - _closing
		if k < 0:
			closed.emit(0 if _a_icon else (_sel if _options.size() > 1 else 1))
			queue_free()
			return
		_frame.scale = Vector2.ONE * SCALES[k]
		return
	if _saving > 0:
		_saving -= 1
		if _saving == 0:
			_saving = -1
			_lines = PackedStringArray([message(12)])
			_a_icon = true
			_redraw()
		return
	_t += 1
	if _t < SCALES.size():
		_frame.scale = Vector2.ONE * SCALES[_t]
	elif _t == SCALES.size():
		_text.visible = true
