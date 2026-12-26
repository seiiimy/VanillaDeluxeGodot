extends Node
## Local opt-in release verification. Explicit failures work even when Godot
## removes assertions from a release template. Normal game files are untouched.
const OUTPUT := "user://vd-checks/result.json"
const FIRST_VIDEO := "d1a7f2e787628ec5013b3977201ed5865185008aafabd4f635ac7b97d0f2ff8f"
const COUNTS := [9,10,10,11,11,12,11,12]
var report := {"status":"running","checks":[],"courses":[],"failures":[]}
var start_ms := 0

func flush() -> void:
	report["elapsed_ms"]=Time.get_ticks_msec()-start_ms
	var f:=FileAccess.open(OUTPUT+".part",FileAccess.WRITE)
	if not f:
		printerr("Cannot record verification result")
		get_tree().quit(2)
		return
	f.store_string(JSON.stringify(report,"\t")+"\n")
	f.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(OUTPUT+".part"),ProjectSettings.globalize_path(OUTPUT))!=OK:
		printerr("Cannot commit verification result")
		get_tree().quit(2)

func check(value:bool,label:String) -> bool:
	if value:
		report.checks.append(label)
	else:
		report.failures.append(label)
		printerr("VD CHECK FAILED ",label)
	flush()
	return value

func finish() -> void:
	var ok:bool=report.failures.is_empty() and report.courses.size()==86
	report.status="pass" if ok else "fail"
	flush()
	print("VD104 CHECK ",report.status," ",report.courses.size()," openings ",report.failures.size()," failures")
	get_tree().quit(0 if ok else 1)

func sha(data:PackedByteArray) -> String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish().hex_encode()

func controls(i:int) -> int:
	var a:bool=(i>=130 and i<=140) or (i>=200 and i<=211) or (i>=365 and i<=385) or (i>=700 and i<=727)
	return (1 if a else 0) | (16 if i>=300 else 0)

# A new cartridge already has three identical empty slots. Mark all three
# with different scores in the private test file before testing a reset.
func slot_fixture(data:PackedByteArray) -> PackedByteArray:
	var chip:=data.duplicate()
	for half in [0,4096]:
		for slot in 3:
			var start:int=half+256+slot*640
			chip.encode_u32(start+10+4,1)
			chip.encode_u32(start+10+20,(slot+1)*1000)
			var sum16:=0
			for i in range(start+2,start+10): sum16+=chip[i]
			for i in range(start+10,start+594):
				sum16=(((sum16<<1)|(sum16>>15))^chip[i])&65535
			chip.encode_u16(start,sum16)
	return chip

