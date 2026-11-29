extends TestCase
## What the Pack looks like it does (F3 systems Task 6, Part 1; the owner's rules: what is drawn matches what a character does, and
## nothing is robotic or sticky): the three keep their order round him and cross no one; a still target is ringed by members who stand,
## not shuffle; they do not slide or snap; and on the Rack Walk, an alley 5 m wide, with him in the middle, against either wall and in
## the corner where the loop lane meets it, no member presses on a wall or a prop for more than 15 frames
## (as tests/world/test_bilibara_sticky.gd holds for three foes). The numbers go to out/pack_feel.txt and the report.

const SEEDS: Array[int] = [1, 2, 3, 4, 5]
## No member presses on a thing more than this many frames.
const MOST_PRESS := 15
## The most a body may move (m/s) in a frame when its legs are in a standing clip and no move plays: a push is not a slide, a gait that
## does not match the travel is. The most it may turn in a frame (degrees) outside an attack: the locomotion's 360 degrees a second.
const MOST_STANDING_SPEED := 0.5
const MOST_TURN := 6.5
## The same in an attack, where the aim turns the body at 540 degrees a second.
const MOST_ATTACK_TURN := 9.5
const OUT := "out/pack_feel.txt"  # under the project folder; not a res:// literal: a fresh checkout has no such file
## Where he stands in the alley (the Rack Walk is x -35..25, z -25..-20) for the four wall tests.
const MIDDLE := Vector3(-5.0, 0, -22.5)
const NORTH_WALL := Vector3(-8.0, 0, -24.55)
const SOUTH_WALL := Vector3(-8.0, 0, -20.45)
const CORNER := Vector3(-32.5, 0, -22.5)

var _lines := PackedStringArray()


func after_each() -> void:
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


# The order of `members` round `at` (the names, sorted by angle, rotated to begin with the first by name), or [] when two stand within
# 5 degrees of each other (their order is not a thing to read).
static func _order(members: Array[Actor], at: Vector3) -> Array[String]:
	var list: Array = []
	for m in members:
		list.append([fposmod(rad_to_deg(atan2(m.global_position.x - at.x, m.global_position.z - at.z)), 360.0), String(m.name)])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in list.size():
		var gap := fposmod(float(list[(i + 1) % list.size()][0]) - float(list[i][0]), 360.0)
		if gap < 5.0 or gap > 355.0:
			return []
	var names: Array[String] = []
	for each: Array in list:
		names.append(each[1])
	var first := names.find(names.min())
	return names.slice(first) + names.slice(0, first)


static func _in_reaction(m: Actor) -> bool:
	return m.runner.current != null and m.runner.current.kind == MoveData.Kind.REACTION


