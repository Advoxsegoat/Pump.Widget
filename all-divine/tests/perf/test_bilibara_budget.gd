extends TestCase
## The Bilibara stretch's physics frame, headless (the spec's 3.6 budget as a proxy: the container has no GPU, so the cost of what the
## game does each step is held here and the cost of drawing it in tests/render/test_bilibara_cost.gd). The main scene in the stretch
## (the region's 1,000 pieces, its lamps and shadows, the HUD, the camera) in two plays of the physics step:
##
##   the walk   Abarax on a RouteBrain from the first shrine site, along the street, up the lane and into the yard's centre
##              (about 122 m: 1,400 frames)
##   the fight  three tier I Knuckles set on him in the yard, he walking laps round the yard's centre so that they chase and swing (the
##              stretch's worst: Actor._deflect at work on four bodies, the contact shadows and the three-foe brain)
##
## Each holds the quietest 120 steps' mean, the 99th percentile and the longest step, in the thread's own processor time (FrameMeter:
## see tests/support/frame_meter.gd for why that and not the wall clock). The walk's mean is the plan's 2.0 ms; the fight's is the
## combat budget's headless bound (tests/perf/test_combat_perf.gd, 3.0 ms). The longest step's
## bound is about twice what sixteen runs measured (ten headless, six rendered: the walk's longest 0.6 to 6.4 ms, the fight's 10.8 to 19.2 ms) and under 40 ms (a hitch is what a player feels, and neither the mean nor the
## percentile sees a rare one). A rendered run turns the drawing off while it times (the physics step is the budget, and a minute of software
## drawing is not), so the same bounds hold in both. PERF_REPORT=1 prints both clocks.

const MAIN := "res://main/main.tscn"
const FOE := "res://data/actors/knuckle_1.tres"
const WALK: Array[String] = ["ShrineSite_A", "StreetEast", "LaneMid", "YardEntry", "YardCentre"]
const MOST_WALK_FRAMES := 2400
const FIGHT_FRAMES := 1200
const WALK_MEAN_MS := 2.0
const WALK_P99_MS := 4.0
const WALK_LONGEST_MS := 13.0
const FIGHT_MEAN_MS := 3.0
const FIGHT_P99_MS := 8.0
const FIGHT_LONGEST_MS := 36.0
## The yard's centre, and the laps Abarax walks in the fight (radius, metres).
const CENTRE := Vector3(27.5, 0.0, -65.0)
const LAP := 3.0

var _meter: FrameMeter
var _main: Main


func after_each() -> void:
	RenderingServer.render_loop_enabled = true
	if _meter != null:
		_meter.detach()
	Game.reset()


func _stretch(empty := true) -> Main:
	_meter = FrameMeter.new()  # one for each play: the test object is the same for both
	Game.reset()
	_main = track((load(MAIN) as PackedScene).instantiate()) as Main
	await frames(5)
	_main.enter_stretch()
	if empty:
		StretchQuiet.empty(_main)  # the budget is of the place and of the fight this file sets: the encounters' own foes are a cost of their own (they would fight him on the walk)
	await frames(2)
	# The budget is the physics step's: a rendered run (the render shards) draws no frames while it is timed, as a headless run does not, so
	# that the step is what is held and the run is not a minute of software drawing.
	RenderingServer.render_loop_enabled = false
	return _main


func _marker(name_: String) -> Vector3:
	return (_main.region.find_child(name_, true, false) as Marker3D).global_position


func _report(label: String, held: Dictionary) -> void:
	if OS.get_environment("PERF_REPORT") != "":
		print("PERF %s: %d steps; %s" % [label, held["count"], _meter.both()])


