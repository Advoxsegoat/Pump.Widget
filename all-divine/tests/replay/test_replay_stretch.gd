extends TestCase
## A session in the stretch is recorded and replayed as the yard's fight is: the recorder and the replayer take the run's own hash
## (StretchRun.state_hash) where the yard gives theirs, so a recording made in the stretch replays "as recorded"; and a recording
## and a replay are of a new game, which never reads or writes the player's save.

const MAIN := "res://main/main.tscn"
const DIR := "user://save_test/replay"
const FILE := "user://stretch_recording.tres"
const SETTINGS_PATH := "user://settings_test.cfg"

var _was_scripted := false


func before_each() -> void:
	Settings.path = SETTINGS_PATH
	_was_scripted = Settings.scripted_run
	_clean()


func after_each() -> void:
	InputFeed.release()
	Settings.scripted_run = _was_scripted
	Game.reset()
	Settings.reset_all()
	Settings.path = "user://settings.cfg"
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(FILE)
	_clean()
	await frames(1)


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(name))
	DirAccess.remove_absolute(DIR)


func _main() -> Main:
	Game.reset()
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "new"
	return track(main) as Main


func _bytes() -> Dictionary:
	var out := {}
	if not DirAccess.dir_exists_absolute(DIR):
		return out
	for name in DirAccess.get_files_at(DIR):
		out[name] = FileAccess.get_file_as_bytes(DIR.path_join(name))
	return out


# The hands: stand, walk toward the first shrine's plinth, press interact (a rest, if he is in reach), walk on.
func _hands() -> Array:
	return [{"frames": 10}, {"frames": 20, "move": Vector2(0, -1)}, {"frames": 1, "press": [&"interact"]}, {"frames": 20},
			{"frames": 60, "move": Vector2(1, 0.4)}, {"frames": 1, "press": [&"interact"]}, {"frames": 60, "move": Vector2(0, 1)}, {"frames": 30}]


func test_a_stretch_session_replays_as_recorded_and_leaves_the_players_save_alone() -> void:
	var store := SaveStore.new(DIR)
	var saved := SaveData.new_game()
	saved.petals = 9
	saved.rest_shrine = &"rose_b"
	assert_eq(store.write(saved), OK)
	assert_eq(store.write(saved), OK)  # a second write: the folder holds the file and its backup
	var before := _bytes()
	var recorded := _main()
	recorded.start_recording(FILE)
	var hands := track(ScriptedHands.new(_hands()))
	await frames(260)
	hands.queue_free()
	assert_eq(recorded.save_recording(), OK)
	var rested := recorded.stretch.flag(&"shrine:rose_a") or recorded.stretch.flag(&"shrine:rose_b")
	assert_true(rested, "(the session rested at a shrine, so the hash holds a deed)")
	var rec := ResourceLoader.load(FILE, "", ResourceLoader.CACHE_MODE_IGNORE) as InputRecording
	assert_true(rec != null, "the recording was saved")
	recorded.queue_free()  # (a game that ends saves its recording again, there no longer is a hash to give it: this one is kept)
	await frames(3)
	InputFeed.release()
	ResourceSaver.save(rec, FILE)
	assert_eq(rec.region, "res://world/bilibara/bilibara.tscn", "it is of the stretch")
	assert_eq(Main.replay_refusal(FILE), "", "and a replay of it is not refused")
	var played := _main()
	var result := {done = false, diverged = false}
	played.start_replay(rec)
	played._replayer.finished.connect(func() -> void: result["done"] = true)
	played._replayer.diverged.connect(func(_at: int, _recorded: int, _got: int) -> void: result["diverged"] = true)
	while not result["done"] and not result["diverged"]:
		await frames(1)
	assert_false(result["diverged"], "the replay did not diverge")
	assert_true(result["done"], "it finished")
	assert_true(Main.end_is_compared(rec), "with a hash at its end to agree with: 'as recorded'")
	assert_eq(_bytes(), before, "the player's save is byte for byte as it was")


func test_a_recording_made_in_the_stretch_is_refused_without_its_hash() -> void:
	var main := _main()
	main.start_recording(FILE)
	await frames(20)
	assert_eq(main.save_recording(), OK)
	var rec := ResourceLoader.load(FILE, "", ResourceLoader.CACHE_MODE_IGNORE) as InputRecording
	assert_true(rec.hashes.has(rec.frames.size()), "the stretch recording has its hash at the end")
	rec.hashes.clear()
	ResourceSaver.save(rec, FILE)
	assert_true(Main.replay_refusal(FILE).contains("hash"), "emptied of its hashes it is refused: %s" % Main.replay_refusal(FILE))


