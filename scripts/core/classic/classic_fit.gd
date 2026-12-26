class_name ClassicFit
extends RefCounted
## The Redrawn look has a small network draw every block of the picture that changed. Mostly that are a few, but when much changes at once
## hundreds, and on a small graphics card such a step takes longer than a step of the game may. Here its time on the card is watched:
##   1. bursts that take too long are spread over the next steps. The blocks that wait show the Smooth look so long. New parts of a level
##      come in outside of what is seen, so there it cannot be noticed
##   2. only if it is still too slow: the Smooth look, once. Whoever chooses Redrawn again keeps it
## A card with ray tracing never gets to 2: there another program would be the reason.

const STEPS := 60             # looked at together
const SKIP := 60              # after a new place everything is drawn at once
const BURST := 8.0            # ms of the card for one step. A step of the game has 16.7 for everything
const BURSTS := 3             # so many of STEPS are too many
const OFTEN := 20             # at step 2: a third of all steps
const FEW := 32               # blocks at once after step 1

var blocks := ClassicDraw.NET_BLOCKS
var _skip := SKIP
var _seen := 0
var _slow := 0
var _last := 0


## The place changed or the game stood still: what comes now is not usual.
func rest() -> void:
	_skip = SKIP
	_seen = 0
	_slow = 0


## Time of one step in ms. True: the Smooth look is needed.
func note(ms: float, strong: bool) -> bool:
	if _skip > 0:
		_skip -= 1
		return false
	_seen += 1
	if ms > BURST: _slow += 1
	if _seen < STEPS: return false
	var slow := _slow
	_seen = 0
	_slow = 0
	if blocks > FEW:
		if slow >= BURSTS:
			blocks = FEW
			rest()
		return false
	return slow >= OFTEN and not strong


## The time between the two marks that were set around the last finished step, -1 when there is no new one.
func read(rd: RenderingDevice) -> float:
	var from := 0
	for i in rd.get_captured_timestamps_count():
		var name := rd.get_captured_timestamp_name(i)
		if name == "vd_net_begin": from = rd.get_captured_timestamp_gpu_time(i)
		elif name == "vd_net_end" and from > 0 and from != _last:
			_last = from
			return (rd.get_captured_timestamp_gpu_time(i) - from) / 1000000.0
	return -1.0
