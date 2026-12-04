extends Node2D

var leaf_texture: Texture2D = preload("res://assets/MMIM/Textures/smb3leaf_178.png")
var ice_texture: Texture2D = preload("res://assets/MMIM/Textures/Iceball_247.png")
var break_texture: Texture2D = preload("res://assets/MMIM/Textures/ice-break_215.png")
var player_texture: Texture2D = preload("res://assets/MMIM/Textures/8bitmiibumm_144.png")
var mode := 0
var pulse := 0.0

func _ready() -> void:
	queue_redraw()

func _process(delta: float) -> void:
	pulse += delta
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_J:
			mode = 0
		if event.keycode == KEY_K:
			mode = 1
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("#17132f"))
	for y in range(0, 360, 4):
		var t := float(y) / 360.0
		draw_rect(Rect2(0, y, 960, 4), Color("#30204f").lerp(Color("#b34e91"), t))
	draw_circle(Vector2(770, 145), 74, Color("#ffd6a0"))
	for x in range(-500, 1500, 48):
		draw_line(Vector2(480, 390), Vector2(x, 540), Color("#8b4ea6", 0.6), 1.0)
	for y in range(400, 541, 22):
		draw_line(Vector2(0, y), Vector2(960, y), Color("#8b4ea6", 0.6), 1.0)
	draw_rect(Rect2(0, 390, 960, 150), Color("#121733", 0.75))
	draw_string(ThemeDB.fallback_font, Vector2(32, 42), "VANILLA DELUXE  •  GODOT PORT", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#f4edff"))
	draw_string(ThemeDB.fallback_font, Vector2(32, 76), "J  SUPER HOJA     K  FLOR DE HIELO", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#b9f6e8"))
	draw_texture_rect_region(player_texture, Rect2(190, 322, 120, 56), Rect2(0, 0, 120, 56))
	if mode == 0:
		draw_string(ThemeDB.fallback_font, Vector2(520, 95), "SUPER HOJA", HORIZONTAL_ALIGNMENT_CENTER, 250, 28, Color("#ffe58f"))
		draw_string(ThemeDB.fallback_font, Vector2(520, 124), "PLANEANDO", HORIZONTAL_ALIGNMENT_CENTER, 250, 16, Color("#f5c8ff"))
		draw_texture_rect_region(leaf_texture, Rect2(545, 170, 96, 54), Rect2(0, 0, 32, 18))
		draw_line(Vector2(480, 260), Vector2(700, 260), Color("#b9f6e8", 0.65), 2.0)
		draw_string(ThemeDB.fallback_font, Vector2(475, 290), "J  activar / planear", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#b9f6e8"))
	else:
		draw_string(ThemeDB.fallback_font, Vector2(520, 95), "FLOR DE HIELO", HORIZONTAL_ALIGNMENT_CENTER, 250, 28, Color("#b9f6e8"))
		draw_string(ThemeDB.fallback_font, Vector2(520, 124), "PROYECTIL Y CONGELAMIENTO", HORIZONTAL_ALIGNMENT_CENTER, 250, 16, Color("#f5c8ff"))
		draw_texture_rect_region(ice_texture, Rect2(450, 180, 88, 36), Rect2(0, 0, 44, 18))
		draw_circle(Vector2(700 + sin(pulse * 4.0) * 8.0, 198), 30, Color("#9feeff", 0.24))
		draw_texture_rect(break_texture, Rect2(680, 180, 40, 40), false)
		draw_string(ThemeDB.fallback_font, Vector2(475, 290), "K  lanzar / congelar enemigo", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#b9f6e8"))
	draw_rect(Rect2(640, 330, 82, 58), Color("#a9efff", 0.35), true)
	draw_rect(Rect2(640, 330, 82, 58), Color("#c9f7ff"), false, 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(735, 367), "ENEMIGO\nCONGELADO", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#d8faff"))
	draw_string(ThemeDB.fallback_font, Vector2(32, 510), "ESCENA DE PRUEBA  •  RECURSOS IMPORTADOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f7c6e7"))
