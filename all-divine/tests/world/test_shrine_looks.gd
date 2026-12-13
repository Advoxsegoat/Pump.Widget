extends TestCase
## The rest places' looks (the owner's choice of Nov 29: the rose bush, swaying in the wind; the stone kept for the rest place that stands after a
## boss): which look a shrine wears is its def's (`ShrineDef.look`, empty = the stone with the glow of petals over it); the two shrines of the
## town wear the bush; the bush is one mesh (one draw call) that moves as a bush does in wind (its tips more than its roots, its base not at all,
## in gusts of different lengths, each shrine in its own); and where he stands up and rests, the plinth and its collider, are where they were.
## (What it looks like is in tests/render/test_shrine_looks_picture.gd.)

const BILIBARA := "res://world/bilibara/bilibara.tscn"
const ABARAX := "res://data/actors/abarax.tres"
const SHRINE := "res://world/stretch/shrine.tscn"
const BUSH_A := "res://world/stretch/looks/rose_bush_a.tscn"
const BUSH_B := "res://world/stretch/looks/rose_bush_b.tscn"
const DIR := "user://save_test/looks"
## Frames of the tip's walk that is measured (ten seconds at 60 a second), and its bounds in metres.
const WALK_FRAMES := 600
const TIP_LEAST := 0.03
const TIP_MOST := 0.25
const ROOT_MOST := 0.01
## The tallest head of the town's bodies (the heavy Knuckle's look_height 1.888, and a little over): no bloom hangs lower than this over ground a body stands on.
const HEAD_HEIGHT := 1.9

var _runs: Array[StretchRun] = []


func before_each() -> void:
	RoseBush.hold(get_tree(), false)
	Game.reset()
	Game.change(Game.State.PLAY)


func after_each() -> void:
	RoseBush.hold(get_tree(), false)
	InputFeed.release()
	for run in _runs:
		if is_instance_valid(run):
			run.store = null
	_runs.clear()
	Game.reset()


func _shrine_def(id: StringName) -> ShrineDef:
	return Registry.fetch(&"stretch", id) as ShrineDef


# A shrine node as the run makes it, with `def`'s look: standing in the tree.
func _shrine(def: ShrineDef) -> Shrine:
	var shrine := (load(SHRINE) as PackedScene).instantiate() as Shrine
	shrine.def = def
	track(shrine)
	return shrine


func _bush(path: String) -> RoseBush:
	var bush := (load(path) as PackedScene).instantiate() as RoseBush
	track(bush)
	return bush


func _both() -> Array[RoseBush]:
	return [_bush(BUSH_A), _bush(BUSH_B)] as Array[RoseBush]


# --- which look a shrine wears is data ---

func test_the_look_is_the_defs_the_town_wears_the_bush_and_a_test_shrine_the_stone() -> void:
	for id: StringName in [&"rose_a", &"rose_b"]:
		var def := _shrine_def(id)
		assert_true(def.look != null, "%s wears a look" % id)
		var shrine := _shrine(def)
		await frames(1)
		assert_eq(shrine.find_children("*", "RoseBush", true, false).size(), 1, "%s wears the bush" % id)
		assert_true(shrine.get_node_or_null(^"ShrineGlow") == null, "%s: and has no glow of petals over stone (it is the stone's)" % id)
		shrine.queue_free()
	assert_true(_shrine_def(&"rose_a").look.resource_path.ends_with("rose_bush_a.tscn"), "A's bush is A's")
	assert_true(_shrine_def(&"rose_b").look.resource_path.ends_with("rose_bush_b.tscn"), "B's bush is B's")
	# a shrine built with each look: the stone look (a rest place that stands after a boss) is whole
	var stone := _shrine_def(&"rose_a").duplicate() as ShrineDef
	stone.look = null
	var of_stone := _shrine(stone)
	await frames(1)
	assert_true(of_stone.get_node_or_null(^"ShrineGlow") is GPUParticles3D, "a shrine with no look is the stone with its glow of petals")
	assert_eq(of_stone.find_children("*", "RoseBush", true, false).size(), 0, "and has no bush")
	assert_eq(of_stone.prompt(null), "Rest", "its press is the same")
	var of_bush := stone.duplicate() as ShrineDef
	of_bush.look = load(BUSH_B) as PackedScene
	var wearing := _shrine(of_bush)
	await frames(1)
	assert_eq(wearing.find_children("*", "RoseBush", true, false).size(), 1, "a shrine given the bush wears it")
	assert_true(wearing.get_node_or_null(^"ShrineGlow") == null, "and not the glow")


