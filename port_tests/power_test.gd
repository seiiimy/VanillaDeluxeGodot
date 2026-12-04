extends Node
## Prueba de la flor de hielo y la Super Hoja (solo local): imprime resultados comprobables.
var sc: Node
var m: PortMario

func _ready() -> void:
	if not RomStore.is_ready():
		RomStore.load_rom_bytes(FileAccess.get_file_as_bytes(OS.get_environment("FIXTURE")))
	load("res://scripts/port/world_1_1.gd").allow_reload = false
	sc = load("res://scenes/port/world_1_1.tscn").instantiate()
	add_child(sc)
	for i in 30:
		await get_tree().physics_frame
	m = sc.mario
	if OS.get_environment("DEADSHOT") != "":
		m.size = PortMario.Size.BIG
		m.get_power(OS.get_environment("DEADSHOT"))
		await _frames(60)
		m.kill()
		for k in 40:
			await _frames(1)
			if k % 8 == 0:
				m.view._viewport.get_texture().get_image().save_png("/tmp/dead_%02d.png" % k)
		get_tree().quit()
		return
	if OS.get_environment("SHELLTEST") != "":
		await _shell_test()
		get_tree().quit()
		return
	await _ice_test()
	await _leaf_test()
	get_tree().quit()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _goomba() -> PortWalker:
	var best: PortWalker = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is PortWalker and e.species == "goomba" and e.mode == PortWalker.Mode.WALK and (best == null or e.global_position.x < best.global_position.x):
			best = e
	return best

func _place_near(e: PortWalker, dx: float) -> void:
	m.global_position = Vector2(e.global_position.x + dx, e.global_position.y)
	m.velocity = Vector2.ZERO
	m.facing = 1 if dx < 0 else -1
	e.active = true
	e.process_mode = Node.PROCESS_MODE_DISABLED  # quieto para la prueba
	await _frames(2)
	var cam := get_viewport().get_camera_2d()
	if cam and cam.has_method("snap_to_target"):
		cam.snap_to_target()
	await _frames(2)
	e.process_mode = Node.PROCESS_MODE_INHERIT

func _ice_test() -> void:
	sc.reserve = "ice"
	sc._use_reserve()
	var item: PortItem = null
	for c in sc.get_children():
		if c is PortItem and c.kind == "ice":
			item = c
	print("ICE item dropped: ", item != null)
	m.size = PortMario.Size.BIG
	m.get_power("ice")
	if item:
		item.queue_free()
	await _frames(60)
	print("ICE power: ", m.power(), " shown ", m.shown_power())
	var g := _goomba()
	await _place_near(g, -36.0)
	m.facing = 1
	print("ICE mario ", m.global_position, " st ", m.state, " floor ", m.is_on_floor(), " goomba ", g.global_position, " cool ", m._throw_cool, " inp ", m.input_enabled)
	Input.action_press("run")
	for k in 6:
		if OS.get_environment("ANIMSHOT") != "" and k == 3:
			m.view._viewport.get_texture().get_image().save_png("/tmp/as_ice_throw.png")
		await _frames(1)
		if false: print("  f", k, " fb_delay ", m._fb_delay, " ice ", get_tree().get_nodes_in_group("iceballs").size())
	Input.action_release("run")
	print("ICE iceballs: ", get_tree().get_nodes_in_group("iceballs").size())
	var blk: PortIceBlock = null
	for t in 60:
		await _frames(1)
		var ib = get_tree().get_nodes_in_group("iceballs")
		if t < 0: print("  t", t, " ib ", ib[0].global_position if ib.size() > 0 else null, " g ", g.global_position, " act ", g.active, " mode ", g.mode, " grp ", g.is_in_group("enemies"))
		for c in sc.get_children():
			if c is PortIceBlock:
				blk = c
		if blk:
			break
	print("ICE frozen block: ", blk != null, " enemy inside: ", blk != null and blk.enemy == g)
	if blk and OS.get_environment("SHOT") != "":
		sc.reserve = "leaf"
		m.global_position = blk.global_position + Vector2(-40, 0)
		m.facing = 1
		await _frames(20)
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT") + "_ice.png")
	if blk:
		# Mario de pie encima del bloque
		m.global_position = blk.global_position + Vector2(0, -40)
		m.velocity = Vector2.ZERO
		await _frames(40)
		print("ICE stand on block: on_floor ", m.is_on_floor(), " feet ", m.global_position.y, " block top ", blk.global_position.y - blk._size.y)
		blk._t = PortIceBlock.MELT - 2
		await _frames(4)
		print("ICE melted, enemy back in level: ", g.get_parent() == sc, " in group ", g.is_in_group("enemies"))

