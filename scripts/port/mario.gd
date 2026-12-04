class_name PortMario
extends CharacterBody2D
## Mario con física estilo NSMB DS (1 bloque = 16 px, valores en px/s a 60 FPS).
## Caminar/correr con inercia y derrape, salto variable según velocidad, agacharse,
## golpe de trasero (ground pound), salto de pared, pisotón y Superchampiñón.

signal died
signal dying
signal shrunk
signal grew
signal pipe_done

const F := 60.0  # fotogramas por segundo del original
# Valores medidos en el juego original (melonDS), en px/fotograma y px/fotograma².
const WALK_MAX := 1.5 * F
const RUN_MAX := 3.0 * F
const ACCEL_LOW := 0.0703125      # hasta 0,5 px/f
const ACCEL_WALK := 0.03515625    # caminando por encima de 0,5
const ACCEL_RUN := 0.04296875     # corriendo, de 0,5 a 1,5
const ACCEL_RUN_FAST := 0.03125   # corriendo, de 1,5 a 2,25
const OVER_LIMIT_DECEL := 0.0234375
const ACCEL_RUN_TOP := 0.0234375  # corriendo, de 2,25 a 3,0 (medido en una partida completa)
const FRICTION := 0.03515625      # sin pulsar dirección
const SKID := 0.1875              # dirección contraria al movimiento
const JUMP_V := 3.65625           # salto parado
const JUMP_V_FAST := 3.90625      # salto con velocidad (>= 1,5 px/f)
const JUMP_V_DOUBLE := 3.9375
const JUMP_V_MID := 3.78125      # salto a 1,0-1,5 px/f
const DOUBLE_WINDOW := 9
const G_HOLD := 0.0625            # subiendo con salto pulsado y vy > 2,5
const G_MID := 0.25               # subiendo pulsado con vy > 1,5, o cayendo con vy > -2
const G_HIGH := 0.34375           # resto de casos
const MAX_FALL := 4.0
const WALL_SLIDE := 2.5 * F   # medido: deslizando por la pared cae a 2,5 px/f como máximo
const WALL_JUMP_X := 2.0 * F
const WALL_JUMP_Y := 3.6 * F
const POUND_SPEED := 6.0 * F
const STOMP_BOUNCE := 3.9375 * F
const STOMP_BOUNCE_HOLD := 4.2 * F
const COYOTE := 5.0 / F
const JUMP_BUFFER := 6.0 / F

enum Size { SMALL, BIG }
enum State { NORMAL, POUND_SPIN, POUND_FALL, WALL_SLIDE, DEAD, GOAL, GROWING, PIPE, MEGA_GROW, MEGA_SHRINK }
var _state_frames := 0

var size := Size.SMALL
var state := State.NORMAL
var facing := 1
var crouching := false
var invulnerable := 0.0
var input_enabled := true
var _coyote := 0.0
var _buffer := 0.0
var _jump_held := false
var _state_t := 0.0
var _anim_t := 0.0
var _shape := CollisionShape2D.new()
var _rect := RectangleShape2D.new()
# Medido en el original: los sensores laterales están a ±7 px pero empiezan 4 px por encima de
# los pies; abajo solo hay un pie de ±3 px (así sube a los bordes de bloque y choca con paredes a 7 px).
var _foot := CollisionShape2D.new()
var _foot_rect := RectangleShape2D.new()
var _head := CollisionShape2D.new()
var _head_rect := RectangleShape2D.new()
const FOOT_H := 4.0
const SIDE_LOW := 4.0
const SIDE_HIGH := 12.0
var _wall_dir := 0
var view: Node2D
var double_jump := false          # el salto actual es un doble salto (para la animación)
var triple_jump := false
var _landed_from_triple := false
var bounced := false  # medido: segundo pisotón seguido sin tocar el suelo → animación `jump_b`
var _air_stomps := 0  # medido: tras el triple salto el siguiente es un salto normal
var _landed_from_double := false
var _air_frames := 0  # para no contar como aterrizaje un fotograma suelto sin suelo
const JUMP_V_TRIPLE := 4.1375
const TRIPLE_WINDOW := 7  # medido: tras un doble salto, 7 fotogramas dan triple; 9 ya es un salto normal
var _landed_ticks := 999
var _was_air := false
# Tuberías (medido en el original): Mario se desliza 0,75 px/f, dibujado detrás del terreno.
const PIPE_SPEED := 0.75
var pipe_walk := false            # true en tuberías laterales (animación de andar)
var _pipe_vel := Vector2.ZERO
var _pipe_left := 0.0
var _pipe_wait := 0
var _pipe_center := NAN
# Mega Mario (medido en el original, partida 4 con el Megachampiñón del 1-1):
# - Al cogerlo, el juego se para 97 fotogramas: la escala del modelo pasa de 1 a 7 a 0,08813 por
#   fotograma (empieza 2 fotogramas después) y se queda en 7; al acabar, +1000 puntos.
# - Dura 840 fotogramas. Luego el juego se para 62 fotogramas y la escala baja a 2 (Mario grande)
#   a 0,08325 por fotograma (empieza 3 fotogramas después).
# - Caja de 105 px de alto y ±24 de ancho (RAM). Acelera 0,0703 hasta 0,5 px/f y después 0,04296875
#   hasta 3,0. Salto 7,25 px/f (7,28125 a 3,0), gravedad 0,25 mientras sube con el salto pulsado y
#   vy > 2,5; si no, 0,34375. Cae a más de 4 px/f.
const MEGA_GROW_FRAMES := 97
const MEGA_GROW_RATE := 0.08813
const MEGA_FRAMES := 840
const MEGA_SHRINK_FRAMES := 62
const MEGA_SHRINK_RATE := 0.08325
const MEGA_ACCEL := 0.04296875
const MEGA_JUMP := 7.25
const MEGA_JUMP_FAST := 7.28125
const MEGA_MAX_FALL := 8.0
const MEGA_H := 105.0
const MEGA_HALF_W := 24.0
var mega_frames := 0
var mega_meter := 0  # cosas destruidas siendo Mega (para el medidor)
var _mega_land_y := NAN
var _mega_sink := 0
var _mega_broken := []
var model_scale := 1.0     # escala del modelo como en la RAM del original (pequeño 1, grande 2, mega 7)
signal mega_freeze(frames: int)
signal mega_done
signal mega_done_music


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 3.5  # menor que el pie (4 px): solo el pie se pega al suelo
	floor_max_angle = deg_to_rad(50)
	floor_constant_speed = true
	safe_margin = 0.002
	_shape.shape = _rect
	add_child(_shape)
	_foot.shape = _foot_rect
	add_child(_foot)
	_head.shape = _head_rect
	add_child(_head)
	_apply_hitbox()
	add_to_group("player")


## Multiplicador de tamaño del modelo respecto a su tamaño normal (1 fuera de Mega).
func mega_scale() -> float:
	if state != State.MEGA_GROW and state != State.MEGA_SHRINK and mega_frames <= 0:
		return 1.0
	return model_scale / 2.0


