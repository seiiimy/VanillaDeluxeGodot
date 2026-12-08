extends Node
## Prueba de plataformas y objetos (sprites del trabajo PLATAFORMAS): pone a Mario en X,Y del
## nivel LEVEL (área AREA) y guarda capturas en OUT a los fotogramas SHOTS. HOLD=acción[,acción]
## se mantiene pulsada desde HOLDF; JUMPF=fotograma de un salto.
var world: Node
var f := 0
var _s0 := -1
var _beat_log := 0
var _cams: PackedStringArray
func _ready() -> void:
	process_physics_priority = 20  # después de la cámara (10)
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	var W = load("res://scripts/port/world_1_1.gd")
	W.level = OS.get_environment("LEVEL")
	W.area = int(OS.get_environment("AREA")) if OS.get_environment("AREA") != "" else 1
	world = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(world)
func _physics_process(_d: float) -> void:
	f += 1
	var m = world.get("mario")
	if m == null:
		return
	# SWEEP="x0,y0,vx": desde el fotograma 30 Mario se desplaza solo (posición forzada) y cada 2 f se
	# imprime "P f tipo cx cy x y" de cada actor creado por un sprite (comparación con melonDS).
	var sw := OS.get_environment("SWEEP")
	# SWEEP_T: empezar cuando el reloj del nivel llegue a ese valor (el del original al empezar su
	# recorrido), para que música, golpes de música y temporizadores vayan alineados con él.
	if sw != "" and _s0 < 0 and f >= 30 and (OS.get_environment("SWEEP_T") == "" or world.time_left <= float(OS.get_environment("SWEEP_T"))):
		_s0 = f
		print("S0 %d tiempo %.4f musica %d mario %s %s" % [f, world.time_left, PortSound.bgm_beat_frame, m.state, m.global_position])
	if sw != "" and _s0 >= 0:
		var a := sw.split(",")
		m.global_position = Vector2(float(a[0]) + float(a[2]) * (f - _s0), float(a[1]))
		m.velocity = Vector2.ZERO
		world.camera.set("_locked", true)  # la cámara sigue a Mario sin el alcance gradual (como el original aquí)
		# SWEEP_CAM: borde izquierdo de la cámara del original cada 2 f (trazar.py), para que los actores
		# aparezcan en el mismo momento que en el original.
		if _cams.is_empty() and OS.get_environment("SWEEP_CAM") != "":
			_cams = FileAccess.get_file_as_string(OS.get_environment("SWEEP_CAM")).split("\n", false)
		var ci := (f - _s0) / 2
		if ci < _cams.size():
			world.camera.set("_ds", float(_cams[ci]))  # después de la cámara (prioridad 20): borde izquierdo exacto
		if PortSound.bgm_beat != _beat_log:
			_beat_log = PortSound.bgm_beat
			print("B %d" % [f - _s0])
		if f % 60 == 0:
			print("C %d %.1f %.1f %d %d" % [f - _s0, world.camera.ds_left(), m.global_position.x, world.get_child_count(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		if f % 2 == 0:
			for c in world.get_children():
				if c.has_meta("sprite") and c is Node2D:
					var sp: Array = c.get_meta("sprite")
					var tp: Vector2 = c.trace_pos() if c.has_method("trace_pos") else c.global_position
					print("P %d %d %d %d %.3f %.3f" % [f - _s0, sp[0], sp[1].x, sp[1].y, tp.x, tp.y])
	if f == 30 and OS.get_environment("X") != "":
		m.global_position = Vector2(float(OS.get_environment("X")), float(OS.get_environment("Y")))
		m.velocity = Vector2.ZERO
		world.camera.snap_to_target()
	if OS.get_environment("X2") != "" and f == int(OS.get_environment("F2")):
		m.global_position = Vector2(float(OS.get_environment("X2")), float(OS.get_environment("Y2")))
		m.velocity = Vector2.ZERO
	if OS.get_environment("HOLD") != "" and f == int(OS.get_environment("HOLDF")):
		for a in OS.get_environment("HOLD").split(","):
			Input.action_press(a)
	if OS.get_environment("JUMPF") != "":
		for jf in OS.get_environment("JUMPF").split(","):
			if f == int(jf): Input.action_press("jump")
			if f == int(jf) + 20: Input.action_release("jump")
	if OS.get_environment("EVERY") != "" and f >= 30:
		print("f ", f, " pos ", m.global_position, " v ", m.velocity / 60.0)
	elif f % 10 == 0 and f >= 30:
		print("f ", f, " pos ", m.global_position.round(), " v ", (m.velocity / 60.0).snapped(Vector2(0.01, 0.01)), " floor ", m.is_on_floor(), " st ", m.state)
	# ACT=NombreDeClase: estado de esos actores cada 30 fotogramas (sin capturas: barato de leer).
	if OS.get_environment("ACT") != "" and f % 30 == 0:
		for c in world.get_children():
			var sc = c.get_script()
			if sc and sc.get_global_name() == OS.get_environment("ACT"):
				print("act ", f, " ", c.debug_state() if c.has_method("debug_state") else str(c.global_position.round()))
	# MAPA=f1,f2: mapa de texto de 40×15 casillas alrededor de Mario (# sólido, - solo desde arriba,
	# M Mario, letras = actores con su leyenda). Mucho más barato de leer que una captura.
	# SLOPES="x0,y0,x1,y1" (casillas): polígonos de cuesta y rectángulos sólidos de esa zona, en f 31.
	if f == 31 and OS.get_environment("SLOPES") != "":
		var b := OS.get_environment("SLOPES").split(",")
		var area := Rect2(float(b[0]) * 16, float(b[1]) * 16, (float(b[2]) - float(b[0])) * 16, (float(b[3]) - float(b[1])) * 16)
		for poly in world.data.get("slopes", []):
			var pr := Rect2(poly[0], Vector2.ZERO)
			for q in poly:
				pr = pr.expand(q)
			if pr.intersects(area):
				print("cuesta ", poly)
		for r in world.data.get("cap_rects", []):
			if Rect2(r).intersects(area):
				print("tapa ", r)
		for r in world.data.get("solid_rects", []):
			var rr: Rect2 = Rect2(r) if r is Rect2 else Rect2(r.position * 16, r.size * 16) if r is Rect2i else Rect2()
			if rr.intersects(area) or Rect2(rr.position * 16, rr.size * 16).intersects(area):
				print("sólido ", r)
	for mf in OS.get_environment("MAPA").split(","):
		if mf != "" and f == int(mf):
			_mapa(m)
	for s in OS.get_environment("SHOTS").split(","):
		if s != "" and f == int(s):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [OS.get_environment("OUT"), OS.get_environment("TAG"), f])
	if OS.get_environment("FRAMES") != "" and f >= int(OS.get_environment("FRAMES")):
		get_tree().quit()


func _mapa(m: Node2D) -> void:
	var c0 := Vector2i(floori(m.global_position.x / 16.0) - 20, floori(m.global_position.y / 16.0) - 10)
	var grid := []
	var space: PhysicsDirectSpaceState2D = world.get_world_2d().direct_space_state
	for y in 15:
		var row := ""
		for x in 40:
			var q := PhysicsPointQueryParameters2D.new()
			q.position = Vector2(c0.x + x, c0.y + y) * 16.0 + Vector2(8, 8)
			q.collision_mask = 1
			q.collide_with_areas = false
			var hit: Array = space.intersect_point(q, 4)
			var ch := "."
			for h in hit:
				var o = h.collider
				if o is CollisionObject2D:
					var so = o.shape_owner_get_owner(o.shape_find_owner(h.shape))
					ch = "-" if so is CollisionShape2D and so.one_way_collision else "#"
					if ch == "#":
						break
			row += ch
		grid.append(row)
	var legend := {}
	for n in world.get_children():
		if not (n is Node2D) or n == m:
			continue
		var sc = n.get_script()
		var nm: String = sc.get_global_name() if sc else ""
		if nm == "" or nm in ["PortFollowCamera", "PortCamZones", "PortCamera"]:
			continue
		var cell := Vector2i((n.global_position / 16.0).floor()) - c0
		if n is CharacterBody2D or n is AnimatableBody2D or n.is_in_group("enemies"):
			cell.y -= 1 if n.is_in_group("enemies") else 0
		if cell.x < 0 or cell.x >= 40 or cell.y < 0 or cell.y >= 15:
			continue
		if not legend.has(nm):
			legend[nm] = String.chr(97 + legend.size() % 26)
		var r: String = grid[cell.y]
		grid[cell.y] = r.substr(0, cell.x) + legend[nm] + r.substr(cell.x + 1)
	var mc := Vector2i((m.global_position / 16.0 - Vector2(0, 0.5)).floor()) - c0
	if mc.y >= 0 and mc.y < 15:
		var r2: String = grid[mc.y]
		grid[mc.y] = r2.substr(0, mc.x) + "M" + r2.substr(mc.x + 1)
	print("mapa f%d casilla %s" % [f, c0])
	for r in grid:
		print("| " + r)
	for k in legend:
		print("  %s %s" % [legend[k], k.trim_prefix("Port")])
