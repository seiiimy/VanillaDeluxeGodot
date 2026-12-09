class_name PortBowser
extends PortEnemy
## Bowser, jefe del castillo del mundo 1 (sprite 58), con el controlador del jefe del castillo
## (sprite 39, clase interna Controller) y el interruptor de calavera del puente (sprite 41, clase
## interna BridgeSwitch).
## Gráficos y sonidos del ROM: modelo `enemy/koopa_new.nsbmd` con `enemy/koopa_new.nsbca`
## (kp_wait, kp_walk, kp_fire1, kp_jump_st/ed, kp_roar, kp_death1/2); fuego `enemy/koopafire1.nsbmd`
## (sin su animación de textura .nsbta, que el port aún no lee); interruptor 2D `obj/I_switch_ncg.bin`
## (teselas 42, 32×32, y 58, 32×16 pulsado; paleta 2 de `obj/I_enemy_ncl.bin`); SE_EMY_OLKP_*.
## Combate (versión básica jugable, APROXIMADA: patrón y tiempos no medidos en el original):
## - Cuando Mario se acerca (< 200 px): ruge (`kp_roar`) y empieza BGM_BOSS.
## - Se pasea ±40 px por el puente mirando a Mario (0,5 px/f); cada ~2,5 s escupe una llamarada que
##   va hacia Mario a 1,5 px/f acercándose a su altura; de vez en cuando salta (vy −4).
## - No se le puede pisar ni dañar (tocarlo o su fuego hace daño a Mario); se vence pulsando el
##   interruptor de calavera: el puente se rompe casilla a casilla (de derecha a izquierda, una cada
##   4 f) y Bowser cae (kp_death1/2, SE_EMY_OLKP_FALL_DOWN, SE_EMY_OLKP_IN_LAVA). Luego
##   BGM_BOSS_CLEAR y fin del nivel. Sin la escena posterior (Bowser esqueleto) del original.

const GRAV := 0.1875
const WALK := 0.5
const ROAM := 40.0
const FIRE_EVERY := 150
var home_x := 0.0
var _state := 0  # 0 espera, 1 ruge, 2 combate, 3 fuego, 4 cae
var _st := 0
var _fire_t := 0
var _jump_t := 0
var _walk_dir := -1
var _shape := CollisionShape2D.new()


func _setup() -> void:
	add_to_group("boss")
	projectile_immune = true
	stompable = false
	uses_spawn_window = false
	collision_mask = 1
	var r := RectangleShape2D.new()
	r.size = Vector2(40, 40)
	_shape.shape = r
	_shape.position = Vector2(0, -20)
	add_child(_shape)
	hit_box = Rect2(-20, -46, 40, 46)
	home_x = position.x
	view = add_model("/enemy/koopa_new.nsbmd", "/enemy/koopa_new.nsbca", "kp_wait")
	dir = -1
	if view:
		view.set_facing(dir)


func current_hit_box() -> Rect2:
	return Rect2() if _state == 4 else hit_box


func _face_mario() -> void:
	var m := mario()
	if m and absf(m.global_position.x - global_position.x) > 12.0:
		var d := 1 if m.global_position.x > global_position.x else -1
		if d != dir:
			dir = d
			if view:
				view.set_facing(dir)


func _step() -> void:
	_st += 1
	var m := mario()
	velocity.x = 0.0
	match _state:
		0:
			# MEDIDO (melonDS, A08_3 con Mario en el aire): no empieza hasta que Mario pisa el suelo.
			if m and absf(m.global_position.x - global_position.x) < 200.0 and m.is_on_floor():
				_state = 1
				_st = 0
				_face_mario()
				if view:
					view.play("kp_roar", false)
				PortSound.se("SE_EMY_OLKP_BARK")
				var w := world()
				if w and w.get("sound"):
					w.sound.play_bgm("BGM_BOSS")
		1:
			if _st >= 117:
				_state = 2
				_st = 0
				if view:
					view.play("kp_walk")
		2:
			_face_mario()
			_fire_t += 1
			_jump_t += 1
			if absf(global_position.x - home_x) > ROAM:
				_walk_dir = -1 if global_position.x > home_x else 1
			velocity.x = _walk_dir * WALK * F
			if _st % 90 == 0:
				_walk_dir = -_walk_dir
			if is_on_floor() and _st % 40 == 0:
				PortSound.se("SE_EMY_OLKP_FOOT")
			if _fire_t >= FIRE_EVERY and is_on_floor():
				_fire_t = 0
				_state = 3
				_st = 0
				if view:
					view.play("kp_fire1", false)
				PortSound.se("SE_EMY_OLKP_FIRE")
			elif _jump_t >= 300 and is_on_floor():
				_jump_t = 0
				velocity.y = -4.0 * F
				if view:
					view.play("kp_jump_st", false)
		3:
			if _st == 25:
				_spit()
			if _st >= 38:
				_state = 2
				_st = 0
				if view:
					view.play("kp_walk")
		4:
			if _st == 14 and view:
				view.play("kp_death2", false)
			if global_position.y > _fall_floor + 96.0 and not _splashed:
				_splashed = true
				PortSound.se("SE_EMY_OLKP_IN_LAVA")
				visible = false
				PortEnemy.finish_boss_level(world())
			if global_position.y > _fall_floor + 400.0:
				set_physics_process(false)
			if _state == 4:
				velocity.y = minf(velocity.y + GRAV * F, 4.0 * F)
				position.y += velocity.y / F
				return
	var was_floor := is_on_floor()
	velocity.y = minf(velocity.y + GRAV * F, 4.0 * F)
	move_and_slide()
	if not was_floor and is_on_floor() and _state == 2:
		PortSound.se("SE_EMY_OLKP_LAND")
		if view:
			view.play("kp_walk")


