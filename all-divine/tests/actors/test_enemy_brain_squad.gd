extends TestCase
## The enemy brain's four additions for a gank squad (actors/enemy_brain.gd, F3 systems Task 6): `flank_angle` (the spot on the circle
## round its target where it stands), `commit_at` (a play frame from which it chooses an attack whatever its rest), `attack_chosen`
## (said once each time it chooses) and `scatter(frames)` (it stands down, backs off, and fights again). All four are inert at their
## defaults: the existing brain tests are the proof, and the last test here says so in one line.
##
## Abarax (his own def, HP to spare, a brain that does nothing) stands at the origin of a flat arena; a tier II Knuckle is 3 m off.

const ABARAX := "res://data/actors/abarax.tres"
const KNUCKLE := "res://data/actors/knuckle_2.tres"
const BRAIN := "res://data/brains/knuckle_2.tres"

var _chosen := 0


static func _tough(path: String) -> ActorDef:
	var def := (load(path) as ActorDef).duplicate() as ActorDef
	def.max_hp = 100000.0
	return def


# A bare arena with Abarax at the origin and a Knuckle 3 m south of him facing him: {abarax, knuckle, brain}. The Knuckle is
# engaged and has been told to rest for a long time (a test that wants an attack says so).
func _scene() -> Dictionary:
	var arena := TestArena.make(self)
	var abarax := TestArena.spawn(arena, _tough(ABARAX), Brain.new(), Vector3.ZERO, "Abarax")
	var brain := EnemyBrain.new(load(BRAIN) as BrainDef, 7)
	var knuckle := TestArena.spawn(arena, _tough(KNUCKLE), brain, Vector3(0, 0, 3), "Knuckle")
	knuckle.place(Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 3)))
	_chosen = 0
	brain.attack_chosen.connect(func() -> void: _chosen += 1)
	brain.engage_now()
	await frames(3)  # (engaging sets its rest: the long one comes after)
	brain.rest_for(1000.0)
	return {abarax = abarax, knuckle = knuckle, brain = brain}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_a_flank_angle_walks_it_to_that_side_of_its_target() -> void:
	var s: Dictionary = await _scene()
	var brain: EnemyBrain = s.brain
	var knuckle: Actor = s.knuckle
	await frames(30)
	brain.flank_angle = PI / 2.0  # east of him
	var spot := Vector3(brain.def.preferred_range, 0, 0)
	await frames(240)
	assert_true(_flat(knuckle.global_position, spot) < 0.6, "within 4 s it stands within 0.6 m of his east side (%s)" % knuckle.global_position)
	var there := knuckle.global_position
	await frames(180)
	assert_true(_flat(knuckle.global_position, there) < 0.5, "and it stands there: it does not circle on (moved %.2f m)" % _flat(knuckle.global_position, there))
	brain.flank_angle = -PI / 2.0
	await frames(300)
	assert_true(_flat(knuckle.global_position, Vector3(-brain.def.preferred_range, 0, 0)) < 0.6, "told the west side, it goes round him to it (%s)" % knuckle.global_position)
	assert_eq(_chosen, 0, "(and chose no attack: it was resting)")


func test_commit_at_makes_it_choose_whatever_its_rest() -> void:
	var s: Dictionary = await _scene()
	var brain: EnemyBrain = s.brain
	await frames(60)
	assert_eq(brain.mode, EnemyBrain.Mode.ENGAGED, "(engaged)")
	assert_true(brain.plan() == null and _chosen == 0, "with a long rest it has chosen nothing")
	brain.commit_at = Game.play_frames + 5
	var at := -1
	for i in 12:
		await frames(1)
		if brain.plan() != null or brain.mode == EnemyBrain.Mode.ATTACKING:
			at = i + 1
			break
	assert_true(at >= 0 and at <= 7, "a plan within 6 frames of its commit frame (frame %d)" % at)
	assert_eq(_chosen, 1, "`attack_chosen` came once")
	assert_eq(brain.commit_at, -1, "and the commit is spent")
	await frames(120)
	assert_eq(_chosen, 1, "it chooses no second time: its rest is long again")


