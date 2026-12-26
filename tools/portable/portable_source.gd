extends GameSource
## Adapts the portable console to the release's PlayView and ConsolesView.
var driver:Variant
var host:Node
var halves:Array[AtlasTexture]=[]
var closing:=false
var ready_game:=false

func start(mode:String,rom_path:String,app:Node)->String:
	host=app
	driver=host.driver
	driver.active_file=rom_path
	driver.powers=mode=="deluxe"
	driver.wide=UiSettings.num("picture")==0
	driver.save_path=SaveVault.path(mode)
	DirAccess.make_dir_recursive_absolute(driver.save_path.get_base_dir())
	driver.slot=0
	driver.character=0
	driver._start(-1)
	if not driver.running:return driver.message
	return ""

func _restart(mode:int,player:int=0)->bool:
	driver._stop()
	if driver.running:return false
	driver.character=player
	driver._start(mode)
	if not driver.running:
		_fail(driver.message)
		return false
	driver._layout()
	return true

func open_file(file:int,player:int)->bool:
	driver.slot=file
	var summary:=SaveVault.summary(SaveVault.load_save(host.mode_now))
	return _restart(0 if summary[file].used else 1,player)

func open_minigames(count:int)->bool:
	return _restart(2 if count==1 else count+2)

func open_versus()->bool:
	return _restart(3)

func is_versus()->bool:return driver.game_mode==3
func consoles()->int:return driver.seats if driver.linked and not driver.room else 1
func own_place()->int:return driver.room.seat if driver.room else 0

func console_screens(player:int)->Array[Texture2D]:
	if halves.size()<=2*player+1:return []
	return [halves[player*2],halves[player*2+1]]

func _fail(problem:String)->void:
	if closing:return
	closing=true
	host.finished.call_deferred(self,problem)

func advance(delta:float,pens:Array[Vector2i],input:bool)->void:
	if closing:return
	driver.allow_input=input
	if input:
		for i in mini(pens.size(),driver.seats):
			if pens[i].x<0:continue
			if driver.linked:driver.touches[own_place() if driver.room else i]=pens[i]
			else:driver.touch=pens[i]
	driver._process(delta)
	if not driver.running:
		_fail(driver.message)
		return
	if driver.paused and not host.top() and not driver.room:host.open_menu()
	host.overlay.queue_redraw()

func collect()->void:
	if not driver or not driver.texture:return
	while halves.size()<2*driver.seats:
		var t:=AtlasTexture.new()
		t.region=Rect2(0,(halves.size()%2)*192,256,192)
		t.filter_clip=true
		halves.append(t)
	for i in driver.seats:
		var t:Texture2D=driver.peers[i] if driver.linked else driver.texture
		if not t:continue
		for j in 2:
			if halves[i*2+j].atlas!=t:halves[i*2+j].atlas=t
	if not ready_game:
		ready_game=true
		driver._layout.call_deferred()

func blow(player:int,strength:int)->void:
	if player>=0 and player<4:driver.mic[player]=clampi(strength,0,7)

func set_paused(on:bool)->void:
	if driver.running and (on!=driver.paused or driver.room and driver.room.requesting_pause!=on):
		driver._pause(on)

func stop(keep_save:=true)->void:
	closing=true
	driver._stop("",keep_save)
	halves.clear()

func main_picture()->Texture2D:
	if driver.wide_texture:return driver.wide_texture
	var i:=2*own_place()
	return halves[i] if halves.size()>i else null

func sub_picture()->Texture2D:
	var i:=2*own_place()+1
	return halves[i] if halves.size()>i else null

func ds_left()->float:return 43.0 if driver.wide_texture else 0.0

func state()->Dictionary:
	return driver.state if driver!=null and driver.running else {}
