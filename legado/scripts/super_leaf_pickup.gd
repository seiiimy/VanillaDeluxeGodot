class_name SuperLeafPickup
extends Area2D

@export var bob_height := 5.0
@export var bob_speed := 3.0
var start_position: Vector2

func _ready() -> void:
    start_position = position
    body_entered.connect(_on_body_entered)

func _process(_delta: float) -> void:
    position = start_position + Vector2.UP * sin(Time.get_ticks_msec() / 1000.0 * bob_speed) * bob_height

func _on_body_entered(body: Node2D) -> void:
    if body.has_method("pick_up_leaf"):
        body.pick_up_leaf()
        queue_free()
