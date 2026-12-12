extends TestCase
## The lane's test sees what a reviewer's sweep sees (F3 systems Task 6, the alley's second fix round). `test_pack_lane.gd` has five places down the lane's
## middle and does not see a member that shakes on a wall, a swap of two members' spots or a third that never reaches its place. This one plays
## the places the checker's sweep played, the Pack as its data has it and the Pack's own brain with no squad (`no_squad` of `PackStage.rack_walk`), and
## holds the squad to ONE rule: **the squad adds nothing to what its members' own brains do.**
##   - Places, him still, seed 1, 500 frames: the checker's ten `LANE_PLACES`, (-32.5, -17.5), (-32.5, -19.5) and the fuzz's A09 place (-32.4, -23.2).
##   - Him walking, seed 1, 700 frames: from the first, the fifth and the ninth of the ten, south and north (300 frames at a walk, then still).
## Measures, the worst member of a run: the longest press, the longest getting nowhere (PackWatch), turn-backs, the frame the last member arrives
## (within 2.6 m of him or at its spot) and, with him still, the changes of a spot in any 300 frames after the last arrival (PackRun).
## At each place the Pack may do no more than: press 15 frames, or the bare brain's and 15 more; get nowhere 30 frames, or the bare brain's and 15 more;
## turn back twice, or the bare brain's and 2 more; arrive no later than 240 frames after the bare brains do (where they arrive); change a spot once after
## the last arrival and twice in any 300 frames of the whole run (him still).
## The table goes to out/pack_lane_sweep.txt.
##
## It is a RATCHET, not a hunt. A place that is still worse than a bound is held at its number in HELD below with its cause: it may not get worse, and
## the day the brain's walking is mended the table empties. Nothing is hidden by a threshold. Two of the held lines are the second fix round's own cost
## (found by its check, taking each change out): ruled to stand on Nov 30, since over the check's 283 runs the Pack presses about a third as much as its
## members' own brains with no squad, and a member leaning on a wall end is what the brain's walking task removes.
##   HELD key: "<place> <walking> <measure>" -> the most the Pack may read there now.
##
## THE HELD PLACES (the place, the walking, the measure, its number now, the bare brain's, the cause):
##   (-31.2, -13.0)  him walking north  press    209  bare 162  him standing at the lane's mouth (-32.0, -20.4) after walking its length north: members that come to the
##   (-31.2, -13.0)  him walking north  nowhere  160  bare 132  mouth from the alley press the alley's low wall at the lane's corner and one another there. The bare brains do
##                                                             it too, but the Pack did it less before the second fix round (120 and 40): the cause is that round's
##                                                             squad change (two members on their way do not swap), which keeps two of them pressed together here
##   (-31.5, -8.0)   him still          changes  3 (whole run; none after the last arrival) bare 0  three swaps of a spot in 300 frames while the three come in down
##                                                             the lane to him (the members' bearings cross on the way and the places follow; the guard holds only two that are both within 6 m)
##   (-32.5, -7.0)   him walking north  press     21  bare   2  one member, at the lane's corner (-31.0, -20.2) beside him, walks west against the corner for 21 frames on its
##                                                             way to a spot in the lane (21 degrees) while he stands in the mouth; the bare brain walks straight in.
##                                                             The cause is the second fix round's brain change (the flank walk only where a body can walk to the
##                                                             spot: here it falls back to the ordinary walk, which pushes at the corner); before it the press was 2
## The swaps at (-31.5, -8.0) are older (4 before the second fix round). All of them go with the brain's walking task (a foe walks only where a body can
## walk), which also turns this per-place ratchet into a measure over a seeded draw of places, seeds and facings.

const HELD := {
	"(-31.2, -13.0) north press": 209,
	"(-31.2, -13.0) north nowhere": 160,
	"(-32.5, -7.0) north press": 21,
	"(-31.5, -8.0) still changes whole run": 3,
}

