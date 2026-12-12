class_name Squad
extends Node
## A gank squad at work (F3 systems Task 6): the members of one encounter that has a `SquadDef`, made by `EncounterHost` when the
## encounter's last foe is made and freed with the encounter. It does three things, and nothing else about the foes changes.
##
##  - Slots. While any member fights (engaged, or in an attack; not one whose brain finds no way to him, behind a shut gate: that one waits as
##    an ordinary foe does, in the row, and is in no formation and no chain), those that fight stand round the target at `preferred_range`, a ring of `flank_spread_deg`: the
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
## The alley round: a spot is first looked for at least this far (degrees) from the others given (three stand 120 apart, two 120 the short way).
const SPREAD_SEPARATION_DEG := 100.0
## A spot a member was held up on the way to is not given to it again for this many play frames (within BAN_DEG of it).
const BAN_FRAMES := 120
const BAN_DEG := 15.0
## The base line is the way to the members' centre when that is this far (metres) from the target; else it is as it was.
const BASE_MIN := 0.5
## The room (metres) a spot must have to be given, and to be kept once given (a body that has reached it does not leave on a hair).
const GIVE_ROOM := 0.5
const KEEP_ROOM := 0.36
## The alley round (`SquadDef.pass_range` above 0): a cell of the circle that does not stand at the ring's range can still be PASSED: a body
## can walk it at some range from him between the ring's and `pass_range` (tried the largest first, in steps of PASS_STEP metres), with
## PASS_ROOM of room round it. PASS_ROOM is between KEEP_ROOM and GIVE_ROOM: a body is about 0.35 m in radius, so at KEEP_ROOM (0.36) it
## scrapes the wall it passes, and at GIVE_ROOM (0.5) a walking body would be refused the very places an alley of 5 m has at 2.0 m from him
## (0.5 m from a wall); 0.45 leaves a hand's breadth (0.1 m) between the body and the wall and keeps those places.
const PASS_ROOM := 0.45
const PASS_STEP := 0.2
## A mask of every range: what a cell that stands has (a body walks it at any).
const ALL := 0x7fffffff
## A member whose way round (in cells) is longer than this has passed its spot (it did not arrive): the way it was told is let go.
const WAY_MAX_CELLS := 28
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
var _stand := PackedByteArray()  # per cell of the circle: 1 if a body stands there at the ring's range
var _masks := PackedInt32Array()  # per cell: the ranges (bit i: ring - PASS_STEP * (i + 1)) a body can walk it at; all bits when it stands, none when shut
var _ranges := 0  # how many nearer ranges there are (the bits of a full mask)
var _ring := 0.0  # the ring's range, as the last look found it
var _cells := PackedByteArray()  # per cell: 1 if a body stands or can pass, as the last look found
var _reorder_at := 0
var _reforming := false  # the formation is being made or made again (a kill, a fall, a member back): the ones that are left are placed afresh
var _cut_cell := -1  # the middle cell of the stretch the open arc is cut at, -1 for none
var _open_ideal := false  # the slots are spread over the open arc of the circle (a wall is near him), not by the base line
var _way := {}  # instance id -> 1 or -1: the way round the circle (the angle rising or falling) it was given, 0 for the shorter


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


## The angle (a world yaw, brought into 0..TAU) `member`'s brain has been given, NAN for none.
func slot_of(member: Actor) -> float:
	var angle: float = _given.get(member.get_instance_id(), NAN)
	if is_nan(angle):
		return NAN
	var turned := fposmod(angle, TAU)  # (the brain takes the angle as it is given: sin and cos do not care)
	return 0.0 if turned >= TAU else turned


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
		if brain != null and (brain.mode == EnemyBrain.Mode.ENGAGED or brain.mode == EnemyBrain.Mode.ATTACKING) and not brain.asleep \
				and not brain.waits_without_way():  # (one that finds no way to him waits as an ordinary foe does, in the row)
			_fighters.append(member)
		else:
			_release(member)
	if _fighters.is_empty() or Director.current() != null:
		_end_chain()
		_target = null
		_base = NAN
		_fighter_ids.clear()
		_given.clear()
		_way.clear()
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
		_reforming = true
		_reform()
		_look(true)
		_reforming = false
	else:
		_hear_blocks()
		_reorder_along_the_arc()
		_look(false)
	for member in _fighters:
		var brain := member.brain as EnemyBrain
		brain.flank_angle = _given.get(member.get_instance_id(), NAN)
		brain.flank_by_sight = _wall_near()  # (the open: no wall near him, no change)
		_apply_route(member)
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


