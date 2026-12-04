class_name PortMegaMeter
extends Node2D
## Medidor de Mega Mario con los gráficos originales de `uiStudio/UI_O_1P_game_in_u_ncg.bin`
## (objetos de 32×16, paleta 1): fondo negro (tiles 88 y 96) y 5 casillas (tile 104 vacía,
## 21 estados de llenado cada 8 tiles hasta la 264). Posiciones ajustadas píxel a píxel a una
## captura del original: casillas en x = 70 + 23·i, y = 3 (pantalla de la DS).

const NCG := "/uiStudio/UI_O_1P_game_in_u_ncg.bin"
const NCL := "/uiStudio/UI_O_1P_game_in_o_ud_ncl.bin"
const CELLS := 5
const STEPS := 20          # estados de llenado por casilla (21 imágenes: 0..20)
const PER_STEP := 1        # cosas destruidas por estado (sin medir)
var value := 0
var _frames := []
var _cells := []


func _ready() -> void:
	var g := NdsRom.lz77(RomStore.get_file(NCG))
	var p := NdsRom.lz77(RomStore.get_file(NCL))
	if g.is_empty():
		return
	for x in [72, 104, 136, 161]:
		_add(PortHud.obj4(g, p, 96 * 32, 32, 16, 1), Vector2(x, 4))
		_add(PortHud.obj4(g, p, 88 * 32, 32, 16, 1), Vector2(x, 2))
	for f in STEPS + 1:
		_frames.append(PortHud.obj4(g, p, (104 + f * 8) * 32, 32, 16, 1))
	for i in CELLS:
		_cells.append(_add(_frames[0], Vector2(70 + 23 * i, 3)))


func _add(tex: Texture2D, pos: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = pos
	add_child(s)
	return s


func set_value(v: int) -> void:
	if v == value or _cells.is_empty():
		return
	value = v
	var steps := v / PER_STEP
	for i in CELLS:
		_cells[i].texture = _frames[clampi(steps - i * STEPS, 0, STEPS)]
