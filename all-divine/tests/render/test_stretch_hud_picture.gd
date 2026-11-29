extends TestCase
## The stretch Hud with everything showing at once, as the game draws it (xvfb, gl_compatibility; F3 systems Task 6, Part 2): the prompt, a
## note of three lines, a line above the prompt, the petal count, a gain popup and the pile's marker, with fighters standing about. Saved as
## out/story/stretch_hud_picture.png for a person to look at. What a machine checks: every rectangle is inside the 640 x 360 picture, none
## is over another or over a fighter's head, and the text is on the screen where the rectangles say (light pixels in each).

const MAIN := "res://main/main.tscn"
const SIZE := Vector2i(1280, 720)
const OUT := "out/story/stretch_hud_picture.png"


# The notice's place is the def's: a board against a wall, read from a metre south of it; `_notice_mid` is the street's middle opposite it.
func _notice_stand() -> Vector3:
	return (Registry.fetch(&"stretch", &"note_rack") as NoteDef).at + Vector3(0.0, 0.0, 1.0)


func _notice_mid() -> Vector3:
	return (Registry.fetch(&"stretch", &"note_rack") as NoteDef).at + Vector3(0.0, 0.0, 3.97)


func before_each() -> void:
	if get_window().size != SIZE:
		get_window().size = SIZE
		await get_tree().process_frame


func after_each() -> void:
	InputFeed.release()
	Game.reset()


func _foe_at(main: Main, at: Vector3, yaw: float) -> Actor:
	var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	foe.def = load("res://data/actors/knuckle_1.tres") as ActorDef
	foe.set_brain(Brain.new())
	main.region.add_child(foe)
	foe.place(Transform3D(Basis(Vector3.UP, yaw), at))
	return foe


func test_the_prompt_a_note_a_line_the_count_a_popup_and_the_marker_all_showing() -> void:
	Game.reset()
	Game.change(Game.State.PLAY)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.stretch_start = "new"
	track(main)
	await frames(Rig.WARM_FRAMES + 4)
	StretchQuiet.empty(main)
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	main.player.place(Transform3D(Basis(Vector3.UP, PI), _notice_stand()))
	main.camera_rig.snap_now()
	# fighters about him: two to the south, where the lines would stand, one to the east
	var foes: Array[Actor] = [_foe_at(main, _notice_mid() + Vector3(-2.2, 0.0, 5.0), PI), _foe_at(main, _notice_mid() + Vector3(1.8, 0.0, 6.5), PI), _foe_at(main, _notice_mid() + Vector3(4.0, 0.0, 1.0), PI)]
	var run := main.stretch
	run.data.petals = 40
	run.petals.gain(20)
	run.petals.fall_at(_notice_mid() + Vector3(-6.0, 0.0, -1.0))
	await frames(40)
	run.petals.gain(30)
	var hud := main.hud.find_child("StretchHud", true, false) as StretchHud
	InputFeed.apply({"pressed": PackedStringArray([&"interact"])})
	await frames(1)
	InputFeed.release()
	await frames(2)
	hud.line("Rose Bell")
	await frames(3)
	assert_eq(hud.note_lines().size(), 3, "(the notice is up)")
	assert_true(hud.gain_popup() != "" and not hud.pile_marker().is_empty() and hud.prompt_line() != "", "(popup, marker and prompt are all showing)")
	for i in 3:
		await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	picture.convert(Image.FORMAT_RGBA8)
	var folder := ProjectSettings.globalize_path("res://").path_join(OUT.get_base_dir())
	DirAccess.make_dir_recursive_absolute(folder)
	assert_eq(picture.save_png(ProjectSettings.globalize_path("res://").path_join(OUT)), OK, "saved")
	var rects := {prompt = hud.prompt_rect(), line = hud.line_rect(), note = hud.note_rect(), count = hud.count_rect(), popup = hud.popup_rect()}
	var names := rects.keys()
	var all := Rect2(Vector2.ZERO, Hud.PICTURE)
	for name: String in names:
		assert_true(all.encloses(rects[name]), "%s is inside the picture (%s)" % [name, rects[name]])
		for foe in foes:
			var head := main.hud.picture_point(foe.global_position + Vector3.UP * foe.def.look_height)
			assert_false((rects[name] as Rect2).intersects(Rect2(head - Vector2.ONE * StretchHud.HEAD_RADIUS, Vector2.ONE * 2.0 * StretchHud.HEAD_RADIUS)), "%s is not over a head (%s)" % [name, head])
	for a in names.size():
		for b in range(a + 1, names.size()):
			assert_false((rects[names[a]] as Rect2).intersects(rects[names[b]]), "%s is not over %s" % [names[a], names[b]])
	var marker := hud.pile_marker()
	assert_false(marker.is_empty(), "the pile's marker shows")
	# the text is drawn where its rectangle is: light pixels (the white of the Hud's text) inside the note's and the prompt's
	var scale := float(picture.get_width()) / float(Hud.PICTURE.x)
	for name in ["note", "line", "prompt"]:
		var box: Rect2 = rects[name]
		var light := 0
		for y in range(int(box.position.y * scale), int(box.end.y * scale)):
			for x in range(int(box.position.x * scale), int(box.end.x * scale)):
				var c := picture.get_pixel(x, y)
				light += 1 if c.get_luminance() > 0.9 or (name == "line" and c.r > 0.8 and c.g > 0.6 and c.b < 0.5) else 0
		assert_true(light >= 20, "%s: its text is drawn in its rectangle (%d light pixels)" % [name, light])
