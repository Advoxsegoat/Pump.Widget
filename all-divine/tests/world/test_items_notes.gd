extends TestCase
## The Rose Bell and the notice (F3 systems Task 6, Part 2): an item lying in the world that a press takes, a notice a press reads, the
## `item` press that rings the Bell, the Hud's lines (a line above the prompt, a note of up to three lines), and the glint that marks the
## Bell and the notice. The Pack's side of the ring is in test_pack.gd; the picture rules are tests/render/test_interest_glint.gd.
##
## Every test here is on the game's own scene with the town's foes taken away (StretchQuiet.empty): what these tests measure is not about
## them, and a foe that notices a test's body walks into the measurement.

const MAIN := "res://main/main.tscn"
const DIR := "user://save_test/items"
const SETTINGS_PATH := "user://settings_test.cfg"

# The places are the def's (a place that moves again needs no test edited): the Bell lies on a bench and the notice stands against a wall,
# so he reads and takes them from a point beside or in front: a metre or so south of the place.
func _bell() -> Vector3:
	return (Registry.fetch(&"stretch", &"bilibara") as StretchDef).items[0].at


func _bell_stand() -> Vector3:
	return _bell() + Vector3(0.0, 0.0, 1.1)


func _notice() -> Vector3:
	return (Registry.fetch(&"stretch", &"note_rack") as NoteDef).at


func _notice_stand() -> Vector3:
	return _notice() + Vector3(0.0, 0.0, 1.0)

var _main: Main


func before_each() -> void:
	Settings.path = SETTINGS_PATH
	_clean()


func after_each() -> void:
	InputFeed.release()
	Game.reset()
	Settings.reset_all()
	Settings.path = "user://settings.cfg"
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	_clean()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(name))
	DirAccess.remove_absolute(DIR)


# The game's scene with the stretch, no foe standing in it, writing to DIR ("continue": the saved game there, or a new one).
func _game(start: Vector3 = Vector3.ZERO, quiet := true) -> Main:
	Game.reset()
	Game.change(Game.State.PLAY)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "continue"
	track(main)
	await frames(3)
	if quiet:
		StretchQuiet.empty(main)
	main.player.place(Transform3D(Basis(Vector3.UP, PI), start))
	main.camera_rig.snap_now()
	await frames(3)
	_main = main
	return main


func _hud(main: Main) -> StretchHud:
	return main.hud.find_child("StretchHud", true, false) as StretchHud


func _press(action: StringName) -> void:
	InputFeed.apply({"pressed": PackedStringArray([action])})
	await frames(1)
	InputFeed.release()
	await frames(2)


func _pickups(main: Main) -> Array[Node]:
	return main.stretch.find_children("*", "ItemPickup", true, false)


func _glints(main: Main) -> Array[Node]:
	return main.stretch.find_children("*", "GPUParticles3D", true, false).filter(func(n: Node) -> bool: return n.name == &"InterestGlint")


func _the_bell() -> ItemDef:
	return Registry.fetch(&"items", &"rose_bell") as ItemDef


# --- the saved game's items ---

func test_the_saved_game_counts_items() -> void:
	var data := SaveData.new_game()
	assert_false(data.has_item(&"rose_bell"), "a new game holds nothing")
	data.add_item(&"rose_bell")
	assert_true(data.has_item(&"rose_bell"), "added, it is held")
	assert_eq(data.items, {&"rose_bell": 1}, "once")
	data.add_item(&"rose_bell", 2)
	assert_eq(data.items[&"rose_bell"], 3, "and a count adds")
	data.add_item(&"nothing", 0)
	data.add_item(&"", 1)
	assert_false(data.has_item(&"nothing") or data.has_item(&""), "none of nothing, and no nameless thing")
	var again := SaveData.from_dict(data.to_dict())
	assert_true(again.has_item(&"rose_bell"), "it round-trips the file's dictionary")


# --- the Bell's pickup ---

