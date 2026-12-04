extends Node
## Benchmark sin gráficos: carga cada zona (ZONES=A01_1,A02_1,...) y simula FRAMES fotogramas con
## Mario corriendo a la derecha. Mide carga, tiempo de proceso y de física por fotograma y memoria.
## Salida CSV en OUT.
var _zones: PackedStringArray
var _i := -1
var _f := 0
var _world: Node
var _t_load := 0.0
var _proc := []
var _phys := []
var _out: FileAccess
var _last := 0
var _ready_w := false
var _died := false
const W := preload("res://scripts/port/world_1_1.gd")


func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	W.allow_reload = false
	Engine.max_fps = 0  # sin tope: el tiempo entre fotogramas es el coste real de CPU
	_zones = OS.get_environment("ZONES").split(",")
	_out = FileAccess.open(OS.get_environment("OUT"), FileAccess.WRITE)
	_out.store_line("zona,carga_ms,cpu_fotograma_media_ms,cpu_fotograma_p99_ms,cpu_fotograma_max_ms,nodos,memoria_mb")
	_next()


func _next() -> void:
	if _world:
		_report()
		_world.queue_free()
		_world = null
		Input.action_release("move_right")
		await get_tree().process_frame
	_i += 1
	if _i >= _zones.size():
		_out.close()
		get_tree().quit()
		return
	var z := _zones[_i].split("_")
	W.level = z[0]; W.area = int(z[1]); W.entry = -1; W.checkpoint = Vector2.ZERO
	var t0 := Time.get_ticks_usec()
	_world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(_world)
	_world.reload_requested.connect(func(): _died = true)
	while _world.get("mario") == null:
		if OS.get_environment("BDBG") != "": print("esperando ", _zones[_i])
		await get_tree().process_frame
	_t_load = (Time.get_ticks_usec() - t0) / 1000.0
	_proc.clear(); _phys.clear(); _f = 0; _last = Time.get_ticks_usec(); _ready_w = true


func _process(_d: float) -> void:
	if _world == null or not _ready_w:
		return
	var now := Time.get_ticks_usec()
	_f += 1
	if _f > 30:
		Input.action_press("move_right")
		# Sin gráficos y sin límite de FPS, el tiempo entre fotogramas es el coste de CPU del juego.
		_proc.append((now - _last) / 1000.0)
	_last = now
	if _f >= int(OS.get_environment("FRAMES")) + 30 or _died:
		_died = false
		_ready_w = false
		_next()


func _report() -> void:
	var p: Array = _proc.duplicate(); p.sort()
	var q: Array = _phys.duplicate(); q.sort()
	var avg := func(a: Array) -> float: return a.reduce(func(x, y): return x + y, 0.0) / maxf(1, a.size())
	_out.store_line("%s,%.1f,%.3f,%.3f,%.3f,%d,%.1f" % [_zones[_i], _t_load, avg.call(p), p[int(p.size() * 0.99)] if p.size() else 0.0,
		p[-1] if p.size() else 0.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	_out.flush()
