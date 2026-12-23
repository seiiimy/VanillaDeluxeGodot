extends Node
## Animaciones de suelo (MMIM): andar, correr, carrera rápida, derrape, giro, parar, agacharse.
## Registra por fotograma el estado del Animator y la orientación del modelo (YAW, grados del MMIM).
## Tramo plano de F01 (672–1184 px). FIXTURE=ROM, MOD_ASSETS.
var sc: Node
var m: PortMario
var f := 0
const STEPS := [
	[0, []], [20, ["move_right"]], [80, ["move_right", "run"]], [200, ["move_left", "run"]],
	[260, []], [290, ["move_left"]], [320, ["move_right"]], [350, []], [380, ["move_down"]], [420, []], [450, ["move_left"]], [470, []]]
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = "F01"
	W.area = 1
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
func _physics_process(_d: float) -> void:
	f += 1
	if f == 30:
		m = sc.mario
		m.get_power("big")
		m.global_position = Vector2(700, 416)  # sobre el suelo del tramo plano (no en el aire durante la pausa de arranque)
		sc.camera.snap_to_target()
	if f < 40:
		return
	var t := f - 40
	for st in STEPS:
		if st[0] == t:
			for a in ["move_left", "move_right", "run", "move_down", "jump"]:
				Input.action_release(a)
			for a in st[1]:
				Input.action_press(a)
	var v = m.view
	if v._mmim_ctrl:
		print("G ", t, " ", v._mmim_ctrl.state_name(), " yaw ", snappedf(v._mm_yaw, 0.1), " vx ", snappedf(m.velocity.x / 32.0, 0.01),
			" skid ", m.skid_state, " face ", m.facing, " pv ", snappedf(rad_to_deg(v._pivot.rotation.y), 0.1))
	if t >= 500:
		get_tree().quit()
