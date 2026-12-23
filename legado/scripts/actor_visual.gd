extends Node2D
@export var tint:=Color.WHITE
func _process(_delta:float)->void: queue_redraw()
func _draw()->void:
 draw_circle(Vector2.ZERO,22,tint); draw_circle(Vector2(-7,-5),3,Color("#17132f")); draw_circle(Vector2(7,-5),3,Color("#17132f")); draw_line(Vector2(-8,8),Vector2(8,8),Color("#17132f"),2.0)
