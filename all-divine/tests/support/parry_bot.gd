class_name ParryBot
extends Brain
## A player who parries every blow (F3 systems Task 6), for the tests that say the Hand's Pack can be beaten by skill: each frame it turns to
## the foe whose blow lands next (the one a clip says will land soonest, else the one about to attack, else the nearest) and taps guard so
## that the parry window covers that blow. It reads what a player sees, the foe's clip and how far into it the foe is, nothing of the
## foe's mind but whether it has chosen an attack. It stands where it is and never attacks.
##
## The window: a guard pressed on frame g is a parry for blows judged on frames g + 1 to g + 10 (the raise's first ten frames), and only if
## the raise before it began at least `parry_refresh_frames` frames earlier (CombatTuning): so it presses TAP_LEAD frames before the blow, or
## as soon as the refresh allows if that is later, and not at all when the blow lands before it can. A tap is one frame of guard held.

## Frames before a blow is judged that guard is pressed: the middle of the ten the window covers.
const TAP_LEAD := 5
## Foes further than this (metres, flat) are not watched: a blow from beyond cannot land.
const REACH := 3.2

## How many taps it made, how many blows it saw coming and how many of its taps came late (the refresh was not ready).
var taps := 0
var late := 0
var blows := 0
## Where it looks while nothing is coming: the last foe it faced.
var facing_foe: Actor

var _last_tap := -1000
var _seen := {}  # foe instance id -> the number of blows of its move counted
var _times := {}  # move id -> Array[float], the times of its hitbox_on marks


func think(actor: Actor, _delta: float) -> Intent:
	var intent := Intent.new()
	var soonest := 1 << 30
	var next: Actor = null
	var nearest: Actor = null
	var nearest_distance := INF
	var ready_to_attack: Actor = null
	for node in actor.get_tree().get_nodes_in_group(Actor.GROUP):
		var foe := node as Actor
		if foe == null or foe == actor or foe.dead or foe.def == null or foe.def.team == actor.def.team:
			continue
		var distance := Vector2(foe.global_position.x - actor.global_position.x, foe.global_position.z - actor.global_position.z).length()
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = foe
		var brain := foe.brain as EnemyBrain
		if brain != null and brain.plan() != null and distance < 6.0 and (ready_to_attack == null or distance < _flat(actor, ready_to_attack)):
			ready_to_attack = foe
		if distance > REACH:
			continue
		var left := _frames_to_blow(foe)
		if left < soonest:
			soonest = left
			next = foe
	var watched := next if next != null else (ready_to_attack if ready_to_attack != null else nearest)
	if watched != null:
		facing_foe = watched
		intent.face_target = watched.global_position
		intent.look_target = watched.head_point()
	if next != null and soonest >= 1 and soonest <= TAP_LEAD:
		var ready := actor.buffer_frame - _last_tap >= actor.stats.tuning.parry_refresh_frames
		if ready:
			intent.pressed.append(&"guard")
			intent.held.append(&"guard")
			_last_tap = actor.buffer_frame
			taps += 1
			if soonest < TAP_LEAD:
				late += 1
	return intent


# Frames until the foe's next blow is judged: its move's next hitbox_on, counted from how far into the move it is; a huge number when it
# throws none now, stands at a charge (a delayed swing: the clip waits, and so does this) or is frozen by a blow.
func _frames_to_blow(foe: Actor) -> int:
	var runner := foe.runner
	if runner.current == null or runner.current.kind != MoveData.Kind.ATTACK or runner.charging or foe.frozen > 0:
		return 1 << 30
	var move := runner.current
	if not _times.has(move.id):
		var list: Array[float] = []
		if foe.rig.tree.has_animation(move.clip):
			for m in Marks.read(foe.rig.tree.get_animation(move.clip)):
				if m["kind"] == &"hitbox_on":
					list.append(m["time"])
		list.sort()
		_times[move.id] = list
	for t: float in _times[move.id]:
		if t >= runner.time - 1e-4:
			return maxi(int(ceil((t - runner.time) * 60.0 - 0.01)), 0)
	return 1 << 30


static func _flat(a: Actor, b: Actor) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
