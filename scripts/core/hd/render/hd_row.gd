class_name HdRow
## Several players walk in the same plane. While two of them overlap, each gets a thin layer of depth of his own, so that their heads do
## not cut into each other (shaders/hd_row.gdshaderinc). Player 1 is in front. Nobody comes farther to the front than his nose does alone.

const MODEL := 12            # numbers per row of d3_model
const NEAR := Vector2(34, 44)     # closer than this they can touch in the picture: two caps, or one on the head of the other
const LAYER := 1.7
const FIRST := 3.4           # the layers lie around the middle of a figure, before the soft shadows on the ground


## Players on the far side of a net are one thin layer right behind its wire. Moved back as they are, half of them still came through it, and farther
## back is the wall (3-Castle, report of 30 Dec)
const WIRE := -9.3            # hd_props.gd lays it at -7

static func behind(feed: HdFeed) -> Dictionary:
	var out := {}
	for i in range(0, feed.objects.size() - HdFeed.Obj.SIZE + 1, HdFeed.Obj.SIZE):
		if feed.objects[i + HdFeed.Obj.KIND] != HdFeed.PLAYER or HdFeed.behind_nets(feed.objects.slice(i, i + HdFeed.Obj.SIZE), feed.net_at).is_empty(): continue
		var stands := HdStage.FRONT + HdFeed.depth(feed.objects[i + HdFeed.Obj.Z] / 4096.0)
		out[feed.objects[i + HdFeed.Obj.ID]] = Vector4(1.0, stands, WIRE - stands, 0.0)
	return out


## object -> what the shaders need, only of players who overlap or are behind a net.
static func of(feed: HdFeed) -> Dictionary:
	var out := behind(feed)
	var who: PackedInt32Array = feed.lists.get("coop_who", PackedInt32Array())
	if who.size() < 8: return out
	var m: PackedInt32Array = feed.lists.get("d3_model", PackedInt32Array())
	var f: PackedFloat32Array = feed.lists.get("d3_model_f", PackedFloat32Array())
	var number := {}
	for i in range(0, who.size() - 3, 4): number[who[i]] = who[i + 1]
	var at := {}
	for i in m.size() / MODEL:
		var id := m[i * MODEL + 2]
		if number.has(id) and not at.has(id): at[id] = Vector3(f[i * 24 + 9], f[i * 24 + 10], f[i * 24 + 11])
	for a: int in at:
		for b: int in at:
			var d: Vector3 = (at[a] - at[b]).abs()
			if a != b and d.x < NEAR.x and d.y < NEAR.y and not (out.has(a) and out[a].z < -FIRST * 2.0):
				# in a pipe he stays there: pulled to the place of the others all of them were seen in front of it (report of 1 Jan 2027)
				out[a] = Vector4(1.0, middle(feed, at[a].z) + (feed.inside[a] as Vector3).z if feed.inside.has(a) else middle(feed, at[a].z), FIRST - number[a] * LAYER, 0.0)
				break
	return out


## Where the middle of a figure lies in the scene (all of them stand on the stage) after large distances in depth were pressed together, see HdFeed.depth and players.gd
static func middle(feed: HdFeed, z: float) -> float:
	var d := z + feed.piece_offset(false).z
	return HdStage.FRONT + 5.0 + (-1.0 if d < 0.0 else 1.0) * 7.0 * (1.0 - exp(-absf(d) / 110.0))
