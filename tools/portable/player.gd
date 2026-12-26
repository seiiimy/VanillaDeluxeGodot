extends Control
## Native 1.0.4 console. All files live in this application's sandbox.
const CARTRIDGE := "user://cartridge.nds"
const SAVE := "user://campaign.sav"
const Versions = preload("res://rom_versions.gd")
const HASH := "a22713711b5cd58dfbafc9688dadea66c59888ce"
const FRAME := 547.06/32728.5
const INK := Color("#0d172a")
const PANEL := Color("#1a2b47")
const WHITE := Color("#f2f7ff")
const SKY := Color("#79d9ff")
const GOLD := Color("#ffcd64")
const KEYS := {KEY_Z:1,KEY_SPACE:1,KEY_X:2,KEY_BACKSPACE:4,KEY_ENTER:8,KEY_RIGHT:16,KEY_D:16,KEY_LEFT:32,KEY_A:32,KEY_UP:64,KEY_W:64,KEY_DOWN:128,KEY_S:128,KEY_E:256,KEY_Q:512,KEY_SHIFT:1024,KEY_C:2048}
const JOY := {JOY_BUTTON_A:1,JOY_BUTTON_B:2,JOY_BUTTON_BACK:4,JOY_BUTTON_START:8,JOY_BUTTON_DPAD_RIGHT:16,JOY_BUTTON_DPAD_LEFT:32,JOY_BUTTON_DPAD_UP:64,JOY_BUTTON_DPAD_DOWN:128,JOY_BUTTON_RIGHT_SHOULDER:256,JOY_BUTTON_LEFT_SHOULDER:512,JOY_BUTTON_X:1024,JOY_BUTTON_Y:2048}
var game: RefCounted
var menu := VBoxContainer.new()
var message := Label.new()
var picker := FileDialog.new()
var slot := OptionButton.new()
var character := OptionButton.new()
var powers := CheckBox.new()
var play := Button.new()
var mini := Button.new()
var choose := Button.new()
var confirm := ConfirmationDialog.new()
var audio := AudioStreamPlayer.new()
var playback: AudioStreamGeneratorPlayback
var texture: ImageTexture
var views: Array[Rect2] = [Rect2(),Rect2()]
var controls := {}
var fingers := {}
var touch := Vector2i(-1,-1)
var running := false
var paused := false
var swapped := false
var mobile := false
var active_file := ""
var saved := PackedByteArray()
var tick := 0
var elapsed := 0.0
var bar := Rect2()
var back := Rect2()
var change := Rect2()
var resume := Rect2()
var home := Rect2()
var pad := Vector2.ZERO
var radius := 58.0
var tap := 0
var input_now := 0
var state := {}
var font: Font
var dim := Color("#a2bad6")
var save_failed := false
var fresh := Button.new()

var save_path := SAVE
var cartridge_path := CARTRIDGE
var verifying := false

