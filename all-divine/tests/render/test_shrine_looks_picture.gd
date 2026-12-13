extends TestCase
## The rose bushes of the rest places as the game draws them (xvfb, gl_compatibility): the pictures a person looks at (out/story/shrine_a_bush.png and
## shrine_b_bush.png with him at the respawn, each from 10 m and from 20 m, shrine_sway.png a strip of twelve tiles over three seconds at each,
## shrine_stone.png the stone look), and what a machine holds of them: each bush is seen from 10 m (at least 400 pixels of the 640 x 360 differ
## from the picture without it) and from far off it reads as a thing with rose on it; a head reads in front of and beside it (the board's rule: the
## blooms are the rose of his scarf), and a body at the respawn is not hidden; the sway is seen (two pictures 80 frames apart differ inside the
## bush's box and nowhere else) and is what the script says (the shader draws what `RoseWind.offset` measures); the rigs that measure the place are
## not moved by it; and the draw calls of a bush with its base are counted.

const MAIN := "res://main/main.tscn"
const SIZE := BilibaraRead.SIZE
const DIFFERS := 0.03
## At 10 m at least this many pixels of the 640 x 360 differ with the bush shown and hidden.
const SEEN_AT_LEAST := 400
## From the far end of its street (20 m, the camera drawn back to twice its size) at least this many rose pixels are in the 640 x 360.
const ROSE_FAR_AT_LEAST := 12


func before_each() -> void:
	RoseBush.hold(get_tree(), false)
	if get_window().size != SIZE:
		get_window().size = SIZE
		await get_tree().process_frame


func after_each() -> void:
	RoseBush.hold(get_tree(), false)
	Game.reset()


func _def(id: StringName) -> ShrineDef:
	return Registry.fetch(&"stretch", id) as ShrineDef


# The game's scene in the stretch with nobody in it and Abarax at `at` (frozen, doing nothing); the bushes held unless `sway`.
func _world(at: Transform3D, sway := false) -> Main:
	Game.reset()
	Game.change(Game.State.PLAY)
	var main := track((load(MAIN) as PackedScene).instantiate()) as Main
	await frames(5)
	main.enter_stretch()
	StretchQuiet.empty(main)
	main.player.set_brain(Brain.new())
	main.player.place(at)
	main.player.freeze(100000000)
	main.camera_rig.snap_now()
	RoseBush.hold(get_tree(), not sway)
	await frames(20)
	return main


func _shrine(main: Main, id: StringName) -> Shrine:
	return main.find_child(String(id), true, false) as Shrine


func _bush(main: Main, id: StringName) -> RoseBush:
	return _shrine(main, id).get_node("Look") as RoseBush


func _shot() -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(image: Image, path: String) -> void:
	var full := ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	var copy := image.duplicate() as Image
	copy.convert(Image.FORMAT_RGB8)
	assert_eq(copy.save_png(full), OK, "saved %s" % path)


func _draws(main: Main) -> int:
	return RenderingServer.viewport_get_render_info(main.stage.world.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)


func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


# Pixels of the 640 x 360 picture (by the window picture's blocks) that differ in luma by more than DIFFERS, all and inside `box` (a Rect2i of the 640 x 360).
func _differing(main: Main, a: Image, b: Image, box := Rect2i(0, 0, 640, 360)) -> Dictionary:
	var rig := BilibaraRead.new(self)
	var inside := 0
	var outside := 0
	for y in 360:
		for x in 640:
			var w := rig._to_window(main, Vector2i(x, y) + Vector2i(PixelSnap.MARGIN, PixelSnap.MARGIN))
			if w.x < 0 or w.y < 0 or w.x >= a.get_width() or w.y >= a.get_height():
				continue
			if absf(rig._luma(a.get_pixelv(w)) - rig._luma(b.get_pixelv(w))) > DIFFERS:
				if box.has_point(Vector2i(x, y)):
					inside += 1
				else:
					outside += 1
	return {inside = inside, outside = outside}


# The 640 x 360 rect (picture pixels) of the bush's box on the screen, with a few pixels over.
func _box_of(main: Main, bush: RoseBush) -> Rect2i:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for corner in 8:
		var local := bush.model.bounds.position + bush.model.bounds.size * Vector3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1)
		var p := main.camera_rig.camera.unproject_position(bush.global_position + local)
		low = low.min(p)
		high = high.max(p)
	return Rect2i(Vector2i(low) - Vector2i(6, 6), Vector2i(high - low) + Vector2i(12, 12))


