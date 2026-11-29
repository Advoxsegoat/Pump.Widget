class_name NotePost
extends Interactable
## A notice standing in the world (made by the run for each `NoteDef` of the def): a pale glint marks it, and a press reads it: the Hud
## shows its lines (`StretchRun.read_note`). Reading is free: it never takes control, and it wakes nobody.

const GLINT := preload("res://fx/interest_glint.tscn")

var note: NoteDef


func _ready() -> void:
	super._ready()
	if note != null:
		radius = note.radius
	add_child(GLINT.instantiate())


func prompt(_actor: Actor) -> String:
	return note.prompt if note != null else ""


func interact(_actor: Actor) -> void:
	var run := get_parent() as StretchRun
	if run != null and note != null:
		run.read_note(note)