func test_the_bell_is_taken_once_and_the_save_keeps_it() -> void:
	var main := await _game(_bell_stand())
	var run := main.stretch
	var hud := _hud(main)
	var changed := []
	run.world_changed.connect(func(flag: StringName) -> void: changed.append(flag))
	assert_eq(_pickups(main).size(), 1, "the Bell lies in the world")
	assert_eq(_glints(main).size(), 2, "and wears a glint (the notice wears the other)")
	assert_eq(run.interactor.prompt_line(), "%s  Take" % ControlsList.shown(&"interact", false), "the prompt is Take")
	assert_false(run.data.has_item(&"rose_bell"), "(he holds nothing yet)")
	await _press(&"interact")
	assert_eq(run.data.items, {&"rose_bell": 1}, "one press: the item is his")
	assert_true(run.flag(&"taken:rose_bell"), "the flag is set")
	assert_eq(changed, [&"taken:rose_bell"], "the world changed once")
	assert_eq(hud.line_text(), "Rose Bell", "the Hud's line is its name")
	assert_eq(hud.note_lines(), _the_bell().words, "and its words are shown")
	assert_eq(_pickups(main).size(), 0, "the pickup is gone that frame")
	var glints := _glints(main).filter(func(n: Node) -> bool: return (n as Node3D).is_visible_in_tree() and (n as Node3D).global_position.distance_to(_bell()) < 5.0)
	assert_eq(glints.size(), 0, "and so is its glint, on that frame (the notice's is where it was)")
	var saved := SaveStore.new(DIR).read()
	assert_true(saved.has_item(&"rose_bell") and saved.memory.has(&"taken:rose_bell"), "the file has the Bell and the flag (saved on that press)")
	await _press(&"interact")
	assert_eq(run.data.items, {&"rose_bell": 1}, "a second press adds nothing")
	assert_eq(changed.size(), 1, "and changes nothing")
	# a rest and a death: the pickup is not there again
	run.rest(run.def.shrines[1])
	await frames(5)
	assert_eq(_pickups(main).size(), 0, "after a rest it is not there again")
	main.player.die()
	await frames(60 * 3 + 120)
	assert_eq(_pickups(main).size(), 0, "nor after a death and the stand-up")
	assert_true(run.data.has_item(&"rose_bell"), "and he still holds it")
	main.queue_free()
	await frames(3)
	var again := await _game()
	assert_true(again.stretch.data.has_item(&"rose_bell"), "a run started on the saved file has the Bell")
	assert_eq(_pickups(again).size(), 0, "and the Bell does not lie there again")


func test_a_press_with_a_foe_on_him_takes_the_bell_all_the_same() -> void:
	var main := await _game(_bell_stand())
	var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	foe.def = load("res://data/actors/knuckle_1.tres") as ActorDef
	foe.set_brain(Brain.new())
	main.region.add_child(foe)
	foe.place(Transform3D(Basis(), _bell_stand() + Vector3(-1.0, 0.0, 0.7)))
	await frames(3)
	await _press(&"interact")
	assert_true(main.stretch.data.has_item(&"rose_bell"), "nothing is refused with a foe near")


# --- the notice ---

func test_the_notice_shows_its_lines_and_goes_when_he_walks_away() -> void:
	var main := await _game(_notice_stand())
	var hud := _hud(main)
	var note := Registry.fetch(&"stretch", &"note_rack") as NoteDef
	assert_true(note != null and note.lines.size() == 3, "the notice has three lines")
	assert_eq(main.stretch.interactor.prompt_line(), "%s  Read" % ControlsList.shown(&"interact", false), "the prompt is Read")
	assert_eq(hud.note_lines(), PackedStringArray(), "nothing shown before the press")
	await _press(&"interact")
	assert_eq(hud.note_lines(), note.lines, "a press shows the three lines")
	await frames(30)
	assert_eq(hud.note_lines(), note.lines, "and they stay while he stands there")
	main.player.place(Transform3D(Basis(), _notice_stand() + Vector3(0.0, 0.0, 2.9)))
	await frames(1)
	assert_eq(hud.note_lines(), note.lines, "2.9 m from where he read: still there")
	main.player.place(Transform3D(Basis(), _notice_stand() + Vector3(0.0, 0.0, 3.1)))
	await frames(1)
	assert_eq(hud.note_lines(), PackedStringArray(), "3.1 m from where he read: gone, on the next frame")


func test_the_notice_goes_after_six_seconds_and_reading_again_starts_them_again() -> void:
	var main := await _game(_notice_stand())
	var hud := _hud(main)
	await _press(&"interact")
	await frames(300)
	assert_eq(hud.note_lines().size(), 3, "five seconds on, it is there")
	await _press(&"interact")
	await frames(300)
	assert_eq(hud.note_lines().size(), 3, "read again, it is there five seconds after that")
	await frames(70)
	assert_eq(hud.note_lines(), PackedStringArray(), "and gone six seconds after the last reading")