func _ready() -> void:
	font = ThemeDB.fallback_font
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	mobile = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.add_child(menu)
	menu.custom_minimum_size.x = 510
	menu.add_theme_constant_override("separation",12)
	var title := Label.new()
	title.text = "Vanilla Deluxe"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",48)
	title.add_theme_color_override("font_color",WHITE)
	menu.add_child(title)
	var sub := Label.new()
	sub.text = "CAMPAIGN     /     1.0.4"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color",GOLD)
	sub.add_theme_font_size_override("font_size",17)
	menu.add_child(sub)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.custom_minimum_size = Vector2(500,60)
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size",18)
	message.add_theme_color_override("font_color",dim)
	menu.add_child(message)
	for i in 3: slot.add_item("File %d" % (i+1))
	character.add_item("Mario")
	character.add_item("Luigi")
	var opts := HBoxContainer.new()
	opts.add_theme_constant_override("separation",12)
	menu.add_child(opts)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",12)
	for b: Button in [slot,character,powers,play,fresh,mini,choose]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 54
		b.add_theme_font_size_override("font_size",20)
		b.add_theme_color_override("font_color",WHITE)
		for k in ["normal","hover","pressed","focus","disabled"]:
			var box := StyleBoxFlat.new()
			box.set_corner_radius_all(12)
			box.content_margin_left = 16
			box.content_margin_right = 16
			box.bg_color = Color("#16729d") if b==play else Color("#253d60")
			if k=="disabled": box.bg_color = Color("#182c45")
			if k=="hover" or k=="pressed": box.bg_color = box.bg_color.lightened(0.13)
			if k=="focus":
				box.draw_center = false
				box.set_border_width_all(2)
				box.border_color = GOLD
			b.add_theme_stylebox_override(k,box)
		if b==slot or b==character: opts.add_child(b)
		elif b==fresh or b==mini: actions.add_child(b)
		else: menu.add_child(b)
		if b==play: menu.add_child(actions)
	powers.text = "Deluxe power-ups"
	choose.text = "Choose game file"
	play.text = "Play"
	fresh.text = "New game"
	mini.text = "Minigames"
	fresh.pressed.connect(func():
		confirm.popup_centered(Vector2i(440,150)))
	play.pressed.connect(func(): _start(0))
	mini.pressed.connect(func(): _start(2))
	choose.pressed.connect(_pick)
	confirm.title = "New game"
	add_child(confirm)
	confirm.about_to_popup.connect(func(): confirm.dialog_text = "Start over in File %d? This replaces its progress." % (slot.selected+1))
	confirm.confirmed.connect(func(): _start(1))
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.nds ; Nintendo DS"])
	picker.title = "Choose your USA or iQue game file"
	picker.use_native_dialog = true
	picker.file_selected.connect(_select)
	add_child(picker)
	get_window().files_dropped.connect(func(paths: PackedStringArray):
		if paths.size() and not running: _select(paths[0]))
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 32728.5
	stream.buffer_length = 0.13
	audio.stream = stream
	add_child(audio)
	resized.connect(_layout)
	menu.resized.connect(_layout)
	# The verifier needs an explicit launch request and isolated private files.
	# It never uses or replaces normal cartridge data or saves.
	var args := OS.get_cmdline_user_args()
	var request := "user://vd-checks/request.txt"
	var check_rom := ""
	if args.size()==2 and args[0]=="--verify-vd104" and not OS.has_feature("mobile"):
		check_rom=args[1]
	elif FileAccess.file_exists(request) and FileAccess.get_file_as_string(request).strip_edges()=="verify-vd104":
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(request))==OK:
			check_rom="user://vd-checks/fixture.nds"
	if check_rom!="":
		verifying=true
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://vd-checks"))
		save_path="user://vd-checks/test.sav"
		cartridge_path="user://vd-checks/import.nds"
		audio.volume_db=-100.0
		set_process(false)
		set_process_input(false)
		var checks=preload("res://validate_port.gd").new()
		add_child(checks)
		checks.run.call_deferred(self,check_rom)
		return
	if FileAccess.file_exists(cartridge_path): active_file=cartridge_path
	if OS.has_feature("ios") and active_file=="": _find_ios()
	_refresh()
	_layout()

func _refresh(note := "") -> void:
	var valid := ClassDB.class_exists(&"VDConsole")
	play.disabled = active_file=="" or not valid
	mini.disabled = play.disabled
	fresh.disabled = play.disabled
	if not valid: message.text="The native game library could not be loaded."
	elif note!="": message.text=note
	elif active_file=="": message.text="Choose your own USA or iQue .nds file to begin. It stays on this device."
	elif mobile: message.text="Tap the lower screen for touch controls. Use the top bar to pause or swap screens."
	else: message.text="Arrows to move   ·   Z to jump   ·   Shift to run\nEnter to start   ·   Tab to swap   ·   Esc to pause"
	if play.disabled: choose.grab_focus()
	else: play.grab_focus()

func _find_ios() -> void:
	for f in DirAccess.get_files_at("user://"):
		if f.get_extension().to_lower()=="nds" and f!="cartridge.nds":
			_select("user://".path_join(f))
			return
	_refresh("Copy your .nds into Vanilla Deluxe in Files, then tap Choose game file.")

func _pick() -> void:
	if OS.has_feature("ios"): _find_ios()
	else: picker.popup_centered_ratio(0.85)

func _valid(data: PackedByteArray) -> bool:
	if data.size()!=33554432: return false
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA1)
	sha.update(data)
	return sha.finish().hex_encode()==HASH

# Keep the original in app storage. A converted copy only lives in memory
# during a session and can always be regenerated from the selected file.
var converted := PackedByteArray()
var converted_sha := ""

