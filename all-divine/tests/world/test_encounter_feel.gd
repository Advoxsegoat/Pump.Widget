extends TestCase
## Nothing pops, nothing hitches, nothing sticks (the owner's first rule; the brief's section g). Foes placed as encounters stand in and
## out of the world as the player walks; here is what he sees of it, and what it costs. The game's own scene (Main with the stretch, the
## real camera), with one encounter at a time standing (StretchQuiet.only) so that a walk past the others is not in the way.
##
## - A foe never appears or vanishes in the picture: the frame an encounter stands in or out, every body of it is outside the 640 x 360
##   picture by a margin, walked toward and away from two sides each for street_pair and rack_keeper.

const MAIN := "res://main/main.tscn"
const DIR := "user://save_test/encounter_feel"
## How far outside the picture (pixels of the 640 x 360, measured at the box round a foe: 1.2 m across, 2.6 m tall) a foe is the frame it
## stands in or out.
const MARGIN_PX := 120.0
## The same at a shrine, with the camera not leaning (no lock after a rest): a foe that stands in is at least this far outside.
const SHRINE_MARGIN_PX := 30.0
## The walks: encounter, name, and the way he goes (the last point is where he turns back, and he comes back the same way).
const WALKS := [
	[&"street_pair", "from the east along the street", [Vector3(32.3, 0, 0), Vector3(12, 0, 0)]],
	[&"street_pair", "from the north along the Rack Walk", [Vector3(29.5, 0, -22.5), Vector3(-10, 0, -22.5)]],
	[&"rack_keeper", "from the west along the street", [Vector3(-35, 0, 0), Vector3(8, 0, 0)]],
	[&"rack_keeper", "from the north down the lane", [Vector3(27.5, 0, -68), Vector3(27.5, 0, -33)]],
	# Task 6: the Pack, walked at along the Rack Walk from the lane's mouth (it stands in 27 m from the first post and sees him at 12).
	[&"hands_pack", "from the east along the Rack Walk", [Vector3(29.5, 0, -22.5), Vector3(0, 0, -22.5)]],
]


## A brain that walks the stick toward each point in turn and then stands.
class Walker extends Brain:
	var points: Array[Vector3] = []
	var at := 0
	var sprint := false  # holds the sprint (a foe hears one that sprints, from whichever side)

	func think(actor: Actor, _delta: float) -> Intent:
		var intent := Intent.new()
		if sprint:
			intent.held = [Actor.SPRINT_ACTION]
		while at < points.size():
			var flat := Vector2(points[at].x - actor.global_position.x, points[at].z - actor.global_position.z)
			if flat.length() < 0.9:
				at += 1
				continue
			intent.move = flat.normalized()
			break
		return intent

	func done() -> bool:
		return at >= points.size()


func before_each() -> void:
	_clean()
	Game.reset()


func after_each() -> void:
	InputFeed.release()
	Game.reset()
	_clean()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(name))
	DirAccess.remove_absolute(DIR)


# The game's scene with a new game in the stretch and `id` its only encounter; he stands at `start`.
func _game(id: StringName, start: Vector3) -> Main:
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "new"
	track(main)
	await frames(3)
	StretchQuiet.only(main, id)
	main.player.place(Transform3D(Basis(), start))
	main.camera_rig.snap_now()
	await frames(2)
	return main


# Whether `at` is floor (a ray down from just above it meets ground at the height of the floor).
func _ground(main: Main, at: Vector3) -> bool:
	var space := main.region.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.05, at - Vector3.UP * 0.5, Layers.IK_SURFACE))
	return not hit.is_empty() and absf((hit["position"] as Vector3).y) < 1e-3


# How far outside the picture the box round a foe at `at` is, in pixels of the 640 x 360 (negative: by how much it is inside).
func _gap(main: Main, at: Vector3) -> float:
	var camera := main.camera_rig.camera
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var seen := false
	for dx in [-0.6, 0.6]:
		for dz in [-0.6, 0.6]:
			for y in [0.0, 2.6]:
				var point := at + Vector3(dx, y, dz)
				if camera.is_position_behind(point):
					continue
				var px := camera.unproject_position(point)
				low = low.min(px)
				high = high.max(px)
				seen = true
	if not seen:
		return INF
	var picture := Rect2(Vector2.ZERO, Vector2(PixelSnap.INTERNAL))
	var gap_x := maxf(picture.position.x - high.x, low.x - picture.end.x)
	var gap_y := maxf(picture.position.y - high.y, low.y - picture.end.y)
	return maxf(gap_x, gap_y)


