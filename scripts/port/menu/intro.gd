class_name PortIntro
extends Node2D
## Intro del original (Mario y Peach llegan al castillo, cae un rayo, Bowser Jr. se lleva a Peach y
## Mario lo persigue). Todo sale de la ROM: fondo demo_castle (como el título), modelos y animaciones
## de la intro (pl_ttl opm_*, peach_ttl opp_*, koopajr_ttl opj_*), nube de tormenta (thunder_jugem)
## y música BGM_OPENING_DEMO1/2.
## MEDIDO (melonDS, tools/emu: posiciones de los actores de la escena en la RAM cada 8 fotogramas):
## KEYS = [fotograma, x, y (px de pantalla, suelo 160), giro Y (65536 = vuelta)] por actor.
## APROXIMADO: qué animación toca en cada tramo (se elige por lo que hacen en la grabación) y lo
## pequeño que se ve Mario cuando corre hacia el castillo (el original lo aleja en profundidad).
## Se salta con A, Start o clic. Al acabar emite `finished`.

signal finished

const KEYS := {"M":[[0,-64.0,160.0,16384],[32,-64.0,160.0,16384],[40,-63.0,160.0,16384],[368,100.5,160.0,16384],[624,100.5,160.0,16384],[632,100.5,160.0,29127],[640,102.3,160.0,29127],[688,131.4,160.0,29127],[696,136.4,163.7,29127],[712,146.4,174.0,29127],[720,151.4,177.5,29127],[728,156.4,179.6,29127],[736,161.4,179.9,29127],[744,166.4,178.6,29127],[760,172.7,180.0,29127],[776,178.7,177.2,29127],[792,184.7,170.4,29127],[816,193.3,156.8,29127],[928,193.3,156.8,29127],[936,193.3,156.8,61895],[984,193.3,156.8,61895],[992,193.2,158.7,61895],[1016,189.1,172.4,61895],[1032,185.7,178.3,61895],[1048,182.3,179.9,61895],[1056,180.6,178.9,61895],[1072,177.2,180.0,61895],[1080,175.4,178.8,61895],[1088,173.7,175.9,61895],[1104,170.3,166.5,61895],[1112,168.6,160.7,61895],[1152,160.0,160.0,61895],[1160,159.6,160.0,49152],[1192,159.6,160.0,49152],[1200,157.0,160.0,49152],[1208,146.5,160.0,49152],[1288,-28.0,160.0,49152],[1296,-32.4,160.0,49152],[1368,-32.4,160.0,49152],[1376,-157.4,160.0,16384],[1384,-146.9,160.0,16384],[1632,425.6,160.0,16384],[1704,425.6,160.0,16384]],"P":[[0,-116.0,160.0,16384],[32,-116.0,160.0,16384],[40,-115.0,160.0,16384],[392,61.0,160.0,16384],[400,63.5,160.0,16384],[928,63.5,160.0,16384],[936,63.5,160.0,32768],[968,63.5,160.0,32768],[976,48.2,160.0,32768],[1368,-809.3,160.0,32768],[1376,-18.0,160.0,16384],[1504,286.0,160.0,16384],[1512,288.4,160.0,16384],[1704,288.4,160.0,16384]],"J":[[0,-64.0,160.0,32768],[720,-64.0,160.0,32768],[728,64.0,160.0,32768],[968,64.0,160.0,32768],[976,48.7,160.0,32768],[1008,-21.3,160.0,32768],[1016,-32.2,160.0,32768],[1368,-32.2,160.0,32768],[1376,-18.0,160.0,16384],[1504,286.0,160.0,16384],[1512,288.4,160.0,16384],[1704,288.4,160.0,16384]],"C":[[0,192.0,30.0,0],[368,191.6,30.1,0],[384,186.6,31.0,0],[392,185.2,31.5,0],[408,186.1,32.5,0],[440,196.4,34.4,0],[456,199.0,35.4,0],[472,196.9,36.3,0],[488,191.9,37.3,0],[528,190.5,39.7,0],[536,186.9,39.9,0],[544,179.6,39.9,0],[552,173.9,39.9,0],[560,170.6,39.9,0],[568,170.2,39.9,0],[576,172.7,39.9,0],[584,177.9,39.9,0],[608,200.8,39.9,0],[616,207.5,39.9,0],[624,212.1,39.9,0],[632,214.0,39.9,0],[640,212.9,39.9,0],[648,209.1,39.9,0],[656,202.9,39.9,0],[664,195.3,39.9,0],[672,189.5,39.9,0],[688,182.9,39.9,0],[696,181.3,39.9,0],[704,181.1,39.9,0],[720,184.9,39.9,0],[744,188.9,34.6,0],[752,186.7,32.6,0],[760,180.1,30.6,0],[776,162.3,26.6,0],[784,160.3,24.6,0],[792,167.5,22.6,0],[800,182.8,20.6,0],[808,200.8,18.6,0],[816,220.5,16.6,0],[824,242.0,14.6,0],[832,265.2,12.6,0],[840,290.3,10.6,0],[848,317.1,8.6,0],[856,345.7,6.6,0],[864,376.1,4.6,0],[872,408.3,2.6,0],[880,442.2,0.6,0],[888,478.0,-1.4,0],[896,515.5,-3.4,0],[904,554.8,-5.4,0],[912,595.9,-7.4,0],[920,638.7,-9.4,0],[928,683.4,-11.4,0],[936,729.8,-13.4,0],[944,778.0,-15.4,0],[952,828.0,-17.4,0],[960,879.8,-19.4,0],[968,933.3,-21.4,0],[976,988.6,-23.4,0],[984,1045.8,-25.4,0],[992,1104.6,-27.4,0],[1000,1165.3,-29.4,0],[1008,1227.8,-31.4,0],[1016,1292.0,-33.4,0],[1024,1358.0,-35.4,0],[1032,1425.8,-37.4,0],[1040,1495.4,-39.4,0],[1048,1566.8,-41.4,0],[1056,1639.9,-43.4,0],[1064,1714.8,-45.4,0],[1072,1791.5,-47.4,0],[1080,1870.0,-49.4,0],[1088,1950.3,-51.4,0],[1096,2032.3,-53.4,0],[1104,2116.2,-55.4,0],[1112,2201.8,-57.4,0],[1120,2289.2,-59.4,0],[1128,2378.3,-61.4,0],[1136,2469.3,-63.4,0],[1144,2562.0,-65.4,0],[1152,2656.6,-67.4,0],[1160,2752.9,-69.4,0],[1168,2850.9,-71.4,0],[1176,2950.8,-73.4,0],[1184,3052.4,-75.4,0],[1192,3155.9,-77.4,0],[1200,3261.1,-79.4,0],[1208,3368.1,-81.4,0],[1216,3476.8,-83.4,0],[1224,3587.4,-85.4,0],[1232,3699.7,-87.4,0],[1240,3813.8,-89.4,0],[1248,3929.7,-91.4,0],[1256,4047.4,-93.4,0],[1264,4166.8,-95.4,0],[1272,4288.1,-97.4,0],[1280,4411.1,-99.4,0],[1288,4535.9,-101.4,0],[1296,4662.5,-103.4,0],[1304,4790.8,-105.4,0],[1312,4921.0,-107.4,0],[1320,5052.9,-109.4,0],[1328,5186.6,-111.4,0],[1336,5322.1,-113.4,0],[1344,5459.4,-115.4,0],[1352,5598.4,-117.4,0],[1360,5739.2,-119.4,0],[1368,5881.9,-121.4,0],[1376,192.0,30.0,0],[1704,192.0,30.0,0]]}
const LENGTH := 1712
## Tramos de animación: [desde, nombre, bucle]
const M_ANIMS := [[0, "walk", true], [384, "wait", true], [420, "opm_notice", false], [470, "opm_noti_wait", true],
	[600, "opm_look_up", false], [632, "opm_surprise1", false], [648, "b_dash", true], [840, "opm_surprise2", false],
	[904, "opm_jr_notice", false], [960, "b_dash", true], [1160, "opm_brake", false], [1200, "b_dash", true], [1392, "b_dash", true]]
