class_name RoseBushMesh
extends RefCounted
## The mesh of a rose bush of a rest place (the look the owner chose on Nov 29, "1. The rose bush" of the two sheets): everything it is made of in ONE
## surface, so that it is one draw call whatever it has. The pieces are simple shapes (limbs, blooms with a deeper heart, snow, the stones of a ring,
## the posts and the lintel of a trellis, petals), each with a flat colour of the palette (render/shaders/rose_bush.gdshader; no texture).
##
## Two looks, both in the frame of the plinth's foot (y 0 on the ground, +x east, +z south, the camera's side):
##  - A (`A`): a bare, gnarled bush with rose blooms grown over the snow-capped stone, snow mounds at its foot;
##  - B (`B`): the bush trained over a plain timber trellis (two posts and a lintel) in a low ring of snow-capped stones.
## The bush is the same one in both (`_bush`): limbs that bend three times, branching, a bloom on the tip of every n-th and some more among them.
##
## What each vertex carries is the shader's (see its header): its palette index, the weight it has in the wind (the height above the ground over the
## crown's, squared: 0 for what does not move), its phase in the shiver, and for the petals that drift, where they start and when. The mesh keeps
## its own arrays (`verts`, `weights`, ...) so that the tests can read what moves how far (a headless run draws nothing and keeps no arrays).

enum Look { A, B }
## The inks, the palette's indices.
enum Ink { SNOW, STONE, TIMBER, BARK, ROSE, ROSE_DEEP, PETAL, PETAL_GROUND }

const COLOURS: Array[Color] = [
	Color(0.90, 0.93, 0.98),  # SNOW
	Color(0.42, 0.45, 0.55),  # STONE
	Color(0.42, 0.30, 0.25),  # TIMBER
	Color(0.47, 0.36, 0.33),  # BARK
	Color(0.88, 0.30, 0.46),  # ROSE
	Color(0.66, 0.16, 0.32),  # ROSE_DEEP
	Color(0.98, 0.74, 0.78),  # PETAL: a petal in the air
	Color(0.93, 0.56, 0.64),  # PETAL_GROUND: one on the ground
]
## The petals that drift: half the side of one (metres), how long each is in the air out of its cycle, and the range of the cycle (seconds).
const DRIFT_HALF := 0.055
const DRIFT_SECONDS := 4.0
const DRIFT_CYCLE := Vector2(12.0, 18.0)
## A bloom beyond this far (metres) from the slab's middle, flat across, is over ground a body can stand on: it hangs no lower than a head (HEAD_CLEAR) there.
const SLAB_HALF := 0.9
const HEAD_CLEAR := 1.9

## The mesh (one surface) and what the tests read: every vertex, its weight in the lean and in the shiver, its phase and its ink (the arrays are in
## step), the vertices that are static (the stone, the snow, the trellis, the petals on the ground), the places a bloom is at (centre and radius), the
## places the limbs grow from, the crown's height (what the weights are over) and the box the mesh stays in while it moves.
var mesh: ArrayMesh
var verts := PackedVector3Array()
var weights := PackedFloat32Array()
var flutter_weights := PackedFloat32Array()
var phases := PackedFloat32Array()
var inks := PackedInt32Array()
var drifts := PackedByteArray()  # 1 for a vertex of a petal that drifts
var blooms: Array[Vector4] = []  # xyz the centre, w the radius
var roots: Array[Vector3] = []
var petals: Array[Dictionary] = []
var crown := 1.0
var bounds := AABB()

# The pieces, before they are written out (the weights want the crown's height, which is the highest vertex of what moves).
var _pieces: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


## The bush of `look`.
static func make(look: Look) -> RoseBushMesh:
	var made := RoseBushMesh.new()
	if look == Look.A:
		made._look_a()
	else:
		made._look_b()
	made._write()
	return made


# --- the two looks ---