# Whether a wall is near him: some cell of the circle does not stand (with the alley round: it is passed, or shut). In the open none is.
func _wall_near() -> bool:
	if def.pass_range <= 0.0:
		return false
	for c in _stand.size():
		if _stand[c] == 0:
			return true
	return false


# With the places spread over an open arc (a wall is near him), or round a wall that passes (the ring about the base line), the members who have
# not yet arrived are looked at again every LOOK_EVERY frames: they come from far, nearly in line, and the order they will stand along the arc shows only as they come nearer; the places follow
# the order. Once any member stands at its place the order is kept. (No queries: the cells are those of the last look.)
func _reorder_along_the_arc() -> void:
	if Game.play_frames < _reorder_at or _cells.size() != RING_CELLS:
		return
	if not _open_ideal and not _wall_near():
		return
	_reorder_at = Game.play_frames + LOOK_EVERY
	var there := Vector2(_target.global_position.x, _target.global_position.z)
	for member in _fighters:
		var spot: float = _given.get(member.get_instance_id(), NAN)
		if not is_nan(spot) and (Vector2(member.global_position.x - there.x, member.global_position.z - there.y) - Vector2(sin(spot), cos(spot)) * _ring).length() <= EnemyBrain.FLANK_LEAVE:
			return
	var before := _ideal.duplicate()
	if _open_ideal:
		_spread_over_open_arc(_cells)
	else:
		var order_before := _order.duplicate()
		var base_before := _base
		_reform(true)  # (the ring about the base line, the members in the order they stand now, but two that are on their way do not swap)
		if _order == order_before:
			_ideal = before  # the same order: the places stay where they were (a base line that drifts as they come in moves no one)
			_base = base_before
			return
	var moved := deg_to_rad(1.0 if _open_ideal else DEAD_BAND_DEG)  # (a place that moves less than the dead band changes no spot)
	for id: int in _ideal:
		if absf(wrapf(float(_ideal[id]) - float(before.get(id, NAN)), -PI, PI)) > moved or not before.has(id):
			_look(true)
			return


# Tells `member`'s brain the range to go round at and the way, from where it is now: while its way lies through cells that are passed
# and not stood at, nearer him; NAN (the ring's range) and the shorter way when it does not (the open: always).
func _apply_route(member: Actor) -> void:
	var brain := member.brain as EnemyBrain
	var id := member.get_instance_id()
	var spot: float = _given.get(id, NAN)
	if def.pass_range <= 0.0 or is_nan(spot) or _masks.size() != RING_CELLS:
		brain.flank_range = NAN
		brain.flank_way = 0.0
		return
	var there := Vector2(_target.global_position.x, _target.global_position.z)
	var bearing := _bearing(member, there)
	var route := _route(_cell_of(bearing), _cell_of(spot), _way.get(id, 0))
	var way: int = route[0]
	_way[id] = way
	brain.flank_range = route[1]
	# the brain takes the shorter way of itself: it is told only when the way it is to go is the other
	var natural := signf(wrapf(spot - bearing, -PI, PI))
	brain.flank_way = float(way) if way != 0 and float(way) != natural else 0.0


# --- the formation ---

