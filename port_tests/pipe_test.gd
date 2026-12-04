extends Node
# Prueba local: teletransporta a Mario sobre la tubería del 1-1, entra, sale por la lateral.
var f := 0
var shots := [20, 60, 100, 140, 200, 260, 330, 380]
var phase := 0
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var t := Node.new()
	t.set_script(load("res://port_tests/pipe_driver.gd"))
	get_tree().root.add_child.call_deferred(t)
	get_tree().change_scene_to_file.call_deferred("res://scenes/port/world_1_1.tscn")