func _apply_hitbox() -> void:
	var h := 16.0 if size == Size.SMALL or crouching or in_shell else 26.0  # pequeño: medido 16 px (choca con el techo a 16 px de los pies)
	var k := 1.0
	if mega_frames > 0:
		# Caja de Mega Mario medida en la RAM: 105 px de alto, ±24 px.
		_rect.size = Vector2(MEGA_HALF_W * 2.0, MEGA_H - FOOT_H * 2.0)
		_shape.position = Vector2(0, -MEGA_H / 2.0)
		_head_rect.size = Vector2(MEGA_HALF_W, FOOT_H)
		_head.position = Vector2(0, -(MEGA_H - FOOT_H / 2.0))
		_foot_rect.size = Vector2(MEGA_HALF_W * 2.0 - 8.0, FOOT_H)
		_foot.position = Vector2(0, -FOOT_H / 2.0)
		return
	# Lados ±7 entre el pie y la cabeza; cabeza ±5 y pie ±3 (4 px cada uno).
	# Medido (Mario pequeño): el sensor lateral de ±7 px va de 4 a 12 px sobre los
	# pies (choca con el lateral de un bloque solo cuando la franja lo toca).
	var lo := SIDE_LOW if size == Size.SMALL and not crouching and not in_shell else FOOT_H
	var hi := SIDE_HIGH if size == Size.SMALL and not crouching and not in_shell else h - FOOT_H
	_rect.size = Vector2(14 * k, (hi - lo) * k)
	_shape.position = Vector2(0, -(lo + (hi - lo) / 2.0) * k)
	_head_rect.size = Vector2(1.5 * k, FOOT_H * k)  # medido: el techo se toca con ±0,75 px de cabeza (entre 0,05 y 0,97)
	_head.position = Vector2(0, -(h - FOOT_H / 2.0) * k)
	_foot_rect.size = Vector2(8 * k, FOOT_H * k)  # medido: pie de ±4 px (bordes y pendientes)
	_foot.position = Vector2(0, -FOOT_H / 2.0 * k)


func height() -> float:
	return _rect.size.y + _foot_rect.size.y + _head_rect.size.y


var frame_start_pos := Vector2.ZERO


