class_name PortSeesaw
extends AnimatableBody2D
## Sprite 75 «Seesaw lift»: tabla de 256 px (medida del modelo `enemy/seesaw.nsbmd`, que es un
## plano de 256×16 con la textura `seesaw_lift`) que gira sobre su centro según el peso de Mario.
## Ángulo máximo y aceleraciones aproximados (no medidos).

const WIDTH := 256.0
const MAX_ANGLE := deg_to_rad(22.0)

var _w := 0.0  # velocidad angular (rad/f)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = true
	var tex := PortPlatUtil.first_tex("/enemy/seesaw.nsbmd")
	if tex:
		# La textura es vertical (16×64): girada queda 64×16 y se repite a lo largo de la tabla.
		var holder := Node2D.new()
		holder.rotation = -PI / 2.0
		holder.position = Vector2(-WIDTH / 2.0, 8.0)
		add_child(holder)
		var s := Sprite2D.new()
		s.texture = tex
		s.centered = false
		s.region_enabled = true
		s.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.region_rect = Rect2(0, 0, 16, WIDTH)
		holder.add_child(s)
		s.flip_h = true
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(WIDTH, 8)
	cs.shape = r
	cs.one_way_collision = true
	cs.position = Vector2(0, -4)
	add_child(cs)


func _physics_process(_delta: float) -> void:
	var m := PortPlatUtil.mario_of(self)
	if PortPlatUtil.stands_on(m, self):
		var k := clampf((m.global_position.x - global_position.x) / (WIDTH / 2.0), -1.0, 1.0)
		_w += k * 0.0009
	else:
		_w += -rotation * 0.002
	_w *= 0.94
	rotation = clampf(rotation + _w, -MAX_ANGLE, MAX_ANGLE)
	if absf(rotation) >= MAX_ANGLE:
		_w = 0.0