# The slot angles: the base line, the members in the order they stand round it, and an even spread. With `sticky` (looked at again while the
# members still come in) the order they had is kept: a member goes ahead of another only when it is more than DEAD_BAND_DEG ahead, and two that
# are on their way to their places do not swap (`_sticky_order`).
func _reform(sticky := false) -> void:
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
	var sorted: Array[Actor] = []
	if sticky:
		sorted = _sticky_order(_base - PI, there)  # (the same order as sorting by the angle from the base line, in -PI to PI)
	else:
		sorted.assign(_fighters)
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
	_stand.resize(RING_CELLS)
	_masks.resize(RING_CELLS)
	_ring = probe.def.preferred_range
	_ranges = _count_ranges()
	for c in RING_CELLS:
		var stands := probe.slot_stands(_cell_angle(c), GIVE_ROOM, false)
		_stand[c] = 1 if stands else 0
		var mask := ALL
		if not stands:
			mask = 0
			for i in _ranges:  # only a cell that does not stand is tried at the nearer ranges
				if probe.slot_stands(_cell_angle(c), PASS_ROOM, false, _ring - PASS_STEP * float(i + 1)):
					mask |= 1 << i
		_masks[c] = mask
		cells[c] = 1 if stands or mask != 0 else 0
	_cells = cells.duplicate()
	_spread_over_open_arc(cells)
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
	var here := _cell_of(_bearing(member, there))
	if not is_nan(old) and absf(wrapf(old - ideal, -PI, PI)) <= band and _apart(old, taken) and not _is_banned(id, old) and brain.slot_stands(old, KEEP_ROOM) \
			and (def.pass_range <= 0.0 or _reach(here, cells)[_cell_of(old)] == 1):
		_way[id] = _route(here, _cell_of(old), _way.get(id, 0))[0]
		return old
	var reach := _reach(here, cells)
	var tries: Array = []
	if _cell_valid(_cell_of(ideal), reach):
		tries.append([0.0, ideal])
	for c in RING_CELLS:
		if reach[c] == 1:
			var angle := _cell_angle(c)
			tries.append([absf(wrapf(angle - ideal, -PI, PI)), angle])
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# With the alley round the first pass asks for the spread a formation of this size has (SPREAD_SEPARATION_DEG): a slot that falls on a
	# stretch no body stands at is given to the nearest standing cell, and that is often one beside the spot already given (two left: 45 and
	# 130 degrees, one side of him); a second pass takes what MIN_SEPARATION_DEG allows when no cell is as far from the others as that.
	var apart_by: Array[float] = [MIN_SEPARATION_DEG]
	if def.pass_range > 0.0:
		apart_by.push_front(SPREAD_SEPARATION_DEG)
	for need in apart_by:
		var probes := 0
		for each: Array in tries:
			var angle: float = each[1]
			if not _apart(angle, taken, need) or _is_banned(id, angle):
				continue
			if def.pass_range > 0.0 and _stand[_cell_of(angle)] == 0:
				continue  # a cell that is only passed holds no spot, and asking about it must not use up the probes the standing cells beyond it need
			probes += 1
			if brain.slot_stands(angle, GIVE_ROOM):
				_way[id] = _route(here, _cell_of(angle), 0)[0]
				return angle
			if probes >= 6:
				break
	return NAN