func _physics_process(delta: float) -> void:
	frame_start_pos = global_position
	_anim_t += delta
	if mega_frames > 0 and state != State.DEAD:
		mega_frames -= 1
		if mega_frames == 0:
			_start_mega_shrink()
	if invulnerable > 0.0:
		invulnerable -= delta
	match state:
		State.DEAD:
			# Medido en el original: 30 fotogramas quieto y después salto de 3,25 px/f con
			# gravedad 0,0625 (vy > 2,5), 0,25 (vy > 0,5), 0,046875 cerca de la cima y 0,34375.
			_state_t += delta
			_state_frames += 1
			var tick := int(round(_state_t * F))
			if _pit_death:
				# Caída al vacío: Mario se queda donde cayó (medido, partida 5).
				if _state_frames >= DEATH_WIPE_PIT:
					died.emit()
					set_physics_process(false)
				return
			if tick > 30:
				var vy := -velocity.y / F
				if tick == 31:
					vy = 3.25
				else:
					var g := 0.34375
					if vy > 2.5:
						g = 0.0625
					elif vy > 0.5:
						g = 0.25
					elif vy > -0.55:
						g = 0.046875
					vy = maxf(vy - g, -MAX_FALL)
				velocity.y = -vy * F
				position.y -= vy
			# Medido: la cortina de Bowser empieza 118 fotogramas después de morir por un enemigo
			# (131 tras caer al vacío).
			if _state_frames >= DEATH_WIPE_ENEMY:
				died.emit()
				set_physics_process(false)
			return
		State.MEGA_GROW:
			_state_frames += 1
			if _state_frames >= 2:
				model_scale = minf(model_scale + MEGA_GROW_RATE, 7.0)
			if _state_frames >= MEGA_GROW_FRAMES:
				state = State.NORMAL
				model_scale = 7.0
				mega_frames = MEGA_FRAMES
				_apply_hitbox()
				var w := get_parent()
				if w and w.has_method("add_score"):
					w.add_score(1000)  # medido: los 1000 puntos llegan al acabar la transformación
			queue_redraw()
			return
		State.MEGA_SHRINK:
			_state_frames += 1
			if _state_frames >= 3:
				model_scale = maxf(model_scale - MEGA_SHRINK_RATE, 2.0)
			if _state_frames >= MEGA_SHRINK_FRAMES:
				state = State.NORMAL
				model_scale = 2.0
				mega_done.emit()
			queue_redraw()
			return
		State.GROWING:
			_state_t += delta
			if _state_t > 0.5:
				state = State.NORMAL
			queue_redraw()
			return
		State.GOAL:
			_goal_step(delta)
			queue_redraw()
			return
		State.PIPE:
			_pipe_step()
			return

	var axis := 0.0
	var down := false
	var jump_pressed := false
	var run := false
	if input_enabled:
		axis = Input.get_axis("move_left", "move_right")
		down = Input.is_action_pressed("move_down")
		jump_pressed = Input.is_action_just_pressed("jump")
		_jump_held = Input.is_action_pressed("jump")
		run = Input.is_action_pressed("run")
	if absf(axis) < 0.3:
		axis = 0.0
	input_axis = axis
	if throw_t > 0:
		throw_t -= 1
	if _throw_cool > 0:
		_throw_cool -= 1
	if _fb_delay > 0:
		_fb_delay -= 1
		if _fb_delay == 0 and (fire or ice) and state == State.NORMAL:
			_spawn_fireball()
	_leaf_input()
	if (fire or ice) and input_enabled and Input.is_action_just_pressed("run") and state == State.NORMAL and not crouching \
			and _throw_cool == 0 and get_tree().get_nodes_in_group("iceballs" if ice else "fireballs").size() < MAX_FIREBALLS:
		# Medido: la bola aparece 4 fotogramas después de pulsar; otro lanzamiento hace falta
		# esperar 6 fotogramas; animación `fire_at` (20 f) en el suelo y `firejmp` (12 f) en el aire.
		_fb_delay = 4
		_throw_cool = 6
		throw_air = not is_on_floor()
		throw_t = 12 if throw_air else 20

	var on_floor := (is_on_floor() or _virtual_floor) and _ledge_hold == 0
	_coyote = COYOTE if on_floor else maxf(0.0, _coyote - delta)
	_buffer = JUMP_BUFFER if jump_pressed else maxf(0.0, _buffer - delta)

	# Agacharse (solo en suelo); Mario pequeño también se agacha pero no cambia hitbox.
	var want_crouch := on_floor and down and state == State.NORMAL and not in_shell
	if want_crouch != crouching:
		crouching = want_crouch
		if not crouching and size == Size.BIG and _blocked_above():
			crouching = true
		_apply_hitbox()

	_shell_step(run, jump_pressed, on_floor, axis)

	match state:
		State.POUND_SPIN:
			velocity = Vector2.ZERO
			_state_t += delta
			if _state_t > 0.25:
				state = State.POUND_FALL
				velocity.y = POUND_SPEED
		State.POUND_FALL:
			velocity.x = 0.0
			velocity.y = POUND_SPEED
		_:
			# Medido: el fotograma en que salta ya no frena como en el suelo.
			var jumping_now := on_floor and jump_pressed
			_move_horizontal(axis, run, on_floor and not jumping_now, delta)
			_gravity_and_jumps(axis, down, on_floor, delta)

	if mega_frames > 0:
		_mega_smash()
	var pre_velocity := velocity
	var pre_y := position.y
	var was_floor := (is_on_floor() or _virtual_floor) and _ledge_hold == 0
	_step_top = NAN
	# Medido: en el aire el original mueve primero en vertical y después comprueba las paredes
	# a la nueva altura (pasa rozando bordes de bloques que un movimiento diagonal tocaría).
	if not was_floor:
		var vy_frame := velocity.y / F
		# Medido: los sensores laterales solo frenan en horizontal; en vertical cuentan cabeza y pie.
		_shape.disabled = true
		var vc := move_and_collide(Vector2(0, vy_frame))
		_shape.disabled = false
		var landed := false
		if vc:
			if vc.get_normal().y > 0.6 and vy_frame < 0.0:
				_head_collider = vc.get_collider()
				velocity.y = 0.0
			elif vc.get_normal().y < -0.6 and vy_frame > 0.0:
				landed = true
		var keep_vy := velocity.y
		velocity.y = 0.0
		# Medido: el sensor de la cabeza solo sirve para el techo, no choca de lado.
		_head.disabled = true
		_step_up()
		var stepped := not is_nan(_step_top)
		_air_wall = false
		if not stepped and velocity.x != 0.0 and keep_vy > 0.0:
			# Medido (partida 3, contra una tubería): cayendo, si el avance metería el sensor lateral
			# en una pared, no se pega a ella: la velocidad queda en 0,0703 px/f durante 6 fotogramas
			# (como el choque con un borde). Subiendo sí se pega a la pared (fotograma 162).
			var wc := move_and_collide(Vector2(velocity.x / F, 0.0), true)
			# Solo si la pared toca la parte baja del sensor lateral: a 12 px sobre los pies está
			# libre (partida 3). Si la pared cubre todo el sensor, se pega a ella (partida 1, f. 817).
			var upper := global_position + Vector2(velocity.x / F + signf(velocity.x) * 7.5, -SIDE_HIGH)
			var pq := PhysicsPointQueryParameters2D.new()
			pq.position = upper
			pq.collision_mask = 1
			pq.exclude = [get_rid()]
			# Y solo si se metería bastante (2,7 px en la tubería; 0,19 px en la escalera de la partida 2 se pega).
			if wc and absf(wc.get_normal().x) > 0.6 and absf(velocity.x / F) - absf(wc.get_travel().x) > 1.5 \
					and get_world_2d().direct_space_state.intersect_point(pq, 1).is_empty():
				velocity.x = signf(velocity.x) * ACCEL_LOW * F
				_land_lock = 5
				_air_wall = true
		var snap := floor_snap_length
		floor_snap_length = 0.0
		move_and_slide()
		floor_snap_length = snap
		_head.disabled = false
		# Medido (fotograma 1218 de la partida): si tras avanzar la cabeza queda metida en un
		# bloque, el original baja a Mario hasta que la cabeza toca su parte de abajo y lo
		# cuenta como golpe desde abajo (sale la moneda).
		keep_vy = _push_head_down(keep_vy)
		if stepped:
			# Medido: al caer sobre el borde de un bloque, el original lo sube encima, termina
			# el avance de ese fotograma y anula la velocidad horizontal (como un choque).
			# En el final de una pendiente no hay choque (el escalón es solo de la aproximación).
			# Si los pies venían por encima o a menos de 1 px por debajo del borde, es un aterrizaje
			# normal (medido: 0,45 px aterriza; 1,09 px choca).
			if keep_vy > 0.0 and not landed and pre_y > _step_top + 1.0 and not _on_slope_edge():
				velocity.x = 0.0
				_land_lock = 6
			landed = landed or keep_vy > 0.0
		if landed:
			velocity.y = 0.0
			apply_floor_snap()
			if not is_on_floor():
				# move_and_collide ya apoyó los pies: registrar el suelo.
				velocity.y = 1.0
				move_and_slide()
				velocity.y = 0.0
		else:
			velocity.y = keep_vy
	else:
		_head.disabled = true
		_step_up()
		var full_vx := velocity.x
		velocity.x *= _slope_cos
		var snap2 := floor_snap_length
		if _ledge_hold > 0:
			floor_snap_length = 0.0
		move_and_slide()
		floor_snap_length = snap2
		if _slope_cos < 1.0 and velocity.x != 0.0:
			velocity.x = full_vx
		_head.disabled = false
	if not is_nan(_step_top):
		position.y = _step_top
	# El original mira el suelo en la posición final (Godot cuenta el roce durante el movimiento).
	# Medido: para seguir de pie en un borde basta con ±5 px; para aterrizar, el pie es de ±3 px.
	var floor_now := is_on_floor() and test_move(global_transform, Vector2(0, 1.0))
	_virtual_floor = false
	if was_floor and not floor_now and pre_velocity.y >= 0.0 and _floor_probe(5.0):
		_virtual_floor = true
		floor_now = true
		position.y = pre_y
		velocity.y = 0.0
	if was_floor and not floor_now and pre_velocity.y >= 0.0 and state == State.NORMAL and _ledge_hold == 0:
		position.y = pre_y + 2.34375
		velocity.y = 0.34375 * F
		_ledge_hold = 4
		_air_was_jump = false
	_air_wall_prev = int(signf(pre_velocity.x)) if _air_wall else 0
	if not is_nan(_mega_land_y):
		if position.y > _mega_land_y:
			position.y = _mega_land_y
		velocity.y = 0.0
		_mega_sink = 4
		_mega_land_y = NAN
	# Medido (partida 3): empujando una pared la velocidad horizontal vuelve a 0 cada fotograma.
	# (Solo si la pared sigue ahí en la posición final: el original no mira el roce del movimiento.)
	if is_on_wall() and velocity.x != 0.0 and signf(get_wall_normal().x) == -signf(velocity.x) \
			and test_move(global_transform, Vector2(signf(velocity.x) * 0.25, 0.0)):
		velocity.x = 0.0
	_after_move(pre_velocity)
	# Medido: los choques con enemigos se comprueban tras moverse (los puntos cuentan en ese
	# fotograma) y el rebote se nota en el movimiento del siguiente.
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_method("touch_test") and e.active:
			e.touch_test(self)
	for c in get_tree().get_nodes_in_group("coins"):
		c.touch_test(self)
	queue_redraw()


