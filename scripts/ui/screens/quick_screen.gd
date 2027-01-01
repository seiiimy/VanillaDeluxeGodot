class_name QuickScreen
extends UiScreen
## Quick play: looks for an open game and joins it. When nobody has one the own game begins, and others can join that. With a code it is
## the running game of a friend, or the own place in it after the program had ended.

const PATIENCE := [8.0, 17.0]     # seconds until the own game begins. One of the two by chance: so two players who press at the same time find each other
const KNOCKS := 14.0              # longer when somebody has a game
const CODE_TIME := 30.0
const FACES := [[0, 0], [1, 0], [0, 1], [0, 2]]

static var stand_in := Callable()     # tests: gives another provider

const RIVAL_TIME := 30.0

var code := ""
var rival := false                # he wants to come as a rival: only into games that let one in
var provider: NetProviderVisit
var until := 0.0
var left := 0                     # whole seconds until then
var words := ""
var more := ""
var _began := false
var _frames := 0
# Automatic uses the campaign preference once the visitor knows the host.
var _credit := -2


static func make(of := "") -> QuickScreen:
	var s := QuickScreen.new()
	s.code = of
	return s


func build() -> void:
	title = UiText.t("menu.quick" if code == "" else "quick.back")
	provider = stand_in.call() if stand_in.is_valid() else NetProviderVisit.new()
	provider.started.connect(_inside)
	provider.failed.connect(_failed)
	if code == "":
		add(UiItem.make("own", UiText.t("quick.own"), Color8(70, 180, 40), own_game))
		add(UiItem.make("rival", UiText.t("quick.rival"), Color8(220, 120, 40), _turn))
	add(UiItem.make("credit", _credit_label(), Color8(40, 120, 220), _cycle_credit))
	add(UiItem.make("cancel", UiText.t("cancel"), Color8(210, 50, 45), back))
	until = PATIENCE.pick_random() if code == "" else CODE_TIME
	left = ceili(until)
	prompts = [["accept", "ok"], ["back", "cancel"]]
	_tell()


func place() -> void:
	WaitScreen.buttons(items, V, y0())


func lively() -> bool: return true


func paint(d: MenuDraw) -> void:
	WaitScreen.board(d, V, y0(), now, words, more, clampi(int(provider.now().get("found", 0)), 0, 3), -1.0)


func _process(delta: float) -> void:
	super(delta)
	if not _began:
		_frames += 1
		if _frames < 4: return                # the page is on the screen before the game program starts
		_began = true
		if provider.link == null:
			provider.link = NetLink.new()
			provider.link.maker = NetLink.start_core.bind(RomCheck.keep_path, provider.link.images)
		provider.seek(code, rival)
		if is_inside_tree(): until += now
		return
	provider.poll()
	if not is_inside_tree() or provider.state != NetProvider.State.WORKING: return
	var v := provider.now()
	if v.get("blocked", false) and now > 6.0: return _stop(UiText.t("quick.blocked"))
	if code != "" and v.get("error", "") != "": return _stop(UiText.t({"full": "quick.full", "version": "online.code.other", "rom": "online.code.rom", "no_way": "quick.no_way", "code": "online.code.wrong"}.get(v.error, "quick.gone")))
	var end := until
	if code == "" and int(v.get("found", 0)) > 0 or v.get("code_found", false): end += KNOCKS
	left = maxi(0, ceili(end - now))
	if now >= end:
		if code != "" or rival: return _stop(UiText.t("quick.norival" if rival else "quick.gone"))
		return own_game()
	_tell()


func _tell() -> void:
	var v := provider.now()
	var n := int(v.get("found", 0))
	if code != "":
		words = UiText.t("quick.code")
		more = UiText.t("quick.code.more")
		return
	if rival:
		words = UiText.t("quick.rival.look") if n == 0 else UiText.t("quick.one") if n == 1 else UiText.t("quick.many") % n
		more = UiText.t("quick.rival.more")
		return
	words = UiText.t("quick.look") if n == 0 else UiText.t("quick.one") if n == 1 else UiText.t("quick.many") % n
	more = UiText.t("quick.soon") % left


## As a helper or as a rival: the search begins again.
func _turn() -> void:
	if now < 0.6: return
	rival = not rival
	provider.leave()
	provider.seek("", rival)
	until = now + (RIVAL_TIME if rival else PATIENCE[1])
	item("rival").label = UiText.t("quick.helper" if rival else "quick.rival")
	place()
	_tell()


func _credit_label() -> String:
	if _credit == -2: return UiText.t("quick.credit.auto")
	if _credit == StoryProgress.OFF: return UiText.t("quick.credit.off")
	return UiText.t("online.credit") + " " + str(_credit + 1)


func _cycle_credit() -> void:
	_credit = -2 if _credit == 2 else _credit + 1
	item("credit").label = _credit_label()
	place()


func _inside() -> void:
	app.start_online(provider, "coop", _credit)
	app.push(WaitScreen.for_game(app.open_play))


## Nobody there, or he does not want to wait: his own game as he played it last, and everybody may join.
func own_game() -> void:
	if now < 0.6: return                      # the press that opened this page
	_put_away()
	app.open_play.once = OpenPlay.ANYONE
	var mode := UiSettings.mode() if UiSettings.mode() != "" else "vanilla"
	if mode == NativeCampaign.MODE and not CampaignPack.staged(): mode = "vanilla"
	var prefix := "newer_" if mode == NativeCampaign.MODE else ""
	var who := UiSettings.num(prefix + "who")
	app.start_file(mode, UiSettings.num(prefix + "file"), who if who < 2 else 0)
	app.open_play.tell(UiText.t("quick.host"))


func _failed(message: String) -> void:
	_put_away()
	app.pop()
	app.push(AskScreen.nostart(message) if AskScreen.is_blocked(message) else AskScreen.tell(message))


func _stop(message: String) -> void:
	UiSound.play("no")
	_put_away()
	app.pop()
	app.push(AskScreen.tell(message))


func _put_away() -> void:
	provider.leave()
	if provider.link: provider.link.close()


func back() -> void:
	if now < 0.3: return
	UiSound.play("back")
	_put_away()
	app.pop()


func _exit_tree() -> void:
	if provider and provider.state == NetProvider.State.WORKING: _put_away()
