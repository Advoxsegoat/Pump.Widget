class_name ItemPlace
extends Resource
## An item lying in the world, as data (F3 systems Task 6): which, where, the world flag that says it was taken (`taken:<id>`: kept in the
## saved game, so it does not lie there again), how near he must be and what the press is called.

@export var item: ItemDef
## Where a body stands to take it (the ground under it); `height` is how far above the ground the item lies (a bench top).
@export var at := Vector3.ZERO
@export var height := 0.0
@export var flag: StringName = &""
@export var radius := 1.5
@export var prompt := "Take"
