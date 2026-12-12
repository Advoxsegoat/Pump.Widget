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


# --- the ring: Squad.slow() (the press of the item that calls it is the second part's) ---

# Plays on until all three of `members` are fighting, `limit` frames at most.
func _until_engaged(members: Array[Actor], limit := 600) -> bool:
	for i in limit:
		await frames(1)
		if members.all(func(m: Actor) -> bool: return (m.brain as EnemyBrain).mode == EnemyBrain.Mode.ENGAGED or (m.brain as EnemyBrain).mode == EnemyBrain.Mode.ATTACKING):
			return true
	return false


func test_slowing_the_pack_slows_it_once_and_it_stays_the_pack() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
	var run: StretchRun = w.run
	var squad: Squad = w.squad
	var members: Array[Actor] = w.members
	assert_true(squad != null, "the host made a squad over the encounter (the flag is not set)")
	assert_eq(members.size(), 3, "three members")
	var changed := []
	run.world_changed.connect(func(flag: StringName) -> void: changed.append(flag))
	var said := [0]
	squad.slowed.connect(func() -> void: said[0] += 1)
	assert_true(await _until_engaged(members), "the three are fighting him")
	assert_true(squad.awake() and squad.near(w.player.global_position), "awake and near")
	assert_eq(squad.gap(), 60, "the gap in force is the first")
	assert_true(squad.slow(), "the first slowing slows it")
	assert_eq(said[0], 1, "`slowed` once")
	assert_eq(changed, [&"pack_slowed"], "the flag is set and the world changed once")
	assert_true(run.flag(&"pack_slowed"), "the flag is the run's")
	assert_eq(squad.gap(), 120, "the gap in force is the slowed one from that frame")
	await frames(2)
	for m in members:
		var brain := m.brain as EnemyBrain
		assert_eq(brain.mode, EnemyBrain.Mode.ENGAGED, "%s stands down within 2 frames, in the fight (a stagger, not a rout)" % m.name)
		assert_true(brain.plan() == null and brain.commit_at == -1, "%s has no plan and no commit" % m.name)
	assert_false(squad.slow(), "a second slowing is no news")
	assert_eq([said[0], changed.size()], [1, 1], "and says and changes nothing")
	await frames(150)
	var host: EncounterHost = w.host
	assert_eq(host.foes(&"hands_pack").size(), 3, "after the falter there are still three")
	assert_true(host.squad(&"hands_pack") == squad, "of the same squad")
	for m in members:
		assert_true((m.brain as EnemyBrain).def.ignores_tokens, "%s's brain is the pack's still: no tokens" % m.name)
		assert_true((m.brain as EnemyBrain).mode != EnemyBrain.Mode.IDLE and (m.brain as EnemyBrain).mode != EnemyBrain.Mode.RETREATING, "%s fights" % m.name)
	await frames(240)
	var slots := 0
	for m in members:
		slots += 0 if is_nan(squad.slot_of(m)) else 1
	assert_eq(slots, 3, "and each has its place round him again")
	await PackStage.free_walk(self, w)


const MAIN := "res://main/main.tscn"


# The game's scene with a new game in the stretch and the Pack its only encounter; he stands at `start` facing `facing_deg` (a tough one).
func _main_game(start: Vector3, facing_deg: float) -> Main:
	Game.reset()
	Game.change(Game.State.PLAY)
	StretchRun.start_seed(1)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "new"
	track(main)
	await frames(3)
	StretchQuiet.only(main, &"hands_pack")
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(facing_deg)), start))
	main.camera_rig.snap_now()
	await frames(30)  # (a foe is made on each play frame once he is within reach)
	return main


