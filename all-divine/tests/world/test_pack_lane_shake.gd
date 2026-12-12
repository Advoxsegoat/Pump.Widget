extends TestCase
## No member shakes against a wall at the switch between its two walks (F3 systems Task 6, the alley's second fix round; the check's F-A). With him
## standing in the loop lane at (-32.5, -17.5) a member of the Pack, stopped at the alley's south wall 6 m from him, switched between the flank walk
## (to its spot, which is the way round him through the lane) and the ordinary walk (toward him) every frame for three and a half seconds: the
## flank walk's way round points through the wall and its aside turn through the end of a low wall that a body cannot pass. `press` does not see that
## (the body moves); PackWatch's `nowhere` does. At the places below, 3 seeds, 600 frames, him still: no member gets nowhere for more than
## MOST_NOWHERE frames, none turns back more than the lane test allows (twice, or what ordinary Knuckles do there and two more), all three arrive.
## And the measure itself reads small where members only walk, circle or close in: the alley's middle and the yard.

const PLACES: Array[Vector3] = [Vector3(-32.5, 0, -17.5), Vector3(-32.5, 0, -17.0), Vector3(-32.5, 0, -18.0), Vector3(-32.5, 0, -18.5), Vector3(-32.0, 0, -23.5)]
const SEEDS: Array[int] = [1, 2, 3]
const FRAMES := 600
const MOST_NOWHERE := 30
const MOST_BACK := 2
const BACK_MORE := 2
const OUT := "out/pack_lane_shake.txt"

var _lines := PackedStringArray()


func after_each() -> void:
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


func test_no_member_gets_nowhere_at_the_places_where_one_did() -> void:
	for at in PLACES:
		var where := "(%.1f, %.1f)" % [at.x, at.z]
		var nowhere := 0
		var back := 0
		var worst_arrival := 0
		var ordinary_back := 0
		for s in SEEDS:
			var r: Dictionary = await PackRun.play(self, "pack", at, s, FRAMES)
			var o: Dictionary = await PackRun.play(self, "ordinary", at, s, FRAMES)
			_lines.append("%s seed %d pack: %s; ordinary: %s" % [where, s, PackRun.line(r), PackRun.line(o)])
			nowhere = maxi(nowhere, r.nowhere)
			back = maxi(back, r.back)
			worst_arrival = -1 if worst_arrival < 0 or r.arrived < 0 else maxi(worst_arrival, r.arrived)
			ordinary_back = maxi(ordinary_back, o.back)
		print("SHAKE ", _lines[-1])
		assert_true(nowhere <= MOST_NOWHERE, "%s: no member gets nowhere for more than %d frames (%d)" % [where, MOST_NOWHERE, nowhere])
		assert_true(back <= maxi(MOST_BACK, ordinary_back + BACK_MORE), "%s: none turns back more than twice, or more than ordinary Knuckles do (%d) and %d more (%d)" % [where, ordinary_back, BACK_MORE, back])
		assert_true(worst_arrival >= 0, "%s: all three arrive within %d frames (%d)" % [where, FRAMES, worst_arrival])
	_write()


func test_the_measure_reads_small_where_members_only_walk_circle_or_close_in() -> void:
	var worst := 0
	for s in SEEDS:
		var r: Dictionary = await PackRun.play(self, "pack", Vector3(-10.0, 0, -22.5), s, FRAMES)
		worst = maxi(worst, r.nowhere)
		_lines.append("alley middle (-10.0, -22.5) seed %d: %s" % [s, PackRun.line(r)])
	assert_true(worst <= MOST_NOWHERE, "the alley's middle: no member gets nowhere for more than %d frames (%d)" % [MOST_NOWHERE, worst])
	var yard_worst := 0
	for s in SEEDS:
		var run: Dictionary = await PackStage.yard(self, s, Brain.new())
		var watch := PackWatch.new(run)
		for f in FRAMES:
			await frames(1)
			watch.sample()
		yard_worst = maxi(yard_worst, int(watch.most_of(watch.nowhere_most)))
		_lines.append("yard seed %d: nowhere %d" % [s, int(watch.most_of(watch.nowhere_most))])
		await PackStage.free_yard(self, run)
	assert_true(yard_worst <= MOST_NOWHERE, "the yard: no member gets nowhere for more than %d frames (%d)" % [MOST_NOWHERE, yard_worst])
	_write()
