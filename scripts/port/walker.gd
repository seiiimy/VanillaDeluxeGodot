class_name PortWalker
extends CharacterBody2D
## Enemigo caminante genérico. "goomba": se aplasta. "koopa": se vuelve caparazón
## que se puede patear. Dibujo provisional (los modelos 3D del ROM aún no se decodifican).

const F := 60.0
enum Mode { WALK, SHELL, SHELL_MOVING, DEAD }

var species := "goomba"
var stays_on_ledges := false
var mode := Mode.WALK
var dir := -1
var active := false
var _area := Area2D.new()
var _t := 0.0
var _kick_grace := 0.0
var _squashed := false
## Medido en el original (partida 3, caparazón):
## - Al pisarlo el caparazón sigue 2 fotogramas a 0,5 px/f y luego la velocidad se reduce a la mitad
##   cada fotograma hasta < 1/16 px/f, donde se para.
## - Patada: +200, sale a 3,25 px/f el fotograma siguiente; cae del borde por el centro con
##   gravedad 0,1875 px/f² (primer paso 0,8125), máx. 4.
## - Al chocar con otro enemigo (cajas ±8 y ±7 px): +200 y el enemigo sale despedido a 1 px/f en la
##   dirección del caparazón, con vy −3 y gravedad 0,1875; el caparazón sigue igual.
const SHELL_SPEED := 3.25
const SHELL_G := 0.1875
const SHELL_FALL_START := 0.625
const KNOCK_VY := -3.0
const KNOCK_VX := 1.0
var _shell_vx := 0.0
var carried_by: PortMario = null   # Mario lo lleva en las manos (correr pulsado)
var _decay_delay := 0
var _skip_move := 0
var _knocked := false
var _kv := Vector2.ZERO
var _vy := 0.0
var _fall_v := 0.0  # caída andando (px/f)
var _moved_frame := -1
var _shell_combo := 0
var _foot: CollisionShape2D
var _body: CollisionShape2D
const TURN_WAIT := 10
const DESPAWN_MARGIN := 96.0
const DESPAWN_WAIT := 18
var _frozen := 0
var _spawn_pos := Vector2.ZERO
var _turn_wait := 0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	process_physics_priority = 20  # después de Mario y de la cámara
	floor_snap_length = 3.5
	floor_constant_speed = true  # medido: en las pendientes el Goomba sigue a 0,5 px/f en horizontal
	floor_max_angle = deg_to_rad(50)
	# Como Mario: cuerpo de ±6 px por encima de un pie estrecho (±3 px) que sigue las pendientes
	# por el centro (las pendientes se bajan 3·pendiente px en el constructor del nivel).
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(12, 10)
	cs.shape = r
	cs.position = Vector2(0, -9)
	add_child(cs)
	_body = cs
	var fs := CollisionShape2D.new()
	var fr := RectangleShape2D.new()
	fr.size = Vector2(6, 4)
	fs.shape = fr
	fs.position = Vector2(0, -2)
	add_child(fs)
	_foot = fs
	_area.collision_layer = 0
	_area.collision_mask = 4  # Mario se comprueba a mano (touch_test), en el mismo fotograma
	var acs := CollisionShape2D.new()
	var ar := RectangleShape2D.new()
	# Medido: en el original Mario pisa al Goomba en cuanto sus pies bajan de ~20 px sobre el suelo.
	ar.size = Vector2(14, 20)
	acs.shape = ar
	acs.position = Vector2(0, -10.0)
	_area.add_child(acs)
	add_child(_area)
	_area.body_entered.connect(_on_body)
	add_to_group("enemies")
	_spawn_pos = position
	_build_views()


## En el original el Goomba y el Koopa son sprites 2D prerrenderizados (OBJ de 8 bpp), no
## modelos 3D: comprobado en la OAM del juego. Gráficos `obj/I_kuribo256_ncg.bin` (32×32,
## 8 fotogramas de andar, 4 fotogramas cada uno) y `obj/I_nokonoko256_ncg.bin` (16×32,
## 16 fotogramas, 3 cada uno); paleta `obj/I_enemy_ncl.bin` (0 verde, 1 rojo).
const KURIBO := "/obj/I_kuribo256_ncg.bin"
const NOKO := "/obj/I_nokonoko256_ncg.bin"
const ENEMY_NCL := "/obj/I_enemy_ncl.bin"
var _spr := Sprite2D.new()
var _frames := []
var _shell_frames := []
var _squash_tex: Texture2D
var _anim := 0


