extends TestCase
## The glint that marks the Rose Bell and the notice (fx/interest_glint.tscn; F3 systems Task 6) is held to the stretch's picture rules as the
## pile of petals is (tests/render/test_bilibara_pile.gd; xvfb, gl_compatibility):
##  - a head: with a glint 1.5 m from a tier I Knuckle (behind, in front, beside), on the alcove's ground (the Bell's) and on the Rack Walk's
##    (the notice's), every head reads by the stretch's own measure (tests/support/bilibara_read.gd);
##  - a lamp: the ground 2 m from it is lifted by no more than 0.06 (the glint on against the glint hidden): it lights nothing;
##  - it is seen: from 10 m, at 640 x 360, a number of pixels differ with it on and off (said in the output); and it is one draw call, no light.
## The masks are made with moving particles hidden, as that rig does.

const SIZE := BilibaraRead.SIZE
const OUT_TEXT := "out/shots/interest_glint_%s.txt"
const OUT_SHEET := "out/shots/interest_glint_%s.png"
## The alcove's floor (the Bell's corner is in it) and the Rack Walk's (the notice's).
const GROUNDS := [["alcove B", 33.75, -34.0], ["Rack Walk", 0.0, -22.5]]
const GLINTS := [["behind", Vector3(0.0, 0.0, -1.5)], ["in front", Vector3(0.0, 0.0, 1.5)], ["beside", Vector3(1.5, 0.0, 0.0)]]
const LIFT_AT_MOST := 0.06
const LIFT_AWAY := 2.0
## Pixels (of the 640 x 360) that differ by more than this in luma count as the glint's.
const DIFFERS := 0.03
## At 10 m at least this many pixels differ with it on and off.
const SEEN_AT_LEAST := 100
## The board (shown against hidden) differs in at least this many pixels of the 640 x 360 from 10 m; the Bell and its glint, this many.
const BOARD_SEEN_AT_LEAST := 120
const BELL_SEEN_AT_LEAST := 60


func before_each() -> void:
	var window := get_window()
	if window.size != SIZE:
		window.size = SIZE
		await get_tree().process_frame


func after_each() -> void:
	Game.reset()


func test_a_head_reads_beside_a_glint_on_the_alcoves_floor_and_the_rack_walks() -> void:
	var all := PackedStringArray()
	for glint: Array in GLINTS:
		var rig := BilibaraRead.new(self)
		var tag: String = (glint[0] as String).replace(" ", "_")
		var problems: PackedStringArray = await rig.stretch(GROUNDS, OUT_TEXT % tag, OUT_SHEET % tag, {head_only = true, strict_head = true, row_one_only = true, glint = glint[1]})
		for line in problems:
			all.append("glint %s: %s" % [glint[0], line])
	assert_eq(all.slice(0, 12), PackedStringArray(), "every head reads with a glint 1.5 m off (%d problems; the tables are %s)" % [all.size(), OUT_TEXT % "<where>"])


# The game's scene in the stretch, empty of foes, his body hidden; a glint laid at `at`.
func _scene(at: Vector3, from: Vector3) -> Dictionary:
	Game.reset()
	var main := track((load(BilibaraRead.MAIN) as PackedScene).instantiate()) as Main
	await frames(5)
	main.enter_stretch()
	StretchQuiet.empty(main)
	await frames(5)
	var rig := BilibaraRead.new(self)
	main.player.set_brain(Brain.new())
	main.player.place(Transform3D(Basis.IDENTITY, from))
	main.player.freeze(100000000)
	main.player.visible = false
	main.camera_rig.snap_now()
	await frames(8)
	var glint := await rig.lay_glint(main, at, 8)
	return {main = main, rig = rig, glint = glint}