func test_the_ring_staggers_the_pack_where_it_stands_and_then_they_fight_as_the_pack() -> void:
	# The owner's word: "it slows them does not get rid of them at all". Each living member shows a reaction on the frame of the ring and
	# wears the petal burst, holds back for falter_frames without attacking, moves no more than 2 m, stays in the picture if it was in it,
	# is not made finishable or posture-broken, and then fights again as the Pack.
	var main := await _main_game(Vector3(-11.0, 0, -22.5), 270.0)
	var host := main.stretch.encounters
	var squad := host.squad(&"hands_pack")
	var members: Array[Actor] = host.foes(&"hands_pack")
	for m in members:
		(m.brain as EnemyBrain).engage_now()
	assert_true(await _until_engaged(members), "(the three fight him)")
	await frames(200)
	var from := {}
	var posture := {}
	var inside := {}
	for m in members:
		from[m.name] = m.global_position
		posture[m.name] = m.stats.posture
		inside[m.name] = PackStage.picture_gap(main, m.global_position) <= 0.0
	var in_picture := 0
	for m in members:
		in_picture += 1 if inside[m.name] else 0
	assert_true(in_picture >= 2, "(at least two of them are in the picture when it rings: %d)" % in_picture)
	var bursts := {}
	var attacks := {}
	var reeled := {}
	for m in members:
		bursts[m.name] = 0
		attacks[m.name] = 0
		reeled[m.name] = 0
		(m.get_node(^"ActorFx") as ActorFx).shown.connect(func(id: StringName, _node: Node3D) -> void:
			bursts[m.name] += 1 if id == &"petal_burst" else 0)
		m.runner.move_started.connect(func(move: MoveData) -> void:
			attacks[m.name] += 1 if move.kind == MoveData.Kind.ATTACK else 0
			reeled[m.name] += 1 if move.id == &"posture_broken" else 0)
	var chains := squad.chains
	assert_true(squad.slow(), "the ring slows the Pack")
	for m in members:
		assert_true(m.runner.current != null and m.runner.current.kind == MoveData.Kind.REACTION, "%s shows a reaction on the frame of the ring" % m.name)
		assert_eq(bursts[m.name], 1, "%s wears the petal burst" % m.name)
	var worst := {}
	var out_of := []
	for f in squad.def.falter_frames - 2:
		await frames(1)
		for m in members:
			worst[m.name] = maxf(float(worst.get(m.name, 0.0)), Vector2(m.global_position.x - from[m.name].x, m.global_position.z - from[m.name].z).length())
			if inside[m.name] and PackStage.picture_gap(main, m.global_position) > 0.0:
				out_of.append("%s at frame %d" % [m.name, f])
	assert_true(out_of.is_empty(), "no member that was in the picture leaves it (%s)" % [out_of])
	print("PACK stagger: furthest each stood from where it was at the ring over %d frames: %s m; first reaction frame ok; in the picture %d of 3" % [squad.def.falter_frames - 2, members.map(func(m: Actor) -> String: return "%.2f" % float(worst[m.name])), in_picture])
	for m in members:
		assert_eq(attacks[m.name], 0, "%s attacks nobody for the %d frames of the falter" % [m.name, squad.def.falter_frames])
		assert_true(float(worst[m.name]) <= 2.0, "%s moves no more than 2 m from where it stood (%.2f m)" % [m.name, float(worst[m.name])])
		assert_false(m.is_in_group(Actor.FINISHABLE_GROUP), "%s is not made finishable" % m.name)
		assert_true(reeled[m.name] == 0 and m.stats.posture >= float(posture[m.name]), "%s's posture is not broken (%.1f of %.1f)" % [m.name, m.stats.posture, float(posture[m.name])])
	var fought := 0
	for f in 600:
		await frames(1)
		fought = members.filter(func(m: Actor) -> bool: return attacks[m.name] > 0).size()
		if fought == 3:
			break
	assert_eq(fought, 3, "then all three fight again: each throws a blow")
	assert_true(squad.chains > chains, "as a chain, the Pack")
	assert_eq(squad.gap(), 120, "with the slowed beat")
	for m in members:
		assert_false(is_nan(squad.slot_of(m)), "%s has its place round him" % m.name)
		assert_true((m.brain as EnemyBrain).def.ignores_tokens, "%s's brain is the pack's" % m.name)