func test_a_pause_stands_the_lines_still() -> void:
	var main := await _game(_notice_stand())
	var hud := _hud(main)
	await _press(&"interact")
	hud.line("A line")
	Game.change(Game.State.PAUSE)
	await frames(600)
	Game.change(Game.State.PLAY)
	assert_eq(hud.note_lines().size(), 3, "a pause is not six seconds")
	assert_eq(hud.line_text(), "A line", "nor 120 frames")


func test_a_line_is_shown_for_120_play_frames() -> void:
	var main := await _game()
	var hud := _hud(main)
	assert_eq(hud.line_text(), "", "none at first")
	hud.line("The Pack falters.")
	assert_eq(hud.line_text(), "The Pack falters.", "said")
	await frames(110)
	assert_eq(hud.line_text(), "The Pack falters.", "still there before 120 frames")
	await frames(15)
	assert_eq(hud.line_text(), "", "gone after")


func test_a_note_shows_three_lines_at_most() -> void:
	var main := await _game()
	var hud := _hud(main)
	hud.show_note(PackedStringArray(["one", "two", "three", "four"]))
	assert_eq(hud.note_lines(), PackedStringArray(["one", "two", "three"]), "the fourth is not shown")


# --- pressing item ---

func test_pressing_item_with_nothing_held_does_nothing() -> void:
	var main := await _game(Vector3(0.0, 0.0, 0.0))
	var hud := _hud(main)
	assert_true(main.stretch.data.items.is_empty(), "(he holds nothing)")
	await _press(&"item")
	assert_false(Sfx.last_played().has(&"rose_bell"), "no cue")
	assert_eq(get_tree().get_nodes_in_group(GroundWave.GROUP).size(), 0, "no ring on the ground")
	assert_eq(hud.line_text(), "", "no line")
	assert_true(main.stretch.data.memory.names().is_empty(), "no flag")
	assert_eq(main.player.runner.current, null, "and no move: it never takes control")


func _game_with_bell(start: Vector3, quiet := true) -> Main:
	var data := SaveData.new_game()
	data.add_item(&"rose_bell")
	data.memory.set_flag(&"taken:rose_bell")
	assert_eq(SaveStore.new(DIR).write(data), OK, "(the saved game holds the Bell)")
	return await _game(start, quiet)


func test_the_rings_colour_is_the_golds_and_not_the_roses() -> void:
	var main := await _game_with_bell(Vector3(0.0, 0.0, 0.0))
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	await frames(3)
	InputFeed.release()
	var rings := get_tree().get_nodes_in_group(GroundWave.GROUP)
	assert_eq(rings.size(), 1, "a ring spreads on the ground")
	if rings.size() == 1:
		var colour := ((rings[0] as GroundWave).get_node("Mesh") as MeshInstance3D).material_override.get_shader_parameter(&"ring_color") as Color
		assert_eq(colour.to_html(false), Hud.GOLD.to_html(false), "the ring is the HUD's pale gold")
		assert_true(colour.to_html(false) != Hud.ROSE.to_html(false), "and not the rose of the bars")
		var edge := ((rings[0] as GroundWave).get_node("Mesh") as MeshInstance3D).material_override.get_shader_parameter(&"edge") as float
		assert_near(edge, StretchRun.RING_EDGE, 0.0001, "with the wider dark edge that lets pale gold read on pale ground")
	assert_eq(main.stretch.RING_COLOUR.to_html(false), Hud.GOLD.to_html(false), "(the run's constant says so)")


func test_a_ring_is_seen_and_heard_and_the_control_is_back_that_frame() -> void:
	var main := await _game_with_bell(Vector3(0.0, 0.0, 0.0))
	var player := main.player
	assert_true(main.stretch.data.has_item(&"rose_bell"), "(he holds the Bell)")
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var rung := -1
	for i in 4:
		await frames(1)
		if Sfx.last_played().has(&"rose_bell"):
			rung = i
			break
	assert_true(rung >= 0, "the cue plays on the press (frame %d after it)" % rung)
	InputFeed.release()
	var rings := get_tree().get_nodes_in_group(GroundWave.GROUP)
	assert_eq(rings.size(), 1, "a ring spreads on the ground")
	if rings.size() == 1:
		var ring := rings[0] as GroundWave
		assert_true(ring.max_radius >= 4.0, "wide enough to be seen (%.1f m)" % ring.max_radius)
		assert_vec_near(Vector3(ring.global_position.x, 0.0, ring.global_position.z), Vector3(player.global_position.x, 0.0, player.global_position.z), 0.05, "from his feet")
	assert_eq(player.runner.current, null, "the ring takes no clip")
	assert_eq(player.frozen, 0, "and holds him no frame")
	# the control is back on the frame: a palm pressed on the next frame starts its move at once
	InputFeed.apply({"pressed": PackedStringArray([&"palm"])})
	var began := -1
	for i in 4:
		await frames(1)
		if player.runner.current != null:
			began = i
			break
	InputFeed.release()
	assert_true(began >= 0 and began <= 2, "a palm pressed the frame after the ring starts at once (frame %d)" % began)


