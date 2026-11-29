class_name BellProp
extends Node3D
## The Rose Bell as it lies on a surface (its origin is the surface): a rose-gold bell (a tapered body and a rim, one mesh) and a darker handle
## (a second): two draw calls. About 0.22 m high. Simple shapes, no figure, no face.

const GOLD := preload("res://world/stretch/bell_gold.tres")
const HANDLE := preload("res://world/stretch/bell_handle.tres")


func _ready() -> void:
	var bell: Array = [
		PropMesh.cylinder(0.05, 0.115, 0.17, Vector3(0.0, 0.115, 0.0)),
		PropMesh.cylinder(0.125, 0.125, 0.03, Vector3(0.0, 0.015, 0.0)),
	]
	add_child(PropMesh.instance("Body", PropMesh.merged(bell), GOLD))
	add_child(PropMesh.instance("Handle", PropMesh.merged([PropMesh.box(Vector3(0.05, 0.06, 0.05), Vector3(0.0, 0.22, 0.0))]), HANDLE))