func _build_views() -> void:
	_spr.centered = false
	add_child(_spr)
	if species == "goomba":
		for k in 8:
			_frames.append(RomStore.get_obj_sprite(KURIBO, k * 16, 4, 4, ENEMY_NCL, 0))
		_squash_tex = RomStore.get_obj_sprite(KURIBO, 8 * 16, 4, 4, ENEMY_NCL, 0)
		_spr.position = Vector2(-16, -32)
	else:
		var pal := 1 if stays_on_ledges else 0
		for k in 16:
			_frames.append(RomStore.get_obj_sprite(NOKO, k * 8, 2, 4, ENEMY_NCL, pal))
		for j in 4:
			_shell_frames.append(RomStore.get_obj_sprite(NOKO, 16 * 8 + j * 4, 2, 2, ENEMY_NCL, pal))
		_spr.position = Vector2(-8, -32)
	_spr.texture = _frames[0]


func _physics_process(delta: float) -> void:
	_t += delta
	_kick_grace = maxf(0.0, _kick_grace - delta)
	var cam := get_viewport().get_camera_2d()
	if not active:
		# Medido en el original (cámara real de la RAM): aparece a 54 px del borde
		# de la pantalla de la DS (256 px).
		var left: float = cam.ds_left() if cam and cam.has_method("ds_left") else -INF
		if global_position.x < left + 256.0 + 54.0 and global_position.x > left - 54.0:
			active = true
			# Medido: aparece mirando hacia Mario.
			var w := get_parent()
			var mm = w.get("mario") if w else null
			if mm and is_instance_valid(mm):
				dir = 1 if mm.global_position.x > global_position.x else -1
			return  # medido: en el fotograma en que aparece todavía no se mueve
		else:
			return
	# Medido (partida 5): mientras Mario entra o sale de una tubería los enemigos no se mueven.
	var wm = get_parent().get("mario") if get_parent() else null
	if wm and is_instance_valid(wm) and wm.state == PortMario.State.PIPE:
		return
	_moved_frame = Engine.get_physics_frames()
	if carried_by != null:
		_carried_step()
		return
	if mode != Mode.DEAD and cam and cam.has_method("ds_left"):
		# Medido (partida 3): a más de 96 px fuera de la pantalla de la DS se queda congelado;
		# 18 fotogramas después desaparece y su punto de aparición vuelve a estar disponible.
		var l: float = cam.ds_left()
		if _frozen > 0 or l - global_position.x > DESPAWN_MARGIN or global_position.x - (l + 256.0) > DESPAWN_MARGIN:
			_frozen += 1
			visible = false
			if _frozen > DESPAWN_WAIT:
				_respawn_reset()
				_physics_process(delta)
			return
	if mode == Mode.DEAD:
		if _knocked:
			_kv.y += SHELL_G
			position += _kv
			# Medido (bola de fuego, 1-1): el enemigo despedido gira 11,25° por fotograma (ángulo en la RAM: 2048/65536) hacia donde sale.
			_spr.rotation += deg_to_rad(11.25) * signf(_kv.x if _kv.x != 0.0 else 1.0)
		if _t > 1.5:
			queue_free()
		return
	if _skip_move > 0:
		# El original mueve a los enemigos antes que a Mario: lo que Mario les hace este
		# fotograma se nota en su movimiento del siguiente.
		_skip_move -= 1
		_update_views(delta)
		return
	if mode == Mode.WALK:
		velocity.x = dir * 0.5 * F
		# MEDIDO (trazas de melonDS, A02_1): al salir de un borde cae desde vy 0 con gravedad
		# 0,1875 px/f² hasta 4 px/f.
		# Se mueve con la vy actual y luego suma la gravedad (el primer fotograma en el aire, vy 0).
		if is_on_floor():
			_fall_v = -0.1875  # tras sumar la gravedad queda en 0: el primer fotograma en el aire no cae
		velocity.y = maxf(_fall_v, 0.01) * F  # 0,01: un empujón mínimo para que siga detectando el suelo
		_fall_v = minf(_fall_v + 0.1875, 4.0)
		if _turn_wait == 0 and stays_on_ledges and is_on_floor() and not _ground_ahead():
			_turn_wait = TURN_WAIT
		if _turn_wait > 0:
			# Medido: el Koopa rojo se para 10 fotogramas en el borde antes de darse la vuelta.
			_turn_wait -= 1
			if _turn_wait == 0:
				dir = -dir
			velocity.x = 0.0
		move_and_slide()
		if is_on_wall():
			if OS.get_environment("WALLDBG") != "":
				for i in get_slide_collision_count():
					var c := get_slide_collision(i)
					print("giro %s pos %s choque %s normal %s %s" % [species, global_position.round(), c.get_position().round(), c.get_normal(), c.get_collider()])
			dir = -dir
	else:
		_shell_step()
	if PortActors.below_level(self):
		queue_free()
	_update_views(delta)
	if mode == Mode.SHELL_MOVING:
		var sr := Rect2(global_position.x - 8.0, global_position.y - 16.0, 16.0, 16.0)
		for b in get_parent().get_children():
			if b != self and b is PortWalker and b.active and b.mode != Mode.DEAD:
				var bx: float = b.global_position.x
				if b._moved_frame != _moved_frame:
					bx += b.velocity.x / F  # aún no se ha movido este fotograma
				if sr.intersects(Rect2(bx - 7.0, b.global_position.y - 16.0, 14.0, 16.0)):
					_shell_combo += 1
					_award(200 * (1 << mini(_shell_combo - 1, 6)))
					PortSound.se("SE_EMY_KAME_HIT_%d" % mini(_shell_combo, 7))
					b.knock_out(dir)


