extends "res://scripts/freezable_enemy.gd"
@export var left_limit:=600.0
@export var right_limit:=820.0
@export var speed:=45.0
var dir:=-1.0
func _physics_process(delta:float)->void:
 if frozen:return
 position.x+=dir*speed*delta
 if position.x<left_limit or position.x>right_limit:dir*=-1
func damage_player(player:Node)->void:
 if frozen:return
 if player.global_position.y<global_position.y-18: freeze_enemy(); player.velocity.y=-220
 else: player.damage()
