extends Node
## Registra los estados del Animator del MMIM mientras Mario hace: quieto, andar, correr, derrapar, saltar,
## agacharse, machacar. FIXTURE, WII_DIR, MOD_ASSETS, POWER (opcional). Salida: /tmp/anim_log.txt
var sc: Node
var m: PortMario
var f := 0
var log := PackedStringArray()
var last := ""
func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = "A01"
	W.area = 1
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
func _pa(a: String, on: bool) -> void:
	if on: Input.action_press(a)
	else: Input.action_release(a)
func _physics_process(_d: float) -> void:
	f += 1
	if f < 40: return
	if m == null:
		m = sc.mario
		if OS.get_environment("POWER") != "": m.get_power(OS.get_environment("POWER"))
	var t := f - 40
	match t:
		60: _pa("move_right", true)
		140: _pa("run", true)
		220: _pa("move_right", false)  # derrape
		260: _pa("run", false)
		300: _pa("jump", true)
		330: _pa("jump", false)
		380: _pa("move_down", true)
		430: _pa("move_down", false)
		470: _pa("jump", true)
		475: _pa("jump", false)
		500: _pa("move_down", true)   # machacar en el aire
		540: _pa("move_down", false)
		620:
			get_tree().quit()
	if t % 10 == 0 and t >= 60 and t <= 330 and OS.get_environment("SHOTS") != "":
		m.view._viewport.get_texture().get_image().save_png("%s/s_%03d.png" % [OS.get_environment("SHOTS"), t])
	var c = m.view._mmim_ctrl if m.get("view") and m.view.get("_mmim_ctrl") else null
	var st: String = c.state_name() if c else "(sin controlador MMIM)"
	if st != last:
		log.append("t%d %s vel=%s floor=%s" % [t, st, m.velocity.round(), m.is_on_floor()])
		last = st
	if t % 60 == 0:
		log.append("  .. t%d pos=%s vel=%s st=%s anim=%s" % [t, m.global_position.round(), m.velocity.round(), st, m.view._anim_name])
	if t == 600:
		FileAccess.open("/tmp/anim_log.txt", FileAccess.WRITE).store_string("\n".join(log))