func _shell_step() -> void:
	if mode == Mode.SHELL:
		if _decay_delay > 0:
			_decay_delay -= 1
		else:
			_shell_vx *= 0.5
			if absf(_shell_vx) < 0.0625:
				_shell_vx = 0.0
		velocity.x = _shell_vx * F
	else:
		velocity.x = dir * SHELL_SPEED * F
	floor_snap_length = 0.0
	# Como el original: primero en horizontal y luego en vertical (cae en cuanto el centro sale).
	var vx := velocity.x
	velocity.y = 0.0
	move_and_slide()
	var hit_wall := is_on_wall()
	var wall_cols := []
	for i in get_slide_collision_count():
		wall_cols.append(get_slide_collision(i).get_collider())
	_vy = minf(_vy + SHELL_G, 4.0)
	velocity = Vector2(0.0, _vy * F)
	move_and_slide()
	velocity.x = vx
	if is_on_floor():
		_vy = SHELL_FALL_START
	if mode == Mode.SHELL_MOVING and hit_wall:
		dir = -dir
		for c in wall_cols:
			if c and c.has_method("hit_from_below"):
				c.hit_from_below(_dummy_big())


func _update_views(_delta: float) -> void:
	_anim += 1
	var in_shell := mode == Mode.SHELL or mode == Mode.SHELL_MOVING
	if _squashed:
		_spr.texture = _squash_tex
		_spr.flip_h = false
		return
	if in_shell and not _shell_frames.is_empty():
		_spr.position = Vector2(-8, -16)
		_spr.texture = _shell_frames[(_anim / 2) % 4 if mode == Mode.SHELL_MOVING else 0]
		return
	_spr.position = Vector2(-16, -32) if species == "goomba" else Vector2(-8, -32)
	var per := 4 if species == "goomba" else 3
	_spr.texture = _frames[(_anim / per) % _frames.size()]
	_spr.flip_h = dir > 0  # los gráficos miran a la izquierda


func _dummy_big() -> PortMario:
	# Un caparazón golpea bloques con la fuerza de Mario grande.
	var m := PortMario.new()
	m.size = PortMario.Size.BIG
	m.queue_free()
	return m


