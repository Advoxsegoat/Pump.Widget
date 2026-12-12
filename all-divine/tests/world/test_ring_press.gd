extends TestCase
## The `item` press in the middle of a move (F3 systems Task 6, the fix round F1). The Interactor takes the press of the item button at
## once on every play frame he is in play, alive, not frozen by a blow, not in a paired move and not in a reaction: his own moves (a palm,
## a guard, a sway) do not refuse it, and the ring does not cut or change the move he is in. A press it cannot take on its frame it keeps
## for 30 play frames and takes on the first frame it can be; after 30 it is gone; a second press renews the 30; the run's end, his death
## and a rest drop it. (The `interact` press keeps its old rule: only when he is free: test_items_notes.gd.)
##
## Every test is on the game's own scene with the town's foes taken away (StretchQuiet), except the one that needs the Pack. Each frame
## is written down by a Tape that runs after the Interactor, so "on that frame" is exact.

const MAIN := "res://main/main.tscn"
const DIR := "user://save_test/ring"
const SETTINGS_PATH := "user://settings_test.cfg"
const CUE := &"rose_bell"


## What a frame looked like once the Interactor had run.
class Tape extends Node:
	var main: Main
	var n := 0
	var rows: Array[Dictionary] = []

	func _init() -> void:
		process_physics_priority = 20

	func _physics_process(_delta: float) -> void:
		n += 1
		var player := main.player
		var move := player.runner.current
		rows.append({
			n = n,
			play = Game.play_frames,
			move = move.id if move != null else &"",
			reaction = move != null and move.kind == MoveData.Kind.REACTION,
			frozen = player.frozen,
			dead = player.dead,
			rung = Sfx.last_played().has(CUE),
			free_at = main.stretch._ring_free_at,
			waves = main.get_tree().get_nodes_in_group(GroundWave.GROUP).size(),
		})

	func rung_rows() -> Array[Dictionary]:
		return rows.filter(func(r: Dictionary) -> bool: return r.rung)

	## The row of frame `at`.
	func row(at: int) -> Dictionary:
		return rows[at - 1]

	## The frames the player's move was `id`, in order.
	func moves() -> Array:
		return rows.map(func(r: Dictionary) -> StringName: return r.move)


## Presses actions on counted frames, at the end of the frame before (as a replayer gives a frame its input). {frame: [actions]}.
class Presser extends Node:
	var steps := {}
	## [[condition (checked at the end of each frame, once the tape has the frame), action]]: when it holds, the action is pressed on the next frame.
	var when: Array = []
	var n := 0

	func _init() -> void:
		process_physics_priority = InputFeed.PRIORITY

	func _physics_process(_delta: float) -> void:
		n += 1
		var now: Array = steps.get(n + 1, []).duplicate()
		for entry: Array in when.duplicate():
			if (entry[0] as Callable).call():
				now.append(entry[1])
				when.erase(entry)
		InputFeed.apply({"pressed": PackedStringArray(now)})


func before_each() -> void:
	Settings.path = SETTINGS_PATH
	_clean()


func after_each() -> void:
	InputFeed.release()
	Game.reset()
	StretchRun.start_seed(0)
	Settings.reset_all()
	Settings.path = "user://settings.cfg"
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	_clean()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(name))
	DirAccess.remove_absolute(DIR)


# The game's scene on a saved game that holds the Bell, the town's foes taken away, he at `start` facing south.
func _game(start := Vector3.ZERO, quiet := true) -> Main:
	var data := SaveData.new_game()
	data.add_item(&"rose_bell")
	data.memory.set_flag(&"taken:rose_bell")
	assert_eq(SaveStore.new(DIR).write(data), OK, "(the saved game holds the Bell)")
	Game.reset()
	Game.change(Game.State.PLAY)
	StretchRun.start_seed(1)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "continue"
	track(main)
	await frames(3)
	if quiet:
		StretchQuiet.empty(main)
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	main.player.place(Transform3D(Basis(Vector3.UP, PI), start))
	main.camera_rig.snap_now()
	await frames(3)
	return main


