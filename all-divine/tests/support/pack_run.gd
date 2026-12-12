class_name PackRun
extends RefCounted
## One fight of the Hand's Pack on the real Rack Walk, played and measured (F3 systems Task 6, the alley's second fix round): him at `at`
## (standing, or walking the lane's length south or north for 300 frames, as the checker's probe walked him, then still), the three engaged on him
## from their posts, `n` play frames. `mode`: "pack" (the Pack as its data has it), "bare" (the Pack's own brain, no squad: what the squad adds is the
## difference) or "ordinary" (three ordinary tier II Knuckles). The worst member counts:
##   press, nowhere   the longest run of pressing (the stick pushed, the body still), and of getting nowhere (PackWatch: it also reads a body that jerks to and fro)
##   back             the times it turned back going round him
##   arrived          the frame the last member is within ARRIVE_NEAR of him or stands at its spot, -1 for never
##   stood, stood_at the frame the last member first stands at its spot (the Pack), -1 for never (or no squad); and the frames each that does first stood, sorted
##   changes (all)    the most times a member's spot changes (more than a degree) in any 300 frames from the frame the last member arrived, with him still (all: from the start of the run)
##   nearest, ends    how near any member came, where the three stood at the end
## The caller frees the walk (`PackStage.free_walk` is done here).

const ARRIVE_NEAR := 2.6
const WINDOW := 300


## Him walking: a brain that pushes the stick along z (`walk` 1 south, -1 north) for `frames_walking` of its frames, and stops at the lane's ends.
class Walker extends Brain:
	var walk := 0
	var frames_walking := 300
	var frame := 0

	func think(actor: Actor, _delta: float) -> Intent:
		var intent := Intent.new()
		frame += 1
		if walk == 0 or frame > frames_walking:
			return intent
		var z := actor.global_position.z
		if (walk == 1 and z > -6.5) or (walk == -1 and z < -20.0):
			return intent
		intent.move = Vector2(0.0, float(walk))
		return intent


static func play(tc: TestCase, mode: String, at: Vector3, seed_number: int, n: int, options := {}) -> Dictionary:
	var walker := Walker.new()
	walker.walk = options.get("walk", 0)
	var w: Dictionary = await PackStage.rack_walk(tc, seed_number, walker, at, options.get("face", 270.0), {tough = true, ordinary = mode == "ordinary", no_squad = mode == "bare"})
	await tc.frames(2)
	for m in w.members:
		(m.brain as EnemyBrain).engage_now()
	var watch := PackWatch.new(w)
	var player: Actor = w.player
	var arrived := {}
	var nearest := INF
	var still_for := 0
	var spot := {}  # name -> the last spot's angle (degrees)
	var change_at := {}  # name -> Array of the frames its spot changed with him still
	for m in w.members:
		spot[m.name] = NAN
		change_at[m.name] = []
	for f in n:
		await tc.frames(1)
		watch.sample()
		still_for = still_for + 1 if player.velocity.length() < 0.1 else 0
		for m in w.members:
			if not is_instance_valid(m) or m.dead:
				continue
			var d := PackWatch.flat(m.global_position, player.global_position).length()
			nearest = minf(nearest, d)
			if not arrived.has(m.name) and (d <= ARRIVE_NEAR or watch.standing(m)):
				arrived[m.name] = f + 1
			var slot: float = w.squad.slot_of(m) if w.squad != null else NAN
			if not is_nan(slot):
				var degrees := rad_to_deg(slot)
				if not is_nan(float(spot[m.name])) and absf(wrapf(degrees - float(spot[m.name]), -180.0, 180.0)) > 1.0 and still_for >= 30:
					(change_at[m.name] as Array).append(f + 1)
				spot[m.name] = degrees
	var last := -1
	if arrived.size() == w.members.size():
		last = 0
		for k in arrived:
			last = maxi(last, int(arrived[k]))
	var stood := -1
	if w.squad != null and watch.first_stood.size() == w.members.size():
		stood = 0
		for k in watch.first_stood:
			stood = maxi(stood, int(watch.first_stood[k]))
	var stood_at: Array[int] = []
	if w.squad != null:
		for k in watch.first_stood:
			stood_at.append(int(watch.first_stood[k]))
		stood_at.sort()
	var changes := _worst(change_at, last)
	var changes_all := _worst(change_at, -1)
	var ends := []
	for m in w.members:
		ends.append("(%.1f,%.1f)" % [m.global_position.x, m.global_position.z])
	var out := {press = int(watch.most_of(watch.press_most)), nowhere = int(watch.most_of(watch.nowhere_most)), back = int(watch.most_of(watch.back)),
			arrived = last, stood = stood, stood_at = stood_at, changes = changes, changes_all = changes_all, nearest = nearest, ends = " ".join(ends)}
	await PackStage.free_walk(tc, w)
	return out


# The most times one member's spot changed in any WINDOW frames, counting only the changes after frame `after` (-1: all; with him still).
static func _worst(change_at: Dictionary, after: int) -> int:
	var worst := 0
	for k in change_at:
		var frames_of: Array = []
		for each: int in change_at[k]:
			if each > after:
				frames_of.append(each)
		for i in frames_of.size():
			var count := 0
			for j in range(i, frames_of.size()):
				if int(frames_of[j]) - int(frames_of[i]) < WINDOW:
					count += 1
			worst = maxi(worst, count)
	return worst


## "press 2, nowhere 0, back 1, arrived 170, stood 190, changes 0, nearest 0.90" for a table.
static func line(r: Dictionary) -> String:
	return "press %d, nowhere %d, back %d, arrived %d, stood %d, changes %d (all %d), nearest %.2f" % [r.press, r.nowhere, r.back, r.arrived, r.stood, r.changes, r.changes_all, r.nearest]