func _look_a() -> void:
	# Snow: a thin cap on the slab, a drift against its west end and a little at the east foot (half under snow, not buried).
	_box(Vector3(1.5, 0.1, 0.5), Vector3(-0.02, 0.65, 0.0), Ink.SNOW)
	_mound(Vector3(-0.95, 0.18, 0.0), 1.2, 0.62, 0.95)
	_mound(Vector3(-0.5, 0.05, 0.5), 1.1, 0.22, 0.6)
	_mound(Vector3(0.95, 0.06, 0.4), 0.9, 0.24, 0.6)
	var origin := Vector3(0.65, 0.0, -0.05)
	var extra: Array[Vector3] = [Vector3(0.1, 1.5, -0.1), Vector3(0.85, 0.8, 0.25), Vector3(-0.3, 1.8, -0.25), Vector3(0.5, 2.0, -0.3), Vector3(-0.55, 1.3, 0.0),
			Vector3(0.95, 1.4, -0.1), Vector3(0.2, 1.0, 0.2), Vector3(-0.1, 2.1, -0.3)]
	_bush([
			[origin, Vector3(-0.4, 1.0, -0.1), 1.7, 0.09, 2],
			[origin + Vector3(-0.1, 0, 0.1), Vector3(0.15, 1.0, 0.0), 1.5, 0.07, 2],
			[origin + Vector3(0.1, 0, 0.0), Vector3(-1.0, 0.6, 0.0), 1.4, 0.06, 1]],
			extra, 0.17, 3, 11, 0.4)
	_ground_petals(26, 0.55, 1.4, Vector3(0.1, 0, 0.35), 0.8, 21, 0.17, Vector3(0, 1.6, 0.5))
	_drift(3, 33)


func _look_b() -> void:
	# The ring of low stones, each capped with snow, and the snow on the slab.
	for i in 14:
		var a := TAU * float(i) / 14.0
		var turn := Vector3(0, -rad_to_deg(a) + 90.0, 0)
		_box(Vector3(0.5, 0.26, 0.3), Vector3(cos(a) * 1.55, 0.13, sin(a) * 1.15 + 0.15), Ink.STONE, turn)
		_box(Vector3(0.44, 0.07, 0.24), Vector3(cos(a) * 1.55, 0.29, sin(a) * 1.15 + 0.15), Ink.SNOW, turn)
	_box(Vector3(1.5, 0.1, 0.5), Vector3(0, 0.65, 0), Ink.SNOW)
	# The trellis the bush is trained over: two posts and a lintel; the east arm carries the hook the Rose Bell will hang from.
	for sx in [-1.25, 1.25]:
		_box(Vector3(0.16, 2.6, 0.16), Vector3(sx, 1.3, -0.1), Ink.TIMBER)
	_box(Vector3(2.9, 0.16, 0.18), Vector3(0, 2.6, -0.1), Ink.TIMBER)
	_box(Vector3(0.14, 0.14, 1.0), Vector3(1.25, 2.45, 0.35), Ink.TIMBER)
	var extra: Array[Vector3] = [Vector3(-0.6, 1.5, -0.05), Vector3(0.6, 1.6, -0.05), Vector3(0.0, 2.2, -0.15), Vector3(-1.1, 2.3, -0.1), Vector3(1.0, 2.3, -0.1),
			Vector3(0.0, 1.2, 0.05), Vector3(-0.3, 1.9, -0.1), Vector3(0.35, 2.0, -0.1)]
	_bush([
			[Vector3(-0.3, 0, 0.0), Vector3(-0.45, 1.0, -0.1), 1.2, 0.1, 2],
			[Vector3(0.3, 0, 0.0), Vector3(0.45, 1.0, -0.1), 1.2, 0.1, 2],
			[Vector3(0.0, 0, -0.1), Vector3(0.0, 1.0, -0.2), 1.3, 0.09, 2],
			[Vector3(-1.15, 0, -0.1), Vector3(0.1, 1.0, 0.0), 1.4, 0.05, 1],
			[Vector3(1.15, 0, -0.1), Vector3(-0.1, 1.0, 0.0), 1.4, 0.05, 1]],
			extra, 0.19, 2, 41, 0.35)
	_ground_petals(64, 0.9, 2.2, Vector3(0, 0, 0.2), 0.85, 77, 0.22, Vector3(0, 1.6, 0.5))
	_drift(5, 52)


# --- the bush ---

# The limbs of `grows` ([from, direction, length, radius, depth]), a bloom on the tip of every `every`'th and one at each of `extra`, the same
# stream of the dice every time (seed `seed_value`).
func _bush(grows: Array, extra: Array[Vector3], bloom_radius: float, every: int, seed_value: int, bend: float) -> void:
	_rng.seed = seed_value
	var tips: Array[Vector3] = []
	for g: Array in grows:
		roots.append(g[0])
		_grow(g[0], g[1], g[2], g[3], g[4], tips, bend)
	var spots: Array[Vector3] = []
	for i in tips.size():
		if i % every == 0:
			spots.append(tips[i])
	for e in extra:
		spots.append(e)
	_rng.seed = seed_value + 1
	for s in spots:
		# a bloom: a ball with a smaller deeper heart on it (the heart on the side the camera sees)
		var radius := bloom_radius * _rng.randf_range(0.85, 1.2)
		if absf(s.x) > SLAB_HALF and s.y - radius < HEAD_CLEAR:
			continue  # (the dice are drawn all the same: the others stay where they were) over standing ground no bloom hangs lower than a head
		blooms.append(Vector4(s.x, s.y, s.z, radius))
		_ball(radius, 8, 4, s, Ink.ROSE, true)
	for b in blooms:
		_ball(bloom_radius * 0.45, 5, 2, Vector3(b.x, b.y, b.z) + Vector3(0, bloom_radius * 0.45, bloom_radius * 0.5), Ink.ROSE_DEEP, true, Vector3(b.x, b.y, b.z))


