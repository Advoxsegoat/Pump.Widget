class_name Squad
extends Node
## A gank squad at work (F3 systems Task 6): the members of one encounter that has a `SquadDef`, made by `EncounterHost` when the
## encounter's last foe is made and freed with the encounter. It does three things, and nothing else about the foes changes.
##
##  - Slots. While any member fights, those that fight stand round the target at `preferred_range`, a ring of `flank_spread_deg`: the
##    slot angles are fixed when the formation forms (and again when the set that fights changes: a member dies, falters or comes
##    back): the base line is the way from the target to the members' centre, the members take the slots in the order they already stand
##    round him (by angle from the base line, ties by name), so that no two cross to reach them. A slot is a world angle, so it goes with
##    the target; a member that has reached its slot stands (EnemyBrain.flank_angle). The slot is walked at only if a body stands there
##    (EnemyBrain.slot_stands) and can be reached round the circle without going through the wall: else the nearest angle that is, and
##    when none is, the member comes as an ordinary foe does. The spot a member was given changes only when it would move by more than
##    DEAD_BAND_DEG (or no longer stands), and the circle is looked at again only when the target has moved, so that a still target is
##    ringed by members who stand and do not shuffle.
##  - The chain. The first member to choose an attack while no chain runs starts one: the others are told to choose (EnemyBrain.commit_at)
##    `i * gap()` frames later, in the order they stand round him from the first, clockwise. A member that cannot attack when its
##    beat comes closes in and attacks when it can, or is passed over when the chain ends: when its last member has begun its attack (a
##    member that has chosen still has to come in from its place in the ring: ending at the choice let the next chain's first blow land
##    on top of the last one's), or `2 * gap() + 120` frames after it began. Then every member rests `gap()` frames at least before it
##    chooses again, so that no blow of the next chain lands on the tail of this one. His death, a scene or the encounter standing out
##    drops it.
##  - The falter. `slow()` (what the Rose Bell does): from then on the gap is the slowed one, a chain under way is dropped, and every
##    living member falters (EnemyBrain.falter: rocked where it stands, held back from attacking for `falter_frames`, its place in the
##    ring kept) with a burst of petals on it, once and for good: the flag is set through the run.
##    After it the Pack is the Pack, three of them with this same squad.

## The squad was slowed (once: a second ring is no news).
signal slowed

const BURST_FX := &"petal_burst"
## The circle round the target is looked at in this many cells.
const RING_CELLS := 36
## A member's spot changes only past this many degrees.
const DEAD_BAND_DEG := 10.0
## The circle is looked at again every this many play frames, if the target has moved MOVED_FOR_LOOK metres since it was or a member has
## no spot or was held up on the way to its.
const LOOK_EVERY := 10
const MOVED_FOR_LOOK := 0.25
## Two members' spots are at least this many degrees apart.
const MIN_SEPARATION_DEG := 35.0
## A spot a member was held up on the way to is not given to it again for this many play frames (within BAN_DEG of it).
const BAN_FRAMES := 120
const BAN_DEG := 15.0
## The base line is the way to the members' centre when that is this far (metres) from the target; else it is as it was.
const BASE_MIN := 0.5
## The room (metres) a spot must have to be given, and to be kept once given (a body that has reached it does not leave on a hair).
const GIVE_ROOM := 0.5
const KEEP_ROOM := 0.36
## A chain ends this many frames after `2 * gap()` at the latest.
const CHAIN_SLACK := 120
## Frames a member that has chosen is kept resting, each frame, while the chain runs.
const HOLD_FRAMES := 2

var def: SquadDef
var run: StretchRun
## How many chains have begun (a test, the report).
var chains := 0

var _members: Array[Actor] = []
var _slowed := false
var _counted := -1
var _fighters: Array[Actor] = []  # the members that fight, as of the last frame
var _fighter_ids: Array[int] = []  # their instance ids, sorted
var _target: Actor
var _base := NAN
var _ideal := {}  # instance id -> the slot angle of the formation
var _given := {}  # instance id -> the angle handed to the brain (NAN: none, an ordinary foe)
var _banned := {}  # instance id -> Array of [angle, until play frame]
var _look_at := -1  # the play frame the circle is next looked at
var _looked_from := Vector2.INF  # where the target stood when it was
var _chain: Array[Actor] = []
var _chain_end := -1
var _chosen := {}  # instance id -> true: the members of the chain that have chosen
var _started := {}  # instance id -> true: the members of the chain that have begun their attack
var _order: Array[Actor] = []  # the fighters in slot order


