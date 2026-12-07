class_name FreezableEnemy
extends CharacterBody2D

@export var ice_block_scene: PackedScene
var frozen := false

func freeze_from_leaf() -> void:
    freeze_enemy()

func freeze_from_ice_ball() -> void:
    freeze_enemy()

func freeze_enemy() -> void:
    if frozen:
        return
    frozen = true
    set_collision_layer_value(2, false)
    set_collision_mask_value(2, false)
    set_physics_process(false)
    set_process(false)
    if ice_block_scene:
        var block = ice_block_scene.instantiate()
        add_child(block)
        var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
        if shape and shape.shape is RectangleShape2D:
            block.scale = (shape.shape as RectangleShape2D).size / 32.0 + Vector2.ONE * 0.18
    else:
        queue_redraw()

func _draw() -> void:
    if frozen:
        draw_rect(Rect2(-30, -36, 60, 72), Color(0.55, 0.88, 1.0, 0.58), true)
        draw_rect(Rect2(-30, -36, 60, 72), Color("#d8faff"), false, 3.0)
        draw_line(Vector2(-22, -25), Vector2(22, 25), Color("#73cfe9"), 2.0)
        draw_line(Vector2(22, -25), Vector2(-22, 25), Color("#73cfe9"), 2.0)