func _ground_ahead() -> bool:
	# Medido: el Koopa rojo se da la vuelta cuando su centro llega justo al borde.
	var q := PhysicsRayQueryParameters2D.create(global_position + Vector2(dir * 0.5, -2), global_position + Vector2(dir * 0.5, 10), 1)
	var ex: Array[RID] = []
	for i in 4:
		q.exclude = ex
		var hit := get_world_2d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return false
		var body = hit.collider
		if body is CollisionObject2D:
			var o = body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
			if o is CollisionShape2D and o.one_way_collision and not (body is AnimatableBody2D):
				ex.append(hit.rid)  # los bloques ocultos no son suelo (las plataformas de una cara, como las setas, sí)
				continue
		return true
	return false


## Contacto con Mario comprobado justo después de que se mueva (como el original, sin el
## retraso de un fotograma de las señales de Area2D). Caja medida del Goomba: 14×16,25 px (pisotón con los pies entre 15,9 y 16,7 px sobre él).
var _touching := false

func touch_test(m: PortMario) -> void:
	if mode == Mode.DEAD:
		return
	var h: float = m.height()
	# Medido: Mario grande toca al Goomba a 12,5 px de distancia (pequeño ±5, grande ±6).
	var hw := 6.0 if m.size == PortMario.Size.BIG else 5.0
	if m.is_mega():
		hw = PortMario.MEGA_HALF_W
	var mr := Rect2(m.global_position.x - hw, m.global_position.y - h, hw * 2.0, h)
	# En el original los enemigos se mueven antes que Mario: se usa su posición de este fotograma.
	var moving := active and not _squashed and _skip_move == 0 and _moved_frame != Engine.get_physics_frames()
	var ex := global_position.x + (velocity.x / F if moving else 0.0)
	var er := Rect2(ex - 7.0, global_position.y - 16.25, 14.0, 16.25)
	if mode == Mode.SHELL or mode == Mode.SHELL_MOVING:
		# Medido: la patada salta con los centros a 10,56 px y no a 12,06 (caja del caparazón ±6).
		er = Rect2(ex - 6.0, global_position.y - 16.0, 12.0, 16.0)
	if mr.intersects(er):
		if not _touching:
			_touching = true
			_on_body(m)
	else:
		_touching = false


func _on_body(body: Node) -> void:
	if not (body is PortMario) or mode == Mode.DEAD:
		return
	var m: PortMario = body
	if m.state == PortMario.State.DEAD or m.state == PortMario.State.GOAL:
		return
	if m.is_mega() or m.is_star():
		# Medido: Mega Mario aplasta al enemigo que toca (+200).
		await get_tree().physics_frame  # medido: el original suma 1 fotograma después
		_award(200)
		m.add_meter(1)
		knock_out(1 if global_position.x > m.global_position.x else -1)
		return
	if m.belly_slide:
		# Deslizarse de barriga (traje de pingüino del MMIM): se lleva por delante al enemigo.
		_award(100)
		knock_out(1 if global_position.x > m.global_position.x else -1)
		return
	var stomp := m.velocity.y > 0.0 and m.global_position.y < global_position.y - 6
	if m.is_pounding():
		knock_out()
		return
	if mode == Mode.SHELL and not stomp and _shell_vx == 0.0 and m.input_enabled and Input.is_action_pressed("run") and m.pick_up(self):
		carried_by = m  # se coge: Mario lo lleva hasta soltar correr
		velocity = Vector2.ZERO
		return
	if mode == Mode.SHELL:
		dir = 1 if m.global_position.x < global_position.x else -1
		mode = Mode.SHELL_MOVING
		_shell_combo = 0
		_kick_grace = 0.25
		_skip_move = 1
		_award(200)
		PortSound.se("SE_EMY_KAME_KERU")
		if stomp:
			m.stomp_bounce()
		return
	if stomp:
		m.stomp_bounce()
		_award(m.stomp_points())
		PortSound.se("SE_EMY_KURIBO_FUMU" if species == "goomba" else "SE_EMY_KAME_FUMU")
		if species == "koopa":
			if mode == Mode.WALK:
				# Este fotograma ya anduvo (los enemigos van antes que Mario): sigue 0,5 y frena.
				_shell_vx = dir * 0.5
				_decay_delay = 1 if _moved_frame == Engine.get_physics_frames() else 2
			else:
				_shell_vx = 0.0
				_decay_delay = 0
			mode = Mode.SHELL
			_vy = SHELL_FALL_START
			_foot.shape.size.x = 1.0  # medido: el caparazón cae del borde cuando su centro lo pasa
			# Medido: pasa por debajo de una fila de ladrillos con los pies 9,2 px por debajo de ella.
			_body.shape.size = Vector2(12, 6)
			_body.position.y = -7
		else:
			_squash()
		return
	if _kick_grace > 0.0:
		return
	m.damage()