func _prepare(data:PackedByteArray) -> PackedByteArray:
	if _valid(data): return data
	if data.size()<16777216 or data.size()>67108864 or data.decode_u16(0x15c)!=0xcf56:
		return PackedByteArray()
	if data.slice(12,16).get_string_from_ascii()!="A2DC": return PackedByteArray()
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(data)
	var digest := hash_ctx.finish().hex_encode()
	if digest==converted_sha: return converted
	var result:Dictionary = Versions.to_usa(data)
	if not result.ok or result.bytes.size()>100663296: return PackedByteArray()
	converted_sha=digest
	converted=result.bytes
	return converted

func _replace(path: String,data: PackedByteArray) -> bool:
	var tmp := path+".tmp"
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if not file: return false
	file.store_buffer(data)
	file.flush()
	var ok := file.get_error()==OK and file.get_length()==data.size()
	file.close()
	if not ok: return false
	var dir := DirAccess.open("user://")
	if path==save_path and dir.file_exists(path) and dir.copy(path,path+".bak")!=OK: return false
	return dir.rename(tmp,path)==OK

func _select(path: String) -> void:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()<16777216 or file.get_length()>67108864:
		_refresh("Choose a USA or iQue .nds file.")
		return
	var data := file.get_buffer(file.get_length())
	file.close()
	if _prepare(data).is_empty():
		_refresh("Select an unmodified USA or supported iQue cartridge.")
		return
	if path!=cartridge_path and not _replace(cartridge_path,data):
		_refresh("Could not copy the game into local storage.")
		return
	if data.slice(12,16).get_string_from_ascii()=="A2DE":
		converted=PackedByteArray()
		converted_sha=""
	active_file=cartridge_path
	_refresh("Game file imported. Choose a save file to play.")

func _start(mode: int) -> void:
	if running or active_file=="" or not ClassDB.class_exists(&"VDConsole"): return
	var data := _prepare(FileAccess.get_file_as_bytes(active_file))
	if data.is_empty():
		active_file=""
		_refresh("Choose a clean USA or iQue cartridge to continue.")
		return
	saved = PackedByteArray()
	if FileAccess.file_exists(save_path):
		saved = FileAccess.get_file_as_bytes(save_path)
		if saved.size()!=8192:
			_refresh("The save file is damaged. The original and backup have been kept.")
			return
	game=ClassDB.instantiate(&"VDConsole")
	var hero := character.selected + (16 if powers.button_pressed else 0)
	if not game.boot(data,saved) or not game.start(slot.selected,hero,mode):
		_fail()
		return
	audio.stream_paused=false
	audio.play()
	playback=audio.get_stream_playback()
	running=true
	paused=false
	swapped=false
	tick=0
	elapsed=0
	tap=0
	save_failed=false
	touch=Vector2i(-1,-1)
	state={}
	menu.hide()
	get_viewport().gui_release_focus()
	_layout()

func _save() -> bool:
	if not running: return true
	var data: PackedByteArray=game.save_data()
	if data==saved: return true
	save_failed = data.size()!=8192 or not _replace(save_path,data)
	if save_failed: return false
	saved=data
	return true

func _stop(note := "") -> void:
	if running and not _save():
		_pause(true)
		return
	running=false
	audio.stop()
	playback=null
	if game: game.stop()
	game=null
	texture=null
	menu.show()
	fingers.clear()
	_refresh(note)
	queue_redraw()

func _fail() -> void:
	var reason: String=game.last_error() if game else ""
	running=false
	_stop(reason if reason!="" else "Could not start this game.")

func _pause(value: bool) -> void:
	paused=value
	elapsed=0
	fingers.clear()
	tap=0
	input_now=0
	touch=Vector2i(-1,-1)
	audio.stream_paused=value
	if value: _save()
	queue_redraw()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if _save(): get_tree().quit()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if running: _pause(not paused)
		else: get_tree().quit()
	elif what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and running:
		_pause(true)

