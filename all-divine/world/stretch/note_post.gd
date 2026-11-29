class_name NotePost
extends Interactable
## A notice standing in the world (made by the run for each `NoteDef` of the def): a board against a wall (note_board.tscn) with a pale glint,
## and a press reads it: the Hud
## shows its lines (`StretchRun.read_note`). Reading is free: it never takes control, and it wakes nobody.

const GLINT := preload("res://fx/interest_glint.tscn")
const BOARD := preload("res://world/stretch/note_board.tscn")
## The glint hangs a little in front of the board at the height of its foot: low, so that it is never at the height of a head.
const GLINT_AT := Vector3(0.0, 0.0, 0.45)

var note: NoteDef


func _ready() -> void:
	super._ready()
	if note != null:
		radius = note.radius
	if note != null:
		rotation_degrees.y = note.facing_deg
	add_child(BOARD.instantiate())
	var glint := GLINT.instantiate() as Node3D
	add_child(glint)
	glint.position += GLINT_AT


func prompt(_actor: Actor) -> String:
	return note.prompt if note != null else ""


func interact(_actor: Actor) -> void:
	var run := get_parent() as StretchRun
	if run != null and note != null:
		run.read_note(note)
