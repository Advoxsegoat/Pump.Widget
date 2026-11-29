class_name ItemDef
extends Resource
## An item the player can carry, as data (kind `items`, `data/items/`; F3 systems Task 6). What it is called, what he reads when he takes it,
## and what pressing the item button does with it. The words are a placeholder until the owner writes them.

## What the item does when the item button is pressed with it held.
enum Use { NONE, RING_BELL }

@export var id: StringName
@export var title := ""
## What the player reads when he takes it (the Hud shows up to three lines).
@export var words := PackedStringArray()
## True until the owner's own words are in.
@export var placeholder := true
@export var use: Use = Use.NONE
## The sound cue played when it is used.
@export var cue: StringName = &""
## How it looks lying in the world (a small scene whose origin is the surface it lies on); null for none, only its glint.
@export var prop: PackedScene