const P_ANIMS := [[0, "opp_walk", true], [384, "opp_notice", false], [440, "opp_noti_wait", true], [632, "opp_surprise", false],
	[760, "opp_jr_catch", true]]
const J_ANIMS := [[760, "opj_catch_st", false], [800, "opj_catch", true]]
const THUNDER_AT := 632
## MEDIDO (capturas): el escenario se desplaza a la izquierda entre los fotogramas ~40 y ~270:
## el plano del castillo 32 px y el de las matas 64 px.
const PAN := 32
const PAN_FROM := 40
const PAN_TO := 270
const MUSIC2_AT := 760

var f := 0
var _sv := SubViewport.new()
var _chars := {}
var _bg_back: Array[TextureRect] = []
var _bg_front: Array[TextureRect] = []
var _flash := ColorRect.new()
var _black := ColorRect.new()
var _cloud := Node2D.new()
var _puffs: Array[Sprite2D] = []
var _smoke: Array[Texture2D] = []
var _tower: Array[Sprite2D] = []
## Punta de la torre del castillo en pantalla (después del desplazamiento del escenario).
const TOWER := Vector2(196, 66)
var _out := TextureRect.new()
var _done := false
var who := "mario"


func _ready() -> void:
	_sv.size = Vector2i(256, 192)
	_sv.own_world_3d = true
	_sv.transparent_bg = true
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sv)
	_build_bg()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 192.0
	cam.position = Vector3(128, 96, 200)
	cam.far = 1000.0
	_sv.add_child(cam)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CANVAS   # el fondo 2D (capa -1) detrás de los modelos
	env.environment.background_canvas_max_layer = -1
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.7
	_sv.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 0.6
	_sv.add_child(sun)
	var pl := "luigi" if who == "luigi" else "mario"
	_chars.M = _char([RomStore.get_model("/player/%s_model_LZ.bin" % pl, 1), RomStore.get_model("/player/%s_head_cap_LZ.bin" % pl, 1, {"@texmtx": 1})],
		[RomStore.get_anim("/player/pl_ttl_LZ.bin"), RomStore.get_anim("/player/pl_%s_LZ.bin" % pl)], 15.0)
	_chars.P = _char([RomStore.get_model("/enemy/peach.nsbmd")], [RomStore.get_anim("/enemy/peach_ttl.nsbca"), RomStore.get_anim("/enemy/peach.nsbca")], 36.0)
	_chars.J = _char([RomStore.get_model("/enemy/koopa_jr.nsbmd")], [RomStore.get_anim("/enemy/koopajr_ttl.nsbca"), RomStore.get_anim("/enemy/koopajr.nsbca")], 30.0)
	_build_cloud()
	_out.texture = _sv.get_texture()
	add_child(_out)
	_flash.color = Color(1, 1, 1, 0)
	_flash.size = Vector2(256, 192)
	add_child(_flash)
	_black.color = Color(0, 0, 0, 1)
	_black.size = Vector2(256, 192)
	add_child(_black)
	if PortSound.instance == null:
		add_child(PortSound.new())
	if PortSound.instance:
		PortSound.instance.play_bgm("BGM_OPENING_DEMO1")


