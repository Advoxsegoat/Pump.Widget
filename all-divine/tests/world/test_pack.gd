extends TestCase
## The Hand's Pack (world/stretch/squad_def.gd, squad.gd; data/squads/hands_pack.tres, data/brains/pack_knuckle_2.tres, data/stretch/
## enc_hands_pack.tres; F3 systems Task 6, Part 1): three tier II Knuckles on the Rack Walk with no attack-token limit, who spread round
## him, start their attacks one after another a beat apart (a chain), and can be beaten by parrying. The Rose Bell slows them for good
## (`Squad.slow()`: the beat between one member's attack and the next one's start doubles; they are the Pack still). The Bell's own
## press, its pickup and the notice are the second part's tests (tests/world/test_items_notes.gd and the end of this file).
##
## Open-floor fights are played in the training yard with the same squad attached (PackStage.yard); the places of the Rack Walk in the
## real stretch region with the real encounter standing in from the host.

const BILIBARA := "res://world/bilibara/bilibara.tscn"
const ABARAX := "res://data/actors/abarax.tres"
const DIR := "user://save_test/pack"
const SEEDS: Array[int] = [1, 2, 3, 4, 5]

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


func _squad_def() -> SquadDef:
	return Registry.fetch(&"squads", &"hands_pack") as SquadDef


func _pack_def() -> EncounterDef:
	return Registry.fetch(&"stretch", &"hands_pack") as EncounterDef


# --- the data ---

func test_the_pack_data_is_a_squad_of_three_tier_ii_knuckles_without_tokens() -> void:
	var enc := _pack_def()
	assert_true(enc != null and enc.id == &"hands_pack", "the encounter loads")
	assert_eq(enc.placements.size(), 3, "three of them")
	var posts: Array[Vector3] = [Vector3(-18, 0, -22.5), Vector3(-22, 0, -21.5), Vector3(-24, 0, -23.5)]
	for i in 3:
		var placement := enc.placements[i]
		assert_eq(placement.def.id, &"knuckle_2", "post %d is a tier II Knuckle" % i)
		assert_vec_near(placement.at, posts[i], 1e-3, "post %d" % i)
		assert_eq(placement.facing_deg, 90.0, "facing east, toward someone coming from the lane")
		assert_true(placement.brain != null and placement.brain.ignores_tokens, "its brain ignores the attack tokens")
		assert_true(placement.brain_broken == null, "and it has no second brain: the Pack is the Pack after the ring")
	assert_true(enc.alarm, "one engaging engages the rest")
	assert_eq(enc.leash, 30.0, "a leash of 30 m")
	assert_true(enc.squad != null and enc.squad.id == &"hands_pack", "the encounter names its squad")
	var squad := _squad_def()
	assert_true(squad != null, "the squad's data loads")
	# The plan's 36 and 72 left a player who parries every blow with no time to turn between two blows (test_pack_parry.gd, and the report
	# for what stops him: a parry holds the body 26 frames and a turn of 120 degrees takes 10): 60 and 120 are the numbers he gets through at.
	assert_eq(squad.chain_gap_frames, 60, "60 frames between one attack and the next")
	assert_eq(squad.slowed_gap_frames, 120, "120 once the Bell has rung: twice")
	assert_eq(squad.falter_frames, 90, "a falter of 90 frames")
	assert_eq(squad.slowed_flag, &"pack_slowed", "the flag the saved game keeps")
	assert_eq(squad.weakness, &"rose_bell", "the Bell")
	assert_true(Registry.ids(&"stretch").has("hands_pack"), "the encounter is in the registry")
	var run_def := Registry.fetch(&"stretch", &"bilibara") as StretchDef
	assert_eq(run_def.encounters.size(), 7, "the stretch lists seven encounters")
	assert_true(run_def.encounters.has(enc), "the Pack among them")


func test_a_plain_tier_ii_takes_tokens_and_a_pack_member_does_not() -> void:
	var plain := load(PackStage.PLAIN_BRAIN) as BrainDef
	var pack := load(PackStage.PACK_BRAIN) as BrainDef
	assert_false(plain.ignores_tokens, "the def's own brain takes a token")
	assert_true(pack.ignores_tokens, "the pack's does not")
	assert_eq(pack.attack_rest, 0.5, "and rests half a second between attacks")
	assert_eq(plain.feint_chance, pack.feint_chance, "it is tier II's brain otherwise: the feints")
	assert_eq(plain.delay_chance, pack.delay_chance, "the delayed swings")
	assert_eq(plain.preferred_range, pack.preferred_range, "the range it keeps")


