class_name ItemPickup
extends Interactable
## An item lying in the world (made by the run for each `ItemPlace` of the def whose flag is not set): a pale glint marks it, and a press
## takes it: it is his, the flag is set, the game is saved, the Hud says its name and shows its words, and the glint is gone on that
## frame (`StretchRun.take_item`). It takes no control.

const GLINT := preload("res://fx/interest_glint.tscn")

var place: ItemPlace
var glint: Node3D


func _ready() -> void:
	super._ready()
	if place != null:
		radius = place.radius
	glint = GLINT.instantiate() as Node3D
	add_child(glint)


func prompt(_actor: Actor) -> String:
	var run := get_parent() as StretchRun
	if place == null or (run != null and run.flag(place.flag)):
		return ""
	return place.prompt


func interact(_actor: Actor) -> void:
	var run := get_parent() as StretchRun
	if run == null or place == null or run.flag(place.flag):
		return
	run.take_item(place)
	vanish()


## Takes it out of the world on this frame: the glint hidden and the pickup out of the interactables.
func vanish() -> void:
	remove_from_group(Interactable.GROUP)
	if is_instance_valid(glint):
		glint.visible = false
	visible = false
	queue_free()
