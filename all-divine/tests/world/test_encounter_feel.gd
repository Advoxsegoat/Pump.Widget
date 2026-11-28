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
]


## A brain that walks the stick toward each point in turn and then stands.
class Walker extends Brain:
	var points: Array[Vector3] = []
	var at := 0

	func think(actor: Actor, _delta: float) -> Intent:
		var intent := Intent.new()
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
