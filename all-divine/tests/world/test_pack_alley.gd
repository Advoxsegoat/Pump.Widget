extends TestCase
## The Pack in the alley (F3 systems Task 6, the alley round): in a narrow place the Pack surrounds him as it does in the open. The Rack Walk
## is 5 m wide (x -35..25, z -25..-20) and the Pack keeps 2.2 m from him, so with him in the middle the circle's north and south points are
## 0.3 m from the walls and no body stands there; a member whose way round the circle is too near a wall goes round nearer to him (the squad's
## `pass_range`, 1.4 m in the Pack's data) and takes its place on the far side. The numbers go to out/pack_alley.txt and the report.
##
## Every test is on the Rack Walk with real members (PackStage.rack_walk), the squad's `pass_range` set by the test (the data's value comes
## back after each).

const SEEDS: Array[int] = [1, 2, 3, 4, 5]
const OUT := "out/pack_alley.txt"  # under the project folder; not a res:// literal: a fresh checkout has no such file
const RING := 2.2
## Where he stands (the Rack Walk is x -35..25, z -25..-20).
const MIDDLE := Vector3(-14.0, 0, -22.5)
const NORTH_WALL := Vector3(-14.0, 0, -24.4)
const SOUTH_WALL := Vector3(-14.0, 0, -20.6)
const CORNER := Vector3(-32.5, 0, -22.5)
const WEST_END := Vector3(-33.6, 0, -22.5)
## A body is never nearer to him than this while it goes to a spot; no member presses a wall or a prop for more frames than this; a spot
## changes at most this many times in 300 frames.
const NEAREST := 1.2
const MOST_PRESS := 15
const MOST_SPOT_CHANGES := 2
## A member that has stood this many frames at its spot is within BACK_ON_THE_RING metres of the ring's range (the Pack's brain data's
## `preferred_range`): a member does not stay in at the nearer range it went round him at.
const STOOD_FOR := 60
const BACK_ON_THE_RING := 0.15
## What the first run recorded: the hash of the 900 frames of a fight on the Rack Walk at `pass_range` 0, seeds 1 and 2, before this round.
const OFF_HASH_1 := 176930026
const OFF_HASH_2 := 1865383064

var _lines := PackedStringArray()
var _kept_range := 0.0
var _kept := false


func before_each() -> void:
	_kept = false