# --- the falter's hold ---

func test_no_member_starts_an_attack_through_the_whole_hold_of_a_falter() -> void:
	# The hold is `falter_frames`; the brain's own rest between attacks (half a second) would let them throw a blow within the 48 frames of
	# the stagger and the rest. With the hold set long (a copy of the squad's def, 300 frames: without the gate they throw their first blow at about frame 195, so 300 leaves a wide margin) nobody attacks until it is over, then one does.
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
	var squad: Squad = w.squad
	var members: Array[Actor] = w.members
	squad.def = squad.def.duplicate() as SquadDef
	squad.def.falter_frames = 300
	assert_true(await _until_engaged(members), "(the three fight him)")
	await frames(30)
	var starts: Array[int] = []
	var begin := Game.play_frames
	for m in members:
		m.runner.move_started.connect(func(move: MoveData) -> void:
			if move.kind == MoveData.Kind.ATTACK:
				starts.append(Game.play_frames - begin))
	assert_true(squad.slow(), "the squad slows: the hold begins")
	for i in 430:
		await frames(1)
	starts.sort()
	print("PACK falter hold: falter_frames 300, attacks started at frames %s after it" % [starts])
	assert_true(not starts.is_empty(), "they fight again after the hold")
	assert_true(starts.is_empty() or starts[0] >= 299, "no attack starts before the hold is over (the first at frame %s of 300)" % [starts[0] if not starts.is_empty() else -1])
	assert_true(starts.is_empty() or starts[0] <= 420, "and one does within 120 frames after it (the first at frame %s)" % [starts[0] if not starts.is_empty() else -1])
	await PackStage.free_walk(self, w)


# --- the Bell's press: the item button on a run (Interactor -> StretchRun.use_item) ---

func _bell_data() -> SaveData:
	var data := SaveData.new_game()
	data.add_item(&"rose_bell")
	return data


# One press of `item`, and the frame it is read on.
func _press_item() -> void:
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	await frames(1)
	InputFeed.release()
	await frames(1)


func test_the_first_ring_slows_and_staggers_the_pack_and_a_later_ring_only_sounds_and_shows() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0, {data = _bell_data()})
	var run: StretchRun = w.run
	var squad: Squad = w.squad
	var members: Array[Actor] = w.members
	var changed := []
	var said := []
	var slowed := [0]
	run.world_changed.connect(func(flag: StringName) -> void: changed.append(flag))
	run.said.connect(func(text: String) -> void: said.append(text))
	squad.slowed.connect(func() -> void: slowed[0] += 1)
	assert_true(await _until_engaged(members), "(the three fight him)")
	await frames(60)
	assert_eq(squad.gap(), 60, "(the first beat)")
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var rung := -1
	for i in 4:
		await frames(1)
		if Sfx.last_played().has(&"rose_bell"):
			rung = i
			break
	assert_true(rung >= 0, "one press of the item button rings the Bell: its cue sounds (%d)" % rung)
	InputFeed.release()
	assert_eq(slowed[0], 1, "the Pack is slowed once")
	assert_eq(changed, [&"pack_slowed"], "the flag is set and the world changed once")
	assert_eq(squad.gap(), 120, "the beat is the slowed one")
	assert_eq(said, ["The Pack falters."], "the Hud is told once: The Pack falters.")
	assert_eq(get_tree().get_nodes_in_group(GroundWave.GROUP).size(), 1, "a ring spreads on the ground from his feet")
	for m in members:
		assert_true(m.runner.current != null and m.runner.current.kind == MoveData.Kind.REACTION, "%s is staggered" % m.name)
	await frames(70)
	await _press_item()
	assert_eq([slowed[0], changed.size(), said.size()], [1, 1, 1], "a later ring slows nothing, changes nothing and says nothing")
	await PackStage.free_walk(self, w)


