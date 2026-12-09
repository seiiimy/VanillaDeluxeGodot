class_name PortBillBlaster
extends StaticBody2D
## Cañón de Bill (sprite 27 → objectID 248, BulletBillBlaster de NSMB-Code-Reference).
## Piezas: /enemy/I_killer_houdai (cañón), I_killer_black (cuerpo), I_killer_ashiba (pie).
## Datos: nybble 10 = piezas de cuerpo extra (0-15). El pie ocupa la casilla del sprite y el cañón
## queda encima: la bala sale del centro de la casilla del cañón (MEDIDO: blaster (63,23) → bala en
## y = 360 = casilla 22,5).
## MEDIDO (tools/emu/observar.py B09_2): dispara hacia Mario (ShootDirection Auto) cada 265-302 f;
## no dispara si Mario está a menos de ~153 px (dispara con 156, no con 150).
## APROXIMADO: la espera entre 265 y 302 f se toma al azar; la primera, igual.

const BULLET := preload("res://scripts/port/actors/bullet_bill.gd")
const MIN_DIST := 153.0
## APROXIMADO (B09_2): el cañón a 188 px por delante de la pantalla dispara; el que queda a 84 px
## por detrás, no (el original borra los actores que deja atrás).
const ACT_BEHIND := 64.0
const ACT_AHEAD := 256.0
const WAIT_MIN := 265
const WAIT_MAX := 302
var height := 0
var _cool := 0
var _views: Array = []


func setup(data: PackedByteArray, _p: Dictionary) -> void:
	height = PortActors.nybble(data, 10)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var total := 2 + height
	var sh := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(16, 16 * total)
	sh.shape = r
	sh.position = Vector2(0, -8 * total)
	add_child(sh)
	# Pie en la casilla del sprite, cuerpos encima y el cañón arriba (origen = centro inferior
	# de la casilla del sprite, como lo coloca PortActors.spawn).
	_piece("/enemy/I_killer_ashiba.nsbmd", 0)
	for i in height:
		_piece("/enemy/I_killer_black.nsbmd", -1 - i)
	_piece("/enemy/I_killer_houdai.nsbmd", -1 - height)
	_cool = randi_range(WAIT_MIN, WAIT_MAX)


func _piece(path: String, row: int) -> void:
	var mdl := RomStore.get_model(path)
	if mdl == null:
		return
	var v := PortNitroSprite.new()
	v.setup(mdl, null)
	v.position = Vector2(0, 16 * row - v._min_y)
	add_child(v)
	_views.append(v)


func _physics_process(_delta: float) -> void:
	var w := get_parent()
	var m = w.get("mario") if w else null
	if m == null or not is_instance_valid(m):
		return
	if m.state == PortMario.State.PIPE:
		return
	_cool -= 1
	if _cool > 0:
		return
	var cx := global_position.x
	var dx: float = m.global_position.x - cx
	var cam := get_viewport().get_camera_2d()
	var l: float = cam.ds_left() if cam and cam.has_method("ds_left") else m.global_position.x - 128.0
	if absf(dx) < MIN_DIST or cx < l - ACT_BEHIND or cx > l + 256.0 + ACT_AHEAD:
		_cool = 1
		return
	_cool = randi_range(WAIT_MIN, WAIT_MAX)
	var b: PortEnemy = BULLET.new()
	var d := 1 if dx > 0 else -1
	b.dir = d
	b.position = Vector2(cx, global_position.y - 24.0 - 16.0 * height)
	w.add_child(b)
	b.launch(d)
	PortSound.se("SE_EMY_KILLER_SHOT")