# A wall near him leaves a stretch of the circle where no body stands at the ring's range (the cells there can be passed, or are shut, but no
# spot is given on them): the members' places are then spread over the rest of the circle, the arc that stands, from one end to the other
# evenly, centred as near the base line as the arc allows, and the members take them in the order they stand along that arc, so that those
# who must go round the stretch do not cross the others on the way (the ring about the base line would put places in the stretch, and the
# members sent to the nearest places that stand would have come to the same ones, and crossed to reach them). The stretch the arc is cut
# at is the longest that has a shut cell in it (one a body cannot even pass: a stretch that can be passed is gone round, and the ring about the
# base line serves), and it is kept while it stays (the places do not swap sides as he moves). Only with `pass_range` (the alley round)
# and only when there is such a stretch: in the open, and with it off, the ring about the base line stands as it did.
func _spread_over_open_arc(cells: PackedByteArray) -> void:
	var run_start := -1
	var run_len := 0
	if def.pass_range > 0.0:
		var kept := _cut_cell >= 0 and _stand[_cut_cell] == 0
		for c in RING_CELLS:
			if _stand[c] == 0 and _stand[posmod(c - 1, RING_CELLS)] != 0:  # a run of cells that do not stand begins here
				var len := 0
				while len < RING_CELLS and _stand[posmod(c + len, RING_CELLS)] == 0:
					len += 1
				var shut := false
				for k in len:
					shut = shut or cells[posmod(c + k, RING_CELLS)] == 0
				var holds_cut := kept and posmod(_cut_cell - c, RING_CELLS) < len
				if holds_cut or (shut and not kept and len > run_len):
					run_start = c
					run_len = len
					if holds_cut:
						break
	if run_len == 0 or run_len >= RING_CELLS - 2:
		_cut_cell = -1
		if _open_ideal:
			_open_ideal = false
			_reform()
		return
	_open_ideal = true
	_cut_cell = posmod(run_start + run_len / 2, RING_CELLS)
	var lo := _cell_angle(run_start + run_len)  # the arc that stands begins after the run and rises to `hi`
	var hi := _cell_angle(run_start) + TAU
	if hi < lo:
		hi += TAU
	var there := Vector2(_target.global_position.x, _target.global_position.z)
	var sorted := _sticky_order(lo, there)
	var n := sorted.size()
	var arc := hi - lo
	var span := minf(deg_to_rad(def.flank_spread_deg), arc)
	var centre := clampf(fposmod(_base - lo, TAU), span * 0.5, arc - span * 0.5) if not is_nan(_base) else arc * 0.5
	_ideal.clear()
	for k in n:
		var along := centre if n == 1 else centre - span * 0.5 + span * float(k) / float(n - 1)
		_ideal[(sorted[k] as Actor).get_instance_id()] = lo + along
	_order = sorted


# The fighters in the order they stand along the arc that begins at angle `lo`: the order they were in, with a member moving ahead of
# another only when it is more than DEAD_BAND_DEG ahead of it (two that stand at the same bearing keep their order: a flicker of it would
# swap their places and send them across each other).
func _sticky_order(lo: float, there: Vector2) -> Array[Actor]:
	var list: Array[Actor] = []
	for member in _order:
		if _fighters.has(member):
			list.append(member)
	var rest: Array[Actor] = []
	for member in _fighters:
		if not list.has(member):
			rest.append(member)
	rest.sort_custom(func(a: Actor, b: Actor) -> bool: return String(a.name) < String(b.name))
	list.append_array(rest)
	var margin := deg_to_rad(DEAD_BAND_DEG)
	for i in range(1, list.size()):
		var j := i
		while j > 0 and fposmod(_bearing(list[j], there) - lo, TAU) < fposmod(_bearing(list[j - 1], there) - lo, TAU) - margin \
				and not (not _reforming and _on_its_way(list[j], there) and _on_its_way(list[j - 1], there)):
			var swap: Actor = list[j]
			list[j] = list[j - 1]
			list[j - 1] = swap
			j -= 1
	return list


# Whether `member` holds a place and is within sight of it (within EnemyBrain.FLANK_REACH of him): two such members do not change places while they
# come in (not when the formation is made again, a kill or a fall, which places the ones that are left afresh). They are walking to the places they were given, and a swap sends each across the other's way to the other's place, which puts their bearings the other
# way round again, and the next look swaps them back (the lane's far end: four swaps in 300 frames while he stood still).
func _on_its_way(member: Actor, there: Vector2) -> bool:
	return not is_nan(_given.get(member.get_instance_id(), NAN)) and Vector2(member.global_position.x - there.x, member.global_position.z - there.y).length() <= EnemyBrain.FLANK_REACH


# The cells that can be reached from `from` through cells that stand or can be passed, either way round (`from` itself is where the body
# is), the ranges a body can go round at all the way along being what the cells passed share (none left: the way is shut there).
func _reach(from: int, cells: PackedByteArray) -> PackedByteArray:
	var reach := PackedByteArray()
	reach.resize(RING_CELLS)
	reach[from] = 1
	for step: int in [1, -1]:
		var c := from
		var shared := ALL
		for i in RING_CELLS - 1:
			c = posmod(c + step, RING_CELLS)
			if cells[c] == 0:
				break
			shared &= _masks[c]
			if shared == 0:
				break
			reach[c] = 1
	return reach


