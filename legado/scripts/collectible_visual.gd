extends Node2D
@export var kind:="coin"
var t:=0.0
func _process(delta:float)->void: t+=delta; queue_redraw()
func _draw()->void:
 if kind=="coin":
  var w=8.0+abs(sin(t*5.0))*8.0; draw_ellipse_custom(Vector2.ZERO,Vector2(w,14),Color("#ffe35b")); draw_ellipse_custom(Vector2.ZERO,Vector2(max(2,w-4),10),Color("#f5a62b"))
 elif kind=="pipe":
  draw_rect(Rect2(-24,-35,48,35),Color("#2cae4b")); draw_rect(Rect2(-30,-40,60,12),Color("#7be052")); draw_rect(Rect2(-18,-28,36,28),Color("#16853d"))
 elif kind=="flag":
  draw_line(Vector2(0,-80),Vector2(0,15),Color("#f4f0d0"),4); draw_colored_polygon(PackedVector2Array([Vector2(2,-78),Vector2(42,-63),Vector2(2,-48)]),Color("#f15e86"))
func draw_ellipse_custom(c:Vector2,r:Vector2,col:Color)->void:
 var pts:=PackedVector2Array()
 for i in range(24):
  var a=TAU*float(i)/24.0
  pts.append(c+Vector2(cos(a)*r.x,sin(a)*r.y))
 draw_colored_polygon(pts,col)
