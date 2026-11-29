class_name NoteBoard
extends Node3D
## A notice board standing against a wall, facing +z (south, to the camera): its back is the z = 0 plane. A pale sheet on a slate backing
## with two short legs and BARS dark bars for lines: nothing that can be read, no figure, no face, no collider (it is against the wall).
## Two meshes, two draw calls: the frame (backing, legs, bars: slate) and the sheet (pale slate).

const BARS := 3
const SLATE := preload("res://world/materials/slate.tres")
const PALE := preload("res://world/materials/slate_pale.tres")


func _ready() -> void:
	var frame: Array = [
		PropMesh.box(Vector3(0.72, 0.94, 0.05), Vector3(0.0, 1.3, 0.025)),
		PropMesh.box(Vector3(0.07, 0.4, 0.05), Vector3(-0.24, 0.4, 0.025)),
		PropMesh.box(Vector3(0.07, 0.4, 0.05), Vector3(0.24, 0.4, 0.025)),
		PropMesh.box(Vector3(0.42, 0.06, 0.02), Vector3(-0.04, 1.52, 0.075)),
		PropMesh.box(Vector3(0.34, 0.06, 0.02), Vector3(-0.08, 1.32, 0.075)),
		PropMesh.box(Vector3(0.28, 0.06, 0.02), Vector3(-0.11, 1.12, 0.075)),
	]
	add_child(PropMesh.instance("Frame", PropMesh.merged(frame), SLATE))
	add_child(PropMesh.instance("Sheet", PropMesh.merged([PropMesh.box(Vector3(0.6, 0.8, 0.02), Vector3(0.0, 1.3, 0.06))]), PALE))
