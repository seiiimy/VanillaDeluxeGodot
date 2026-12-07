extends Node
## Estrella + retroceso: capturas en /tmp/fork_c. POWER=big|fire|"" (opcional).
var sc: Node
var m: PortMario
var f := 0
var out := "/tmp/fork_c"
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
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, OS.get_environment("POWER"), tag])
func _physics_process(_d: float) -> void:
	f += 1
	if f < 40:
		return
	if m == null:
		m = sc.mario
	var t := f - 40
	match t:
		0:
			m.get_power(OS.get_environment("POWER"))
			print("start size=", m.size)
		10: _snap("a_idle")
		20: m.star()
		30: Input.action_press("move_right"); Input.action_press("run")
		60: _snap("b_star_run")
		90: Input.action_press("jump")
		100: _snap("c_star_jump")
		105: Input.action_release("jump")
		150: print("star_t=", m.star_t, " vx=", m.velocity.x)
		160:
			m.star_t = 0.0
			Input.action_release("move_right"); Input.action_release("run")
		200: m.knock(m.global_position.x + 20.0); print("knock", m.knockback, m.velocity)
		205: _snap("d_knock1")
		215: _snap("e_knock2")
		230: _snap("f_knock3")
		250: _snap("g_knock4")
		280: print("knock after", m.knockback, m.input_enabled); _snap("h_after")
		300: get_tree().quit()
	if t in [210, 225, 240, 260]:
		print("t", t, " knock=", m.knockback, " floor=", m.is_on_floor(), " st=", sc.mario.view._mmim_ctrl.state_name() if sc.mario.view and sc.mario.view._mmim_ctrl else "-")
