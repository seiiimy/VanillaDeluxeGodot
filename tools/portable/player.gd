extends Control
## Native 1.0.4 console. All files live in this application's sandbox.
const CARTRIDGE := "user://cartridge.nds"
const SAVE := "user://campaign.sav"
const HASH := "a22713711b5cd58dfbafc9688dadea66c59888ce"
const FRAME := 547.06/32728.5
const Session = preload("res://crossplay.gd")
var room: Session
var room_code := ""
var online_mode := 0
var solo_path := ""
var old_options := []
var wait_time := 0.0
var game: RefCounted
var menu := preload("res://portable_ui.gd").new()
var message := ""
var slot := 0
var character := 0
var powers := false
var wide := false
var allow_input := true
var mic := [0,0,0,0]
var wide_texture:ImageTexture
var wide_on := false
var linked := false
var seats := 1
var party := false
var screens:Array[Rect2] = []
var peers:Array[ImageTexture] = []
var touches:Array[Vector2i] = []
var edge:Array[int] = []
var packet := PackedByteArray()
var game_mode := 0
var audio := AudioStreamPlayer.new()
var playback: AudioStreamGeneratorPlayback
var texture: ImageTexture
var views: Array[Rect2] = [Rect2(),Rect2()]
var controls := {}
var fingers := {}
var touch := Vector2i(-1,-1)
var running := false
var paused := false
var mobile := false
var active_file := ""
var saved := PackedByteArray()
var tick := 0
var elapsed := 0.0
var back := Rect2()
var pad := Vector2.ZERO
var radius := 58.0
var tap := 0
var input_now := 0
var state := {}
var save_failed := false
var save_path := SAVE
var cartridge_path := CARTRIDGE
var verifying := false

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	mobile = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	set_process(false)
	menu.driver=self
	menu.skip_start=true
	add_child(menu)
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 32728.5
	stream.buffer_length = 0.13
	audio.stream = stream
	add_child(audio)
	resized.connect(_layout)
	# The verifier needs an explicit launch request and isolated private files.
	# It never uses or replaces normal cartridge data or saves.
	var args := OS.get_cmdline_user_args()
	var probe:=""
	var probe_file:="user://vd-checks/transport.txt"
	if args.size()==2 and args[0]=="--verify-transport" and not OS.has_feature("mobile"):
		probe=args[1]
	elif FileAccess.file_exists(probe_file):
		probe=FileAccess.get_file_as_string(probe_file).strip_edges()
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(probe_file))!=OK:probe=""
	if probe!="":
		verifying=true
		RenderingServer.render_loop_enabled=false
		set_process(false)
		set_process_input(false)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://vd-checks"))
		var check=preload("res://verify_transport.gd").new()
		add_child(check)
		check.run.call_deferred(probe)
		return
	var room_request:="user://vd-checks/room-request.txt"
	var spec:=""
	var link_rom:=""
	if args.size()==3 and args[0]=="--verify-room" and not OS.has_feature("mobile"):
		spec=args[1]
		link_rom=args[2]
	elif FileAccess.file_exists(room_request):
		spec=FileAccess.get_file_as_string(room_request).strip_edges()
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(room_request))==OK:link_rom="user://vd-checks/fixture.nds"
	if spec!="" and link_rom!="":
		verifying=true
		RenderingServer.render_loop_enabled=false
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://vd-checks"))
		save_path="user://vd-checks/room-test.sav"
		var test=preload("res://verify_room.gd").new()
		add_child(test)
		test.run.call_deferred(self,link_rom,spec)
		return
	var request := "user://vd-checks/request.txt"
	var check_rom := ""
	if args.size()==2 and args[0]=="--verify-vd104" and not OS.has_feature("mobile"):
		check_rom=args[1]
	elif FileAccess.file_exists(request) and FileAccess.get_file_as_string(request).strip_edges()=="verify-vd104":
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(request))==OK:
			check_rom="user://vd-checks/fixture.nds"
	if check_rom!="":
		verifying=true
		RenderingServer.render_loop_enabled=false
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
	menu.begin()
	_layout()

func _refresh(note:="") -> void:
	message=note
	if note!="" and not verifying:menu.toast(note)

func _connect_room(host:bool) -> void:
	if running or room or active_file=="":return
	if _prepare(FileAccess.get_file_as_bytes(active_file)).is_empty():
		_refresh("Choose a clean game file before connecting.")
		return
	room=Session.new()
	room.open(host,"" if host else room_code,[1,3,4,5,6,0][online_mode],wide,powers)
	_refresh("Opening a private room.")

