extends TestCase
## The alley's fix round, the Pack with one of the three killed (F3 systems Task 6; the review's F1): after a kill in the alley both survivors
## have a place round him, take it and stand at it. Every test is on the Rack Walk with real members (PackStage.rack_walk), the Pack's own
## data (`pass_range` 1.4), the three held calm (resting, so that none attacks: the places are what is looked at), except the last, a real
## fight against the parrying player.

const MIDDLE := Vector3(-14.0, 0, -22.5)
const NORTH_WALL := Vector3(-14.0, 0, -24.4)
const SOUTH_WALL := Vector3(-14.0, 0, -20.6)
const KILL_FRAMES: Array[int] = [5, 90, 200]
const SEEDS: Array[int] = [1, 2, 3]
const OUT := "out/pack_alley_fix.txt"
## After a kill: a spot within this many frames and for every frame after, standing at it within STAND_BY.
const SPOT_BY := 120
const STAND_BY := 300
const RUN := 450
const MOST_PRESS := 15
const MOST_BACK := 2
const MOST_BEYOND := 3.0

var _lines := PackedStringArray()


func after_each() -> void:
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


# The three on him at `at`, resting (a calm fight), after 2 + 5 frames; {w, watch}.
func _stage(seed_number: int, at: Vector3, calm := true, brain: Brain = null) -> Dictionary:
	var w: Dictionary = await PackStage.rack_walk(self, seed_number, brain if brain != null else Brain.new(), at, 270.0, {tough = true})
	await frames(2)
	for m in w.members:
		(m.brain as EnemyBrain).engage_now()
	if calm:
		await frames(5)
		for m in w.members:
			(m.brain as EnemyBrain).rest_for(100000.0)
	return {w = w, watch = PackWatch.new(w)}


static func _alive(members: Array[Actor]) -> Array[Actor]:
	var out: Array[Actor] = []
	for m in members:
		if not m.dead:
			out.append(m)
	return out


# Plays `count` frames of `watch`, recording for each survivor the first frame it has a spot and the frames after that it has none, and the
# frame all stand at their spots.
func _play(watch: PackWatch, survivors: Array[Actor], count: int) -> Dictionary:
	var first_spot := {}
	var lost_after := 0
	var all_stand := -1
	for f in count:
		await frames(1)
		watch.sample()
		for m in survivors:
			if not is_nan(watch.squad.slot_of(m)):
				if not first_spot.has(m.name):
					first_spot[m.name] = f + 1
			elif first_spot.has(m.name) or f + 1 > SPOT_BY:
				lost_after += 1
		if all_stand < 0 and watch.all_stand(survivors):
			all_stand = f + 1
	return {first_spot = first_spot, lost_after = lost_after, all_stand = all_stand}


static func _spot_degrees(squad: Squad, list: Array[Actor]) -> Array[float]:
	var out: Array[float] = []
	for m in list:
		out.append(rad_to_deg(squad.slot_of(m)))
	out.sort()
	return out


static func _gap(list: Array[float]) -> float:
	var least := 360.0
	for g in PackStage.gaps(list):
		least = minf(least, g)
	return least


