extends TestCase
## Behind the shut shortcut gate the Pack waits as ordinary foes do (F3 systems Task 6, the alley's fix round; the review's F3, the gate half).
## The owner's rule (Nov 16): foes who cannot reach him wait in a row facing him; nobody presses the gate. He stands at (-32.5, -3.6) south of
## the shut shortcut gate, the three in the loop lane north of it, engaged, 600 frames; then the gate is opened as the game opens it (the
## flag `shortcut_open`: the boards stop blocking at once). Compared: (a) three ordinary tier II Knuckles with no squad, (b) the Pack's own
## brain with no squad over it (what the squad adds is (c) minus (b)), (c) the Pack. The table goes to out/pack_gate.txt.

const AT := Vector3(-32.5, 0, -3.6)
const SEEDS: Array[int] = [1, 2, 3]
const OPEN_AT := 600
const OUT := "out/pack_gate.txt"

var _lines := PackedStringArray()


func after_each() -> void:
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


## One fight: `mode` "ordinary", "bare" (the Pack's brain, no squad) or "pack". The numbers are taken at the frame the gate opens.
func _fight(mode: String, seed_number: int) -> Dictionary:
	var w: Dictionary = await PackStage.rack_walk(self, seed_number, Brain.new(), AT, 0.0, {tough = true, ordinary = mode == "ordinary", no_squad = mode == "bare"})
	await frames(2)
	var members: Array[Actor] = w.members
	for i in members.size():
		members[i].place(Transform3D(Basis(Vector3.UP, PI), Vector3(-32.5 + (i - 1) * 1.0, 0, -12.0 - i * 1.5)))
	for m in members:
		(m.brain as EnemyBrain).engage_now()
	var attacks := 0
	for m in members:
		m.runner.move_started.connect(func(move: MoveData) -> void:
			if move.kind == MoveData.Kind.ATTACK:
				attacks += 1)
	var watch := PackWatch.new(w)
	var player: Actor = w.player
	var squad := w.squad as Squad
	var at400 := {}
	var out := {}
	var back := -1
	for f in OPEN_AT + 200:
		await frames(1)
		watch.sample()
		if f == 399:
			for m in members:
				at400[m.name] = m.global_position
		if f == OPEN_AT - 1:
			var moved := 0.0
			var facing := 0.0
			var apart := INF
			var ends := []
			for i in members.size():
				var m: Actor = members[i]
				moved = maxf(moved, PackWatch.flat(m.global_position, at400[m.name]).length())
				var to := Vector2(player.global_position.x - m.global_position.x, player.global_position.z - m.global_position.z)
				facing = maxf(facing, rad_to_deg(absf(Vector2(m.facing().x, m.facing().z).angle_to(to))))
				ends.append("(%.1f,%.1f)" % [m.global_position.x, m.global_position.z])
				for j in range(i + 1, members.size()):
					apart = minf(apart, PackWatch.flat(m.global_position, members[j].global_position).length())
			out = {press = int(watch.most_of(watch.press_most)), apart = apart, facing = facing, moved = moved, attacks = attacks, chains = squad.chains if squad != null else 0,
					spotless = int(watch.most_of(watch.spotless_total)), ends = " ".join(ends)}
			(w.run as StretchRun).set_flag(&"shortcut_open")
		elif f >= OPEN_AT and back < 0:
			var all := true
			for m in members:
				if squad != null:
					all = all and not is_nan(squad.slot_of(m))
				else:
					all = all and PackWatch.flat(m.global_position, player.global_position).length() < 2.6
			if all:
				back = f - (OPEN_AT - 1)
	out.back = back
	await PackStage.free_walk(self, w)
	return out


func test_behind_the_shut_gate_the_pack_waits_as_ordinary_foes_do_and_is_the_pack_again_when_it_opens() -> void:
	var rows := {}
	for mode in ["ordinary", "bare", "pack"]:
		var press := 0
		var apart := INF
		var facing := 0.0
		var moved := 0.0
		var attacks := 0
		var chains := 0
		var back := 0
		var detail := ""
		for s in SEEDS:
			var r: Dictionary = await _fight(mode, s)
			press = maxi(press, r.press)
			apart = minf(apart, r.apart)
			facing = maxf(facing, r.facing)
			moved = maxf(moved, r.moved)
			attacks += r.attacks
			chains += r.chains
			back = -1 if back < 0 or r.back < 0 else maxi(back, r.back)
			detail += " s%d[press %d, apart %.2f, facing off %.0f, moved %.2f, spotless %d frames, ends %s, back %d]" % [s, r.press, r.apart, r.facing, r.moved, r.spotless, r.ends, r.back]
		rows[mode] = {press = press, apart = apart, facing = facing, moved = moved, attacks = attacks, chains = chains, back = back}
		var line := "%s: longest press %d frames, nearest two stand %.2f m apart, the worst facing %.0f degrees off him, the most any moved from frame 400 to 600 %.2f m, %d attacks begun, %d chains begun, after the gate opened all three back (spots, or within 2.6 m) in %d frames;%s" % [mode, press, apart, facing, moved, attacks, chains, back, detail]
		_lines.append(line)
		print("GATE ", line)
	var a: Dictionary = rows.ordinary
	var c: Dictionary = rows.pack
	assert_eq(c.attacks, 0, "no attack begins behind the gate")
	assert_eq(c.chains, 0, "and no chain begins (no member can reach him)")
	assert_true(c.press <= a.press, "no member presses longer than ordinary Knuckles do (%d; ordinary %d)" % [c.press, a.press])
	assert_true(c.apart >= minf(a.apart, 0.9), "the three stand as far apart as ordinary Knuckles do, or 0.9 m (%.2f; ordinary %.2f)" % [c.apart, a.apart])
	assert_true(c.facing <= 20.0, "each faces him within 20 degrees (%.0f)" % c.facing)
	assert_true(c.moved <= maxf(a.moved, 0.2), "none moves after frame 400 more than ordinary Knuckles do (%.2f; ordinary %.2f)" % [c.moved, a.moved])
	assert_true(c.back >= 0 and c.back <= 120, "the gate opened: all three hold spots within 120 frames (%d)" % c.back)
	assert_true(c.back <= 60, "and in fact within 60 (%d)" % c.back)
	_write()
