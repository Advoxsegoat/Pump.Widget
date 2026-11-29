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
