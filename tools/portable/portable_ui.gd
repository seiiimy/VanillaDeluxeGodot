extends UiApp
## Keep release menu screens, navigation, fonts and the game's own title.
const Source=preload("res://portable_source.gd")
var driver:Variant
var overlay:=Control.new()

func _ready()->void:
	super()
	make_source=func():return Source.new()
	overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_controls)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.resized.connect(overlay.queue_redraw)
	set_process(false)
	set_process_input(false)
	UiSettings.load_file()
	if UiStyles.chosen() not in [UiStyles.ORIGINAL,UiStyles.NEW_UI]:
		UiStyles.use(UiStyles.ORIGINAL)
	UiStyles.dress()
	RomCheck.keep_path=driver.cartridge_path

func begin()->void:
	set_process(true)
	set_process_input(true)
	UiSettings.owns_window=not OS.has_feature("mobile") and OS.has_feature("template") and DisplayServer.get_name()!="headless"
	UiSettings.apply()
	first_screen()

func first_screen()->void:
	var kept:String=driver.cartridge_path
	if FileAccess.file_exists(kept) and not RomStore.is_ready():
		var data:PackedByteArray=driver._prepare(FileAccess.get_file_as_bytes(kept))
		if not data.is_empty():RomStore.load_rom_bytes(data)
	if RomCheck.remembered():
		rom_ready()
		return
	var ask:=FirstStart.new()
	ask.can_leave=true
	show_only(ask)
	if OS.has_feature("ios"):
		for f in DirAccess.get_files_at("user://"):
			if f.get_extension().to_lower()=="nds" and f!="cartridge.nds":
				ask.take_path("user://".path_join(f))
				break

func rom_ready()->void:
	driver.active_file=RomCheck.keep_path
	if UiSettings.num("hinted")==0:UiSettings.put("hinted",1)
	UiSound.start(self)
	super()

func pop()->void:
	if stack.size()==1 and top() is FirstStart and not view.game:
		if not RomCheck.remembered():quit()
		else:front()
		return
	super()

func front(first:=false,state:=MainMenu.S.TITLE)->void:
	if UiStyles.chosen()==UiStyles.ORIGINAL and not first:
		show_only(MainMenu.at_state(state))
		return
	super(first,state)

func choose_style(i:int)->void:
	if i not in [UiStyles.ORIGINAL,UiStyles.NEW_UI]:
		toast("This build supports the original game and 1.0.4 menus.")
		return
	super(i)

func switch_graphics()->void:
	if top() is FirstStart:return
	choose_style(UiStyles.NEW_UI if UiStyles.now()==UiStyles.ORIGINAL else UiStyles.ORIGINAL)

func open_menu()->void:
	super()
	overlay.queue_redraw()

func _show_stack()->void:
	super()
	overlay.visible=stack.is_empty() and view.game!=null
	if overlay.visible:driver._layout.call_deferred()

func finished(source:GameSource,note:String)->void:
	if source!=view.game:return
	leave_game()
	if note!="":push(AskScreen.tell(note))

func enter_room()->void:
	var source:=Source.new()
	source.driver=driver
	source.host=self
	view.open(source)
	mode_now="vanilla"
	_drop_all()
	_back_to_game()
	_show_stack()

func _input(e:InputEvent)->void:
	if driver.verifying:return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE and view.game and not top():
		open_menu()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		if top():
			UiNav.device="mouse"
			if e is InputEventScreenDrag:top().mouse_move(e.position)
			elif e.pressed and not e.canceled:top().mouse_down(e.position)
			else:top().mouse_up()
		elif view.game:
			if e is InputEventScreenDrag:driver._pointer(e.index,e.position,true,false)
			else:driver._pointer(e.index,e.position,e.pressed and not e.canceled,e.pressed)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouse and e.device==InputEvent.DEVICE_ID_EMULATION:return
	if e is InputEventMouse and not top() and view.game:
		var mapped:=e.duplicate() as InputEventMouse
		mapped.position-=view.position
		super(mapped)
		return
	super(e)

func _draw_controls()->void:
	if not driver.running or top():return
	var r:float=driver.radius
	var d:=MenuDraw.on(overlay,1.0)
	if driver.room and (driver.wait_time>.65 or driver.paused):
		d.info("Paused" if driver.paused else "Waiting for players…",Rect2(size.x*.25,6,size.x*.5,46),.4,MenuDraw.GOLD)
	if not driver.mobile:return
	var rect:Rect2=driver.back
	var ink:=Color(0,0,0,.45)
	var white:=Color(1,1,1,.85)
	overlay.draw_circle(rect.get_center(),rect.size.x*.5,ink,true,-1,true)
	for side in [-1,1]:
		var x:=rect.get_center()+Vector2(side*r*.18,0)
		overlay.draw_line(x-Vector2(0,r*.29),x+Vector2(0,r*.29),white,r*.19,true)
	if driver.game_mode>=4:return
	var c:Vector2=driver.pad
	for i in 4:
		var v:=Vector2.RIGHT.rotated(PI*.5*i)
		var color:=white if driver.input_now & [16,128,32,64][i] else ink
		overlay.draw_line(c,c+v*r*1.53,color,r*.94,true)
		overlay.draw_colored_polygon(PackedVector2Array([c+v*r*1.39,c+(v+v.orthogonal()*.30)*r,c+(v-v.orthogonal()*.30)*r]),white)
	for bit:int in driver.controls:
		var p:Vector2=driver.controls[bit][0]
		var a:float=r*driver._button_radius(bit)
		overlay.draw_circle(p,a,ink,true,-1,true)
		overlay.draw_arc(p,a,0,TAU,40,white,3.0 if driver.input_now & bit else 1.0,true)
		d.text(driver.controls[bit][1],p,a/80.0,MenuDraw.WHITE2,1,1,a*1.65)