func _move_horizontal(axis: float, run: bool, on_floor: bool, _delta: float) -> void:
	# Todo en px/fotograma, como el original (la física corre a 60 Hz).
	var v := velocity.x / F
	var speed := absf(v)
	if in_shell:
		velocity.x = facing * SHELL_SPEED * F
		return
	if crouching:
		velocity.x = move_toward(v, 0.0, FRICTION) * F
		return
	# Derrape al cambiar de sentido corriendo (medido en melonDS: de 3 px/f a la izquierda):
	# primer fotograma −0,1875, luego −0,09375 hasta 0; 9 fotogramas parado (anim `turn`) y
	# 7 fotogramas acelerando 0,25 px/f (anim `trned`); Mario se gira al terminar.
	if skid_state != 0 and (axis == 0.0 or not on_floor or signf(axis) != _skid_dir):
		skid_state = 0
	if axis != 0.0 and skid_state == 2:
		if _skid_t > 0:
			_skid_t -= 1
			velocity.x = 0.0
			return
		skid_state = 3
		_skid_t = 7
	if axis != 0.0 and skid_state == 3:
		v = move_toward(v, _skid_dir * 1.75, 0.25)
		_skid_t -= 1
		if _skid_t <= 0:
			skid_state = 0
			facing = int(_skid_dir)
		velocity.x = v * F
		return
	if axis != 0.0 and skid_state == 1:
		v = move_toward(v, 0.0, SKID / 2.0)
		if v == 0.0:
			skid_state = 2
			_skid_t = 8
		velocity.x = v * F
		return
	if axis != 0.0:
		var dir := signf(axis)
		if on_floor and v != 0.0 and signf(v) != dir and speed > 1.5:
			skid_state = 1
			_skid_dir = dir
			velocity.x = move_toward(v, 0.0, SKID) * F
			return
		facing = 1 if axis > 0 else -1
		var limit := (RUN_MAX if run else WALK_MAX) / F
		if v != 0.0 and signf(v) != dir:
			# Medido (partida 4): en el aire, al empujar hacia el otro lado frena 0,0703 px/f.
			v = move_toward(v, 0.0, SKID if on_floor else ACCEL_LOW)
		elif mega_frames > 0:
			v = move_toward(v, dir * RUN_MAX / F, ACCEL_LOW if speed < 0.5 else MEGA_ACCEL)
		elif speed > limit:
			# Medido: andando por encima de la velocidad máxima frena 0,0234375 px/f por fotograma;
			# en el aire conserva la velocidad (soltar Y en un salto no frena).
			if on_floor:
				v = move_toward(v, dir * limit, OVER_LIMIT_DECEL)
		else:
			var a := ACCEL_LOW
			if speed >= 0.5:
				a = ACCEL_RUN if run else ACCEL_WALK
			if run and speed >= 1.5:
				a = ACCEL_RUN_FAST
			if run and speed >= 2.25:
				a = ACCEL_RUN_TOP
			v = move_toward(v, dir * limit, a)
	elif on_floor:
		v = move_toward(v, 0.0, FRICTION)
	if _land_lock > 0:
		_land_lock -= 1
		v = clampf(v, -ACCEL_LOW, ACCEL_LOW)
	# Pendientes (medido en el 1-1): el original sigue la cuesta con el centro de Mario; cuesta
	# arriba pierde 0,1 px/f de velocidad por fotograma y avanza velocidad·cos(ángulo) en x.
	_slope_cos = 1.0
	if on_floor:
		var n := _slope_normal()
		if n != Vector2.ZERO:
			if absf(v) > 0.0 and signf(v) == -signf(n.x):
				v = move_toward(v, 0.0, 0.1)
			_slope_cos = absf(n.y)
	velocity.x = v * F


func _gravity_and_jumps(axis: float, down: bool, on_floor: bool, _delta: float) -> void:
	# Deslizamiento por pared
	_wall_dir = 0
	if not on_floor and (is_on_wall() or _air_wall_prev != 0) and axis != 0.0 and velocity.y > 0.0:
		var n := get_wall_normal() if is_on_wall() else Vector2(-_air_wall_prev, 0)
		# Medido: no se desliza con el suelo a menos de 16 px por debajo de los pies.
		if signf(n.x) == -signf(axis) and not test_move(global_transform, Vector2(0, 16.0)):
			_wall_dir = int(signf(axis))
	# Medido: al acabarse la pared, el deslizamiento (2,5 px/f) sigue 8 fotogramas más.
	if _wall_dir != 0:
		_slide_linger = 8
		_slide_dir = _wall_dir
	elif _slide_linger > 0 and not on_floor and not test_move(global_transform, Vector2(0, 16.0)):
		_slide_linger -= 1
		_wall_dir = _slide_dir
	else:
		_slide_linger = 0
	state = State.WALL_SLIDE if _wall_dir != 0 else State.NORMAL

	if on_floor:
		if _was_air and _air_frames >= 2:
			_landed_ticks = 0
			_landed_from_double = double_jump
			_landed_from_triple = triple_jump
			bounced = false
			_air_stomps = 0
			double_jump = false
			triple_jump = false
		else:
			_landed_ticks += 1
	_was_air = not on_floor
	_air_frames = 0 if on_floor else _air_frames + 1
	if _buffer > 0.0:
		if _coyote > 0.0:
			var spd := absf(velocity.x) / F
			if mega_frames > 0:
				velocity.y = -(MEGA_JUMP_FAST if spd >= 2.999 else MEGA_JUMP) * F
				double_jump = false
			elif _landed_ticks >= 0 and _landed_ticks <= TRIPLE_WINDOW and spd > 1.5 and not double_jump and _air_was_jump and _landed_from_double:
				# Medido: triple salto (giro) a 4,1375 px/f, mismas reglas de gravedad.
				velocity.y = -JUMP_V_TRIPLE * F
				triple_jump = true
			elif _landed_ticks >= 0 and _landed_ticks <= DOUBLE_WINDOW and spd >= 2.999 and not double_jump and _air_was_jump and not _landed_from_double and not _landed_from_triple:
				# Medido en melonDS: aterrizando a 2,94 px/f sale un salto normal; a 3,0 (carrera máxima), doble.
				velocity.y = -JUMP_V_DOUBLE * F
				double_jump = true
			else:
				# Medido en una partida completa: 3,65625 parado/lento, 3,90625 desde 1,5 px/f
				# y 3,9375 a la velocidad máxima de carrera (3,0 px/f).
				# 3,78125 medido a 1,25 px/f (el umbral de 1,0 no está medido).
				velocity.y = -(JUMP_V_DOUBLE if spd >= 2.999 else (JUMP_V_FAST if spd >= 1.5 else (JUMP_V_MID if spd >= 1.0 else JUMP_V))) * F
				double_jump = false
			if OS.get_environment("JLOG") != "": print("JUMP ", Engine.get_physics_frames() - 9, " spd ", spd, " landed ", _landed_ticks, " dbl ", double_jump, " tri ", triple_jump)
			bounced = false
			_landed_ticks = 999
			_air_was_jump = true
			_buffer = 0.0
			_coyote = 0.0
			# Medido en melonDS: el doble y el triple salto usan el mismo sonido de salto (onda de
			# SE_PLY_JUMP_2) más la voz de Mario: "SE_VOC_MA_THROW_1" en el doble y
			# "SE_VOC_MA_JUMP_03" (¡yahoo!) en el triple. SE_PLY_JUMP_3 no suena en el juego base.
			PortSound.se("SE_PLY_JUMP_2" if (triple_jump or double_jump) else "SE_PLY_JUMP")
			if triple_jump:
				PortSound.se("SE_VOC_MA_JUMP_03")
			elif double_jump:
				PortSound.se("SE_VOC_MA_THROW_1")
		elif state == State.WALL_SLIDE:
			velocity = Vector2(-_wall_dir * WALL_JUMP_X, -WALL_JUMP_Y)
			facing = -_wall_dir
			_buffer = 0.0
			state = State.NORMAL

	if not on_floor and down and Input.is_action_just_pressed("move_down") and state != State.WALL_SLIDE:
		state = State.POUND_SPIN
		_state_t = 0.0
		velocity = Vector2.ZERO
		return

	# Gravedad del original. vy del juego = hacia arriba positiva.
	var vy := -velocity.y / F
	var g := G_HIGH
	if on_floor:
		stomp_chain = 0
	if _no_hold and (not _jump_held or on_floor):
		_no_hold = false
	if vy >= 0.0 and not _no_hold:  # medido: con velocidad 0 exacta cuenta como subida (0,34375)
		if _jump_held and vy > 2.5:
			g = G_HOLD
		elif _jump_held and vy > 1.5:
			g = G_MID
	elif vy > -2.0:
		g = G_MID
	if mega_frames > 0:
		g = G_MID if vy > 2.5 and _jump_held else G_HIGH
		if _mega_sink > 0 and not on_floor:
			_mega_sink -= 1
			vy = 0.0
	if _bonk:
		g = G_HIGH
		_bonk = false
	if _ledge_hold > 0 and not on_floor:
		_ledge_hold -= 1
		g = 0.0
	var max_fall := MEGA_MAX_FALL if mega_frames > 0 else MAX_FALL
	if spring_float:
		if on_floor and vy <= 0.0:
			spring_float = false
		else:
			g = 0.0625 if vy > 0.0 else 0.125
			max_fall = 0.75
	var prev_vy := vy
	vy = maxf(vy - g, -max_fall)
	if leaf and not on_floor and state == State.NORMAL and mega_frames == 0:
		if _jump_held and vy < -LEAF_GLIDE:
			vy = -LEAF_GLIDE  # planeo: cae despacio moviendo la cola
			if _float_snd <= 0:
				PortSound.mod_se("tanookifloat")
				_float_snd = 22  # en MMIM suena con cada vuelta de la animación tanookifly (29 fot. a ×1,3)
	if _float_snd > 0:
		_float_snd -= 1
	if state == State.WALL_SLIDE:
		# Medido: si cae más deprisa que 2,5 px/f, frena 0,34375 px/f por fotograma hasta 2,5.
		if prev_vy < -WALL_SLIDE / F:
			vy = minf(prev_vy + G_HIGH, -WALL_SLIDE / F)
		else:
			vy = maxf(vy, -WALL_SLIDE / F)
	velocity.y = -vy * F


