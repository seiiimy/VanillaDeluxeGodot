extends Node2D

@export var character := "MARIO"

var sprite: Sprite2D
var model_root: Node3D
var viewport: SubViewport
var frozen_flash := 0.0

func _ready() -> void:
	build_3d_character()

func set_character(value: String) -> void:
	character = value.to_upper()
	if is_inside_tree():
		build_3d_character()

func _process(delta: float) -> void:
	frozen_flash = maxf(0.0, frozen_flash - delta)

func build_3d_character() -> void:
	if viewport:
		viewport.queue_free()
	if sprite:
		sprite.queue_free()

	viewport = SubViewport.new()
	viewport.name = "CharacterViewport"
	viewport.size = Vector2i(192, 192)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	var world := Node3D.new()
	world.name = "CharacterWorld"
	viewport.add_child(world)

	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#fff1dc")
	environment.ambient_light_energy = 1.6
	environment_node.environment = environment
	world.add_child(environment_node)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.36
	camera.position = Vector3(0.0, 0.10, 0.95)
	camera.current = true
	world.add_child(camera)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-24.0, 22.0, 0.0)
	key_light.light_energy = 1.6
	world.add_child(key_light)

	var fill_light := OmniLight3D.new()
	fill_light.position = Vector3(-0.18, 0.18, 0.45)
	fill_light.light_energy = 1.0
	fill_light.omni_range = 1.7
	world.add_child(fill_light)

	var model_path := "res://assets/characters/luigi_campaign.glb" if character == "LUIGI" else "res://assets/characters/mario_campaign.glb"
	var model_scene := load(model_path) as PackedScene
	if model_scene == null:
		push_error("No se pudo cargar el modelo 3D: " + model_path)
		return

	model_root = model_scene.instantiate() as Node3D
	model_root.name = "ImportedCharacterModel"
	model_root.position = Vector3(0.0, -0.10, 0.0)
	model_root.scale = Vector3.ONE
	world.add_child(model_root)

	sprite = Sprite2D.new()
	sprite.name = "Rendered3DCharacter"
	sprite.texture = viewport.get_texture()
	sprite.position = Vector2(0.0, -9.0)
	sprite.scale = Vector2(0.43, 0.43)
	add_child(sprite)