## Fondo demo_castle: tres franjas de nubes que se desplazan (como en el título) y los planos
## free/tikei fijos (los mismos desplazamientos que la pantalla de arriba del menú).
func _build_bg() -> void:
	var K = load("res://scripts/port/menu/menu_kit.gd")
	var Ls: Dictionary = K._layers()
	var layer := CanvasLayer.new()
	layer.layer = -1
	_sv.add_child(layer)
	if Ls.get("back") != null:
		var back: Image = Ls.back
		for b in [[0, 64], [64, 104], [104, 192]]:
			var strip := back.get_region(Rect2i(0, 288 + b[0], back.get_width(), b[1] - b[0]))
			var tex := ImageTexture.create_from_image(strip)
			for rep in 2:
				var tr := TextureRect.new()
				tr.texture = tex
				tr.position = Vector2(rep * back.get_width(), b[0])
				layer.add_child(tr)
				_bg_back.append(tr)
	for n in [["free", 477, PAN], ["tikei", 425, PAN * 2]]:
		var L: Image = Ls.get(n[0])
		if L == null:
			continue
		var reg := Image.create(256 + int(n[2]), 192, false, L.get_format())
		for x in 256 + int(n[2]):
			reg.blit_rect(L, Rect2i(posmod(x + int(n[1]), L.get_width()), 288, 1, 192), Vector2i(x, 0))
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(reg)
		layer.add_child(tr)
		_bg_front.append(tr)


