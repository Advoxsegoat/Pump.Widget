extends TestCase
## A shrine refuses a rest while foes are near (the owner, Nov 29: "not while foes are near"). "Near" is the run's own rule for safe ground
## (StretchRun.SAFE_DISTANCE, one definition for both: an awake, living foe of the other team within 12 m of him, flat; a sleeper does not
## count, nor a foe that has stood down and is walking home). The rule is on the press (Shrine), not on `StretchRun.rest`, which the death's way
## back and a test's set-up call directly. While it holds the press does nothing and the line says why, dim and with no key, as a barred gate's.
##
## The world is the real stretch region with Abarax in it (a brain that does nothing) and a StretchRun started on it, with no encounters of its
## own (the foes of these tests are put where the test says), except the Pack's test, which has the town's.

const BILIBARA := "res://world/bilibara/bilibara.tscn"
const ABARAX := "res://data/actors/abarax.tres"
const KNUCKLE := "res://data/actors/knuckle_1.tres"
const DIR := "user://save_test/refusal"
const REFUSAL := "Not while foes are near"

var _runs: Array[StretchRun] = []


func before_each() -> void:
	_clean()
	Game.reset()
	Game.change(Game.State.PLAY)
	StretchRun.start_seed(0)


func after_each() -> void:
	InputFeed.release()
	for run in _runs:
		if is_instance_valid(run):
			run.store = null
	_runs.clear()
	_clean()
	Game.reset()
	StretchRun.start_seed(0)


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(name))
	DirAccess.remove_absolute(DIR)


func _actor(region: Region, def_path: String, at: Vector3, actor_name: String, brain: Brain = null) -> Actor:
	var actor := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	actor.name = actor_name
	actor.def = load(def_path) as ActorDef
	actor.position = at
	actor.set_brain(brain if brain != null else Brain.new())
	region.add_child(actor)
	return actor


# A real brain of the tier I Knuckle (for the foes that sleep and that walk home).
func _brain() -> EnemyBrain:
	return EnemyBrain.new((load(KNUCKLE) as ActorDef).brain, 7)


func _asleep() -> EnemyBrain:
	var brain := _brain()
	brain.asleep = true
	return brain


func _shrine(id: StringName) -> ShrineDef:
	return Registry.fetch(&"stretch", id) as ShrineDef


# The stretch, a started run on it (no encounters unless `town`), Abarax standing at shrine A's respawn: {region, player, run, shrine}.
func _world(town := false, store: SaveStore = null) -> Dictionary:
	var region := track((load(BILIBARA) as PackedScene).instantiate()) as Region
	var player := _actor(region, ABARAX, Vector3.ZERO, "Player")
	await frames(2)
	var def := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).duplicate() as StretchDef
	if not town:
		def.encounters = [] as Array[EncounterDef]
	var run := StretchRun.start(region, player, def, store, SaveData.new_game())
	_runs.append(run)
	await frames(3)
	return {region = region, player = player, run = run, shrine = _shrine(&"rose_a")}


# A foe `distance` metres east of the player, flat (a brain that does nothing: awake as far as the run can tell).
func _foe(w: Dictionary, distance: float, foe_name := "Foe", brain: Brain = null) -> Actor:
	var player: Actor = w.player
	var foe := _actor(w.region, KNUCKLE, player.global_position + Vector3(distance, 0.0, 0.0), foe_name, brain)
	await frames(2)
	return foe


func _wait_until(condition: Callable, limit: int) -> bool:
	for i in limit:
		if condition.call():
			return true
		await frames(1)
	return condition.call()


func _press() -> void:
	InputFeed.apply({"pressed": PackedStringArray([&"interact"])})
	await frames(1)
	InputFeed.release()
	await frames(2)


func _rest_line() -> String:
	return "%s  Rest" % ControlsList.shown(&"interact", false)


func _bytes() -> Dictionary:
	var out := {}
	if DirAccess.dir_exists_absolute(DIR):
		for name in DirAccess.get_files_at(DIR):
			out[name] = FileAccess.get_file_as_bytes(DIR.path_join(name))
	return out


