class_name PropMesh
extends RefCounted
## Small props of simple shapes, each kept to as few draw calls as it has materials: the pieces that share a material are one mesh
## (the stretch's draw budget is counted in the views of tests/render/test_bilibara_view.gd).


## One mesh of the primitive meshes in `pieces` ([Mesh, Transform3D] pairs), a single surface.
static func merged(pieces: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece: Array in pieces:
		tool.append_from(piece[0] as Mesh, 0, piece[1] as Transform3D)
	return tool.commit()


## A box of `size` centred at `at`.
static func box(size: Vector3, at: Vector3) -> Array:
	var mesh := BoxMesh.new()
	mesh.size = size
	return [mesh, Transform3D(Basis.IDENTITY, at)]


## A (tapered) cylinder `height` high, its middle at `at`.
static func cylinder(top: float, bottom: float, height: float, at: Vector3) -> Array:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	return [mesh, Transform3D(Basis.IDENTITY, at)]


## A mesh instance named `node_name` showing `mesh` with `material`.
static func instance(node_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	return node