func test_the_walk_across_the_stretch_takes_the_step_no_more_than_two_ms() -> void:
	var main := await _stretch()
	var waypoints: Array[Vector3] = []
	for marker_name in WALK:
		waypoints.append(_marker(marker_name))
	main.player.place(Transform3D(Basis(), waypoints[0]))
	var brain := RouteBrain.new(waypoints.slice(1))
	main.player.set_brain(brain)
	await frames(2)
	_meter.attach(get_tree())
	var taken := 0
	while not brain.done and taken < MOST_WALK_FRAMES:
		await frames(1)
		taken += 1
	await get_tree().process_frame
	_meter.detach()
	var held := _meter.held()
	_report("the walk", held)
	assert_true(brain.done, "Abarax walked to the yard's centre (%d frames)" % taken)
	assert_true(held["count"] >= 600, "timed %d physics steps, 600 at least" % held["count"])
	assert_true(held["mean"] <= WALK_MEAN_MS, "the walk: a physics step takes %.3f ms in the quietest stretch (%s, budget %.1f ms); %s" % [held["mean"], held["basis"], WALK_MEAN_MS, _meter.both()])
	assert_true(held["p99"] <= WALK_P99_MS, "the walk: the 99th percentile of a physics step is %.3f ms (%s, budget %.1f ms); %s" % [held["p99"], held["basis"], WALK_P99_MS, _meter.both()])
	assert_true(held["max"] <= WALK_LONGEST_MS, "the walk: the longest physics step takes %.3f ms (%s, budget %.1f ms): a hitch a player feels; %s" % [held["max"], held["basis"], WALK_LONGEST_MS, _meter.both()])


func test_three_knuckles_in_the_yard_take_the_step_no_more_than_the_combat_budget() -> void:
	var main := await _stretch()
	# He cannot be killed in the minute: a fight with the player gone costs less.
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	var lap: Array[Vector3] = []
	for k in 8:
		for i in 8:
			lap.append(CENTRE + Vector3(LAP, 0.0, 0.0).rotated(Vector3.UP, TAU * float(i) / 8.0))
	main.player.place(Transform3D(Basis(), lap[0]))
	main.player.set_brain(RouteBrain.new(lap))
	var foes: Array[Actor] = []
	for spot: Vector3 in [Vector3(-5.0, 0.0, -4.0), Vector3(5.0, 0.0, -4.0), Vector3(0.0, 0.0, -6.5)]:
		var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
		foe.def = load(FOE) as ActorDef
		foe.position = CENTRE + spot
		main.region.add_child(foe)
		foes.append(foe)
	await frames(2)
	_meter.attach(get_tree())
	await frames(FIGHT_FRAMES)
	await get_tree().process_frame
	_meter.detach()
	var alive := 0
	for foe in foes:
		if not foe.dead:
			alive += 1
	var held := _meter.held()
	_report("three Knuckles", held)
	var mean_budget := FIGHT_MEAN_MS
	assert_eq(alive, 3, "the three foes were still there at the end: a fight with them gone costs less")
	assert_true(held["count"] >= FIGHT_FRAMES, "timed %d physics steps" % held["count"])
	assert_true(held["mean"] <= mean_budget, "three Knuckles: a physics step takes %.3f ms in the quietest stretch (%s, budget %.1f ms); %s" % [held["mean"], held["basis"], mean_budget, _meter.both()])
	assert_true(held["p99"] <= FIGHT_P99_MS, "three Knuckles: the 99th percentile of a physics step is %.3f ms (%s, budget %.1f ms); %s" % [held["p99"], held["basis"], FIGHT_P99_MS, _meter.both()])
	assert_true(held["max"] <= FIGHT_LONGEST_MS, "three Knuckles: the longest physics step takes %.3f ms (%s, budget %.1f ms): a hitch a player feels; %s" % [held["max"], held["basis"], FIGHT_LONGEST_MS, _meter.both()])