# --- where he rests and stands up does not move ---

func test_the_plinth_the_respawn_and_the_collider_are_where_they_were() -> void:
	var expected := {
		&"rose_a": {plinth = Vector3(-36.1, 0, -4.7), respawn = Vector3(-36.1, 0, -3.1), body = "Plinth_A", shape_at = Vector3(-36.1, 0.3, -4.7), size = Vector3(1.6000023, 0.6, 0.5999999)},
		&"rose_b": {plinth = Vector3(31.8, 0, -37.2), respawn = Vector3(31.8, 0, -35.6), body = "Plinth_B", shape_at = Vector3(31.8, 0.3, -37.2), size = Vector3(1.5999985, 0.6, 0.5999985)},
	}
	var region := track((load(BILIBARA) as PackedScene).instantiate()) as Region
	var player := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	player.def = load(ABARAX) as ActorDef
	player.set_brain(Brain.new())
	region.add_child(player)
	await frames(2)
	var def := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).duplicate() as StretchDef
	def.encounters = [] as Array[EncounterDef]
	var run := StretchRun.start(region, player, def, null, SaveData.new_game())
	_runs.append(run)
	await frames(3)
	for id: StringName in expected:
		var e: Dictionary = expected[id]
		var shrine_def := _shrine_def(id)
		assert_eq(shrine_def.plinth, e.plinth, "%s's plinth" % id)
		assert_eq(shrine_def.respawn, e.respawn, "%s's respawn" % id)
		assert_eq(shrine_def.respawn_yaw_deg, 180.0, "%s's facing" % id)
		assert_eq(shrine_def.radius, 2.0, "%s's reach" % id)
		var node := run.get_node(String(id)) as Shrine
		assert_vec_near(node.global_position, e.plinth, 0.0001, "%s's node stands at the plinth" % id)
		var body := region.get_node(e.body) as StaticBody3D
		var shape := body.get_node("Shape") as CollisionShape3D
		assert_vec_near(shape.global_position, e.shape_at, 0.0001, "%s's collider is where it was" % id)
		assert_vec_near((shape.shape as BoxShape3D).size, e.size, 0.0001, "and as big")
		assert_eq(body.collision_layer, 3, "and on the same layers")
		assert_true(StretchGround.stands(region, shrine_def.respawn), "%s's respawn is standing ground" % id)
		# the bush brings no collider and no body of its own
		assert_eq(node.find_children("*", "CollisionObject3D", true, false).size(), 0, "%s's look has no collider" % id)


# --- cost: one mesh, one draw call ---

func test_a_bush_is_one_mesh_of_one_surface_and_nothing_else() -> void:
	for bush in _both():
		await frames(1)
		var drawn := bush.find_children("*", "GeometryInstance3D", true, false)
		assert_eq(drawn.size(), 1, "%s: one thing drawn (so at most 4 draw calls, and in fact one)" % bush.name)
		var mesh := (drawn[0] as MeshInstance3D).mesh as ArrayMesh
		assert_eq(mesh.get_surface_count(), 1, "of one surface")
		assert_eq(bush.find_children("*", "Light3D", true, false).size(), 0, "no light")
		assert_eq(bush.find_children("*", "GPUParticles3D", true, false).size(), 0, "and no particles (the drift is in the mesh)")
		assert_eq((drawn[0] as MeshInstance3D).cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "it casts no shadow (that would be drawn again)")
		assert_true(bush.model.verts.size() > 300 and bush.model.verts.size() < 6000, "%s: %d vertices" % [bush.name, bush.model.verts.size()])


