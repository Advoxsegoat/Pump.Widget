extends TestCase
## What the Hand's Pack does as the game draws it (xvfb, gl_compatibility; F3 systems Task 6, Part 1), on a real Main in the stretch with
## only the Pack standing, saved as strips in out/story/ for a person to look at: the three read as three (their hoods), and nobody slides,
## snaps, shuffles, crosses another or presses on a wall. Each tile is a crop of the game's 640 x 360 picture round him (the whole picture
## for the approach, 288 x 162 drawn at x2 while they ring him, 400 x 225 while they back off), a frame every few physics frames. What a
## machine checks: no tile is black, the three are inside every close crop, and the numbers of tests/world/test_pack_feel.gd (the same
## fights, measured).
##
##   pack_engage.png   he walks west along the Rack Walk and the Pack, posted at its west end, sees him, turns and comes
##   pack_chain.png    its first chain on a player who parries every blow: the three take their places, then one blow after another a beat apart
##   pack_falter.png   the same, and a test calls slow() (the Bell's ring): each is rocked where it stands, is held back, then they come again
##   pack_wall.png     him against the alley's north wall: the Pack in 2.4 m between him and the wall's other side
##
## Part 2 (the Bell, the notice and the look; whole pictures of the 640 x 360 at x2 unless it says):
##   pack_round.png    the Pack engaged round him on the Rack Walk: do the three read as three
##   bell_corner.png   the Bell's corner of alcove B with its glint, him standing where he takes it
##   notice.png        the notice at the Rack Walk's entrance with its glint
##   ring_strip.png    a ring in the middle of a fight: the rose ring on the ground, the bursts, the stagger (a frame every 5 frames)
##   ring_return.png   the same fight after the ring: they hold back, then come back as the Pack (a frame every 16 frames)
##
## The fix round (F1): the ring is taken in the middle of a move:
##   ring_mid_palm.png he palms every 25 frames against the Pack and presses the item button six frames into a palm: the rose ring spreads
##                     while his palm goes on (a frame every 4 frames)

##
## The alley round (the Pack surrounds him in the narrow place too: SquadDef.pass_range), twelve tiles each, his place the alley's middle
## (x -14, 5 m wide) unless it says; the three rest, so that none attacks and what is looked at is where they walk and stand:
##   pack_alley_surround.png  the engage in the middle: two go past him, one by each wall, and the three stand round him (a frame every 10)
##   pack_alley_north.png     him against the north wall; pack_alley_south.png against the south wall
##   pack_alley_walk.png      he walks 6 m east and back with the three round him (a frame every 30)
##   pack_alley_ring.png      the Bell rung with the three round him (a frame every 5)
##
## The alley's fix round (F6):
##   pack_alley_fight.png     a real fight in the middle of the alley from the Pack's posts, the parrying player: 24 tiles of the first two chains
##                            (a frame every 20, 480 frames: the first chain begins about frame 190 after the engage): the blows, the parries, where each member is when it strikes
##   pack_alley_kill.png      he kills one of the three with the three round him: the two left re-form (12 tiles, a frame every 20)

const MAIN := "res://main/main.tscn"
const OUT := "out/story"
const SMALL := Vector2i(640, 360)
const CLOSE := Vector2i(288, 162)
const WIDE := Vector2i(400, 225)
const WHOLE := Vector2i(640, 360)

var main: Main


func after_each() -> void:
	InputFeed.release()
	Game.reset()
	get_window().size = Vector2i(1920, 1080)


func _game(start: Vector3, facing_deg: float) -> void:
	Game.reset()
	StretchRun.start_seed(1)
	get_window().size = SMALL
	main = (load(MAIN) as PackedScene).instantiate() as Main
	main.save_dir = "user://save_test/pack_strips"
	main.stretch_start = "new"
	track(main)
	await frames(Rig.WARM_FRAMES + 6)
	StretchQuiet.only(main, &"hands_pack")
	main.player.stats.max_hp = 1.0e9
	main.player.stats.hp = 1.0e9
	main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(facing_deg)), start))
	main.camera_rig.snap_now()
	await frames(30)


func _pack() -> Array[Actor]:
	return main.stretch.encounters.foes(&"hands_pack")


