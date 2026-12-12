class_name StretchQuiet
extends RefCounted
## A stretch with nobody standing in it, for the tests that measure the picture (colours, outlines, cues, tones, the bodies they lay
## themselves): the encounters' foes are in the world as a player meets it, and a measurement of a place or of a body laid on it must
## not have a street pair in the shot. `empty` takes the foes standing now away and gives the run a def with no encounters, so
## streaming stands nobody in again. (The def is a copy: the registry's is not touched.)


static func empty(main: Main) -> void:
	var run := main.stretch
	if run == null or run.encounters == null:
		return
	run.encounters.reset_all()
	var quiet := run.def.duplicate() as StretchDef
	quiet.encounters = [] as Array[EncounterDef]
	run.def = quiet


## The stretch with the encounters `ids` in it and no other: for a test of their own going in and out (the others would be in the way
## of a walk past them). Whatever stands now is taken away, and the next streaming stands them in again if he is near. (The def is a copy.)
static func keep(main: Main, ids: Array[StringName]) -> void:
	var run := main.stretch
	if run == null or run.encounters == null:
		return
	run.encounters.reset_all()
	var kept := run.def.duplicate() as StretchDef
	var list: Array[EncounterDef] = []
	for enc in run.def.encounters:
		if ids.has(enc.id):
			list.append(enc)
	kept.encounters = list
	run.def = kept


## `keep` with one.
static func only(main: Main, id: StringName) -> void:
	keep(main, [id] as Array[StringName])
