class_name ClassicView
extends TextureRect
## The Classic picture drawn from its parts (ClassicDraw): the Smooth and Redrawn looks, and every look when more of the
## level is shown than on the DS. It lies exactly over the DS picture of CoreView, or the UI takes its texture.

const FIRST := 8               # steps with the DS picture after switching on: the core's 3D list starts a little later
const LEVEL := 3               # core/hw/wide.h: WIDE_LEVEL and WIDE_WIDEN, a level with something beside the DS picture
const WIDEN := 2               # the title and the world map have that too
const WIDE_PLAIN := 8          # and no layers this time
const BATCHES := 128           # place of ClassicHead.batch_count: pieces of the 3D picture
const DS := Vector2i(256, 192)
const COUNTERS := [Rect2i(0, 0, 96, 24), Rect2i(160, 0, 96, 24)]   # where the game writes coins and time
const DUEL := [Rect2i(0, 0, 96, 40), Rect2i(160, 0, 96, 40)]       # Mario vs. Luigi: Big Stars, and a face for each try below them
var duel := false

var draws := 0                 # pictures drawn so far, for tests
var whole_dots := false        # nothing moves between the dots of the DS
var fine := 1                  # pixels of the screen for one of the DS, see ClassicDraw.fine
var _draw: ClassicDraw
var _look := -1
var _fit := ClassicFit.new()
var too_slow := false          # the Redrawn look is more than this card can do
var hybrid: HybridView
var _hybrid_this := false
var _blocks := 0               # since it was switched on


func enable_hybrid(rom: PackedByteArray) -> void:
	_hybrid_this = false
	if rom.is_empty():
		if hybrid:
			hybrid.stop()
			hybrid.queue_free()
			hybrid = null
			if _draw: texture = _draw.texture
	elif hybrid == null:
		hybrid = HybridView.new()
		add_child(hybrid)
		hybrid.open(rom)

func hybrid_step(core: RefCounted, lists: Dictionary, block: PackedByteArray, target: Vector2i) -> PackedByteArray:
	if not hybrid: return block
	var next := hybrid.apply(core,lists,block,target)
	_hybrid_this = hybrid.render_target_update_mode != SubViewport.UPDATE_DISABLED
	return next

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # one texel is one pixel of the screen


## The parts of this step, empty when the core sent none (menus of the DS, fades to white): then show the DS picture.
func parts(lists: Dictionary) -> PackedByteArray:
	var block: PackedByteArray = lists.get("classic", PackedByteArray())
	if block.size() < 256:
		_blocks = 0
		return PackedByteArray()
	_blocks += 1
	# After Deluxe the 3D list is there from the first step on
	var complete := _blocks > FIRST or block.decode_u32(12) & LEVEL == LEVEL and block.decode_s32(BATCHES) > 0
	return block if complete and not block.decode_u32(12) & WIDE_PLAIN else PackedByteArray()


## The parts of this step are missing although the level goes on: the last picture may stay for a moment.
static func only_missing(lists: Dictionary) -> bool:
	var block: PackedByteArray = lists.get("classic", PackedByteArray())
	return block.size() < 256 or block.decode_u32(12) & 1 != 0


## True when there is more of the level than the DS picture shows.
static func is_wide(block: PackedByteArray) -> bool:
	return block.size() >= 256 and block.decode_u32(12) & WIDEN != 0


## Only a level has the game's counters at the top. On the map the name of the course stands there.
static func has_counters(block: PackedByteArray) -> bool:
	return block.size() >= 256 and block.decode_u32(12) & LEVEL == LEVEL


## The marks of a step can be read in one drawn picture only, a few later: so it is looked for them in every one.
func _process(_delta: float) -> void:
	if _draw == null or _look != ClassicDraw.Look.REDRAWN or not CoreOptions.classic_fits(): return
	var ms := _fit.read(_draw.rd)
	if ms >= 0.0 and _fit.note(ms, GfxFit.strong_card()): too_slow = true


## to: size in pixels. ds_picture: the finished DS picture, for the Original Pixels look. hide: without the game's counters.
func show_parts(core: Object, block: PackedByteArray, look: int, to: Vector2i, ds_picture := PackedByteArray(), hide := false) -> bool:
	if _draw == null:
		_draw = ClassicDraw.new()
		texture = _draw.texture
	if look != _look:
		_look = look
		_draw.look = look as ClassicDraw.Look
	_draw.hybrid = _hybrid_this
	_draw.hybrid_cells = hybrid.tile_mask if _hybrid_this else PackedInt32Array()
	_draw.hide_counters = hide
	_draw.duel = duel
	_draw.glides = not whole_dots
	if look == ClassicDraw.Look.PIXELS:
		if hide and not ds_picture.is_empty():     # there the sides' way of drawing goes on
			var image := Image.create_from_data(DS.x, DS.y, false, Image.FORMAT_RGBA8, ds_picture)
			for r: Rect2i in DUEL if duel else COUNTERS: image.fill_rect(r, Color(0, 0, 0, 0))
			ds_picture = image.get_data()
		_draw.use_exact(PackedByteArray() if _hybrid_this else ds_picture)
	var watched := look == ClassicDraw.Look.REDRAWN and CoreOptions.classic_fits()
	if watched:
		_draw.net_blocks = _fit.blocks
		_draw.rd.capture_timestamp("vd_net_begin")
	ClassicGuard.begins()
	var took := _draw.take(block, core)
	if watched: _draw.rd.capture_timestamp("vd_net_end")
	if not took: return false
	_draw.fine = 1 if _hybrid_this else fine
	_draw.draw(1.0, to)
	if _hybrid_this:
		hybrid.attach_base(_draw.texture,_draw.under)
		texture = hybrid.get_texture()
	else: texture = _draw.texture
	draws += 1
	return true


## Logical pixels left of the DS picture's corner in the picture drawn last.
func ds_left(wide: float) -> float: return _draw._origin(wide, 1.0) if _draw and wide > DS.x else 0.0


## The look was switched off: the DS picture stays for the first steps next time.
func rest() -> void:
	ClassicGuard.ends()
	_blocks = 0
	_fit.rest()


func _exit_tree() -> void:
	ClassicGuard.ends()
	if _draw:
		texture = null
		_draw.free_all()
		_draw = null
