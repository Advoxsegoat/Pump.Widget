class_name Shrine
extends Interactable
## A rose shrine: a plinth with a glow on it (shrine.tscn). Pressing the button near it rests there: the run fills his bars, makes this
## the place he stands up at, and saves (`StretchRun.rest`), unless foes are near (then the shrine refuses: see `usable`). The shrine knows
## nothing of files or foes; it asks the run, its parent.

## The data: where it stands and how near he must be.
var def: ShrineDef


func _ready() -> void:
	super._ready()
	if def != null:
		radius = def.radius


## What the line says while foes are near (no key: the press does nothing, as a barred latch's does not).
const REFUSAL := "Not while foes are near"


func prompt(_actor: Actor) -> String:
	return REFUSAL if _refused() else "Rest"


## A rest is refused while an awake, living foe is near him (`StretchRun.rest_refused`): the line only says why not.
func usable(_actor: Actor) -> bool:
	return not _refused()


## The press. It is here, and not in `StretchRun.rest`, that foes near refuse it: the run's `rest` is also the death's way back and a test's
## set-up, which no foe refuses.
func interact(_actor: Actor) -> void:
	var run := get_parent() as StretchRun
	if run != null and def != null and not run.rest_refused():
		run.rest(def)


func _refused() -> bool:
	var run := get_parent() as StretchRun
	return run != null and run.rest_refused()
