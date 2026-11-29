class_name NoteDef
extends Resource
## A notice standing in the world, as data (kind `stretch`; F3 systems Task 6): where, what it says, how near he must be to read it. The
## words are a placeholder until the owner writes them.

@export var id: StringName
## Where the board stands: on the floor against a wall (its back is here). `facing_deg` is the way it faces, 0 south (+z, to the camera).
@export var at := Vector3.ZERO
@export var facing_deg := 0.0
@export var lines := PackedStringArray()
@export var placeholder := true
@export var radius := 1.6
@export var prompt := "Read"