func test_a_later_ring_has_its_cue_and_its_ring_and_nothing_more() -> void:
	var data := _bell_data()
	data.memory.set_flag(&"pack_slowed")
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0, {data = data})
	var run: StretchRun = w.run
	var changed := []
	run.world_changed.connect(func(flag: StringName) -> void: changed.append(flag))
	assert_true(await _until_engaged(w.members), "(the three fight him)")
	await frames(40)
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var rung := false
	for i in 4:
		await frames(1)
		rung = rung or Sfx.last_played().has(&"rose_bell")
	InputFeed.release()
	assert_true(rung, "the cue sounds")
	assert_eq(get_tree().get_nodes_in_group(GroundWave.GROUP).size(), 1, "and the ring is seen")
	assert_eq(changed, [], "but nothing changes")
	assert_eq((w.squad as Squad).gap(), 120, "(still the slowed beat)")
	await PackStage.free_walk(self, w)


func test_the_bell_does_nothing_to_a_pack_asleep_or_out_of_reach_and_nothing_with_no_bell_held() -> void:
	# asleep: he stands 18 m from the nearest post, the Pack has not seen him
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(0.0, 0, -22.5), 270.0, {data = _bell_data()})
	var squad: Squad = w.squad
	assert_false(squad.awake(), "(the Pack is asleep to him)")
	await _press_item()
	assert_false(squad.is_slowed(), "asleep: it is not slowed")
	assert_false((w.run as StretchRun).flag(&"pack_slowed"), "and no flag is set")
	await PackStage.free_walk(self, w)
	# asleep within reach: he stands 13 m from the first post, facing away from it; the Pack has not seen him, and the Bell's ring (it
	# sounds and shows) slows nothing: `near()` would say yes, so what answers is `awake()`
	var close: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-5.0, 0, -22.5), 90.0, {data = _bell_data()})
	var close_squad: Squad = close.squad
	assert_false(close_squad.awake(), "(the Pack is asleep to him)")
	assert_true(close_squad.near(close.player.global_position), "(and he is within its reach: 13 m from the first post)")
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var close_rung := false
	for i in 3:
		await frames(1)
		close_rung = close_rung or Sfx.last_played().has(&"rose_bell")
	InputFeed.release()
	assert_true(close_rung, "asleep and near: the ring still sounds")
	assert_eq(get_tree().get_nodes_in_group(GroundWave.GROUP).size(), 1, "and shows")
	assert_false(close_squad.awake(), "(still asleep)")
	assert_false(close_squad.is_slowed(), "asleep and within reach: it is not slowed")
	assert_false((close.run as StretchRun).flag(&"pack_slowed"), "and no flag is set")
	await PackStage.free_walk(self, close)
	# out of reach: awake, but 17 m or more from the nearest of them
	var far: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(0.0, 0, -22.5), 270.0, {data = _bell_data()})
	var far_squad: Squad = far.squad
	for m in far.members:
		(m.brain as EnemyBrain).engage_now()
	await frames(2)
	assert_true(far_squad.awake() and not far_squad.near(far.player.global_position), "(awake, and 17 m or more off)")
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var rung := false
	for i in 3:
		await frames(1)
		rung = rung or Sfx.last_played().has(&"rose_bell")
	InputFeed.release()
	assert_true(rung, "out of reach the cue still sounds")
	assert_false(far_squad.is_slowed(), "but it is not slowed")
	await PackStage.free_walk(self, far)
	# no Bell: nothing at all
	var bare: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
	assert_true(await _until_engaged(bare.members), "(the three fight him)")
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var cue := false
	for i in 3:
		await frames(1)
		cue = cue or Sfx.last_played().has(&"rose_bell")
	InputFeed.release()
	assert_false(cue, "no Bell held: no cue")
	assert_false((bare.squad as Squad).is_slowed(), "no effect")
	assert_eq(get_tree().get_nodes_in_group(GroundWave.GROUP).size(), 0, "no ring")
	await PackStage.free_walk(self, bare)