## Nube de tormenta (actor de la escena en (x, y) de KEYS.C): bolas de humo del ROM
## (obj/I_kemuri_l, paleta 1 de I_enemy) oscurecidas. APROXIMADO: la forma (4 grandes y 2 pequeñas).
func _build_cloud() -> void:
	for fr in 4:
		_smoke.append(RomStore.get_obj_sprite("/obj/I_kemuri_l_ncg.bin", fr * 16, 4, 4, "/obj/I_enemy_ncl.bin", 1))
	var layer := CanvasLayer.new()
	layer.layer = -1
	_sv.add_child(layer)
	layer.add_child(_cloud)
	for o in [[-12, -2, 1.0], [0, -6, 1.0], [12, -3, 1.0], [4, 4, 0.9], [-28, 2, 0.45], [-36, 3, 0.35]]:
		var sp := Sprite2D.new()
		sp.position = Vector2(o[0], o[1])
		sp.scale = Vector2.ONE * o[2]
		sp.modulate = Color(0.33, 0.35, 0.38)
		_cloud.add_child(sp)
		_puffs.append(sp)
	for i in 6:
		var sp := Sprite2D.new()
		sp.modulate = Color(0.75, 0.75, 0.75)
		sp.visible = false
		layer.add_child(sp)
		_tower.append(sp)


func _char(models: Array, anims: Array, px: float) -> Dictionary:
	if models.is_empty() or models[0] == null:
		return {}
	var pivot := Node3D.new()
	_sv.add_child(pivot)
	var body: NitroModel = models[0]
	var skel = body.build()
	pivot.add_child(skel)
	if models.size() > 1 and models[1] != null and skel is Skeleton3D:
		var att := BoneAttachment3D.new()
		skel.add_child(att)
		att.bone_name = "face_1"
		att.add_child((models[1] as NitroModel).build())
	var rests := []
	for b in body.bones:
		rests.append(b.rest)
	var h := 16.0
	if skel is Node3D and skel.get_child_count() > 0 and skel.get_child(0) is MeshInstance3D:
		h = maxf(1.0, (skel.get_child(0) as MeshInstance3D).get_aabb().size.y)
	pivot.scale = Vector3.ONE * (px / h)
	pivot.visible = false
	return {"pivot": pivot, "skel": skel, "rests": rests, "anims": anims, "k": px / h, "cur": "", "t0": 0}


static func _at(keys: Array, fr: int) -> Array:
	if keys.is_empty():
		return [0.0, 0.0, 0.0]
	var a: Array = keys[0]
	for i in range(1, keys.size()):
		var b: Array = keys[i]
		if b[0] >= fr:
			var t := 0.0 if b[0] == a[0] else clampf(float(fr - a[0]) / float(b[0] - a[0]), 0.0, 1.0)
			var rot: float = a[3] if t < 1.0 else b[3]
			return [lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), rot]
		a = b
	return [a[1], a[2], a[3]]


func _anim_at(table: Array, fr: int) -> Array:
	var cur: Array = []
	for e in table:
		if fr >= e[0]:
			cur = e
	return cur


func _pose(c: Dictionary, table: Array, fr: int) -> void:
	if c.is_empty():
		return
	var e := _anim_at(table, fr)
	if e.is_empty():
		return
	var name: String = e[1]
	var an: NitroAnim = null
	for a in c.anims:
		if a != null and (a as NitroAnim).anims.has(name):
			an = a
			break
	if an == null or not (c.skel is Skeleton3D):
		return
	var n: int = maxi(1, int(an.anims[name].frames))
	var t: int = fr - int(e[0])
	var fi: int = t % n if e[2] else mini(t, n - 1)
	var poses: Array = an.sample(name, fi, c.rests)
	for i in poses.size():
		(c.skel as Skeleton3D).set_bone_pose(i, poses[i])