# A crop of `size` of the picture round him (the whole picture when it is that size); with `within`, the three must be inside it.
func _crop(size: Vector2i, within: bool) -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	picture.convert(Image.FORMAT_RGBA8)
	var at := main.camera_rig.camera.unproject_position(main.player.global_position + Vector3.UP * 0.9) + Vector2(PixelSnap.MARGIN, PixelSnap.MARGIN)
	var corner := Vector2i(at) - size / 2
	corner = corner.clamp(Vector2i.ZERO, Vector2i(picture.get_size()) - size)
	var shown := Rect2i(corner, size)
	if within:
		for foe in _pack():
			var head := main.camera_rig.camera.unproject_position(foe.global_position + Vector3.UP * 1.0) + Vector2(PixelSnap.MARGIN, PixelSnap.MARGIN)
			assert_true(shown.has_point(Vector2i(head)), "%s is inside the crop (%s in %s)" % [foe.name, head, shown])
	return picture.get_region(shown)


func _save(name: String, crops: Array[Image], columns: int, zoom: float) -> void:
	var tile := Vector2i(Vector2(crops[0].get_size()) * zoom)
	var rows := ceili(float(crops.size()) / columns)
	var sheet := Image.create(tile.x * mini(crops.size(), columns), tile.y * rows, false, Image.FORMAT_RGBA8)
	var dark := 0
	for i in crops.size():
		var image := crops[i].duplicate() as Image
		var sum := 0.0
		for y in range(0, image.get_height(), 8):
			for x in range(0, image.get_width(), 8):
				sum += image.get_pixel(x, y).get_luminance()
		dark += 1 if sum < 1.0 else 0
		image.resize(tile.x, tile.y, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i((i % columns) * tile.x, (i / columns) * tile.y))
	var folder := ProjectSettings.globalize_path("res://").path_join(OUT)
	DirAccess.make_dir_recursive_absolute(folder)
	assert_eq(dark, 0, "%s: no tile is black" % name)
	assert_eq(sheet.save_png(folder.path_join("%s.png" % name)), OK, "saved %s" % name)


# `count` tiles of `size`, one every `step` physics frames.
func _tiles(count: int, step: int, size: Vector2i, within: bool) -> Array[Image]:
	var crops: Array[Image] = []
	for k in count:
		crops.append(await _crop(size, within))
		await frames(step)
	return crops


func test_the_pack_engages_him_on_the_rack_walk_from_the_east() -> void:
	await _game(Vector3(2.0, 0, -22.5), 270.0)
	var walker := TestEncounterWalker.new()
	walker.points = [Vector3(-10.0, 0, -22.5)] as Array[Vector3]
	main.player.set_brain(walker)
	var guard := 0
	while guard < 900 and not _pack().any(func(m: Actor) -> bool: return (m.brain as EnemyBrain).mode == EnemyBrain.Mode.ENGAGED):
		await frames(1)
		guard += 1
	assert_true(guard < 900, "the Pack saw him and engaged (%d frames)" % guard)
	main.player.set_brain(Brain.new())
	_save("pack_engage", await _tiles(8, 8, WHOLE, false), 2, 1.0)


func test_its_first_chain_on_a_player_who_parries_every_blow() -> void:
	await _game(Vector3(-11.0, 0, -22.5), 270.0)
	var bot := ParryBot.new()
	main.player.set_brain(bot)
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
	var squad := main.stretch.encounters.squad(&"hands_pack")
	var guard := 0
	while guard < 900 and not squad.chain_running():
		await frames(1)
		guard += 1
	assert_true(squad.chain_running(), "a chain began (%d frames)" % guard)
	_save("pack_chain", await _tiles(12, 8, CLOSE, true), 4, 2.0)


func test_the_falter_when_a_test_calls_slow() -> void:
	await _game(Vector3(-11.0, 0, -22.5), 270.0)
	main.player.set_brain(ParryBot.new())
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
	await frames(150)
	var squad := main.stretch.encounters.squad(&"hands_pack")
	var tiles: Array[Image] = [await _crop(CLOSE, true)]
	assert_true(squad.slow(), "the squad slows")
	tiles.append_array(await _tiles(11, 8, CLOSE, true))
	_save("pack_falter", tiles, 4, 2.0)


func test_him_against_the_alleys_north_wall() -> void:
	await _game(Vector3(-8.0, 0, -24.55), 270.0)
	main.player.set_brain(ParryBot.new())
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
	await frames(100)
	_save("pack_wall", await _tiles(12, 10, WIDE, false), 3, 1.5)