# Every move a foe's brain can lead to from its options (the move its moveset gives the option's action, and the moves the cancel
# windows of the clips open into, as the clip checker follows them).
func _reachable_moves(actor: Actor, brain: BrainDef) -> Array[MoveData]:
	var found: Array[MoveData] = []
	var seen := {}
	var queue: Array[StringName] = []
	for option in brain.attacks:
		queue.append(StringName(actor.def.moveset.get(option.action, &"")))
	while not queue.is_empty():
		var id: StringName = queue.pop_front()
		if id == &"" or seen.has(id):
			continue
		seen[id] = true
		var move := Registry.fetch(&"moves", id) as MoveData
		found.append(move)
		if not actor.rig.tree.has_animation(move.clip):
			continue
		for m in Marks.read(actor.rig.tree.get_animation(move.clip)):
			if m["kind"] == &"cancel_open" and m["args"].get("into") is Dictionary:
				for action: Variant in (m["args"]["into"] as Dictionary):
					queue.append(StringName(str(m["args"]["into"][action])))
	return found


func test_every_blow_the_pack_can_throw_can_be_parried() -> void:
	var arena := TestArena.make(self)
	var knuckle := TestArena.spawn(arena, load(PackStage.KNUCKLE_2) as ActorDef, Brain.new(), Vector3.ZERO, "Knuckle")
	await frames(2)
	var pack := load(PackStage.PACK_BRAIN) as BrainDef
	assert_false(pack.attacks.is_empty(), "the pack's brain has attacks")
	var moves := _reachable_moves(knuckle, pack)
	assert_true(moves.size() >= 3, "a string of at least three blows is followed (%d moves)" % moves.size())
	var seen := PackedStringArray()
	for move in moves:
		seen.append(String(move.id))
		for profile: HitProfile in move.hits.values():
			assert_eq(profile.perilous, HitProfile.Perilous.NONE, "%s: no blow of the pack's is perilous (a parry takes it)" % move.id)
	for option in pack.attacks:
		assert_eq(option.action, &"palm", "only the palm string: %s" % option.action)
	var plain := _reachable_moves(knuckle, load(PackStage.PLAIN_BRAIN) as BrainDef)
	var perilous := 0
	for move in plain:
		for profile: HitProfile in move.hits.values():
			perilous += 1 if profile.perilous != HitProfile.Perilous.NONE else 0
	assert_true(perilous > 0, "(the check can see a perilous blow: tier II's own brain has %d: %s)" % [perilous, seen])


# --- the fight in the yard ---

func test_an_engaged_pack_spreads_round_him() -> void:
	var run: Dictionary = await PackStage.yard(self, 1, Brain.new(), {calm = true})
	var player: Actor = run.player
	var members: Array[Actor] = run.members
	await frames(300)
	var angles := PackStage.bearings(members, player.global_position)
	var gaps := PackStage.gaps(angles)
	for gap in gaps:
		assert_true(gap >= 50.0 and gap <= 200.0, "every gap round him is between 50 and 200 degrees (gaps %s)" % [gaps])
	for m in members:
		var d := Vector2(m.global_position.x - player.global_position.x, m.global_position.z - player.global_position.z).length()
		assert_true(d < 3.6, "and each is close (%.1f m)" % d)


# Plays `frames_n` frames of the seeded fight in the yard against a Abarax who stands; returns {starts: [[frame, name]...], most: the
# most in an attack on one frame, hits: how many blows landed}.
func _fight(seed_number: int, frames_n: int, squad: bool) -> Dictionary:
	var run: Dictionary = await PackStage.yard(self, seed_number, Brain.new(), {squad = squad, brain = PackStage.PACK_BRAIN if squad else PackStage.PLAIN_BRAIN})
	var arena: Node = run.arena
	if not squad:
		var tokens := AttackTokens.new()
		tokens.name = "AttackTokens"
		arena.add_child(tokens)
	var members: Array[Actor] = run.members
	var starts: Array = []
	for m in members:
		m.runner.move_started.connect(func(move: MoveData) -> void:
			if move.kind == MoveData.Kind.ATTACK and move.id == m.def.moveset.get(&"palm"):
				starts.append([Game.play_frames, m.name]))
	var most := 0
	for f in frames_n:
		await frames(1)
		var count := 0
		for m in members:
			count += 1 if PackStage.attacking(m) else 0
		most = maxi(most, count)
	await PackStage.free_yard(self, run)
	return {starts = starts, most = most}


func test_the_pack_commits_together_a_beat_apart_and_ordinary_foes_do_not() -> void:
	var together := 0
	var plain_most := 0
	var worst_chain := 0
	for s in SEEDS:
		var with_squad: Dictionary = await _fight(s, 900, true)
		if with_squad.most >= 3:
			together += 1
		# the first three attack starts, the first chain: they fall within 2 x 36 + 120 frames
		var starts: Array = with_squad.starts
		if starts.size() >= 3:
			worst_chain = maxi(worst_chain, int(starts[2][0]) - int(starts[0][0]))
		var plain: Dictionary = await _fight(s, 900, false)
		plain_most = maxi(plain_most, plain.most)
		await frames(2)
	assert_true(together >= 3, "with the squad all three are in an attack at once in at least 3 of 5 seeds (%d)" % together)
	assert_true(plain_most <= 2, "the same three on the plain brain and AttackTokens never have more than 2 in an attack (%d)" % plain_most)
	assert_true(worst_chain > 0 and worst_chain <= 2 * 36 + 120, "the three attack starts of a chain fall within 2 x 36 + 120 frames (worst %d)" % worst_chain)