# Walks him along `way` and back, every frame; returns {in, out, worst: the least gap of any foe at any of those frames, where}.
func _walk(main: Main, id: StringName, way: Array) -> Dictionary:
	var host := main.stretch.encounters
	var enc := Registry.fetch(&"stretch", id) as EncounterDef
	var seen := {ins = 0, outs = 0, worst = INF, where = ""}
	var posts: Array[Vector3] = []
	for placement in enc.placements:
		posts.append(placement.at)
	var check := func(what: String) -> void:
		for post in posts:
			var gap := _gap(main, post)
			if gap < seen.worst:
				seen.worst = gap
				seen.where = "%s at player %s, post %s" % [what, main.player.global_position.snapped(Vector3.ONE * 0.1), post]
	var walker := Walker.new()
	var points: Array[Vector3] = [way[1], way[0]]
	walker.points = points
	main.player.set_brain(walker)
	var was := host.stands(id)
	var guard := 0
	var after := 0
	while (not walker.done() or after < 20) and guard < 4000:
		if walker.done():
			after += 1
		await get_tree().physics_frame
		await get_tree().process_frame
		var now := host.stands(id)
		if now != was:
			seen["ins" if now else "outs"] += 1
			check.call("stood in" if now else "stood out")
			was = now
		guard += 1
	assert_true(walker.done(), "he walked the whole way (%d frames)" % guard)
	return seen


func test_a_foe_is_never_in_the_picture_the_frame_it_stands_in_or_out() -> void:
	for walk: Array in WALKS:
		var id: StringName = walk[0]
		var way: Array = walk[2]
		var main: Main = await _game(id, way[0])
		assert_false(main.stretch.encounters.stands(id), "%s %s: it does not stand where he starts" % [id, walk[1]])
		var seen: Dictionary = await _walk(main, id, way)
		print("FEEL pictures %s %s: in %d, out %d, least gap %.0f px (%s)" % [id, walk[1], seen.ins, seen.outs, seen.worst, seen.where])
		assert_true(seen.ins >= 1, "%s %s: it stood in as he came" % [id, walk[1]])
		assert_true(seen.worst >= MARGIN_PX, "%s %s: outside the picture by %d px or more at its change (least %.0f: %s)" % [id, walk[1], MARGIN_PX, seen.worst, seen.where])
		main.queue_free()
		await frames(2)


# The press that rests reaches two metres from the plinth, and the camera is where he stands: from every place of ground within that
# reach, every post of an encounter that would stand in (its centre within the spawn radius) is outside the picture by a margin, so that
# the foes that stand in a quarter second after a rest are not seen to appear. (The plan's 12 m from the respawn is the middle of the
# reach: the picture ends within about ten metres of him, and he can press two metres from the middle.) The camera has no lean after a
# rest: no lock.
func test_no_post_is_in_the_picture_from_anywhere_a_rest_can_be_pressed() -> void:
	Game.reset()
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "new"
	track(main)
	await frames(3)
	var run := main.stretch
	var worst := INF
	for shrine: ShrineDef in run.def.shrines:
		var spots: Array[Vector3] = [shrine.respawn, shrine.plinth]
		for k in 36:
			for ring in [1.0, 1.5, 2.0]:
				spots.append(shrine.plinth + Vector3(shrine.radius * ring / 2.0, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 36.0))
		var tried := 0
		var worst_here := INF
		for spot in spots:
			# (a spot he can stand on: past a wall, or in the plinth, he cannot)
			main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(shrine.respawn_yaw_deg)), spot))
			await frames(1)
			if not _ground(main, spot) or (main.player.global_position - spot).length() > 0.05:
				continue
			main.camera_rig.snap_now()
			tried += 1
			for enc in run.def.encounters:
				if Vector2(spot.x - enc.centre().x, spot.z - enc.centre().z).length() > enc.spawn_radius:
					continue
				for placement in enc.placements:
					var gap := _gap(main, placement.at)
					worst = minf(worst, gap)
					if gap < worst_here:
						worst_here = gap
						print("FEEL rest at %s from %s: %s post %s is %.1f m away, gap %.0f px" % [shrine.id, spot.snapped(Vector3.ONE * 0.1), enc.id, placement.at, Vector2(spot.x - placement.at.x, spot.z - placement.at.z).length(), gap])
		assert_true(tried >= 20, "%s: he could rest from %d places" % [shrine.id, tried])
	assert_true(worst >= SHRINE_MARGIN_PX, "least gap %.0f px (every post of an encounter near enough to stand in, from every place he can rest)" % worst)