func test_a_ring_is_at_most_one_each_60_play_frames() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0, {data = _bell_data()})
	var cues := [0]
	var count_cue := func() -> void:
		cues[0] += Sfx.last_played().count(&"rose_bell")
	await frames(3)
	for round in 2:
		InputFeed.apply({"pressed": PackedStringArray([&"item"])})
		for i in 3:
			await frames(1)
			count_cue.call()
		InputFeed.release()
		await frames(1)
	assert_eq(cues[0], 1, "two presses within 60 frames ring once")
	await frames(70)
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	for i in 3:
		await frames(1)
		count_cue.call()
	InputFeed.release()
	assert_eq(cues[0], 2, "and one after the 60 frames rings again")
	await PackStage.free_walk(self, w)


func test_a_slowed_pack_is_still_the_pack_after_a_rest_a_death_and_a_load() -> void:
	var store := SaveStore.new(DIR)
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0, {store = store})
	var run: StretchRun = w.run
	assert_true(await _until_engaged(w.members), "(the three fight him)")
	(w.squad as Squad).slow()
	assert_true(store.read().memory.has(&"pack_slowed"), "the file has the flag")
	run.rest(run.def.shrines[0])
	assert_true(w.host.squad(&"hands_pack") == null, "a rest takes the squad away with the foes")
	await frames(60)
	_assert_slowed_pack(w.host, "after a rest")
	(w.player as Actor).die()
	await frames(60 * 3 + 90)
	_assert_slowed_pack(w.host, "after a death and the stand-up")
	await PackStage.free_walk(self, w)
	var saved := SaveStore.new(DIR).read()
	assert_true(saved.memory.has(&"pack_slowed"), "(the file still has it)")
	var again: Dictionary = await PackStage.rack_walk(self, 2, Brain.new(), Vector3(-36.1, 0, -3.1), 90.0, {data = saved})
	await frames(30)
	_assert_slowed_pack(again.host, "from a run started on the saved file")
	await PackStage.free_walk(self, again)


# A Squad node over three members with the pack's brain, slowed: the gap in force is 120.
func _assert_slowed_pack(host: EncounterHost, when: String) -> void:
	var squad := host.squad(&"hands_pack")
	assert_true(squad != null, "%s: a Squad node is there" % when)
	if squad == null:
		return
	assert_eq(squad.gap(), 120, "%s: its gap is 120" % when)
	assert_true(squad.is_slowed(), "%s: it is slowed" % when)
	assert_eq(host.foes(&"hands_pack").size(), 3, "%s: three members" % when)
	for m in host.foes(&"hands_pack"):
		assert_true((m.brain as EnemyBrain).def.ignores_tokens, "%s: %s has the pack's brain" % [when, m.name])


# The attack starts of each chain of a seeded fight: Array of [chain number, frame, member name].
func _chains(seed_number: int, frames_n: int, slowed: bool) -> Array:
	var run: Dictionary = await PackStage.yard(self, seed_number, Brain.new())
	var squad: Squad = run.squad
	if slowed:
		squad.slow()
	var starts: Array = []
	for m in run.members:
		m.runner.move_started.connect(func(move: MoveData) -> void:
			if move.kind == MoveData.Kind.ATTACK and move.id == m.def.moveset.get(&"palm"):
				starts.append([squad.chains, Game.play_frames, m.name]))
	await frames(frames_n)
	await PackStage.free_yard(self, run)
	return starts


func test_the_gap_between_a_chains_attacks_doubles_after_the_ring() -> void:
	for slowed in [false, true]:
		var gaps: Array[int] = []
		for s in SEEDS:
			var starts: Array = await _chains(s, 1500 if slowed else 1000, slowed)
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
		var total := 0
		for g in gaps:
			total += g
		var mean := float(total) / float(maxi(gaps.size(), 1))
		var want := 120.0 if slowed else 60.0
		print("PACK gaps %s: mean %.1f over %d gaps (%s)" % ["after the ring" if slowed else "before", mean, gaps.size(), gaps])
		assert_true(gaps.size() >= 8, "enough chains were met (%d gaps)" % gaps.size())
		assert_true(absf(mean - want) <= 12.0, "%s: the mean of the frames between successive attack starts of a chain is %.0f, within 12 of %.0f (%s)" % ["after the ring" if slowed else "before", mean, want, gaps])


