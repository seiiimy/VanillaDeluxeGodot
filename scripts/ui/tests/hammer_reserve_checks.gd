extends Node
## Headless, no core. VD_ROM is the base game. VD_MOUNTED is a locally
## validated NativeCampaign.mount image of Newer DS 1.19.
const SHELL := "71fea75e6a11b5e890572dbf238c13aeffb1a16e1b41949d6336a9c4b4208c0e"
const HAMMER := "df458e7b1e7bf3cff96018d3d756885c24d715651fbb63b8d71b5937828ab2ab"
var checks := 0
var failures := 0


class Session extends GameSource:
	func players_here() -> int: return 4
	func state() -> Dictionary:
		var players := []
		for i in 4: players.append({"slot": i, "reserve": 3, "ready": true})
		return {"scene": "level", "newer": hammer_reserve != null, "players": players, "together": 4}


class Probe extends HudView:
	var seen: Array[Texture2D] = []
	func reserve_texture(item: int, style: int) -> Texture2D:
		var tex := super.reserve_texture(item, style)
		seen.append(tex)
		return tex

	func _draw() -> void:
		var draw := MenuDraw.on(self, 1.0)
		seen.clear()
		for i in 4:
			var center := Vector2(48 + 90 * i, 48)
			HudDs._item(draw, center, 1.0, self, i)
			_item_icon(draw, 3, 0, center + Vector2(0, 96), 58, Color.WHITE, 0.25)


func check(result: bool, message: String) -> void:
	checks += 1
	if result: return
	failures += 1
	printerr("FAIL ", message)


func _ready() -> void:
	var rom := NdsRom.new()
	var base := SaveVault._read(OS.get_environment("VD_ROM"))
	check(MenuDsParts.newer_hammer(base) == null, "base never supplies a Hammer Suit")
	if rom.open(base) == "":
		for path in [MenuDsParts.LOW, MenuDsParts.COLOURS]:
			MenuDsParts._sheet[path] = NdsRom.lz77(rom.get_file(path))
		check(NativeCampaign.digest(MenuDsParts.image("item3").get_data()) == SHELL, "original shell pixels")
	else:
		check(false, "missing VD_ROM")
	rom = null
	base = PackedByteArray()
	var tex := MenuDsParts.newer_hammer(SaveVault._read(OS.get_environment("VD_MOUNTED")))
	check(tex != null and tex.get_size() == Vector2(64, 64), "mounted reserve dimensions")
	if tex:
		check(NativeCampaign.digest(tex.get_image().get_data()) == HAMMER, "exact 1.19 reserve pixels")
		check_styles(tex)
		var probe := Probe.new()
		var session := Session.new()
		session.hammer_reserve = tex
		probe.hammer_reserve = tex
		probe.st = GameState.new()
		probe.st.update(session.state())
		probe.st.panel = [4096, 4096, 4096, 3850, 8192, -2]
		HudView.LocalItems._tex["newer/hammer"] = null
		add_child(probe)
		await get_tree().process_frame
		await get_tree().process_frame
		check(probe.seen.size() == 8 and probe.seen.all(func(t: Texture2D) -> bool: return t == tex), "both draw paths use campaign texture")
		check(probe.areas.size() == 4, "four wide reserve hit boxes")
		HudView.LocalItems._tex.erase("newer/hammer")
		probe.free()
	if MenuDsParts._parts.has("item3"):
		check(NativeCampaign.digest(MenuDsParts.image("item3").get_data()) == SHELL, "base cache unchanged")
	print("Hammer reserve: ", checks, " checks, ", failures, " failed")
	get_tree().quit(1 if failures else 0)


func check_styles(tex: Texture2D) -> void:
	var view := PlayView.new()
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 720)
	var alternate := ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	for with_pack in [false, true]:
		HudView.LocalItems._tex["newer/hammer"] = alternate if with_pack else null
		for newer in [false, true, false]:
			var session := Session.new()
			if newer: session.hammer_reserve = tex
			view.open(session)
			check(view.hud.st.crew.size() == 4, "four crew slots")
			for style in UiStyles.ORDER:
				var expected: Texture2D = tex if newer else null
				if newer and with_pack and style == UiStyles.DELUXE: expected = alternate
				for player in view.hud.st.crew:
					check(view.hud.reserve_texture(player.reserve, style) == expected, "correct slot graphic")
				check(view.hud.reserve_texture(2, style) == null, "flowers unchanged")
	HudView.LocalItems._tex.erase("newer/hammer")
	view.free()