func _shot(on: bool, glint: Node3D) -> Image:
	glint.visible = on
	for i in 4:
		await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func test_a_glint_lifts_the_ground_two_metres_away_by_no_more_than_a_lamp_may() -> void:
	var report := PackedStringArray()
	var worst := 0.0
	for ground: Array in GROUNDS:
		var at := Vector3(ground[1], 0.0, ground[2])
		var s: Dictionary = await _scene(at, at + Vector3(0.0, 0.0, 3.0))
		var main: Main = s.main
		var rig: BilibaraRead = s.rig
		var glint: Node3D = s.glint
		var with_it: Image = await _shot(true, glint)
		var without: Image = await _shot(false, glint)
		var lift := 0.0
		var mean := 0.0
		var seen := 0
		var centre := main.camera_rig.camera.unproject_position(at + Vector3(LIFT_AWAY, 0.0, 0.0))
		var edge := main.camera_rig.camera.unproject_position(at + Vector3(LIFT_AWAY + 0.6, 0.0, 0.0))
		var half := maxi(int(absf(edge.x - centre.x)), 3)
		for dy in range(-half / 2, half / 2 + 1):
			for dx in range(-half, half + 1):
				var p := Vector2i(centre.round()) + Vector2i(PixelSnap.MARGIN, PixelSnap.MARGIN) + Vector2i(dx, dy)
				var w := rig._to_window(main, p)
				var d := rig._luma(with_it.get_pixelv(w)) - rig._luma(without.get_pixelv(w))
				lift = maxf(lift, d)
				mean += d
				seen += 1
		mean /= maxf(seen, 1.0)
		report.append("%s: lift at %.0f m east, most %.3f, mean %.3f over %d px" % [ground[0], LIFT_AWAY, lift, mean, seen])
		worst = maxf(worst, lift)
		assert_true(seen > 20, "%s: the patch has pixels (%d)" % [ground[0], seen])
		main.queue_free()
		await frames(2)
	print("glint lift: %s" % [report])
	assert_true(worst <= LIFT_AT_MOST, "a glint lifts the ground 2 m away by %.3f (at most %.2f): %s" % [worst, LIFT_AT_MOST, report])


func test_it_is_seen_from_ten_metres_at_640_by_360() -> void:
	var report := PackedStringArray()
	# the notice's glint on the Rack Walk from 8 m west and 6 m south; the Bell's from the lane's side of the alcove's wall, 10 m off
	# (the places are the def's: where the glint hangs, and a camera 8 m west and 6 m south of the board, 8.5 m west and 4.5 m south of the bell)
	var note := Registry.fetch(&"stretch", &"note_rack") as NoteDef
	var bell := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).items[0] as ItemPlace
	var notice_glint := note.at + NotePost.GLINT_AT
	var bell_glint := bell.at + Vector3(0.0, bell.height + ItemPickup.GLINT_OVER - 0.6, 0.0)  # (lay_glint adds the scene's own 0.6 m)
	var places := [["notice, Rack Walk", notice_glint, notice_glint + Vector3(-8.0, 0.0, 6.0)], ["Bell, alcove B", bell_glint, bell_glint + Vector3(-8.5, 0.0, 4.5)]]
	for place: Array in places:
		var s: Dictionary = await _scene(place[1], place[2])
		var main: Main = s.main
		var rig: BilibaraRead = s.rig
		var glint: Node3D = s.glint
		var distance := Vector2(place[1].x - place[2].x, place[1].z - place[2].z).length()
		var on: Image = await _shot(true, glint)
		var off: Image = await _shot(false, glint)
		var differing := 0
		var brighter := 0
		var size := Vector2i(640, 360)
		var picture := Rect2i(Vector2i.ZERO, size)
		for y in size.y:
			for x in size.x:
				var w := rig._to_window(main, Vector2i(x, y) + Vector2i(PixelSnap.MARGIN, PixelSnap.MARGIN))
				if w.x < 0 or w.y < 0 or w.x >= on.get_width() or w.y >= on.get_height():
					continue
				var d := rig._luma(on.get_pixelv(w)) - rig._luma(off.get_pixelv(w))
				if absf(d) > DIFFERS:
					differing += 1
				if d > DIFFERS:
					brighter += 1
		var line := "%s, from %.1f m: %d of %d pixels differ with the glint on and off (%d paler)" % [place[0], distance, differing, picture.get_area(), brighter]
		report.append(line)
		print("glint seen: " + line)
		var path := ProjectSettings.globalize_path("res://").path_join("out/shots/interest_glint_seen_%s.png" % str(place[0]).get_slice(",", 0).replace(" ", "_"))
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		on.save_png(path)
		var head := main.camera_rig.camera.unproject_position(place[1] + Vector3(0.0, 0.6, 0.0))
		assert_true(head.x >= 0.0 and head.x < float(size.x) and head.y >= 0.0 and head.y < float(size.y), "%s: the glint is inside the picture (%s)" % [place[0], head])
		assert_true(differing >= SEEN_AT_LEAST, "%s: it is seen (%s)" % [place[0], line])
		assert_true(float(brighter) >= float(differing) * 0.4, "%s: and it is pale, lighter than what is under it (%s)" % [place[0], line])
		main.queue_free()
		await frames(2)
	_write("out/shots/interest_glint_seen.txt", "\n".join(report) + "\n")