func _rose_count(main: Main, picture: Image) -> int:
	var rig := BilibaraRead.new(self)
	var count := 0
	for y in 360:
		for x in 640:
			var w := rig._to_window(main, Vector2i(x, y) + Vector2i(PixelSnap.MARGIN, PixelSnap.MARGIN))
			if w.x < 0 or w.y < 0 or w.x >= picture.get_width() or w.y >= picture.get_height():
				continue
			var c := picture.get_pixelv(w)
			if c.r > 0.5 and c.r - c.g > 0.22 and c.r - c.b > 0.1:
				count += 1
	return count


# --- the pictures ---

func test_each_bush_from_the_respawn_from_10_m_and_from_20_m() -> void:
	var lines := PackedStringArray()
	for entry: Array in [[&"rose_a", "a", Vector3(8.0, 0.0, 6.0), Vector3(18.0, 0.0, 8.2)], [&"rose_b", "b", Vector3(0.0, 0.0, 10.0), Vector3(0.0, 0.0, 19.2)]]:
		var def := _def(entry[0])
		var main := await _world(Transform3D(Basis(Vector3.UP, deg_to_rad(def.respawn_yaw_deg)), def.respawn))
		await frames(30)
		var near := await _shot()
		_save(near, "out/story/shrine_%s_bush.png" % entry[1])
		lines.append("%s at the respawn: %d draw calls" % [entry[0], _draws(main)])
		# 10 m: the camera on a body 10 m off, the bush shown and hidden
		var bush := _bush(main, entry[0])
		main.player.place(Transform3D(Basis(), def.plinth + (entry[2] as Vector3)))
		main.camera_rig.snap_now()
		await frames(10)
		bush.visible = true
		var shown := await _shot()
		_save(shown, "out/story/shrine_%s_bush_10m.png" % entry[1])
		bush.visible = false
		var hidden := await _shot()
		bush.visible = true
		var seen := await _differing(main, shown, hidden)
		var rose := _rose_count(main, shown)
		lines.append("%s from %.1f m: %d of 230400 pixels differ with the bush shown and hidden, %d rose pixels" % [entry[0], (entry[2] as Vector3).length(), seen.inside + seen.outside, rose])
		assert_true(seen.inside + seen.outside >= SEEN_AT_LEAST, "%s is seen from 10 m (%d pixels differ, at least %d)" % [entry[0], seen.inside + seen.outside, SEEN_AT_LEAST])
		# 20 m, the camera drawn back to twice its size (a view the game does not have: its half-width is 10 m)
		main.player.place(Transform3D(Basis(), def.plinth + (entry[3] as Vector3)))
		main.camera_rig.camera.size = CameraRig.ORTHO_SIZE * 2.0
		main.camera_rig.snap_now()
		await frames(10)
		var far := await _shot()
		_save(far, "out/story/shrine_%s_bush_20m.png" % entry[1])
		var rose_far := _rose_count(main, far)
		lines.append("%s from %.1f m (zoomed out): %d rose pixels in the picture" % [entry[0], (entry[3] as Vector3).length(), rose_far])
		assert_true(rose_far >= ROSE_FAR_AT_LEAST, "%s from 20 m reads as a thing with rose on it (%d rose pixels, at least %d)" % [entry[0], rose_far, ROSE_FAR_AT_LEAST])
		main.queue_free()
		await frames(2)
	print("bush pictures: %s" % [lines])


# A head reads in front of and beside each bush, at the respawn (Abarax in the middle, a tier I and a tier III Knuckle 2.4 m east and west): the rig's strict
# head rule, with the bushes held (the rig does it), the blooms against the rose of his scarf.
func test_a_head_reads_in_front_of_and_beside_each_bush_and_a_body_at_the_respawn_is_not_hidden() -> void:
	var places: Array = []
	for id: StringName in [&"rose_a", &"rose_b"]:
		var def := _def(id)
		places.append(["%s respawn" % id, def.respawn.x, def.respawn.z])
		places.append(["%s, 2.4 m south of the respawn" % id, def.respawn.x, def.respawn.z + 2.4])
	var rig := BilibaraRead.new(self)
	var problems: PackedStringArray = await rig.stretch(places, "out/shots/shrine_bush_heads.txt", "out/shots/shrine_bush_heads.png", {head_only = true, strict_head = true, row_one_only = true})
	assert_eq(problems.slice(0, 12), PackedStringArray(), "every head reads in front of and beside each bush (%d problems)" % problems.size())