func _exit_tree() -> void:
	_save()
	if game: game.stop()

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w<1 or h<1: return
	var tall := h>w
	if is_instance_valid(menu):
		menu.pivot_offset=menu.size/2
		menu.scale=Vector2.ONE*clampf(minf(w/624.0,h/565.0),0.8,1.80) if mobile else Vector2.ONE
	var side := minf(w,h)
	var margin := side*0.04
	if mobile:
		var safe := DisplayServer.get_display_safe_area()
		var screen := DisplayServer.screen_get_size()
		if safe.size.x>0 and screen.x>0:
			margin=maxf(margin,maxf(safe.position.x,screen.x-safe.end.x)*w/screen.x)
	var head := 66.0 if not tall else 104.0
	bar=Rect2(0,0,w,head)
	back=Rect2(w-margin-head*2.0,6,head*2.0,head-12)
	change=Rect2(back.position.x-head*2.2,6,head*2.0,head-12)
	var short_side := minf(h,w)
	radius=short_side*0.088
	var main_size: Vector2
	var second_size: Vector2
	if tall:
		var px := minf((w-2*margin)/4.0,(h-head-(short_side*0.45 if mobile else 0.0)-margin)/6.0)
		main_size=Vector2(4,3)*px
		views[0]=Rect2(Vector2((w-main_size.x)/2,head),main_size)
		views[1]=Rect2(views[0].position+Vector2(0,main_size.y+10),main_size)
	else:
		var px := minf((h-head-12)/3.0,(w-2*margin-12)/6.1)
		main_size=Vector2(4,3)*px
		second_size=Vector2(4,3)*minf(px,(w-2*margin-main_size.x-12)/4.0)
		var start := (w-main_size.x-second_size.x-12)/2
		views[0]=Rect2(Vector2(start,head+(h-head-12-main_size.y)/2),main_size)
		views[1]=Rect2(Vector2(start+main_size.x+12,head),second_size)
		if swapped:
			var swap_rect := views[0]
			views[0]=views[1]
			views[1]=swap_rect
	if tall and swapped:
		views.reverse()
	pad=Vector2(margin+radius*1.7,h-radius*1.96)
	var p := Vector2(w-margin-radius*1.12,h-radius*2.45)
	controls={1:[p,"A"],1024:[p+Vector2(-1.87,0.94)*radius,"RUN"],
		2:[p+Vector2(-0.10,1.78)*radius,"B"],2048:[p+Vector2(-2.1,-0.89)*radius,"Y"]}
	if mobile:
		var spacing := maxf(radius*1.40,w*0.11)
		controls[8]=[Vector2(w*0.50,h-radius*0.72),"START"]
		controls[4]=[Vector2(w*0.5-spacing,h-radius*0.72),"SEL"]
		controls[512]=[Vector2(margin+radius*0.8,head+radius*0.83),"L"]
		controls[256]=[Vector2(w-margin-radius*0.8,head+radius*0.83),"R"]
		controls[0x7000]=[Vector2(w*0.5+spacing,h-radius*0.72),"MIC"]
	resume=Rect2(size/2-Vector2(170,20),Vector2(340,70))
	home=Rect2(resume.position+Vector2(0,84),resume.size)
	queue_redraw()

func _hit(point: Vector2) -> int:
	var result := 0
	var d := (point-pad)/radius
	if mobile and d.length()<1.8:
		if absf(d.x)>0.40: result|=16 if d.x>0 else 32
		if absf(d.y)>0.40: result|=128 if d.y>0 else 64
		return result
	if mobile:
		for bit: int in controls:
			if point.distance_to(controls[bit][0])<radius*_button_radius(bit): result|=bit
	if result==0 and views[1].has_point(point):
		touch=Vector2i((point-views[1].position)*Vector2(256,192)/views[1].size)
	return result

func _button_radius(bit: int) -> float:
	if bit in [1,1024]: return 1.03
	if bit in [2,2048]: return 0.69
	return 0.56

func _pointer(id: int,point: Vector2,down: bool,first: bool) -> void:
	if not down:
		fingers.erase(id)
		return
	if paused:
		if first and resume.has_point(point): _pause(false)
		elif first and home.has_point(point): _stop()
		return
	if first and back.has_point(point):
		_pause(true)
		return
	if first and change.has_point(point):
		swapped=not swapped
		_layout()
		return
	fingers[id]=point
	if first: tap|=_hit(point)

func _input(e: InputEvent) -> void:
	if not running: return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE: _pause(not paused)
		elif e.keycode==KEY_TAB:
			swapped=not swapped
			_layout()
		elif paused and e.keycode==KEY_ENTER: _pause(false)
		elif paused and e.keycode==KEY_M: _stop()
		elif not paused and KEYS.has(e.keycode): tap|=KEYS[e.keycode]
	elif e is InputEventScreenTouch:
		_pointer(e.index,e.position,e.pressed and not e.canceled,e.pressed)
	elif e is InputEventScreenDrag:
		_pointer(e.index,e.position,true,false)
	elif e is InputEventMouseButton and e.device!=-1 and e.button_index==MOUSE_BUTTON_LEFT:
		_pointer(-1,e.position,e.pressed,e.pressed)
	elif e is InputEventMouseMotion and fingers.has(-1):
		_pointer(-1,e.position,true,false)
	elif e is InputEventJoypadButton and e.pressed:
		if e.button_index==JOY_BUTTON_GUIDE: _pause(not paused)
		elif paused and e.button_index==JOY_BUTTON_A: _pause(false)
		elif paused and e.button_index==JOY_BUTTON_B: _stop()
		elif not paused and JOY.has(e.button_index): tap|=JOY[e.button_index]