func _after_move(pre: Vector2) -> void:
	# Golpes de cabeza a bloques y golpe de trasero sobre bloques.
	var hit_head := false
	var best = null
	var best_d := INF
	if _head_collider != null:
		hit_head = true
		# Medido (partida 3): rozando el techo casi en el punto más alto (< 1 px/f) no golpea el bloque.
		if _head_collider.has_method("hit_from_below") and pre.y < -1.0 * F:
			best = _head_collider
			best_d = absf(_head_collider.global_position.x - global_position.x)
		_head_collider = null
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var c := col.get_collider()
		if col.get_normal().y > 0.6 and pre.y < 0.0:
			hit_head = true
			if c and c.has_method("hit_from_below"):
				var d := absf(c.global_position.x - global_position.x)
				if d < best_d:
					best_d = d
					best = c
		if col.get_normal().y < -0.6 and state == State.POUND_FALL and c and c.has_method("hit_from_above"):
			c.hit_from_above(self)
	if best:
		best.hit_from_below(self)
	if in_shell:
		for i in get_slide_collision_count():
			var col := get_slide_collision(i)
			if absf(col.get_normal().x) > 0.6 and signf(col.get_normal().x) == -facing:
				var c := col.get_collider()
				if c and c.has_method("hit_from_below"):
					c.hit_from_below(self)  # rompe o golpea el bloque de lado, como en el DS
				facing = -facing  # rebota en la pared
				PortSound.mod_se("shell_kick", "SE_EMY_KAME_HIT_1")
				break
	if hit_head:
		velocity.y = 0.0
		_bonk = true
	if state == State.POUND_FALL and is_on_floor():
		state = State.NORMAL


func _blocked_above() -> bool:
	var params := PhysicsShapeQueryParameters2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(10, 12)
	params.shape = r
	params.transform = Transform2D(0.0, global_position + Vector2(0, -20))
	params.collision_mask = 1
	return not get_world_2d().direct_space_state.intersect_shape(params, 1).is_empty()


# --- Interacciones -----------------------------------------------------------

func is_pounding() -> bool:
	return state == State.POUND_FALL


## Cadena de pisotones (200, 400, 800, 1000, 2000, 4000, 8000…); se reinicia al tocar el suelo.
var stomp_chain := 0
var _no_hold := false

func stomp_points() -> int:
	stomp_chain += 1
	return [200, 400, 800, 1000, 2000, 4000, 8000][mini(stomp_chain - 1, 6)]


## Muelle de salto (sprite 95), medido en A03_1: al pulsar salto encima, el muelle se estira y
## Mario sube 29,0625 px ese fotograma y sale a 5,625 px/f; sube con gravedad 0,0625 (aunque
## suelte el botón) y baja con 0,125 hasta 0,75 px/f como máximo, hasta que toca suelo.
var spring_float := false

func spring_jump(y: float) -> void:
	global_position.y = y
	velocity.y = -5.6875 * F  # aquí la gravedad se aplica antes de mover: primer paso = 5,625
	spring_float = true
	_buffer = 0.0


## Flor de fuego (medido en melonDS, 1-1): +1000 puntos; todo se congela como al encoger
## (43 fotogramas sin moverse); Mario pasa a fuego aunque fuera pequeño. Al recibir un golpe
## siendo de fuego vuelve a ser grande, con la misma pausa.
var fire := false
var throw_t := 0
const MAX_FIREBALLS := 2

func get_flower() -> void:
	get_power("fire")


## Poderes añadidos (no están en el juego de DS): "ice" = flor de hielo (Mario vs Luigi),
## "leaf" = Super Hoja (MiiBumm's Mega Item Mod). Mismo cambio y pausa que la flor de fuego.
var ice := false
var leaf := false
var blue := false  # caparazón azul (modelo y valores de Mario vs Luigi)
var in_shell := false
## MvL: WalkMaxVelocity[3] 5,625 u/s × WalkBlueShellMultiplier[0] 0,9 = 5,0625 u/s (1 u = 32 px).
const SHELL_SPEED := 5.0625 * 32.0 / 60.0
var _old_power := ""

func power() -> String:
	return "fire" if fire else ("ice" if ice else ("leaf" if leaf else ("shell" if blue else "")))


func get_power(kind: String) -> void:
	if power() == kind:
		return
	_old_power = power()
	fire = kind == "fire"
	ice = kind == "ice"
	leaf = kind == "leaf"
	blue = kind == "shell"
	if size == Size.SMALL:
		size = Size.BIG
		_apply_hitbox()
	PortSound.se("SE_PLY_CHANGE_BIG")
	fire_flash = 0
	shrunk.emit()  # misma congelación del mundo
	grew.emit()