# The walk of the first test with every encounter live: the foes stand in as he nears, wake, and come at him, and he does not fight back. He is kept
# alive by his own hit points set to 1e9 on the test's side (as the fight's are); nothing else is changed. Held to the fight's bounds, since foes
# are in play. If the foes block the route, the 2400 frames from the same start are what is measured and the test says where he got to.
func test_the_walk_across_the_stretch_with_the_towns_foes_live_takes_the_fights_step() -> void:
	var main := await _stretch(false)
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	var waypoints: Array[Vector3] = []
	for marker_name in WALK:
		waypoints.append(_marker(marker_name))
	main.player.place(Transform3D(Basis(), waypoints[0]))
	var brain := RouteBrain.new(waypoints.slice(1))
	main.player.set_brain(brain)
	await frames(2)
	_meter.attach(get_tree())
	var taken := 0
	var standing: Array[int] = []  # how many foes stand after each step, and how many of them are not idle
	var fighting: Array[int] = []
	var seen_foes := {}
	while not brain.done and taken < MOST_WALK_FRAMES:
		await frames(1)
		taken += 1
		var foes := main.stretch.encounters.all_foes()
		standing.append(foes.size())
		var busy := 0
		for foe in foes:
			seen_foes[foe.get_instance_id()] = true
			if (foe.brain as EnemyBrain).mode != EnemyBrain.Mode.IDLE:
				busy += 1
		fighting.append(busy)
	await get_tree().process_frame
	_meter.detach()
	var held := _meter.held()
	_report("the walk with the foes live", held)
	var steps := _meter.steps()
	var order: Array[int] = []
	for i in steps.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return steps[a] > steps[b])
	var offset := steps.size() - standing.size()  # the steps before the first counted frame
	var slow := []
	for i in mini(5, order.size()):
		var at := order[i] - offset
		if at >= 1 and at < standing.size():
			slow.append("%.2f ms (frame %d: foes %d->%d, not idle %d, streaming tick %s)" % [steps[order[i]] / 1000.0, at, standing[at - 1], standing[at], fighting[at], str(at % 15 == 0)])
		else:
			slow.append("%.2f ms (step %d, before the walk's first frame)" % [steps[order[i]] / 1000.0, order[i]])
	print("PERF live walk: %s; got to waypoint %d of %d in %d frames (done %s); %d different foes stood; at most %d not idle; slowest: %s" % [
			_meter.both(), brain.index, waypoints.size() - 1, taken, str(brain.done), seen_foes.size(), fighting.max() if not fighting.is_empty() else 0, "; ".join(slow)])
	assert_true(brain.done or taken >= MOST_WALK_FRAMES, "he walked the route or the frames ran out")
	assert_true(held["count"] >= 600, "timed %d physics steps, 600 at least" % held["count"])
	assert_true(seen_foes.size() > 0, "the town's foes stood in on the walk")
	assert_true(held["mean"] <= FIGHT_MEAN_MS, "the live walk: a physics step takes %.3f ms in the quietest stretch (%s, budget %.1f ms); %s" % [held["mean"], held["basis"], FIGHT_MEAN_MS, _meter.both()])
	assert_true(held["p99"] <= FIGHT_P99_MS, "the live walk: the 99th percentile of a physics step is %.3f ms (%s, budget %.1f ms); %s" % [held["p99"], held["basis"], FIGHT_P99_MS, _meter.both()])
	assert_true(held["max"] <= FIGHT_LONGEST_MS, "the live walk: the longest physics step takes %.3f ms (%s, budget %.1f ms); %s" % [held["max"], held["basis"], FIGHT_LONGEST_MS, _meter.both()])