func test_a_ring_with_a_foe_on_him_works_the_same() -> void:
	var main := await _game_with_bell(Vector3(0.0, 0.0, 0.0))
	var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	foe.def = load("res://data/actors/knuckle_1.tres") as ActorDef
	main.region.add_child(foe)
	foe.place(Transform3D(Basis(), Vector3(1.0, 0.0, 1.5)))
	await frames(10)
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var rung := false
	for i in 4:
		await frames(1)
		rung = rung or Sfx.last_played().has(&"rose_bell")
	InputFeed.release()
	assert_true(rung, "nothing is refused with a foe on him")


func test_the_first_ring_shows_the_hud_line_and_a_later_one_does_not() -> void:
	var main := await _game_with_bell(Vector3(-11.0, 0.0, -22.5), false)
	StretchQuiet.only(main, &"hands_pack")
	main.player.set_brain(Brain.new())
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(270.0)), Vector3(-11.0, 0.0, -22.5)))
	var hud := _hud(main)
	var pack := main.stretch.encounters.foes(&"hands_pack")
	for i in 120:
		await frames(1)
		pack = main.stretch.encounters.foes(&"hands_pack")
		if pack.size() == 3:
			break
	assert_eq(pack.size(), 3, "(the Pack stood in)")
	for m in pack:
		(m.brain as EnemyBrain).engage_now()
	await frames(20)
	assert_eq(hud.line_text(), "", "(no line yet)")
	await _press(&"item")
	assert_eq(hud.line_text(), "The Pack falters.", "the first ring shows the line")
	await frames(130)
	assert_eq(hud.line_text(), "", "(it goes after 120 frames)")
	await _press(&"item")
	assert_eq(hud.line_text(), "", "a later ring shows no line")


func test_a_man_reading_the_notice_wakes_nobody() -> void:
	# The real town: every encounter at its post (no StretchQuiet). He stands at the notice for 300 frames.
	Game.reset()
	Game.change(Game.State.PLAY)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = DIR
	main.stretch_start = "new"
	track(main)
	await frames(3)
	main.player.place(Transform3D(Basis(Vector3.UP, PI), _notice_stand()))
	main.camera_rig.snap_now()
	await frames(5)
	var standing := 0
	var woke := []
	for f in 300:
		await frames(1)
		for node in get_tree().get_nodes_in_group(Actor.GROUP):
			var foe := node as Actor
			if foe == null or foe == main.player or foe.def == null or foe.def.team == main.player.def.team:
				continue
			var brain := foe.brain as EnemyBrain
			if f == 0:
				standing += 1
			if brain != null and brain.mode != EnemyBrain.Mode.IDLE and not brain.asleep:
				woke.append("%s at frame %d (%s)" % [foe.name, f, brain.mode])
	assert_true(standing >= 1, "(foes stand in near him: %d)" % standing)
	await _press(&"interact")
	assert_eq(_hud(main).note_lines().size(), 3, "(he reads the notice)")
	assert_eq(woke, [], "no foe notices a man reading the notice")


# --- the places and the words ---

func test_the_bell_and_the_notice_are_standing_ground_and_the_bell_is_off_the_path() -> void:
	var main := await _game()
	var def := main.stretch.def
	assert_eq(def.items.size(), 1, "one item lies in the stretch")
	assert_eq(def.notes.size(), 1, "one notice stands in it")
	var place := def.items[0]
	assert_eq(place.item.id, &"rose_bell", "it is the Bell")
	assert_eq(place.flag, &"taken:rose_bell", "its flag")
	assert_true(StretchGround.stands(main.region, _bell_stand()), "a body stands beside the Bell (a metre south of the bench)")
	assert_true(not StretchGround.stands(main.region, place.at) and place.height > 0.5, "the Bell itself lies on the bench (%.2f m up)" % place.height)
	assert_true(absf(place.at.x - 27.5) >= 7.0, "7 m or more off the lane's centre line (x 27.5)")
	var near := INF
	for shrine in def.shrines:
		near = minf(near, Vector2(place.at.x - shrine.plinth.x, place.at.z - shrine.plinth.z).length())
	assert_true(near <= 5.0, "and within 5 m of a shrine's plinth (%.2f m)" % near)
	var note := def.notes[0]
	assert_true(StretchGround.stands(main.region, _notice_stand()), "a body stands in front of the notice, in the street")
	assert_true(Rect2(-35, -25.1, 60, 5.1).has_point(Vector2(note.at.x, note.at.z)), "and it is on the Rack Walk")
	assert_true(absf(note.at.x - 21.0) <= 2.0, "at its entrance (within 2 m of x 21)")