func _leave_room(note:String) -> void:
	if room:room.close()
	room=null
	if old_options.size():
		save_path=solo_path
		slot=old_options[0]
		character=old_options[1]
		wide=old_options[2]
		powers=old_options[3]
		old_options=[]
	_refresh(note)

func _poll_online(delta:float) -> void:
	room.poll(delta)
	if room.problem!="":
		if running:_stop(room.problem)
		else:_leave_room(room.problem)
		return
	if not room.ready:return
	if not running:
		old_options=[slot,character,wide,powers]
		solo_path=save_path
		save_path="user://vd-checks/online.sav" if verifying else "user://crossplay.sav"
		if room.mode==0 and not FileAccess.file_exists(save_path):
			_leave_room("Continue needs the online save on both devices.")
			return
		slot=0
		character=2
		wide=room.wide
		powers=room.powers
		_start(room.mode)
		if not running:
			if room:_leave_room("The match could not start.")
			return
		if seats!=room.count:
			_stop("Player count mismatch.")
			return
		for i in Session.LEAD:room.send_input(0,Vector2i(-1,-1),saved.hex_encode().hash() if room.mode==0 and i==0 else 0)
	var shared_pause:=room.requesting_pause or not room.pauses.is_empty()
	if shared_pause!=paused:_pause(shared_pause,false)

func _online_step() -> bool:
	if room.sent==tick+Session.LEAD:
		var bits:=_bits()
		var pt:=touches[room.seat] if linked else touch
		var stamp:=0
		if room.sent%120==0:
			var snapshot:String=game.state()
			if linked:
				for i in range(1,seats):snapshot+=game.peer_state(i)
			stamp=snapshot.hash()
		if not room.send_input(bits,pt,stamp):return false
		input_now=bits
		touches.fill(Vector2i(-1,-1))
		edge.fill(0)
		touch=Vector2i(-1,-1)
	if not room.complete(tick):return false
	packet=room.take(tick)
	if not game.pads(packet):
		_fail()
		return false
	return true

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
	if data.size()>=16777216 and data.size()<=100663296 and data.slice(0x1f8,0x1fc).get_string_from_ascii()=="VDX1" and data.slice(12,16).get_string_from_ascii()=="A2DE":return data
	if data.size()<16777216 or data.size()>67108864 or data.decode_u16(0x15c)!=0xcf56:
		return PackedByteArray()
	if data.slice(12,16).get_string_from_ascii()!="A2DC": return PackedByteArray()
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(data)
	var digest := hash_ctx.finish().hex_encode()
	if digest==converted_sha: return converted
	var result:Dictionary = RomVersions.to_usa(data)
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
	wait_time=0.0
	game_mode=mode
	linked=mode>=3
	party=mode>=2
	seats=(mode-2 if mode>=4 else 2) if linked else (2 if not party and character==2 else 1)
	wide_on=not party and wide
	if not linked and (not room or mode==0) and FileAccess.file_exists(save_path):
		saved = FileAccess.get_file_as_bytes(save_path)
		if saved.size()!=8192:
			_refresh("The save file is damaged. The original and backup have been kept.")
			return
	game=ClassDB.instantiate(&"VDConsole")
	var hero := character + (16 if powers else 0)
	var launched:bool=game.boot(data,saved)
	if launched:
		if linked: launched=game.local_game(data,int(mode==3),seats)
		elif mode>=0: launched=game.start(slot,hero,mode)
	if launched and wide_on: launched=game.enable_wide(1)
	if not launched:
		_fail()
		return
	peers.resize(seats)
	edge.resize(seats)
	edge.fill(0)
	touches.resize(seats)
	touches.fill(Vector2i(-1,-1))
	packet.resize(seats*6)
	fingers.clear()
	input_now=0
	audio.stream_paused=false
	audio.play()
	playback=audio.get_stream_playback()
	running=true
	paused=false
	tick=0
	elapsed=0
	tap=0
	save_failed=false
	touch=Vector2i(-1,-1)
	state={}
	if not verifying:CoreInput.shared().party=1 if room else seats
	get_viewport().gui_release_focus()
	_layout()