# What a press with a foe 11.5 m off leaves alone: his bars, the foes, the respawn shrine, the flag, the store's bytes.
func test_a_press_with_an_awake_foe_11_5_m_away_does_nothing_and_the_line_says_why() -> void:
	var store := SaveStore.new(DIR)
	var w := await _world(false, store)
	var player: Actor = w.player
	var run: StretchRun = w.run
	var foe := await _foe(w, 11.5)
	player.stats.hp = 10.0
	player.stats.stamina = 1.0
	var resets := [0]
	var rested: Array[StringName] = []
	run.world_reset.connect(func() -> void: resets[0] += 1)
	run.rested.connect(func(id: StringName) -> void: rested.append(id))
	var before := _bytes()
	assert_true(run.interactor.current is Shrine, "the shrine is in reach")
	assert_eq(run.interactor.prompt_line(), REFUSAL, "the line is the refusal, with no key")
	assert_false(run.interactor.current.usable(player), "the press is not usable (the line only says why not)")
	await _press()
	assert_eq(player.stats.hp, 10.0, "his HP is as it was")
	assert_true(player.stats.stamina < 20.0, "and his stamina is not filled (%.1f of %.0f)" % [player.stats.stamina, player.stats.max_stamina])
	assert_true(is_instance_valid(foe) and foe.is_inside_tree() and not foe.dead, "the foe is still there")
	assert_eq(resets[0], 0, "no foes sent back (world_reset)")
	assert_eq(rested, [] as Array[StringName], "not rested")
	assert_eq(run.data.rest_shrine, &"", "no respawn point set")
	assert_false(run.flag(&"shrine:rose_a"), "the shrine is not flagged")
	assert_eq(_bytes(), before, "no file written (the store's bytes are as they were)")
	assert_eq(before, {}, "(there was none to begin with)")
	assert_eq(run.interactor.prompt_line(), REFUSAL, "and the line is still the refusal")


# The same press with nobody near: the rest works (and writes the file).
func test_a_press_with_the_foe_12_5_m_away_rests() -> void:
	var store := SaveStore.new(DIR)
	var w := await _world(false, store)
	var player: Actor = w.player
	var run: StretchRun = w.run
	await _foe(w, 12.5)
	player.stats.hp = 10.0
	assert_eq(run.interactor.prompt_line(), _rest_line(), "the line is the rest's")
	await _press()
	assert_eq(player.stats.hp, player.stats.max_hp, "full HP")
	assert_eq(run.data.rest_shrine, &"rose_a", "the respawn is this shrine")
	assert_true(run.flag(&"shrine:rose_a"), "flagged")
	assert_ne(_bytes(), {}, "the file is written")


func test_a_sleeper_a_dead_foe_and_one_walking_home_do_not_count() -> void:
	# a sleeper 5 m off
	var w := await _world()
	var asleep := _brain()
	asleep.asleep = true
	await _foe(w, 5.0, "Sleeper", asleep)
	w.player.stats.hp = 10.0
	assert_eq(w.run.interactor.prompt_line(), _rest_line(), "a sleeper 5 m off: the line is the rest's")
	await _press()
	assert_eq(w.player.stats.hp, w.player.stats.max_hp, "and the rest works")
	(w.region as Node).queue_free()
	await frames(2)
	# a dead foe 5 m off
	var w2 := await _world()
	var dead := await _foe(w2, 5.0, "Dead")
	dead.die()
	await frames(2)
	w2.player.stats.hp = 10.0
	assert_eq(w2.run.interactor.prompt_line(), _rest_line(), "a dead foe 5 m off: the line is the rest's")
	await _press()
	assert_eq(w2.player.stats.hp, w2.player.stats.max_hp, "and the rest works")
	(w2.region as Node).queue_free()
	await frames(2)
	# a foe that has stood down and is walking home: it was fighting him 5 m off, past its leash from a post 30 m away
	var w3 := await _world()
	var brain := _brain()
	var walker := await _foe(w3, 5.0, "Homing", brain)
	brain.home = walker.global_position + Vector3(30.0, 0.0, 0.0)
	brain.leash = 3.0
	brain.engage_now()
	var homing := await _wait_until(func() -> bool: return brain.going_home(), 60)
	assert_true(homing, "(it gave the fight up and walks home)")
	w3.player.stats.hp = 10.0
	assert_true(Vector2(walker.global_position.x - w3.player.global_position.x, walker.global_position.z - w3.player.global_position.z).length() < 12.0, "(it is still within 12 m)")
	assert_eq(w3.run.interactor.prompt_line(), _rest_line(), "a foe walking home within 12 m: the line is the rest's")
	await _press()
	assert_eq(w3.player.stats.hp, w3.player.stats.max_hp, "and the rest works")