# --- Task 6: the Bell ---

## Does things to the world at counted physics frames, the same way in a recording and in its replay (a teleport is not a button: neither
## a recorder nor a replayer holds it, so the test makes it at the same frame of both).
class Stager extends Node:
	var main: Main
	var steps: Array = []  # [frame, Callable]
	var _n := 0

	func _physics_process(_delta: float) -> void:
		_n += 1
		for step: Array in steps:
			if step[0] == _n:
				(step[1] as Callable).call()


## Writes down the frames the ring was taken on and whether he was in a move of his own then (the ring is taken in the middle of a move,
## and a recorded one replays as recorded).
class RingWatch extends Node:
	var main: Main
	var rings: Array = []  # [play frame, the id of the move he was in]
	var _free_at := 0

	func _init() -> void:
		process_physics_priority = 20

	func _physics_process(_delta: float) -> void:
		var at: int = main.stretch._ring_free_at
		if at != _free_at:
			_free_at = at
			var move := main.player.runner.current
			rings.append([Game.play_frames, move.id if move != null else &""])


func _stage(main: Main) -> Stager:
	var stager := Stager.new()
	stager.main = main
	var pack_at := Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-11.0, 0, -22.5))
	var bell_place := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).items[0] as ItemPlace  # the def's place: it may move
	var bell_at := Transform3D(Basis(Vector3.UP, PI), bell_place.at + Vector3(0.0, 0.0, 1.1))
	stager.steps = [
		[240, func() -> void: main.player.place(bell_at)],
		[300, func() -> void: main.player.place(pack_at)],
	]
	return stager


# The hands of the session: fight the Pack with palms, take the Bell, come back to the Pack and ring it in the middle of a palm.
func _bell_hands() -> Array:
	return [
		{"frames": 100}, {"frames": 1, "press": [&"palm"]}, {"frames": 29}, {"frames": 1, "press": [&"palm"]}, {"frames": 29},
		{"frames": 1, "press": [&"palm"]}, {"frames": 79},
		{"frames": 35}, {"frames": 1, "press": [&"interact"]},
		{"frames": 24},
		{"frames": 260},
		{"frames": 1, "press": [&"palm"]}, {"frames": 6}, {"frames": 1, "press": [&"item"]},  # the ring in the middle of a palm
		{"frames": 30}, {"frames": 1, "press": [&"palm"]}, {"frames": 40}, {"frames": 1, "press": [&"palm"]}, {"frames": 150},
	]


func _bell_main() -> Main:
	var main := _main()
	await frames(3)
	StretchQuiet.only(main, &"hands_pack")
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-11.0, 0, -22.5)))
	main.camera_rig.snap_now()
	await frames(2)
	return main


func test_a_session_that_fights_the_pack_takes_the_bell_and_rings_it_replays_as_recorded() -> void:
	var store := SaveStore.new(DIR)
	var saved := SaveData.new_game()
	saved.petals = 3
	assert_eq(store.write(saved), OK)
	assert_eq(store.write(saved), OK)
	var before := _bytes()
	StretchRun.start_seed(1)
	var recorded := await _bell_main()
	recorded.start_recording(FILE)
	var stager := _stage(recorded)
	recorded.add_child(stager)
	var watch := RingWatch.new()
	watch.main = recorded
	recorded.add_child(watch)
	var hands := track(ScriptedHands.new(_bell_hands()))
	await frames(800)
	hands.queue_free()
	assert_eq(recorded.save_recording(), OK)
	assert_true(recorded.stretch.data.has_item(&"rose_bell"), "(the session took the Bell)")
	assert_true(recorded.stretch.flag(&"pack_slowed"), "(and rang it with the Pack awake and near: it slowed the Pack)")
	assert_eq(watch.rings.size(), 1, "(one ring)")
	assert_true(watch.rings.size() == 1 and watch.rings[0][1] != &"" and not str(watch.rings[0][1]).begins_with("flinch") and not str(watch.rings[0][1]).begins_with("stagger"), "(in the middle of a move of his own: %s)" % [watch.rings])
	var rec := ResourceLoader.load(FILE, "", ResourceLoader.CACHE_MODE_IGNORE) as InputRecording
	assert_true(rec != null, "the recording was saved")
	recorded.queue_free()
	await frames(3)
	InputFeed.release()
	ResourceSaver.save(rec, FILE)
	assert_eq(Main.replay_refusal(FILE), "", "and a replay of it is not refused")
	StretchRun.start_seed(1)
	var played := await _bell_main()
	played.add_child(_stage(played))
	var result := {done = false, diverged = false}
	played.start_replay(rec)
	played._replayer.finished.connect(func() -> void: result["done"] = true)
	played._replayer.diverged.connect(func(_at: int, _recorded: int, _got: int) -> void: result["diverged"] = true)
	while not result["done"] and not result["diverged"]:
		await frames(1)
	assert_false(result["diverged"], "the replay did not diverge")
	assert_true(result["done"], "it finished")
	assert_true(played.stretch.has_method("flag") and played.stretch.flag(&"pack_slowed"), "the replay slowed the Pack too")
	assert_true(Main.end_is_compared(rec), "with a hash at its end to agree with: 'as recorded'")
	assert_eq(_bytes(), before, "the player's save is byte for byte as it was")