func _place(c: Dictionary, k: String, fr: int, extra_scale := 1.0, y_override := NAN) -> void:
	if c.is_empty():
		return
	var p := _at(KEYS[k], fr)
	var sy: float = p[1] if is_nan(y_override) else y_override
	var piv: Node3D = c.pivot
	piv.position = Vector3(p[0], 192.0 - sy, 10.0 if k == "J" else 0.0)
	piv.rotation.y = float(p[2]) / 65536.0 * TAU
	piv.scale = Vector3.ONE * c.k * extra_scale
	piv.visible = p[0] > -60.0 and p[0] < 320.0


func _physics_process(_d: float) -> void:
	if _done:
		return
	f += 1
	# nubes: franjas a 0,25 / 0,125 / 0 px por fotograma (como el título)
	for i in _bg_back.size():
		var band := i / 2
		var w := _bg_back[i].texture.get_width()
		var sp: float = [0.25, 0.125, 0.0][band]
		_bg_back[i].position.x = -fposmod(f * sp, w) + (i % 2) * w
	var pan := PAN * clampf(float(f - PAN_FROM) / float(PAN_TO - PAN_FROM), 0.0, 1.0)
	for i in _bg_front.size():
		_bg_front[i].position.x = -pan * (1 + i)   # free 32 px, tikei (matas) 64 px
	# Mario: hacia el castillo se aleja (más pequeño y más arriba)
	var ms := 1.0
	var my := NAN
	if f >= 640 and f < 1170:
		var p := _at(KEYS.M, f)
		var depth := clampf((float(p[0]) - 102.0) / (193.0 - 102.0), 0.0, 1.0)
		if f >= 960:
			depth = clampf((float(p[0]) - 157.0) / (193.0 - 157.0), 0.0, 1.0)
		ms = lerpf(1.0, 0.35, depth)
		my = lerpf(160.0, 146.0, depth)
	_place(_chars.M, "M", f, ms, my)
	_place(_chars.P, "P", f)
	if not _chars.J.is_empty():
		_place(_chars.J, "J", f)
		(_chars.J.pivot as Node3D).visible = (_chars.J.pivot as Node3D).visible and f >= 760
	var cp := _at(KEYS.C, f)
	_cloud.position = Vector2(cp[0], cp[1])
	# MEDIDO (capturas): la nube aparece pequeña hacia el fotograma 380 y crece hasta el rayo.
	var g := clampf(float(f - 380) / float(THUNDER_AT - 380), 0.0, 1.0)
	_cloud.visible = g > 0.0
	_cloud.scale = Vector2.ONE * lerpf(0.3, 1.0, g)
	# humo de la torre del castillo después del rayo
	for i in _tower.size():
		var t := float((f - THUNDER_AT + i * 20) % 120) / 120.0
		_tower[i].visible = f >= THUNDER_AT + i * 20
		_tower[i].position = Vector2(TOWER.x + t * 10.0, TOWER.y - t * 26.0)
		_tower[i].scale = Vector2.ONE * lerpf(0.25, 0.55, t)
		_tower[i].modulate.a = 1.0 - t
		_tower[i].texture = _smoke[int(t * 4.0) % 4]
	for i in _puffs.size():
		_puffs[i].texture = _smoke[(f / 8 + i) % _smoke.size()]
	_black.color.a = clampf(1.0 - f / 30.0, 0.0, 1.0)
	_pose(_chars.M, M_ANIMS, f)
	_pose(_chars.P, P_ANIMS, f)
	_pose(_chars.J, J_ANIMS, f)
	# rayo: destello blanco y trueno
	if f == THUNDER_AT:
		PortSound.se("SE_AMB_OPDM_THUNDER")
	_flash.color.a = clampf(1.0 - absf(f - THUNDER_AT - 4) / 8.0, 0.0, 0.8) if f >= THUNDER_AT and f < THUNDER_AT + 16 else 0.0
	if f == MUSIC2_AT and PortSound.instance:
		PortSound.instance.play_bgm("BGM_OPENING_DEMO2")
	if f >= LENGTH:
		_finish()


func _unhandled_input(e: InputEvent) -> void:
	if _done or f < 20:
		return
	if e.is_action_pressed("ui_accept") or e.is_action_pressed("jump") or (e is InputEventMouseButton and e.pressed):
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	if PortSound.instance:
		PortSound.instance.stop_bgm(false)
	finished.emit()