# --- the chain ---

func test_the_others_are_given_their_beats_in_the_order_they_stand_round_him_from_the_first_clockwise() -> void:
	var run: Dictionary = await PackStage.yard(self, 3, Brain.new())
	var members: Array[Actor] = run.members
	var squad: Squad = run.squad
	var player: Actor = run.player
	var seen := {order = [], frames = [], bearings = {}}
	for m in members:
		(m.brain as EnemyBrain).attack_chosen.connect(func() -> void:
			if seen.order.size() >= 3:
				return
			if seen.order.is_empty():
				for each in members:
					seen.bearings[each.name] = rad_to_deg(atan2(each.global_position.x - player.global_position.x, each.global_position.z - player.global_position.z))
			seen.order.append(String(m.name))
			seen.frames.append(Game.play_frames))
	await frames(700)
	assert_eq(seen.order.size(), 3, "all three chose in the first chain")
	var first: String = seen.order[0]
	# clockwise on the picture (x east, z south) is the angle falling: the others, by how far the angle falls from the first
	var rest: Array = []
	for m in members:
		if m.name != first:
			rest.append([fposmod(float(seen.bearings[first]) - float(seen.bearings[m.name]), 360.0), String(m.name)])
	rest.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	assert_eq(seen.order.slice(1), [rest[0][1], rest[1][1]], "the second is the next one clockwise from the first, the third after it (bearings %s)" % [seen.bearings])
	for i in [1, 2]:
		var beat: int = int(seen.frames[i]) - int(seen.frames[0])
		assert_true(absi(beat - i * squad.gap()) <= 6, "member %d chose %d frames after the first (%d expected)" % [i, beat, i * squad.gap()])
	await PackStage.free_yard(self, run)


func test_a_member_that_cannot_attack_when_its_beat_comes_is_passed_over_when_the_chain_ends() -> void:
	var run: Dictionary = await PackStage.yard(self, 4, Brain.new())
	var members: Array[Actor] = run.members
	var squad: Squad = run.squad
	# the third member of the chain has nothing to throw (a brain with no attacks: its beat comes and it chooses nothing)
	var starts := []
	var mute: Actor
	for m in members:
		(m.brain as EnemyBrain).attack_chosen.connect(func() -> void:
			if starts.is_empty():
				starts.append(m.name)
				var others: Array[Actor] = []
				for each in members:
					if each != m:
						others.append(each)
				# whichever of the others is last in the order gets no attacks
				var latest: Actor = others[0] if (others[0].brain as EnemyBrain).commit_at > (others[1].brain as EnemyBrain).commit_at else others[1]
				mute = latest
				var def := ((latest.brain as EnemyBrain).def).duplicate() as BrainDef
				def.attacks = [] as Array[AttackOption]
				(latest.brain as EnemyBrain).def = def)
	var ended := -1
	var began := -1
	for f in 900:
		await frames(1)
		if began < 0 and squad.chain_running():
			began = f
		if began >= 0 and ended < 0 and not squad.chain_running():
			ended = f
			break
	assert_true(began >= 0 and ended >= 0, "a chain began and ended (frames %d, %d)" % [began, ended])
	var length := ended - began
	assert_true(length <= 2 * squad.gap() + 120 + 2, "it ended by the 2 x gap + 120 frames it is given (%d)" % length)
	assert_true(length >= 2 * squad.gap() + 100, "and not before: the one that cannot attack was waited for (%d)" % length)
	for m in members:
		assert_eq((m.brain as EnemyBrain).commit_at, -1, "%s: every beat is spent or taken back" % m.name)
	await PackStage.free_yard(self, run)