# --- Part 2: the Bell, the notice and the look ---

# `_game` with the Bell in his hands.
func _game_with_bell(start: Vector3, facing_deg: float) -> void:
	await _game(start, facing_deg)
	main.stretch.data.add_item(&"rose_bell")


func _press_item() -> void:
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	await frames(1)
	InputFeed.release()


func test_the_pack_round_him_on_the_rack_walk_reads_as_three() -> void:
	await _game(Vector3(-11.0, 0, -22.5), 270.0)
	main.player.set_brain(ParryBot.new())
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
	var squad := main.stretch.encounters.squad(&"hands_pack")
	var guard := 0
	while guard < 900 and not squad.chain_running():
		await frames(1)
		guard += 1
	assert_true(squad.chain_running(), "they are on him (%d frames)" % guard)
	await frames(20)
	_save("pack_round", [await _crop(WHOLE, false)], 1, 2.0)


func test_the_bells_corner_and_the_notice_with_their_glints() -> void:
	# the places are the def's; each picture is from 4 m (the camera is on him: the board and the bench stand above him on the picture)
	var bell := (Registry.fetch(&"stretch", &"bilibara") as StretchDef).items[0] as ItemPlace
	var note := Registry.fetch(&"stretch", &"note_rack") as NoteDef
	await _game(bell.at + Vector3(0.0, 0.0, 4.0), 0.0)
	main.player.stats.hp = main.player.stats.max_hp
	await frames(60)
	_save("bell_corner", [await _crop(WHOLE, false)], 1, 2.0)
	main.player.place(Transform3D(Basis(Vector3.UP, 0.0), note.at + Vector3(-2.4, 0.0, 3.2)))
	main.camera_rig.snap_now()
	await frames(60)
	_save("notice", [await _crop(WHOLE, false)], 1, 2.0)


func test_a_ring_in_the_middle_of_a_fight() -> void:
	await _game_with_bell(Vector3(-11.0, 0, -22.5), 270.0)
	main.player.set_brain(ParryBot.new())
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
	await frames(220)
	var squad := main.stretch.encounters.squad(&"hands_pack")
	assert_false(squad.is_slowed(), "(the Pack is not slowed yet)")
	# the press is the interactor's: it works when he is in no move, so the parrying hands let go until his is over (as a player's would)
	main.player.set_brain(Brain.new())
	for i in 60:
		if main.player.runner.current == null and main.player.frozen <= 0:
			break
		await frames(1)
	var before: Array[Vector3] = []
	for m in _pack():
		before.append(m.global_position)
	var tiles: Array[Image] = [await _crop(CLOSE, true)]
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	var rung := false
	for i in 3:
		await frames(1)
		rung = rung or Sfx.last_played().has(&"rose_bell")
	InputFeed.release()
	assert_true(rung, "the ring rang")
	tiles.append_array(await _tiles(10, 5, CLOSE, true))
	_save("ring_strip", tiles, 4, 2.0)
	assert_true(squad.is_slowed(), "the ring slowed the Pack")
	var worst := 0.0
	var members := _pack()
	for i in members.size():
		worst = maxf(worst, Vector2(members[i].global_position.x - before[i].x, members[i].global_position.z - before[i].z).length())
	print("PACK ring strip: the furthest a member stood from where it was at the ring after about 50 frames: %.2f m" % worst)
	_save("ring_return", await _tiles(12, 16, CLOSE, true), 4, 2.0)


# The fix round, F1: the ring pressed in the middle of a palm. He palms every 25 frames; the item button goes down 6 frames into one.
func test_a_ring_in_the_middle_of_a_palm_string() -> void:
	await _game_with_bell(Vector3(-11.0, 0, -22.5), 270.0)
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
	var steps: Array = []
	for k in 6:
		steps.append_array([{"frames": 24}, {"frames": 1, "press": [&"palm"]}])
	steps.append_array([{"frames": 24}, {"frames": 1, "press": [&"palm"]}, {"frames": 6}, {"frames": 1, "press": [&"item"]}])
	for k in 4:
		steps.append_array([{"frames": 24}, {"frames": 1, "press": [&"palm"]}])
	var squad := main.stretch.encounters.squad(&"hands_pack")
	assert_false(squad.is_slowed(), "(the Pack is not slowed yet)")
	var rung_in := []
	var watch := func() -> void:
		var move := main.player.runner.current
		rung_in.append(String(move.id) if move != null else "")
	main.stretch.said.connect(func(_t: String) -> void: watch.call())  # said on the ring that slows the Pack
	var hands := track(ScriptedHands.new(steps))
	await frames(24 + 25 * 6 - 25 + 24 + 1 + 4)  # a few frames into the palm that carries the ring
	_save("ring_mid_palm", await _tiles(12, 4, CLOSE, true), 4, 2.0)
	hands.queue_free()
	assert_true(squad.is_slowed(), "the ring slowed the Pack")
	assert_eq(rung_in.size(), 1, "and said so once")
	assert_true(rung_in.size() == 1 and rung_in[0] != "" and not rung_in[0].begins_with("flinch") and not rung_in[0].begins_with("stagger"), "the ring was taken in the middle of a move of his own (%s)" % [rung_in])


