extends Node
## Trepar y cargar: planta trepadora junto a Mario (sube, baja, salta) y un caparazón parado que se coge
## con correr, se lleva y se lanza. Capturas en /tmp/fork_a. FIXTURE, MOD_ASSETS, WII_DIR.
var sc: Node
var m: PortMario
var f := 0
var out := "/tmp/fork_a"
var shell: PortWalker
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
func _physics_process(_d: float) -> void:
	f += 1
	if f < 40:
		return
	if m == null:
		m = sc.mario
		m.get_power("x")
	var t := f - 40
	match t:
		0:
			shell = PortWalker.new()
			shell.species = "koopa"
			shell.position = m.global_position + Vector2(20, 0)
			sc.add_child(shell)
			Input.action_press("run")
		10:
			shell.active = true
			shell.mode = PortWalker.Mode.SHELL
			print("pick ", m.pick_up(shell))
			shell.carried_by = m
		30: _snap("a_carry_idle")
		40: Input.action_press("move_right")
		70: _snap("b_carry_walk")
		80: Input.action_press("move_up")
		95: _snap("c_headcarry")
		100: Input.action_release("move_up")
		110: Input.action_press("jump")
		118: _snap("d_carry_jump")
		125: Input.action_release("jump")
		150: Input.action_release("move_right"); Input.action_release("run")
		160: _snap("e_thrown")
		200:
			var v := PortVine.new()
			v.length = 140.0
			v.position = Vector2(m.global_position.x, m.global_position.y)
			sc.add_child(v)
			Input.action_press("move_up")
		230:
			_snap("f_climb_up")
			m.invulnerable = 0.0
			m.view._viewport.get_texture().get_image().save_png(out + "/vp_climb.png")
			print("VIEWPOS ", m.view._sprite.global_position, " vis ", m.view.visible, " ", m.view._sprite.visible, " mod ", m.view._sprite.modulate, " scale ", m.view._sprite.scale)
		260:
			m.invulnerable = 0.0
			await get_tree().process_frame
			_snap("g_climb_up2")
			m.view._viewport.get_texture().get_image().save_png(out + "/vp_climb2.png")
		280: Input.action_release("move_up"); Input.action_press("move_down")
		290: _snap("h_climb_down")
		310: Input.action_release("move_down"); Input.action_press("move_up")
		330: Input.action_press("jump")
		335: Input.action_release("jump"); Input.action_release("move_up"); Input.action_press("move_left")
		350: _snap("i_jump_off")
		380: get_tree().quit()
	if t >= 10 and t <= 24 and shell and is_instance_valid(shell):
		print("  t", t, " shell ", shell.mode, " x ", shell.global_position.round(), " vx ", shell._shell_vx, " carried ", shell.carried_by != null, " mario ", m.global_position.round(), " holding ", m.holding)
	if t % 20 == 0:
		print("t", t, " st ", m.state, " pos ", m.global_position.round(), " hold ", m.holding, " climb_mv ", m.climb_moving, " shell ", shell.mode if shell else -1, " ctrl ", m.view.get("_mmim_ctrl").state_name() if m.get("view") and m.view.get("_mmim_ctrl") else "")