# --- the shrine's refusal ---

# What the session does to the world at counted physics frames, as the Bell's does: an awake foe (a brain that does nothing) is put 6 m from him
# at the first shrine (frame 5), what the shrine did with the first press is written down (frame 100), the foe is taken away (frame 135), and
# what it did with the second (frame 200).
func _refusal_stage(main: Main, seen: Array) -> Stager:
	var stager := Stager.new()
	stager.main = main
	stager.steps = [
		[5, func() -> void:
			var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
			foe.name = "Near"
			foe.def = load("res://data/actors/knuckle_1.tres") as ActorDef
			foe.set_brain(Brain.new())
			main.region.add_child(foe)
			foe.place(Transform3D(Basis(), main.player.global_position + Vector3(6.0, 0.0, 0.0)))],
		[100, func() -> void: seen.append(main.stretch.flag(&"shrine:rose_a"))],
		[135, func() -> void: main.region.get_node("Near").queue_free()],
		[200, func() -> void: seen.append(main.stretch.flag(&"shrine:rose_a"))],
	]
	return stager


# Stand; press interact (refused: a foe is 6 m off); wait for the foe to be taken away; press again (the rest).
func _refusal_hands() -> Array:
	return [{"frames": 20}, {"frames": 1, "press": [&"interact"]}, {"frames": 130}, {"frames": 1, "press": [&"interact"]}, {"frames": 80}]


func test_a_session_with_a_refused_press_and_then_a_rest_replays_as_recorded() -> void:
	var store := SaveStore.new(DIR)
	var saved := SaveData.new_game()
	saved.petals = 4
	assert_eq(store.write(saved), OK)
	assert_eq(store.write(saved), OK)
	var before := _bytes()
	var seen: Array = []
	var recorded := _main()
	await frames(3)
	recorded.start_recording(FILE)
	recorded.add_child(_refusal_stage(recorded, seen))
	var hands := track(ScriptedHands.new(_refusal_hands()))
	await frames(260)
	hands.queue_free()
	assert_eq(recorded.save_recording(), OK)
	assert_eq(seen, [false, true], "(the first press, with the foe 6 m off, was refused; the second, with it gone, rested)")
	var rec := ResourceLoader.load(FILE, "", ResourceLoader.CACHE_MODE_IGNORE) as InputRecording
	assert_true(rec != null, "the recording was saved")
	recorded.queue_free()
	await frames(3)
	InputFeed.release()
	ResourceSaver.save(rec, FILE)
	assert_eq(Main.replay_refusal(FILE), "", "and a replay of it is not refused")
	var seen_again: Array = []
	var played := _main()
	await frames(3)
	played.add_child(_refusal_stage(played, seen_again))
	var result := {done = false, diverged = false}
	played.start_replay(rec)
	played._replayer.finished.connect(func() -> void: result["done"] = true)
	played._replayer.diverged.connect(func(_at: int, _recorded: int, _got: int) -> void: result["diverged"] = true)
	while not result["done"] and not result["diverged"]:
		await frames(1)
	assert_false(result["diverged"], "the replay did not diverge")
	assert_true(result["done"], "it finished")
	assert_eq(seen_again, [false, true], "the replay refused the first press and rested at the second")
	assert_true(Main.end_is_compared(rec), "with a hash at its end to agree with: 'as recorded'")
	assert_eq(_bytes(), before, "the player's save is byte for byte as it was")