func _award(points: int) -> void:
	var w := get_parent()
	if points < 0:
		# Cadena de pisotones completa: 1-UP.
		if w and "lives" in w:
			w.lives += 1
			PortSound.se("SE_SYS_ONE_UP")
			var pp := PortScorePopup.new()
			pp.texture = PortScorePopup.glyph(-1)
			pp.position = (global_position + Vector2(-8, -36)).round()
			w.add_child(pp)
		return
	if w and w.has_method("add_score"):
		w.add_score(points, global_position + Vector2(-8, -36))


func _squash() -> void:
	mode = Mode.DEAD
	_squashed = true
	_t = 1.5 - 40.0 / 60.0  # aplastado ~40 fotogramas, como se ve en el original
	velocity = Vector2.ZERO
	set_collision_layer_value(3, false)
	_update_views(0.0)
	set_physics_process(true)


func knock_out(from_dir: int = 0, smoke := true) -> void:
	if mode == Mode.DEAD:
		return
	var d := from_dir if from_dir != 0 else -dir
	if smoke and get_parent():
		PortEffect.smoke(get_parent(), global_position + Vector2(0, -8))
	mode = Mode.DEAD
	_knocked = true
	_t = 0.0
	_kv = Vector2(d * KNOCK_VX, KNOCK_VY)
	if _moved_frame != Engine.get_physics_frames():
		# Aún no se ha movido este fotograma: en el original ya anduvo antes del choque.
		position.x += velocity.x / F
		_moved_frame = Engine.get_physics_frames()
	velocity = Vector2.ZERO
	set_collision_layer_value(3, false)
	collision_mask = 0
	# Gira sobre su centro en lugar de voltearse de golpe.
	var sz: Vector2 = _spr.texture.get_size() if _spr.texture else Vector2(16, 32)
	_spr.centered = true
	_spr.position += sz / 2.0


func _respawn_reset() -> void:
	_frozen = 0
	active = false
	visible = true
	position = _spawn_pos
	velocity = Vector2.ZERO
	mode = Mode.WALK
	dir = -1
	_turn_wait = 0
	_skip_move = 0
	_shell_vx = 0.0
	_vy = 0.0
	_touching = false
	_foot.shape.size.x = 6.0
	_body.shape.size = Vector2(12, 10)
	_body.position.y = -9
	floor_snap_length = 3.5
	_anim = 0
	_update_views(0.0)


## Llevado por Mario: sigue sus manos (o su cabeza con `head_carry`).
func _carried_step() -> void:
	var m := carried_by
	if m == null or not is_instance_valid(m):
		carried_by = null
		return
	var hh := m.height()
	var off := Vector2(0, -hh - 2.0) if m.head_carry else Vector2(m.facing * 10.0, -hh * 0.45)
	global_position = m.global_position + off
	velocity = Vector2.ZERO
	_update_views(0.0)


## Mario lo suelta: lanzado sale como una patada, si no se queda parado.
func released(face: int, thrown: bool) -> void:
	carried_by = null
	_kick_grace = 0.25
	if thrown:
		dir = face
		mode = Mode.SHELL_MOVING
		_shell_combo = 0
		_skip_move = 1
		PortSound.se("SE_EMY_KAME_KERU")


func debug_state() -> String:
	return "%s(%s act%s fr%d dir%d suelo%s tw%d v%s)" % [species, global_position.round(), active, _frozen, dir, is_on_floor(), _turn_wait, velocity.round()]