# --- the alley round ---

const ALLEY := Vector3(-14.0, 0, -22.5)

# The three engaged on him and resting (none attacks); the frames until the nearest is within `near` metres of him are waited out.
func _alley_game(at: Vector3, near: float) -> void:
	await _game(at, 270.0)
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
	await frames(5)
	for m in _pack():
		(m.brain as EnemyBrain).rest_for(100000.0)
	var guard := 0
	while guard < 900 and not _pack().any(func(m: Actor) -> bool: return Vector2(m.global_position.x - at.x, m.global_position.z - at.z).length() < near):
		await frames(1)
		guard += 1
	assert_true(guard < 900, "the nearest came within %.1f m (%d frames)" % [near, guard])


func _stand_round() -> bool:
	var squad := main.stretch.encounters.squad(&"hands_pack")
	for m in _pack():
		var slot := squad.slot_of(m)
		if is_nan(slot):
			return false
		var spot := Vector2(main.player.global_position.x, main.player.global_position.z) + Vector2(sin(slot), cos(slot)) * 2.2
		if Vector2(m.global_position.x, m.global_position.z).distance_to(spot) > 0.8:
			return false
	return true


func test_the_engage_in_the_middle_of_the_alley() -> void:
	await _alley_game(ALLEY, 7.0)
	_save("pack_alley_surround", await _tiles(12, 20, WIDE, false), 3, 1.5)
	assert_true(_stand_round(), "(at the end the three stand at their spots)")


func test_him_against_the_north_wall_the_three_surround() -> void:
	await _alley_game(Vector3(-14.0, 0, -24.4), 5.5)
	_save("pack_alley_north", await _tiles(12, 10, WIDE, false), 3, 1.5)


func test_him_against_the_south_wall_the_three_surround() -> void:
	await _alley_game(Vector3(-14.0, 0, -20.6), 5.5)
	_save("pack_alley_south", await _tiles(12, 10, WIDE, false), 3, 1.5)


func test_he_walks_east_and_back_and_the_surround_goes_with_him() -> void:
	await _alley_game(ALLEY, 3.0)
	var guard := 0
	while guard < 600 and not _stand_round():
		await frames(1)
		guard += 1
	var walker := TestEncounterWalker.new()
	walker.points = [ALLEY + Vector3(6, 0, 0), ALLEY] as Array[Vector3]
	main.player.set_brain(walker)
	_save("pack_alley_walk", await _tiles(12, 30, WIDE, false), 3, 1.5)


func test_the_bell_rung_with_the_three_round_him_in_the_alley() -> void:
	await _alley_game(ALLEY, 3.0)
	main.stretch.data.add_item(&"rose_bell")
	var guard := 0
	while guard < 600 and not _stand_round():
		await frames(1)
		guard += 1
	assert_true(_stand_round(), "the three stand round him")
	var tiles: Array[Image] = [await _crop(CLOSE, true)]
	InputFeed.apply({"pressed": PackedStringArray([&"item"])})
	await frames(1)
	InputFeed.release()
	tiles.append_array(await _tiles(11, 5, CLOSE, true))
	_save("pack_alley_ring", tiles, 4, 2.0)
	assert_true(main.stretch.encounters.squad(&"hands_pack").is_slowed(), "the ring slowed the Pack")


# --- the alley's fix round ---