func _bits() -> int:
	var bits := tap
	tap=0
	if verifying:
		for point: Vector2 in fingers.values(): bits|=_hit(point)
		return bits
	for key: int in KEYS:
		if Input.is_key_pressed(key): bits|=KEYS[key]
	for id in Input.get_connected_joypads():
		for key: int in JOY:
			if Input.is_joy_button_pressed(id,key): bits|=JOY[key]
		var x := Input.get_joy_axis(id,JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(id,JOY_AXIS_LEFT_Y)
		if absf(x)>0.4: bits|=16 if x>0 else 32
		if absf(y)>0.4: bits|=128 if y>0 else 64
	for p: Vector2 in fingers.values(): bits|=_hit(p)
	if Input.is_key_pressed(KEY_M): bits|=0x7000
	return bits

func _process(delta: float) -> void:
	if not running or paused: return
	elapsed=minf(elapsed+delta,FRAME*4)
	if elapsed<FRAME: return
	while elapsed>=FRAME:
		input_now=_bits()
		if not game.step(input_now,touch.x,touch.y):
			_fail()
			return
		touch=Vector2i(-1,-1)
		var samples: PackedVector2Array=game.sound()
		if playback and playback.can_push_buffer(samples.size()): playback.push_buffer(samples)
		tick+=1
		elapsed-=FRAME
		if tick%15==1:
			state=JSON.parse_string(game.state())
			if state.get("left",0)==1:
				_stop()
				return
			if not _save():
				_pause(true)
				return
	var img:=Image.create_from_data(256,384,false,Image.FORMAT_RGBA8,game.image())
	if texture: texture.update(img)
	else: texture=ImageTexture.create_from_image(img)
	queue_redraw()

func _label(rect: Rect2,value: String,sz: int,col: Color) -> void:
	draw_string(font,Vector2(rect.position.x,rect.get_center().y+sz*0.36),value,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,sz,col)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	if not running:
		draw_circle(size*Vector2(0.1,0.1),size.y*0.42,Color("#11203a"))
		draw_circle(size*Vector2(0.95,1.05),size.y*0.51,Color("#122640"))
		return
	for i in 2:
		draw_rect(views[i].grow(2),PANEL)
		if texture: draw_texture_rect_region(texture,views[i],Rect2(0,i*192,256,192))
	draw_rect(bar,PANEL)
	_label(Rect2(18,0,268,bar.size.y),"VANILLA DELUXE",21,WHITE)
	_label(change,"SWAP",20,SKY)
	_label(back,"PAUSE",20,GOLD)
	if mobile:
		draw_circle(pad,radius*1.62,Color(INK,0.50))
		for index in 4:
			var d:=Vector2.RIGHT.rotated(index*PI/2)
			var color:=GOLD if (input_now & [16,128,32,64][index]) else WHITE
			var v:=d.orthogonal()
			draw_colored_polygon(PackedVector2Array([pad+d*radius*1.37,pad+(d*0.76+v*0.32)*radius,pad+(d*0.76-v*0.32)*radius]),Color(color,0.78))
		for bit: int in controls:
			var p: Vector2=controls[bit][0]
			var r:=radius*_button_radius(bit)
			var col:=GOLD if bit&input_now else WHITE
			draw_circle(p,r,Color(INK,0.5))
			draw_arc(p,r,0,TAU,48,Color(col,0.7),2.4,true)
			_label(Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),controls[bit][1],int(r*0.49),col)
	if paused:
		draw_rect(Rect2(Vector2.ZERO,size),Color(INK,0.9))
		_label(Rect2(resume.position-Vector2(0,98),resume.size),"Paused",40,WHITE)
		draw_rect(resume,Color("#16729d"))
		draw_rect(home,PANEL)
		_label(resume,"Resume",24,WHITE)
		_label(home,"Return to menu",24,WHITE)
		_label(Rect2(home.position+Vector2(-90,92),Vector2(520,60)),"Save failed. Free some storage and retry." if save_failed else "Only in-game saves carry over.",19,GOLD if save_failed else dim)