var throw_air := false
var _throw_cool := 0
var _fb_delay := 0
## Parpadeo de paleta al ganar o perder el fuego (medido): -1 = sin parpadeo.
var fire_flash := -1

func _spawn_fireball() -> void:
	if ice:
		var ib := PortIceball.new()
		ib.dir = facing
		ib.position = global_position + Vector2(facing * 14.167, -9.121)
		get_parent().add_child(ib)
		PortSound.mod_se("iceball_shoot", "SE_PLY_THROW_FIRE")
		return
	var fb := PortFireball.new()
	fb.dir = facing
	fb.position = global_position + Vector2(facing * 14.167, -9.121)
	get_parent().add_child(fb)
	PortSound.se("SE_PLY_THROW_FIRE")


## Medido: durante la pausa de 43 fotogramas los colores alternan: 5 fotogramas los nuevos, luego
## 6 y 6 viejos/nuevos, y desde el fotograma 35 se quedan los nuevos.
## Poder que se ve (con el mismo parpadeo entre el viejo y el nuevo al cambiar).
func shown_power() -> String:
	if fire_flash < 0 or fire_flash >= 35:
		return power()
	var new_pal := fire_flash < 5 or ((fire_flash - 5) / 6) % 2 == 1
	return power() if new_pal else _old_power


func shows_fire_palette() -> bool:
	if fire_flash < 0 or fire_flash >= 35:
		return fire
	var new_pal := fire_flash < 5 or ((fire_flash - 5) / 6) % 2 == 1
	return fire if new_pal else not fire


func stomp_bounce() -> void:
	# Medido: rebote de 3,9375 px/f y gravedad normal (no la de salto pulsado).
	velocity.y = -STOMP_BOUNCE
	_air_stomps += 1
	bounced = _air_stomps >= 2
	# Medido: el rebote sigue las reglas del salto (gravedad suave mientras se mantiene salto).
	_no_hold = false
	if state == State.POUND_FALL:
		velocity.y = -STOMP_BOUNCE
		state = State.NORMAL


func grow() -> void:
	if size == Size.BIG:
		return
	size = Size.BIG
	state = State.GROWING
	_state_t = 0.0
	_apply_hitbox()
	PortSound.se("SE_PLY_CHANGE_BIG")
	grew.emit()


func mega() -> void:
	if mega_frames > 0 or state == State.MEGA_GROW:
		mega_frames = MEGA_FRAMES
		return
	model_scale = 2.0 if size == Size.BIG else 1.0
	size = Size.BIG
	crouching = false
	state = State.MEGA_GROW
	mega_meter = 0
	PortSound.se("SE_PLY_CHANGE_BIGGEST")
	PortSound.bgm("BGM_HUGE")
	_state_frames = 0
	velocity = Vector2.ZERO
	mega_freeze.emit(MEGA_GROW_FRAMES)


func _start_mega_shrink() -> void:
	mega_done_music.emit()
	PortSound.se("SE_PLY_CHANGE_SMALL")
	state = State.MEGA_SHRINK
	_state_frames = 0
	velocity = Vector2.ZERO
	_apply_hitbox()
	mega_freeze.emit(MEGA_SHRINK_FRAMES)


func is_mega() -> bool:
	return mega_frames > 0


func _mega_smash() -> void:
	# Mega Mario rompe los bloques que va a tocar este fotograma (no lo frenan: medido, la
	# velocidad sigue igual). Ladrillo: +10 puntos (medido); los bloques con contenido lo sueltan.
	var params := PhysicsShapeQueryParameters2D.new()
	var r := RectangleShape2D.new()
	# Zona que va a ocupar este fotograma. Por debajo solo si cae (de pie no rompe el suelo de bloques).
	var mv := velocity / F
	var zt := global_position.y - MEGA_H - 1.0 + minf(mv.y, 0.0)
	var zb := global_position.y - 0.5 + maxf(mv.y, 0.0)
	r.size = Vector2(MEGA_HALF_W * 2.0 + 2.0 + absf(mv.x), zb - zt)
	params.shape = r
	params.transform = Transform2D(0.0, Vector2(global_position.x + mv.x / 2.0, (zt + zb) / 2.0))
	params.collision_mask = 1
	params.exclude = [get_rid()]
	var w := get_parent()
	for hit in get_world_2d().direct_space_state.intersect_shape(params, 32):
		var c = hit.collider
		if c is PortBlock and not c.is_queued_for_deletion() and not c.get_meta("smashed", false):
			c.set_meta("smashed", true)
			# Medido: cayendo sobre bloques, se apoya 3 px dentro de ellos (vy = 0) y se hunde
			# 0,34375 px/f durante 4 fotogramas más mientras se rompen.
			_mega_broken.append([c.global_position.y, c.global_position.x, Engine.get_physics_frames()])
			mega_meter += 1
			if c.kind == PortBlock.Kind.BRICK and c.contents == "" and w and w.has_method("add_score"):
				w.add_score(10)
			c.smash()
		elif c is PortPipe and not c.get_meta("smashed", false):
			c.set_meta("smashed", true)
			mega_meter += 4
			c.smash()
	# Bloques rotos hace poco bajo los pies: sirven de apoyo un momento (3 px dentro).
	var now := Engine.get_physics_frames()
	var keep := []
	for b in _mega_broken:
		if now - int(b[2]) <= 2:
			keep.append(b)
			var top: float = b[0]
			var feet := global_position.y
			if velocity.y > 0.0 and absf(float(b[1]) + 8.0 - global_position.x) < MEGA_HALF_W + 8.0 \
					and top + 3.0 > feet and top + 3.0 <= feet + velocity.y / F:
				_mega_land_y = top + 3.0 if is_nan(_mega_land_y) else minf(_mega_land_y, top + 3.0)
	_mega_broken = keep


func damage() -> void:
	if mega_frames > 0:
		return
	if invulnerable > 0.0 or state == State.DEAD or state == State.GOAL:
		return
	if in_shell:
		return  # dentro del caparazón no le hacen daño (lo arrolla todo)
	if fire or ice or leaf or blue:
		_old_power = power()
		fire = false
		ice = false
		leaf = false
		blue = false
		invulnerable = 2.0
		PortSound.se("SE_PLY_CHANGE_SMALL")
		fire_flash = 0
		shrunk.emit()
	elif size == Size.BIG:
		size = Size.SMALL
		crouching = false
		_apply_hitbox()
		# Medido: el juego entero se para 44 fotogramas mientras Mario encoge y después sigue
		# con la misma velocidad que llevaba.
		invulnerable = 2.0
		PortSound.se("SE_PLY_CHANGE_SMALL")
		shrunk.emit()
	else:
		kill()


const DEATH_WIPE_ENEMY := 118
const DEATH_WIPE_PIT := 131
var _pit_death := false


## Caída al vacío (medido, partida 5): muere cuando los pies pasan 54 px del fondo del nivel y se
## queda congelado ahí.
func kill_pit() -> void:
	if state == State.DEAD:
		return
	_pit_death = true
	kill()
	position.y += 2.0  # kill() lo sube 2 px; en la caída no


