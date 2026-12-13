class_name RoseWind
extends RefCounted
## The wind the rose bushes of the rest places sway in (drawing only: nothing of the game's state, its hash or a replay depends on it).
##
## One wind direction for the town (`DOWNWIND`); gusts come and go in it. A gust leans the bush downwind, holds, lets it come back and then there is
## a rest in which nothing moves; the gusts are of different lengths and strengths, and each shrine has its own run of them (its seed), so two
## bushes are never in step. In a gust the twigs and blooms also shiver a little (`flutter`), more the stronger it is, and not at all in the rest.
## What a vertex does is `offset`: the tips of the bush travel more than the limbs' roots (a vertex's weight is its height squared, baked into the
## mesh by `RoseBushMesh`), the stone, the snow and the trellis have weight 0 and do not move at all.
##
## `offset` is the very expression of render/shaders/rose_bush.gdshader's vertex function: the shader draws what this says (the tests measure this,
## and a picture test holds that the shader does what it says).

## The one wind direction of the town: from the west and a little from the north, blowing east and a little south (a unit vector, flat).
const DOWNWIND := Vector3(0.9230769, 0.0, 0.3846154)
## How far, in metres, a gust of strength 1 leans a vertex of weight 1 (the crown's tips).
const LEAN := 0.16
## How far, in metres, the shiver moves a vertex of flutter weight 1 at the height of a gust of strength 1, across the wind.
const FLUTTER := 0.03
## The shiver's two frequencies (radians a second), not in a ratio of whole numbers.
const FLUTTER_W1 := 9.1
const FLUTTER_W2 := 14.3
## The lean from which the shiver starts, and the lean at which it is whole.
const SHIVER_FROM := 0.08
const SHIVER_FULL := 0.6
## The gusts' ranges, seconds: the calm before one, its rise, how long it holds, its fall; and its strength.
const CALM := Vector2(1.0, 4.2)
const RISE := Vector2(0.7, 1.5)
const HOLD := Vector2(0.2, 1.9)
const FALL := Vector2(1.0, 2.8)
const STRENGTH := Vector2(0.55, 1.0)

var _rng := RandomNumberGenerator.new()
# The gusts made so far, in order: [start, rise, hold, fall, strength] (seconds). The calm before each is in its start.
var _gusts: Array[PackedFloat64Array] = []
var _made_to := 0.0
var _cursor := 0


func _init(seed_value: int) -> void:
	_rng.seed = seed_value


## The gust's lean (0 to 1) at `t` seconds of the bush's own clock: 0 in a calm, up to the strength of the gust that is blowing.
func lean(t: float) -> float:
	_make_to(t)
	if _cursor >= _gusts.size() or _gusts[_cursor][0] > t:
		_cursor = 0  # asked for a time before the one the cursor stands at (a test): look again from the start
	while _cursor + 1 < _gusts.size() and _gusts[_cursor + 1][0] <= t:
		_cursor += 1
	var g := _gusts[_cursor]
	var into := t - g[0]
	if into < 0.0:
		return 0.0
	if into < g[1]:
		return g[4] * smoothstep(0.0, 1.0, into / g[1])
	into -= g[1]
	if into < g[2]:
		return g[4]
	into -= g[2]
	if into < g[3]:
		return g[4] * (1.0 - smoothstep(0.0, 1.0, into / g[3]))
	return 0.0


## The shiver's strength (0 to 1) at the same moment as `lean`: none in a calm.
func shiver(t: float) -> float:
	return smoothstep(SHIVER_FROM, SHIVER_FULL, lean(t))


## The gusts that have begun by `t`, as [start, length] pairs, for the tests that read how long they are.
func gust_spans(t: float) -> Array:
	_make_to(t)
	var out := []
	for g in _gusts:
		if g[0] <= t:
			out.append([g[0], g[1] + g[2] + g[3]])
	return out


## Where a vertex of lean weight `weight`, flutter weight `flutter_weight` and phase `phase` (0 to 1) is moved to from its place when the gust
## is `lean_now`, the shiver `shiver_now` and the bush's clock `t`: the one expression, here and in the shader. Flat, downwind and across it.
static func offset(weight: float, flutter_weight: float, phase: float, lean_now: float, shiver_now: float, t: float) -> Vector3:
	var across := Vector3(-DOWNWIND.z, 0.0, DOWNWIND.x)
	var ph := phase * TAU
	var wave := (sin(t * FLUTTER_W1 + ph) + 0.6 * sin(t * FLUTTER_W2 + 1.7 * ph)) / 1.6
	return DOWNWIND * (LEAN * lean_now * weight) + across * (FLUTTER * shiver_now * flutter_weight * wave)


# Makes gusts until one begins after `t`.
func _make_to(t: float) -> void:
	while _gusts.is_empty() or _made_to <= t + 1.0:
		var start := _made_to + _rng.randf_range(CALM.x, CALM.y)
		var rise := _rng.randf_range(RISE.x, RISE.y)
		var hold := _rng.randf_range(HOLD.x, HOLD.y)
		var fall := _rng.randf_range(FALL.x, FALL.y)
		var strength := _rng.randf_range(STRENGTH.x, STRENGTH.y)
		_gusts.append(PackedFloat64Array([start, rise, hold, fall, strength]))
		_made_to = start + rise + hold + fall