func player_check(scene,rom:String) -> bool:
	if not check(ClassDB.class_exists(&"VDConsole"),"native extension"): return false
	var source:=FileAccess.get_file_as_bytes(rom)
	if not check(scene._valid(source) and not scene._valid(PackedByteArray([0])),"cartridge check"): return false
	for f in [scene.save_path,scene.save_path+".bak",scene.cartridge_path]:
		if not f.begins_with("user://vd-checks/"): return false
		if FileAccess.file_exists(f):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(f))!=OK: return false
	scene._select(rom)
	if not check(scene.active_file==scene.cartridge_path and not scene.play.disabled,"local import"): return false
	source.clear()
	scene.mobile=true
	await get_tree().process_frame
	var screen:Vector2=scene.size
	for orientation in [Vector2(1152,2048),Vector2(1152,648)]:
		scene.size=orientation
		scene._fit_menu()
		await get_tree().process_frame
		var bounds:Rect2=scene.menu.get_global_rect()
		var targets:bool=scene.play.get_global_rect().size.y>=60
		var fits:bool=Rect2(Vector2.ZERO,orientation).encloses(bounds)
		var centered:bool=bounds.get_center().distance_to(orientation/2)<=2
		check(targets and fits and centered,"menu size "+str(int(orientation.y)))
	scene.size=screen
	scene._layout()
	scene._start(1)
	if not check(scene.running,"fresh campaign"): return false
	scene._layout()
	scene._pointer(1,scene.pad+Vector2(scene.radius,0),true,true)
	scene._pointer(2,scene.controls[1024][0],true,true)
	scene._pointer(3,scene.controls[1][0],true,true)
	check(scene._bits()==1041,"simultaneous direction run jump")
	for index in [1,2,3]: scene._pointer(index,Vector2.ZERO,false,false)
	check(scene._bits()==0,"release all fingers")
	for swapped in [false,true]:
		if swapped: scene._pointer(6,scene.change.get_center(),true,true)
		scene._pointer(5,scene.views[1].get_center(),true,true)
		check(scene.swapped==swapped and scene.touch.distance_to(Vector2i(128,96))<=2,"stylus swapped "+str(swapped))
		scene._pointer(5,Vector2.ZERO,false,false)
	scene._pointer(6,scene.change.get_center(),true,true)
	scene._pause(true)
	scene._process(0.3)
	check(scene.tick==0,"no steps on pause")
	scene._pause(false)
	var count:=0
	var peak:=0.0
	for i in 800:
		scene.tap|=controls(i)
		scene._process(scene.FRAME)
		if not scene.running or scene.tick!=i+1:
			check(false,"step "+str(i+1))
			return false
		var sound:PackedVector2Array=scene.game.sound()
		count+=sound.size()
		for stereo in sound:
			peak=maxf(peak,maxf(absf(stereo.x),absf(stereo.y)))
		if i%12==0: await get_tree().process_frame
	var s:Dictionary=JSON.parse_string(scene.game.state())
	var digest:=sha(scene.game.image())
	report["opening"]={"video":digest,"samples":count,"peak":roundi(peak*32768.0),"time":s.time}
	check(scene.texture.get_width()==256 and scene.texture.get_height()==384 and digest==FIRST_VIDEO,"both screens and texture")
	check(count==437503 and roundi(peak*32768.0)==26493,"audio samples and peak")
	check(s.kind==3 and s.players.size()==1 and s.players[0].x==1212400 and s.time==1624416,"movement and jump")
	scene._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	check(scene.paused and scene._save(),"background pause and save")
	var saved:PackedByteArray=scene.game.save_data()
	check(saved.size()==8192 and FileAccess.get_file_as_bytes(scene.save_path)==saved,"save bytes")
	scene._stop()
	if not check(not scene.running and scene.menu.visible,"return to menu"): return false
	scene.character.select(1)
	scene.powers.button_pressed=true
	scene._start(0)
	if not check(scene.running and scene.game.save_data()==saved,"resume from disk"): return false
	for i in 120:
		scene._process(scene.FRAME)
		if i%12==0: await get_tree().process_frame
	s=JSON.parse_string(scene.game.state())
	check(s.kind==9 and s.character==1,"Luigi on map with Deluxe selected")
	scene._stop()
	var marked:=slot_fixture(saved)
	if not scene._replace(scene.save_path,marked): return false
	for slot in [1,2,0]:
		var before:=FileAccess.get_file_as_bytes(scene.save_path)
		scene.slot.select(slot)
		scene._start(1)
		if not check(scene.running,"start slot "+str(slot+1)): return false
		for i in 120:
			scene._process(scene.FRAME)
			if i%12==0: await get_tree().process_frame
		scene._stop()
		var after:=FileAccess.get_file_as_bytes(scene.save_path)
		var isolated:bool=after.size()==8192 and after!=before
		for half in [0,4096]:
			for j in 3:
				var pos:int=half+256+j*640
				var expected:PackedByteArray=saved if slot==j else before
				isolated=isolated and after.slice(pos,pos+594)==expected.slice(pos,pos+594)
		check(isolated,"reset only slot "+str(slot+1))
		check(FileAccess.file_exists(scene.save_path+".bak") and FileAccess.get_file_as_bytes(scene.save_path+".bak").size()==8192,"backup slot "+str(slot+1))
	var good:=FileAccess.get_file_as_bytes(scene.save_path)
	var short_save:=FileAccess.open(scene.save_path,FileAccess.WRITE)
	short_save.store_8(0)
	short_save.close()
	scene._start(0)
	check(not scene.running and FileAccess.get_file_as_bytes(scene.save_path).size()==1,"refuse truncated save without overwrite")
	if not scene._replace(scene.save_path,good): return false
	scene._start(2)
	if not check(scene.running,"minigame entry"): return false
	for i in 180:
		scene._process(scene.FRAME)
		if i%12==0: await get_tree().process_frame
	s=JSON.parse_string(scene.game.state())
	check(s.kind==385,"minigame menu")
	scene._stop()
	return await local_check(scene)