func kill() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_state_t = 0.0
	_state_frames = 0
	dying.emit()
	velocity = Vector2.ZERO
	position.y -= 2.0  # el original sube a Mario 2 px al morir
	_shape.set_deferred("disabled", true)
	_foot.set_deferred("disabled", true)
	_head.set_deferred("disabled", true)


var _goal_x := 0.0
var input_axis := 0.0
var skid_state := 0  # 0 nada, 1 derrapando, 2 parado girando (turn), 3 arrancando (trned)
var _skid_dir := 0.0
var _skid_t := 0  # dirección pulsada este fotograma (la vista la usa para elegir animación)
var _goal_bottom := 0.0
var _goal_phase := 0

## Meta (medido en la partida completa del original):
## - Al tocar el mástil, el centro de Mario se pone en el mástil y se queda agarrado 119 fotogramas
##   (bajando hasta la base si lo cogió alto).
## - Salta: 1,5 px/f en x, 4,5 px/f hacia arriba, gravedad 0,25, caída máxima 4.
## - Al aterrizar: pose; a los 183 fotogramas anda a 1,5 px/f hasta la puerta del castillo (+216 px).
const GOAL_HOLD := 120
const GOAL_SLIDE := 1.5      # medido: se queda quieto 20 fotogramas y baja a 1,5 px/f
const GOAL_GRAB_HOLD := 20
const GOAL_WALK_AT := 183
const GOAL_DOOR := 216.0
var goal_phase := 0
var goal_t := 0
var goal_done := false

func start_goal(pole_x: float, ground_y: float) -> void:
	state = State.GOAL
	_goal_x = pole_x
	_goal_bottom = ground_y
	goal_phase = 0
	goal_t = 0
	velocity = Vector2.ZERO
	facing = 1


func _goal_step(_delta: float) -> void:
	goal_t += 1
	match goal_phase:
		0:
			global_position.x = _goal_x  # medido: se pega al mástil el fotograma siguiente
			if goal_t > GOAL_GRAB_HOLD:
				global_position.y = move_toward(global_position.y, _goal_bottom, GOAL_SLIDE)
			if goal_t >= GOAL_HOLD and is_equal_approx(global_position.y, _goal_bottom):
				goal_phase = 1
				goal_t = 0
				velocity = Vector2(1.5, -4.5) * F
		1:
			velocity.y = minf(velocity.y + 0.25 * F, MAX_FALL * F)
			global_position.x += velocity.x / F
			var c := move_and_collide(Vector2(0, velocity.y / F))
			if c and c.get_normal().y < -0.6:
				velocity = Vector2.ZERO
				goal_phase = 2
				goal_t = 0
		2:
			if goal_t >= GOAL_WALK_AT:
				goal_phase = 3
				goal_t = 0
		3:
			velocity = Vector2(1.5 * F, 0)
			global_position.x = minf(global_position.x + 1.5, _goal_x + GOAL_DOOR)
			if global_position.x >= _goal_x + GOAL_DOOR:
				velocity = Vector2.ZERO
				goal_phase = 4
				goal_done = true


## Entra o sale de una tubería: espera `wait` fotogramas y luego se mueve `dist` px en `dir`.
func start_pipe(dir: Vector2, dist: float, wait: int = 0, walk := false, center_x := NAN) -> void:
	PortSound.se("SE_PLY_DOKAN_IN_OUT")
	state = State.PIPE
	_pipe_center = center_x
	velocity = Vector2.ZERO
	crouching = false
	_apply_hitbox()
	_pipe_vel = dir * PIPE_SPEED
	_pipe_left = dist
	_pipe_wait = wait
	pipe_walk = walk
	z_index = -1
	_shape.set_deferred("disabled", true)
	_foot.set_deferred("disabled", true)
	_head.set_deferred("disabled", true)


func end_pipe() -> void:
	state = State.NORMAL
	z_index = 0
	pipe_walk = false
	_shape.set_deferred("disabled", false)
	_foot.set_deferred("disabled", false)
	_head.set_deferred("disabled", false)


func _pipe_step() -> void:
	if _pipe_wait > 0:
		_pipe_wait -= 1
		return
	if not is_nan(_pipe_center) and absf(position.x - _pipe_center) > 0.01:
		position.x = move_toward(position.x, _pipe_center, 1.0)  # se centra a 1 px/f
		return
	if _pipe_left <= 0.0:
		return
	var step := minf(_pipe_left, _pipe_vel.length())
	position += _pipe_vel.normalized() * step
	_pipe_left -= step
	if _pipe_left <= 0.0:
		pipe_done.emit()


## Medido en el original: si Mario choca con el borde de un bloque y sus pies están a pocos
## píxeles por debajo de la parte de arriba, el juego lo sube encima en vez de frenarlo.
const STEP_UP := 4.0
var _step_top := NAN
var _head_collider: Object = null
var _bonk := false
# Medido al salir andando de un borde: el primer fotograma baja 2,34375 px, luego cae a
# 0,34375 px/f durante 4 fotogramas sin gravedad y después sigue la gravedad normal.
var _ledge_hold := 0
var _virtual_floor := false
var _slide_linger := 0
var _air_wall := false
var _air_wall_prev := 0
var _slide_dir := 0
var _air_was_jump := false  # medido: el doble salto solo sale si se aterriza de un salto, no de una caída
var _slope_cos := 1.0
var _land_lock := 0  # medido: tras ese choque, 6 fotogramas sin pasar de 0,0703 px/f  # tras chocar con el techo, el primer paso usa la gravedad fuerte (medido)

func _step_up() -> void:
	var dx := velocity.x / F
	if absf(dx) < 0.01:
		return
	var motion := Vector2(dx, 0.0)
	var kc := KinematicCollision2D.new()
	if not test_move(global_transform, motion, kc):
		return
	if absf(kc.get_normal().x) < 0.7:
		return
	# Sube los pies exactamente hasta el borde superior del bloque (medido: 416 desde 417,77).
	var top := kc.get_position().y
	var cs = kc.get_collider_shape()
	if cs is CollisionShape2D and cs.shape is RectangleShape2D:
		top = cs.global_position.y - cs.shape.size.y / 2.0
	elif cs is CollisionPolygon2D:
		return
	var d := position.y - top
	if d <= 0.0 or d > STEP_UP:
		return
	var t := global_transform.translated(Vector2(0, -d - 0.02))
	if test_move(global_transform, Vector2(0, -d - 0.02)) or test_move(t, motion):
		return
	# En el original los pies quedan justo en el borde tras el movimiento de ese fotograma.
	position.y = top - 0.02
	_step_top = top - 0.02


func _floor_probe(half: float) -> bool:
	var params := PhysicsShapeQueryParameters2D.new()
	var r := RectangleShape2D.new()
	# Medido: asimétrico. Saliendo por la izquierda de un borde cae con el borde a 4,5 px a su
	# derecha (partida 3); hacia la derecha sigue de pie hasta 5 px (partida 1).
	r.size = Vector2(half * 2.0 - 1.0, 1.0)
	params.shape = r
	params.transform = Transform2D(0.0, global_position + Vector2(-0.5, 0.6))
	params.collision_mask = 1
	params.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(params, 8):
		var body = hit.collider
		if body is CollisionObject2D:
			var owner_id: int = body.shape_find_owner(hit.shape)
			var o = body.shape_owner_get_owner(owner_id)
			if o is CollisionShape2D and o.one_way_collision:
				continue  # bloques ocultos: solo chocan desde abajo
		return true
	return false