func _save() -> bool:
	if not running or linked or (room and tick==0): return true
	var data: PackedByteArray=game.save_data()
	if data==saved: return true
	if room and game_mode==1 and saved.is_empty() and FileAccess.file_exists(save_path):
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(save_path),ProjectSettings.globalize_path(save_path+".previous"))!=OK:
			save_failed=true
			return false
	save_failed = data.size()!=8192 or not _replace(save_path,data)
	if save_failed: return false
	saved=data
	return true

func _stop(note := "",keep:=true) -> void:
	if running and keep and not _save() and not room:
		_pause(true)
		return
	running=false
	audio.stop()
	playback=null
	if game: game.stop()
	game=null
	texture=null
	wide_texture=null
	peers.clear()
	screens.clear()
	edge.clear()
	touches.clear()
	linked=false
	seats=1
	wide_on=false
	if not verifying:CoreInput.shared().party=1
	fingers.clear()
	if room:_leave_room(note)
	else:_refresh(note)
	queue_redraw()

func _fail() -> void:
	var reason: String=game.last_error() if game else ""
	running=false
	_stop(reason if reason!="" else "Could not start this game.")

func _pause(value: bool,notify:=true) -> void:
	if notify and room:
		room.set_pause(value)
		if not value and not room.pauses.is_empty():return
	paused=value
	edge.fill(0)
	touches.fill(Vector2i(-1,-1))
	elapsed=0
	fingers.clear()
	tap=0
	input_now=0
	touch=Vector2i(-1,-1)
	audio.stream_paused=value
	if value: _save()
	queue_redraw()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		if _save(): get_tree().quit()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if menu.top():menu.top().back()
		elif running:menu.open_menu()
	elif what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and running:
		if verifying:_pause(true)
		else:menu.open_menu()

func _exit_tree() -> void:
	if room:room.close()
	_save()
	if game: game.stop()

func _layout() -> void:
	if not is_inside_tree() or size.x<1 or size.y<1:return
	var safe:=Rect2(Vector2.ZERO,size)
	if mobile and OS.has_feature("mobile"):
		var usable:=DisplayServer.get_display_safe_area()
		var screen:=DisplayServer.screen_get_size()
		if screen.x>0 and screen.y>0 and usable.has_area():
			var factor:=size/Vector2(screen)
			safe=safe.intersection(Rect2(Vector2(usable.position)*factor,Vector2(usable.size)*factor))
	var w:=safe.size.x
	var h:=safe.size.y
	var tall:=h>w
	var side:=minf(w,h)
	var margin:=side*.028
	radius=side*.078
	var show_buttons:=mobile and game_mode<4
	var inset:=radius*4.4 if show_buttons and tall else 0.0
	var bounds:=safe
	bounds.size.y-=inset
	if menu.view.anchor_right>0:menu.view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.view.position=bounds.position
	menu.view.size=bounds.size
	menu.view.arrange()
	# The original view owns all screen positions. The touch overlay consumes
	# those actual rectangles, including the original multiplayer split.
	var layout:=menu.view.place
	views[0]=Rect2(bounds.position+layout.main.position,layout.main.size)
	views[1]=Rect2(bounds.position+layout.sub.position,layout.sub.size)
	screens.clear()
	if linked:
		screens.resize(seats*2)
		screens.fill(Rect2())
		var places:=menu.view.many.places
		if room:
			screens[2*room.seat]=views[0]
			screens[2*room.seat+1]=views[1]
		else:
			if places.size()!=seats:
				places=ConsolesView.plan(bounds.size,seats,0)
			for n in seats:
				for i in 2:
					var r:Rect2=places[n].top if i==0 else places[n].bottom
					screens[2*n+i]=Rect2(bounds.position+r.position,r.size)
	back=Rect2(safe.end.x-margin-1.45*radius,safe.position.y+margin,radius*1.45,radius*1.45)
	pad=safe.position+Vector2(margin+radius*1.7,h-radius*1.96)
	var p:=safe.position+Vector2(w-margin-radius*1.12,h-radius*2.66)
	controls={1:[p,"A"],1024:[p+Vector2(-1.87,0.94)*radius,"X"],
		2:[p+Vector2(-0.10,1.78)*radius,"B"],2048:[p+Vector2(-2.1,-0.89)*radius,"Y"]}
	if show_buttons:
		var spacing:=radius*1.42
		controls[8]=[safe.position+Vector2(w*.5,h-radius*.72),"START"]
		controls[4]=[safe.position+Vector2(w*.5-spacing,h-radius*.72),"SEL"]
		controls[0x7000]=[safe.position+Vector2(w*.5+spacing,h-radius*.72),"MIC"]
		controls[512]=[safe.position+Vector2(margin+radius*.8,radius*1.2),"L"]
		controls[256]=[safe.position+Vector2(w-margin-radius*2.85,radius*1.2),"R"]
	menu.overlay.queue_redraw()