# The game's scene in the stretch, empty of foes, his body hidden, the camera on `from`: the real board and Bell stand in it.
func _world(from: Vector3) -> Main:
	Game.reset()
	var main := track((load(BilibaraRead.MAIN) as PackedScene).instantiate()) as Main
	await frames(5)
	main.enter_stretch()
	StretchQuiet.empty(main)
	await frames(5)
	main.player.set_brain(Brain.new())
	main.player.place(Transform3D(Basis.IDENTITY, from))
	main.player.freeze(100000000)
	main.player.visible = false
	main.camera_rig.snap_now()
	await frames(30)
	return main


# How many pixels of the 640 x 360 picture differ (by more than DIFFERS in luma) between two window shots.
func _differing(main: Main, a: Image, b: Image) -> int:
	var rig := BilibaraRead.new(self)
	var count := 0
	for y in 360:
		for x in 640:
			var w := rig._to_window(main, Vector2i(x, y) + Vector2i(PixelSnap.MARGIN, PixelSnap.MARGIN))
			if w.x < 0 or w.y < 0 or w.x >= a.get_width() or w.y >= a.get_height():
				continue
			if absf(rig._luma(a.get_pixelv(w)) - rig._luma(b.get_pixelv(w))) > DIFFERS:
				count += 1
	return count


func _save_shot(image: Image, path: String) -> void:
	var full := ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	image.save_png(full)


func test_the_board_is_seen_from_ten_metres() -> void:
	var note := Registry.fetch(&"stretch", &"note_rack") as NoteDef
	var main := await _world(note.at + Vector3(-8.0, 0.0, 6.0))
	var post := main.stretch.find_children("*", "NotePost", true, false)[0] as NotePost
	var board := post.find_child("NoteBoard", true, false) as Node3D
	var glint := post.find_child("InterestGlint", true, false) as Node3D
	glint.visible = false  # (what is measured is the board)
	board.visible = true
	for i in 4:
		await RenderingServer.frame_post_draw
	var shown := get_viewport().get_texture().get_image()
	board.visible = false
	for i in 4:
		await RenderingServer.frame_post_draw
	var hidden := get_viewport().get_texture().get_image()
	var differing := _differing(main, shown, hidden)
	var distance := Vector2(8.0, 6.0).length()
	print("board seen: from %.1f m, %d of 230400 pixels differ with the board shown and hidden" % [distance, differing])
	_write("out/shots/notice_10m.txt", "from %.1f m: %d of 230400 pixels differ, board shown against hidden\n" % [distance, differing])
	board.visible = true
	glint.visible = true
	for i in 4:
		await RenderingServer.frame_post_draw
	_save_shot(get_viewport().get_texture().get_image(), "out/shots/notice_10m.png")
	assert_true(differing >= BOARD_SEEN_AT_LEAST, "the board is seen from 10 m: %d pixels differ (at least %d)" % [differing, BOARD_SEEN_AT_LEAST])