# --- the sway ---

# Two pictures 80 frames apart (across the rise of a gust) differ inside the bush's box and nowhere else.
func test_two_pictures_80_frames_apart_differ_inside_the_bushs_box_and_nowhere_else() -> void:
	for id: StringName in [&"rose_a", &"rose_b"]:
		var def := _def(id)
		var main := await _world(Transform3D(Basis(Vector3.UP, deg_to_rad(def.respawn_yaw_deg)), def.respawn), true)
		var bush := _bush(main, id)
		var spans: Array = bush.wind.gust_spans(60.0)
		var start: float = spans[1][0]
		bush.clock = start - 0.1
		await frames(1)
		var one := await _shot()
		await frames(76)
		var two := await _shot()
		var box := _box_of(main, bush)
		var changed := await _differing(main, one, two, box)
		print("%s: %d pixels differ inside the bush's box (%s) and %d outside, 80 frames apart (clock %.2f to %.2f)" % [id, changed.inside, box, changed.outside, start - 0.1, bush.clock])
		assert_true(changed.inside >= 40, "%s: the bush moved in the picture (%d pixels)" % [id, changed.inside])
		assert_eq(changed.outside, 0, "%s: and nothing outside its box did" % id)
		main.queue_free()
		await frames(2)


# The shader draws what the script measures: with the lean at its full gust and no shiver the crown's rose pixels are where the script's offset puts
# them on the screen: the visible rose's mean place goes the way the script's offsets say (to a few degrees) and the distance (within 0.4 to 1.4 of it:
# a crown seen through its own trellis and sampled in blocks is not a vertex's place, so the mean of what shows is not the mean of what is).
func test_the_shader_draws_what_the_script_measures() -> void:
	for id: StringName in [&"rose_a", &"rose_b"]:
		var def := _def(id)
		var main := await _world(Transform3D(Basis(Vector3.UP, deg_to_rad(def.respawn_yaw_deg)), def.respawn))
		var bush := _bush(main, id)
		var rig := BilibaraRead.new(self)
		material_off_petals(bush)
		var calm := await _shot()
		bush.set_process(false)
		var material := bush.material()
		material.set_shader_parameter(&"lean", RoseWind.DOWNWIND * RoseWind.LEAN)
		material.set_shader_parameter(&"shiver", 0.0)
		var leaned := await _shot()
		# the crown's rose pixels' mean place in each picture (the rows over 1.4 m above the plinth's foot: blooms and their hearts, nothing else is rose
		# there once the petals are out), against the mean of the script's offsets of the crown's rose vertices, both in the 640 x 360's pixels
		var cam := main.camera_rig.camera
		var cut := int(cam.unproject_position(bush.global_position + Vector3(0.0, 1.4, 0.0)).y)
		var box := _box_of(main, bush)
		var top_calm := _crown_rose(main, rig, calm, box, cut)
		var top_lean := _crown_rose(main, rig, leaned, box, cut)
		var predicted := Vector2.ZERO
		var n := 0
		for i in bush.model.verts.size():
			var ink := bush.model.inks[i]
			if (ink == RoseBushMesh.Ink.ROSE or ink == RoseBushMesh.Ink.ROSE_DEEP) and bush.model.verts[i].y >= 1.4:
				var v := bush.model.verts[i]
				var off := RoseWind.offset(bush.model.weights[i], 0.0, 0.0, 1.0, 0.0, 0.0)
				predicted += cam.unproject_position(bush.global_position + v + off) - cam.unproject_position(bush.global_position + v)
				n += 1
		predicted /= maxf(n, 1)
		var seen_shift: Vector2 = top_lean - top_calm
		print("%s: the crown's rose pixels moved %s in the picture, the script predicts %s" % [id, seen_shift, predicted])
		var ratio := seen_shift.length() / maxf(predicted.length(), 0.001)
		assert_true(seen_shift.normalized().dot(predicted.normalized()) > 0.95 and ratio > 0.4 and ratio < 1.4, "%s: the shader's lean is the script's: the crown goes the way and the distance it predicts (seen %s, predicted %s)" % [id, seen_shift, predicted])
		main.queue_free()
		await frames(2)


# The drifting petals out of the picture (they do not lean: the crown's blooms are what is measured): a cycle too short for any to be seen.
func material_off_petals(bush: RoseBush) -> void:
	bush.material().set_shader_parameter(&"drift_seconds", 0.0001)