func test_attack_chosen_comes_with_each_plan_it_makes_on_its_own() -> void:
	var s: Dictionary = await _scene()
	var brain: EnemyBrain = s.brain
	brain.rest_for(0.0)
	brain._rest = 0.0
	await frames(900)
	assert_true(_chosen >= 2, "a foe that fights makes plans, and says so each time (%d in 15 s)" % _chosen)


func test_scatter_stands_it_down_and_it_fights_again_after() -> void:
	var s: Dictionary = await _scene()
	var brain: EnemyBrain = s.brain
	var knuckle: Actor = s.knuckle
	var abarax: Actor = s.abarax
	brain._rest = 0.0
	var planned := false
	for i in 300:
		await frames(1)
		if brain.plan() != null:
			planned = true
			break
	assert_true(planned, "(it chose an attack)")
	brain.flank_angle = 1.0
	brain.commit_at = Game.play_frames + 1000
	var before := _flat(knuckle.global_position, abarax.global_position)
	brain.scatter(120)
	assert_true(brain.plan() == null, "scattered mid-plan: no plan")
	assert_eq(brain.mode, EnemyBrain.Mode.RETREATING, "it is backing off")
	assert_true(is_nan(brain.flank_angle), "its slot is let go")
	assert_eq(brain.commit_at, -1, "and its commit")
	await frames(60)
	assert_eq(brain.mode, EnemyBrain.Mode.RETREATING, "still backing off after a second")
	assert_true(_flat(knuckle.global_position, abarax.global_position) > before + 2.0, "moving away from him (%.1f m now)" % _flat(knuckle.global_position, abarax.global_position))
	await frames(58)
	assert_eq(brain.mode, EnemyBrain.Mode.RETREATING, "RETREATING for at least 120 frames (at frame 118)")
	await frames(60)
	assert_eq(brain.mode, EnemyBrain.Mode.ENGAGED, "and then it fights again as its def says")
	var attacked := false
	for i in 600:
		await frames(1)
		if knuckle.runner.current != null and knuckle.runner.current.kind == MoveData.Kind.ATTACK:
			attacked = true
			break
	assert_true(attacked, "it attacks him again")


func test_falter_staggers_it_where_it_stands_holds_it_back_and_then_it_fights_again() -> void:
	# The ring of the Rose Bell is a stagger, not a rout (the owner: "it slows them does not get rid of them at all"): the body shows
	# its reaction on the frame, the brain stands down without backing away, holds back for the frames it is given and attacks again.
	var s: Dictionary = await _scene()
	var brain: EnemyBrain = s.brain
	var knuckle: Actor = s.knuckle
	brain._rest = 0.0
	var planned := false
	for i in 300:
		await frames(1)
		if brain.plan() != null:
			planned = true
			break
	assert_true(planned, "(it chose an attack)")
	brain.flank_angle = 1.0
	var posture := knuckle.stats.posture
	var from := knuckle.global_position
	var attacks := []
	var reeled := []
	knuckle.runner.move_started.connect(func(move: MoveData) -> void:
		if move.kind == MoveData.Kind.ATTACK:
			attacks.append(Game.play_frames - 0)
		if move.id == &"posture_broken":
			reeled.append(Game.play_frames))
	var began := Game.play_frames
	brain.falter(90)
	assert_true(knuckle.runner.current != null and knuckle.runner.current.kind == MoveData.Kind.REACTION, "its reaction plays on the frame of the ring")
	assert_true(brain.plan() == null, "a plan under way is off")
	assert_eq(brain.mode, EnemyBrain.Mode.ENGAGED, "it stays in the fight: it does not turn and run")
	assert_eq(brain.flank_angle, 1.0, "and keeps its place in the ring")
	var worst := 0.0
	for i in 88:
		await frames(1)
		worst = maxf(worst, _flat(knuckle.global_position, from))
	assert_true(attacks.is_empty(), "it throws no blow for the 90 frames it is held back (%s)" % [attacks])
	assert_true(worst <= 2.0, "and moves no more than 2 m from where it stood (%.2f m)" % worst)
	assert_false(knuckle.is_in_group(Actor.FINISHABLE_GROUP), "the ring does not make it finishable")
	assert_true(reeled.is_empty() and knuckle.stats.posture >= posture, "nor break its posture (%.1f of %.1f)" % [knuckle.stats.posture, posture])
	var attacked := -1
	for i in 600:
		await frames(1)
		if not attacks.is_empty():
			attacked = Game.play_frames - began
			break
	assert_true(attacked >= 90, "its first blow after the ring comes no sooner than frame 90 (%d)" % attacked)
	assert_true(attacked <= 300, "and it does come: it fights again as its def says (%d)" % attacked)