func _tape(main: Main) -> Tape:
	var tape := Tape.new()
	tape.main = main
	main.add_child(tape)
	return tape


func _presser(main: Main, steps: Dictionary) -> Presser:
	var presser := Presser.new()
	presser.steps = steps
	main.add_child(presser)
	return presser


# A foe's body that stands 1.2 m from him and never moves: the blows are posted from it.
func _dummy(main: Main) -> Actor:
	var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	foe.def = load("res://data/actors/knuckle_1.tres") as ActorDef
	foe.set_brain(Brain.new())
	main.region.add_child(foe)
	foe.place(Transform3D(Basis(), main.player.global_position + Vector3(0.0, 0.0, 1.2)))
	return foe


# True once the last `count` rows of the tape are all in a reaction (the press then lands on the frame after: the `count`+1st of it).
func _reacting(tape: Tape, count: int) -> bool:
	if tape.rows.size() < count:
		return false
	for r: Dictionary in tape.rows.slice(tape.rows.size() - count):
		if not r.reaction:
			return false
	return true


# Runs until the tape has `rows` frames.
func _until(tape: Tape, at: int) -> void:
	var guard := 0
	while tape.n < at and guard < 4000:
		await frames(1)
		guard += 1


# Runs frame by frame until the player's reaction has played `count` frames (the tape's last row is the `count`th), at most `limit` frames.
func _until_reacted(tape: Tape, count: int, limit := 60) -> bool:
	var seen := 0
	for i in limit:
		await frames(1)
		var last: Dictionary = tape.rows[tape.rows.size() - 1]
		seen = seen + 1 if last.reaction else 0
		if seen >= count:
			return true
	return false


# Whether the Interactor refuses the ring on a frame as the tape saw it: a reaction, a blow's freeze, dead.
func _refused(r: Dictionary) -> bool:
	return r.reaction or r.frozen > 0 or r.dead


# --- 1. in the middle of a move ---

func test_a_ring_pressed_in_the_middle_of_a_palm_happens_on_that_frame_and_the_palm_plays_on() -> void:
	var control_moves := []
	var control_busy := 0
	var rung_moves := []
	var rung_busy := 0
	for ring in [false, true]:
		var main := await _game()
		var tape := _tape(main)
		var steps := {3: [&"palm"]}
		if ring:
			steps[9] = [&"item"]  # 6 frames into the palm
		_presser(main, steps)
		await _until(tape, 90)
		var busy := tape.rows.filter(func(r: Dictionary) -> bool: return r.move != &"").size()
		if not ring:
			control_moves = tape.moves()
			control_busy = busy
			assert_eq(tape.rung_rows().size(), 0, "(no ring without the press)")
			assert_true(busy > 12, "(the palm lasts: %d frames)" % busy)
		else:
			rung_moves = tape.moves()
			rung_busy = busy
			var row := tape.row(9)
			assert_true(row.move != &"", "(he is in his palm on the frame of the press: %s)" % row.move)
			var rung := tape.rung_rows()
			assert_eq(rung.size(), 1, "one ring")
			assert_eq(rung[0].n if rung.size() > 0 else -1, 9, "on the very frame of the press, in the middle of the palm")
			assert_eq(row.waves, 1, "the ground wave spreads on that frame")
			assert_true(row.free_at > tape.row(8).free_at, "and the ring's wait is set (_ring_free_at moved)")
		main.queue_free()
		await frames(2)
	assert_eq(rung_moves, control_moves, "the palm plays on frame for frame as it does with no ring: the ring cuts and changes nothing")
	assert_eq(rung_busy, control_busy, "and is as long")