# The same with the real chain: he rests, the foes are taken away, and a quarter second later the ones that stand in are outside the picture.
func test_the_foes_that_stand_in_after_a_rest_are_outside_the_picture() -> void:
	Game.reset()
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "new"
	track(main)
	await frames(3)
	var run := main.stretch
	for shrine: ShrineDef in run.def.shrines:
		main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(shrine.respawn_yaw_deg)), shrine.respawn))
		main.camera_rig.snap_now()
		await frames(2)
		run.rest(shrine)
		assert_eq(run.encounters.all_foes().size(), 0, "%s: the rest takes every foe away" % shrine.id)
		await frames(20)
		assert_true(run.encounters.all_foes().size() >= 1, "%s: and some stand in again" % shrine.id)
		for foe in run.encounters.all_foes():
			assert_true(_gap(main, foe.global_position) >= SHRINE_MARGIN_PX, "%s: %s stands in outside the picture (%.0f px)" % [shrine.id, foe.name, _gap(main, foe.global_position)])


# --- what a foe does: it wakes and comes, it goes home and turns to its post ---

# One frame of a foe as the player's eye sees it: where, which way it faces (yaw, degrees), how fast it goes and which way it goes.
func _sample(foe: Actor) -> Dictionary:
	var face := foe.facing()
	return {at = foe.global_position, yaw = rad_to_deg(atan2(face.x, face.z))}


# The least angle between two yaws, degrees.
func _turn(a: float, b: float) -> float:
	return absf(wrapf(b - a, -180.0, 180.0))


# Velocity (m/s, flat) and facing between two samples, and the angle between the way it goes and the way it faces, degrees.
func _motion(before: Dictionary, now: Dictionary) -> Dictionary:
	var step := (now.at as Vector3) - (before.at as Vector3)
	var v := Vector2(step.x, step.z) * 60.0
	var f := Vector2(sin(deg_to_rad(now.yaw)), cos(deg_to_rad(now.yaw)))
	var off := 0.0 if v.length() < 0.2 else absf(rad_to_deg(f.angle_to(v)))
	return {speed = v.length(), forward = v.dot(f), off = off, dyaw = _turn(before.yaw, now.yaw), jump = step.length()}


# The most a foe may move in a frame (jog 5.5 m/s is 0.092) and turn in a frame (the locomotion's 6 degrees) for it not to be a snap.
const MOST_STEP := 0.11
const MOST_TURN := 6.5


# Plays a foe's frames from `start` (a Callable that says it has begun) for `frames_after` more once `stop` says so; returns the numbers
# {step, turn, back, count, samples}: the worst step, worst turn per frame, worst speed backward along its facing (m/s).
func _watch(foe: Actor, begun: Callable, finished: Callable, extra: int, limit: int) -> Dictionary:
	var seen := {step = 0.0, turn = 0.0, back = 0.0, count = 0, ended = false, yaws = []}
	var previous := _sample(foe)
	var begun_at := -1
	var done_at := -1
	for f in limit:
		await frames(1)
		var now := _sample(foe)
		if begun_at < 0 and begun.call():
			begun_at = f
		if begun_at >= 0:
			var m := _motion(previous, now)
			seen.step = maxf(seen.step, m.jump)
			seen.turn = maxf(seen.turn, m.dyaw)
			seen.back = minf(seen.back, m.forward)
			seen.count += 1
			seen.yaws.append(now.yaw)
			if done_at < 0 and finished.call():
				done_at = f
			if done_at >= 0 and f >= done_at + extra:
				seen.ended = true
				break
		previous = now
	return seen


func test_a_sleeper_wakes_and_turns_and_comes_without_a_snap() -> void:
	# Coming down the lane from the north he wakes at 6 m with his back to the player: a half turn to make.
	var main: Main = await _game(&"lane_north", Vector3(27.5, 0, -66))
	await frames(20)
	var foe := main.stretch.encounters.foes(&"lane_north")[0]
	var brain := foe.brain as EnemyBrain
	var walker := Walker.new()
	var points: Array[Vector3] = [Vector3(27.5, 0, -52)]
	walker.points = points
	main.player.set_brain(walker)
	var seen: Dictionary = await _watch(foe, func() -> bool: return not brain.asleep, func() -> bool: return true, 90, 600)
	print("FEEL wake: worst step %.3f m, worst turn %.1f deg/frame, worst backward %.1f m/s, over %d frames" % [seen.step, seen.turn, seen.back, seen.count])
	assert_true(seen.ended, "he woke and was watched 90 frames")
	assert_true(seen.step <= MOST_STEP, "he never moves more than %.2f m in a frame (%.3f)" % [MOST_STEP, seen.step])
	assert_true(seen.turn <= MOST_TURN, "he turns at most %.1f degrees a frame, no snap (%.1f)" % [MOST_TURN, seen.turn])
	var toward := rad_to_deg(atan2(main.player.global_position.x - foe.global_position.x, main.player.global_position.z - foe.global_position.z))
	assert_true(_turn(seen.yaws.back(), toward) < 25.0, "and he faces the player 1.5 s after (%.0f degrees off)" % _turn(seen.yaws.back(), toward))
	assert_true(seen.back > -2.0, "and goes backward no faster than 2 m/s while he turns (%.1f)" % seen.back)
	assert_true((foe.global_position - main.player.global_position).length() < 5.5, "he has come toward the player")