func test_falter_in_a_fight_that_has_not_begun_does_nothing_but_let_go() -> void:
	var brain := EnemyBrain.new(load(BRAIN) as BrainDef, 1)
	brain.flank_angle = 1.0
	brain.commit_at = 5
	brain.falter(90)
	assert_eq(brain.mode, EnemyBrain.Mode.IDLE, "an idle one is not woken by it")
	assert_eq(brain.commit_at, -1, "its commit is let go")


func test_a_scattered_foe_with_a_home_is_not_sent_home_by_it() -> void:
	var s: Dictionary = await _scene()
	var brain: EnemyBrain = s.brain
	brain.home = Vector3(0, 0, 3)
	brain.leash = 40.0
	await frames(30)
	brain.scatter(60)
	await frames(30)
	assert_false(brain.going_home(), "a scatter is a retreat, not a walk home")
	await frames(60)
	assert_eq(brain.mode, EnemyBrain.Mode.ENGAGED, "and it is back in the fight")


func test_the_defaults_change_nothing() -> void:
	var brain := EnemyBrain.new(load(BRAIN) as BrainDef, 1)
	assert_true(is_nan(brain.flank_angle), "no slot")
	assert_eq(brain.commit_at, -1, "no commit")
	assert_false(brain.flank_blocked, "and not held up on the way to one")


func test_going_to_its_spot_it_goes_round_a_post_on_the_way_and_does_not_press_on_it() -> void:
	# He stands at the origin; the Knuckle begins 6 m south of him and is sent to his east side: the straight way in passes a post that
	# stands beside the line to him (so the line to him is clear and the ordinary way round does not come into it).
	var arena := TestArena.make(self)
	var abarax := TestArena.spawn(arena, _tough(ABARAX), Brain.new(), Vector3.ZERO, "Abarax")
	var brain := EnemyBrain.new(load(BRAIN) as BrainDef, 7)
	var knuckle := TestArena.spawn(arena, _tough(KNUCKLE), brain, Vector3(0, 0, 6), "Knuckle")
	knuckle.place(Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 6)))
	TestArena.wall(arena, Vector3(1.15, 1.0, 3.0), Vector3(0.6, 2.0, 0.6))
	brain.engage_now()
	await frames(3)
	brain.rest_for(1000.0)
	brain.flank_angle = PI / 2.0
	var spot := Vector3(brain.def.preferred_range, 0, 0)
	var run := 0
	var longest := 0
	var last := knuckle.global_position
	var arrived := -1
	for i in 600:
		await frames(1)
		var touching := false
		for c in knuckle.get_slide_collision_count():
			var hit := knuckle.get_slide_collision(c)
			if absf(hit.get_normal().y) < 0.5 and not hit.get_collider() is Actor:
				touching = true
		var moved := _flat(knuckle.global_position, last)
		last = knuckle.global_position
		run = run + 1 if brain.pushed.length() > 0.1 and touching and moved < 0.01 else 0
		longest = maxi(longest, run)
		if arrived < 0 and _flat(knuckle.global_position, spot) < 0.6:
			arrived = i
	assert_true(arrived >= 0 and arrived < 360, "it reaches its place east of him within 6 s (frame %d)" % arrived)
	assert_true(longest <= 15, "and presses on the post no more than 15 frames on the way (%d)" % longest)
	assert_true(abarax != null)
