class_name HdWipe
extends CanvasLayer
## The black mask that opens and closes a level (a hole in the shape of Mario, Bowser, a star ..). The game draws it with 3D
## pieces, here it lies on the finished picture: before water and lava, too, and really black in every style.

var _item: RID
var _points := []            # per step (now, last): PackedVector2Array in DS pixels, y down
var _colours := PackedColorArray()
var _uvs := PackedVector2Array()
var _index := PackedInt32Array()
var _picture: Texture2D
var _repeat := RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_DISABLED
var _closed := false          # all black: then the game draws no mask
var _shut := false            # all black, and so it was a step ago. The falling waves become rising ones there, and between the two the place one comes to flashed up
var _light := Vector2.ZERO    # how dark (-1) or white (1) the game makes its whole picture: now, one step ago


## Through a pipe that goes down or up a curtain of waves falls or rises. It is only as wide as the DS screen, and hung in the middle of the
## wide picture, behind the nearest clouds (report of 29 Dec).
const WAVES := [8, 9]
static var waves := false


## Among all pieces of the game only this one belongs to no object and is many screens wide.
static func is_wipe(b: PackedInt32Array, o: int, boxes: PackedFloat32Array) -> bool:
	var i := o / HdFeed.Batch.SIZE * 8
	return b[o + HdFeed.Batch.OBJECT_KIND] == 0 and b[o + HdFeed.Batch.OBJECT] == 0 and b[o + HdFeed.Batch.KIND] == HdPieces.Kind.SOFT and boxes[i + 3] - boxes[i + 1] > (200.0 if waves else 1500.0)


func _init() -> void:
	layer = -1   # over HdLight's finish, below counters and menus
	visibility_changed.connect(_follow)


## What is drawn without a node does not hide with its layer: the closed mask of a level would lie over the world map.
func _follow() -> void:
	if _item.is_valid(): RenderingServer.canvas_item_set_visible(_item, visible)


func clear() -> void:
	_points.clear()
	_closed = false
	_shut = false


## Once per step, before the pieces: w_wipe = active, closing, mode, shape, character, level (4096: closed) ..
func begin(feed: HdFeed) -> void:
	clear()
	var w: PackedInt32Array = feed.lists.get("w_wipe", PackedInt32Array())
	_closed = w.size() > 5 and w[0] != 0 and w[5] >= 4096
	_shut = _closed and w.size() > 6 and w[6] >= 4096
	waves = w.size() > 5 and w[0] != 0 and w[2] == 2 and w[3] in WAVES


## Once per step, in levels and on the map: the game goes dark by itself when the player chooses another world or leaves.
func look(feed: HdFeed) -> void:
	var w: PackedInt32Array = feed.lists.get("w_wipe", PackedInt32Array())
	var now := 0.0
	if w.size() > 9: now = w[9] / 16.0 if w[0] == 0 or w[2] != 0 or w[9] <= -16 else -clampf(w[5] / 4096.0, 0.0, 1.0)      # mode 0: no mask, it turns the light down
	_light = Vector2(now, _light.x)


func take(feed: HdFeed, b: PackedInt32Array, o: int, picture: Texture2D) -> void:
	var l := feed.lists
	var n := b[o + HdFeed.Batch.VERTICES]
	var place := b[o + HdFeed.Batch.PLACE]
	var look := b[o + HdFeed.Batch.LOOK]
	var now := PackedVector2Array()
	var last := PackedVector2Array()
	_colours.clear()
	_uvs.clear()
	_index.clear()
	var a := feed.piece_offset(false)
	var z := feed.piece_offset(true)
	for i in n:
		var p := place + i * 12
		now.append(Vector2(l.d3_place.decode_float(p) + a.x - feed.camera.x, -(l.d3_place.decode_float(p + 4) + a.y) - feed.camera.y))
		var q := look + i * 24
		_colours.append(Color(0, 0, 0, l.d3_look.decode_u8(q + 3) / 255.0))
		_uvs.append(Vector2(l.d3_look.decode_float(q + 4), l.d3_look.decode_float(q + 8)))
		last.append(Vector2(l.d3_look.decode_float(q + 12) + z.x - feed.last_camera.x, -(l.d3_look.decode_float(q + 16) + z.y) - feed.last_camera.y))
	for i in b[o + HdFeed.Batch.INDICES]: _index.append(l.d3_index.decode_u16(b[o + HdFeed.Batch.INDEX] + i * 2))
	_picture = picture
	_repeat = [RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_DISABLED, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_MIRROR][clampi(b[o + HdFeed.Batch.WRAP_S], 0, 2)]
	_points = [now, last]
	if waves: _go_on_sideways()


## The same waves once more on both sides, the other way round, so that they go on where they end.
func _go_on_sideways() -> void:
	var n := _colours.size(); var corners := _index.duplicate(); var colours := _colours.duplicate(); var uvs := _uvs.duplicate()
	for side in 2:
		for list: PackedVector2Array in _points:
			var end: float = list[0].x
			for i in n: end = maxf(end, list[i].x) if side else minf(end, list[i].x)
			for i in n: list.append(Vector2(end * 2.0 - list[i].x, list[i].y))
		_colours.append_array(colours)
		_uvs.append_array(uvs)
		for i in corners: _index.append(i + n * (side + 1))


func show_moment(feed: HdFeed, t: float, window: Vector2) -> void:
	_draw_mask(feed, t, window)
	var light := lerpf(_light.y, _light.x, t)
	if light != 0.0: RenderingServer.canvas_item_add_rect(_item, Rect2(Vector2.ZERO, window), Color(Color.BLACK if light < 0.0 else Color.WHITE, absf(light)))


func _draw_mask(feed: HdFeed, t: float, window: Vector2) -> void:
	if not _item.is_valid():
		_item = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_item, get_canvas())
		_follow()
	RenderingServer.canvas_item_clear(_item)
	if _points.is_empty() or _index.is_empty() or _shut:
		if _closed: RenderingServer.canvas_item_add_rect(_item, Rect2(Vector2.ZERO, window), Color.BLACK)
		return
	var width := minf(HdCamera.DS.y * window.x / maxf(window.y, 1.0), HdCamera.MAX_WIDTH)
	var left := HdCamera.wide_left(width, feed.last_room.lerp(feed.room, t))
	var zoom := maxf(lerpf(feed.last_zoom, feed.zoom, t), 0.1)      # as in HdCamera: the DS screen shows more or less than its own size
	var out := PackedVector2Array()
	for i in _points[0].size():
		var p: Vector2 = (_points[1][i] as Vector2).lerp(_points[0][i], t) / zoom
		out.append(Vector2((p.x - left) / width * window.x, p.y / HdCamera.DS.y * window.y))
	RenderingServer.canvas_item_set_default_texture_repeat(_item, _repeat)
	RenderingServer.canvas_item_set_default_texture_filter(_item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR)
	RenderingServer.canvas_item_add_triangle_array(_item, _index, out, _colours, _uvs, PackedInt32Array(), PackedFloat32Array(), _picture.get_rid() if _picture else RID())


func _exit_tree() -> void:
	if _item.is_valid(): RenderingServer.free_rid(_item)
	_item = RID()
