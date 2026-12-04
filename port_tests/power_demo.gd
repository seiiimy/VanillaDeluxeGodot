extends Node
## Demostración grabable (solo local) de la flor de hielo y la Super Hoja sacadas de la reserva.
var sc: Node
var m: PortMario
var f := 0
var phase := "ice_pick"
var t := 0
var g1: PortWalker
var g2: PortWalker
var walk := false
var _blocked := 0
var _jump_hold := 0
var _tail_rel := 0
var _flew := false
var _walk_t := 0
var _last_x := 0.0


## Salta si al andar se queda atascado (tubos, el bloque de hielo); mantiene A para planear al caer.
func _jump_logic() -> void:
	if _jump_hold > 0:
		_jump_hold -= 1
		if _jump_hold == 0:
			_rel("jump")
		return
	_walk_t = _walk_t + 1 if walk else 0
	if walk and _walk_t > 12 and m.is_on_floor() and absf(m.global_position.x - _last_x) < 0.05:
		_blocked += 1
	else:
		_blocked = 0
	_last_x = m.global_position.x
	if _blocked > 3 or (walk and m.is_on_floor() and _enemy_ahead(40.0) and not m.leaf):
		_blocked = 0
		_press("jump")
		_jump_hold = 70 if m.leaf else 24


func _enemy_near(dist: float) -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is PortWalker and e.active and e.mode != PortWalker.Mode.DEAD and e.mode != 3:
			if absf(e.global_position.x - m.global_position.x) < dist and absf(e.global_position.y - m.global_position.y) < 34.0:
				return true
	return false


func _enemy_ahead(dist: float) -> PortWalker:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is PortWalker and e.active and e.mode != PortWalker.Mode.DEAD:
			var dx: float = e.global_position.x - m.global_position.x
			if dx > 0.0 and dx < dist and absf(e.global_position.y - m.global_position.y) < 24.0:
				return e
	return null

func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	load("res://scripts/port/world_1_1.gd").allow_reload = false
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)

func _walker_near(x: float) -> PortWalker:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is PortWalker and absf(e.global_position.x - x) < 40.0:
			return e
	return null

func _press(a: String) -> void:
	Input.action_press(a)

func _rel(a: String) -> void:
	Input.action_release(a)

func _physics_process(_d: float) -> void:
	f += 1
	t += 1
	if f < 30:
		return
	if m == null:
		m = sc.mario
		g1 = _walker_near(392)
		g2 = _walker_near(1000)
	_jump_logic()
	match phase:
		"ice_pick":
			_pick("ice")
			if m.ice:
				phase = "ice_walk"
				t = 0
		"ice_walk":
			walk = t > 40
			var g := _enemy_ahead(44.0)
			if g and t > 40:
				walk = false
				phase = "ice_throw"
				t = 0
		"ice_throw":
			walk = false
			if t == 10:
				_press("run")
			if t == 12:
				_rel("run")
			if t > 70:
				phase = "ice_go"
				t = 0
		"ice_go":
			walk = true
			if m.global_position.x > 440.0 and m.is_on_floor():
				phase = "leaf_pick"
				t = 0
		"leaf_pick":
			walk = false
			_pick("leaf")
			if m.leaf:
				phase = "leaf_go"
				t = 0
		"leaf_go":
			walk = t > 30 and _enemy_ahead(80.0) == null
			if _enemy_near(30.0) and m.tail_t == 0 and _tail_rel == 0:
				_press("run")
				_tail_rel = 2
			if m.global_position.x > 1020.0 and m.is_on_floor() and _enemy_ahead(200.0) == null:
				phase = "leaf_fly"
				t = 0
		"leaf_fly":
			walk = true
			_press("run")
			var x := m.global_position.x
			var pit := (x > 1196.0 and x < 1230.0) or (x > 1680.0 and x < 1712.0) or _enemy_ahead(48.0) != null
			if pit and m.is_on_floor() and _jump_hold == 0:
				_press("jump")
				_jump_hold = 90  # mantener A: planea al caer

			if t > 600 or m.global_position.x > 1820.0:
				get_tree().quit()
	if _tail_rel == -1:
		_press("run")
		_tail_rel = 0
	if _tail_rel > 0:
		_tail_rel -= 1
		if _tail_rel == 0:
			_rel("run")
	if walk:
		_press("move_right")
	else:
		_rel("move_right")
	if OS.get_environment("SHOTAT") != "" and str(f) in OS.get_environment("SHOTAT").split(","):
		get_viewport().get_texture().get_image().save_png("/tmp/shot_%d.png" % f)
	if OS.get_environment("DEMOSHOT") != "" and m and (phase == OS.get_environment("DEMOSHOT")) and t > 45 and t < 82 and t % 6 == 0:
		m.view._viewport.get_texture().get_image().save_png("/tmp/ds_%s_%03d.png" % [phase, t])
	if OS.get_environment("DEMOLOG") != "" and f > 1380 and f < 1540 and f % 6 == 0:
		var es := []
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is PortWalker and absf(e.global_position.x - m.global_position.x) < 120:
				es.append([e.species, int(e.global_position.x), int(e.global_position.y), e.mode])
		print("E ", f, " m ", int(m.global_position.x), ",", int(m.global_position.y), " tail ", m.tail_t, " inv ", m.invulnerable, " ", es)
	if OS.get_environment("DEMOLOG") != "" and f % 30 == 0:
		print(f, " ", phase, " x ", m.global_position.x, " y ", m.global_position.y, " pw ", m.power(), " tail ", m.tail_t)


var _used := false

## Elige el objeto en la reserva con la tecla E (uno a uno) y lo suelta (Q) cuando Mario puede.
func _pick(kind: String) -> void:
	if _used:
		if sc.reserve == "" and not _item_exists():
			_used = false
		return
	if sc.reserve != kind:
		if t % 15 == 0:
			sc._cycle_reserve()
	elif t % 20 == 0 and m.state == PortMario.State.NORMAL:
		sc._use_reserve()
		_used = sc.reserve == ""

func _item_exists() -> bool:
	for c in sc.get_children():
		if c is PortItem:
			return true
	return false