func after_each() -> void:
	if _kept:
		(Registry.fetch(&"squads", &"hands_pack") as SquadDef).pass_range = _kept_range
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(OUT)
	var old := ""
	if FileAccess.file_exists(path):
		old = FileAccess.get_file_as_string(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


# Sets the Pack's `pass_range` for this test (the data's comes back after it).
func _range(value: float) -> void:
	var def := Registry.fetch(&"squads", &"hands_pack") as SquadDef
	if not _kept:
		_kept = true
		_kept_range = def.pass_range
	def.pass_range = value


# --- what is seen of a fight ---

## Watches the members of a fight frame by frame (call `sample` once after each play frame).
class Watch:
	var members: Array[Actor]
	var player: Actor
	var squad: Squad
	var frame := 0
	var last := {}
	var yaw := {}
	var press := {}
	var longest := {}
	var nearest := INF  # nearest any member came to him while going to a spot (centre to centre)
	var nearest_name := ""
	var slide := 0.0
	var turn := 0.0
	var attack_turn := 0.0
	var spot_changes := {}
	var spot_last := {}
	var back := {}  # name -> how many times it turned back going round him
	var _bearing := {}
	var _dir := {}
	var follow_frames := 0
	var arrived_at := {}
	var swaps := 0
	var _order := []
	var stand_wall := INF  # nearest a member's centre came to a wall (the alley's z -25 and -20) while it stood at its spot
	var stand_range_off := 0.0  # the most a member that stood at its spot was off the ring's range from him (metres)
	var stood_run := {}  # name -> how many frames in a row it has stood at its spot, at rest
	var stood_off := 0.0  # the most a member that has stood STOOD_FOR frames at its spot was off the ring's range (read from the data) from him (metres)
	var ring := (load(PackStage.PACK_BRAIN) as BrainDef).preferred_range
	var min_wall := INF  # nearest any member's centre came to a wall (alley, z -25 or -20), while it was not in a reaction
	var first_arrival := -1
	var _quiet_until := {}  # name -> the frame from which it is going to a spot again (150 after an attack, a plan or a reaction: it walks back from its blow)
	var changes_at_300 := {}
	var north_most := 0.0  # how far north / south of him any member's centre ever was (metres)
	var south_most := 0.0
	var together := -1  # the first frame all three stood at their spots at once
	var together_spots: Array[float] = []
	var together_bodies: Array[float] = []

	func _init(w: Dictionary) -> void:
		members = w.members
		player = w.player
		squad = w.squad
		for m in members:
			last[m.name] = m.global_position
			yaw[m.name] = rad_to_deg(atan2(m.facing().x, m.facing().z))
			press[m.name] = 0
			longest[m.name] = 0
			spot_changes[m.name] = 0
			stood_run[m.name] = 0
			spot_last[m.name] = NAN
			back[m.name] = 0
			_bearing[m.name] = NAN
			_dir[m.name] = 0

	func flat(a: Vector3, b: Vector3) -> Vector2:
		return Vector2(a.x - b.x, a.z - b.z)

	func spot_point(m: Actor) -> Vector2:
		var slot := squad.slot_of(m)
		if is_nan(slot):
			return Vector2.INF
		return Vector2(player.global_position.x, player.global_position.z) + Vector2(sin(slot), cos(slot)) * RING

	## Whether `m` stands at its spot (within the brain's leave distance).
	func standing(m: Actor) -> bool:
		var p := spot_point(m)
		return p != Vector2.INF and Vector2(m.global_position.x, m.global_position.z).distance_to(p) <= 0.8

	func sample() -> void:
		frame += 1
		if frame == 301:
			changes_at_300 = spot_changes.duplicate()
		var moving: Array[Actor] = []
		for m in members:
			if m.dead:
				continue
			var brain := m.brain as EnemyBrain
			var now := m.global_position
			var face := rad_to_deg(atan2(m.facing().x, m.facing().z))
			var step := flat(now, last[m.name]).length() * 60.0
			var turned := absf(wrapf(face - float(yaw[m.name]), -180.0, 180.0))
			var touching := false
			for c in m.get_slide_collision_count():
				var hit := m.get_slide_collision(c)
				if absf(hit.get_normal().y) < 0.5 and not hit.get_collider() is Actor:
					touching = true
			var moved := flat(now, last[m.name]).length()
			var in_reaction := m.runner.current != null and m.runner.current.kind == MoveData.Kind.REACTION
			last[m.name] = now
			yaw[m.name] = face
			if PackStage.attacking(m) or in_reaction or brain.plan() != null:
				_quiet_until[m.name] = frame + 150
			var pushed := brain.pushed.length() > 0.1
			press[m.name] = press[m.name] + 1 if pushed and touching and moved < 0.01 and not m.runner.busy() and m.frozen == 0 else 0
			longest[m.name] = maxi(longest[m.name], press[m.name])
			if not (brain.mode == EnemyBrain.Mode.IDLE and brain.pushed == Vector2.ZERO and not m.runner.busy()):
				if m.locomotion.speed < 0.3 and not m.runner.busy() and m.frozen == 0 and not in_reaction:
					slide = maxf(slide, step)
				if m.runner.busy() and PackStage.attacking(m):
					attack_turn = maxf(attack_turn, turned)
				elif not m.runner.busy():
					turn = maxf(turn, turned)
			var dz := now.z - player.global_position.z
			north_most = maxf(north_most, -dz)
			south_most = maxf(south_most, dz)
			if not in_reaction:
				min_wall = minf(min_wall, minf(absf(now.z + 25.0), absf(now.z + 20.0)))
			var slot := squad.slot_of(m)
			if not is_nan(slot) and not is_nan(float(spot_last[m.name])) and absf(rad_to_deg(wrapf(slot - float(spot_last[m.name]), -PI, PI))) > 1.0:
				spot_changes[m.name] += 1
			if not is_nan(slot):
				spot_last[m.name] = slot
			var going := not is_nan(slot) and brain.mode == EnemyBrain.Mode.ENGAGED and brain.plan() == null and not squad.chain_running() and not standing(m) and not m.runner.busy() and not in_reaction and frame >= int(_quiet_until.get(m.name, 0))
			if frame >= int(_quiet_until.get(m.name, 0)) and not PackStage.attacking(m) and not in_reaction and not is_nan(slot) and player.velocity.length() < 1.0:
				var d := flat(now, player.global_position).length()
				if d < nearest:
					nearest = d
					nearest_name = String(m.name)
			if standing(m) and not in_reaction and not m.runner.busy() and brain.pushed.length() < 0.1:
				stand_wall = minf(stand_wall, minf(absf(now.z + 25.0), absf(now.z + 20.0)))
				stand_range_off = maxf(stand_range_off, absf(flat(now, player.global_position).length() - RING))
				stood_run[m.name] += 1
				if stood_run[m.name] >= STOOD_FOR:
					stood_off = maxf(stood_off, absf(flat(now, player.global_position).length() - ring))
			else:
				stood_run[m.name] = 0
			if standing(m) and not arrived_at.has(m.name):
				arrived_at[m.name] = frame
			if going:
				var b := atan2(now.x - player.global_position.x, now.z - player.global_position.z)
				if not is_nan(float(_bearing[m.name])):
					var db := rad_to_deg(wrapf(b - float(_bearing[m.name]), -PI, PI)) * 60.0  # degrees a second
					var dir := 0 if absf(db) < 15.0 else (1 if db > 0.0 else -1)
					if dir != 0:
						if _dir[m.name] != 0 and dir != _dir[m.name]:
							back[m.name] += 1
						_dir[m.name] = dir
				_bearing[m.name] = b
				moving.append(m)
			else:
				_bearing[m.name] = NAN
		# two going round at once, near each other, the same way: one behind the other
		if moving.size() >= 2:
			for i in moving.size():
				for j in range(i + 1, moving.size()):
					var a := moving[i]
					var c := moving[j]
					if _dir[a.name] != 0 and _dir[a.name] == _dir[c.name]:
						var ba := atan2(a.global_position.x - player.global_position.x, a.global_position.z - player.global_position.z)
						var bc := atan2(c.global_position.x - player.global_position.x, c.global_position.z - player.global_position.z)
						if absf(rad_to_deg(wrapf(ba - bc, -PI, PI))) < 70.0:
							follow_frames += 1
		if first_arrival < 0 and arrived_at.size() == members.size():
			first_arrival = frame
		if together < 0 and members.all(func(m: Actor) -> bool: return not m.dead and standing(m)):
			together = frame
			together_spots = spot_bearings()
			together_bodies = bearings()

	func most_press() -> int:
		var worst := 0
		for name: String in longest:
			worst = maxi(worst, longest[name])
		return worst

	## The most any member's spot changed in the first 300 frames.
	func most_changes() -> int:
		var worst := 0
		var counted := changes_at_300 if not changes_at_300.is_empty() else spot_changes
		for name: String in counted:
			worst = maxi(worst, counted[name])
		return worst

	func most_back() -> int:
		var worst := 0
		for name: String in back:
			worst = maxi(worst, back[name])
		return worst

	func bearings() -> Array[float]:
		return PackStage.bearings(members, player.global_position)

	func spot_bearings() -> Array[float]:
		var out: Array[float] = []
		for m in members:
			var slot := squad.slot_of(m)
			if not is_nan(slot):
				out.append(fposmod(rad_to_deg(slot), 360.0))
		out.sort()
		return out


## Sets the three on him (engage_now) after 2 frames, with `calm` resting so that none attacks; {w, watch}.
func _stage(seed_number: int, at: Vector3, facing_deg: float, calm := true, brain: Brain = null, tough := true) -> Dictionary:
	var w: Dictionary = await PackStage.rack_walk(self, seed_number, brain if brain != null else Brain.new(), at, facing_deg, {tough = tough})
	await frames(2)
	for m in w.members:
		(m.brain as EnemyBrain).engage_now()
	if calm:
		await frames(5)
		for m in w.members:
			(m.brain as EnemyBrain).rest_for(100000.0)  # (none attacks: the places are what is looked at)
	return {w = w, watch = Watch.new(w)}


# Plays `count` frames, sampling each.
func _play(run: Dictionary, count: int) -> void:
	var watch: Watch = run.watch
	for f in count:
		await frames(1)
		watch.sample()


## The smallest gap (degrees) between two of `list` (angles in degrees), round the circle.
static func _min_gap(list: Array[float]) -> float:
	var least := 360.0
	for g in PackStage.gaps(list):
		least = minf(least, g)
	return least


func _general(label: String, watch: Watch, both_ways_open := true, alley := true, wall_room := 0.7) -> void:
	_lines.append("%s: longest press %d frames, nearest approach of a member that is not attacking %.2f m (%s), spot changes at most %d, worst slide %.2f m/s, worst turn %.1f (%.1f in an attack), turned back at most %d, followed %d frames, a member at rest stood %.2f m from the alley's edge at nearest and %.2f m off the ring's range at most (%.2f m once it had stood %d frames)" % [label, watch.most_press(), watch.nearest, watch.nearest_name, watch.most_changes(), watch.slide, watch.turn, watch.attack_turn, watch.most_back(), watch.follow_frames, watch.stand_wall, watch.stand_range_off, watch.stood_off, STOOD_FOR])
	assert_true(watch.nearest >= NEAREST, "%s: never nearer to him than %.1f m while going to a spot (%.2f, %s)" % [label, NEAREST, watch.nearest, watch.nearest_name])
	assert_true(watch.most_press() <= MOST_PRESS, "%s: no member presses a wall or a prop more than %d frames (%d)" % [label, MOST_PRESS, watch.most_press()])
	assert_true(not alley or watch.stand_wall >= wall_room, "%s: a member that stands at its spot has room from the wall (%.2f m from the alley's edge)" % [label, watch.stand_wall])
	assert_true(watch.stand_range_off <= 0.5, "%s: and stands at the ring's range from him, not nearer (off by %.2f m)" % [label, watch.stand_range_off])
	assert_true(watch.stood_off <= BACK_ON_THE_RING, "%s: a member that has stood %d frames at its spot is within %.2f m of the ring's range (%.2f m off)" % [label, STOOD_FOR, BACK_ON_THE_RING, watch.stood_off])
	assert_true(watch.slide <= 0.5, "%s: no frame has a body moving faster than 0.5 m/s in a standing clip (%.2f)" % [label, watch.slide])
	assert_true(watch.turn <= 6.5, "%s: no turn faster than the body's rate (%.1f degrees a frame)" % [label, watch.turn])
	assert_true(watch.attack_turn <= 9.5, "%s: or in an attack (%.1f)" % [label, watch.attack_turn])
	assert_true(not both_ways_open or watch.follow_frames <= 30, "%s: the two that go round do not go the same way one behind the other (%d frames)" % [label, watch.follow_frames])


# --- 1. the middle of the alley ---

# Within 300 play frames of the engage every member stands at a spot and the three spots are as in the open: no two nearer than 100 degrees.
func _surround(label: String, at: Vector3, seeds: Array[int]) -> void:
	for s in seeds:
		var run: Dictionary = await _stage(s, at, 270.0)
		var watch: Watch = run.watch
		await _play(run, 300)
		var spots := watch.together_spots
		var bearings := watch.together_bodies
		var all_stand := watch.together >= 0
		_lines.append("%s seed %d: all three stood at once from frame %d, spots %s, bodies %s, smallest gap between spots %.0f, between bodies %.0f" % [label, s, watch.together, spots, bearings, _min_gap(spots) if spots.size() == 3 else -1.0, _min_gap(bearings) if bearings.size() == 3 else -1.0])
		assert_eq(spots.size(), 3, "%s seed %d: each member has a spot" % [label, s])
		assert_true(all_stand, "%s seed %d: within 300 frames every member stands at its spot" % [label, s])
		assert_true(spots.size() == 3 and _min_gap(spots) >= 100.0, "%s seed %d: the three spots are as in the open: no two nearer than 100 degrees (%.0f; %s)" % [label, s, _min_gap(spots) if spots.size() == 3 else -1.0, spots])
		assert_true(watch.stand_range_off <= 0.5, "%s seed %d: they stand at the ring's range from him (off by %.2f m)" % [label, s, watch.stand_range_off])
		assert_true(bearings.size() == 3 and _min_gap(bearings) >= 90.0, "%s seed %d: and so are the bodies, within the 0.8 m a body may stand off its spot, no two nearer than 90 degrees (%s)" % [label, s, bearings])
		await PackStage.free_walk(self, run.w)


func test_in_the_middle_of_the_alley_the_three_stand_round_him_as_in_the_open() -> void:
	_range(1.4)
	await _surround("middle", MIDDLE, [1, 2, 3])
	_write()


func test_the_same_with_him_off_the_middle_to_either_side() -> void:
	_range(1.4)
	await _surround("middle +0.3", MIDDLE + Vector3(0, 0, 0.3), [1, 2])
	await _surround("middle -0.3", MIDDLE - Vector3(0, 0, 0.3), [1, 2])
	_write()


func test_every_member_every_frame_in_the_middle_keeps_clear_of_him_and_the_walls() -> void:
	_range(1.4)
	for s in [1, 2, 3]:
		var run: Dictionary = await _stage(s, MIDDLE, 270.0, false)
		await _play(run, 700)
		_general("middle seed %d" % s, run.watch)
		var watch: Watch = run.watch
		assert_true(watch.most_changes() <= MOST_SPOT_CHANGES, "middle seed %d: no member's spot changes more than twice in the first 300 frames (%d)" % [s, watch.most_changes()])
		await PackStage.free_walk(self, run.w)
	_write()


# --- 6. off is as before ---

func test_with_pass_range_off_the_middle_is_the_column_and_a_fight_hashes_as_it_did() -> void:
	_range(0.0)
	var run: Dictionary = await _stage(1, MIDDLE, 270.0)
	await _play(run, 300)
	var spots: Array[float] = (run.watch as Watch).spot_bearings()
	var bodies: Array[float] = (run.watch as Watch).bearings()
	_lines.append("off: middle spots %s, bodies %s, smallest gap %.0f" % [spots, bodies, _min_gap(bodies)])
	assert_true(_min_gap(bodies) < 70.0, "with pass_range 0 the three are a column: some two within 70 degrees (%.0f)" % _min_gap(bodies))
	await PackStage.free_walk(self, run.w)
	var h1 := await _fight_hash(1)
	var h2 := await _fight_hash(2)
	_lines.append("off: hash seed 1 %d, seed 2 %d" % [h1, h2])
	assert_eq(h1, OFF_HASH_1, "the Rack Walk fight of seed 1 at pass_range 0 hashes as it did before the rule")
	assert_eq(h2, OFF_HASH_2, "and seed 2")
	_write()


# The hash of a fight on the Rack Walk: the ParryBot against the Pack from the middle of the alley, 900 frames: every frame, each member's
# place to the millimetre, its mode, and his health.
func _fight_hash(seed_number: int) -> int:
	var w: Dictionary = await PackStage.rack_walk(self, seed_number, ParryBot.new(), Vector3(-11.0, 0, -22.5), 270.0, {tough = false})
	var members: Array[Actor] = w.members
	var player: Actor = w.player
	var h := 17
	for f in 900:
		await frames(1)
		for m in members:
			h = (h * 31 + roundi(m.global_position.x * 1000.0)) & 0x7fffffff
			h = (h * 31 + roundi(m.global_position.z * 1000.0)) & 0x7fffffff
			h = (h * 31 + int((m.brain as EnemyBrain).mode)) & 0x7fffffff
		h = (h * 31 + roundi(player.stats.hp)) & 0x7fffffff
	await PackStage.free_walk(self, w)
	return h



# --- 2. against a wall ---

func _wall(label: String, at: Vector3, north: bool) -> void:
	for s in [1, 2]:
		var run: Dictionary = await _stage(s, at, 270.0)
		var watch: Watch = run.watch
		await _play(run, 700)
		_general("%s seed %d" % [label, s], watch, false, true, 0.5)  # (he stands 0.6 m from a wall: so does the spot beside him)
		var spots := watch.together_spots
		var east := 0
		var west := 0
		for m in watch.members:
			var slot := watch.squad.slot_of(m)
			if sin(slot) > 0.3:
				east += 1
			if sin(slot) < -0.3:
				west += 1
		var shut := watch.north_most if north else watch.south_most
		_lines.append("%s seed %d: all three stood at once from frame %d, spots %s, %d east and %d west, the farthest any member got to the shut side of him %.2f m, smallest gap %.0f" % [label, s, watch.together, spots, east, west, shut, _min_gap(spots) if spots.size() == 3 else -1.0])
		assert_true(watch.together >= 0, "%s seed %d: all three stand at their spots at once within 400 frames" % [label, s])
		assert_true(east >= 1 and west >= 1, "%s seed %d: he is flanked: a spot east of him and a spot west (%d, %d)" % [label, s, east, west])
		assert_true(spots.size() == 3 and _min_gap(spots) >= 50.0, "%s seed %d: no two spots nearer than 50 degrees (%s)" % [label, s, spots])
		assert_true(shut <= 0.2, "%s seed %d: nobody is sent through the shut side, between him and the wall (%.2f m)" % [label, s, shut])
		assert_true(watch.most_press() <= MOST_PRESS, "%s seed %d: no press on the wall (%d)" % [label, s, watch.most_press()])
		await PackStage.free_walk(self, run.w)


func test_against_the_north_wall_he_is_flanked_and_nobody_is_sent_through_the_shut_side() -> void:
	_range(1.4)
	await _wall("north wall", NORTH_WALL, true)
	_write()


func test_against_the_south_wall_he_is_flanked_and_nobody_is_sent_through_the_shut_side() -> void:
	_range(1.4)
	await _wall("south wall", SOUTH_WALL, false)
	_write()


# --- 3. the corner and the west end ---

func _end(label: String, at: Vector3, facing: float) -> void:
	for s in [1, 2]:
		var run: Dictionary = await _stage(s, at, facing, false)
		var watch: Watch = run.watch
		await _play(run, 600)
		var bearings := watch.bearings()
		_lines.append("%s seed %d: bearings of the three at the end %s, spots %s, longest press %d" % [label, s, bearings, watch.spot_bearings(), watch.most_press()])
		print("PACK ", _lines[_lines.size() - 1])
		_general("%s seed %d" % [label, s], watch, false, false)
		for m in watch.members:
			assert_true(Vector2(m.global_position.x - at.x, m.global_position.z - at.z).length() < 3.5, "%s seed %d: %s came at him" % [label, s, m.name])
		await PackStage.free_walk(self, run.w)


func test_at_the_loop_lanes_corner_no_member_presses_a_wall() -> void:
	_range(1.4)
	await _end("corner", CORNER, 90.0)
	_write()


func test_at_the_alleys_west_end_no_member_presses_a_wall() -> void:
	_range(1.4)
	await _end("west end", WEST_END, 90.0)
	_write()


# --- 5. he moves along the alley ---

func test_the_surround_goes_with_him_along_the_alley_and_nobody_turns_back_more_than_twice() -> void:
	_range(1.4)
	for s in [1, 2]:
		var run: Dictionary = await _stage(s, MIDDLE, 270.0, false)
		var watch: Watch = run.watch
		var player: Actor = run.w.player
		var walker := TestEncounterWalker.new()
		var points: Array[Vector3] = [MIDDLE + Vector3(6, 0, 0), MIDDLE, MIDDLE + Vector3(0, 0, -1.9), MIDDLE]
		walker.points = points
		player.set_brain(walker)
		var guard := 0
		while not walker.done() and guard < 2500:
			await _play(run, 1)
			guard += 1
		await _play(run, 200)
		var line := ""
		for name: String in watch.back:
			line += "%s turned back %d times; " % [name, watch.back[name]]
		_lines.append("walk seed %d: %d frames, %s" % [s, watch.frame, line])
		print("PACK ", _lines[_lines.size() - 1])
		_general("walk seed %d" % s, watch, false)
		assert_true(walker.done(), "walk seed %d: he walked the whole way" % s)
		assert_true(watch.most_back() <= 2, "walk seed %d: no member turned back on its way round more than twice (%s)" % [s, line])
		for m in watch.members:
			assert_true(Vector2(m.global_position.x - player.global_position.x, m.global_position.z - player.global_position.z).length() < 4.0, "walk seed %d: %s is round him at the end" % [s, m.name])
		await PackStage.free_walk(self, run.w)
	_write()


# --- 7. the open is untouched ---

# The hash of `count` frames in the training yard: the pack (squad over it unless `plain`) against a still player: each foe's place to the
# millimetre, its mode, his health.
func _yard_hash(seed_number: int, plain: bool, count := 600) -> int:
	var run: Dictionary = await PackStage.yard(self, seed_number, ParryBot.new(), {squad = not plain, brain = PackStage.PLAIN_BRAIN if plain else PackStage.PACK_BRAIN, tough = false})
	var h := 17
	for f in count:
		await frames(1)
		for m: Actor in run.members:
			h = (h * 31 + roundi(m.global_position.x * 1000.0)) & 0x7fffffff
			h = (h * 31 + roundi(m.global_position.z * 1000.0)) & 0x7fffffff
			h = (h * 31 + int((m.brain as EnemyBrain).mode)) & 0x7fffffff
		h = (h * 31 + roundi((run.player as Actor).stats.hp)) & 0x7fffffff
	await PackStage.free_yard(self, run)
	return h


## What three ordinary Knuckles (the plain brain, no squad) in the yard hashed to at the base (92b62a8), seeds 1 to 3.
const PLAIN_HASHES: Array[int] = [251290856, 41418822, 1027301729]


func test_in_the_open_the_pack_is_byte_identical_with_the_rule_on_and_an_ordinary_foe_is_as_at_the_base() -> void:
	for s in [1, 2, 3]:
		_range(0.0)
		var off := await _yard_hash(s, false)
		_range(1.4)
		var on := await _yard_hash(s, false)
		var plain := await _yard_hash(s, true)
		_lines.append("yard seed %d: pack hash off %d, on %d; ordinary foes %d" % [s, off, on, plain])
		print("PACK ", _lines[_lines.size() - 1])
		assert_eq(on, off, "yard seed %d: the Pack's frames with pass_range 1.4 are byte-identical to pass_range 0" % s)
		assert_eq(plain, PLAIN_HASHES[s - 1], "yard seed %d: an ordinary foe's frames are those of the base" % s)
	_write()


# --- 9. the chain ---

func test_the_chain_is_still_round_him_clockwise_with_its_gaps_before_and_after_the_ring() -> void:
	_range(1.4)
	for slowed in [false, true]:
		var gaps: Array[int] = []
		var orders_ok := 0
		var orders := 0
		for s in SEEDS:
			var run: Dictionary = await _stage(s, MIDDLE, 270.0, false)
			var squad: Squad = run.w.squad
			var player: Actor = run.w.player
			if slowed:
				squad.slow()
			var starts: Array = []
			var seen := {order = [], bearings = {}}
			for m: Actor in run.w.members:
				m.runner.move_started.connect(func(move: MoveData) -> void:
					if move.kind == MoveData.Kind.ATTACK and move.id == m.def.moveset.get(&"palm"):
						starts.append([squad.chains, Game.play_frames, m.name]))
				(m.brain as EnemyBrain).attack_chosen.connect(func() -> void:
					if seen.order.size() >= 3:
						return
					if seen.order.is_empty():
						for each: Actor in run.w.members:
							seen.bearings[each.name] = rad_to_deg(atan2(each.global_position.x - player.global_position.x, each.global_position.z - player.global_position.z))
					seen.order.append(String(m.name)))
			await _play(run, 1700 if slowed else 1100)
			var by_chain := {}
			for each: Array in starts:
				var list: Array = by_chain.get(each[0], [])
				list.append(each[1])
				by_chain[each[0]] = list
			for chain: int in by_chain:
				var list: Array = by_chain[chain]
				if list.size() >= 3:
					gaps.append(list[1] - list[0])
					gaps.append(list[2] - list[1])
			if seen.order.size() == 3:
				var first: String = seen.order[0]
				var rest: Array = []
				for m: Actor in run.w.members:
					if m.name != first:
						rest.append([fposmod(float(seen.bearings[first]) - float(seen.bearings[m.name]), 360.0), String(m.name)])
				rest.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
				orders += 1
				if seen.order.slice(1) == [rest[0][1], rest[1][1]]:
					orders_ok += 1
			await PackStage.free_walk(self, run.w)
		var total := 0
		for g in gaps:
			total += g
		var mean := float(total) / float(maxi(gaps.size(), 1))
		var want := 120.0 if slowed else 60.0
		_lines.append("chain %s: gap mean %.1f over %d gaps (%s); the order of the first chain clockwise from the first in %d of %d seeds" % ["after the ring" if slowed else "before the ring", mean, gaps.size(), gaps, orders_ok, orders])
		print("PACK ", _lines[_lines.size() - 1])
		assert_true(gaps.size() >= 8, "enough chains (%d gaps)" % gaps.size())
		assert_true(absf(mean - want) <= 12.0, "the mean gap is %.1f, within 12 of %.0f (%s)" % [mean, want, gaps])
		assert_eq(orders_ok, orders, "the first chain goes round him clockwise from the first in every seed")
		assert_true(orders >= 4, "(%d seeds had a whole first chain)" % orders)
	_write()


# --- 11. after the ring ---

func test_after_the_ring_nobody_is_pushed_into_a_wall_and_the_three_come_back_to_their_spots() -> void:
	_range(1.4)
	for s in [1, 2, 3]:
		var run: Dictionary = await _stage(s, MIDDLE, 270.0)
		await _play(run, 300)
		var watch: Watch = run.watch
		var squad: Squad = run.w.squad
		var before := {}
		for m in watch.members:
			before[m.name] = m.global_position
		assert_true(squad.slow(), "(the ring slows the Pack)")
		var fresh := Watch.new(run.w)
		run.watch = fresh
		var most := 0.0
		for f in 390:
			await _play(run, 1)
			if f == 89:
				fresh.together = -1  # (the falter is over: do they stand at their spots again, all three at once?)
			for m in fresh.members:
				most = maxf(most, Vector2(m.global_position.x - (before[m.name] as Vector3).x, m.global_position.z - (before[m.name] as Vector3).z).length())
		_lines.append("after the ring seed %d: nearest a member's centre came to a wall %.2f m, longest press %d, farthest from its place %.2f m, all three at their spots at once from frame %d (the ring at 0)" % [s, fresh.min_wall, fresh.most_press(), most, fresh.together])
		print("PACK ", _lines[_lines.size() - 1])
		assert_true(fresh.most_press() <= MOST_PRESS, "seed %d: nobody presses on a wall after the ring (%d)" % [s, fresh.most_press()])
		assert_true(fresh.min_wall >= 0.3, "seed %d: the stagger pushes nobody into a wall (%.2f m)" % [s, fresh.min_wall])
		assert_true(fresh.together >= 90 and fresh.together <= 390, "seed %d: the three are at their spots again within 300 frames of the stagger's end (%d)" % [s, fresh.together])
		await PackStage.free_walk(self, run.w)
	_write()




