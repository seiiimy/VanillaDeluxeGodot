extends Node3D
var selected := 0
@onready var mario=$Mario
@onready var luigi=$Luigi
@onready var label=$CanvasLayer/Label
func _ready()->void: update_view()
func _unhandled_input(event:InputEvent)->void:
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_LEFT or event.keycode==KEY_RIGHT: selected=1-selected; update_view()
  if event.keycode==KEY_ENTER:
   GameState.selected_character="MARIO" if selected==0 else "LUIGI"
   get_tree().change_scene_to_file("res://scenes/level1.tscn")
func update_view()->void:
 mario.visible=selected==0; luigi.visible=selected==1; label.text="SELECCIONA PERSONAJE\n\n[ %s ]\n\nFlechas: cambiar   Enter: jugar" % ("MARIO" if selected==0 else "LUIGI")