func _hit(point: Vector2) -> int:
	var result := 0
	if linked and game_mode>=4:
		for seat in seats:
			var region:=screens[2*seat+1]
			if region.has_point(point):
				touches[seat]=Vector2i((point-region.position)*Vector2(256,192)/region.size)
				return 0
		if game_mode>=4: return 0
	var d := (point-pad)/radius
	if mobile and d.length()<1.8:
		if absf(d.x)>0.40: result|=16 if d.x>0 else 32
		if absf(d.y)>0.40: result|=128 if d.y>0 else 64
		return result
	if mobile:
		for bit: int in controls:
			if point.distance_to(controls[bit][0])<radius*_button_radius(bit): result|=bit
	if linked:
		for seat in seats:
			var region:=screens[2*seat+1]
			if result==0 and region.has_point(point):
				touches[seat]=Vector2i((point-region.position)*Vector2(256,192)/region.size)
		return result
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
	if first and back.has_point(point):
		menu.open_menu()
		return
	if paused:return
	fingers[id]=point
	if first:tap|=_hit(point)

func _bits() -> int:
	var bits:=tap
	tap=0
	if not verifying:
		if not allow_input:return 0
		var pads:=CoreInput.shared().read_pads()
		bits|=pads[0]
		if not room:
			for seat in range(1,seats):edge[seat]|=pads[seat]|(mic[seat]<<12)
		bits|=mic[0]<<12
		mic.fill(0)
	for p:Vector2 in fingers.values():bits|=_hit(p)
	return bits

func _advance() -> bool:
	if seats==1: return game.step(input_now,touch.x,touch.y)
	edge[0]=input_now
	if not linked: touches[0]=touch
	for seat in seats:
		var offset:=seat*6
		packet.encode_u16(offset,edge[seat])
		packet.encode_s16(offset+2,touches[seat].x)
		packet.encode_s16(offset+4,touches[seat].y)
	edge.fill(0)
	touches.fill(Vector2i(-1,-1))
	return game.pads(packet)

func _present_wide() -> void:
	var pixels:PackedByteArray=game.panorama(clampi(roundi(elapsed/FRAME*1000.0),0,1000))
	if pixels.is_empty(): return
	var img:=Image.create_from_data(342,192,false,Image.FORMAT_RGBA8,pixels)
	if wide_texture:wide_texture.update(img)
	else: wide_texture=ImageTexture.create_from_image(img)
	queue_redraw()

func _process(delta: float) -> void:
	if room:_poll_online(delta)
	if not running or paused: return
	elapsed=minf(elapsed+delta,FRAME*4)
	if elapsed<FRAME:
		if wide_on and texture: _present_wide()
		return
	while elapsed>=FRAME:
		if room:
			if not _online_step():
				wait_time+=delta
				if wait_time>.65:queue_redraw()
				return
			wait_time=0
		else:
			input_now=_bits()
			if not _advance():
				_fail()
				return
		touch=Vector2i(-1,-1)
		var samples: PackedVector2Array=game.sound()
		if playback and playback.can_push_buffer(samples.size()): playback.push_buffer(samples)
		tick+=1
		elapsed-=FRAME
		if tick%15==1:
			if not verifying:audio.volume_linear=CoreOptions.volume()
			state=JSON.parse_string(game.state())
			if verifying and state.get("left",0)==1:
				_stop()
				return
			if not _save():
				_pause(true)
				return
	var img:=Image.create_from_data(256,384,false,Image.FORMAT_RGBA8,game.image())
	if texture: texture.update(img)
	else: texture=ImageTexture.create_from_image(img)
	if wide_on: _present_wide()
	if linked:
		peers[0]=texture
		for seat in range(1,seats):
			if room and seat!=room.seat:continue
			var other:=Image.create_from_data(256,384,false,Image.FORMAT_RGBA8,game.peer_image(seat))
			if peers[seat]: peers[seat].update(other)
			else: peers[seat]=ImageTexture.create_from_image(other)
	queue_redraw()