func _leaf_test() -> void:
	m.get_power("fire")
	await _frames(60)
	sc.reserve = "leaf"
	sc._use_reserve()
	for i in 400:
		await _frames(1)
		if m.leaf:
			print("LEAF picked from reserve after ", i, " frames")
			break
	if not m.leaf:
		print("LEAF NOT picked")
		m.get_power("leaf")
	await _frames(60)
	print("LEAF power: ", m.power(), " tail visible: ", m.view._tail != null and m.view._tail.visible if "view" in m else "?")
	var g := _goomba()
	await _place_near(g, -16.0)
	m.facing = 1
	Input.action_press("run")
	await _frames(1)
	Input.action_release("run")
	for k in 16:
		await _frames(1)
		if OS.get_environment("ANIMSHOT") != "" and k % 3 == 0:
			m.view._viewport.get_texture().get_image().save_png("/tmp/as_tail_%02d.png" % k)
		if OS.get_environment("VPSHOT") != "" and k % 2 == 0:
			get_viewport().get_texture().get_image().save_png("/tmp/vp_tail_%02d.png" % k)
	print("LEAF tail attack: tail_t ", m.tail_t, " goomba dead ", g.mode == PortWalker.Mode.DEAD)
	await _frames(30)
	# planeo
	m.global_position += Vector2(0, -120)
	m.velocity = Vector2.ZERO
	Input.action_press("jump")
	var vmax := 0.0
	for i in 40:
		await _frames(1)
		vmax = maxf(vmax, m.velocity.y / 60.0)
		if OS.get_environment("ANIMSHOT") != "" and i % 6 == 0:
			m.view._viewport.get_texture().get_image().save_png("/tmp/as_glide_%02d.png" % i)
	Input.action_release("jump")
	print("LEAF glide max fall: ", vmax)
	if OS.get_environment("SHOT") != "":
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT") + "_leaf.png")
	await _frames(80)



func _shell_test() -> void:
	m.size = PortMario.Size.BIG
	m.get_power("shell")
	await _frames(60)
	print("SHELL power: ", m.power())
	var g := _goomba()
	await _place_near(g, -330.0)
	Input.action_press("move_right")
	Input.action_press("run")
	var entered := -1
	var vmax := 0.0
	for k in 200:
		await _frames(1)
		if m.in_shell and entered < 0:
			entered = k
		vmax = maxf(vmax, absf(m.velocity.x) / 60.0)
		if OS.get_environment("SHOT") != "" and k in [40, 92, 94, 96, 98, 100]:
			m.view._viewport.get_texture().get_image().save_png("/tmp/shell_%03d.png" % k)
	print("SHELL entered at frame ", entered, " speed ", vmax, " goomba dead ", g.mode == PortWalker.Mode.DEAD)
	Input.action_release("move_right")
	var wall := StaticBody2D.new()  # pared de prueba delante
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(16, 64)
	cs.shape = rs
	wall.add_child(cs)
	m.get_parent().add_child(wall)
	wall.global_position = m.global_position + Vector2(m.facing * 40.0, -32.0)
	var f0 := m.facing
	for k in 200:
		await _frames(1)
		if m.facing != f0:
			break
	print("SHELL wall bounce: ", m.facing != f0, " still in shell ", m.in_shell)
	Input.action_release("run")
	await _frames(5)
	print("SHELL out of shell after release: ", not m.in_shell, " pos ", m.global_position, " blocked ", m._blocked_above(), " state ", m.state)
