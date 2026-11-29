class_name ItemPickup
extends Interactable
## An item lying in the world (made by the run for each `ItemPlace` of the def whose flag is not set): a pale glint marks it, and a press
## takes it: it is his, the flag is set, the game is saved, the Hud says its name and shows its words, and the glint is gone on that
## frame (`StretchRun.take_item`). It takes no control.

const GLINT := preload("res://fx/interest_glint.tscn")
## How far above the item the glint hangs when the item has a look of its own.
const GLINT_OVER := 0.42

var place: ItemPlace
var glint: Node3D


func _ready() -> void:
	super._ready()
	if place != null:
		radius = place.radius
	var lift := place.height if place != null else 0.0
	var item := place.item if place != null else null
	if item != null and item.prop != null:
		var prop := item.prop.instantiate() as Node3D
		prop.name = "Prop"
		add_child(prop)
		prop.position.y = lift
	glint = GLINT.instantiate() as Node3D
	add_child(glint)
	# just over the item (the scene's own 0.6 m is for a glint over bare ground)
	glint.position = Vector3(0.0, lift + (GLINT_OVER if item != null and item.prop != null else 0.6), 0.0)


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
