extends Node2D
var player: PlayerPowerups
var enemy: FreezableEnemy
var status := "Recoge un power-up"
func _ready() -> void:
 player=$Player; enemy=$Enemy; player.projectile_scene=preload("res://scenes/ice_ball.tscn"); player.ice_muzzle=$Player/IceMuzzle
func _process(_delta: float) -> void:
 if Input.is_key_pressed(KEY_1): player.pick_up_leaf(); status="SUPER HOJA | ESPACIO + K para planear y golpear"
 if Input.is_key_pressed(KEY_2): player.pick_up_ice_flower(); status="FLOR DE HIELO | J para lanzar hielo"
 if enemy.frozen: status="ENEMIGO CONGELADO | bloque de hielo creado"
 $CanvasLayer/Status.text=status; queue_redraw()
func _draw() -> void:
 draw_rect(Rect2(0,0,960,540),Color("#17132f"))
 for y in range(0,390,4): draw_rect(Rect2(0,y,960,4),Color("#30204f").lerp(Color("#b34e91"),float(y)/390.0))
 draw_circle(Vector2(770,135),72,Color("#ffd6a0")); draw_rect(Rect2(0,390,960,150),Color("#11162e"))
 for x in range(-500,1500,48): draw_line(Vector2(480,390),Vector2(x,540),Color("#8b4ea6",0.65),1.0)
 for y in range(400,541,22): draw_line(Vector2(0,y),Vector2(960,y),Color("#8b4ea6",0.65),1.0)
 draw_string(ThemeDB.fallback_font,Vector2(28,34),"VANILLA DELUXE | GODOT GAMEPLAY TEST",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("#f4edff"))
 draw_string(ThemeDB.fallback_font,Vector2(28,64),"1 = Super Hoja   2 = Flor de Hielo   A/D = mover   Espacio = saltar",HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("#b9f6e8"))
 draw_string(ThemeDB.fallback_font,Vector2(28,510),"ESCENA JUGABLE CON RECURSOS IMPORTADOS",HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("#f7c6e7"))
