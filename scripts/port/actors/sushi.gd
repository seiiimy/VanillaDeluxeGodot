class_name PortSushi
extends PortEnemy
## Sushi, el tiburón (sprite 67), y su generador (sprite 247, clase interna Spawner).
## Modelo `enemy/hojiro.nsbmd`, animación `swim` (hojiro.nsbca).
## Datos (spritedb de NSMBHD): nibble 11 (byte 2 bajo) = movimiento: 0 ida y vuelta, 2 el del
## generador, 3 el del nivel; nibble 8 (byte 3 alto) = velocidad.
## Movimiento (APROXIMADO, no medido):
## - 0: ida y vuelta ±64 px alrededor de su punto a 0,5 px/f.
## - 2: cruza la pantalla en línea recta hacia el lado de Mario a 1,25 px/f y desaparece al salir.
## - 3: va hacia Mario a 1 px/f acercándose a su altura (0,25 px/f); si se pasa 96 px, da la vuelta.
## No se puede pisar; lo derriban los proyectiles, la estrella y Mega Mario (+200).

var movement := 3
var speed_sel := 0
var _vx := 0.0
var _center := 0.0


func setup(data: PackedByteArray) -> void:
	movement = data[2] & 15
	speed_sel = data[3] >> 4


func _setup() -> void:
	stompable = false
	hit_box = Rect2(-22, -16, 44, 14)
	_center = position.x
	view = add_model("/enemy/hojiro.nsbmd", "/enemy/hojiro.nsbca", "swim")


func _face() -> void:
	if view:
		view.yaw = PI / 2.0 * dir


func _on_activate() -> void:
	_face()


func _speed() -> float:
	var base := 1.25 if movement == 2 else (0.5 if movement == 0 else 1.0)
	return base * (1.0 + 0.25 * speed_sel)


func _step() -> void:
	var m := mario()
	match movement:
		0:
			position.x += dir * _speed()
			if absf(position.x - _center) > 64.0:
				dir = -dir
				_face()
		2:
			position.x += dir * _speed()
			if not on_screen(64.0):
				queue_free()
		_:
			if m:
				if (m.global_position.x - global_position.x) * dir < -96.0:
					dir = -dir
					_face()
				position.y = move_toward(position.y, m.global_position.y - 2.0, 0.25)
			position.x += dir * _speed()
			if not on_screen(200.0):
				position = _spawn_pos
				active = false


func _on_defeat() -> void:
	PortSound.se("SE_EMY_KAME_HIT_1")


func debug_state() -> String:
	return "Sushi(m%d %s d%d)" % [movement, global_position.round(), dir]


## Generador de Sushi (sprite 247): con Mario en su zona (nibble 8-9 = byte 3, la zona del nivel)
## lanza un Sushi (movimiento 2) desde el borde de la pantalla a la altura de Mario.
## APROXIMADO: las zonas del nivel no están en los datos del port, así que se activa mientras Mario
## está a menos de una pantalla en horizontal del generador; uno cada 240 f, como mucho 1 a la vez.
class Spawner extends Node2D:
	const EVERY := 240
	var _t := 120
	var _last: Node = null

	func _physics_process(_d: float) -> void:
		var w := get_parent()
		var m = w.get("mario") if w else null
		if m == null or not is_instance_valid(m) or m.state == PortMario.State.DEAD:
			return
		if absf(m.global_position.x - global_position.x) > 256.0:
			return
		if _last and is_instance_valid(_last):
			return
		_t += 1
		if _t < EVERY:
			return
		_t = 0
		var cam := get_viewport().get_camera_2d()
		var l: float = cam.ds_left() if cam and cam.has_method("ds_left") else m.global_position.x - 128.0
		var from_right: bool = m.velocity.x >= 0.0
		var s := PortSushi.new()
		s.movement = 2
		s.dir = -1 if from_right else 1
		s.position = Vector2(l + 256.0 + 40.0 if from_right else l - 40.0, m.global_position.y - 4.0)
		s.uses_spawn_window = false
		w.add_child(s)
		s._face()
		_last = s