# The way round from cell `from` to cell `to` going `step` (1: the angle rising, -1: falling) through cells that stand or can be passed:
# [cells walked, the ranges all the cells walked share (ALL if every one stands), whether a cell on the way was passed and did not stand];
# the first number is -1 when the way is shut.
func _walk(from: int, to: int, step: int) -> Array:
	var c := from
	var shared := ALL
	var passed := false
	for i in RING_CELLS:
		if c == to:
			return [i, shared, passed]
		c = posmod(c + step, RING_CELLS)
		if i == RING_CELLS - 1:
			break
		if _masks[c] == 0:
			return [-1, 0, passed]
		shared &= _masks[c]
		passed = passed or _stand[c] == 0
		if shared == 0:
			return [-1, 0, passed]
	return [-1, 0, passed]


# The way `member` goes round to `spot` (a cell that stands) and the range it goes at: [way, range]. way 1 or -1 is the way the angle rises
# or falls, 0 the shorter way as the brain takes it of itself; range is NAN for the ring's. With every cell standing on the way (the open)
# it is [0, NAN]: the brain goes as it always did. `keep` is the way it was told before: it is kept while it is open.
func _route(from: int, spot: int, keep: int) -> Array:
	if def.pass_range <= 0.0 or from == spot:
		return [0, NAN]
	var up := _walk(from, spot, 1)
	var down := _walk(from, spot, -1)
	var up_open: bool = up[0] >= 0 and up[0] <= WAY_MAX_CELLS
	var down_open: bool = down[0] >= 0 and down[0] <= WAY_MAX_CELLS
	if up_open and down_open and not up[2] and not down[2]:
		return [0, NAN]  # both ways are open at the ring's range: the brain's own, the shorter
	var pick := 0
	if keep == 1 and up_open:
		pick = 1
	elif keep == -1 and down_open:
		pick = -1
	elif up_open and down_open:
		pick = 1 if up[0] <= down[0] else -1
	elif up_open:
		pick = 1
	elif down_open:
		pick = -1
	else:
		return [0, NAN]
	var way: Array = up if pick == 1 else down
	return [pick, _range_of(way[1]) if way[2] else NAN]


# The range (the largest) that a mask of ranges allows.
func _range_of(mask: int) -> float:
	for i in _ranges:
		if mask & (1 << i) != 0:
			return _ring - PASS_STEP * float(i + 1)
	return NAN


# How many nearer ranges there are: from the ring's range less PASS_STEP down to `pass_range`.
func _count_ranges() -> int:
	if def.pass_range <= 0.0:
		return 0
	var n := 0
	while _ring - PASS_STEP * float(n + 1) >= def.pass_range - 0.001 and n < 12:
		n += 1
	return n


static func _cell_valid(cell: int, reach: PackedByteArray) -> bool:
	return reach[cell] == 1


static func _cell_angle(cell: int) -> float:
	return float(cell) * TAU / float(RING_CELLS)


static func _cell_of(angle: float) -> int:
	return posmod(roundi(fposmod(angle, TAU) / TAU * float(RING_CELLS)), RING_CELLS)


# The angle of `actor` seen from `there`, a world yaw.
static func _bearing(actor: Actor, there: Vector2) -> float:
	return atan2(actor.global_position.x - there.x, actor.global_position.z - there.y)


# Whether `angle` is at least `degrees` from every spot already given.
static func _apart(angle: float, taken: Array[float], degrees := MIN_SEPARATION_DEG) -> bool:
	for other in taken:
		if absf(wrapf(angle - other, -PI, PI)) < deg_to_rad(degrees):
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
		brain.flank_range = NAN
		brain.flank_way = 0.0
		brain.flank_by_sight = false
		brain.commit_at = -1
	_given.erase(member.get_instance_id())
	_way.erase(member.get_instance_id())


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
	if def.pass_range > 0.0 and is_nan(_given.get(member.get_instance_id(), NAN)):
		return  # (the alley round: a chain begins from the ring: a member that holds no place, as one behind a gate that cannot find its way, does not start one)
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
			brain.flank_range = NAN
			brain.flank_way = 0.0
			brain.flank_by_sight = false
			brain.commit_at = -1