# One kill: `victim` of the three dies `kill_at` frames in, then the survivors are watched; then a second kill (the one that is first of
# them) and the last is watched.
func _kill(label: String, at: Vector3, victim: int, kill_at: int, seed_number: int, min_gap: float) -> void:
	var tag := "%s victim %d at %d seed %d" % [label, victim, kill_at, seed_number]
	var run: Dictionary = await _stage(seed_number, at)
	var w: Dictionary = run.w
	var members: Array[Actor] = w.members
	var squad: Squad = w.squad
	await frames(kill_at)
	members[victim].die()
	var survivors := _alive(members)
	var watch := PackWatch.new(w)
	var seen: Dictionary = await _play(watch, survivors, RUN)
	var spots := _spot_degrees(squad, survivors)
	var worst_press := int(watch.most_of(watch.press_most))
	var worst_back := int(watch.most_of(watch.back))
	var worst_beyond := 0.0
	for m in survivors:
		worst_beyond = maxf(worst_beyond, watch.beyond(m))
	var line := "%s: first spots %s, all stand from %d, spots %s (gap %.0f), lost after %d, press %d, turned back %d, beyond the straight way %.1f m" % [tag, seen.first_spot, seen.all_stand, spots, _gap(spots) if spots.size() == 2 else -1.0, seen.lost_after, worst_press, worst_back, worst_beyond]
	_lines.append(line)
	print("PACK ", line)
	for m in survivors:
		assert_true(seen.first_spot.has(m.name) and int(seen.first_spot[m.name]) <= SPOT_BY, "%s: %s holds a spot within %d frames of the kill (%s)" % [tag, m.name, SPOT_BY, str(seen.first_spot.get(m.name, -1))])
	assert_eq(int(seen.lost_after), 0, "%s: and has one for every frame after it (%s)" % [tag, line])
	assert_true(seen.all_stand >= 0 and seen.all_stand <= STAND_BY, "%s: both stand at their spots within %d frames (%d)" % [tag, STAND_BY, seen.all_stand])
	assert_true(spots.size() == 2 and _gap(spots) >= min_gap, "%s: the two spots are at least %.0f degrees apart (%s)" % [tag, min_gap, str(spots)])
	for s in spots:
		assert_true(s >= 0.0 and s < 360.0, "%s: every spot is an angle in 0..360 (%.1f)" % [tag, s])
	assert_true(worst_press <= MOST_PRESS, "%s: no survivor presses more than %d frames (%d)" % [tag, MOST_PRESS, worst_press])
	assert_true(worst_back <= MOST_BACK, "%s: no survivor turns back more than %d times (%d)" % [tag, MOST_BACK, worst_back])
	assert_true(worst_beyond <= MOST_BEYOND, "%s: none walks more than %.0f m beyond the straight way to its place (%.1f)" % [tag, MOST_BEYOND, worst_beyond])
	# a second kill: the last member
	survivors[0].die()
	var left := _alive(members)
	var after := PackWatch.new(w)
	var seen2: Dictionary = await _play(after, left, 300)
	var line2 := "%s: after a second kill the last has a spot from %s, stands from %d, lost after %d" % [tag, seen2.first_spot, seen2.all_stand, seen2.lost_after]
	_lines.append(line2)
	assert_eq(left.size(), 1, "%s: one member is left" % tag)
	for m in left:
		assert_true(seen2.first_spot.has(m.name) and int(seen2.first_spot[m.name]) <= SPOT_BY, "%s: the last holds a spot within %d frames of the second kill (%s)" % [tag, SPOT_BY, str(seen2.first_spot.get(m.name, -1))])
	assert_true(seen2.all_stand >= 0, "%s: and stands at it within 300 frames (%d)" % [tag, seen2.all_stand])
	await PackStage.free_walk(self, w)


func _place(label: String, at: Vector3, min_gap: float) -> void:
	for victim in 3:
		for kill_at in KILL_FRAMES:
			for s in SEEDS:
				await _kill(label, at, victim, kill_at, s, min_gap)
	_write()


func test_the_middle_of_the_alley_after_a_kill_both_survivors_have_a_place() -> void:
	await _place("middle", MIDDLE, 100.0)


func test_off_the_middle_by_a_third_of_a_metre_both_survivors_have_a_place() -> void:
	await _place("middle +0.3", MIDDLE + Vector3(0, 0, 0.3), 100.0)
	await _place("middle -0.3", MIDDLE - Vector3(0, 0, 0.3), 100.0)


func test_against_the_north_wall_after_a_kill_both_survivors_have_a_place() -> void:
	await _place("north wall", NORTH_WALL, 50.0)


func test_against_the_south_wall_after_a_kill_both_survivors_have_a_place() -> void:
	await _place("south wall", SOUTH_WALL, 50.0)


# A real fight: the parrying player in the middle of the alley, the Pack not held calm; one of the three is killed and no fighter among the
# others is without a spot for more than 20 frames at a time.
func test_in_a_real_fight_no_survivor_is_without_a_spot_for_more_than_twenty_frames() -> void:
	for victim in 3:
		for kill_at in [90, 200]:
			for s in SEEDS:
				var bot := ParryBot.new()
				var w: Dictionary = await PackStage.rack_walk(self, s, bot, Vector3(-11.0, 0, -22.5), 270.0, {tough = true})
				await frames(2)
				var members: Array[Actor] = w.members
				await frames(kill_at)
				members[victim].die()
				var survivors := _alive(members)
				var watch := PackWatch.new(w)
				for f in 700:
					await frames(1)
					watch.sample()
				var most := int(watch.most_of(watch.spotless_most))
				var line := "real fight victim %d at %d seed %d: the longest a fighter was without a spot %d frames, in all %s, %d blows parried" % [victim, kill_at, s, most, str(watch.spotless_total), bot.taps]
				_lines.append(line)
				print("PACK ", line)
				assert_true(most <= 20, "real fight victim %d at %d seed %d: no survivor is without a spot more than 20 frames (%d)" % [victim, kill_at, s, most])
				assert_eq(survivors.size(), 2, "(two are left)")
				await PackStage.free_walk(self, w)
	_write()
