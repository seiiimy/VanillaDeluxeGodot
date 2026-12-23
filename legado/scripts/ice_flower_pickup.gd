class_name IceFlowerPickup
extends Area2D

func _ready() -> void:
    body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
    if body.has_method("pick_up_ice_flower"):
        body.pick_up_ice_flower()
        queue_free()
