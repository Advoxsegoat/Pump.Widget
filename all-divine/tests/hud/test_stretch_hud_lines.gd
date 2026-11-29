extends TestCase
## The stretch Hud's lines (hud/stretch_hud.gd; F3 systems Task 6, Part 2): `line` (a line above the prompt) and `show_note` (up to three
## lines) draw inside the 640 x 360 picture, never over a fighter's head (the rule the petal count, the popup and the pile's marker keep) and
## never over each other or the prompt. The picture of them all showing at once is tests/render/test_stretch_hud_picture.gd.

const MAIN := "res://main/main.tscn"
const SETTINGS_PATH := "user://settings_test.cfg"


# The notice's place is the def's: a board against a wall, read from a metre south of it; `_notice_mid` is the street's middle opposite it.
func _notice_stand() -> Vector3:
	return (Registry.fetch(&"stretch", &"note_rack") as NoteDef).at + Vector3(0.0, 0.0, 1.0)


func _notice_mid() -> Vector3:
	return (Registry.fetch(&"stretch", &"note_rack") as NoteDef).at + Vector3(0.0, 0.0, 3.97)


func before_each() -> void:
	Settings.path = SETTINGS_PATH


func after_each() -> void:
	InputFeed.release()
	Game.reset()
	Settings.reset_all()
	Settings.path = "user://settings.cfg"
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


func _game() -> Main:
	Game.reset()
	Game.change(Game.State.PLAY)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.stretch_start = "new"
	track(main)
	await frames(3)
	StretchQuiet.empty(main)
	main.player.place(Transform3D(Basis(Vector3.UP, PI), _notice_stand()))
	main.camera_rig.snap_now()
	await frames(3)
	return main


func _hud(main: Main) -> StretchHud:
	return main.hud.find_child("StretchHud", true, false) as StretchHud


func _foe_at(main: Main, at: Vector3) -> Actor:
	var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	foe.def = load("res://data/actors/knuckle_1.tres") as ActorDef
	foe.set_brain(Brain.new())
	main.region.add_child(foe)
	foe.place(Transform3D(Basis(), at))
	return foe


func _head_square(main: Main, foe: Actor) -> Rect2:
	var head := main.hud.picture_point(foe.global_position + Vector3.UP * foe.def.look_height)
	return Rect2(head - Vector2.ONE * StretchHud.HEAD_RADIUS, Vector2.ONE * 2.0 * StretchHud.HEAD_RADIUS)


func _inside(rect: Rect2) -> bool:
	return Rect2(Vector2.ZERO, Hud.PICTURE).encloses(rect)


func test_the_line_and_the_note_stand_inside_the_picture_and_the_note_above_the_line_above_the_prompt() -> void:
	var main := await _game()
	var hud := _hud(main)
	assert_eq(hud.line_rect(), Rect2(), "no line, no rectangle")
	assert_eq(hud.note_rect(), Rect2(), "no note, no rectangle")
	hud.line("The Pack falters.")
	hud.show_note(PackedStringArray(["POSTED: The Pack keeps the yard's time.", "A bell kept where the lamp is lit", "breaks it."]))
	await frames(2)
	assert_true(hud.prompt_rect().has_area(), "the prompt (he stands at the notice) has a rectangle")
	var prompt := hud.prompt_rect()
	var line := hud.line_rect()
	var note := hud.note_rect()
	for pair: Array in [["prompt", prompt], ["line", line], ["note", note]]:
		assert_true(_inside(pair[1]), "the %s is inside the 640 x 360 picture (%s)" % [pair[0], pair[1]])
	assert_false(prompt.intersects(line), "the line is not over the prompt")
	assert_false(prompt.intersects(note), "the note is not over the prompt")
	assert_false(line.intersects(note), "the note is not over the line")
	assert_true(line.end.y <= prompt.position.y and note.end.y <= line.position.y, "the line stands above the prompt and the note above the line")
	assert_true(note.size.y >= 3.0 * float(Hud.HINT_FONT_SIZE), "the note is three lines tall (%.0f px)" % note.size.y)


func test_a_fighters_head_is_never_under_a_line_or_a_note() -> void:
	var main := await _game()
	var hud := _hud(main)
	hud.line("Rose Bell")
	hud.show_note(PackedStringArray(["A small rose-gold bell.", "Its ring keeps no time."]))
	await frames(2)
	var line0 := hud.line_rect()
	var note0 := hud.note_rect()
	# foes in a row across the bottom of the picture, so that their heads stand where the line and the note would
	var foes: Array[Actor] = []
	var covered := 0
	for k in range(-5, 6):
		for depth in [7.0, 8.5, 10.0]:
			var foe := _foe_at(main, main.player.global_position + Vector3(float(k) * 1.4, 0.0, depth))
			foes.append(foe)
	await frames(3)
	for foe in foes:
		var head := _head_square(main, foe).grow(3.0)
		covered += 1 if head.intersects(line0) or head.intersects(note0) else 0
	assert_true(covered >= 3, "(the foes' heads would have been under the lines where they stood without them: %d of them)" % covered)
	var line := hud.line_rect()
	var note := hud.note_rect()
	for foe in foes:
		var head := _head_square(main, foe).grow(3.0)
		assert_false(head.intersects(line), "no head under the line (%s)" % head)
		assert_false(head.intersects(note), "no head under the note (%s)" % head)
	assert_true(_inside(line) and _inside(note), "and both are still inside the picture (%s, %s)" % [line, note])
	assert_false(line.intersects(note), "and the note is not over the line")
	assert_false(hud.prompt_rect().intersects(note) or hud.prompt_rect().intersects(line), "nor over the prompt")
