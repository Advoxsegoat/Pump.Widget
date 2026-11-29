class_name SquadDef
extends Resource
## A gank squad as data (kind `squads`; F3 systems Task 6): foes that spread round the player, with no limit on how many attack at once,
## and start their attacks one after another a beat apart (a chain). `Squad` plays it; an `EncounterDef` names it. The Hand's Pack is
## `data/squads/hands_pack.tres`.

@export var id: StringName
@export var title := ""
## How far round him the members are spread, degrees: the first and the last of n stand `flank_spread_deg` apart, the rest evenly between
## (three: 120 degrees each, a ring; two: opposite).
@export var flank_spread_deg := 240.0
## Frames between one member's attack and the next one's start in a chain, before and after the item that slows the squad.
@export var chain_gap_frames := 36
@export var slowed_gap_frames := 72
## The item that slows it, the world flag that keeps it slowed (saved, so for good), and the frames its members falter for when it is.
@export var weakness: StringName
@export var slowed_flag: StringName
@export var falter_frames := 90
## The nearest (metres) to the target a member may be sent to get round it where the circle is shut by a wall: 0 is off (a member goes
## round only through cells where a body stands at the ring's range, as before); the Hand's Pack has 1.4 (see Squad).
@export var pass_range := 0.0
## How near (metres, flat) a living member has to be to the player for the item to reach it.
@export var ring_radius := 16.0
## The ids of the notes that point at the weakness.
@export var hint_notes := PackedStringArray()
## The Hud line shown when the first ring slows it (a placeholder: the owner writes the real one).
@export var falter_line := "The Pack falters."