func test_a_foe_that_goes_home_walks_and_turns_to_his_post_over_a_few_frames() -> void:
	# The player stands west of the post, so the foe comes out west and returns east; his post faces west (270): a half turn on arriving.
	var main: Main = await _game(&"street_pair", Vector3(-22, 0, -1.5))
	await frames(20)
	var foe := main.stretch.encounters.foes(&"street_pair")[0]
	var brain := foe.brain as EnemyBrain
	brain.leash = 2.5
	main.player.set_brain(Brain.new())
	brain.engage_now()
	var arrived := [false]
	brain.arrived_home.connect(func() -> void: arrived[0] = true)
	var seen: Dictionary = await _watch(foe, func() -> bool: return brain.going_home(), func() -> bool: return arrived[0], 60, 900)
	print("FEEL home: worst step %.3f m, worst turn %.1f deg/frame, worst backward %.1f m/s, over %d frames" % [seen.step, seen.turn, seen.back, seen.count])
	assert_true(seen.ended and arrived[0], "he walked home and was watched 60 frames after arriving")
	assert_true(seen.step <= MOST_STEP, "no step over %.2f m in a frame: he walks, he does not snap (%.3f)" % [MOST_STEP, seen.step])
	assert_true(seen.turn <= MOST_TURN, "no turn over %.1f degrees in a frame (%.1f)" % [MOST_TURN, seen.turn])
	assert_true(seen.back > -2.0, "and no sliding backward over 2 m/s while he turns to go (%.1f)" % seen.back)
	assert_true((foe.global_position - (brain.home as Vector3)).length() < 0.8, "he is at his post (%.2f m)" % (foe.global_position - (brain.home as Vector3)).length())
	var want := rad_to_deg(float(brain.home_facing))
	assert_true(_turn(seen.yaws.back(), want) < 5.0, "and faces as it says (%.1f degrees off)" % _turn(seen.yaws.back(), want))
	# over a few frames: within 0.75 s of arriving, not on the frame
	var last: Array = seen.yaws
	var tail: Array = last.slice(last.size() - 60)
	assert_true(_turn(tail[0], want) > 5.0 or _turn(tail[0], tail.back()) < 1.0, "the turn is not all on one frame")


# --- a foe that has just engaged turns before it runs ---

# The most speed (m/s) a foe that has just engaged may have against its facing, and the frames it may take to be within a few degrees.
const MOST_AGAINST := 0.2


# Plays a foe from the frame it engages to its first contact (within 2.2 m of the player, flat), and gives the numbers:
# {frames to contact, worst speed against its facing (m/s), worst turn per frame (degrees), worst step (m), facing off the player at the engage (degrees), ended}.
func _engage_run(main: Main, foe: Actor, brain: EnemyBrain, limit: int) -> Dictionary:
	var engaged := [false]
	brain.engaged.connect(func() -> void: engaged[0] = true)
	var seen := {frames = 0, against = 0.0, turn = 0.0, step = 0.0, off = 0.0, ended = false}
	var previous := _sample(foe)
	var started := false
	for f in limit:
		await frames(1)
		var now := _sample(foe)
		if engaged[0] and not started:
			started = true
			var to := main.player.global_position - foe.global_position
			seen.off = _turn(now.yaw, rad_to_deg(atan2(to.x, to.z)))
		if started:
			var m := _motion(previous, now)
			seen.frames += 1
			seen.against = maxf(seen.against, -m.forward)
			seen.turn = maxf(seen.turn, m.dyaw)
			seen.step = maxf(seen.step, m.jump)
			var flat := main.player.global_position - foe.global_position
			if Vector2(flat.x, flat.z).length() <= 2.2:
				seen.ended = true
				break
		previous = now
	return seen