func test_every_line_a_player_reads_is_marked_a_placeholder() -> void:
	for id in Registry.ids(&"items"):
		var item := Registry.fetch(&"items", StringName(id)) as ItemDef
		assert_true(item.placeholder, "item %s is a placeholder (the owner's words come later)" % id)
		assert_false(item.words.is_empty(), "item %s has words" % id)
	var notes := 0
	for id in Registry.ids(&"stretch"):
		var note := Registry.fetch(&"stretch", StringName(id)) as NoteDef
		if note == null:
			continue
		notes += 1
		assert_true(note.placeholder, "note %s is a placeholder" % id)
		assert_false(note.lines.is_empty(), "note %s has lines" % id)
	assert_true(notes >= 1, "(a note was met: %d)" % notes)


func test_the_hint_chain_is_whole() -> void:
	var squad := Registry.fetch(&"squads", &"hands_pack") as SquadDef
	assert_false(squad.hint_notes.is_empty(), "the squad names a hint")
	for id in squad.hint_notes:
		var note := Registry.fetch(&"stretch", StringName(id)) as NoteDef
		assert_true(note != null, "the hint note %s exists" % id)
		assert_true(" ".join(note.lines).to_lower().contains("bell"), "and its lines mention the bell")
	var item := Registry.fetch(&"items", squad.weakness) as ItemDef
	assert_true(item != null and item.use == ItemDef.Use.RING_BELL, "the weakness is an item that rings")
	var stretch := Registry.fetch(&"stretch", &"bilibara") as StretchDef
	var placed := stretch.items.filter(func(p: ItemPlace) -> bool: return p.item == item)
	assert_eq(placed.size(), 1, "and the weakness has a place")
	var notes := stretch.notes.filter(func(n: NoteDef) -> bool: return squad.hint_notes.has(String(n.id)))
	assert_eq(notes.size(), 1, "and the hint stands in the world")
	assert_eq(item.cue, &"rose_bell", "the Bell's cue")
	assert_true(Registry.ids(&"sounds").has("rose_bell"), "is a sound the game has")
	# reachable with the gates open: the flood fill from shrine B's respawn reaches the Bell
	var reach := await _reach_from_shrine_b()
	assert_true(reach, "the Bell's place is reached by walking from the second shrine")


# The flood fill (0.5 m cells) from shrine B's respawn, with the gates as they stand, reaches the Bell.
func _reach_from_shrine_b() -> bool:
	var main := await _game()
	var start := main.stretch.def.shrines[1].respawn
	var seen := {}
	var queue: Array[Vector2i] = [Vector2i(roundi(start.x / 0.5), roundi(start.z / 0.5))]
	var goal := Vector2i(roundi(_bell_stand().x / 0.5), roundi(_bell_stand().z / 0.5))
	var space := main.region.get_world_3d().direct_space_state
	seen[queue[0]] = true
	var steps := 0
	while not queue.is_empty() and steps < 20000:
		steps += 1
		var cell: Vector2i = queue.pop_front()
		if cell == goal:
			return true
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next := cell + d
			if seen.has(next):
				continue
			var point := Vector2(next.x * 0.5, next.y * 0.5)
			if StretchGround.ground_under(space, point) and not StretchGround.blocked(space, point):
				seen[next] = true
				queue.append(next)
	return false


# --- the board and the bell on the bench (the fix round, F2) ---

func _post(main: Main) -> NotePost:
	return main.stretch.find_children("*", "NotePost", true, false)[0] as NotePost