# F3 systems Task 6: the Hand's Pack on him in the Rack Walk (the squad's slots, its looks at the circle and its chain, the three tier II
# Knuckles' brains, in an alley 5 m wide): held to the fight's bounds, the same as three Knuckles in the yard. Only the Pack stands (the
# town's other foes would be a cost of their own); he walks short laps in the alley's middle, a tough one, so that they ring him, chase and
# swing for the minute. A fixed number of frames from the moment all three fight him.
func test_the_pack_on_him_in_the_rack_walk_takes_the_fights_step() -> void:
	var main := await _stretch(false)
	StretchQuiet.only(main, &"hands_pack")
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	var lap: Array[Vector3] = []
	for k in 8:
		for i in 8:
			lap.append(Vector3(-11.0, 0.0, -22.5) + Vector3(1.4, 0.0, 0.0).rotated(Vector3.UP, TAU * float(i) / 8.0))
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), lap[0]))
	main.player.set_brain(RouteBrain.new(lap))
	var host := main.stretch.encounters
	var guard := 0
	while guard < 300 and host.foes(&"hands_pack").size() < 3:
		await frames(1)
		guard += 1
	for foe in host.foes(&"hands_pack"):
		(foe.brain as EnemyBrain).engage_now()
	await frames(60)
	_meter.attach(get_tree())
	await frames(FIGHT_FRAMES)
	await get_tree().process_frame
	_meter.detach()
	var alive := 0
	var chains := 0
	var squad := host.squad(&"hands_pack")
	if squad != null:
		chains = squad.chains
	for foe in host.foes(&"hands_pack"):
		alive += 0 if foe.dead else 1
	var held := _meter.held()
	_report("the Pack in the Rack Walk", held)
	print("PERF the Pack on him: %s; %d chains; %d alive" % [_meter.both(), chains, alive])
	assert_eq(alive, 3, "the three were still there at the end")
	assert_true(chains >= 2, "they chained (%d chains)" % chains)
	assert_true(held["count"] >= FIGHT_FRAMES, "timed %d physics steps" % held["count"])
	assert_true(held["mean"] <= FIGHT_MEAN_MS, "the Pack: a physics step takes %.3f ms in the quietest stretch (%s, budget %.1f ms); %s" % [held["mean"], held["basis"], FIGHT_MEAN_MS, _meter.both()])
	assert_true(held["p99"] <= FIGHT_P99_MS, "the Pack: the 99th percentile of a physics step is %.3f ms (%s, budget %.1f ms); %s" % [held["p99"], held["basis"], FIGHT_P99_MS, _meter.both()])
	assert_true(held["max"] <= FIGHT_LONGEST_MS, "the Pack: the longest physics step takes %.3f ms (%s, budget %.1f ms): a hitch a player feels; %s" % [held["max"], held["basis"], FIGHT_LONGEST_MS, _meter.both()])


# The alley round: the same fight with him standing in the middle of the alley, the surround (pass_range 1.4: the data's) in force.
func test_the_pack_surrounding_him_in_the_middle_of_the_alley_takes_the_fights_step() -> void:
	var main := await _stretch(false)
	StretchQuiet.only(main, &"hands_pack")
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	# he stands in the middle of the alley (the Pack goes round him at the walls: the squad's looks at the nearer ranges, the passes)
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-14.0, 0.0, -22.5)))
	main.player.set_brain(Brain.new())
	var host := main.stretch.encounters
	var guard := 0
	while guard < 300 and host.foes(&"hands_pack").size() < 3:
		await frames(1)
		guard += 1
	for foe in host.foes(&"hands_pack"):
		(foe.brain as EnemyBrain).engage_now()
	await frames(60)
	_meter.attach(get_tree())
	await frames(FIGHT_FRAMES)
	await get_tree().process_frame
	_meter.detach()
	var alive := 0
	var chains := 0
	var squad := host.squad(&"hands_pack")
	if squad != null:
		chains = squad.chains
	for foe in host.foes(&"hands_pack"):
		alive += 0 if foe.dead else 1
	var held := _meter.held()
	_report("the Pack round him in the alley", held)
	print("PERF the Pack round him in the middle of the alley: %s; %d chains; %d alive" % [_meter.both(), chains, alive])
	assert_eq(alive, 3, "the three were still there at the end")
	assert_true(chains >= 2, "they chained (%d chains)" % chains)
	assert_true(held["count"] >= FIGHT_FRAMES, "timed %d physics steps" % held["count"])
	assert_true(held["mean"] <= FIGHT_MEAN_MS, "the Pack: a physics step takes %.3f ms in the quietest stretch (%s, budget %.1f ms); %s" % [held["mean"], held["basis"], FIGHT_MEAN_MS, _meter.both()])
	assert_true(held["p99"] <= FIGHT_P99_MS, "the Pack: the 99th percentile of a physics step is %.3f ms (%s, budget %.1f ms); %s" % [held["p99"], held["basis"], FIGHT_P99_MS, _meter.both()])
	assert_true(held["max"] <= FIGHT_LONGEST_MS, "the Pack: the longest physics step takes %.3f ms (%s, budget %.1f ms): a hitch a player feels; %s" % [held["max"], held["basis"], FIGHT_LONGEST_MS, _meter.both()])
