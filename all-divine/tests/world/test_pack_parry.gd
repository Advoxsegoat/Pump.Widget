extends TestCase
## The Hand's Pack can be beaten by skill (F3 systems Task 6; the owner: "they can be [beaten] by skill parrying"). A player who parries
## every blow (tests/support/parry_bot.gd: it turns to the foe whose blow lands next and taps guard so that the parry window covers it,
## honouring the parry refresh) gets through the Pack's first whole chain, all three members' attacks, without a blow landing on him.
## Played in the training yard with the squad attached and on the Rack Walk, five seeds each, before the Bell's ring and after it
## (`Squad.slow()`).
##
## The ParryBot is perfect play, not a person's: it reads each clip's marks (hitbox_on) and the move's elapsed time, taps guard five frames
## before the blow lands, and turns on the foe's mind (`brain.plan()`), which no player can see. What this proves is that the beat (the gap
## between one member's attack and the next one's start) leaves room for a flawless player to turn and parry every blow; not what a person
## does with it (the reviewer's reaction probe: a person's 10 to 14 frame reaction stops about 10 of the first 15 blows). Seeded fights are not the same on every machine, so each place must see at least 3 of 5 seeds through (the aim and
## the count measured here: 5 of 5; the report says), and the failing seeds say what hit him.

const SEEDS: Array[int] = [1, 2, 3, 4, 5]
const AT_LEAST := 3
## A fight is over when the three have each thrown an attack and none is throwing one, or after this many frames.
const LIMIT := 1200
const OUT := "out/pack_parry.txt"  # under the project folder; not a res:// literal: a fresh checkout has no such file

var _lines := PackedStringArray()
## The Pack's data says `pass_range` 1.4: the alley round (the Pack surrounds him on the Rack Walk, blows come from both sides). The Rack Walk
## sweeps play the Pack's data as it is, and one test holds the value (a data line set to 0 turns the surround off and goes red here).
const DATA_PASS_RANGE := 1.4


func after_each() -> void:
	InputFeed.release()
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


# Plays the fight of `run` (a stage's dictionary) against the ParryBot `bot` until the first chain is through: {unhit, hp, outcomes,
# starts, parried, guarded, taps, late, frames}.
func _through(run: Dictionary, bot: ParryBot) -> Dictionary:
	var player: Actor = run.player
	var members: Array[Actor] = run.members
	var outcomes := PackedStringArray()
	player.got_hit.connect(func(result: HitResult, _event: HitEvent) -> void: outcomes.append(HitResult.Outcome.keys()[result.outcome]))
	var thrown := {}
	var sides := {north = 0, south = 0, east = 0, west = 0}
	for m in members:
		m.runner.move_started.connect(func(move: MoveData) -> void:
			if move.kind == MoveData.Kind.ATTACK:
				thrown[m.name] = true
				sides["north" if m.global_position.z < player.global_position.z else "south"] += 1
				sides["east" if m.global_position.x > player.global_position.x else "west"] += 1)
	var frames_played := 0
	var before := player.stats.hp
	for f in LIMIT:
		await frames(1)
		frames_played = f + 1
		if thrown.size() >= members.size() and members.all(func(m: Actor) -> bool: return not PackStage.attacking(m)):
			break
	var parried := outcomes.count("PARRIED")
	var guarded := outcomes.count("GUARDED")
	var hit := outcomes.count("HIT") + outcomes.count("GUARD_BREAK") + outcomes.count("GRABBED") + outcomes.count("CAUGHT")
	return {unhit = player.stats.hp >= before and hit == 0, hp = player.stats.hp, outcomes = outcomes, thrown = thrown.size(), parried = parried, guarded = guarded,
			taps = bot.taps, late = bot.late, frames = frames_played, sides = sides}


func _sweep(label: String, stage: Callable, slowed: bool, both_sides := false) -> void:
	var through := 0
	var parried := 0
	var guarded := 0
	var north := 0
	var south := 0
	var east := 0
	var west := 0
	for s in SEEDS:
		var bot := ParryBot.new()
		var run: Dictionary = await stage.call(s, bot)
		if slowed:
			await frames(2)
			(run.squad as Squad).slow()
			await frames(150)  # the falter is over and they are back round him
		var result: Dictionary = await _through(run, bot)
		_lines.append("%s seed %d: unhit %s, hp %.0f, %d of 3 threw, outcomes %s, taps %d (%d late), %d frames" % [label, s, result.unhit, result.hp, result.thrown, result.outcomes, result.taps, result.late, result.frames])
		if result.unhit and result.thrown >= 3:
			through += 1
		parried += result.parried
		guarded += result.guarded
		north += result.sides.north
		south += result.sides.south
		east += result.sides.east
		west += result.sides.west
		if run.has("arena"):
			await PackStage.free_yard(self, run)
		else:
			(run.region as Node).queue_free()
			await frames(2)
			Game.reset()
			Game.change(Game.State.PLAY)
	_lines.append("%s: %d of %d seeds through the first chain unhit (%d blows parried, %d guarded; blows thrown from the north side of him %d, from the south %d, from the east %d, from the west %d)" % [label, through, SEEDS.size(), parried, guarded, north, south, east, west])
	print("PACK parry ", _lines[-1])
	if both_sides:
		assert_true(north > 0 and south > 0, "%s: blows came from both sides of him (north %d, south %d)" % [label, north, south])
		assert_true(east > 0 and west > 0, "%s: and from both ends of the alley, not one column (east %d, west %d)" % [label, east, west])
	_write()
	assert_true(through >= AT_LEAST, "%s: at least %d of %d seeds through the first chain unhit (%d); %s" % [label, AT_LEAST, SEEDS.size(), through, "; ".join(_lines.slice(-6))])


func _yard(s: int, bot: ParryBot) -> Dictionary:
	return await PackStage.yard(self, s, bot, {tough = false})


# On the Rack Walk he stands in the middle of the alley a few metres from where the Pack's first foe is posted, facing it.
func _walk(s: int, bot: ParryBot) -> Dictionary:
	return await PackStage.rack_walk(self, s, bot, Vector3(-11.0, 0, -22.5), 270.0, {tough = false})


func test_the_packs_data_has_the_alley_round_on() -> void:
	assert_eq((Registry.fetch(&"squads", &"hands_pack") as SquadDef).pass_range, DATA_PASS_RANGE, "the Hand's Pack has pass_range %.1f in its data (the Rack Walk sweeps play it as it is)" % DATA_PASS_RANGE)


func test_a_player_who_parries_every_blow_is_through_the_first_chain_unhit_in_the_yard() -> void:
	await _sweep("yard", _yard, false)


func test_a_player_who_parries_every_blow_is_through_the_first_chain_unhit_on_the_rack_walk() -> void:
	await _sweep("rack walk", _walk, false, true)


func test_the_same_player_is_through_the_first_chain_unhit_in_the_yard_after_the_ring() -> void:
	await _sweep("yard, slowed", _yard, true)


func test_the_same_player_is_through_the_first_chain_unhit_on_the_rack_walk_after_the_ring() -> void:
	await _sweep("rack walk, slowed", _walk, true)
