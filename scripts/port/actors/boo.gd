class_name PortBoo
extends PortEnemy
## Boo (sprite 38 → objectID 41, ov71/boo.hpp de NSMB-Code-Reference), tipo Boo normal.
## Gráfico: /obj/I_teresa256_ncg.bin, paleta 1 de /obj/I_enemy_ncl.bin, 6 cuadros de 32×32
## (16 casillas seguidas cada uno): 0-2 mueve los brazos, 3 se tapa la cara, 4-5 se gira.
## MEDIDO (tools/refconst.py boo, SpeedType Boo = índice 0): persigue con 0,0078 px/f² hasta
## 0,625 px/f en x y en y; waveFrameIDs 0,1,2,1 cada 8 f; turnFrameIDs 4,5,6,0 cada 2 f
## (el 6 = el 4 ya con el nuevo sentido). Nace 8 px por encima del pie de su casilla (spawnPositionCentered).
## APROXIMADO: se tapa y frena con la misma aceleración cuando Mario lo mira; caja 20×20;
## sin el vaivén (bobTimer) porque falta su amplitud.

const NCG := "/obj/I_teresa256_ncg.bin"
const NCL := "/obj/I_enemy_ncl.bin"
const VMAX := 0.625
const ACC := 32.0 / 4096.0
const WAVE := [0, 1, 2, 1]
const TURN := [4, 5, 4, 0]  # el 6 del original = el 4 ya con el nuevo sentido
var _spr2 := Sprite2D.new()
var _tex: Array = []
var _v := Vector2.ZERO
var _face := -1
var _turn := -1
var _anim_t := 0
var _wave_i := 0
var _shy := false


func _setup() -> void:
	stompable = false
	projectile_immune = true
	uses_spawn_window = true
	hit_box = Rect2(-10, -10, 20, 20)
	position.y -= 8.0
	for f in 6:
		_tex.append(RomStore.get_obj_sprite(NCG, f * 16, 4, 4, NCL, 1))
	_spr2.texture = _tex[0]
	add_child(_spr2)


func _on_activate() -> void:
	var m := mario()
	if m:
		_face = 1 if m.global_position.x > global_position.x else -1
	_show(0)


func _show(frame: int) -> void:
	_spr2.texture = _tex[frame]
	# El dibujo mira a la izquierda.
	_spr2.flip_h = _face > 0


func _step() -> void:
	var m := mario()
	if m == null:
		return
	var mc := m.global_position + Vector2(0, -8)
	var side := 1 if mc.x > global_position.x else -1
	var shy := m.facing == -side
	if shy != _shy and not shy and on_screen():
		PortSound.se("SE_EMY_FO_CHASE")
	_shy = shy
	if _turn < 0 and side != _face and not shy:
		_turn = 0
		_anim_t = 0
	if shy:
		_v.x = move_toward(_v.x, 0.0, ACC)
		_v.y = move_toward(_v.y, 0.0, ACC)
	else:
		_v.x = move_toward(_v.x, VMAX * side, ACC)
		_v.y = move_toward(_v.y, VMAX * (1 if mc.y > global_position.y else -1), ACC)
	position += _v
	_anim_t += 1
	if _turn >= 0:
		if _anim_t >= 2:
			_anim_t = 0
			_turn += 1
			if _turn == 2:
				_face = side
			if _turn >= TURN.size():
				_turn = -1
		if _turn >= 0:
			_show(TURN[_turn])
			return
	if shy:
		_show(3)
	else:
		if _anim_t >= 8:
			_anim_t = 0
			_wave_i = (_wave_i + 1) % WAVE.size()
		_show(WAVE[_wave_i])