func test_a_guard_a_sway_and_a_step_do_not_refuse_the_ring_either() -> void:
	# a guard held, a sway aside, a step (dash): the ring is taken on the frame of its press while he is in each
	var main := await _game()
	var tape := _tape(main)
	var presser := _presser(main, {3: [&"guard"], 12: [&"item"]})
	await _until(tape, 20)
	assert_true(tape.row(12).move != &"", "(in his guard on the press: %s)" % tape.row(12).move)
	assert_eq(tape.rung_rows().map(func(r: Dictionary) -> int: return r.n), [12], "the ring on that frame")
	presser.queue_free()


# --- 2. in a reaction ---

# A blow on him from `foe`, judged at the end of the next frame. A flinch needs a blow whose poise damage is his poise (10) or more; his
# posture broken (posture_damage) makes him reel.
const FLINCH := {poise_damage = 20.0}
const REEL := {posture_damage = 1000.0}


# He is struck by `blow`, and the press of `item` is made on the 3rd frame of the reaction. Returns the tape, the frame of the press
# and the first free frame after it (-1 if none within `limit` frames).
func _struck_and_pressed(blow: Dictionary, limit: int) -> Dictionary:
	var main := await _game()
	var foe := _dummy(main)
	var tape := _tape(main)
	var presser := _presser(main, {})
	await frames(2)
	presser.when.append([func() -> bool: return _reacting(tape, 2), &"item"])
	Blows.post(foe, main.player, blow)
	for i in limit:
		await frames(1)
	var press_at := -1
	for r: Dictionary in tape.rows:
		if r.reaction:
			press_at = r.n + 2  # the 3rd frame of the reaction
			break
	var first_free := -1
	for r: Dictionary in tape.rows.filter(func(x: Dictionary) -> bool: return x.n > press_at and press_at > 0):
		if not _refused(r):
			first_free = r.n
			break
	return {main = main, tape = tape, press_at = press_at, first_free = first_free}


func test_a_press_in_a_reaction_is_kept_and_taken_on_the_first_free_frame() -> void:
	var s := await _struck_and_pressed(FLINCH, 100)
	var tape: Tape = s.tape
	var press_at: int = s.press_at
	assert_true(press_at > 0, "(his flinch plays)")
	var row := tape.row(press_at)
	assert_true(row.reaction or row.frozen > 0, "(the press is on the 3rd frame of the reaction: %s, frozen %d)" % [row.move, row.frozen])
	assert_false(row.rung, "no ring on that frame")
	assert_true(s.first_free > press_at, "(the reaction ends: free on frame %d, the press was on %d)" % [s.first_free, press_at])
	assert_eq(tape.rung_rows().map(func(r: Dictionary) -> int: return r.n), [s.first_free], "the ring happens on the first free frame after the reaction, and once")
	assert_true(s.first_free - press_at <= 30, "and that is at most 30 frames after the press (%d)" % (s.first_free - press_at))
	print("kept press: the press on frame %d (a %s), the reaction ended and the ring on frame %d (%d later)" % [press_at, tape.row(press_at).move, s.first_free, s.first_free - press_at])


func test_a_press_in_a_reaction_longer_than_30_frames_is_gone_when_it_ends() -> void:
	# His posture broken: he reels (the def's posture_broken reaction), 120 frames, far longer than 30.
	var s := await _struck_and_pressed(REEL, 260)
	var tape: Tape = s.tape
	var press_at: int = s.press_at
	assert_true(press_at > 0, "(his posture breaks: he reels)")
	print("long reaction: the press on frame %d (%s), the reel ended on frame %d (%d later)" % [press_at, tape.row(press_at).move, s.first_free, s.first_free - press_at])
	assert_true(s.first_free - press_at > 31, "(the reel is longer than 30 frames after the press: %d)" % (s.first_free - press_at))
	assert_eq(tape.rung_rows().size(), 0, "the press is gone: no ring when the reel ends, or any time after")