var _fall_floor := 0.0
var _splashed := false


## El puente se ha roto bajo sus pies: cae.
func fall() -> void:
	if _state == 4:
		return
	_state = 4
	_st = 0
	_fall_floor = global_position.y
	velocity = Vector2.ZERO
	_shape.set_deferred("disabled", true)
	collision_mask = 0
	PortSound.se("SE_EMY_OLKP_FALL_DOWN")
	if view:
		view.play("kp_death1", false)


func _spit() -> void:
	var f := Fire.new()
	f.dir = dir
	f.position = global_position + Vector2(dir * 34.0, -34.0)
	var m := mario()
	f.target_y = m.global_position.y - 10.0 if m else f.position.y
	world().add_child(f)
	PortSound.se("SE_EMY_OLKP_FIRE_SHOT")


## Estrella o Mega Mario: Bowser no se inmuta (APROXIMADO) y tampoco hace daño.
func _star_kill(_m: PortMario) -> bool:
	return true


func debug_state() -> String:
	return "Bowser(st%d %s)" % [_state, global_position.round()]


## Llamarada de Bowser: va recta hacia donde mira y se acerca a la altura de Mario.
class Fire extends Node2D:
	var dir := -1
	var target_y := 0.0
	var _t := 0
	var _v: PortNitroSprite

	func _ready() -> void:
		var mdl := RomStore.get_model("/enemy/koopafire1.nsbmd")
		if mdl:
			_v = PortNitroSprite.new()
			_v.setup(mdl, null)
			_v.yaw = 0.0
			_v.position = Vector2(0, 10)
			add_child(_v)
			if dir > 0:
				_v.scale.x = -1.0  # el modelo mira a la izquierda

	func _physics_process(_d: float) -> void:
		_t += 1
		position.x += dir * 1.5
		position.y = move_toward(position.y, target_y, 0.5)
		var w := get_parent()
		var m = w.get("mario") if w else null
		if m and is_instance_valid(m) and m.state != PortMario.State.DEAD:
			var h: float = m.height()
			var mr := Rect2(m.global_position.x - 5.0, m.global_position.y - h, 10.0, h)
			if mr.intersects(Rect2(global_position.x - 12.0, global_position.y - 5.0, 24.0, 10.0)):
				m.damage()
		if _t > 600:
			queue_free()


## Controlador del jefe del castillo (sprite 39): byte 2 bajo = jefe (6 Bowser). En el port no
## hace falta para el combate básico (Bowser y el interruptor se buscan por el grupo "boss"); se
## queda como marcador para que el modo desarrollador no lo marque pendiente.
class Controller extends Node2D:
	pass


