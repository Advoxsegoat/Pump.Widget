class_name PackWatch
extends RefCounted
## What is seen of the Hand's Pack on the Rack Walk, frame by frame (F3 systems Task 6, the alley's fix round): call `sample` once after each
## play frame. A member PRESSES when its stick is pushed and its body goes nowhere (nothing busy: not in a move, not frozen, not in a
## reaction), whatever it is pressed on (a wall, a prop, the shut gate: the gate is a shape, not a slide collision). A member TURNS BACK when
## going to a place (engaged, no plan, not busy, 1.8 m or more from him) it reverses the way it goes round him at more than 15 degrees a second. A fighter (engaged or
## attacking) with no spot is SPOTLESS; the squad's spot is the place it is sent to, and it STANDS when it is within 0.8 m of it.

const STAND_WITHIN := 0.8
const TURN_RATE_DEG := 15.0
## A member nearer him than this is in a fight at close quarters, not going to a place: its small swings are not turning back.
const GOING_FROM := 1.8

var members: Array[Actor]
var player: Actor
var squad: Squad
var ring := 2.2
var frame := 0
var press_run := {}
var press_most := {}  # name -> the longest run of pressing
var walked := {}  # name -> metres walked (flat) since the watch began
var back := {}  # name -> how many times it turned back
var spotless_run := {}
var spotless_most := {}
var spotless_total := {}
var first_stood := {}  # name -> the first frame it stood at its spot
var stood_run := {}
var ring_off_most := {}  # name -> the most it was off the ring's range after standing STOOD_FOR frames at its spot
var nearest := INF  # nearest any member's centre came to him (flat)
var nearest_going := INF  # nearest a member came to him while going to a place
var closest_gate := INF
var start_at := {}  # name -> where it was when the watch began
var last := {}
var _bearing := {}
var _dir := {}

const STOOD_FOR := 60
## A member GETS NOWHERE (see `nowhere_most`) when it is not busy, does not stand at its spot, had its stick pushed on at least NOWHERE_PUSHED of the last
## NOWHERE_SPAN frames and is within NOWHERE_WITHIN metres of where it was NOWHERE_SPAN frames before: a body that shakes to and fro on a wall (`press`
## wants it to be still, and does not read that).
const NOWHERE_SPAN := 45
const NOWHERE_PUSHED := 40
const NOWHERE_WITHIN := 0.4
var nowhere_run := {}
var nowhere_most := {}  # name -> the longest run of frames of getting nowhere
var _trail := {}  # name -> Array of the last NOWHERE_SPAN + 1 places (Vector2)
var _pushes := {}  # name -> Array of the last NOWHERE_SPAN frames' flags (1 pushed, 0 not)


func _init(world: Dictionary) -> void:
	members = world.members
	player = world.player
	squad = world.squad
	ring = (load(PackStage.PACK_BRAIN) as BrainDef).preferred_range
	for m in members:
		var n := String(m.name)
		press_run[n] = 0
		press_most[n] = 0
		walked[n] = 0.0
		back[n] = 0
		spotless_run[n] = 0
		spotless_most[n] = 0
		spotless_total[n] = 0
		stood_run[n] = 0
		nowhere_run[n] = 0
		nowhere_most[n] = 0
		_trail[n] = []
		_pushes[n] = []
		ring_off_most[n] = 0.0
		_bearing[n] = NAN
		_dir[n] = 0
		last[n] = m.global_position
		start_at[n] = m.global_position


static func flat(a: Vector3, b: Vector3) -> Vector2:
	return Vector2(a.x - b.x, a.z - b.z)


## The point (x, z) of `m`'s spot, Vector2.INF with none.
func spot_point(m: Actor) -> Vector2:
	var slot := squad.slot_of(m) if squad != null else NAN
	if is_nan(slot):
		return Vector2.INF
	return Vector2(player.global_position.x, player.global_position.z) + Vector2(sin(slot), cos(slot)) * ring