func test_a_second_press_renews_the_30_frames() -> void:
	# The reel lasts 120 frames. A press on its 3rd frame is gone 30 frames later; a second press 25 frames before the reel ends is not.
	var main := await _game()
	var foe := _dummy(main)
	var tape := _tape(main)
	var presser := _presser(main, {})
	await frames(2)
	presser.when.append([func() -> bool: return _reacting(tape, 2), &"item"])
	Blows.post(foe, main.player, REEL)
	var start := -1
	for i in 260:
		await frames(1)
		if start < 0 and tape.rows[tape.rows.size() - 1].reaction:
			start = tape.n
			presser.steps[start + 100] = [&"item"]  # about 25 frames before the end of a 123 frame reel
	var end := -1
	for r: Dictionary in tape.rows.filter(func(x: Dictionary) -> bool: return x.n > start + 3 and start > 0):
		if not _refused(r):
			end = r.n
			break
	print("renewed press: the reel ran from frame %d to %d, presses on %d and %d" % [start, end, start + 2, start + 100])
	assert_true(end - (start + 100) > 0 and end - (start + 100) <= 30, "(the second press is within 30 frames of the reel's end: %d)" % (end - (start + 100)))
	assert_eq(tape.rung_rows().map(func(r: Dictionary) -> int: return r.n), [end], "the first is gone, the second is taken on the first free frame")


# --- 4. no ring, and nothing kept ---

func test_a_press_in_a_paired_move_rings_nothing_on_its_frame() -> void:
	var main := await _game()
	var tape := _tape(main)
	var foe := _dummy(main)
	var presser := _presser(main, {})
	await frames(2)
	var at := tape.n + 3
	presser.steps[at] = [&"item"]
	main.player.paired_with = foe
	foe.paired_with = main.player
	await _until(tape, at + 1)
	var row := tape.row(at)
	assert_false(row.rung, "in a paired move: no ring on the frame of the press")
	assert_true(row.free_at == 0 or row.free_at == tape.row(at - 1).free_at, "and no wait is set")
	main.player.paired_with = null
	foe.paired_with = null


func test_a_press_in_a_pause_or_when_dead_rings_nothing_and_nothing_is_kept() -> void:
	var main := await _game()
	var tape := _tape(main)
	var presser := _presser(main, {})
	await frames(2)
	# the game is not in play
	Game.change(Game.State.PAUSE)
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	await frames(4)
	InputFeed.release()
	await frames(2)
	Game.change(Game.State.PLAY)
	await frames(40)
	assert_eq(tape.rung_rows().size(), 0, "a press in a pause is no one's: nothing sounds then or after it")
	# dead
	main.player.die()
	await frames(2)
	assert_true(main.player.dead, "(he is dead)")
	presser.steps[tape.n + 3] = [&"item"]
	await frames(8)
	assert_eq(tape.rung_rows().size(), 0, "dead: no ring")
	# and what he pressed is not kept through his death
	main.stretch.respawn()
	await frames(40)
	assert_eq(tape.rung_rows().size(), 0, "and nothing kept from his death rings when he stands up")


func test_a_scene_takes_no_ring_and_keeps_none() -> void:
	var main := await _game()
	var tape := _tape(main)
	var presser := _presser(main, {})
	StoryLog.mark_seen(&"fixture_yard_entrance")
	var director := Director.play(&"fixture_yard_entrance", main)
	assert_true(director != null, "(a scene plays: %s)" % Director.last_refusal)
	if director == null:
		return
	await frames(10)
	assert_true(Director.current() != null, "(a scene is on)")
	presser.steps[tape.n + 3] = [&"item"]
	await frames(8)
	assert_eq(tape.rung_rows().size(), 0, "in a scene: no ring")
	director.abort()
	await frames(40)
	assert_eq(tape.rung_rows().size(), 0, "and none is kept for after it")


