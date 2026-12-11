extends Node
## Agua (nadar) y deslizarse de barriga con el Animator del MMIM. OUT = carpeta de capturas.
var sc: Node
var m: PortMario
var f := 0
var out := "/tmp/fork_b"
var origin := Vector2.ZERO
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = "A01"
	W.area = 1
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
func _snap(tag: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, tag])
func _st() -> String:
	var v = m.view
	return (v._mmim_ctrl.state_name() + ":" + str(v._mmim_ctrl.layers_to_draw().cur.get("key", ""))).replace("mmim:mario_model_mg|", "") if v and v._mmim_ctrl else "?"
func _log(tag: String) -> void:
	print(tag, " f", f, " st=", _st(), " pos=", m.global_position.round(), " v=", m.velocity.round(), " belly=", m.belly_slide, " water=", m.in_water, " hold=", m.paddle_hold, " floor=", m.is_on_floor())
func _physics_process(_d: float) -> void:
	f += 1
	if f < 40:
		return
	if m == null:
		m = sc.mario
		m.get_power("ice")
	var t := f - 40
	# --- Fase 1: deslizarse de barriga (poder de hielo = traje de pingüino del MMIM) ---
	if t >= 355 and t <= 375 and t % 2 == 0:
		var pp = m.view._mmim_ctrl.params; _log("dbg pc=%d P=%s U=%s G=%s H=%s tr=%s" % [m.paddle_count, pp["Paddle"], pp["Underwater"], pp["onGround"], pp["HoldPaddle"], str(m.view._mmim_ctrl._tr.get("to", -1))])
	match t:
		60: Input.action_press("move_right"); Input.action_press("run")
		150: _log("run"); _snap("belly_0_run"); Input.action_press("move_down")
		170: _log("belly"); _snap("belly_1_slide")
		200: _log("belly"); _snap("belly_2_slide")
		215: Input.action_press("jump")
		220: Input.action_release("jump")
		228: _log("bjump"); _snap("belly_3_jump")
		245: _log("bfall"); _snap("belly_4_fall")
		290: _log("belly_end"); _snap("belly_5_end"); Input.action_release("move_down"); Input.action_release("run"); Input.action_release("move_right")
		330:
			# --- Fase 2: agua alrededor de Mario ---
			origin = m.global_position
			m.water_zone = Rect2(origin.x - 400, origin.y - 220, 900, 300)
			m.global_position += Vector2(0, -60)
			m.velocity = Vector2.ZERO
			_log("water_enter")
		345: _log("sink"); _snap("swim_0_sink")
		360: Input.action_press("jump")
		362: Input.action_release("jump")
		368: _log("paddle"); _snap("swim_1_paddle")
		380: Input.action_press("jump")   # A mantenida tras la brazada: HoldPaddle
		396: _log("hold?")
		420: _log("hold"); _snap("swim_2_hold")
		422: Input.action_release("jump"); Input.action_press("move_right")
		445: _log("swim_right"); _snap("swim_3_right")
		500: Input.action_release("move_right")
		520: _log("end"); _snap("swim_4_end"); get_tree().quit()