# Same scripted match and independent touch trajectories as local_test.py.
# The app tests run the full graphics path and allocate real Godot textures.
func mini_touch(i:int,seat:int) -> Vector2i:
	var off:=Vector2i(-1,-1)
	if i<=400:
		if i%48>=6: return off
		var points:=[Vector2i(128,96),Vector2i(128,160),Vector2i(128,120),off,
			Vector2i(128,60),Vector2i(200,100),Vector2i(60,100),Vector2i(180,160)]
		return points[(floori(i/48.0)+seat)%8]
	if i<=541:
		if seat==0 and i>=461 and (i-461)%40<5: return Vector2i(126,142)
	elif i<=762:
		if (i>=642 and i<648) or (i>=692 and i<698): return Vector2i(40,24)
		if i>=762: return Vector2i(112,48)
	elif i<=973:
		if i>=893 and (i-893)%40<5: return Vector2i(105,168)
	elif i%12<5:
		return Vector2i(10+(i+seat*79)%231,10+(i+37*seat)%173)
	return off

func local_check(scene) -> bool:
	scene.powers.button_pressed=false
	scene.character.select(2)
	scene.wide.button_pressed=true
	scene._start(1)
	if not check(scene.running and scene.seats==2 and not scene.linked,"campaign co-op"): return false
	var pair:Array[int]=[3,9]
	var single:Array[int]=[9]
	check(scene._seat(single,9)==1 and scene._seat(pair,3)==0 and scene._seat(pair,9)==1,"controller assignment")
	for i in 800:
		scene.tap=controls(i)
		scene.edge[1]=(16 if i>=330 else 0)|(1 if i>=470 and i<=495 else 0)
		scene._process(scene.FRAME)
		if not scene.running: return false
		if i%12==0: await get_tree().process_frame
	var s:Dictionary=JSON.parse_string(scene.game.state())
	check(s.kind==3 and s.players.size()==2 and s.players[0].x==1212400 and s.players[1].x==1146864 and s.players[1].character==1,"two independent players")
	var wide:=sha(scene.game.panorama(1000))
	report["wide"]=wide
	check(scene.wide_texture!=null and scene.wide_texture.get_width()==342 and wide=="68f1f675d2906873033769fdafdf27fd31d2c96b9a7c520694af283c6d2bb750","widescreen composition")
	scene._stop()
	var previous:=FileAccess.get_file_as_bytes(scene.save_path)
	scene.wide.button_pressed=false
	scene.character.select(0)
	scene._start(3)
	if not check(scene.running and scene.linked and scene.seats==2,"local versus"): return false
	var kind:=0
	var since:=0
	for i in 1140:
		if kind==5 and since>60 and since<300:
			if since%30<4:
				scene.tap=[32,128,32,128,32,32,32,0][floori((since-60)/30.0)]
				scene.edge[1]=scene.tap
		elif since>60 and since%40<4: scene.tap=1
		if kind==3:
			scene.tap=16
			scene.edge[1]=32
		scene._process(scene.FRAME)
		if not scene.running: return false
		s=JSON.parse_string(scene.game.state())
		since+=1
		if kind!=s.kind:
			kind=int(s.kind)
			since=0
		if i%8==0: await get_tree().process_frame
	var second:Dictionary=JSON.parse_string(scene.game.peer_state(1))
	check(kind==3 and second.kind==3 and scene.peers[1]!=null and sha(scene.game.image())!=sha(scene.game.peer_image(1)),"two distinct match views")
	scene._stop()
	report["party"]={}
	for count in [2,3,4]:
		scene._start(count+2)
		if not scene.running or not scene.linked or scene.seats!=count: return false
		var mapped:=true
		for seat in count:
			var pt:Vector2=scene.screens[2*seat+1].get_center()
			scene._pointer(20+seat,pt,true,true)
			scene._pointer(20+seat,pt,false,false)
			mapped=mapped and scene.touches[seat].distance_to(Vector2i(128,96))<=2
		check(mapped,"stylus routing "+str(count))
		for i in 1124:
			for seat in count: scene.touches[seat]=mini_touch(i,seat)
			scene._process(scene.FRAME)
			if not scene.running: return false
			if i%8==0: await get_tree().process_frame
		var frames:=[]
		var synced:=true
		for seat in count:
			synced=synced and scene.game.exchanged(seat) and scene.peers[seat]!=null
			var digest:=sha(scene.game.peer_image(seat))
			if not frames.has(digest): frames.append(digest)
		report.party[str(count)]=frames
		check(synced and frames.size()==count,"minigame exchange and views "+str(count))
		scene._stop()
	return check(previous.size()==8192 and previous==FileAccess.get_file_as_bytes(scene.save_path),"linked play preserves campaign")