func test_the_three_keep_their_order_round_him_and_cross_no_one() -> void:
	var worst := 0
	for s in SEEDS:
		var w: Dictionary = await PackStage.rack_walk(self, s, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
		var members: Array[Actor] = w.members
		var player: Actor = w.player
		var order: Array[String] = []
		var swaps := 0
		var seen := 0
		for f in 700:
			await frames(1)
			if members.any(func(m: Actor) -> bool: return m.dead or _in_reaction(m)):
				continue
			var now := _order(members, player.global_position)
			if now.is_empty():
				continue
			seen += 1
			if order.is_empty():
				order = now
			elif now != order:
				swaps += 1
				order = now
		_lines.append("order seed %d: %d frames read, %d swaps" % [s, seen, swaps])
		worst = maxi(worst, swaps)
		assert_true(seen > 200, "seed %d: the order was read on %d frames" % [s, seen])
		assert_eq(swaps, 0, "seed %d: the order round him never swaps from the posts (%d swaps)" % [s, swaps])
		await PackStage.free_walk(self, w)
	_write()


# A still target, the three arrived: no slot changes and none walks more than 0.5 m over 300 frames, outside its own attacks (here: none
# attack, they rest).
func _steady(run: Dictionary, label: String) -> void:
	var members: Array[Actor] = run.members
	var squad: Squad = run.squad
	var player: Actor = run.player
	await frames(360)
	for m in members:
		var spot := squad.slot_of(m)
		assert_false(is_nan(spot), "%s: %s has a place" % [label, m.name])
		assert_true(Vector2(m.global_position.x - player.global_position.x, m.global_position.z - player.global_position.z).length() < 3.2, "%s: and has arrived (%.1f m)" % [label, Vector2(m.global_position.x - player.global_position.x, m.global_position.z - player.global_position.z).length()])
	var slots := {}
	var begin := {}
	var farthest := {}
	for m in members:
		slots[m.name] = squad.slot_of(m)
		begin[m.name] = m.global_position
		farthest[m.name] = 0.0
	var changed := 0
	for f in 300:
		await frames(1)
		for m in members:
			if not is_equal_approx(squad.slot_of(m), slots[m.name]):
				changed += 1
			var d := Vector2(m.global_position.x - (begin[m.name] as Vector3).x, m.global_position.z - (begin[m.name] as Vector3).z).length()
			farthest[m.name] = maxf(farthest[m.name], d)
	var most := 0.0
	for name: String in farthest:
		most = maxf(most, farthest[name])
	_lines.append("steady %s: %d slot changes, the most any member walked %.2f m" % [label, changed, most])
	assert_eq(changed, 0, "%s: no member's slot changes in 300 frames (%d changes)" % [label, changed])
	assert_true(most <= 0.5, "%s: none walks more than 0.5 m (%.2f)" % [label, most])


func test_a_still_target_is_ringed_by_members_who_stand_in_the_yard() -> void:
	var run: Dictionary = await PackStage.yard(self, 2, Brain.new(), {calm = true})
	await _steady(run, "yard")
	await PackStage.free_yard(self, run)
	_write()


func test_a_still_target_is_ringed_by_members_who_stand_on_the_rack_walk() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 2, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
	var members: Array[Actor] = w.members
	await frames(90)
	for m in members:
		(m.brain as EnemyBrain).engage_now()
	await frames(5)
	for m in members:
		(m.brain as EnemyBrain).rest_for(100000.0)
	await _steady(w, "rack walk")
	await PackStage.free_walk(self, w)
	_write()


func test_a_slot_moved_by_less_than_the_dead_band_does_not_move_the_member_and_one_moved_by_more_does() -> void:
	# The dead band (Squad.DEAD_BAND_DEG): a member keeps the spot it has while the slot it is asked for is within the band of it. The
	# fight settles; then every member's slot (its ideal) is moved round the circle by less than the band and the circle looked at again:
	# no spot changes. Moved by more than the band, the spots follow. (The slots are only moved when the set that fights changes or the
	# target moves, which a still fight does not do: so the test sets them, as a set change would.)
	var w: Dictionary = await PackStage.rack_walk(self, 2, Brain.new(), Vector3(-5.0, 0, -22.5), 270.0)
	var members: Array[Actor] = w.members
	var squad: Squad = w.squad
	await frames(90)
	for m in members:
		(m.brain as EnemyBrain).engage_now()
	await frames(5)
	for m in members:
		(m.brain as EnemyBrain).rest_for(100000.0)
	await frames(240)
	var settled := {}
	for m in members:
		assert_false(is_nan(squad.slot_of(m)), "(%s has a place)" % m.name)
		settled[m.get_instance_id()] = squad.slot_of(m)
	var band := Squad.DEAD_BAND_DEG
	assert_true(band > 8.0 and band < 14.0, "(the band is about 10 degrees: %.1f; the test asks 8 and 14)" % band)
	for step: float in [8.0, -8.0]:
		for m in members:
			squad._ideal[m.get_instance_id()] = float(settled[m.get_instance_id()]) + deg_to_rad(step)
		squad._look(true)
		var moved := 0.0
		for m in members:
			moved = maxf(moved, absf(rad_to_deg(wrapf(squad.slot_of(m) - float(settled[m.get_instance_id()]), -PI, PI))))
		_lines.append("dead band: slots asked %+.1f degrees off, the most any spot moved %.1f degrees (band %.0f)" % [step, moved, band])
		assert_true(moved <= band, "slots asked %+.1f degrees off (inside the %.0f degree band): no spot moves by more than the band (%.1f)" % [step, band, moved])
		assert_true(moved < 0.01, "in fact none moves (%.2f degrees)" % moved)
	for m in members:
		squad._ideal[m.get_instance_id()] = float(settled[m.get_instance_id()]) + deg_to_rad(14.0)
	squad._look(true)
	var followed := 0
	for m in members:
		followed += 1 if absf(rad_to_deg(wrapf(squad.slot_of(m) - float(settled[m.get_instance_id()]), -PI, PI))) > 0.5 else 0
	assert_true(followed >= 1, "slots asked 14 degrees off (past the band): a spot follows (%d of 3 moved)" % followed)
	await PackStage.free_walk(self, w)
	_write()


func test_a_slot_that_moves_with_a_walking_target_moves_the_member_the_way_it_walks_and_it_stands_again() -> void:
	# He walks 6 m along the alley and stops: a member's slot goes with him, and when he stops it is still within 5 s.
	var w: Dictionary = await PackStage.rack_walk(self, 3, Brain.new(), Vector3(-9.0, 0, -22.5), 270.0)
	var members: Array[Actor] = w.members
	await frames(60)
	for m in members:
		(m.brain as EnemyBrain).engage_now()
	await frames(5)
	for m in members:
		(m.brain as EnemyBrain).rest_for(100000.0)
	await frames(240)
	var player: Actor = w.player
	var walker := TestEncounterWalker.new()
	var points: Array[Vector3] = [Vector3(-3.0, 0, -22.5)]
	walker.points = points
	player.set_brain(walker)
	while not walker.done():
		await frames(1)
	await frames(300)
	var before := {}
	for m in members:
		before[m.name] = m.global_position
	await frames(120)
	var most := 0.0
	for m in members:
		most = maxf(most, Vector2(m.global_position.x - (before[m.name] as Vector3).x, m.global_position.z - (before[m.name] as Vector3).z).length())
	_lines.append("a target that walked 6 m and stopped: after 5 s no member walks more than %.2f m in 2 s" % most)
	assert_true(most <= 0.5, "5 s after he stopped none of them walks on (%.2f m in 2 s)" % most)
	await PackStage.free_walk(self, w)
	_write()


# --- no slide, no snap ---

func test_the_pack_does_not_slide_or_snap_over_the_engage_and_the_first_chain() -> void:
	var worst_slide := 0.0
	var worst_turn := 0.0
	var worst_attack_turn := 0.0
	var walked := 0
	for s in SEEDS:
		var w: Dictionary = await PackStage.rack_walk(self, s, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
		var members: Array[Actor] = w.members
		var last := {}
		var yaw := {}
		for m in members:
			last[m.name] = m.global_position
			yaw[m.name] = rad_to_deg(atan2(m.facing().x, m.facing().z))
		for f in 420:
			await frames(1)
			for m in members:
				var now := m.global_position
				var face := rad_to_deg(atan2(m.facing().x, m.facing().z))
				var step := Vector2(now.x - (last[m.name] as Vector3).x, now.z - (last[m.name] as Vector3).z).length() * 60.0
				var turn := absf(wrapf(face - float(yaw[m.name]), -180.0, 180.0))
				last[m.name] = now
				yaw[m.name] = face
				var brain := m.brain as EnemyBrain
				if brain.mode == EnemyBrain.Mode.IDLE and brain.pushed == Vector2.ZERO and not m.runner.busy():
					continue  # (not yet woken: the first frames of the walk)
				walked += 1
				if m.locomotion.speed < 0.3 and not m.runner.busy() and m.frozen == 0 and not _in_reaction(m):
					worst_slide = maxf(worst_slide, step)
				if m.runner.busy() and PackStage.attacking(m):
					worst_attack_turn = maxf(worst_attack_turn, turn)
				elif not m.runner.busy():
					worst_turn = maxf(worst_turn, turn)
		await PackStage.free_walk(self, w)
	_lines.append("feel: over %d member-frames of engage and chain on the Rack Walk: worst body speed in a standing clip %.2f m/s, worst turn %.1f deg/frame (%.1f in an attack)" % [walked, worst_slide, worst_turn, worst_attack_turn])
	print("PACK feel: ", _lines[_lines.size() - 1])
	_write()
	assert_true(walked > 1000, "enough was watched (%d)" % walked)
	assert_true(worst_slide <= MOST_STANDING_SPEED, "no frame has a body moving faster than %.1f m/s in a standing clip (%.2f)" % [MOST_STANDING_SPEED, worst_slide])
	assert_true(worst_turn <= MOST_TURN, "no turn faster than the body's own %.1f degrees a frame (%.1f)" % [MOST_TURN, worst_turn])
	assert_true(worst_attack_turn <= MOST_ATTACK_TURN, "or %.1f in an attack (%.1f)" % [MOST_ATTACK_TURN, worst_attack_turn])


# --- the alley is 5 m wide ---

# Him at `at` (standing, a tough one), the Pack set on him, 900 frames: the longest run of frames each member presses on a solid thing
# (its brain asks its legs to go, it touches something that is not the floor and not a body, and it moves less than a centimetre in a
# frame, no move playing), and the nearest each came.
func _alley(at: Vector3, facing_deg: float, s: int, label: String) -> Dictionary:
	var w: Dictionary = await PackStage.rack_walk(self, s, Brain.new(), at, facing_deg)
	var members: Array[Actor] = w.members
	await frames(2)
	for m in members:
		(m.brain as EnemyBrain).engage_now()
	var run: Dictionary = {}
	var longest := {}
	var press := {}
	var last := {}
	var nearest := {}
	for m in members:
		longest[m.name] = 0
		press[m.name] = 0
		last[m.name] = m.global_position
		nearest[m.name] = INF
	var player: Actor = w.player
	for f in 900:
		await frames(1)
		for m in members:
			var touching := false
			for c in m.get_slide_collision_count():
				var hit := m.get_slide_collision(c)
				if absf(hit.get_normal().y) < 0.5 and not hit.get_collider() is Actor:
					touching = true
			var moved := Vector2(m.global_position.x - (last[m.name] as Vector3).x, m.global_position.z - (last[m.name] as Vector3).z).length()
			last[m.name] = m.global_position
			var pushed := (m.brain as EnemyBrain).pushed.length() > 0.1
			press[m.name] = press[m.name] + 1 if pushed and touching and moved < 0.01 and not m.runner.busy() and m.frozen == 0 else 0
			longest[m.name] = maxi(longest[m.name], press[m.name])
			nearest[m.name] = minf(nearest[m.name], Vector2(m.global_position.x - player.global_position.x, m.global_position.z - player.global_position.z).length())
	var worst := 0
	var closest := 0.0
	for name: String in longest:
		worst = maxi(worst, longest[name])
		closest = maxf(closest, nearest[name])
	run = {worst = worst, closest = closest, longest = longest}
	_lines.append("alley %s seed %d: longest press %s frames; the farthest any member's nearest approach %.1f m" % [label, s, longest.values(), closest])
	await PackStage.free_walk(self, w)
	return run


func _assert_alley(at: Vector3, facing_deg: float, label: String) -> void:
	var worst := 0
	var far := 0.0
	for s in [1, 2, 3]:
		var run: Dictionary = await _alley(at, facing_deg, s, label)
		worst = maxi(worst, run.worst)
		far = maxf(far, run.closest)
	_write()
	assert_true(worst <= MOST_PRESS, "%s: no member presses on a wall or a prop more than %d frames (the worst: %d)" % [label, MOST_PRESS, worst])
	assert_true(far < 3.0, "%s: all three came at him (the farthest nearest approach %.1f m)" % [label, far])


func test_the_pack_presses_on_no_wall_with_him_in_the_middle_of_the_alley() -> void:
	await _assert_alley(MIDDLE, 270.0, "middle")


func test_the_pack_presses_on_no_wall_with_him_against_the_north_wall() -> void:
	await _assert_alley(NORTH_WALL, 270.0, "north wall")


func test_the_pack_presses_on_no_wall_with_him_against_the_south_wall() -> void:
	await _assert_alley(SOUTH_WALL, 270.0, "south wall")


func test_the_pack_presses_on_no_wall_with_him_in_the_corner_where_the_loop_lane_meets_the_walk() -> void:
	await _assert_alley(CORNER, 90.0, "corner")
