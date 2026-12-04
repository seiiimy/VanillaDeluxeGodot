class_name IceBall
extends Area2D

@export var speed := 420.0
@export var lifetime := 2.5
var direction := 1

func launch(new_direction: int) -> void:
    direction = 1 if new_direction >= 0 else -1
    rotation = 0 if direction > 0 else PI
    get_tree().create_timer(lifetime).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
    position.x += direction * speed * delta
    for target in get_overlapping_bodies():
        if target.has_method("freeze_from_ice_ball"):
            target.freeze_from_ice_ball()
            queue_free()
            return

func _draw() -> void:
    draw_circle(Vector2.ZERO, 11.0, Color("#a9efff"))
    draw_circle(Vector2(-3.0, -3.0), 3.0, Color.WHITE)
    draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 20, Color("#d8faff"), 2.0)
