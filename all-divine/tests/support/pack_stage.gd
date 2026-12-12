class_name PackStage
extends RefCounted
## The Hand's Pack in a place of a test's own (F3 systems Task 6): the training yard with Abarax and three tier II Knuckles of the
## Pack's brain and a `Squad` over them (no stretch run: the flag is the squad's own), or the Pack on the real Rack Walk, standing in
## from the real stretch's encounter. The Knuckles are made and named as the stretch's are (`hands_pack_<i>`), their dice come from
## the name and the seed, and `pack_seed` seeds both.

const YARD := "res://world/training_yard/training_yard.tscn"
const BILIBARA := "res://world/bilibara/bilibara.tscn"
const ABARAX := "res://data/actors/abarax.tres"
const KNUCKLE_2 := "res://data/actors/knuckle_2.tres"
const PACK_BRAIN := "res://data/brains/pack_knuckle_2.tres"
const PLAIN_BRAIN := "res://data/brains/knuckle_2.tres"
const SQUAD := &"hands_pack"
## Where the three begin in the yard (the foe spawns' arc, a little nearer), and where the player stands (the yard's Spawn).
const YARD_POSTS: Array[Vector3] = [Vector3(-5.0, 0, -2.0), Vector3(0.0, 0, -3.5), Vector3(5.0, 0, -2.0)]
const YARD_PLAYER := Vector3(0, 0, 7)


## The yard, Abarax driven by `player_brain` at the yard's Spawn facing north (a tough one: HP to spare, unless `options.tough` is
## false), three Knuckles of `options.brain` (the pack's) engaged on him, and with `options.squad` (true) a `Squad` over them; with
## `options.calm` they rest a long time so that none attacks. {arena, player, members, squad (null without)}. The caller frees the arena
## (`free_yard`) before the next fight in the same test: a Pack left standing fights the next player too.
static func yard(tc: TestCase, seed_number: int, player_brain: Brain, options := {}) -> Dictionary:
	var squad: bool = options.get("squad", true)
	var brain_path: String = options.get("brain", PACK_BRAIN)
	var tough: bool = options.get("tough", true)
	Game.reset()
	Arena.reset_spawn_counts(seed_number)
	var arena := tc.track((load(YARD) as PackedScene).instantiate()) as Arena
	arena.automatic = false
	var player := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	player.name = "Player"
	player.def = load(ABARAX) as ActorDef
	player.set_brain(player_brain)
	arena.add_child(player)
	arena.begin(player)
	player.place(Transform3D(Basis(Vector3.UP, PI), YARD_PLAYER))
	if tough:
		player.stats.max_hp = 100000.0
		player.stats.hp = 100000.0
	arena.clear_foes()
	var members := pack_in(arena, seed_number, brain_path)
	if options.get("calm", false):
		await tc.frames(3)  # (engaging sets a foe's rest: the long one comes after)
		for foe in members:
			(foe.brain as EnemyBrain).rest_for(100000.0)
	var over: Squad = null
	if squad:
		over = Squad.new()
		over.name = "Squad"
		arena.add_child(over)
		over.attach(members, Registry.fetch(&"squads", SQUAD) as SquadDef, null)
	return {arena = arena, player = player, members = members, squad = over}


## The Rack Walk of the real stretch with the Pack standing in from its encounter (the only one that stands: the others are left out of a
## copy of the def), Abarax driven by `player_brain` at `at` facing `facing_deg` (a tough one unless `options.tough` is false), a started
## run over `options.data` or a new game, writing to `options.store` (none: it writes nothing; with `options.ordinary` the three are ordinary Knuckles with no squad, `squad` null; with `options.no_squad` they have the Pack's brain and no squad): {region, player, run, host, members, squad}. The Pack is at its posts, asleep to him
## until it sees or hears him.
static func rack_walk(tc: TestCase, seed_number: int, player_brain: Brain, at: Vector3, facing_deg := 90.0, options := {}) -> Dictionary:
	Game.reset()
	Game.change(Game.State.PLAY)
	StretchRun.start_seed(seed_number)
	var region := tc.track((load(BILIBARA) as PackedScene).instantiate()) as Region
	var def := (load(ABARAX) as ActorDef).duplicate() as ActorDef
	if options.get("tough", true):
		def.max_hp = 100000.0
	var player := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	player.name = "Player"
	player.def = def
	player.set_brain(player_brain)
	region.add_child(player)
	await tc.frames(2)
	var stretch := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).duplicate() as StretchDef
	var pack: Array[EncounterDef] = []
	for enc in stretch.encounters:
		if enc.id == SQUAD:
			if options.get("ordinary", false):
				enc = _ordinary(enc)
			elif options.get("no_squad", false):
				enc = enc.duplicate() as EncounterDef  # (the Pack's own brain, no squad over it: what the squad adds is the difference)
				enc.squad = null
			pack.append(enc)
	stretch.encounters = pack
	var data: SaveData = options.get("data", SaveData.new_game())
	var run := StretchRun.start(region, player, stretch, options.get("store"), data)
	player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(facing_deg)), at))
	await tc.frames(2)
	var host := run.encounters
	return {region = region, player = player, run = run, host = host, members = host.foes(SQUAD), squad = host.squad(SQUAD)}


