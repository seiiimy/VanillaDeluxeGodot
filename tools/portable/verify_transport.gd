extends Node
## Opt-in game-free smoke test for isolated CI devices. No game or save is read.
const Session=preload("res://crossplay.gd")
func result(ok:bool,note:String) -> void:
	var f:=FileAccess.open("user://vd-checks/transport-result.txt",FileAccess.WRITE)
	if f:
		f.store_string(note)
		f.close()
	print(note)
	get_tree().quit(0 if ok else 2)

func run(spec:String) -> void:
	var parts:=spec.split(" ")
	if parts.size()!=3 or parts[1].length()!=10 or not parts[2] in ["2","3","4"]:
		result(false,"Invalid probe invocation")
		return
	var count:=int(parts[2])
	var room:=Session.new()
	var host:=parts[0]=="host"
	room.open(host,parts[1],count+2,false,false)
	var start:=Time.get_ticks_msec()
	var tick:=0
	var trace:=PackedByteArray()
	var last:=-1
	while Time.get_ticks_msec()-start<575000:
		await get_tree().process_frame
		room.poll(1.0/60)
		if room.problem!="":break
		if not room.ready:
			if room.joined!=last:
				last=room.joined
				print("Room seats ready ",last)
			await get_tree().create_timer(.2).timeout
			continue
		if room.sent<tick+Session.LEAD and room.sent<240:
			var n:=room.sent
			room.send_input(1<<room.seat,Vector2i(n,(n+room.seat)%192),n+100)
		if room.complete(tick):
			var packet:=room.take(tick)
			for i in count:
				if packet.decode_u16(i*6)!=(1<<i) or packet.decode_s16(i*6+2)!=tick or packet.decode_s16(i*6+4)!=(tick+i)%192:
					result(false,"Control mismatch")
					return
			trace.append_array(packet)
			tick+=1
			if tick==240:
				var digest:=trace.hex_encode().sha256_text()
				await get_tree().create_timer(1.2).timeout
				room.close()
				result(true,"VD104 LINK PASS %s %d %d %s"%[OS.get_name(),room.seat,count,digest])
				return
	room.close()
	result(false,"VD104 LINK FAILED "+room.problem+" at "+str(tick))