func test_a_member_that_dies_in_the_middle_of_a_chain_does_not_hold_the_chain_up() -> void:
	# (a requirement of the brief's section d the first part had no test for: a member that cannot attack when its beat comes, dead)
	var run: Dictionary = await PackStage.yard(self, 2, Brain.new())
	var members: Array[Actor] = run.members
	var squad: Squad = run.squad
	var began := -1
	for f in 900:
		await frames(1)
		if squad.chain_running():
			began = f
			break
	assert_true(began >= 0, "a chain began")
	var follower: Actor = null
	for m in members:
		if (m.brain as EnemyBrain).commit_at > Game.play_frames:
			follower = m
	assert_true(follower != null, "(one of the others is still waiting for its beat)")
	follower.die()
	var ended := -1
	for f in 2 * squad.gap() + 200:
		await frames(1)
		if not squad.chain_running():
			ended = f
			break
	assert_true(ended >= 0 and ended <= 2 * squad.gap() + 130, "the chain ends in its time without the dead one (frame %d)" % ended)
	assert_eq(squad.living().size(), 2, "two are left")
	for m in squad.living():
		assert_eq((m.brain as EnemyBrain).commit_at, -1, "%s has no beat left" % m.name)
	var chains := squad.chains
	await frames(600)
	assert_true(squad.chains > chains, "and the two go on chaining (%d chains more)" % (squad.chains - chains))
	await PackStage.free_yard(self, run)


func test_one_member_left_is_a_plain_member_of_the_pack_with_no_chain() -> void:
	var run: Dictionary = await PackStage.yard(self, 5, Brain.new())
	var members: Array[Actor] = run.members
	var squad: Squad = run.squad
	var player: Actor = run.player
	await frames(5)
	members[0].die()
	members[1].die()
	await frames(5)
	assert_eq(squad.living().size(), 1, "one is left")
	var chains := squad.chains
	await frames(900)
	assert_eq(squad.chains, chains + 0 if not squad.chain_running() else squad.chains, "(no chain begins for one)")
	assert_false(squad.chain_running(), "none runs")
	assert_false(is_nan(squad.slot_of(members[2])), "its place is the base line: it has one")
	assert_true(Vector2(members[2].global_position.x - player.global_position.x, members[2].global_position.z - player.global_position.z).length() < 3.0, "and it fights him")
	await PackStage.free_yard(self, run)


func test_his_death_a_rest_and_the_encounter_standing_out_drop_the_chain() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
	var run: StretchRun = w.run
	var host: EncounterHost = w.host
	var squad: Squad = w.squad
	var members: Array[Actor] = w.members
	# his death
	for i in 900:
		await frames(1)
		if squad.chain_running():
			break
	assert_true(squad.chain_running(), "a chain began")
	(w.player as Actor).die()
	await frames(3)
	assert_false(squad.chain_running(), "his death drops it")
	for m in members:
		assert_eq((m.brain as EnemyBrain).commit_at, -1, "%s: no beat is left" % m.name)
	await frames(60 * 3 + 120)
	# a rest
	squad = host.squad(&"hands_pack")
	members = host.foes(&"hands_pack")
	assert_true(squad != null and members.size() == 3, "(the Pack stood in again after the stand-up)")
	(w.player as Actor).place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-11.0, 0, -22.5)))
	for i in 900:
		await frames(1)
		if squad.chain_running():
			break
	assert_true(squad.chain_running(), "a second chain began")
	run.rest(run.def.shrines[0])
	assert_true(host.squad(&"hands_pack") == null, "a rest takes the squad away with the foes")
	assert_false(is_instance_valid(squad) and squad.is_inside_tree(), "out of the tree")
	await frames(60)
	# the encounter standing out: he walks far away while it is calm
	squad = host.squad(&"hands_pack")
	assert_true(squad != null, "(it stood in again)")
	for m in host.foes(&"hands_pack"):
		(m.brain as EnemyBrain).engage_now()
	(w.player as Actor).place(Transform3D(Basis(), Vector3(30.0, 0, -2.5)))  # 52 m from the posts: past the 44 m the encounter stands out at
	for i in 3000:  # (the Pack leaves off, walks home, stands idle: then the encounter stands out)
		await frames(1)
		if host.foes(&"hands_pack").is_empty():
			break
	assert_true(host.foes(&"hands_pack").is_empty(), "(the encounter stood out: its foes are gone)")
	assert_true(host.squad(&"hands_pack") == null, "the encounter standing out takes its squad away with it")
	assert_false(is_instance_valid(squad) and squad.is_inside_tree(), "and the squad is out of the tree")
	await PackStage.free_walk(self, w)