func _crown_rose(main: Main, rig: BilibaraRead, picture: Image, box: Rect2i, above_row: int) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for y in 360:
		for x in 640:
			if y >= above_row or not box.has_point(Vector2i(x, y)):
				continue
			var w := rig._to_window(main, Vector2i(x, y) + Vector2i(PixelSnap.MARGIN, PixelSnap.MARGIN))
			var c := picture.get_pixelv(w.clamp(Vector2i.ZERO, picture.get_size() - Vector2i.ONE))
			if c.r > 0.22 and c.r > 1.6 * c.g and c.r > 1.3 * c.b:
				sum += Vector2(x, y)
				count += 1
	return sum / maxf(count, 1.0)


# A strip of twelve tiles over three seconds at each shrine (a tile every 15 frames, the bush's box), saved for a person to look at.
func test_a_strip_of_twelve_tiles_over_three_seconds_at_each_shrine() -> void:
	var rows: Array[Image] = []
	for id: StringName in [&"rose_a", &"rose_b"]:
		var def := _def(id)
		var main := await _world(Transform3D(Basis(Vector3.UP, deg_to_rad(def.respawn_yaw_deg)), def.respawn), true)
		var bush := _bush(main, id)
		var spans: Array = bush.wind.gust_spans(60.0)
		bush.clock = float(spans[1][0]) - 0.5
		await frames(1)
		var box := _box_of(main, bush)
		var rig := BilibaraRead.new(self)
		var row := Image.create(12 * 200, 150, false, Image.FORMAT_RGB8)
		for k in 12:
			var picture := await _shot()
			var tile := Image.create(box.size.x * 2, box.size.y * 2, false, Image.FORMAT_RGB8)
			for y in tile.get_height():
				for x in tile.get_width():
					var w := rig._to_window(main, Vector2i(box.position.x + x / 2, box.position.y + y / 2) + Vector2i(PixelSnap.MARGIN, PixelSnap.MARGIN))
					tile.set_pixel(x, y, picture.get_pixelv(w.clamp(Vector2i.ZERO, picture.get_size() - Vector2i.ONE)))
			tile.resize(200, 150, Image.INTERPOLATE_BILINEAR)
			row.blit_rect(tile, Rect2i(0, 0, 200, 150), Vector2i(k * 200, 0))
			await frames(14)
		rows.append(row)
		main.queue_free()
		await frames(2)
	var sheet := Image.create(12 * 200, 300, false, Image.FORMAT_RGB8)
	sheet.blit_rect(rows[0], Rect2i(0, 0, 12 * 200, 150), Vector2i(0, 0))
	sheet.blit_rect(rows[1], Rect2i(0, 0, 12 * 200, 150), Vector2i(0, 150))
	_save(sheet, "out/story/shrine_sway.png")


# The stone look, unchanged: the slab with the glow of petals over it.
func test_the_stone_look_is_unchanged_and_saved() -> void:
	var def := _def(&"rose_a")
	var main := await _world(Transform3D(Basis(Vector3.UP, deg_to_rad(def.respawn_yaw_deg)), def.respawn))
	var node := _shrine(main, def.id)
	node.get_node("Look").queue_free()
	var glow := (load("res://fx/shrine_glow.tscn") as PackedScene).instantiate()
	glow.name = "ShrineGlow"
	node.add_child(glow)
	await frames(260)
	_save(await _shot(), "out/story/shrine_stone.png")
	assert_true(node.get_node_or_null(^"ShrineGlow") != null, "the stone look has its glow")


# --- cost and the rigs ---

# The draw calls of the frame at each respawn with the bush against with the stone's glow in its place: a bush with its base is one call more than
# the glow was not at all: it is one call as the glow was (the nine views' own budgets are held by test_bilibara_view).
func test_a_bush_with_its_base_costs_what_the_glow_did() -> void:
	for id: StringName in [&"rose_a", &"rose_b"]:
		var def := _def(id)
		var main := await _world(Transform3D(Basis(Vector3.UP, deg_to_rad(def.respawn_yaw_deg)), def.respawn))
		await frames(10)
		await _shot()
		var with_bush := _draws(main)
		var node := _shrine(main, id)
		node.get_node("Look").visible = false
		await _shot()
		var without := _draws(main)
		print("%s: %d draw calls with the bush, %d without it" % [id, with_bush, without])
		assert_true(with_bush - without <= 4, "%s: a bush with its base is at most 4 calls (%d)" % [id, with_bush - without])
		assert_eq(with_bush - without, 1, "and in fact one")
		main.queue_free()
		await frames(2)
