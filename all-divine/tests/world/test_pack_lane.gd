extends TestCase
## The Pack in the loop lane (F3 systems Task 6, the alley's fix round; the review's F2). The loop lane (x -35..-30, z -20..-5) is as wide as
## the alley and the Pack follows him into it from the Rack Walk's west end. At five places in it, 3 seeds and 900 frames, a real fight (the
## three not held calm, the player standing still): the longest press, the turn-backs, the frame the last member arrives (within 2.6 m of him
## or at its spot) and how near the nearest member gets, of (a) three ordinary tier II Knuckles with no squad from the Pack's posts, (b) the
## Pack with `pass_range` 0 and (c) the Pack with the Pack's data (1.4). The table goes to out/pack_lane.txt.

const PLACES: Array[Vector3] = [Vector3(-32.5, 0, -20.5), Vector3(-32.5, 0, -16.0), Vector3(-32.5, 0, -12.0), Vector3(-32.5, 0, -8.0), Vector3(-32.5, 0, -6.2)]
const SEEDS: Array[int] = [1, 2, 3]
const FRAMES := 900
const ARRIVE_NEAR := 2.6
const MOST_PRESS := 15
const MOST_BACK := 2
## Turn-backs are held to what ordinary Knuckles do there and this many more: the Pack stops within 0.1 m of its spot (X4), which makes it follow a
## spot that moves with him (he is pushed about in a real fight) a little longer than a stop 0.3 m off did.
const BACK_MORE := 2
const ARRIVE_BY := 500
const OUT := "out/pack_lane.txt"

var _lines := PackedStringArray()
var _kept := false
var _kept_range := 0.0


func after_each() -> void:
	if _kept:
		(Registry.fetch(&"squads", &"hands_pack") as SquadDef).pass_range = _kept_range
		_kept = false
	Game.reset()
	StretchRun.start_seed(0)


func _write() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join(OUT), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()


func _range(value: float) -> void:
	var def := Registry.fetch(&"squads", &"hands_pack") as SquadDef
	if not _kept:
		_kept = true
		_kept_range = def.pass_range
	def.pass_range = value


## One fight: `mode` "ordinary", "off" or "on"; {press, back, arrived (frame the last member arrived, -1 never), nearest, ends}.
func _fight(mode: String, at: Vector3, seed_number: int) -> Dictionary:
	if mode != "ordinary":
		_range(1.4 if mode == "on" else 0.0)
	var w: Dictionary = await PackStage.rack_walk(self, seed_number, Brain.new(), at, 0.0, {tough = true, ordinary = mode == "ordinary"})
	await frames(2)
	for m in w.members:
		(m.brain as EnemyBrain).engage_now()
	var watch := PackWatch.new(w)
	var arrived := {}
	var nearest := INF
	for f in FRAMES:
		await frames(1)
		watch.sample()
		for m in w.members:
			var d := PackWatch.flat(m.global_position, w.player.global_position).length()
			nearest = minf(nearest, d)
			if not arrived.has(m.name) and (d <= ARRIVE_NEAR or watch.standing(m)):
				arrived[m.name] = f + 1
	var last := -1
	if arrived.size() == w.members.size():
		last = 0
		for n in arrived:
			last = maxi(last, int(arrived[n]))
	var ends := []
	for m in w.members:
		ends.append("(%.1f,%.1f)" % [m.global_position.x, m.global_position.z])
	var out := {press = int(watch.most_of(watch.press_most)), back = int(watch.most_of(watch.back)), arrived = last, nearest = nearest, ends = " ".join(ends)}
	await PackStage.free_walk(self, w)
	return out


func test_in_the_loop_lane_the_pack_is_no_worse_than_three_ordinary_knuckles_and_the_rule_off() -> void:
	for at in PLACES:
		var rows := {}
		for mode in ["ordinary", "off", "on"]:
			var press := 0
			var back := 0
			var arrived := 0
			var nearest := INF
			var detail := ""
			for s in SEEDS:
				var r: Dictionary = await _fight(mode, at, s)
				press = maxi(press, r.press)
				back = maxi(back, r.back)
				arrived = -1 if arrived < 0 or r.arrived < 0 else maxi(arrived, r.arrived)
				nearest = minf(nearest, r.nearest)
				detail += " s%d[press %d back %d arrived %d nearest %.2f %s]" % [s, r.press, r.back, r.arrived, r.nearest, r.ends]
			rows[mode] = {press = press, back = back, arrived = arrived, nearest = nearest}
			var line := "(%.1f, %.1f) %s: longest press %d, turned back %d, last member arrived at %d, nearest %.2f m;%s" % [at.x, at.z, mode, press, back, arrived, nearest, detail]
			_lines.append(line)
			print("LANE ", line)
		var where := "(%.1f, %.1f)" % [at.x, at.z]
		var on: Dictionary = rows.on
		var off: Dictionary = rows.off
		var ordinary: Dictionary = rows.ordinary
		assert_true(on.press <= MOST_PRESS, "%s: no member presses more than %d frames with the rule on (%d; ordinary %d, off %d)" % [where, MOST_PRESS, on.press, ordinary.press, off.press])
		assert_true(on.press <= off.press, "%s: and no more than with the rule off (%d, off %d)" % [where, on.press, off.press])
		assert_true(on.back <= maxi(MOST_BACK, ordinary.back + BACK_MORE), "%s: no member turns back more than twice, or more than ordinary Knuckles do and %d more (%d; ordinary %d, off %d)" % [where, BACK_MORE, on.back, ordinary.back, off.back])
		assert_true(on.arrived >= 0 and (ordinary.arrived < 0 or on.arrived <= ARRIVE_BY), "%s: all three arrive (within %.1f m or at a spot) by frame %d where ordinary Knuckles arrive (%d; ordinary %d, off %d)" % [where, ARRIVE_NEAR, ARRIVE_BY, on.arrived, ordinary.arrived, off.arrived])
		assert_true(off.arrived < 0 or on.arrived <= off.arrived, "%s: and no later than with the rule off (%d, off %d)" % [where, on.arrived, off.arrived])
	_write()
