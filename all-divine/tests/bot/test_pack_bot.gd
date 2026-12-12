extends TestCase
## The combat bot (policy mixed, reaction 14) against the Hand's Pack in the training yard, before the Rose Bell's ring and after it
## (F3 systems Task 6, the owner's question: "is doubling the gap enough of a difference?"). Measured for the owner, not asserted: the
## health he loses and the blows that land, each way, five seeds of 1,800 frames. The sweep is long (ten fights): it runs only with
## PACK_BOT_SWEEP=1, through the lane's lock, and writes out/pack_bot.txt. The test that always runs plays one seed for 300 frames each
## way, so that the harness cannot rot.

const MAIN := "res://main/main.tscn"
const OUT := "out/pack_bot.txt"  # under the project folder; not a res:// literal: a fresh checkout has no such file


func after_each() -> void:
	InputFeed.release()
	Game.reset()
	Arena.start_seed(0)


# One fight: the bot (mixed, reaction 14) in the yard against the Pack, which has been slowed first when `slowed`. {taken, dealt, deaths,
# hits (blows that landed on him as HIT), parried, guarded, evaded, blows (by attack: taken)}.
func _fight(seed_number: int, slowed: bool, frames_n: int) -> Dictionary:
	Game.reset()
	Arena.start_seed(seed_number)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	add_child(main)
	await frames(3)
	var arena := main.arena()
	arena.automatic = false
	arena.clear_foes()
	var members := PackStage.pack_in(arena, seed_number)
	var squad := Squad.new()
	squad.name = "Squad"
	arena.add_child(squad)
	squad.attach(members, Registry.fetch(&"squads", &"hands_pack") as SquadDef, null)
	if slowed:
		squad.slow()
	var bot := CombatBot.new()
	add_child(bot)
	bot.reaction_frames = 14
	bot.begin(main.player, arena, seed_number, CombatBot.Policy.MIXED)
	var outcomes := {}
	main.player.got_hit.connect(func(r: HitResult, _e: HitEvent) -> void:
		var name: String = HitResult.Outcome.keys()[r.outcome]
		outcomes[name] = int(outcomes.get(name, 0)) + 1)
	for f in frames_n:
		await frames(1)
	bot.finish()
	var result := {taken = bot.damage_taken, dealt = bot.damage_dealt, deaths = bot.deaths, hits = int(outcomes.get("HIT", 0)), parried = int(outcomes.get("PARRIED", 0)),
			guarded = int(outcomes.get("GUARDED", 0)), evaded = int(outcomes.get("EVADED", 0)), chains = squad.chains, alive = squad.living().size()}
	bot.queue_free()
	main.queue_free()
	await frames(2)
	return result


# One fight on the Rack Walk (the real stretch, only the Pack standing, he in the alley's middle facing west where the Pack comes from): the
# bot as in the yard, the Pack's `pass_range` as given, slowed first when `slowed`. The same result as `_fight`.
func _alley_fight(seed_number: int, slowed: bool, pass_range: float, frames_n: int) -> Dictionary:
	var def := Registry.fetch(&"squads", &"hands_pack") as SquadDef
	var kept := def.pass_range
	def.pass_range = pass_range
	Game.reset()
	Game.change(Game.State.PLAY)
	StretchRun.start_seed(seed_number)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = "user://save_test/pack_bot"
	main.stretch_start = "new"
	add_child(main)
	await frames(3)
	StretchQuiet.only(main, &"hands_pack")
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-14.0, 0, -22.5)))
	main.camera_rig.snap_now()
	await frames(30)
	var squad := main.stretch.encounters.squad(&"hands_pack")
	for m in main.stretch.encounters.foes(&"hands_pack"):
		(m.brain as EnemyBrain).engage_now()
	if slowed:
		squad.slow()
	var bot := CombatBot.new()
	add_child(bot)
	bot.reaction_frames = 14
	bot.begin(main.player, null, seed_number, CombatBot.Policy.MIXED)
	var outcomes := {}
	main.player.got_hit.connect(func(r: HitResult, _e: HitEvent) -> void:
		var name: String = HitResult.Outcome.keys()[r.outcome]
		outcomes[name] = int(outcomes.get(name, 0)) + 1)
	for f in frames_n:
		await frames(1)
	bot.finish()
	var result := {taken = bot.damage_taken, dealt = bot.damage_dealt, deaths = bot.deaths, hits = int(outcomes.get("HIT", 0)), parried = int(outcomes.get("PARRIED", 0)),
			guarded = int(outcomes.get("GUARDED", 0)), evaded = int(outcomes.get("EVADED", 0)), chains = squad.chains if squad != null else 0, alive = squad.living().size() if squad != null else 0}
	bot.queue_free()
	main.stretch.store = null
	main.queue_free()
	await frames(2)
	def.pass_range = kept
	InputFeed.release()
	Game.reset()
	StretchRun.start_seed(0)
	return result