## A copy of the Pack's encounter whose three are ordinary tier II Knuckles: the plain brain, no squad (`options.ordinary` of `rack_walk`).
static func _ordinary(enc: EncounterDef) -> EncounterDef:
	var copy := enc.duplicate() as EncounterDef
	copy.squad = null
	var placements: Array[Placement] = []
	for each in enc.placements:
		var plain := each.duplicate() as Placement
		plain.brain = load(PLAIN_BRAIN) as BrainDef
		placements.append(plain)
	copy.placements = placements
	return copy


## Three tier II Knuckles of `brain_path` (the pack's) in the yard `arena`, named and seeded as the stretch's are, at the yard's arc of posts
## facing the yard's Spawn, engaged on whoever is there.
static func pack_in(arena: Node, seed_number: int, brain_path := PACK_BRAIN) -> Array[Actor]:
	var members: Array[Actor] = []
	for i in YARD_POSTS.size():
		var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
		foe.name = "%s_%d" % [SQUAD, i]
		foe.def = load(KNUCKLE_2) as ActorDef
		foe.spawn_count = seed_number
		var brain := EnemyBrain.new(load(brain_path) as BrainDef, hash("%s#%d" % [foe.name, seed_number]))
		foe.set_brain(brain)
		arena.add_child(foe)
		var toward := Vector2(YARD_PLAYER.x - YARD_POSTS[i].x, YARD_PLAYER.z - YARD_POSTS[i].z)
		foe.place(Transform3D(Basis(Vector3.UP, Locomotion.yaw_of(toward)), YARD_POSTS[i]))
		brain.engage_now()
		members.append(foe)
	return members


## Takes the world of `w` (from `rack_walk`) away, so that its Pack does not go on fighting in the next one.
static func free_walk(tc: TestCase, w: Dictionary) -> void:
	if w.run != null:
		(w.run as StretchRun).store = null  # (a run leaving the tree saves)
	(w.region as Node).queue_free()
	await tc.frames(2)
	Game.reset()
	Game.change(Game.State.PLAY)


## Takes the yard of `run` (from `yard`) away, so that its Pack does not go on fighting in the next one.
static func free_yard(tc: TestCase, run: Dictionary) -> void:
	(run.arena as Node).queue_free()
	await tc.frames(2)
	Game.reset()


## The angles (degrees, 0 to 360, seen from `at`, by `atan2(x, z)`) of `members` round `at`, sorted ascending.
static func bearings(members: Array[Actor], at: Vector3) -> Array[float]:
	var out: Array[float] = []
	for m in members:
		out.append(fposmod(rad_to_deg(atan2(m.global_position.x - at.x, m.global_position.z - at.z)), 360.0))
	out.sort()
	return out


## The gaps (degrees) between neighbours of the sorted bearings, round the circle.
static func gaps(sorted_bearings: Array[float]) -> Array[float]:
	var out: Array[float] = []
	for i in sorted_bearings.size():
		var next := sorted_bearings[(i + 1) % sorted_bearings.size()]
		out.append(fposmod(next - sorted_bearings[i], 360.0) if sorted_bearings.size() > 1 else 360.0)
	return out


## Whether `actor` is in an attack move now.
static func attacking(actor: Actor) -> bool:
	return actor.runner.current != null and actor.runner.current.kind == MoveData.Kind.ATTACK


## How far outside the game's 640 x 360 picture the box round a foe standing at `at` is, in pixels (negative: by how much it is inside), as
## the camera of `main` draws it.
static func picture_gap(main: Main, at: Vector3) -> float:
	var camera := main.camera_rig.camera
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var seen := false
	for dx in [-0.6, 0.6]:
		for dz in [-0.6, 0.6]:
			for y in [0.0, 2.6]:
				var point := at + Vector3(dx, y, dz)
				if camera.is_position_behind(point):
					continue
				var px := camera.unproject_position(point)
				low = low.min(px)
				high = high.max(px)
				seen = true
	if not seen:
		return INF
	var picture := Rect2(Vector2.ZERO, Vector2(PixelSnap.INTERNAL))
	return maxf(maxf(picture.position.x - high.x, low.x - picture.end.x), maxf(picture.position.y - high.y, low.y - picture.end.y))
