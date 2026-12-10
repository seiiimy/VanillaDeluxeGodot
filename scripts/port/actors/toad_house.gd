class_name PortToadHouse
extends Node2D
## Casas Toad (cursos I01-I04): sprite 301 = Toad y el juego de la casa (tipo en el byte 2 de sus
## datos: 0 verde, 2 naranja (sala naranja), 3 roja (sala roja), 4 azul); sprite 302 = bloques de la casa (índice en el byte 2).
##
## MEDIDO (melonDS, casa verde del 1-3, capturas cada 4-6 f):
## - 6 bloques rojos (302) en fila cada 32 px; a los ~170 f salen de Toad las 6 cartas
##   (1UP ×3, 1UP «×3», «×2» y Bowser) y se quedan 40 px encima de su bloque (carta 32×32 centrada);
## - una a una (cada ~10 f) bajan a su bloque, que pasa a bloque «?»; luego los bloques se juntan en
##   el centro (~24 f), se quedan juntos (~30 f) y se vuelven a separar (~24 f): se barajan;
## - al golpear uno sale la carta encima y el bloque queda rojo. «×2» dobla lo ganado y Bowser acaba.
## Gráficos: obj/I_minigame_block_ncg.bin y obj/I_minigame_item_ncg.bin (8 bpp) con la paleta 256
## de BG_ncl/d_2d_A_J_jyotyu_ncl.bin (huecos 0 y 1, hallados comparando colores con la captura):
## carta = tiles 16-31 (hueco 1; la de Bowser hueco 0), 1UP = tiles 0-15 (2 px más arriba),
## «×3» = tiles 32-33 16×8 (hueco 0, en +8,+22), «×2» = tiles 34-41 32×16 (+1,+7), Bowser = 42-57.
## Bloque rojo = I_minigame_block tiles 4-7 (hueco 0).
## APROXIMADO: el orden de las cartas (al azar), las curvas del vuelo, cómo se dan las vidas al final
## y las casas roja (ruleta gigante), naranja (bloque Mega) y azul (fondos), que no se han medido.

const BLK := "/obj/I_minigame_block_ncg.bin"
const ITM := "/obj/I_minigame_item_ncg.bin"
const PAL := "/BG_ncl/d_2d_A_J_jyotyu_ncl.bin"
const T_CARDS := 170
const CARD_GAP := 8
const CARD_FLY := 30
const T_HOLD := 60
const DROP_GAP := 10
const DROP := 12
const GATHER := 24
const TOGETHER := 30

var type := 0
var world: Node
var _t := 0
var _blocks: Array = []      # HouseBlock por índice
var _cards: Array = []       # "1up", "1up3", "x2", "bowser"
var _card_nodes: Array = []
var _phase := "wait"
var _won := 0
var _ended := false
var _toad: PortNitroSprite
var _done_t := -1


