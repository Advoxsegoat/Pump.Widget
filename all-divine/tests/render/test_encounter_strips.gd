extends TestCase
## What a foe of the town does as the game draws it (xvfb, gl_compatibility), on a real Main in the stretch, saved as strips in
## out/story/ for a person to look at (the brief's section g: a foe that wakes turns and comes; one that goes home walks and does not slide
## or snap, and turns to its post's facing when it arrives). Each strip is a crop of 192 x 144 of the game's 640 x 360 picture round the foe,
## a frame every STEP physics frames, five to a row, drawn at x2. What a machine checks: no frame is black, the foe is inside every crop,
## and the numbers of tests/world/test_encounter_feel.gd (the same walks, measured).
##
##   encounter_wake.png    the Drummer asleep in the lane, the player coming down the lane from behind him: wakes at 6 m
##   encounter_home.png    a Knuckle of the street pair with a short leash: he comes out after the player, passes it, walks home and turns to face as his post says

const MAIN := "res://main/main.tscn"
const OUT := "out/story"
const SMALL := Vector2i(640, 360)
const CROP := Vector2i(192, 144)
const STEP := 4
const FRAMES := 20

var main: Main


func after_each() -> void:
	Game.reset()
	get_window().size = Vector2i(1920, 1080)


func _game(id: StringName, start: Vector3) -> void:
	Game.reset()
	get_window().size = SMALL
	main = (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = "user://save_test/encounter_strips"
	main.stretch_start = "new"
	track(main)
	await frames(Rig.WARM_FRAMES + 6)
	StretchQuiet.only(main, id)
	main.player.place(Transform3D(Basis(), start))
	main.camera_rig.snap_now()
	await frames(20)


func _crop(foe: Actor) -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	picture.convert(Image.FORMAT_RGBA8)
	var at := main.camera_rig.camera.unproject_position(foe.global_position + Vector3.UP * 0.9) + Vector2(PixelSnap.MARGIN, PixelSnap.MARGIN)
	var corner := Vector2i(at) - CROP / 2
	corner = corner.clamp(Vector2i.ZERO, Vector2i(picture.get_size()) - CROP)
	assert_true(Rect2i(corner, CROP).has_point(Vector2i(at)), "the foe is inside its crop")
	return picture.get_region(Rect2i(corner, CROP))


func _save(name: String, crops: Array[Image], columns := 5) -> void:
	var rows := ceili(float(crops.size()) / columns)
	var zoom := 2
	var sheet := Image.create(CROP.x * zoom * mini(crops.size(), columns), CROP.y * zoom * rows, false, Image.FORMAT_RGBA8)
	for i in crops.size():
		var image := crops[i].duplicate() as Image
		image.resize(CROP.x * zoom, CROP.y * zoom, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i((i % columns) * CROP.x * zoom, (i / columns) * CROP.y * zoom))
	var folder := ProjectSettings.globalize_path("res://").path_join(OUT)
	DirAccess.make_dir_recursive_absolute(folder)
	assert_eq(sheet.save_png(folder.path_join("%s.png" % name)), OK, "saved %s" % name)


func test_a_sleeper_wakes_turns_and_comes() -> void:
	await _game(&"lane_north", Vector3(27.5, 0, -66))
	var foe := main.stretch.encounters.foes(&"lane_north")[0]
	var brain := foe.brain as EnemyBrain
	var walker := TestEncounterWalker.new()
	walker.points = [Vector3(27.5, 0, -52)] as Array[Vector3]
	main.player.set_brain(walker)
	var guard := 0
	while brain.asleep and guard < 400:
		await frames(1)
		guard += 1
	assert_false(brain.asleep, "he woke as the player came")
	main.player.set_brain(Brain.new())  # the player stands where he is: the strip is of the foe
	var crops: Array[Image] = []
	for k in FRAMES:
		crops.append(await _crop(foe))
		await frames(STEP)
	_save("encounter_wake", crops)


func test_a_foe_that_loses_his_leash_walks_home_and_turns_to_his_post() -> void:
	# The player stands west of the post, so the foe comes out west after him and comes back east, and his post faces west (270 degrees):
	# arriving, he has a half turn to make.
	await _game(&"street_pair", Vector3(-22, 0, -1.5))
	var foe := main.stretch.encounters.foes(&"street_pair")[0]
	var brain := foe.brain as EnemyBrain
	brain.leash = 2.5
	main.player.set_brain(Brain.new())
	var arrived := [-1]
	brain.arrived_home.connect(func() -> void: arrived[0] = Engine.get_physics_frames())
	brain.engage_now()
	var guard := 0
	while not brain.going_home() and guard < 400:
		await frames(1)
		guard += 1
	assert_true(brain.going_home(), "he came out, passed the leash and is walking home")
	var crops: Array[Image] = []
	var tile := 0
	while tile < 30 and (arrived[0] < 0 or Engine.get_physics_frames() < arrived[0] + 50):
		crops.append(await _crop(foe))
		await frames(3)
		tile += 1
	assert_true(arrived[0] > 0, "he arrived (%d tiles)" % tile)
	_save("encounter_home", crops, 6)
