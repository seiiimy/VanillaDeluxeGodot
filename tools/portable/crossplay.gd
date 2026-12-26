extends RefCounted
## One game simulation per device. Only the seat's input leaves the device.
const URL := "wss://vanilla-deluxe-rooms.firescribe-share-worker.workers.dev/v1"
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const LEAD := 9
var wire := WebSocketPeer.new()
var code := ""
var seat := -1
var joined := 0
var count := 0
var mode := 0
var wide := false
var powers := false
var ready := false
var problem := ""
var pauses := []
var sent := 0
var incoming := [0,0,0,0]
var frames := {}
var checks := {}
var stale := 0.0
var requesting_pause := false

func open(host:bool, invite:String, choice:int, widescreen:bool, deluxe:bool) -> void:
	code=invite.strip_edges().replace(" ","").replace("-","").to_upper()
	if host and code=="":
		code=""
		for byte in Crypto.new().generate_random_bytes(10):
			code+=ALPHABET[byte%32]
	if code.length()!=10:
		problem="Enter the 10-character room code."
		return
	for c in code:
		if not ALPHABET.contains(c):
			problem="Check your room code."
			return
	wire.handshake_headers=PackedStringArray(["X-Vanilla-Room: "+code])
	wire.inbound_buffer_size=65536
	wire.outbound_buffer_size=65536
	wire.heartbeat_interval=5.0
	var url:=URL+"?host=%d&mode=%d&wide=%d&powers=%d" % [int(host),choice,int(widescreen),int(deluxe)]
	if wire.connect_to_url(url)!=OK: problem="Could not connect. Check your network."

func display_code() -> String:
	return code.left(5)+"-"+code.right(5)

func close() -> void:
	if wire.get_ready_state()!=WebSocketPeer.STATE_CLOSED: wire.close(1000,"Leaving")
	wire.poll()

func poll(dt:float) -> void:
	if problem!="":return
	wire.poll()
	stale+=dt
	if wire.get_ready_state()==WebSocketPeer.STATE_CLOSED:
		problem=wire.get_close_reason()
		if problem=="": problem="Connection lost. Start a new room."
		return
	if wire.get_ready_state()!=WebSocketPeer.STATE_OPEN and stale>15:
		problem="Room connection timed out."
		return
	while wire.get_available_packet_count()>0:
		var data:=wire.get_packet()
		stale=0
		if wire.was_string_packet():
			var value=JSON.parse_string(data.get_string_from_utf8())
			if not value is Dictionary: problem="Invalid room response."
			elif value.has("error"): problem=str(value.error)
			elif value.has("paused"):
				pauses=value.paused.map(func(i): return int(i))
				requesting_pause=pauses.has(seat)
			elif value.has("seat") and not ready:
				seat=int(value.seat)
				count=int(value.count)
				mode=int(value.mode)
				joined=int(value.joined)
				wide=bool(value.wide)
				powers=bool(value.powers)
				ready=bool(value.started)
				if count<2 or count>4 or seat<0 or seat>=count or not mode in [0,1,3,4,5,6] or count!=maxi(2,mode-2):
					problem="Unsupported room configuration."
			else: problem="Unexpected room response."
		elif ready and data.size()==15:
			var source:=int(data[0])
			if source<0 or source>=count or source==seat: problem="Invalid seat."
			else: _queue(source,data.slice(1))
		else: problem="Incompatible Crossplay version."
		if problem!="": return
	if ready and pauses.is_empty() and stale>25: problem="A player stopped responding."

func set_pause(on:bool) -> void:
	if wire.get_ready_state()==WebSocketPeer.STATE_OPEN and requesting_pause!=on:
		requesting_pause=on
		if wire.send_text("pause" if on else "resume")!=OK: problem="Lost room connection."

func _queue(source:int, data:PackedByteArray) -> void:
	var frame:=data.decode_u32(0)
	if frame!=incoming[source] or frames.size()>72:
		problem="Players fell out of sync."
		return
	incoming[source]+=1
	if not frames.has(frame): frames[frame]={}
	frames[frame][source]=data.slice(4,10)
	if frame%120==0:
		var stamp:=data.decode_u32(10)
		if checks.has(frame) and checks[frame]!=stamp:
			problem="Online saves differ. Start a new room." if frame==0 else "Game states differed. Match stopped."
		checks[frame]=stamp

func send_input(bits:int, point:Vector2i, stamp:int) -> bool:
	var bytes:=PackedByteArray()
	bytes.resize(14)
	bytes.encode_u32(0,sent)
	bytes.encode_u16(4,bits&0x7fff)
	bytes.encode_s16(6,clampi(point.x,-1,255))
	bytes.encode_s16(8,clampi(point.y,-1,191))
	if sent%120==0: bytes.encode_u32(10,stamp)
	if wire.send(bytes)!=OK:
		problem="Network send failed."
		return false
	_queue(seat,bytes)
	sent+=1
	return true

func complete(tick:int) -> bool:
	return frames.has(tick) and frames[tick].size()==count

func take(tick:int) -> PackedByteArray:
	var packet:=PackedByteArray()
	for i in count: packet.append_array(frames[tick][i])
	frames.erase(tick)
	checks.erase(tick)
	return packet