# A bare gnarled limb from `p` toward `dir`: three bending steps, branching from the second on; the tips it ends at are appended to `tips`.
func _grow(p: Vector3, dir: Vector3, length: float, r: float, depth: int, tips: Array[Vector3], bend: float, floor_y := 0.05) -> void:
	var steps := 3
	var cur := p
	var d := dir.normalized()
	for s in steps:
		var seg := length / steps
		d = (d + Vector3(_rng.randf_range(-bend, bend), _rng.randf_range(-0.05, 0.12), _rng.randf_range(-bend, bend))).normalized()
		var nxt := cur + d * seg
		if nxt.y < floor_y:
			nxt.y = floor_y
		var r1 := r * 0.72
		_limb(cur, nxt, r, r1)
		if depth > 0 and s >= 1 and _rng.randf() < 0.9:
			var side := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.2, 0.9), _rng.randf_range(-0.6, 0.6)).normalized()
			_grow(nxt, (d * 0.5 + side).normalized(), length * 0.7, r1 * 0.8, depth - 1, tips, bend * 1.1, floor_y)
		cur = nxt
		r = r1
	tips.append(cur)


# --- the pieces ---

# A piece: a primitive mesh moved by `at`, in `ink`. `moving`: it has weight in the wind; its phase is that of `phase_at` (a bloom moves in one
# phase) or, with none, of each vertex's own place (a limb, which must stay in one piece along its length).
func _piece(primitive: Mesh, at: Transform3D, ink: Ink, moving: bool, phase_at: Variant = null) -> void:
	_pieces.append({mesh = primitive, at = at, ink = ink, moving = moving, phase_at = phase_at})


func _box(size: Vector3, at: Vector3, ink: Ink, turn_deg := Vector3.ZERO) -> void:
	var box := BoxMesh.new()
	box.size = size
	_piece(box, Transform3D(Basis.from_euler(Vector3(deg_to_rad(turn_deg.x), deg_to_rad(turn_deg.y), deg_to_rad(turn_deg.z))), at), ink, false)


func _mound(at: Vector3, sx: float, sy: float, sz: float) -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	_piece(ball, Transform3D(Basis.from_scale(Vector3(sx, sy, sz)), at), Ink.SNOW, false)


func _ball(radius: float, segments: int, rings: int, at: Vector3, ink: Ink, moving: bool, phase_at: Variant = null) -> void:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = segments
	ball.rings = rings
	_piece(ball, Transform3D(Basis.IDENTITY, at), ink, moving, phase_at if phase_at != null else at)


# A tapered limb from `a` (radius r0) to `b` (radius r1).
func _limb(a: Vector3, b: Vector3, r0: float, r1: float) -> void:
	var d := b - a
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = r1
	cylinder.bottom_radius = r0
	cylinder.height = d.length()
	cylinder.radial_segments = 5
	cylinder.rings = 1
	_piece(cylinder, Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (a + b) * 0.5), Ink.BARK, true)


# Petals lying on the ground in a ring (flat, static), none within `keep_clear.z` of the flat place (keep_clear.x, keep_clear.y): where he stands up.
func _ground_petals(count: int, r_in: float, r_out: float, centre: Vector3, squash: float, seed_value: int, size: float, keep_clear: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var made := 0
	var tries := 0
	while made < count and tries < count * 20:
		tries += 1
		var a := rng.randf() * TAU
		var r := lerpf(r_in, r_out, sqrt(rng.randf()))
		var p := centre + Vector3(cos(a) * r, 0.03, sin(a) * r * squash)
		if Vector2(p.x - keep_clear.x, p.z - keep_clear.y).length() < keep_clear.z:
			continue
		var turn := rng.randf() * TAU
		var scale_by := rng.randf_range(0.75, 1.35)
		var quad := QuadMesh.new()
		quad.size = Vector2(size, size * 0.7)
		quad.orientation = PlaneMesh.FACE_Y
		_piece(quad, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * scale_by), p), Ink.PETAL_GROUND, false)
		made += 1


