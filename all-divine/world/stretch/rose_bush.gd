class_name RoseBush
extends Node3D
## The look of a rest place that is a rose bush (the owner's choice of Nov 29; data: `ShrineDef.look`, the scenes world/stretch/looks/): the bush of
## `RoseBushMesh` in one mesh, one draw call, swaying in the town's wind (`RoseWind`) and dropping a petal now and then that drifts off downwind.
## The stone slab it stands on is the town's own (Plinth_A, Plinth_B), where it was; the bush has no collider and no light of its own.
##
## The sway is drawing only: the bush has a clock of its own (it counts the time the game is drawn in play: it stands still with a pause, and a scene
## that pauses the tree), nothing reads it, and nothing of the game's state, its hash or a replay depends on it. A picture rig that measures the place
## (a body's silhouette from two pictures, the lamps, the tones) holds it still with `RoseBush.hold`: the bush is then in its calm pose (no lean, no
## shiver, the petals where the clock's start puts them) whatever the time.

## The group every bush is in (from the frame it is ready): for the rigs that hold them.
const GROUP := &"rose_bushes"
const SHADER := preload("res://render/shaders/rose_bush.gdshader")
const BURST_FX := &"petal_burst"
## Where, above the plinth's foot, the bush sheds the petals of a rest (the crown).
const BURST_AT := Vector3(0.0, 1.7, 0.0)

## Whether every bush is held still (see above).
static var held := false

## Which look it is (RoseBushMesh.Look: 0 the humble bush of A, 1 the bush on its trellis of B) and the seed of its wind (a bush has its own: two are
## never in step).
@export var look := 0
@export var wind_seed := 1

## What it is made of and the wind it sways in.
var model: RoseBushMesh
var wind: RoseWind
## The bush's own clock, seconds of drawing in play.
var clock := 0.0

var _node: MeshInstance3D
var _material: ShaderMaterial


func _ready() -> void:
	add_to_group(GROUP)
	model = RoseBushMesh.make(look as RoseBushMesh.Look)
	wind = RoseWind.new(wind_seed)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var palette := PackedVector3Array()
	for colour in RoseBushMesh.COLOURS:
		var lin := colour.srgb_to_linear()
		palette.append(Vector3(lin.r, lin.g, lin.b))
	_material.set_shader_parameter(&"palette", palette)
	_material.set_shader_parameter(&"downwind", RoseWind.DOWNWIND)
	_material.set_shader_parameter(&"across", Vector3(-RoseWind.DOWNWIND.z, 0.0, RoseWind.DOWNWIND.x))
	_material.set_shader_parameter(&"flutter_w", Vector2(RoseWind.FLUTTER_W1, RoseWind.FLUTTER_W2))
	_material.set_shader_parameter(&"drift_seconds", RoseBushMesh.DRIFT_SECONDS)
	_node = MeshInstance3D.new()
	_node.name = "Bush"
	_node.mesh = model.mesh
	_node.material_override = _material
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.custom_aabb = model.bounds
	# On the lanterns' render layer: the sun lights it as it lights the town, and the lamps do not (in the compatibility renderer each lamp that reaches a
	# mesh draws it again: a bush as big as this one, among the lamps, would cost the view a second draw call that the glow it replaces did not)
	_node.layers = Layers.RENDER_LANTERNS
	add_child(_node)
	apply()


func _process(delta: float) -> void:
	if not held:
		clock += delta
	apply()


## Holds every bush under `tree` in its calm pose (or lets them go): the rigs that measure the place do, as the lamp test hides the glints.
static func hold(tree: SceneTree, on: bool) -> void:
	held = on
	for node in tree.get_nodes_in_group(GROUP):
		(node as RoseBush).apply()


## The shader's material (for the tests that read what it is given).
func material() -> ShaderMaterial:
	return _material


## The time the bush is drawn at now: its clock, or the calm pose's (0) when held.
func shown_time() -> float:
	return 0.0 if held else clock


## Gives the shader the wind of `shown_time`.
func apply() -> void:
	if _material == null:
		return
	var t := shown_time()
	var gust := wind.lean(t)
	_material.set_shader_parameter(&"lean", RoseWind.DOWNWIND * (RoseWind.LEAN * gust))
	_material.set_shader_parameter(&"shiver", RoseWind.FLUTTER * wind.shiver(t))
	_material.set_shader_parameter(&"clock", t)


## Where the vertex `i` of the model is drawn now, in the bush's own frame: its place moved by the wind of `shown_time` (the same expression as the
## shader's, `RoseWind.offset`).
func vertex_now(i: int, t: float) -> Vector3:
	return model.verts[i] + RoseWind.offset(model.weights[i], model.flutter_weights[i], model.phases[i], wind.lean(t), wind.shiver(t), t)


## A rest was taken at this shrine: the bush sheds a small burst of petals from its crown, once (the existing petal burst, shown through `host`'s
## effects: the actor that rested).
func shed(host: Actor) -> void:
	var fx := host.get_node_or_null(^"ActorFx") as ActorFx
	if fx != null:
		fx.show_fx(BURST_FX, global_position + BURST_AT)
