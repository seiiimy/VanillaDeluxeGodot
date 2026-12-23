class_name PlayerPowerups
extends CharacterBody2D
enum Powerup { NONE, SUPER_LEAF, ICE_FLOWER }
@export var move_speed:=180.0
@export var jump_velocity:=-360.0
@export var glide_fall_speed:=50.0
@export var projectile_scene:PackedScene
@export var ice_muzzle:Marker2D
var powerup:Powerup=Powerup.NONE
var facing:=1
var tail_timer:=0.0
var invulnerable:=0.0
var spawn_position:=Vector2.ZERO
func _ready()->void: spawn_position=global_position
func _physics_process(delta:float)->void:
 if invulnerable>0: invulnerable-=delta
 if not is_on_floor():
  velocity+=get_gravity()*delta
  if powerup==Powerup.SUPER_LEAF and Input.is_action_pressed("jump"): velocity.y=max(velocity.y,glide_fall_speed)
 var axis:=Input.get_axis("move_left","move_right")
 velocity.x=move_toward(velocity.x,axis*move_speed,move_speed*8.0*delta)
 if axis!=0: facing=1 if axis>0 else -1
 if Input.is_action_just_pressed("jump") and is_on_floor(): velocity.y=jump_velocity
 if powerup==Powerup.ICE_FLOWER and Input.is_action_just_pressed("powerup_action"): shoot_ice_ball()
 if powerup==Powerup.SUPER_LEAF and Input.is_action_just_pressed("tail_attack"):
  tail_timer=0.18
  tail_attack()
 if global_position.y>650: respawn()
 move_and_slide()
 for i in get_slide_collision_count():
  var hit=get_slide_collision(i).get_collider()
  if hit and hit.has_method("damage_player"): hit.damage_player(self)
func damage()->void:
 if invulnerable>0:return
 if powerup!=Powerup.NONE: powerup=Powerup.NONE; invulnerable=1.2
 else: GameState.lives-=1; respawn(); invulnerable=2.0
func respawn()->void:
 global_position=GameState.checkpoint if GameState.checkpoint!=Vector2.ZERO else spawn_position
 velocity=Vector2.ZERO
func pick_up_leaf()->void: powerup=Powerup.SUPER_LEAF
func pick_up_ice_flower()->void: powerup=Powerup.ICE_FLOWER
func tail_attack()->void:
 if powerup!=Powerup.SUPER_LEAF:return
 var space:=get_world_2d().direct_space_state
 var center:=global_position+Vector2(facing*34.0,0)
 var query:=PhysicsShapeQueryParameters2D.new()
 var shape:=CircleShape2D.new()
 shape.radius=34.0
 query.shape=shape
 query.transform=Transform2D(0.0,center)
 query.exclude=[get_rid()]
 for hit in space.intersect_shape(query,8):
  var target=hit.collider
  if target and target.has_method("freeze_from_leaf"):
   target.freeze_from_leaf()
func shoot_ice_ball()->void:
 if not projectile_scene or not ice_muzzle:return
 var ball=projectile_scene.instantiate(); get_tree().current_scene.add_child(ball); ball.global_position=ice_muzzle.global_position; ball.launch(facing)
func capture_state()->Dictionary:return {"position":global_position,"velocity":velocity,"powerup":powerup}
func restore_state(state:Dictionary)->void:global_position=state.position; velocity=state.velocity; powerup=state.powerup