# --- the sway ---

# The highest vertices of the crown (weight 0.7 and over) and the roots (the vertices of the limbs within 12 cm of the ground).
func _tips(bush: RoseBush) -> Array[int]:
	var out: Array[int] = []
	for i in bush.model.verts.size():
		if bush.model.weights[i] >= 0.7 and bush.model.inks[i] == RoseBushMesh.Ink.ROSE:
			out.append(i)
	return out


func _roots(bush: RoseBush) -> Array[int]:
	var out: Array[int] = []
	for i in bush.model.verts.size():
		if bush.model.inks[i] == RoseBushMesh.Ink.BARK and bush.model.verts[i].y <= 0.12:
			out.append(i)
	return out


# The furthest two places of `i` are from each other over the walk, every fifth frame.
func _travel(bush: RoseBush, i: int) -> float:
	var places: Array[Vector3] = []
	for f in range(0, WALK_FRAMES, 5):
		places.append(bush.vertex_now(i, float(f) / 60.0))
	var most := 0.0
	for a in places.size():
		for b in range(a + 1, places.size()):
			most = maxf(most, places[a].distance_to(places[b]))
	return most


func test_over_600_frames_a_tip_travels_a_root_hardly_moves_and_the_base_not_at_all() -> void:
	for bush in _both():
		await frames(1)
		var tips := _tips(bush)
		var roots := _roots(bush)
		assert_true(tips.size() >= 20, "%s: tips of the crown (%d vertices)" % [bush.name, tips.size()])
		assert_true(roots.size() >= 6, "%s: roots (%d vertices)" % [bush.name, roots.size()])
		var tip_least := 9.0
		var tip_most := 0.0
		for i in tips:
			var travelled := _travel(bush, i)
			tip_least = minf(tip_least, travelled)
			tip_most = maxf(tip_most, travelled)
		var root_most := 0.0
		for i in roots:
			root_most = maxf(root_most, _travel(bush, i))
		print("%s sway over %d frames: the tips of the crown travel %.3f to %.3f m, the roots at most %.4f m" % [bush.name, WALK_FRAMES, tip_least, tip_most, root_most])
		assert_true(tip_least >= TIP_LEAST, "%s: the least a tip of the crown travels is %.3f m (at least %.2f)" % [bush.name, tip_least, TIP_LEAST])
		assert_true(tip_most <= TIP_MOST, "%s: the most a tip travels is %.3f m (at most %.2f)" % [bush.name, tip_most, TIP_MOST])
		assert_true(root_most < ROOT_MOST, "%s: a root travels %.4f m (under %.2f)" % [bush.name, root_most, ROOT_MOST])
		# the base: the stone, the snow, the trellis and the petals on the ground do not move at all, at any moment
		var base := 0
		var moved := 0.0
		for i in bush.model.verts.size():
			if bush.model.inks[i] in [RoseBushMesh.Ink.SNOW, RoseBushMesh.Ink.STONE, RoseBushMesh.Ink.TIMBER, RoseBushMesh.Ink.PETAL_GROUND]:
				base += 1
				for f in range(0, WALK_FRAMES, 30):
					moved = maxf(moved, bush.vertex_now(i, float(f) / 60.0).distance_to(bush.model.verts[i]))
		assert_true(base > 100, "%s: a base of %d vertices" % [bush.name, base])
		assert_eq(moved, 0.0, "%s: the base moves not at all" % bush.name)
	# the trellis is in the base of B
	var b := _bush(BUSH_B)
	await frames(1)
	var timber := 0
	for ink in b.model.inks:
		if ink == RoseBushMesh.Ink.TIMBER:
			timber += 1
	assert_true(timber >= 4 * 24, "B has its trellis (%d vertices of timber) and it is in the base" % timber)