const LANE_PLACES: Array[Vector3] = [Vector3(-33.5, 0, -20.5), Vector3(-31.5, 0, -19.0), Vector3(-32.5, 0, -17.0), Vector3(-33.8, 0, -15.0), Vector3(-31.2, 0, -13.0),
	Vector3(-32.5, 0, -11.0), Vector3(-33.5, 0, -9.0), Vector3(-31.5, 0, -8.0), Vector3(-32.5, 0, -7.0), Vector3(-33.0, 0, -6.5)]
const MORE_PLACES: Array[Vector3] = [Vector3(-32.5, 0, -17.5), Vector3(-32.5, 0, -19.5), Vector3(-32.411983, 0, -23.223284)]
const WALKS_FROM: Array[int] = [0, 4, 8]  # indices into LANE_PLACES
const STILL_FRAMES := 500
const WALK_FRAMES := 700
const MOST_PRESS := 15
const MOST_NOWHERE := 30
const MOST_BACK := 2
const MORE_PRESS := 15
const MORE_NOWHERE := 15
const MORE_BACK := 2
const LATER_BY := 240
const MOST_CHANGES := 1
## Before the last member has arrived, with him still, the alley's own rule (no shuffle): no member's spot changes more than twice in any 300 frames.
const MOST_CHANGES_ALL := 2
const OUT := "out/pack_lane_sweep.txt"

var _lines := PackedStringArray()
var _over := PackedStringArray()


func after_each() -> void:
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


## One place and walk: the Pack and the bare brain play it, the table gets the two lines, and each bound is checked.
func _case(at: Vector3, walk: int) -> void:
	var how := "still" if walk == 0 else ("south" if walk > 0 else "north")
	var where := "(%.1f, %.1f)" % [at.x, at.z]
	var n := STILL_FRAMES if walk == 0 else WALK_FRAMES
	var pack: Dictionary = await PackRun.play(self, "pack", at, 1, n, {walk = walk})
	var bare: Dictionary = await PackRun.play(self, "bare", at, 1, n, {walk = walk})
	_lines.append("%s %s pack: %s" % [where, how, PackRun.line(pack)])
	_lines.append("%s %s bare: %s" % [where, how, PackRun.line(bare)])
	print("SWEEP ", _lines[-2])
	print("SWEEP ", _lines[-1])
	var key := "%s %s" % [where, how]
	_check(key, "press", pack.press, maxi(MOST_PRESS, bare.press + MORE_PRESS), bare.press)
	_check(key, "nowhere", pack.nowhere, maxi(MOST_NOWHERE, bare.nowhere + MORE_NOWHERE), bare.nowhere)
	_check(key, "back", pack.back, maxi(MOST_BACK, bare.back + MORE_BACK), bare.back)
	if bare.arrived >= 0:
		var late: bool = pack.arrived < 0 or pack.arrived > bare.arrived + LATER_BY
		_check(key, "arrival", 1 if late else 0, 0, bare.arrived, "the Pack arrives at %d, the bare brains at %d" % [pack.arrived, bare.arrived])
	if walk == 0:
		_check(key, "changes", pack.changes, MOST_CHANGES, bare.changes)
		_check(key, "changes whole run", pack.changes_all, MOST_CHANGES_ALL, bare.changes_all)


func _check(key: String, measure: String, value: int, bound: int, bare_value: int, note := "") -> void:
	var held_key := "%s %s" % [key, measure]
	var limit := bound
	var held := false
	if HELD.has(held_key):
		limit = maxi(bound, int(HELD[held_key]))
		held = true
	var text := "%s: %s %d, bound %d%s (the bare brain %d)%s" % [key, measure, value, limit, " (held)" if held else "", bare_value, "; " + note if note != "" else ""]
	if value > limit:
		_over.append(text)
	assert_true(value <= limit, text)


func test_the_squad_adds_nothing_to_what_its_members_brains_do_him_still() -> void:
	var places: Array[Vector3] = []
	places.append_array(LANE_PLACES)
	places.append_array(MORE_PLACES)
	for at in places:
		await _case(at, 0)
	_write()


func test_the_squad_adds_nothing_to_what_its_members_brains_do_him_walking() -> void:
	for i in WALKS_FROM:
		for walk in [1, -1]:
			await _case(LANE_PLACES[i], walk)
	_write()