func standing(m: Actor) -> bool:
	var p := spot_point(m)
	return p != Vector2.INF and Vector2(m.global_position.x, m.global_position.z).distance_to(p) <= STAND_WITHIN


func sample() -> void:
	frame += 1
	for m in members:
		if not is_instance_valid(m) or m.dead:
			continue
		var n := String(m.name)
		var brain := m.brain as EnemyBrain
		var now := m.global_position
		var moved := flat(now, last[n]).length()
		last[n] = now
		var in_reaction := m.runner.current != null and m.runner.current.kind == MoveData.Kind.REACTION
		var busy := m.runner.busy() or m.frozen > 0 or in_reaction
		var pushed := brain.pushed.length() > 0.1
		if pushed and moved < 0.01 and not busy:
			press_run[n] += 1
		else:
			press_run[n] = 0
		press_most[n] = maxi(press_most[n], press_run[n])
		walked[n] += moved
		var trail: Array = _trail[n]
		var flags: Array = _pushes[n]
		trail.append(Vector2(now.x, now.z))
		flags.append(1 if pushed else 0)
		if trail.size() > NOWHERE_SPAN + 1:
			trail.pop_front()
		if flags.size() > NOWHERE_SPAN:
			flags.pop_front()
		var nowhere := false
		if trail.size() == NOWHERE_SPAN + 1 and not busy and not standing(m):
			var count := 0
			for flag: int in flags:
				count += flag
			nowhere = count >= NOWHERE_PUSHED and (trail[NOWHERE_SPAN] as Vector2).distance_to(trail[0]) <= NOWHERE_WITHIN
		nowhere_run[n] = nowhere_run[n] + 1 if nowhere else 0
		nowhere_most[n] = maxi(nowhere_most[n], nowhere_run[n])
		var dp := flat(now, player.global_position).length()
		nearest = minf(nearest, dp)
		var fighter := (brain.mode == EnemyBrain.Mode.ENGAGED or brain.mode == EnemyBrain.Mode.ATTACKING) and not brain.asleep
		var slot := squad.slot_of(m) if squad != null else NAN
		if squad != null and fighter and is_nan(slot):
			spotless_run[n] += 1
			spotless_total[n] += 1
		else:
			spotless_run[n] = 0
		spotless_most[n] = maxi(spotless_most[n], spotless_run[n])
		if standing(m):
			if not first_stood.has(n):
				first_stood[n] = frame
			if not busy and brain.pushed.length() < 0.1:
				stood_run[n] += 1
				if stood_run[n] >= STOOD_FOR:
					ring_off_most[n] = maxf(ring_off_most[n], absf(dp - ring))
			else:
				stood_run[n] = 0
		else:
			stood_run[n] = 0
		var going := brain.mode == EnemyBrain.Mode.ENGAGED and brain.plan() == null and not busy and dp >= GOING_FROM
		if going:
			nearest_going = minf(nearest_going, dp)
			var b := atan2(now.x - player.global_position.x, now.z - player.global_position.z)
			if not is_nan(float(_bearing[n])):
				var rate := rad_to_deg(wrapf(b - float(_bearing[n]), -PI, PI)) * 60.0
				var dir := 0 if absf(rate) < TURN_RATE_DEG else (1 if rate > 0.0 else -1)
				if dir != 0:
					if _dir[n] != 0 and dir != _dir[n]:
						back[n] += 1
					_dir[n] = dir
			_bearing[n] = b
		else:
			_bearing[n] = NAN
			_dir[n] = 0


## How many of `list` (names) are alive and stand at their spot now.
func all_stand(alive: Array[Actor]) -> bool:
	for m in alive:
		if not standing(m):
			return false
	return true


func most_of(d: Dictionary, names: Array = []) -> float:
	var worst := 0.0
	for k in d:
		if names.is_empty() or names.has(k):
			worst = maxf(worst, float(d[k]))
	return worst


## Metres `m` walked beyond the straight way from where it began to where it is.
func beyond(m: Actor) -> float:
	var n := String(m.name)
	return float(walked[n]) - flat(m.global_position, start_at[n]).length()