# `count` petals that come off the blooms now and then and drift off downwind: each a flat quad at the spot it starts from, which the shader moves
# (four seconds in a cycle of twelve to eighteen, so that one or two are in the air at a time), each at a different moment of its cycle.
func _drift(count: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		var b := blooms[rng.randi_range(0, blooms.size() - 1)]
		var cycle := rng.randf_range(DRIFT_CYCLE.x, DRIFT_CYCLE.y)
		var offset := rng.randf_range(0.0, cycle)
		petals.append({cycle = cycle, offset = offset})
		_pieces.append({drift = true, at = Vector3(b.x, b.y, b.z), cycle = cycle, offset = offset})


# --- the writing out ---

# The place-dependent phase in the shiver (0 to 1): a wave up and across the bush, so that a limb's neighbours are in nearly the same phase.
static func phase_of(p: Vector3) -> float:
	return fposmod(p.y * 0.31 + p.x * 0.17 + p.z * 0.23, 1.0)


func _write() -> void:
	# The crown: the highest vertex of what moves.
	crown = 0.1
	for piece in _pieces:
		if piece.get("moving", false):
			var primitive: Mesh = piece.mesh
			var arrays := primitive.surface_get_arrays(0)
			for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				crown = maxf(crown, ((piece.at as Transform3D) * v).y)
	var out_verts := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var out_uvs := PackedVector2Array()
	var out_colours := PackedColorArray()
	var out_custom := PackedFloat32Array()
	var out_indices := PackedInt32Array()
	for piece in _pieces:
		var base := out_verts.size()
		if piece.get("drift", false):
			var centre: Vector3 = piece.at
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var c: Vector2 = corner
				var p := centre + Vector3(c.x * DRIFT_HALF, c.y * DRIFT_HALF, 0.0)
				out_verts.append(p)
				out_normals.append(Vector3(0, 0, 1))
				out_uvs.append(Vector2(float(Ink.PETAL), 0.0))
				out_colours.append(Color(0.0, 0.0, 1.0, float(piece.cycle) / 20.0))
				out_custom.append_array([centre.x, centre.y, centre.z, float(piece.offset)])
				_note(p, 0.0, 0.0, 0.0, Ink.PETAL, true)
			out_indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
			continue
		var primitive: Mesh = piece.mesh
		var at: Transform3D = piece.at
		var arrays := primitive.surface_get_arrays(0)
		var source_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var normal_basis := at.basis.inverse().transposed()
		for i in source_verts.size():
			var p := at * source_verts[i]
			var weight := 0.0
			var phase := 0.0
			if piece.moving:
				weight = pow(clampf(p.y / crown, 0.0, 1.0), 2.0)
				phase = phase_of(piece.phase_at if piece.phase_at != null else p)
			out_verts.append(p)
			out_normals.append((normal_basis * source_normals[i]).normalized())
			out_uvs.append(Vector2(float(piece.ink), 0.0))
			out_colours.append(Color(weight, phase, 0.0, weight))
			out_custom.append_array([0.0, 0.0, 0.0, 0.0])
			_note(p, weight, weight, phase, piece.ink, false)
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			out_indices.append(base + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = out_normals
	arrays[Mesh.ARRAY_TEX_UV] = out_uvs
	arrays[Mesh.ARRAY_COLOR] = out_colours
	arrays[Mesh.ARRAY_CUSTOM0] = out_custom
	arrays[Mesh.ARRAY_INDEX] = out_indices
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	# The box the mesh stays in while it moves: the rest pose's, and room for the lean, the shiver and the petals' drift.
	var box := AABB(out_verts[0], Vector3.ZERO)
	for v in out_verts:
		box = box.expand(v)
	bounds = box.grow(RoseWind.LEAN + RoseWind.FLUTTER + 0.1)
	var downwind := RoseWind.DOWNWIND * (0.28 * DRIFT_CYCLE.y)
	bounds = bounds.expand(bounds.position + downwind + Vector3(0, -0.14 * DRIFT_CYCLE.y, 0)).expand(bounds.end + downwind)
	mesh.custom_aabb = bounds
	_pieces.clear()


func _note(p: Vector3, weight: float, flutter_weight: float, phase: float, ink: int, drifting: bool) -> void:
	verts.append(p)
	weights.append(weight)
	flutter_weights.append(flutter_weight)
	phases.append(phase)
	inks.append(ink)
	drifts.append(1 if drifting else 0)