# The gusts come and go: a lean, a hold, a return and a rest; of different lengths; and each shrine has its own.
func test_the_wind_gusts_in_different_lengths_and_the_two_shrines_are_not_in_step() -> void:
	var a := RoseWind.new(4217)
	var b := RoseWind.new(90210)
	var spans: Array = a.gust_spans(180.0)
	assert_true(spans.size() >= 15, "a minute and a bit of wind has many gusts (%d in 180 s)" % spans.size())
	var shortest := 99.0
	var longest := 0.0
	for span: Array in spans:
		shortest = minf(shortest, span[1])
		longest = maxf(longest, span[1])
	print("gusts in 180 s: %d, from %.2f to %.2f s long" % [spans.size(), shortest, longest])
	assert_true(longest - shortest >= 0.8, "two gusts differ in length (%.2f to %.2f s)" % [shortest, longest])
	# it rests: stretches of calm of a second at least, in which nothing leans
	var calm := 0
	var run_calm := 0
	var longest_calm := 0
	var gusting := 0
	var held := 0
	for f in range(0, 180 * 60):
		var lean := a.lean(float(f) / 60.0)
		if lean < 0.001:
			run_calm += 1
			longest_calm = maxi(longest_calm, run_calm)
			calm += 1
		else:
			run_calm = 0
			gusting += 1
			if lean > 0.5:
				held += 1
	assert_true(longest_calm >= 60, "it rests (the longest calm is %.1f s)" % (float(longest_calm) / 60.0))
	assert_true(gusting > 0 and held > 0, "it leans and holds")
	assert_true(float(calm) / float(calm + gusting) > 0.2 and float(calm) / float(calm + gusting) < 0.7, "and the calm is a share of the time, not all of it nor none (%.2f)" % (float(calm) / float(calm + gusting)))
	# the lean is smooth: never more than a few hundredths between frames (no jerk, no jelly)
	var jump := 0.0
	var before := a.lean(0.0)
	for f in range(1, 180 * 60):
		var now := a.lean(float(f) / 60.0)
		jump = maxf(jump, absf(now - before))
		before = now
	assert_true(jump < 0.03, "the lean never jumps (at most %.4f from frame to frame)" % jump)
	# not in step: the two shrines' leans differ over a minute
	var apart := 0.0
	var together := 0
	for f in range(0, 60 * 60, 6):
		var t := float(f) / 60.0
		apart += absf(a.lean(t) - b.lean(t))
		if (a.lean(t) > 0.1) == (b.lean(t) > 0.1):
			together += 1
	var mean_apart := apart / 600.0
	print("A and B: mean difference of the lean %.3f, in the same state %d of 600 samples" % [mean_apart, together])
	assert_true(mean_apart > 0.15, "A and B are not in step (mean difference %.3f)" % mean_apart)


# It is a pure function of its seed and the time: the same gusts however it is asked.
func test_the_wind_is_the_same_for_the_same_seed_whatever_the_order_it_is_asked_in() -> void:
	var a := RoseWind.new(4217)
	var b := RoseWind.new(4217)
	var forwards: Array[float] = []
	for f in range(0, 3000, 7):
		forwards.append(a.lean(float(f) / 60.0))
	var i := forwards.size() - 1
	for f in range(2996, -1, -7):
		assert_eq(b.lean(float(f) / 60.0), forwards[i], "same lean at frame %d asked backwards" % f)
		i -= 1