static func obj8(ncg: PackedByteArray, pal: PackedByteArray, tile0: int, w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var tw := w / 8
	for t in tw * (h / 8):
		for y in 8:
			for x in 8:
				var o := (tile0 + t) * 64 + y * 8 + x
				if o >= ncg.size():
					continue
				var v := ncg[o]
				if v == 0:
					continue
				var c := pal[v * 2] | (pal[v * 2 + 1] << 8)
				img.set_pixel((t % tw) * 8 + x, (t / tw) * 8 + y, Color8((c & 31) * 255 / 31, ((c >> 5) & 31) * 255 / 31, ((c >> 10) & 31) * 255 / 31))
	return ImageTexture.create_from_image(img)


static func _pal(slot: int) -> PackedByteArray:
	var p := NdsRom.lz77(RomStore.get_file(PAL))
	return p.slice(slot * 512, slot * 512 + 512)


func _ready() -> void:
	var m := RomStore.get_model("/enemy/kinoji.nsbmd")
	if m:
		_toad = PortNitroSprite.new()
		_toad.setup(m, RomStore.get_anim("/enemy/kinoji.nsbca"))
		_toad.play("wait")
		_toad.yaw = -PI / 2.0 - 0.45   # mirando hacia Mario (a la izquierda)
		add_child(_toad)
	await get_tree().physics_frame
	for b in get_tree().get_nodes_in_group("house_blocks"):
		_blocks.append(b)
	_blocks.sort_custom(func(a, b): return a.index < b.index)
	match type:
		0: _setup_green()
		2, 3: _setup_item_block()
		4: _setup_blue()


# --- Casa verde --------------------------------------------------------------------------------
func _setup_green() -> void:
	_cards = ["1up", "1up", "1up", "1up3", "x2", "bowser"]
	_cards.shuffle()
	var ncg := NdsRom.lz77(RomStore.get_file(ITM))
	var p0 := _pal(0)
	var p1 := _pal(1)
	for i in _blocks.size():
		var b = _blocks[i]
		b.house = self
		b.hittable = false
		var k: String = _cards[i] if i < _cards.size() else "1up"
		var c := Node2D.new()
		var bg := Sprite2D.new()
		bg.centered = false
		bg.texture = obj8(ncg, p0 if k == "bowser" else p1, 16, 32, 32)
		c.add_child(bg)
		match k:
			"1up", "1up3":
				var mu := Sprite2D.new()
				mu.centered = false
				mu.texture = obj8(ncg, p1, 0, 32, 32)
				mu.position = Vector2(0, -2)
				c.add_child(mu)
				if k == "1up3":
					var l := Sprite2D.new()
					l.centered = false
					l.texture = obj8(ncg, p0, 32, 16, 8)
					l.position = Vector2(8, 22)
					c.add_child(l)
			"x2":
				var l2 := Sprite2D.new()
				l2.centered = false
				l2.texture = obj8(ncg, p1, 34, 32, 16)
				l2.position = Vector2(1, 7)
				c.add_child(l2)
			"bowser":
				var f := Sprite2D.new()
				f.centered = false
				f.texture = obj8(ncg, p1, 42, 32, 32)
				c.add_child(f)
		c.visible = false
		c.z_index = 3
		get_parent().add_child(c)
		_card_nodes.append(c)


func _card_slot(i: int) -> Vector2:
	return (_blocks[i] as Node2D).position + Vector2(-8, -40)


func _physics_process(_d: float) -> void:
	_t += 1
	# MEDIDO (capturas): en la casa no hay reloj ni contadores arriba.
	if world:
		world.set("time_left", 999.0)
		for k in ["hud", "wide_hud"]:
			var h = world.get(k)
			if h is CanvasItem:
				(h as CanvasItem).visible = false
	if type == 0:
		_green_step()
	if _done_t >= 0:
		_done_t += 1
		if _done_t == 60:
			_award()
		if _done_t == 60 + 10 * maxi(_won, 1) + 60:
			_exit()


func _green_step() -> void:
	var n := _card_nodes.size()
	var fly0 := T_CARDS
	var drop0 := T_CARDS + (n - 1) * CARD_GAP + CARD_FLY + T_HOLD
	var mix0 := drop0 + (n - 1) * DROP_GAP + DROP + 10
	for i in n:
		var c: Node2D = _card_nodes[i]
		var a := _t - (fly0 + i * CARD_GAP)
		if _phase == "wait" or _phase == "show":
			if a >= 0 and a <= CARD_FLY:
				c.visible = true
				var k := float(a) / CARD_FLY
				var from := position + Vector2(-16, -40)
				c.position = from.lerp(_card_slot(i), k) + Vector2(0, -sin(k * PI) * 24.0)
			var dd := _t - (drop0 + i * DROP_GAP)
			if dd >= 0 and dd <= DROP and c.visible and i < _blocks.size():
				c.position = _card_slot(i).lerp(_card_slot(i) + Vector2(0, 40), float(dd) / DROP)
				if dd == DROP:
					c.visible = false
					(_blocks[i] as HouseBlock).set_question()
	if _t == fly0:
		_phase = "show"
	if _t >= mix0 and _phase == "show":
		_phase = "mix"
	if _phase == "mix":
		var m := _t - mix0
		var cx := 0.0
		for b in _blocks:
			cx += (b as Node2D).position.x
		cx /= maxf(1.0, _blocks.size())
		for b in _blocks:
			var hb := b as HouseBlock
			var k := 0.0
			if m < GATHER:
				k = float(m) / GATHER
			elif m < GATHER + TOGETHER:
				k = 1.0
			else:
				k = 1.0 - clampf(float(m - GATHER - TOGETHER) / GATHER, 0.0, 1.0)
			hb.position.x = lerpf(hb.home.x, cx, k)
		if m == GATHER + TOGETHER:
			# barajadas: cada bloque se queda con otra carta (como las nuestras están boca abajo)
			var order := range(_cards.size())
			order.shuffle()
			var nc := []
			var nn := []
			for o in order:
				nc.append(_cards[o])
				nn.append(_card_nodes[o])
			_cards = nc
			_card_nodes = nn
		if m >= GATHER * 2 + TOGETHER:
			_phase = "play"
			for b in _blocks:
				(b as HouseBlock).hittable = true


func block_hit(b: PortBlock) -> void:
	if type != 0:
		_item_hit(b)
		return
	if _ended:
		return
	var i := _blocks.find(b)
	if i < 0 or i >= _cards.size():
		return
	var c: Node2D = _card_nodes[i]
	c.position = _card_slot(i)
	c.visible = true
	PortEffect.sparkle(get_parent(), b.position + Vector2(8, -8))
	match _cards[i]:
		"1up": _won += 1
		"1up3": _won += 3
		"x2": _won *= 2
		"bowser":
			PortSound.se("SE_SYS_INCORRECT")
			_finish()
			return
	PortSound.se("SE_SYS_CORRECT")
	var left := 0
	for j in _blocks.size():
		if not (_blocks[j] as PortBlock).used and j < _cards.size() and _cards[j] != "bowser":
			left += 1
	if left == 0:
		_finish()


func _finish() -> void:
	_ended = true
	for b in _blocks:
		(b as HouseBlock).hittable = false
	_done_t = 0


func _award() -> void:
	for k in _won:
		get_tree().create_timer(k * 10.0 / 60.0).timeout.connect(func():
			PortSound.se("SE_SYS_ONE_UP")
			var W = load("res://scripts/port/world_1_1.gd")
			W.lives = mini(W.lives + 1, 99)
			if world and world.has_method("_update_hud"):
				world._update_hud())


# --- Casas roja y naranja (APROXIMADO) ------------------------------------------------------------
func _setup_item_block() -> void:
	var tex := PortPlatUtil.block_textures(get_parent())
	var b: PortBlock
	if type == 3:
		var rb := HouseRoulette.new()
		rb.house = self
		b = rb
		b.setup(PortBlock.Kind.QUESTION, "mushroom", tex)
	else:
		var hb := HouseBlock.new()
		hb.house = self
		hb.hittable = true
		b = hb
		b.setup(PortBlock.Kind.QUESTION, "mega", tex)
	b.scale = Vector2(2, 2)
	b.position = position + Vector2(-112, -64)
	get_parent().add_child.call_deferred(b)


func _item_hit(b: PortBlock) -> void:
	if _ended:
		return
	var item := "mega" if type == 2 else (b as HouseRoulette).current()
	var W = load("res://scripts/port/world_1_1.gd")
	const RANK := {"": 0, "mushroom": 1, "mini": 2, "flower": 2, "shell": 3, "mega": 4}
	if type == 2 or int(RANK.get(item, 1)) > int(RANK.get(W.reserve, 1)):
		W.reserve = item
		PortSound.se("SE_SYS_STOCK_ITEM")
	else:
		W.score += 1000
	_ended = true
	_done_t = 0


# --- Casa azul (APROXIMADO): cada bloque pone un fondo de la pantalla de abajo -------------------
func _setup_blue() -> void:
	for b in _blocks:
		b.house = self
		b.hittable = true
		(b as HouseBlock).set_question()


func blue_hit(b: HouseBlock) -> void:
	var game := get_node_or_null("/root/PortGame")
	if game and game.slot >= 0:
		game.saves[game.slot]["bottom_theme"] = b.index
	PortSound.se("SE_SYS_DECIDE")
	_ended = true
	_done_t = 0


func _exit() -> void:
	var game := get_node_or_null("/root/PortGame")
	if game and game.slot >= 0:
		var s: Dictionary = game.saves[game.slot]
		var h: Array = s.get("houses_done", [])
		var n := int(s.get("map_node", -1))
		if n >= 0 and not h.has(n):
			h.append(n)
		s["houses_done"] = h
		var W = load("res://scripts/port/world_1_1.gd")
		s["lives"] = W.lives
		s["score"] = W.score
	if game and game.slot >= 0 and ResourceLoader.exists("res://scenes/port/world_map.tscn"):
		get_tree().change_scene_to_file("res://scenes/port/world_map.tscn")


## Bloque de la casa (sprite 302): rojo hasta que la carta entra; luego «?»; al golpearlo, rojo.
class HouseBlock extends PortBlock:
	var house: PortToadHouse
	var index := 0
	var hittable := false
	var home := Vector2.ZERO
	var _red: Texture2D
	var _q: Texture2D

	func _ready() -> void:
		super._ready()
		home = position
		add_to_group("house_blocks")
		var ncg := NdsRom.lz77(RomStore.get_file(BLK))
		_red = PortToadHouse.obj8(ncg, PortToadHouse._pal(0), 4, 16, 16)
		_q = PortToadHouse.obj8(ncg, PortToadHouse._pal(0), 0, 16, 16)   # «?» amarillo (tiles 0-3)
		if not hittable:
			_sprite.texture = _red
			used = true   # sin animación de «?» hasta que se le meta la carta

	func set_question() -> void:
		used = false
		_sprite.texture = _q

	func _process(delta: float) -> void:
		if used:
			if _bump > 0.0:
				_bump = maxf(0.0, _bump - delta)
				_sprite.position.y = -sin((1.0 - _bump / 0.15) * PI) * 5.0
			return
		if _bump > 0.0:
			_bump = maxf(0.0, _bump - delta)
			_sprite.position.y = -sin((1.0 - _bump / 0.15) * PI) * 5.0

	func hit_from_below(player: PortMario) -> void:
		if used or not hittable or house == null:
			return
		_bump = 0.15
		PortSound.se("SE_PLY_HIT_BLOCK")
		used = true
		_sprite.texture = _red
		if house.type == 4:
			house.blue_hit(self)
		else:
			house.block_hit(self)

	func hit_from_above(_player: PortMario) -> void:
		pass


## Ruleta gigante de la casa roja: champiñón, flor de fuego, caparazón azul y minichampiñón.
class HouseRoulette extends PortRouletteBlock:
	var house: PortToadHouse

	func _ready() -> void:
		data = PackedByteArray()
		super._ready()
		_items = ["mushroom", "flower", "shell", "mini"]
		_icons = []
		var ncl := "/BG_ncl/d_2d_A_J_jyotyu_ncl.bin"
		_icons.append(RomStore.get_obj_sprite("/obj/I_item_ncg.bin", 0, 4, 4, ncl, 0))
		_icons.append(RomStore.get_obj_sprite("/obj/I_item_ncg.bin", 20, 2, 2, ncl, 1))
		_icons.append(PortModAssets.tex("blue_shell_item.png"))
		_icons.append(PortModAssets.tex("mini_mushroom.png"))
		for k in range(_items.size() - 1, -1, -1):   # sin recursos del mod: sin caparazón ni minichampiñón
			if _icons[k] == null:
				_items.remove_at(k)
				_icons.remove_at(k)
		_show()

	func current() -> String:
		return _items[_i]

	func _give(_player) -> void:
		used = true
		_icon.visible = false
		_sprite.visible = true
		_sprite.texture = textures.used
		house.block_hit(self)