func test_the_bell_and_its_glint_are_seen_from_ten_metres() -> void:
	var bell := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).items[0] as ItemPlace
	var main := await _world(bell.at + Vector3(-8.5, 0.0, 4.5))
	var pickup := main.stretch.find_children("*", "ItemPickup", true, false)[0] as ItemPickup
	var prop := pickup.find_child("Prop", true, false) as Node3D
	prop.visible = true
	pickup.glint.visible = true
	for i in 4:
		await RenderingServer.frame_post_draw
	var shown := get_viewport().get_texture().get_image()
	prop.visible = false
	pickup.glint.visible = false
	for i in 4:
		await RenderingServer.frame_post_draw
	var hidden := get_viewport().get_texture().get_image()
	var differing := _differing(main, shown, hidden)
	var distance := Vector2(8.5, 4.5).length()
	print("bell seen: from %.1f m, %d of 230400 pixels differ with the bell and its glint shown and hidden" % [distance, differing])
	_write("out/shots/bell_10m.txt", "from %.1f m: %d of 230400 pixels differ, bell and glint shown against hidden\n" % [distance, differing])
	_save_shot(shown, "out/shots/bell_10m.png")
	assert_true(differing >= BELL_SEEN_AT_LEAST, "the bell is seen from 10 m: %d pixels differ (at least %d)" % [differing, BELL_SEEN_AT_LEAST])


func test_a_head_reads_in_front_of_and_beside_the_board_and_the_bell() -> void:
	var note := Registry.fetch(&"stretch", &"note_rack") as NoteDef
	var bell := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).items[0] as ItemPlace
	var all := PackedStringArray()
	# bodies stand at a place and 2.4 m east and west of it: the middle one in front of the board (1.2 m from it), the others beside it
	for entry: Array in [["board", [["in front of the board", note.at.x, note.at.z + 1.2]]], ["bell", [["by the bench", bell.at.x, bell.at.z + 1.6]]]]:
		var rig := BilibaraRead.new(self)
		var problems: PackedStringArray = await rig.stretch(entry[1], "out/shots/interest_%s_heads.txt" % entry[0], "out/shots/interest_%s_heads.png" % entry[0], {head_only = true, strict_head = true, row_one_only = true})
		for line in problems:
			all.append("%s: %s" % [entry[0], line])
	assert_eq(all.slice(0, 12), PackedStringArray(), "every head reads in front of and beside the board and the Bell (%d problems)" % all.size())


func test_it_is_one_draw_call_and_no_light() -> void:
	var scene := (load("res://fx/interest_glint.tscn") as PackedScene).instantiate()
	track(scene)
	var particles := scene as GPUParticles3D
	assert_true(particles != null, "it is a particle emitter")
	assert_true(particles.draw_pass_1 != null and particles.draw_passes == 1, "one mesh, one pass: one draw call")
	assert_eq(scene.find_children("*", "Light3D", true, false).size(), 0, "no light")
	assert_eq(scene.find_children("*", "MeshInstance3D", true, false).size() + scene.find_children("*", "GPUParticles3D", true, false).size(), 0, "and nothing under it")
	var material := particles.draw_pass_1.surface_get_material(0) as StandardMaterial3D
	assert_eq(material.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "unshaded: it lights nothing and nothing shades it")
	assert_true(particles.amount <= 8, "a few pale pixels (%d)" % particles.amount)
	assert_true(particles.visibility_aabb.size.length() < 6.0, "a small box")


func _write(path: String, text: String) -> void:
	var full := ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	var file := FileAccess.open(full, FileAccess.WRITE)
	file.store_string(text)