func _assert_turns_then_runs(seen: Dictionary, what: String) -> void:
	assert_true(seen.ended, "%s: he reached the player" % what)
	assert_true(seen.against <= MOST_AGAINST, "%s: at most %.1f m/s against his facing from the engage to the contact (%.2f)" % [what, MOST_AGAINST, seen.against])
	assert_true(seen.turn <= MOST_TURN, "%s: he turns at most %.1f degrees a frame, no snap (%.1f)" % [what, MOST_TURN, seen.turn])
	assert_true(seen.step <= MOST_STEP, "%s: no step over %.2f m in a frame (%.3f)" % [what, MOST_STEP, seen.step])


func test_a_woken_sleeper_turns_before_it_runs() -> void:
	var main: Main = await _game(&"lane_north", Vector3(27.5, 0, -66))
	await frames(20)
	var foe := main.stretch.encounters.foes(&"lane_north")[0]
	var brain := foe.brain as EnemyBrain
	var walker := Walker.new()
	var points: Array[Vector3] = [Vector3(27.5, 0, -52)]
	walker.points = points
	main.player.set_brain(walker)
	var seen: Dictionary = await _engage_run(main, foe, brain, 900)
	print("FEEL engage (sleeper): %d frames to contact, worst against %.2f m/s, worst turn %.1f deg/frame, worst step %.3f m, back to the player by %.0f deg" % [seen.frames, seen.against, seen.turn, seen.step, seen.off])
	_assert_turns_then_runs(seen, "the woken sleeper")
	assert_true(seen.off > 100.0, "he had his back to the player when he woke (%.0f degrees off)" % seen.off)


func test_a_foe_at_its_post_approached_from_behind_turns_before_it_runs() -> void:
	# The street pair's posts face west (270 degrees); the player comes from the east, behind them.
	var main: Main = await _game(&"street_pair", Vector3(8, 0, -1.5))
	await frames(20)
	var foe := main.stretch.encounters.foes(&"street_pair")[0]
	var brain := foe.brain as EnemyBrain
	var walker := Walker.new()
	walker.sprint = true  # from behind he does not see the player, he hears one who sprints within 6 m
	var points: Array[Vector3] = [Vector3(-9.5, 0, -1.5), Vector3(-9.5, 0, -9)]
	walker.points = points
	main.player.set_brain(walker)
	var seen: Dictionary = await _engage_run(main, foe, brain, 900)
	print("FEEL engage (awake at its post): %d frames to contact, worst against %.2f m/s, worst turn %.1f deg/frame, worst step %.3f m, back to the player by %.0f deg" % [seen.frames, seen.against, seen.turn, seen.step, seen.off])
	_assert_turns_then_runs(seen, "the foe at its post")


# The Pack from the loop lane: the way to it from the first shrine. It stands in while he is at the shrine, outside the picture, and
# nothing of it stands in or out while he walks up the lane toward it.
func test_the_pack_stands_in_out_of_the_picture_while_he_is_at_the_first_shrine_and_not_again_up_the_loop_lane() -> void:
	var main: Main = await _game(&"hands_pack", Vector3(-36.1, 0, -3.1))
	var host := main.stretch.encounters
	await frames(40)
	assert_true(host.stands(&"hands_pack"), "it stood in while he stood at the shrine (27 m from its centre)")
	var enc := Registry.fetch(&"stretch", &"hands_pack") as EncounterDef
	for placement in enc.placements:
		assert_true(_gap(main, placement.at) >= MARGIN_PX, "post %s is %.0f px outside the picture from the shrine" % [placement.at, _gap(main, placement.at)])
	for door in main.stretch.gates:
		door.open(false)
	main.player.place(Transform3D(Basis(), Vector3(-32.5, 0, -6.5)))
	main.camera_rig.snap_now()
	var walker := Walker.new()
	var points: Array[Vector3] = [Vector3(-32.5, 0, -14.0), Vector3(-32.5, 0, -6.5)]
	walker.points = points
	main.player.set_brain(walker)
	var changes := 0
	var was := host.stands(&"hands_pack")
	var guard := 0
	while not walker.done() and guard < 2000:
		await get_tree().physics_frame
		var now := host.stands(&"hands_pack")
		changes += 1 if now != was else 0
		was = now
		guard += 1
	assert_true(walker.done(), "he walked up the lane and back (%d frames)" % guard)
	assert_eq(changes, 0, "and the Pack did not stand in or out on the way")

