extends Node
## Prueba de regresión: un caso por proceso (variable CASO). Recorre las acciones típicas de cada forma
## o mecánica con entradas fijas; la vista imprime los estados del Animator del MMIM (ANIMLOG=1) y
## tools/regresion.sh los compara con port_tests/baseline/. No cambia nada del juego.
## Casos: small big fire ice leaf shell hammer propeller mini climb carry swim star knock
var sc: Node
var m: PortMario
var f := 0
var caso := OS.get_environment("CASO")
var shell: PortWalker
const FIN := 340


func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.allow_reload = false
	W.level = "A01"
	W.area = 1
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)


func _press(a: String) -> void:
	Input.action_press(a)


func _release(a: String) -> void:
	Input.action_release(a)


func _physics_process(_d: float) -> void:
	f += 1
	if f < 40:
		return
	if m == null:
		m = sc.mario
	var t := f - 40
	if t == 0:
		print("CASO ", caso)
		match caso:
			"small", "climb", "swim":
				pass
			"big", "carry", "star", "knock":
				m.get_power("x")  # grande sin poder
			_:
				m.get_power(caso)
	if t >= FIN:
		print("FIN ", caso, " pos ", m.global_position.round(), " st ", m.state)
		get_tree().quit()
		return
	match caso:
		"climb": _climb(t)
		"carry": _carry(t)
		"swim": _swim(t)
		"star": _star(t)
		"knock": _knock(t)
		_: _forma(t)


## Andar, correr, saltar, agacharse, machacar y la acción del poder.
## Machacar y agacharse van al final: tras el machaque el Animator puede quedar en bucle
## `crouch start` ⇄ `crouch` y con Mario grande `_blocked_above()` puede dejarlo agachado.
func _forma(t: int) -> void:
	match t:
		20: _press("jump")
		35: _release("jump")
		60: _press("move_right")
		95: _press("run")
		140: _press("jump")
		155: _release("jump")
		172: _release("run"); _release("move_right")
		185:
			match caso:
				"fire", "ice", "hammer", "leaf":
					_press("run")
				"propeller", "mini":
					_press("jump")
				"shell":
					_press("move_left"); _press("run")
		189:
			if caso in ["fire", "ice", "hammer", "leaf"]:
				_release("run")
		197:
			if caso == "propeller":
				_press("run")
		201:
			if caso == "propeller":
				_release("run")
		210:
			if caso == "shell":
				_press("move_down")
			if caso == "mini":
				_release("jump")
		235:
			for a in ["jump", "run", "move_right", "move_left", "move_down"]:
				_release(a)
		260: _press("jump")
		272: _release("jump"); _press("move_down")
		300: _release("move_down")
		310: _press("move_down")
		335: _release("move_down")


func _climb(t: int) -> void:
	match t:
		10:
			var v := PortVine.new()
			v.length = 140.0
			v.position = m.global_position
			sc.add_child(v)
			_press("move_up")
		80: _release("move_up"); _press("move_down")
		100: _release("move_down")
		130: _press("move_up")
		160: _press("jump")
		166: _release("jump"); _release("move_up"); _press("move_left")
		200: _release("move_left")


func _carry(t: int) -> void:
	match t:
		0:
			shell = PortWalker.new()
			shell.species = "koopa"
			shell.position = m.global_position + Vector2(20, 0)
			sc.add_child(shell)
			_press("run")
		10:
			shell.active = true
			shell.mode = PortWalker.Mode.SHELL
			m.pick_up(shell)
			shell.carried_by = m
		40: _press("move_right")
		80: _press("move_up")
		100: _release("move_up")
		110: _press("jump")
		125: _release("jump")
		150: _release("move_right"); _release("run")
		200: m.invulnerable = 0.0


func _swim(t: int) -> void:
	match t:
		10:
			var o := m.global_position
			m.water_zone = Rect2(o.x - 400, o.y - 220, 900, 300)
			m.global_position += Vector2(0, -60)
			m.velocity = Vector2.ZERO
		40: _press("jump")
		42: _release("jump")
		80: _press("jump")
		82: _release("jump")
		100: _press("jump")
		150: _release("jump"); _press("move_right")
		200: _release("move_right")


func _star(t: int) -> void:
	match t:
		10: m.star()
		20: _press("move_right"); _press("run")
		70: _press("jump")
		85: _release("jump")
		140: _release("move_right"); _release("run")
		170: m.star_t = 0.0


func _knock(t: int) -> void:
	match t:
		20: m.knock(m.global_position.x + 20.0)
		120: _press("move_right")
		160: _release("move_right")
