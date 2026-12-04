class_name PortIceball
extends CharacterBody2D
## Bola de hielo (flor de hielo de Mario vs Luigi; gráficos de la copia del jugador). Movimiento de su
## `IceballProjectile` comparado con su `FireballProjectile`: velocidad 4,25 frente a 6,5, gravedad la
## mitad, el mismo bote y se rompe al segundo bote. Se aplica esa proporción a la bola de fuego medida
## del original. Congela al enemigo que toca en un bloque de hielo (PortIceBlock).

const F := 60.0
const VX := PortFireball.VX * 4.25 / 6.5
const G := PortFireball.G * 0.5
const MAX_FALL := PortFireball.MAX_FALL
const BOUNCE := PortFireball.BOUNCE

var dir := 1
var vy := 2.5625
var _t := 0
var _bounces := 0
var _spr := Sprite2D.new()
var _frames := []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(6, 6)
	cs.shape = r
	cs.position = Vector2(0, -3)
	add_child(cs)
	for i in 4:
		var t := PortModAssets.tex("iceball_%d.png" % i)
		if t:
			_frames.append(t)
	_spr.position = Vector2(0, -4)
	_spr.flip_h = dir < 0
	if not _frames.is_empty():
		_spr.texture = _frames[0]
	add_child(_spr)
	add_to_group("iceballs")


func _physics_process(_delta: float) -> void:
	_t += 1
	if OS.get_environment("IBLOG") != "": print("IB ", _t, " ", global_position, " vy ", vy, " b ", _bounces)
	if not _frames.is_empty():
		_spr.texture = _frames[(_t / 3) % _frames.size()]
	vy = minf(vy + G, MAX_FALL)
	var hit := move_and_collide(Vector2(dir * VX, 0))
	if hit:
		_die()
		return
	hit = move_and_collide(Vector2(0, vy))
	if hit and vy > 0.0:
		_bounces += 1
		if _bounces >= 2:  # DestroyOnSecondBounce
			_die()
			return
		vy = BOUNCE
	elif hit:
		_die()
		return
	if _enemy_hit():
		return
	var cam := get_viewport().get_camera_2d()
	if cam and cam.has_method("ds_left"):
		var l: float = cam.ds_left()
		if global_position.x < l - 16.0 or global_position.x > l + 272.0 or global_position.y > 800.0:
			queue_free()


func _enemy_hit() -> bool:
	var me := Rect2(global_position.x - 4.0, global_position.y - 8.0, 8.0, 8.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is PortWalker) or not e.active or e.mode == PortWalker.Mode.DEAD:
			continue
		var er := Rect2(e.global_position.x - 7.0, e.global_position.y - 16.0, 14.0, 16.0)
		if me.intersects(er):
			PortIceBlock.freeze(e)
			_die(false)
			return true
	return false


func _die(sound := true) -> void:
	if sound:
		PortSound.mod_se("iceball_break", "SE_OBJ_FIREBALL_DISAPP")
	var p := get_parent()
	if p:
		for k in 3:  # trocitos de hielo
			var b := Bit.new()
			b.texture = PortModAssets.tex("iceball_bit_%d.png" % (4 + k))
			b.position = global_position + Vector2(0, -4)
			b.v = Vector2((k - 1) * 0.8, -1.5 - k * 0.3)
			p.add_child(b)
	queue_free()


class Bit extends Sprite2D:
	var v := Vector2.ZERO
	var _t := 0
	func _physics_process(_d: float) -> void:
		_t += 1
		position += v
		v.y += 0.2
		modulate.a = 1.0 - _t / 20.0
		if _t >= 20:
			queue_free()