# The same definition as the safe ground's: a place with a foe near is not safe, and is refused; one without is both.
func test_the_refusal_and_safe_ground_are_one_rule() -> void:
	var w := await _world()
	var run: StretchRun = w.run
	assert_true(run.is_safe() and not run.rest_refused(), "nobody near: safe, and not refused")
	var foe := await _foe(w, 11.5)
	await frames(2)
	assert_true(not run.is_safe() and run.rest_refused(), "an awake foe 11.5 m off: not safe, refused")
	foe.global_position = w.player.global_position + Vector3(12.5, 0.0, 0.0)
	await frames(2)
	assert_true(run.is_safe(), "12.5 m: safe again (the refusal lets go from 13 m: %s)" % run.rest_refused())
	foe.global_position = w.player.global_position + Vector3(30.0, 0.0, 0.0)
	await frames(2)
	assert_false(run.rest_refused(), "30 m: not refused")
	# a foe walking home counts for neither
	var brain := _brain()
	var walker := await _foe(w, 5.0, "Homing", brain)
	await _foe(w, 5.0, "Sleeper", _asleep())
	brain.home = walker.global_position + Vector3(30.0, 0.0, 0.0)
	brain.leash = 3.0
	brain.engage_now()
	assert_true(await _wait_until(func() -> bool: return brain.going_home(), 60), "(it walks home)")
	assert_true(run.is_safe() and not run.rest_refused(), "a foe walking home and a sleeper 5 m off: safe, and not refused")


# The line is the rest's again on the frame the last near foe falls, and not before; with two near it is the last that counts.
func test_the_line_changes_on_the_frame_the_last_near_foe_falls() -> void:
	var w := await _world()
	var run: StretchRun = w.run
	var near := await _foe(w, 4.0, "Near")
	var other := await _foe(w, 9.0, "Other")
	assert_eq(run.interactor.prompt_line(), REFUSAL, "two foes near: the refusal")
	near.die()
	await frames(1)
	assert_eq(run.interactor.prompt_line(), REFUSAL, "one of two has fallen: still the refusal")
	other.die()
	await frames(1)
	assert_eq(run.interactor.prompt_line(), _rest_line(), "the frame after the last one fell: the rest's line")
	# a foe that goes to sleep, and one that is left behind, are the same
	var sleeper_brain := _brain()
	var third := await _foe(w, 6.0, "Third", sleeper_brain)
	sleeper_brain.asleep = false
	await frames(1)
	sleeper_brain.asleep = true
	await frames(1)
	assert_eq(run.interactor.prompt_line(), _rest_line(), "a foe that sleeps: the rest's line the frame it does")
	sleeper_brain.asleep = false
	await frames(1)
	assert_eq(run.interactor.prompt_line(), REFUSAL, "(awake again: the refusal)")
	third.global_position = w.player.global_position + Vector3(14.0, 0.0, 0.0)
	await frames(1)
	assert_eq(run.interactor.prompt_line(), _rest_line(), "one left 14 m behind: the rest's line")


# The line must not flicker with a foe pacing across 12 m. A plain 12 m rule changes the line at every step of a foe that wobbles about the
# line; the shrine's own: a foe counts from 12 m in and stops counting from 13 m out (StretchRun.REFUSE_RELEASE).
func test_a_foe_pacing_across_12_m_changes_the_line_at_most_twice_a_crossing() -> void:
	var w := await _world()
	var run: StretchRun = w.run
	var foe := await _foe(w, 20.0)
	var lines: Array[String] = []
	var crossings := 0
	var last_side := 0
	var changes := 0
	var wobble_changes := 0
	for f in 600:
		# a walk in and out (period 150 frames, 11 m to 14 m) with a wobble of 0.1 m in it, which crosses 12 m many times at each pass
		var smooth := 12.5 + 1.5 * sin(TAU * float(f) / 150.0)
		var d := smooth + 0.1 * sin(float(f) * 2.3)
		foe.global_position = w.player.global_position + Vector3(d, 0.0, 0.0)
		await frames(1)
		var side := 1 if smooth < 12.0 else -1
		if last_side != 0 and side != last_side:
			crossings += 1
		last_side = side
		var line: String = run.interactor.prompt_line()
		if not lines.is_empty() and lines[-1] != line:
			changes += 1
		lines.append(line)
		if f > 0 and f % 2 == 0 and absf(d - 12.0) < 0.1:
			wobble_changes += 1
	print("pacing across 12 m: %d crossings of the smooth path, the line changed %d times (the wobble was within 0.1 m of the line on %d frames)" % [crossings, changes, wobble_changes])
	assert_true(crossings >= 6, "the foe crossed 12 m many times (%d)" % crossings)
	assert_true(changes <= 2 * crossings, "the line changed %d times in %d crossings (at most two each)" % [changes, crossings])
	assert_true(changes <= crossings, "and in fact at most once each (%d in %d)" % [changes, crossings])
	assert_true(lines.has(REFUSAL) and lines.has(_rest_line()), "(it showed both lines)")