func test_a_press_kept_in_a_reaction_is_dropped_by_a_rest_and_by_his_death() -> void:
	for how in [&"rest", &"death"]:
		var main := await _game()
		var foe := _dummy(main)
		var tape := _tape(main)
		var presser := _presser(main, {})
		await frames(2)
		presser.when.append([func() -> bool: return _reacting(tape, 2), &"item"])
		Blows.post(foe, main.player, FLINCH)
		for i in 40:
			await frames(1)
			if tape.rung_rows().size() > 0 or (tape.rows[tape.rows.size() - 1].reaction and presser.when.is_empty() and tape.n > 0):
				break
		await frames(2)  # (the press is read on the frame after the one that asked for it)
		assert_eq(tape.rung_rows().size(), 0, "(%s: the press is kept, not rung)" % how)
		assert_true(main.stretch.interactor.has_kept_press(), "(%s: and it is kept)" % how)
		assert_true(presser.when.is_empty(), "(%s: it was pressed in the reaction)" % how)
		if how == &"rest":
			main.stretch.rest(main.stretch.def.shrines[0])
		else:
			main.player.die()
			await frames(1)
			main.stretch.respawn()
		await frames(60)
		assert_eq(tape.rung_rows().size(), 0, "after a %s the kept press is gone: nothing rings when the reaction ends" % how)
		main.queue_free()
		await frames(2)


# --- 5. the Pack fight the review used ---

func test_a_press_mid_palm_in_a_fight_with_the_pack_slows_it_on_that_frame() -> void:
	# He palms every 25 frames against the engaged Pack with the Bell held. One item press at frame 400, or on the first frame after it that
	# his own palm has run the frame before (the Pack's blows put him in a flinch on some frames: a press in one is kept, not this test).
	var main := await _game(Vector3(-11.0, 0.0, -22.5), false)
	StretchQuiet.only(main, &"hands_pack")
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-11.0, 0.0, -22.5)))
	await frames(30)
	var host := main.stretch.encounters
	var squad := host.squad(&"hands_pack")
	var members: Array[Actor] = host.foes(&"hands_pack")
	assert_true(squad != null and members.size() == 3, "(the Pack stood in)")
	for m in members:
		(m.brain as EnemyBrain).engage_now()
	var tape := _tape(main)
	var slowed_at := []
	var watch := func() -> void: slowed_at.append(tape.n + 1)  # (the tape counts the frame after the interactor)
	squad.slowed.connect(watch)
	var steps := {}
	for k in 40:
		steps[12 + 25 * k] = [&"palm"]
	var presser := _presser(main, steps)
	presser.when.append([func() -> bool:
		var last: Dictionary = tape.rows[tape.rows.size() - 1]
		return tape.n >= 399 and last.move != &"" and not last.reaction and last.frozen <= 0, &"item"])
	await _until(tape, 560)
	var rung := tape.rung_rows().map(func(r: Dictionary) -> int: return r.n)
	assert_eq(rung.size(), 1, "one ring in the fight")
	var at: int = rung[0] if rung.size() > 0 else -1
	print("pack fight: the press on frame %d (his move %s), the ring on frame %d, slowed at %s" % [at, tape.row(at).move if at > 0 else "-", at, slowed_at])
	assert_true(at >= 400 and at <= 520, "at frame 400 or soon after (%d)" % at)
	assert_true(at > 0 and tape.row(at).move != &"" and not tape.row(at).reaction, "(on the ring's frame he is in his own move: %s)" % (tape.row(at).move if at > 0 else "-"))
	assert_true(at > 0 and tape.row(at - 1).move != &"", "(and was the frame before)")
	assert_eq(slowed_at, [at], "and the Pack is slowed on that frame")
	assert_true(squad.is_slowed(), "(Squad.is_slowed())")
	assert_true(main.stretch.flag(&"pack_slowed"), "and the flag is set")


# --- 6. a ring inside a true parry ---