# The tips lean downwind (the town's one wind), and not at all when held.
func test_the_lean_is_downwind_and_the_crown_moves_more_than_the_roots() -> void:
	var bush := _bush(BUSH_A)
	await frames(1)
	var tip := _tips(bush)[0]
	var root := _roots(bush)[0]
	# a moment of a full gust: the wind's own lean at its strongest in a minute
	var best_t := 0.0
	var best := 0.0
	for f in range(0, 3600):
		var l := bush.wind.lean(float(f) / 60.0)
		if l > best:
			best = l
			best_t = float(f) / 60.0
	var moved := bush.vertex_now(tip, best_t) - bush.model.verts[tip]
	assert_true(moved.dot(RoseWind.DOWNWIND) > 0.05, "in a gust the tip is downwind of where it stands (%.3f m)" % moved.dot(RoseWind.DOWNWIND))
	var root_moved := bush.vertex_now(root, best_t) - bush.model.verts[root]
	assert_true(moved.length() > 20.0 * root_moved.length(), "and moves more than twenty times what a root does (%.4f against %.5f)" % [moved.length(), root_moved.length()])
	assert_true(absf(RoseWind.DOWNWIND.length() - 1.0) < 0.0001 and RoseWind.DOWNWIND.y == 0.0, "the wind is one flat direction")


# --- it is drawing only: its clock stops with the pause, and a rig can hold it ---

func test_paused_nothing_moves_and_held_the_bush_is_in_its_calm_pose() -> void:
	var bush := _bush(BUSH_A)
	await frames(30)
	assert_true(bush.clock > 0.3, "it runs while the game is played (%.2f s)" % bush.clock)
	var before := bush.clock
	var lean_before: Vector3 = bush.material().get_shader_parameter(&"lean")
	Game.change(Game.State.PAUSE)
	await frames(30)
	assert_eq(bush.clock, before, "paused, its clock stands still")
	assert_eq(bush.material().get_shader_parameter(&"lean"), lean_before, "and what it draws")
	Game.change(Game.State.PLAY)
	await frames(10)
	assert_true(bush.clock > before, "played again, it goes on")
	# held: calm whatever the time
	var time := bush.clock
	RoseBush.hold(get_tree(), true)
	await frames(30)
	assert_eq(bush.clock, time, "held, the clock does not run")
	assert_eq(bush.shown_time(), 0.0, "and it is drawn at the calm pose's time")
	assert_eq(bush.material().get_shader_parameter(&"lean"), Vector3.ZERO, "with no lean")
	assert_eq(bush.material().get_shader_parameter(&"shiver"), 0.0, "and no shiver")
	RoseBush.hold(get_tree(), false)
	await frames(2)
	assert_true(bush.clock > time, "let go, it runs on from where it was")


# It runs on the game's own frames: after 600 of them its clock is ten seconds, and what the shader is given is the wind's (the lean of the clock now).
func test_the_shader_is_given_what_the_wind_says_at_the_bushs_own_clock() -> void:
	var bush := _bush(BUSH_B)
	await frames(1)
	for k in 5:
		await frames(137)
		var t := bush.shown_time()
		var wanted := RoseWind.DOWNWIND * (RoseWind.LEAN * bush.wind.lean(t))
		var given: Vector3 = bush.material().get_shader_parameter(&"lean")
		assert_true(given.distance_to(wanted) < 0.0001, "at %.2f s the shader's lean is the wind's (%s against %s)" % [t, given, wanted])
		assert_near(float(bush.material().get_shader_parameter(&"clock")), t, 0.0001, "and its clock is the bush's")


# The petals that drift: a few, one or two in the air at a time, from the blooms, off downwind and gone again.
func test_now_and_then_a_petal_or_two_is_in_the_air() -> void:
	for bush in _both():
		await frames(1)
		var petals := bush.model.petals
		assert_true(petals.size() >= 3 and petals.size() <= 8, "%s: a few petals (%d)" % [bush.name, petals.size()])
		var most := 0
		var total := 0
		var seconds := 0
		for f in range(0, 120 * 10):
			var t := float(f) / 10.0
			var air := 0
			for petal: Dictionary in petals:
				if fposmod(t + float(petal.offset), float(petal.cycle)) <= RoseBushMesh.DRIFT_SECONDS:
					air += 1
			most = maxi(most, air)
			total += air
			seconds += 1
		print("%s: %d petals, at most %d in the air at a time, %.2f on average over 120 s" % [bush.name, petals.size(), most, float(total) / float(seconds)])
		assert_true(most >= 1, "%s: a petal does drift" % bush.name)
		assert_true(most <= 4, "%s: but never a snowfall (%d at most)" % [bush.name, most])
		assert_true(float(total) / float(seconds) <= 2.5, "%s: one or two at a time on average (%.2f)" % [bush.name, float(total) / float(seconds)])
		# each starts from a bloom, and the cycles differ
		var starts := 0
		for i in bush.model.verts.size():
			if bush.model.drifts[i] == 1:
				starts += 1
		assert_eq(starts, petals.size() * 4, "%s: each petal is a quad of four vertices" % bush.name)


