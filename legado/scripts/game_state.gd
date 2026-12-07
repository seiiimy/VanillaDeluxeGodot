extends Node
var selected_character := "MARIO"
var lives := 3
var coins := 0
var elapsed := 0.0
var checkpoint := Vector2(100,390)
func reset_level()->void:
 coins=0; elapsed=0.0
