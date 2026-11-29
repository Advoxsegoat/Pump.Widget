class_name TestEncounterWalker
extends Brain
## A brain that pushes the stick toward each point in turn, then stands (the walks of the encounter tests).

var points: Array[Vector3] = []
var at := 0


func think(actor: Actor, _delta: float) -> Intent:
	var intent := Intent.new()
	while at < points.size():
		var flat := Vector2(points[at].x - actor.global_position.x, points[at].z - actor.global_position.z)
		if flat.length() < 0.9:
			at += 1
			continue
		intent.move = flat.normalized()
		break
	return intent


func done() -> bool:
	return at >= points.size()
