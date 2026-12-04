class_name PortActors
extends RefCounted
## Registro universal de actores por número de sprite original (data/actor_registry.json).
## Cada entrada dice su `kind` (familia de comportamiento) y sus parámetros; el cargador de niveles
## llama a spawn() para todos los sprites de la zona. Lo que no está registrado no se crea (y el modo
## desarrollador lo marca), nunca se sustituye por otro actor.

static var _reg := {}


static func registry() -> Dictionary:
	if _reg.is_empty():
		var txt := FileAccess.get_file_as_string("res://data/actor_registry.json")
		var d = JSON.parse_string(txt) if txt != "" else {}
		_reg = d if d is Dictionary else {}
	return _reg


static func entry(type: int) -> Dictionary:
	var e = registry().get(str(type))
	return e if e is Dictionary else {}


static func is_implemented(type: int) -> bool:
	return entry(type).get("status", "") in ["jugable", "verificado"]


## Crea el actor del sprite `s` ({type, cell, data}) dentro de `world`. Devuelve true si lo conoce.
static func spawn(world: Node, s: Dictionary) -> bool:
	var e := entry(s.type)
	if e.is_empty() or not is_implemented(s.type):
		return false
	var p: Dictionary = e.get("params", {})
	var pos := Vector2(s.cell) * 16.0 + Vector2(8, 16)
	match String(e.get("kind", "")):
		"walker":
			var w := PortWalker.new()
			w.species = p.get("species", "goomba")
			var lb = p.get("ledge_byte", -1)
			w.stays_on_ledges = lb >= 0 and s.data[int(lb)] == int(p.get("ledge_value", 1))
			w.position = pos
			world.add_child(w)
		"paratroopa":
			var k := PortParatroopa.new()
			k.setup(s.data)
			k.position = pos
			world.add_child(k)
		"red_ring", "red_coin":
			_red(world, s, pos, e.kind == "red_ring")
		"jump_spring":
			var j := PortJumpSpring.new()
			j.position = pos
			world.add_child(j)
		"star_coin":
			world.spawn_star_coin(s)
		"midway":
			world.set_midway(s)
		"goal":
			world.set_goal(s)
		"controller":
			pass  # sin efecto visible comprobado; se registra para no marcarlo como pendiente
		_:
			return false
	return true


## Anillo rojo y monedas rojas: se emparejan por el byte 0 (grupo), en cualquier orden.
static func _red(world: Node, s: Dictionary, pos: Vector2, is_ring: bool) -> void:
	var groups: Dictionary = world.get_meta("red_groups", {})
	var g: int = s.data[0]
	var e: Dictionary = groups.get(g, {"ring": null, "coins": []})
	if is_ring:
		var r := PortRedRing.new()
		r.group = g
		r.position = pos
		r.coins = e.coins
		world.add_child(r)
		e.ring = r
	else:
		var c := PortRedRing.RedCoin.new()
		c.position = Vector2(s.cell) * 16.0
		world.add_child(c)
		e.coins.append(c)
	groups[g] = e
	world.set_meta("red_groups", groups)
