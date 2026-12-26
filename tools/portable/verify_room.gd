extends Node
## Opt-in isolated integration test. Never reads user saves or joins by default.
func finish(ok:bool, result:Dictionary)->void:
	var f:=FileAccess.open("user://vd-checks/room-result.json",FileAccess.WRITE)
	if f:f.store_string(JSON.stringify(result));f.close()
	print("VDLINK RESULT ",JSON.stringify(result))
	get_tree().quit(0 if ok else 1)

func run(scene,rom:String,spec:String) -> void:
	var args:=spec.split(" ")
	var index:=int(args[0])
	var host:=args.size()==1
	var deadline:=Time.get_ticks_msec()+275000
	var result:={"platform":OS.get_name(),"mode":index,"ok":false,"hashes":[]}

	scene.verifying=true
	scene.set_process(false)
	scene.set_process_input(false)
	scene.active_file=rom
	scene.audio.volume_db=-100
	scene.online_mode=index
	if not host:scene.room_code=args[1]
	scene._connect_room(host)
	var announced:=false
	var last:=-1
	var paused_once:=false
	var saw_pause:=false
	var release_at:=0
	var sent_end:=false
	while Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
		if not scene.room:break
		if not announced and scene.room.seat>=0:
			announced=true
			print("VDLINK JOIN ",scene.room.code," ",scene.room.seat)
			var c:=FileAccess.open("user://vd-checks/room.txt",FileAccess.WRITE)
			if c:c.store_string(scene.room.code);c.close()
		if scene.running:
			var t:int=scene.tick
			var id:int=scene.room.seat
			if t>=160 and host and not paused_once:
				paused_once=true
				scene._pause(true)
				release_at=Time.get_ticks_msec()+600
			if scene.paused:
				saw_pause=true
				if host and release_at>0 and Time.get_ticks_msec()>release_at:
					scene._pause(false)
					release_at=0
			if t>=480:
				if not sent_end:
					result["seat"]=id
					result["players"]=scene.seats
					result["pause"]=saw_pause
					result["ticks"]=t
					result["ok"]=saw_pause and t==480 and scene.seats==scene.room.count
					result["save"]=scene.game.save_data().hex_encode().sha256_text() if not scene.linked else ""
					print("VDLINK DONE ",id)
					sent_end=true
					deadline=Time.get_ticks_msec()+1500
				scene.room.wire.poll()
				continue
			if last!=t and scene.room.sent==t+scene.room.LEAD:
				last=t
				scene.tap=(16 if id%2==0 else 32) if t>195 else 0
				if t%70<12:scene.tap|=1
				if scene.linked and t%45<9:scene.touches[id]=Vector2i((42+t+id*33)%255,70+id*19)
				if t>0 and t%120==0:
					print("VDLINK tick ", t)
					var snap:String=scene.game.state()
					if scene.linked:
						for j in scene.seats:snap+=scene.game.peer_state(j)
					result.hashes.append(snap.sha256_text())
			if t==479:
				var final_state:String=scene.game.state()+scene.game.image().hex_encode().sha256_text()
				if scene.linked:
					for j in scene.seats:final_state+=scene.game.peer_image(j).hex_encode().sha256_text()
				if result.hashes.size()==3:result.hashes.append(final_state.sha256_text())
		scene.elapsed=0
		scene._process(scene.FRAME)
		if scene.running and scene.tick%30==0:await get_tree().create_timer(.005).timeout
	if not sent_end:result["reason"]=scene.message
	if scene.running:scene._stop()
	finish(result.ok,result)
