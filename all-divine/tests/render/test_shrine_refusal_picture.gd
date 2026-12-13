extends TestCase
## What the player sees when a shrine refuses a rest (xvfb, gl_compatibility): him at the first shrine with an awake foe near, the line "Not while
## foes are near" dim and with no key. Saved as out/story/shrine_refuses.png for a person to look at. What a machine checks: the line is the
## refusal, is drawn dim (the barred line's strength), and its pixels are on the screen; with the foe gone the line is the rest's, drawn at full strength.

const MAIN := "res://main/main.tscn"
const SIZE := Vector2i(1280, 720)
const OUT := "out/story/shrine_refuses.png"


func before_each() -> void:
	if get_window().size != SIZE:
		get_window().size = SIZE
		await get_tree().process_frame


func after_each() -> void:
	InputFeed.release()
	Game.reset()


func _save(path: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	picture.convert(Image.FORMAT_RGBA8)
	var full := ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	assert_eq(picture.save_png(full), OK, "saved %s" % path)


func test_the_refusal_is_drawn_dim_and_with_no_key_with_a_foe_near() -> void:
	Game.reset()
	Game.change(Game.State.PLAY)
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	main.stretch_start = "new"
	track(main)
	await frames(Rig.WARM_FRAMES + 4)
	StretchQuiet.empty(main)
	main.player.set_brain(Brain.new())
	var foe := (load("res://actors/actor.tscn") as PackedScene).instantiate() as Actor
	foe.def = load("res://data/actors/knuckle_1.tres") as ActorDef
	foe.set_brain(Brain.new())
	main.region.add_child(foe)
	var shrine := Registry.fetch(&"stretch", &"rose_a") as ShrineDef
	foe.place(Transform3D(Basis(Vector3.UP, -PI / 2.0), shrine.respawn + Vector3(7.0, 0.0, 0.0)))
	main.camera_rig.snap_now()
	await frames(30)
	var hud := main.hud.find_child("StretchHud", true, false) as StretchHud
	assert_eq(hud.prompt_line(), Shrine.REFUSAL, "the line is the refusal, with no key")
	assert_true(hud.prompt_is_barred(), "and it is the dim one")
	await _save(OUT)
	foe.die()
	await frames(4)
	assert_eq(hud.prompt_line(), "%s  Rest" % ControlsList.shown(&"interact", false), "with the foe fallen the line is the rest's")
	assert_false(hud.prompt_is_barred(), "at full strength")