# --- the blooms and the heads ---

# No bloom hangs lower than a head over ground a body can stand on: at rest and at the strongest lean the wind makes.
func test_no_bloom_hangs_lower_than_a_head_over_ground_a_body_stands_on() -> void:
	var region := track((load(BILIBARA) as PackedScene).instantiate()) as Region
	await frames(2)
	for entry: Array in [[&"rose_a", BUSH_A], [&"rose_b", BUSH_B]]:
		var shrine_def := _shrine_def(entry[0])
		var bush := _bush(entry[1])
		await frames(1)
		var over := 0
		var lowest_over := 99.0
		for bloom in bush.model.blooms:
			var at := Vector3(bloom.x, bloom.y, bloom.z)
			var radius := bloom.w
			for lean in [Vector3.ZERO, RoseWind.DOWNWIND * (RoseWind.LEAN + RoseWind.FLUTTER), -RoseWind.DOWNWIND * RoseWind.FLUTTER]:
				var flat: Vector3 = shrine_def.plinth + at + lean
				if StretchGround.stands(region, Vector3(flat.x, 0.0, flat.z)):
					over += 1
					lowest_over = minf(lowest_over, at.y - radius)
					assert_true(at.y - radius >= HEAD_HEIGHT, "%s: a bloom at %s (radius %.2f) hangs over standing ground at %.2f, lower than a head (%.1f)" % [entry[0], at, radius, at.y - radius, HEAD_HEIGHT])
		print("%s: %d bloom places over standing ground, the lowest bottom %.2f m" % [entry[0], over, lowest_over])


# --- a rest is seen ---

func test_a_rest_sheds_one_burst_of_petals_from_the_bush() -> void:
	var region := track((load(BILIBARA) as PackedScene).instantiate()) as Region
	var player := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	player.def = load(ABARAX) as ActorDef
	player.set_brain(Brain.new())
	region.add_child(player)
	await frames(2)
	var def := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).duplicate() as StretchDef
	def.encounters = [] as Array[EncounterDef]
	var run := StretchRun.start(region, player, def, null, SaveData.new_game())
	_runs.append(run)
	await frames(3)
	var shrine_def := _shrine_def(&"rose_a")
	var crown := shrine_def.plinth + RoseBush.BURST_AT
	assert_eq(_bursts_at(crown), 0, "(none yet)")
	run.rest(shrine_def)
	assert_eq(_bursts_at(crown), 1, "a rest: one burst of petals at the bush's crown")
	await frames(70)
	assert_eq(_bursts_at(crown), 0, "(it ends)")
	run.rest(shrine_def)
	assert_eq(_bursts_at(crown), 1, "the next rest: one again, once")
	# a rest at the other shrine sheds from that bush, not this one
	run.rest(_shrine_def(&"rose_b"))
	assert_eq(_bursts_at(crown), 1, "(a rest at B sheds nothing at A's)")
	assert_eq(_bursts_at(_shrine_def(&"rose_b").plinth + RoseBush.BURST_AT), 1, "but at B's")


func _bursts_at(point: Vector3) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(ActorFx.GROUP):
		if node.has_meta(&"fx") and node.get_meta(&"fx") == &"petal_burst" and (node as Node3D).global_position.distance_to(point) < 0.5:
			count += 1
	return count
