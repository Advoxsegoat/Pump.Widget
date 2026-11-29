extends TestCase
## What the frames an encounter stands in cost (the brief's section g: nothing hitches). The physics step of the frames on which foes are
## made, ten encounters' worth, against the stretch's own budget: a fight's step (three Knuckles on him, tests/perf/test_bilibara_budget.gd)
## is held to a 99th percentile of 8 ms. The main scene in the stretch, headless, in the thread's own processor time (FrameMeter). The
## encounters measured are the heaviest the town has: street_pair alone (two foes), and street_pair with loop_straggler (three foes, from
## the place by the first shrine where both are within thirty metres). The host makes one foe on each frame (the actor's own _ready takes
## about two milliseconds), so a step is marked when the count of foes standing rose in it, and it must be a single foe that rose.
## PERF_REPORT=1 prints every step.

const MAIN := "res://main/main.tscn"
## The most a frame on which a foe is made may take: the fight's 99th percentile bound. (A fight's step measures 1.9 ms on average, 2.7 at
## the 99th percentile and 7.3 at the longest; a foe made on a frame takes that frame to 4.3 to 6.3 ms; two made on one frame took 5.2 to 5.7
## and three 6.8 to 10.1: the third is the hitch the host's one-a-frame rule is for.)
const MOST_SPAWN_MS := 8.0
const SPAWNS := 10

var _meter: FrameMeter


func after_each() -> void:
	RenderingServer.render_loop_enabled = true
	if _meter != null:
		_meter.detach()
	Game.reset()


func get_expected(id: StringName) -> int:
	return (Registry.fetch(&"stretch", id) as EncounterDef).placements.size()


# Ten times: he is far (the encounters are away), then near (they stand in, in a frame we mark). Returns the cpu time of each of those
# frames in ms and what the quiet frames between cost, {spawn: Array[float], foes: Array[int], quiet: Dictionary}.
func _spawn_steps(far: Vector3, near: Vector3, ids: Array[StringName]) -> Dictionary:
	Game.reset()
	_meter = FrameMeter.new()
	var main := track((load(MAIN) as PackedScene).instantiate()) as Main
	await frames(5)
	main.enter_stretch(true)
	await frames(2)
	StretchQuiet.keep(main, ids)  # the others (the watch a few metres from the street) would be standing and fighting him
	var host := main.stretch.encounters
	var marks: Array[int] = []
	var made: Array[int] = []
	var stood := [0]
	var watch := func() -> void:
		var count := 0
		for id in ids:
			count += host.foes(id).size()
		if count > stood[0] and _meter != null and not _meter.cpu.is_empty():
			marks.append(_meter.cpu.size())  # (this step: the meter's own handler, connected after, closes it)
			made.append(count - stood[0])
		stood[0] = count
	get_tree().process_frame.connect(watch)
	RenderingServer.render_loop_enabled = false
	main.player.set_brain(Brain.new())
	_meter.attach(get_tree())
	for i in SPAWNS:
		main.player.place(Transform3D(Basis(), far))
		var guard := 0
		while guard < 60 and ids.any(func(id: StringName) -> bool: return host.stands(id)):
			await frames(1)
			guard += 1
		await frames(20)  # away, and quiet
		main.player.place(Transform3D(Basis(), near))
		guard = 0
		while guard < 60 and not ids.all(func(id: StringName) -> bool: return host.foes(id).size() == (get_expected(id))):
			await frames(1)
			guard += 1
		await frames(3)
	await get_tree().process_frame
	_meter.detach()
	get_tree().process_frame.disconnect(watch)
	var steps := _meter.steps()
	main.queue_free()  # (a run is alone in the world: the next one starts on a new game)
	await frames(3)
	var spawn: Array[float] = []
	var quiet := PackedInt32Array()
	for k in steps.size():
		if marks.has(k):
			spawn.append(steps[k] / 1000.0)
		elif k > 30:
			quiet.append(steps[k])
	quiet.sort()
	if OS.get_environment("PERF_REPORT") != "":
		print("PERF spawn steps %s ms; foes made %s; quiet median %.2f ms, p99 %.2f" % [spawn, made, quiet[quiet.size() / 2] / 1000.0, quiet[ceili(0.99 * quiet.size()) - 1] / 1000.0])
	return {spawn = spawn, foes = made, median = quiet[quiet.size() / 2] / 1000.0}


# Noise on a loaded machine only ever adds time: the cost is measured three times and the best of the three is held to the bound (all
# three are printed). A real cost is in every run.
const TRIES := 3


func _best(far: Vector3, near: Vector3, ids: Array[StringName]) -> Dictionary:
	var runs: Array[Dictionary] = []
	for i in TRIES:
		runs.append(await _spawn_steps(far, near, ids))
		_meter = null
	var best := runs[0]
	var worsts: Array[String] = []
	for run in runs:
		var worst := 0.0
		for ms: float in run.spawn:
			worst = maxf(worst, ms)
		worsts.append("%.2f" % worst)
		var best_worst := 0.0
		for ms: float in best.spawn:
			best_worst = maxf(best_worst, ms)
		if worst < best_worst:
			best = run
	print("COST runs: the longest spawn step of each of %d runs: %s ms; the best is held" % [TRIES, ", ".join(worsts)])
	return best


func _check(label: String, got: Dictionary, foes_each: int) -> void:
	var spawn: Array[float] = got.spawn
	assert_eq(spawn.size(), SPAWNS * foes_each, "%s: every foe of ten spawns was made on a step of its own" % label)
	assert_eq(Array(got.foes).filter(func(n: int) -> bool: return n != 1).size(), 0, "%s: never two foes made on one step: %s" % [label, got.foes])
	var worst := 0.0
	var total := 0.0
	for ms in spawn:
		worst = maxf(worst, ms)
		total += ms
	print("COST %s: ten spawns of %d foes, one a step: mean %.2f ms, longest %.2f ms (a quiet step's median %.2f ms; budget %.1f ms)" % [label, foes_each, total / maxf(1.0, spawn.size()), worst, got.median, MOST_SPAWN_MS])
	assert_true(worst <= MOST_SPAWN_MS, "%s: the step a foe is made on takes %.2f ms at most, over the %.1f ms of a fight's 99th percentile (%s)" % [label, worst, MOST_SPAWN_MS, spawn])


func test_the_frames_street_pair_stands_in_on_cost_no_more_than_a_fight_frame() -> void:
	var got := await _best(Vector3(32.3, 0, 0), Vector3(16.0, 0, 0), [&"street_pair"] as Array[StringName])
	_check("street_pair", got, 2)


func test_the_frames_three_foes_stand_in_on_cost_no_more_than_a_fight_frame() -> void:
	# At (-35, 0, 0) street_pair (22 m) and loop_straggler (18 m) are within thirty metres: three foes stand in, one on each frame.
	var got := await _best(Vector3(32.3, 0, 0), Vector3(-35, 0, 0), [&"street_pair", &"loop_straggler"] as Array[StringName])
	_check("street_pair and loop_straggler", got, 3)
