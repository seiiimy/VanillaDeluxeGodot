extends MenuOnline
## The release's Play a Friend screen and its original controller keyboard.
const PICKS:=["Co-op · New","Mario vs. Luigi","Minigames · 2","Minigames · 3","Minigames · 4","Co-op · Continue"]
var choice:=0
var count:=-1
var last:=0

func _init(menu:Variant)->void:
	super(menu)

func open()->void:
	page=Page.HOME
	problem=""
	typed=""

func quick()->bool:return false
func working()->bool:return page==Page.ROOM
func by_text()->bool:return false

func _home()->void:
	m._header=UiText.t("online.title")
	for i in 3:
		var b:Array=BUTTONS[i]
		var label:String=PICKS[choice] if i==2 else UiText.t(b[0])
		var on:bool=i==m.sel
		m._p(Rect2(m.M,BAND+i*86,470,76),1,"sel" if on else "",func(d:MenuDraw):
			d.button(label,b[1],Rect2(0,0,470,76),on,.56,b[2]),
			_press.bind(i),m._hover.bind(i)).sig=[i,label,on]
	m._p(Rect2(m.V.x-m.M-640,BAND-4,640,276),2,"pop",m._draw_with.bind(0),Callable(),Callable(),"cross").live=true
	var words:=problem if problem!="" else ("Both players need the same online save." if choice==5 else "Online progress uses a separate save." if choice==0 else "Share the room code to play together.")
	m._p(Rect2(m.V.x-m.M-640,BAND+282,640,68),2,"",func(d:MenuDraw):
		d.plate(Rect2(0,0,640,68))
		_lines(d,words,Vector2(320,34),600,MenuDraw.WHITE2)).sig=words
	m._hints=[["sides","select"],["accept","ok"]]

func _change(_i:int,step:int)->void:
	choice=posmod(choice+step,PICKS.size())
	m._moved()

func _press(i:int)->void:
	match i:
		0:_connect(true,"")
		1:
			page=Page.CODE
			m._go(m.S.ONLINE,0)
		2:_change(i,1)

func _enter_room(text:String)->void:_connect(false,text)

func _connect(host:bool,word:String)->void:
	if m.app.view.game:m.app._close_game()
	var backend:Variant=m.app.driver
	backend.room_code=word
	backend.online_mode=choice
	backend.wide=UiSettings.num("picture")==0
	backend.powers=UiSettings.mode()=="deluxe"
	backend._connect_room(host)
	if backend.room:
		page=Page.ROOM
		last=Time.get_ticks_msec()
		count=-1
	else:problem=backend.message
	m._build()

func _room()->void:
	m._header=UiText.t("online.title")
	var room:Variant=m.app.driver.room
	if not room:return
	var code:String=room.display_code() if room.joined else "Connecting…"
	var words:String="%d / %d"%[room.joined,room.count] if room.joined else ""
	m._p(Rect2(m.V.x*.5-360,BAND+40,720,240),2,"",func(d:MenuDraw):
		d.window(Rect2(0,0,720,240))
		d.text(UiText.t("online.code"),Vector2(360,52),.48,MenuDraw.ORANGE,1,1)
		d.text(code,Vector2(360,120),.90,MenuDraw.GOLD,1,1,670)
		d.text(words,Vector2(360,194),.50,MenuDraw.WHITE2,1,1)).sig=[code,words]
	m._hints=[["back","back"]]

func poll()->void:
	if page!=Page.ROOM:return
	var backend:Variant=m.app.driver
	var now:=Time.get_ticks_msec()
	if backend.room:backend._poll_online((now-last)/1000.0)
	last=now
	if not backend.room:
		problem=backend.message
		page=Page.HOME
		m._go(m.S.ONLINE,0)
	elif backend.running:
		page=Page.HOME
		m.app.enter_room()
	elif count!=backend.room.joined:
		count=backend.room.joined
		m._build()

func nav(a:StringName)->void:
	if page==Page.ROOM:return
	if a==&"alt" and page==Page.HOME:return
	super(a)

func back()->void:
	if page==Page.ROOM:
		if m.app.driver.room:m.app.driver._leave_room("")
		page=Page.HOME
		m._go(m.S.ONLINE,0)
	else:super()

func close()->void:
	if page==Page.ROOM and m.app.driver.room:m.app.driver._leave_room("")