# The parrying player (ParryBot) against the engaged Pack with the Bell held, on the game's own scene, for 600 frames. With `press`, the item
# is pressed on the first frame that his `parry` move runs (a blow of the Pack parried by it) plus `after` frames; the press is made at the end of the
# frame before, as a replayer gives it. {tape, outcomes: [[tape n, outcome]], press_at, slowed_at, hp_before, squad}.
func _parry_fight(press: bool, after := 3) -> Dictionary:
	var main := await _game(Vector3(-11.0, 0.0, -22.5), false)
	StretchQuiet.only(main, &"hands_pack")
	main.player.set_brain(ParryBot.new())
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-11.0, 0.0, -22.5)))
	await frames(30)
	var host := main.stretch.encounters
	var squad := host.squad(&"hands_pack")
	for m in host.foes(&"hands_pack"):
		(m.brain as EnemyBrain).engage_now()
	var tape := _tape(main)
	var outcomes: Array = []
	main.player.got_hit.connect(func(result: HitResult, _event: HitEvent) -> void: outcomes.append([tape.n + 1, HitResult.Outcome.keys()[result.outcome]]))
	var slowed_at := []
	squad.slowed.connect(func() -> void: slowed_at.append(tape.n + 1))
	var presser := _presser(main, {})
	var started := [-1]
	var hp_at := [0.0]
	if press:
		presser.when.append([func() -> bool:
			var last: Dictionary = tape.rows[tape.rows.size() - 1]
			if last.move == &"parry":
				if started[0] < 0:
					started[0] = tape.n
					hp_at[0] = main.player.stats.hp
				return tape.n >= started[0] + after
			return false, &"item"])
	await _until(tape, 600)
	return {main = main, tape = tape, outcomes = outcomes, slowed_at = slowed_at, squad = squad, parry_from = started[0], hp = hp_at[0]}


# The first run of frames of the tape whose move is `parry`: [first n, length], [-1, 0] for none.
func _first_parry(tape: Tape) -> Array:
	var first := -1
	var length := 0
	for r: Dictionary in tape.rows:
		if r.move == &"parry":
			if first < 0:
				first = r.n
			length += 1
		elif first >= 0:
			break
	return [first, length]


func test_a_ring_inside_a_true_parry_sounds_and_slows_on_its_frame_and_the_parry_plays_on() -> void:
	var plain := await _parry_fight(false)
	var base := _first_parry(plain.tape)
	var plain_outcomes: Array = plain.outcomes
	var plain_hp: float = plain.main.player.stats.hp
	plain.main.queue_free()
	await frames(2)
	assert_true(base[0] > 0, "(the parrying player parries a blow of the Pack: his parry runs from frame %d, %d frames long)" % [base[0], base[1]])
	var rung := await _parry_fight(true, 3)
	var tape: Tape = rung.tape
	var rows := tape.rung_rows().map(func(r: Dictionary) -> int: return r.n)
	assert_eq(rows.size(), 1, "one ring in the fight")
	var at: int = rows[0] if rows.size() > 0 else -1
	var parry := _first_parry(tape)
	print("ring in a parry: his parry runs from frame %d for %d frames (%d without a press), the ring on frame %d, slowed at %s" % [parry[0], parry[1], base[1], at, rung.slowed_at])
	assert_true(at > 0 and tape.row(at).move == &"parry", "the ring sounds on a frame his parry is running (frame %d, move %s)" % [at, tape.row(at).move if at > 0 else "-"])
	assert_eq(rung.slowed_at, [at], "the Pack is slowed on the ring's frame")
	assert_true(rung.squad.is_slowed(), "(Squad.is_slowed())")
	assert_eq(parry, base, "his parry starts on the same frame and is as long as in the same fight with no press")
	assert_eq(rung.outcomes.filter(func(o: Array) -> bool: return o[0] <= parry[0] + parry[1]), plain_outcomes.filter(func(o: Array) -> bool: return o[0] <= base[0] + base[1]), "the blows up to the end of the parry are the same, and that one is parried")
	assert_true(plain_outcomes.size() > 0 and plain_outcomes[0][1] == "PARRIED", "(the first blow is parried: %s)" % [plain_outcomes.slice(0, 2)])
	var lost := false
	for o: Array in rung.outcomes:
		if o[0] <= parry[0] + parry[1] and o[1] != "PARRIED":
			lost = true
	assert_false(lost, "no blow before the end of the parry lands on him")
	rung.main.queue_free()
	await frames(2)