## Interruptor de calavera (sprite 41): al tocarlo Mario se hunde y rompe el puente que hay 2 casillas
## por debajo (1 casilla con el nibble 11 = 1), de derecha a izquierda.
class BridgeSwitch extends Node2D:
	const NCG := "/obj/I_switch_ncg.bin"
	const NCL := "/obj/I_enemy_ncl.bin"
	const STEP := 4
	var row := 0
	var col := 0
	var _spr := Sprite2D.new()
	var _pressed := false
	var _cells: Array[Vector2i] = []
	var _t := 0
	var _shapes := {}  # celda -> CollisionShape2D propia

	func setup(data: PackedByteArray, cell: Vector2i) -> void:
		col = cell.x
		row = cell.y + (1 if (data[2] & 15) == 1 else 2)
		position = Vector2(cell.x * 16.0 + 8.0, cell.y * 16.0 + 16.0)

	func _ready() -> void:
		add_to_group("boss")
		_spr.centered = false
		_spr.texture = RomStore.get_obj_sprite(NCG, 42, 4, 4, NCL, 2)
		_spr.position = Vector2(-16, -32)
		add_child(_spr)

	func _physics_process(_d: float) -> void:
		var w := get_parent()
		var m = w.get("mario") if w else null
		if not _pressed:
			if m and is_instance_valid(m) and m.state != PortMario.State.DEAD:
				var h: float = m.height()
				var mr := Rect2(m.global_position.x - 6.0, m.global_position.y - h, 12.0, h)
				if mr.intersects(Rect2(global_position.x - 14.0, global_position.y - 28.0, 28.0, 28.0)):
					_press(w)
			return
		_t += 1
		if _t % STEP == 0 and not _cells.is_empty():
			_break(w, _cells.pop_front())
			if _cells.is_empty():
				for b in get_tree().get_nodes_in_group("boss"):
					if b is PortBowser:
						b.fall()

	func _press(w: Node) -> void:
		_pressed = true
		_spr.texture = RomStore.get_obj_sprite(NCG, 58, 4, 2, NCL, 2)
		_spr.position = Vector2(-16, -16)
		PortSound.se("SE_OBJ_STEP_ON_SWITCH")
		if w.get("sound"):
			w.sound.stop_bgm(false)
		var m = w.get("mario")
		if m:
			m.input_enabled = false
			m.invulnerable = 999.0
			for a in ["move_left", "move_right", "jump", "run", "move_down", "move_up"]:
				Input.action_release(a)
		# Llamaradas que queden: fuera.
		for n in w.get_children():
			if n is PortBowser.Fire:
				n.queue_free()
		_find_bridge(w)

	## Casillas del puente: en la fila `row`, hacia la izquierda desde el interruptor, mientras haya
	## suelo con hueco encima.
	func _find_bridge(w: Node) -> void:
		var ss := get_world_2d().direct_space_state
		var solid := func(c: Vector2i) -> bool:
			var q := PhysicsPointQueryParameters2D.new()
			q.position = Vector2(c) * 16.0 + Vector2(8, 8)
			q.collision_mask = 1
			for hit in ss.intersect_point(q, 8):
				if hit.collider is StaticBody2D and hit.collider.get_parent() == w:
					return true
			return false
		var c := col - 1
		# Se salta la parte que queda bajo la plataforma del interruptor.
		while c > col - 6 and solid.call(Vector2i(c, row)) and solid.call(Vector2i(c, row - 1)):
			c -= 1
		while c > col - 64 and solid.call(Vector2i(c, row)) and not solid.call(Vector2i(c, row - 1)):
			_cells.append(Vector2i(c, row))
			c -= 1
		if OS.get_environment("BOSSLOG") != "":
			print("PUENTE fila ", row, " casillas ", _cells)
		if _cells.is_empty():
			return
		# Se parte la colisión del terreno en esa fila: casillas propias para el puente.
		var lo := _cells[-1].x * 16.0
		var hi := (_cells[0].x + 1) * 16.0
		var strip := Rect2(lo, row * 16.0, hi - lo, 16.0)
		for body in w.get_children():
			if not (body is StaticBody2D) or body.collision_layer & 1 == 0:
				continue
			for cs in body.get_children():
				if not (cs is CollisionShape2D) or not (cs.shape is RectangleShape2D) or cs.disabled:
					continue
				var r := Rect2(cs.position - cs.shape.size / 2.0, cs.shape.size)
				if not r.intersects(strip):
					continue
				cs.set_deferred("disabled", true)
				for part in _subtract(r, strip):
					_add_rect(body, part)
			for cell in _cells:
				_shapes[cell] = _add_rect(body, Rect2(Vector2(cell) * 16.0, Vector2(16, 16)))
			break

	static func _subtract(r: Rect2, cut: Rect2) -> Array:
		var out := []
		var i := r.intersection(cut)
		if r.position.y < i.position.y:
			out.append(Rect2(r.position.x, r.position.y, r.size.x, i.position.y - r.position.y))
		if r.end.y > i.end.y:
			out.append(Rect2(r.position.x, i.end.y, r.size.x, r.end.y - i.end.y))
		if r.position.x < i.position.x:
			out.append(Rect2(r.position.x, i.position.y, i.position.x - r.position.x, i.size.y))
		if r.end.x > i.end.x:
			out.append(Rect2(i.end.x, i.position.y, r.end.x - i.end.x, i.size.y))
		return out

	static func _add_rect(body: Node, r: Rect2) -> CollisionShape2D:
		var cs := CollisionShape2D.new()
		var sh := RectangleShape2D.new()
		sh.size = r.size
		cs.shape = sh
		cs.position = r.position + r.size / 2.0
		body.add_child.call_deferred(cs)
		return cs

	func _break(w: Node, cell: Vector2i) -> void:
		var cs: CollisionShape2D = _shapes.get(cell)
		if cs:
			cs.set_deferred("disabled", true)
		# Se borra la casilla del dibujo del terreno.
		for n in w.get_children():
			if n is Sprite2D and not n.centered and n.texture and n.position == Vector2.ZERO \
					and n.texture.get_size() == Vector2(w.data.size_tiles) * 16.0:
				var img: Image = n.texture.get_image()
				img.fill_rect(Rect2i(cell * 16, Vector2i(16, 16)), Color(0, 0, 0, 0))
				(n.texture as ImageTexture).update(img)
				break
		# Bowser cae en cuanto no queda puente bajo él.
		for b in get_tree().get_nodes_in_group("boss"):
			if b is PortBowser and absf(b.global_position.x - (cell.x * 16.0 + 8.0)) < 20.0:
				b.fall()