## ¿Está Mario sobre el final de una pendiente? (ahí el escalón es solo de la aproximación)
func _on_slope_edge() -> bool:
	var params := PhysicsShapeQueryParameters2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(16, 8)
	params.shape = r
	params.transform = Transform2D(0.0, global_position + Vector2(0, 4.0))
	params.collision_mask = 1
	params.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(params, 8):
		var body = hit.collider
		if body is CollisionObject2D:
			var owner_id: int = body.shape_find_owner(hit.shape)
			if body.shape_owner_get_owner(owner_id) is CollisionPolygon2D:
				return true
	return false


## Normal de la pendiente bajo el centro de Mario (o cero si está en llano).
func _slope_normal() -> Vector2:
	var q := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -2), global_position + Vector2(0, 6), 1, [get_rid()])
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return Vector2.ZERO
	var nn: Vector2 = hit.normal
	return nn if absf(nn.x) > 0.05 else Vector2.ZERO


func _push_head_down(vy: float) -> float:
	var h := height()
	var params := PhysicsShapeQueryParameters2D.new()
	var probe := RectangleShape2D.new()
	probe.size = Vector2(1.5, FOOT_H)  # medido: ±0,75 px de cabeza
	params.shape = probe
	params.transform = Transform2D(0.0, global_position + _head.position)
	params.collision_mask = 1
	params.exclude = [get_rid()]
	var lowest := -INF
	var hit_body = null
	for hit in get_world_2d().direct_space_state.intersect_shape(params, 8):
		var body = hit.collider
		if not (body is CollisionObject2D):
			continue
		var o = body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
		if o is CollisionShape2D and o.shape is RectangleShape2D:
			if o.one_way_collision:
				continue
			var bottom: float = o.global_position.y + o.shape.size.y / 2.0
			if bottom > lowest:
				lowest = bottom
				hit_body = body
	if hit_body == null or lowest - (global_position.y - h) > FOOT_H:
		return vy
	position.y = lowest + h + 0.02
	# Medido: subiendo deprisa es un cabezazo normal (velocidad 0 y el primer paso de caída con
	# 0,34375); casi en el punto más alto, la velocidad sigue menos 0,34375 (0,15625 → −0,1875).
	var hard := vy < -1.0 * F
	if hard:
		vy = 0.0
		_bonk = true
	elif vy < 0.0:
		vy += G_HIGH * F
	# Medido (fotograma 1218 de la partida 1): metida tras avanzar, cuenta como golpe aunque suba despacio.
	if hit_body.has_method("hit_from_below"):
		hit_body.hit_from_below(self)
	return vy


## Super Hoja (traje de tanuki de MiiBumm's Mega Item Mod): coletazo con Y y planeo manteniendo A al
## caer. En MMIM no vuela (su Animator solo tiene coletazo y planeo). Los valores no están medidos.
var _float_snd := 0
const LEAF_GLIDE := 1.25 * 32.0 / 60.0  # caída máxima planeando: terminalVelocity −1,25 u/s de MMIM (1 u = 32 px)
const TAIL_TIME := 17          # duración del coletazo: su animación (26 fotogramas) a ×1,5
const TAIL_REACH := 24.0       # coletazo de MMIM: caja de 0,5 × 0,139 u a escala 3 = 48 × 13 px
var tail_t := 0
var _tail_cool := 0


## Caparazón azul: corriendo a toda velocidad se mete en el caparazón y se desliza a velocidad fija,
## rebota en las paredes, rompe bloques de lado y arrolla enemigos. Sale al soltar correr o al saltar.
func _shell_step(run: bool, jump_pressed: bool, on_floor: bool, axis: float) -> void:
	var was := in_shell
	if not blue or state != State.NORMAL or mega_frames > 0:
		in_shell = false
	elif not in_shell:
		if OS.get_environment("SHLOG") != "": print("SH ", on_floor, run, axis, facing, velocity.x / F)
		if on_floor and run and axis != 0.0 and signf(axis) == facing and absf(velocity.x / F) >= RUN_MAX / F - 0.01:
			in_shell = true
			PortSound.mod_se("blueshell_enter", "SE_PLY_CHANGE_SMALL")
	elif (not run or jump_pressed) and not _blocked_above():
		in_shell = false
	if in_shell != was:
		_apply_hitbox()
	if in_shell:
		var me := Rect2(global_position.x - 9.0, global_position.y - 16.0, 18.0, 16.0)
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is PortWalker and e.active and e.mode != PortWalker.Mode.DEAD:
				if me.intersects(Rect2(e.global_position.x - 7.0, e.global_position.y - 16.0, 14.0, 16.0)):
					var w := get_parent()
					if w and w.has_method("add_score"):
						w.add_score(200, e.global_position + Vector2(-8, -36))
					PortSound.se("SE_EMY_KAME_HIT_1")
					e.knock_out(facing, false)


func _leaf_input() -> void:
	if not leaf:
		tail_t = 0
		return
	if _tail_cool > 0:
		_tail_cool -= 1
	if tail_t > 0:
		tail_t -= 1
		_tail_hits()
	elif input_enabled and Input.is_action_just_pressed("run") and state == State.NORMAL and not crouching and _tail_cool == 0:
		tail_t = TAIL_TIME
		_tail_cool = TAIL_TIME + 4
		PortSound.mod_se("tanookiswipe", "SE_PLY_SPIN_JUMP_M")
		_tail_hits()


## El coletazo golpea enemigos y bloques a los lados (zona baja del cuerpo).
func _tail_hits() -> void:
	var me := Rect2(global_position.x - TAIL_REACH, global_position.y - 14.5, TAIL_REACH * 2.0, 13.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is PortWalker and e.active and e.mode != PortWalker.Mode.DEAD:
			var er := Rect2(e.global_position.x - 7.0, e.global_position.y - 16.0, 14.0, 16.0)
			if me.intersects(er):
				var w := get_parent()
				if w and w.has_method("add_score"):
					w.add_score(200, e.global_position + Vector2(-8, -36))
				PortSound.se("SE_EMY_KAME_HIT_1")
				# Como en SMB3: el coletazo voltea al enemigo y cae de la pantalla (sin humo).
				e.knock_out(int(signf(e.global_position.x - global_position.x)) if e.global_position.x != global_position.x else facing, false)
	if tail_t == TAIL_TIME - 4:  # a mitad del giro: golpea un bloque pegado delante
		var q := PhysicsPointQueryParameters2D.new()
		q.position = global_position + Vector2(facing * 20.0, -14.0)  # MMIM: InteractWithTile a (0,63; 0,45) u
		q.collision_mask = 1
		for h in get_world_2d().direct_space_state.intersect_point(q, 4):
			var c = h.collider
			if c and c.has_method("hit_from_below"):
				c.hit_from_below(self)
				break