func test_a_real_fight_in_the_middle_of_the_alley() -> void:
	await _game(ALLEY + Vector3(3.0, 0, 0), 270.0)  # (the player of the Rack Walk sweeps: x -11, the Pack's first foe posted 7 m west of him)
	var bot := ParryBot.new()
	main.player.set_brain(bot)
	var squad := main.stretch.encounters.squad(&"hands_pack")
	var strikes: Array = []
	var round_at := -1
	var chain_at := -1
	var outcomes := PackedStringArray()
	main.player.got_hit.connect(func(result: HitResult, _event: HitEvent) -> void: outcomes.append(HitResult.Outcome.keys()[result.outcome]))
	for m in _pack():
		(m.brain as EnemyBrain).engage_now()
		m.runner.move_started.connect(func(move: MoveData) -> void:
			if move.kind == MoveData.Kind.ATTACK:
				strikes.append([frame_count(), String(m.name), Vector2(m.global_position.x - main.player.global_position.x, m.global_position.z - main.player.global_position.z)]))
	var tiles: Array[Image] = []
	var hidden := 0
	var chains_seen := 0
	var chain_starts: Array[int] = []
	var arrived := {}
	var start := frame_count()
	for k in 24:
		tiles.append(await _crop(WIDE, false))
		for f in 20:
			await frames(1)
			if chain_at < 0 and squad.chain_running():
				chain_at = frame_count()
			if squad.chains > chains_seen:
				chains_seen = squad.chains
				chain_starts.append(frame_count())
			for m in _pack():
				var slot := squad.slot_of(m)
				if not arrived.has(m.name) and not is_nan(slot) and Vector2(m.global_position.x - main.player.global_position.x - sin(slot) * 2.2, m.global_position.z - main.player.global_position.z - cos(slot) * 2.2).length() <= 0.8:
					arrived[m.name] = frame_count()
			if round_at < 0 and arrived.size() == 3:
				round_at = frame_count()
		var behind := false
		for m in _pack():
			var d := Vector2(m.global_position.x - main.player.global_position.x, m.global_position.z - main.player.global_position.z)
			if PackStage.attacking(m) and d.y < 0.0 and absf(d.x) < 0.7 and d.length() < 2.0:
				behind = true
		hidden += 1 if behind else 0
	_save("pack_alley_fight", tiles, 4, 1.5)
	var ends := []
	for m in _pack():
		var slot := squad.slot_of(m)
		ends.append("%s spot %s at %.2f m, mode %d" % [String(m.name).substr(11), "none" if is_nan(slot) else str(roundi(rad_to_deg(slot))), Vector2(m.global_position.x - main.player.global_position.x, m.global_position.z - main.player.global_position.z).length(), (m.brain as EnemyBrain).mode])
	print("PACK fight ends: %s" % [ends])
	var line := "fight (frames counted from the engage at %d): chains began at %s, each member first stood at its spot at %s, %d blows thrown (%s), outcomes %s, tiles with a striking member north of him and close behind his sprite %d of 24" % [start, str(chain_starts), str(arrived), strikes.size(), str(strikes.slice(0, 8)), outcomes, hidden]
	print("PACK ", line)
	assert_true(chain_at >= 0, "a chain began")
	assert_true(outcomes.count("PARRIED") >= 3, "the parrying player parried the first chain (%s)" % [outcomes])


func test_he_kills_one_and_the_two_left_re_form() -> void:
	await _alley_game(ALLEY, 3.0)
	var guard := 0
	while guard < 600 and not _stand_round():
		await frames(1)
		guard += 1
	assert_true(_stand_round(), "the three stand round him")
	var victim := _pack()[0]
	var tiles: Array[Image] = [await _crop(WIDE, false)]
	victim.die()
	var squad := main.stretch.encounters.squad(&"hands_pack")
	var spots: Array = []
	for k in 11:
		for f in 20:
			await frames(1)
		tiles.append(await _crop(WIDE, false))
		var line := []
		for m in _pack():
			if not m.dead:
				var slot := squad.slot_of(m)
				line.append("%s %s" % [String(m.name).substr(11), "none" if is_nan(slot) else str(roundi(rad_to_deg(slot)))])
		spots.append(", ".join(line))
	_save("pack_alley_kill", tiles, 3, 1.5)
	print("PACK kill: spots by tile (member, degrees): %s" % [spots])
	for m in _pack():
		if not m.dead:
			assert_false(is_nan(squad.slot_of(m)), "%s holds a spot at the end" % m.name)


## The play frame count (a test's own clock for a strip).
func frame_count() -> int:
	return Game.play_frames