# The Pack staggered by the Bell is still awake: it counts.
func test_the_pack_staggered_by_the_bell_still_counts() -> void:
	var w := await _world(true)
	var run: StretchRun = w.run
	var player: Actor = w.player
	var squad: Squad = run.encounters.squads()[0] if not run.encounters.squads().is_empty() else null
	# the Pack stands in when he comes within 27 m of its first post; put him there, then back at the shrine with the Pack on him
	player.place(Transform3D(Basis(), Vector3(-18.0, 0.0, -17.0)))
	var stood := await _wait_until(func() -> bool: return run.encounters.stands(&"hands_pack"), 60)
	assert_true(stood, "(the Pack stands in)")
	var pack := run.encounters.foes(&"hands_pack")
	assert_eq(pack.size(), 3, "(three of them)")
	for member in run.encounters.squads():
		squad = member
	if squad == null or pack.size() != 3:
		return
	for i in 3:
		(pack[i].brain as EnemyBrain).engage_now()
	await frames(10)
	assert_true(squad.awake(), "(the Pack is awake)")
	assert_true(squad.slow(), "(the Bell slows it: they falter)")
	player.place(Transform3D(Basis(Vector3.UP, PI), (w.shrine as ShrineDef).respawn))
	for i in 3:
		pack[i].place(Transform3D(Basis(), (w.shrine as ShrineDef).respawn + Vector3(4.0 + float(i), 0.0, 0.5)))
	await frames(2)
	assert_true(player.stats != null and not pack[0].dead, "(the Pack is on him, 4 to 6 m off)")
	assert_eq(run.interactor.prompt_line(), REFUSAL, "staggered, the Pack is awake and near: the refusal")
	player.stats.hp = 10.0
	await _press()
	assert_eq(player.stats.hp, 10.0, "and the press does nothing")


# The death's way back, a direct call of the run's rest, and a load are not the press: they are unchanged with a foe on him.
func test_a_direct_rest_the_deaths_way_back_and_a_load_are_not_refused() -> void:
	var w := await _world()
	var run: StretchRun = w.run
	var player: Actor = w.player
	await _foe(w, 4.0)
	await frames(2)
	assert_eq(run.interactor.prompt_line(), REFUSAL, "(a foe is near: the press is refused)")
	player.stats.hp = 10.0
	var resets := [0]
	run.world_reset.connect(func() -> void: resets[0] += 1)
	run.rest(w.shrine)
	assert_eq(player.stats.hp, player.stats.max_hp, "a direct call of the run's rest fills the bars")
	assert_eq(run.data.rest_shrine, &"rose_a", "sets the respawn")
	assert_eq(resets[0], 1, "and sends the foes back")
	player.die()
	await frames(190)
	assert_false(player.dead, "the death stood him up at the shrine, the foe near or not")
	assert_vec_near(player.global_position, (w.shrine as ShrineDef).respawn, 0.3, "at its respawn")
	assert_eq(player.stats.hp, player.stats.max_hp, "with full bars")
	# a load: a saved game with his place and bars, a foe near that place; the run starts there with the bars it says
	var saved := SaveData.new_game()
	saved.rest_shrine = &"rose_b"
	var b := _shrine(&"rose_b")
	saved.at = {x = b.respawn.x, y = 0.0, z = b.respawn.z, yaw = 180.0}
	saved.bars = {hp = 0.5, stamina = 0.5, posture = 1.0}
	var region := track((load(BILIBARA) as PackedScene).instantiate()) as Region
	var loaded := _actor(region, ABARAX, Vector3.ZERO, "Player2")
	await frames(2)
	_actor(region, KNUCKLE, b.respawn + Vector3(3.0, 0.0, 0.0), "Foe")
	var def := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).duplicate() as StretchDef
	def.encounters = [] as Array[EncounterDef]
	var second := StretchRun.start(region, loaded, def, null, saved)
	_runs.append(second)
	await frames(3)
	assert_vec_near(loaded.global_position, b.respawn, 0.3, "a load puts him where the file says, with a foe near")
	assert_near(loaded.stats.hp / loaded.stats.max_hp, 0.5, 0.01, "with the bars it says")
