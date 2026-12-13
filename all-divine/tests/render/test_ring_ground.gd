extends TestCase
## The Bell's ground ring on each ground of the town (xvfb, gl_compatibility): the ring as the game makes it (the run's radius, width, fill and
## colour), held at 3.5 m with nothing moving, drawn on the cobble, the slate, the tan earth and the snow, and the same picture without it. What is
## measured is how far the ring's colour is from the ground it lies on, at points all round the ring's band (the middle of its width), as the
## distance between the two pixels' colours in sRGB (each channel 0 to 1; the distance of black and white is 1.73); the middle of a ring all
## round is taken (its median), so that a wall or a kerb across part of the ring does not decide it.
##
## The pale rose was measured first (the numbers in the test's output, the worst on the snow): the ring turned to pale gold must be at least as far
## from every ground as the rose was from the worst of them (ROSE_WORST).

const MAIN := "res://main/main.tscn"
const SIZE := Vector2i(1280, 720)
## Where the grounds are (world/bilibara/layout.txt): a cobble street, a cold slate plate, tan earth, and the snow of the south-east.
const GROUNDS := {
	cobble = Vector3(5.0, 0.0, 0.0),
	slate = Vector3(-35.0, 0.0, 0.0),
	tan_earth = Vector3(27.5, 0.0, -35.0),
	pale = Vector3(33.5, 0.0, -34.0),
	drift_a = Vector3(8.0, 0.0, 6.5),
	drift_b = Vector3(12.0, 0.0, 6.5),
}
const AT_RADIUS := 3.5
## The luma a snow drift's pixel is at least, and a bluish tint (blue over red) tells it from the plain ground.
const SNOW_LUMA := 0.72
## A pixel the ring changed by more than this (the distance of its colour) is the ring's.
const TOUCHED := 0.04
## The ring's dark edge (the shader's `edge`), outside it and just inside it.
const RING_EDGE := 0.16
const SAMPLES := 60
## The distance from the ground the pale rose gave on the worst ground (measured first: see the output of this test with the colour at Hud.ROSE).
const ROSE_WORST := 0.702


func before_each() -> void:
	RoseBush.hold(get_tree(), false)
	if get_window().size != SIZE:
		get_window().size = SIZE
		await get_tree().process_frame


func after_each() -> void:
	Game.reset()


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


func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


# The ring's own pixels are those along a line out from its middle, from just inside its dark edge to just outside the outer one, that differ from the
# picture without the ring by more than TOUCHED; the distance of one angle is the mean distance of those pixels to the ground under them, and the ring's
# is the median of the angles (with `snow_only`, of the angles over snow: a ground of luma SNOW_LUMA or more and bluish, a drift against a kerb).
func _median(main: Main, at: Vector3, with_ring: Image, without: Image, snow_only := false) -> float:
	var rig := BilibaraRead.new(self)
	var camera := main.camera_rig.camera
	var spread: Array[float] = []
	var from := AT_RADIUS - StretchRun.RING_WIDTH - RING_EDGE - 0.02
	var to := AT_RADIUS + RING_EDGE + 0.02
	for k in SAMPLES:
		var angle := TAU * float(k) / float(SAMPLES)
		var total := 0.0
		var count := 0
		var snow := 0
		var steps := 24
		for j in steps + 1:
			var r := lerpf(from, to, float(j) / float(steps))
			var p_at := at + Vector3(sin(angle) * r, GroundWave.LIFT, cos(angle) * r)
			var w := rig._to_window(main, Vector2i(camera.unproject_position(p_at))).clamp(Vector2i.ZERO, with_ring.get_size() - Vector2i.ONE)
			var ground := without.get_pixelv(w)
			var d := _dist(with_ring.get_pixelv(w), ground)
			if d > TOUCHED:
				total += d
				count += 1
				if 0.2126 * ground.r + 0.7152 * ground.g + 0.0722 * ground.b >= SNOW_LUMA and ground.b >= ground.r:
					snow += 1
		if count == 0 or (snow_only and snow * 2 < count):
			continue
		spread.append(total / float(count))
	if spread.size() < 3:
		return -1.0
	spread.sort()
	return spread[spread.size() / 2]


func _ring(main: Main, at: Vector3, colour: Color, edge := 0.12) -> GroundWave:
	var wave := GroundWave.make(StretchRun.RING_RADIUS, 1000.0, colour, StretchRun.RING_WIDTH, StretchRun.RING_FILL)
	wave.set_edge(edge)
	main.region.add_child(wave)
	wave.global_position = Vector3(at.x, GroundWave.LIFT, at.z)
	# held at AT_RADIUS: the ring eases out (1 - (1 - t)^2), so the time that gives it is solved for
	var grown := AT_RADIUS / StretchRun.RING_RADIUS
	wave._age = (1.0 - sqrt(1.0 - grown)) * 1000.0
	wave._show()
	wave.set_physics_process(false)
	return wave


func test_the_ring_reads_on_every_ground_as_far_as_the_rose_did_on_the_worst() -> void:
	Game.reset()
	Game.change(Game.State.PLAY)
	var main := track((load(MAIN) as PackedScene).instantiate()) as Main
	await frames(5)
	main.enter_stretch()
	StretchQuiet.empty(main)
	main.player.set_brain(Brain.new())
	main.player.freeze(100000000)
	main.hud.visible = false
	RoseBush.hold(get_tree(), true)
	var rose_worst := INF
	var gold_worst := INF
	var lines := PackedStringArray()
	var sheet: Array[Image] = []
	for ground: String in GROUNDS:
		var at: Vector3 = GROUNDS[ground]
		main.player.place(Transform3D(Basis(), at))
		main.player.visible = false
		main.camera_rig.snap_now()
		await frames(20)
		var none := await _shot()
		var numbers := {}
		for entry: Array in [["rose", Hud.ROSE, 0.12], ["now", StretchRun.RING_COLOUR, StretchRun.RING_EDGE]]:
			var wave := _ring(main, at, entry[1], entry[2])
			await frames(2)
			var shown := await _shot()
			numbers[entry[0]] = _median(main, at, shown, none, ground.begins_with("drift"))
			_save(shown, "out/story/ring_ground_%s_%s.png" % [ground, entry[0]])
			wave.free()
		rose_worst = minf(rose_worst, numbers["rose"])
		gold_worst = minf(gold_worst, numbers["now"])
		lines.append("%s: Hud.ROSE %.3f, the ring's colour %.3f" % [ground, numbers["rose"], numbers["now"]])
		assert_true(numbers["now"] >= numbers["rose"], "%s: the ring's colour is %.3f from the ground, the rose (with the old edge, measured in this run) %.3f: it must be at least as far" % [ground, numbers["now"], numbers["rose"]])
		if ROSE_WORST > 0.0:
			assert_true(numbers["now"] >= ROSE_WORST, "%s: the ring is %.3f from the ground, at least the rose's worst %.3f" % [ground, numbers["now"], ROSE_WORST])
	print("RING ground: %s | worst: rose %.3f, now %.3f" % [lines, rose_worst, gold_worst])
	assert_true(ROSE_WORST > 0.0, "(the rose's worst is written in the test: it was %.3f)" % rose_worst)