func test_the_notice_is_a_board_against_the_north_wall_facing_the_camera() -> void:
	var main := await _game()
	var post := _post(main)
	var note := post.note
	assert_vec_near(post.global_position, note.at, 1e-3, "the post stands where the def says")
	var board := post.find_child("NoteBoard", true, false) as Node3D
	assert_true(board != null, "the post shows a board")
	assert_eq(post.find_children("*", "CollisionObject3D", true, false).size(), 0, "with no collider a body can catch on: it is against the wall, out of the way")
	# its parts: a sheet about 0.6 m wide and 0.8 m high, its middle about 1.3 m up, and at most three dark bars
	var sheet := board.find_child("Sheet", true, false) as MeshInstance3D
	assert_true(sheet != null, "(a sheet)")
	if sheet != null:
		var box := sheet.global_transform * sheet.get_aabb()
		assert_true(absf(box.size.x - 0.6) <= 0.1 and absf(box.size.y - 0.8) <= 0.1, "the sheet is about 0.6 x 0.8 m (%.2f x %.2f)" % [box.size.x, box.size.y])
		assert_true(absf(box.get_center().y - 1.3) <= 0.15, "its middle is about 1.3 m up (%.2f)" % box.get_center().y)
	assert_true(NoteBoard.BARS <= 3, "no more than three bars for lines (%d), and nothing that can be read" % NoteBoard.BARS)
	assert_true(board.find_children("*", "MeshInstance3D", true, false).size() <= 2, "the board is two meshes: two draw calls")
	# it faces south (+z, to the camera), and its back is within 0.3 m of the wall's face
	assert_true(Vector3(0.0, 0.0, 1.0).distance_to(post.global_transform.basis.z) < 1e-3, "it faces south")
	var space := main.region.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(note.at + Vector3(0.0, 1.3, 1.0), note.at + Vector3(0.0, 1.3, -2.0))
	var hit := space.intersect_ray(ray)
	assert_true(not hit.is_empty(), "(a wall stands north of the board)")
	if not hit.is_empty():
		var gap: float = note.at.z - hit.position.z  # the wall's face to the board's back
		assert_true(absf(gap) <= 0.3, "its back is within 0.3 m of the wall's face (%.2f m)" % gap)
	# the board sits on the Rack Walk's north side: the nearest house wall to x 21
	assert_true(note.at.z <= -24.0, "against the north wall of the Rack Walk (z %.2f)" % note.at.z)
	# and a press reaches it from the street's middle
	main.player.place(Transform3D(Basis(Vector3.UP, PI), Vector3(note.at.x, 0.0, -22.5)))
	await frames(2)
	assert_eq(main.stretch.interactor.prompt_line(), "%s  Read" % ControlsList.shown(&"interact", false), "a man walking the middle of the Rack Walk can read it")


func test_the_bell_is_a_small_bell_on_the_bench_with_its_glint_just_over_it() -> void:
	var main := await _game(_bell_stand())
	var pickup := _pickups(main)[0] as ItemPickup
	var place := pickup.place
	assert_true(place.item.prop != null, "the item's def names its look")
	var prop := pickup.find_child("Prop", true, false) as Node3D
	assert_true(prop != null, "and the pickup shows it")
	if prop == null:
		return
	# the bench's top is found from its collision shape: a ray down onto it
	var space := main.region.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(place.at + Vector3(0.0, 2.0, 0.0), place.at + Vector3(0.0, -0.2, 0.0))
	var hit := space.intersect_ray(ray)
	assert_true(not hit.is_empty(), "(a bench stands there)")
	if not hit.is_empty():
		assert_true(absf(prop.global_position.y - hit.position.y) <= 0.02, "the bell lies on the bench's top (%.3f against %.3f)" % [prop.global_position.y, hit.position.y])
	var height := 0.0
	var low := 9.0
	for mesh: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		var box := mesh.global_transform * mesh.get_aabb()
		height = maxf(height, box.end.y)
		low = minf(low, box.position.y)
	assert_true(absf((height - low) - 0.22) <= 0.04, "a bell about 0.22 m high (%.2f)" % (height - low))
	assert_true(pickup.glint.global_position.y - height <= 0.4 and pickup.glint.global_position.y >= height, "the glint is just over the bell (%.2f m over its top)" % (pickup.glint.global_position.y - height))
	assert_true(pickup.glint.global_position.y < 1.0, "far under a head's height (%.2f m up)" % pickup.glint.global_position.y)
	await _press(&"interact")
	assert_true(main.stretch.find_child("Prop", true, false) == null or not (main.stretch.find_child("Prop", true, false) as Node3D).is_visible_in_tree(), "taken: the bell is gone on that frame")