func test_a_rest_with_all_three_mid_attack_takes_the_pack_away_cleanly_and_they_stand_in_and_fight_again() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 2, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
	var run: StretchRun = w.run
	var host: EncounterHost = w.host
	var members: Array[Actor] = w.members
	var all_at_once := false
	for i in 1500:
		await frames(1)
		if members.all(func(m: Actor) -> bool: return is_instance_valid(m) and PackStage.attacking(m)):
			all_at_once = true
			break
	assert_true(all_at_once, "all three were in an attack at once")
	run.rest(run.def.shrines[0])
	await frames(300)
	assert_true(host.squad(&"hands_pack") != null or host.foes(&"hands_pack").size() == 3, "(they stand in again: he is within reach of them)")
	(w.player as Actor).place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-11.0, 0, -22.5)))
	var fought := false
	for i in 900:
		await frames(1)
		var again := host.foes(&"hands_pack")
		if again.size() == 3 and again.any(func(m: Actor) -> bool: return PackStage.attacking(m)):
			fought = true
			break
	assert_true(fought, "and they fight him again")
	await PackStage.free_walk(self, w)


func test_the_stretchs_hash_takes_the_squads_state_in() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-11.0, 0, -22.5), 270.0)
	var run: StretchRun = w.run
	var squad: Squad = w.squad
	var quiet := run.state_hash()
	assert_eq(squad.hash_part(), [0, 60], "no chain, the first gap")
	for i in 900:
		await frames(1)
		if squad.chain_running():
			break
	assert_eq(squad.hash_part(), [1, 60], "a chain runs")
	var parts: Array = run.encounters.hash_part()
	assert_true(str(parts).contains("[1, 60]"), "the encounters' hash part carries it (%s)" % [parts])
	var before := run.state_hash()
	squad.slow()
	assert_eq(squad.hash_part(), [0, 120], "slowed: the chain is dropped and the gap is the second")
	assert_ne(run.state_hash(), before, "and the stretch's hash moved with it")
	assert_ne(before, quiet, "(it moved while the chain ran, as everything does)")
	await PackStage.free_walk(self, w)


func test_the_pack_posts_are_standing_ground_in_the_rack_walk() -> void:
	var w: Dictionary = await PackStage.rack_walk(self, 1, Brain.new(), Vector3(-36.1, 0, -3.1), 90.0)
	var walk := Rect2(-35, -25, 60, 5)
	var ball := SphereShape3D.new()
	ball.radius = 0.6
	var space := (w.region as Region).get_world_3d().direct_space_state
	for placement in _pack_def().placements:
		var post := placement.at
		assert_true(StretchGround.stands(w.region, post), "%s is standing ground" % post)
		assert_true(walk.has_point(Vector2(post.x, post.z)), "%s is inside the Rack Walk (x -35..25, z -25..-20)" % post)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = ball
		query.transform = Transform3D(Basis(), post + Vector3(0, 0.65, 0))
		query.collision_mask = Layers.WORLD
		assert_true(space.intersect_shape(query, 1).is_empty(), "%s has 0.6 m of clearance" % post)
		for shrine_def in (w.run as StretchRun).def.shrines:
			assert_true(Vector2(post.x - shrine_def.respawn.x, post.z - shrine_def.respawn.z).length() >= 12.0, "%s is 12 m or more from %s's respawn" % [post, shrine_def.id])
	await PackStage.free_walk(self, w)
