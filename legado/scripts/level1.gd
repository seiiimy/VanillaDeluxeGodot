extends Node2D
@onready var player=$Player
@onready var enemy=$Enemy
@onready var status=$CanvasLayer/Status
@onready var hud=$CanvasLayer/HUD
var completed:=false
func _ready()->void:
 add_to_group("level_ui")
 player.projectile_scene=preload("res://scenes/ice_ball.tscn"); player.ice_muzzle=$Player/IceMuzzle; $Player/Visual.set_character(GameState.selected_character); GameState.reset_level()
 $Player.add_to_group("player")
 $Enemy.add_to_group("enemies")
func _process(delta:float)->void:
 GameState.elapsed+=delta
 hud.text="%s   VIDAS: %d   MONEDAS: %02d   TIEMPO: %03d" % [GameState.selected_character,GameState.lives,GameState.coins,int(GameState.elapsed)]
 if enemy.frozen: status.text="ENEMIGO CONGELADO  |  llega a la bandera"
 if player.position.x>900 and not completed: completed=true; status.text="NIVEL 1 COMPLETADO  |  pulsa R para reiniciar"
 if completed and Input.is_key_pressed(KEY_R): get_tree().reload_current_scene()
 queue_redraw()
func _draw()->void:
 var camera_x=player.global_position.x-512.0
 draw_rect(Rect2(camera_x-512,0,2048,576),Color("#69b9eb"))
 draw_circle(Vector2(camera_x+840,110),62,Color("#fff0b0"))
 draw_rect(Rect2(camera_x-512,450,2048,126),Color("#5cbd3c"))
 draw_rect(Rect2(camera_x-512,490,2048,86),Color("#d98b3b"))
 for x in range(int(camera_x-512),int(camera_x+1536),32): draw_rect(Rect2(x,450,30,16),Color("#9ee65b"))
 
func add_coin()->void: GameState.coins+=1

func complete_level()->void:
 if completed:return
 completed=true
 status.text="NIVEL 1 COMPLETADO  |  pulsa R para reiniciar"
