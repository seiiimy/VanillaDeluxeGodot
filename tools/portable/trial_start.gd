extends Control
## Isolated launch scene for the existing GDScript prototype.
const WORLD := preload("res://scripts/port/world_1_1.gd")
var message := Label.new()
var play := Button.new()
var choose := Button.new()


func _ready() -> void:
	var root := get_tree().root
	root.content_scale_size = Vector2i(384, 216)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	var bg := ColorRect.new()
	bg.color = Color("#111d33")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.position = Vector2(40, 24)
	box.size = Vector2(304, 168)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 7)
	add_child(box)
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	title.text = "Vanilla Deluxe"
	box.add_child(title)
	var test := Label.new()
	test.text = "WORLD 1   /   PLATFORM TEST"
	test.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	test.add_theme_color_override("font_color", Color("#ffcd64"))
	test.add_theme_font_size_override("font_size", 10)
	box.add_child(test)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size", 10)
	box.add_child(message)
	for b in [play, choose]:
		b.custom_minimum_size.y = 28
		b.add_theme_font_size_override("font_size", 12)
		box.add_child(b)
	choose.pressed.connect(pick_file)
	play.pressed.connect(start)
	RomStore.rom_loaded.connect(refresh)
	RomStore.rom_failed.connect(func(reason: String): message.text = reason)
	refresh()


func pick_file() -> void:
	if OS.has_feature("ios"):
		for file in DirAccess.get_files_at("user://"):
			if file.get_extension().to_lower() == "nds":
				RomStore.load_rom_path("user://".path_join(file))
				return
		message.text = "Copy your .nds into this app's folder in Files, then tap Choose again."
		return
	RomStore.open_picker()


func refresh() -> void:
	play.visible = RomStore.is_ready()
	if play.visible:
		play.text = "Continue on map" if PortGame.saves[0].has("cleared") else "Play 1-1"
		choose.text = "Change game file"
		message.text = "Early Godot gameplay. Saves stay separate from the PC release."
		play.grab_focus()
	else:
		choose.text = "Choose .nds file"
		message.text = "Select your own USA game file. It stays on this device.\nThis test uses the earlier Godot gameplay."
		choose.grab_focus()


func start() -> void:
	if not RomStore.is_ready():
		return
	PortGame.slot = 0
	WORLD.show_bottom = false
	WORLD.wii_hud = false
	if PortGame.current().has("cleared"):
		get_tree().change_scene_to_file("res://scenes/port/world_map.tscn")
		return
	WORLD.level = "A01"
	WORLD.area = 1
	WORLD.entry = -1
	WORLD.carry_time = -1.0
	WORLD.checkpoint = Vector2.ZERO
	WORLD.lives = WORLD.START_LIVES
	get_tree().change_scene_to_file("res://scenes/port/world_1_1.tscn")