func run(scene,rom:String) -> void:
	start_ms=Time.get_ticks_msec()
	report["platform"]=OS.get_name()
	report["arch"]=Engine.get_architecture_name()
	report["version"]=ProjectSettings.get_setting("application/config/version")
	report["engine"]=Engine.get_version_info().string
	flush()
	var ok:bool=await player_check(scene,rom)
	if not ok:
		check(false,"player sequence interrupted")
		finish()
		return
	var table:Array=JSON.parse_string(FileAccess.get_file_as_string("res://windows-courses.json"))
	if not check(table.size()==86,"all courses present"):
		finish()
		return
	var cart:=FileAccess.get_file_as_bytes(rom)
	var game:RefCounted=ClassDB.instantiate(&"VDConsole")
	var n:=0
	for w in 8:
		for j in COUNTS[w]:
			var expected:Dictionary=table[n]
			n+=1
			if expected.world!=w+1 or expected.index!=j or not game.boot(cart,PackedByteArray()) or not game.start(0,0,1) or not game.check_course(w,j):
				check(false,"load course %d-%d " % [w+1,j]+game.last_error())
				game.stop()
				finish()
				return
			var samples:=0
			for i in 760:
				if not game.step(controls(i),-1,-1):
					check(false,"course %d-%d frame %d " % [w+1,j,i]+game.last_error())
					game.stop()
					finish()
					return
				samples+=game.sound().size()
				if i%24==0: await get_tree().process_frame
			var state:Dictionary=JSON.parse_string(game.state())
			var video:=sha(game.image())
			var match_state:bool=state.kind==3 and state.players.size()==1 and state.players[0].x==expected.x and state.players[0].y==expected.y and state.time==expected.time and state.turn==expected.turn
			var passed:bool=match_state and video==expected.video and samples==expected.samples
			report.courses.append({"world":w+1,"index":j,"video":video,"samples":samples,"pass":passed,"state":state if not passed else null})
			if not passed: check(false,"course %d-%d parity" % [w+1,j])
			game.stop()
			flush()
			await get_tree().process_frame
		print("VD104 CHECK world ",w+1," complete ",n)
	finish()