## Puts the squad over `members` (living or not; the dead are not counted), of `squad_def`, in `for_run`'s world (null: a place with no
## run, where the slowing is the squad's alone and no flag is set). A squad whose flag is set already is slowed from the start.
func attach(members: Array[Actor], squad_def: SquadDef, for_run: StretchRun) -> void:
	def = squad_def
	run = for_run
	_members = members.duplicate()
	_slowed = run != null and def.slowed_flag != &"" and run.flag(def.slowed_flag)
	for member in _members:
		var brain := member.brain as EnemyBrain
		if brain != null:
			brain.attack_chosen.connect(_on_chosen.bind(member))
		member.runner.move_started.connect(_on_move_started.bind(member))


## The frames between one member's attack and the next one's start in a chain, now.
func gap() -> int:
	return def.slowed_gap_frames if _slowed else def.chain_gap_frames


## Whether it has been slowed.
func is_slowed() -> bool:
	return _slowed


## The members that live, in the order they were given.
func living() -> Array[Actor]:
	var out: Array[Actor] = []
	for member in _members:
		if is_instance_valid(member) and member.is_inside_tree() and not member.dead:
			out.append(member)
	return out


## Whether any member is fighting (engaged, in an attack, or backing off after a falter or a wound).
func awake() -> bool:
	for member in living():
		var brain := member.brain as EnemyBrain
		if brain != null and (brain.mode == EnemyBrain.Mode.ENGAGED or brain.mode == EnemyBrain.Mode.ATTACKING or brain.mode == EnemyBrain.Mode.RETREATING):
			return true
	return false


## Whether any living member is within `ring_radius` of `point`, flat.
func near(point: Vector3) -> bool:
	for member in living():
		if Vector2(member.global_position.x - point.x, member.global_position.z - point.z).length() <= def.ring_radius:
			return true
	return false


## Whether a chain is running.
func chain_running() -> bool:
	return _chain_end >= 0


## The angle (a world yaw) `member`'s brain has been given, NAN for none.
func slot_of(member: Actor) -> float:
	return _given.get(member.get_instance_id(), NAN)


## The squad's part of the stretch's hash: whether a chain runs, and the gap in force.
func hash_part() -> Array:
	return [1 if _chain_end >= 0 else 0, gap()]


## The slowing: once and for good. The gap is the slowed one from now, a chain under way is dropped, every living member falters (a stagger
## where it stands, held back from attacking for `falter_frames`, then it fights again: EnemyBrain.falter) with a burst of petals on it, and the flag is set through the run (saved).
## True if it slowed the squad now, false if it was slowed already (a later ring does nothing here).
func slow() -> bool:
	if _slowed:
		return false
	_slowed = true
	_end_chain()
	if run != null and def.slowed_flag != &"":
		run.set_flag(def.slowed_flag)
	for member in living():
		var brain := member.brain as EnemyBrain
		if brain != null:
			brain.falter(def.falter_frames)
		var fx := member.get_node_or_null(^"ActorFx") as ActorFx
		if fx != null:
			fx.show_fx(BURST_FX, member.global_position)
	slowed.emit()
	return true


func _physics_process(_delta: float) -> void:
	if Game.play_frames == _counted:
		return  # a frame of no play (a pause, a scene)
	_counted = Game.play_frames
	var alive := living()
	_fighters.clear()
	for member in alive:
		var brain := member.brain as EnemyBrain
		if brain != null and (brain.mode == EnemyBrain.Mode.ENGAGED or brain.mode == EnemyBrain.Mode.ATTACKING) and not brain.asleep:
			_fighters.append(member)
		else:
			_release(member)
	if _fighters.is_empty() or Director.current() != null:
		_end_chain()
		_target = null
		_base = NAN
		_fighter_ids.clear()
		_given.clear()
		for member in _fighters:
			_release(member)
		return
	var target := (_fighters[0].brain as EnemyBrain).target
	if target == null or not is_instance_valid(target) or target.dead:
		_end_chain()
		return
	var ids: Array[int] = []
	for member in _fighters:
		ids.append(member.get_instance_id())
	ids.sort()
	if target != _target or ids != _fighter_ids:
		if target != _target:
			_end_chain()
		_target = target
		_fighter_ids = ids
		_reform()
		_look(true)
	else:
		_hear_blocks()
		_look(false)
	for member in _fighters:
		(member.brain as EnemyBrain).flank_angle = _given.get(member.get_instance_id(), NAN)
	if _chain_end >= 0:
		# Every member of the chain waits for its beat, and waits out the chain once it has chosen: its own rest (which a finished attack
		# sets again, over what was asked) would let it choose among the others' blows.
		for member in _chain:
			if not is_instance_valid(member) or not member.brain is EnemyBrain:
				continue
			var brain := member.brain as EnemyBrain
			var frames_left := HOLD_FRAMES if _chosen.has(member.get_instance_id()) else maxi(brain.commit_at - Game.play_frames - 1, HOLD_FRAMES)
			brain.rest_for(float(frames_left) / float(Engine.physics_ticks_per_second))
		if Game.play_frames >= _chain_end:
			_end_chain(true)