func test_the_harness_plays_the_pack_on_the_rack_walk_before_and_after_the_ring() -> void:
	var before: Dictionary = await _alley_fight(1, false, 1.4, 300)
	var after: Dictionary = await _alley_fight(1, true, 1.4, 300)
	assert_true(before.chains + after.chains >= 1, "a chain was thrown (%s, %s)" % [before, after])


func test_sweep_the_bot_against_the_pack_on_the_rack_walk() -> void:
	# The owner's question for the alley round: a surround in the alley is harder than a column, by how much? Four rows: pass_range 0 (the
	# column) and 1.4 (the surround), each before the ring and after it; five seeds of 1,800 frames, mixed policy, reaction 14.
	if OS.get_environment("PACK_BOT_SWEEP") != "1":
		return
	var lines := PackedStringArray()
	for pass_range in [0.0, 1.4]:
		for slowed in [false, true]:
			var taken := 0.0
			var hits := 0
			var parried := 0
			var dealt := 0.0
			var deaths := 0
			for s in [1, 2, 3, 4, 5]:
				var r: Dictionary = await _alley_fight(s, slowed, pass_range, 1800)
				lines.append("rack walk pass_range %.1f %s seed %d: lost %.0f hp, %d blows landed, %d parried, %d guarded, %d evaded, dealt %.0f, deaths %d, %d chains, %d of 3 alive" % [pass_range, "after the ring" if slowed else "before the ring", s, r.taken, r.hits, r.parried, r.guarded, r.evaded, r.dealt, r.deaths, r.chains, r.alive])
				taken += r.taken
				hits += r.hits
				parried += r.parried
				dealt += r.dealt
				deaths += r.deaths
			lines.append("ROW rack walk pass_range %.1f, %s, five seeds of 1,800 frames: lost %.0f hp in all (%.1f a seed), %d blows landed (%.1f a seed), %d parried, dealt %.0f, %d deaths" % [pass_range, "after the ring" if slowed else "before the ring", taken, taken / 5.0, hits, hits / 5.0, parried, dealt, deaths])
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("out/pack_bot_alley.txt"), FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	for line in lines:
		print("PACKBOT ", line)
	assert_eq(lines.size(), 24, "twenty fights and four totals")


func test_the_harness_plays_the_pack_before_and_after_the_ring() -> void:
	var before: Dictionary = await _fight(1, false, 300)
	var after: Dictionary = await _fight(1, true, 300)
	assert_true(before.chains + after.chains >= 1, "a chain was thrown (%s, %s)" % [before, after])
	assert_true(before.alive == 3 and after.alive == 3, "(the Pack was whole at the end of 300 frames)")


func test_sweep_the_bot_against_the_pack_before_and_after_the_ring() -> void:
	if OS.get_environment("PACK_BOT_SWEEP") != "1":
		return
	var lines := PackedStringArray()
	for slowed in [false, true]:
		var taken := 0.0
		var hits := 0
		var parried := 0
		var dealt := 0.0
		var deaths := 0
		for s in [1, 2, 3, 4, 5]:
			var r: Dictionary = await _fight(s, slowed, 1800)
			lines.append("%s seed %d: lost %.0f hp, %d blows landed, %d parried, %d guarded, %d evaded, dealt %.0f, deaths %d, %d chains, %d of 3 alive" % ["after the ring" if slowed else "before", s, r.taken, r.hits, r.parried, r.guarded, r.evaded, r.dealt, r.deaths, r.chains, r.alive])
			taken += r.taken
			hits += r.hits
			parried += r.parried
			dealt += r.dealt
			deaths += r.deaths
		lines.append("%s, five seeds of 1,800 frames: lost %.0f hp in all (%.1f a seed), %d blows landed (%.1f a seed), %d parried, dealt %.0f, %d deaths" % ["after the ring" if slowed else "before", taken, taken / 5.0, hits, hits / 5.0, parried, dealt, deaths])
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	for line in lines:
		print("PACKBOT ", line)
	assert_eq(lines.size(), 12, "ten fights and two totals")