# --- the formation ---

# The slot angles: the base line, the members in the order they stand round it, and an even spread.
func _reform() -> void:
	var there := Vector2(_target.global_position.x, _target.global_position.z)
	var centre := Vector2.ZERO
	for member in _fighters:
		centre += Vector2(member.global_position.x, member.global_position.z)
	centre /= float(_fighters.size())
	var off := centre - there
	if off.length() >= BASE_MIN:
		_base = atan2(off.x, off.y)
	elif is_nan(_base):
		_base = _bearing(_fighters[0], there)
	var sorted := _fighters.duplicate()
	sorted.sort_custom(func(a: Actor, b: Actor) -> bool:
		var da := wrapf(_bearing(a, there) - _base, -PI, PI)
		var db := wrapf(_bearing(b, there) - _base, -PI, PI)
		return da < db if not is_equal_approx(da, db) else String(a.name) < String(b.name))
	var n := sorted.size()
	var spread := deg_to_rad(def.flank_spread_deg)
	_ideal.clear()
	for k in n:
		_ideal[(sorted[k] as Actor).get_instance_id()] = _base + (float(k) - float(n - 1) * 0.5) * spread / float(maxi(n - 1, 1))
	_order = sorted



# Looks at the circle round the target and gives each member a spot, when it is time (or `now`): the target has moved, or a member has
# none or was held up. A member keeps the spot it has while it still stands and is within the dead band of its slot.
func _look(now: bool) -> void:
	var there := Vector2(_target.global_position.x, _target.global_position.z)
	if not now:
		var lacking := false
		for member in _order:
			lacking = lacking or is_nan(_given.get(member.get_instance_id(), NAN))
		if Game.play_frames < _look_at:
			return
		if not lacking and there.distance_to(_looked_from) < MOVED_FOR_LOOK and _look_at >= 0:
			_look_at = Game.play_frames + LOOK_EVERY
			return
	_look_at = Game.play_frames + LOOK_EVERY
	_looked_from = there
	var probe := _fighters[0].brain as EnemyBrain
	var cells := PackedByteArray()
	cells.resize(RING_CELLS)
	for c in RING_CELLS:
		cells[c] = 1 if probe.slot_stands(_cell_angle(c), GIVE_ROOM, false) else 0
	var taken: Array[float] = []
	for member in _order:
		if not is_instance_valid(member) or member.dead:
			continue
		var id := member.get_instance_id()
		var given := _spot(member, float(_ideal.get(id, _base)), cells, taken, there)
		_given[id] = given
		if not is_nan(given):
			taken.append(given)


# The spot for `member` whose slot is `ideal`: the one it has while it holds, else the nearest angle to the slot that a body stands at
# and can be reached from where it is round the circle (through cells that stand), keeping its distance from the spots already given.
func _spot(member: Actor, ideal: float, cells: PackedByteArray, taken: Array[float], there: Vector2) -> float:
	var id := member.get_instance_id()
	var brain := member.brain as EnemyBrain
	var old: float = _given.get(id, NAN)
	var band := deg_to_rad(DEAD_BAND_DEG)
	if not is_nan(old) and absf(wrapf(old - ideal, -PI, PI)) <= band and _apart(old, taken) and not _is_banned(id, old) and brain.slot_stands(old, KEEP_ROOM):
		return old
	var reach := _reach(_cell_of(_bearing(member, there)), cells)
	var tries: Array = []
	if _cell_valid(_cell_of(ideal), reach):
		tries.append([0.0, ideal])
	for c in RING_CELLS:
		if reach[c] == 1:
			var angle := _cell_angle(c)
			tries.append([absf(wrapf(angle - ideal, -PI, PI)), angle])
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var probes := 0
	for each: Array in tries:
		var angle: float = each[1]
		if not _apart(angle, taken) or _is_banned(id, angle):
			continue
		probes += 1
		if brain.slot_stands(angle, GIVE_ROOM):
			return angle
		if probes >= 6:
			break
	return NAN


# The cells that can be reached from `from` through cells that stand, either way round (`from` itself is where the body is).
func _reach(from: int, cells: PackedByteArray) -> PackedByteArray:
	var reach := PackedByteArray()
	reach.resize(RING_CELLS)
	reach[from] = 1
	for step: int in [1, -1]:
		var c := from
		for i in RING_CELLS - 1:
			c = posmod(c + step, RING_CELLS)
			if cells[c] == 0:
				break
			reach[c] = 1
	return reach


static func _cell_valid(cell: int, reach: PackedByteArray) -> bool:
	return reach[cell] == 1


static func _cell_angle(cell: int) -> float:
	return float(cell) * TAU / float(RING_CELLS)


static func _cell_of(angle: float) -> int:
	return posmod(roundi(fposmod(angle, TAU) / TAU * float(RING_CELLS)), RING_CELLS)


# The angle of `actor` seen from `there`, a world yaw.
static func _bearing(actor: Actor, there: Vector2) -> float:
	return atan2(actor.global_position.x - there.x, actor.global_position.z - there.y)


# Whether `angle` is at least MIN_SEPARATION_DEG from every spot already given.
static func _apart(angle: float, taken: Array[float]) -> bool:
	for other in taken:
		if absf(wrapf(angle - other, -PI, PI)) < deg_to_rad(MIN_SEPARATION_DEG):
			return false
	return true


func _is_banned(id: int, angle: float) -> bool:
	for ban: Array in _banned.get(id, []):
		if Game.play_frames < ban[1] and absf(wrapf(angle - float(ban[0]), -PI, PI)) < deg_to_rad(BAN_DEG):
			return true
	return false


# A member that was held up on its way to its spot (a wall or a prop it pressed on) is not sent there again for a while.
func _hear_blocks() -> void:
	for member in _fighters:
		var brain := member.brain as EnemyBrain
		if not brain.flank_blocked:
			continue
		brain.flank_blocked = false
		var id := member.get_instance_id()
		var spot: float = _given.get(id, NAN)
		if is_nan(spot):
			continue
		var list: Array = _banned.get(id, [])
		list.append([spot, Game.play_frames + BAN_FRAMES])
		_banned[id] = list
		_given[id] = NAN
		_look_at = 0


# A member is not part of the formation: it is an ordinary foe.
func _release(member: Actor) -> void:
	var brain := member.brain as EnemyBrain
	if brain != null:
		brain.flank_angle = NAN
		brain.commit_at = -1
	_given.erase(member.get_instance_id())


# --- the chain ---

# A member chose an attack: the first of a quiet spell starts the chain, the others' choices are counted into it.
func _on_chosen(member: Actor) -> void:
	if not is_instance_valid(member):
		return
	if _chain_end >= 0:
		_chosen[member.get_instance_id()] = true
		return
	if _fighters.size() < 2 or not _fighters.has(member) or _target == null:
		return
	_begin_chain(member)


# A member began a move: the chain is over when the last member of it has begun its attack.
func _on_move_started(move: MoveData, member: Actor) -> void:
	if _chain_end < 0 or move.kind != MoveData.Kind.ATTACK or not _chosen.has(member.get_instance_id()):
		return
	_started[member.get_instance_id()] = true
	for each in _chain:
		if is_instance_valid(each) and not each.dead and not _started.has(each.get_instance_id()):
			return
	_end_chain(true)


# The chain begins with `first`: the others choose `i * gap()` frames after it, in the order they stand round him from it, clockwise (the
# angle round him falls the way the hands of the picture's clock go).
func _begin_chain(first: Actor) -> void:
	var now := Game.play_frames
	var there := Vector2(_target.global_position.x, _target.global_position.z)
	var from := _bearing(first, there)
	var others: Array[Actor] = []
	for member in _fighters:
		if member != first:
			others.append(member)
	others.sort_custom(func(a: Actor, b: Actor) -> bool: return wrapf(from - _bearing(a, there), 0.0, TAU) < wrapf(from - _bearing(b, there), 0.0, TAU))
	chains += 1
	_chain = [first]
	_chain.append_array(others)
	_chosen = {first.get_instance_id(): true}
	_started.clear()
	for i in range(1, _chain.size()):
		var brain := _chain[i].brain as EnemyBrain
		brain.commit_at = now + i * gap()
		brain.rest_for(float(i * gap() - 1) / float(Engine.physics_ticks_per_second))
	_chain_end = now + 2 * gap() + CHAIN_SLACK


# The chain is over (done, timed out or dropped): nobody is told to choose any more; with `rest`, every member rests `gap()` frames.
func _end_chain(rest := false) -> void:
	for member in _chain:
		if is_instance_valid(member) and member.brain is EnemyBrain:
			(member.brain as EnemyBrain).commit_at = -1
	if rest:
		for member in living():
			if member.brain is EnemyBrain:
				(member.brain as EnemyBrain).rest_for(float(gap()) / float(Engine.physics_ticks_per_second))
	_chain.clear()
	_chosen.clear()
	_started.clear()
	_chain_end = -1


func _exit_tree() -> void:
	for member in _members:
		if is_instance_valid(member) and member.brain is EnemyBrain:
			var brain := member.brain as EnemyBrain
			brain.flank_angle = NAN
			brain.commit_at = -1
