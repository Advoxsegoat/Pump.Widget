extends TestCase
## The CI workflow (.github/workflows/all-divine.yml, at the repository root, outside res://).
##
## - The builds wait for the headless tests and the clip checker (the export job needs the test job): the spec
##   says the build fails when the clip checker fails.
## - The three builds are uploaded before the Linux build is run, so a stray log line in a run check cannot
##   withhold the Windows build; the job still fails on it.
## - The workflow's token can only read the repository.
##
## The file is read as lines: a top-level key has no indent, a job two spaces, a job's key four, and a step
## starts with "      - ".

const WORKFLOW := "../.github/workflows/all-divine.yml"
## The steps of the export job that run the Linux build.
const RUN_CHECKS: PackedStringArray = ["Self-test of the Linux build", "The Linux build starts and quits cleanly"]


func test_the_token_only_reads() -> void:
	var lines := _lines()
	var block := _block(lines, "permissions:", 0)
	assert_eq(block, PackedStringArray(["  contents: read"]), "a top-level permissions block with contents: read and nothing else")


func test_the_builds_wait_for_the_tests() -> void:
	var export_job := _block(_lines(), "  export:", 2)
	assert_false(export_job.is_empty(), "there is an export job")
	assert_true(export_job.has("    needs: [test]"), "the export job needs the test job (headless suite and clip checker)")


func test_the_headless_job_plays_the_combat_bot_over_two_seeds() -> void:
	var steps := _steps(_block(_lines(), "  test:", 2))
	var bot: Array = Array(steps).filter(func(text: String) -> bool: return text.contains("name: Combat bot\n"))
	assert_eq(bot.size(), 1, "the headless job has a bot step")
	if bot.size() == 1:
		assert_true(bot[0].contains("run_bot.gd -- --seeds=1-2 --frames=3600 --policy=mixed"), "seeds 1 and 2, 3,600 frames, the mixed policy: %s" % bot[0])


func test_the_headless_job_also_plays_the_counter_policy() -> void:
	var steps := _steps(_block(_lines(), "  test:", 2))
	var bot: Array = Array(steps).filter(func(text: String) -> bool: return text.contains("name: Combat bot, the other policies"))
	assert_eq(bot.size(), 1, "a second bot step, for what the suite is too short to hold")
	if bot.size() == 1:
		assert_true(bot[0].contains("--policy=counter"), bot[0])


func test_the_headless_job_plays_one_seed_of_the_masher() -> void:
	# A player who only mashes must not crash the game or soft-lock a fight: the bot's `mash` policy presses sway and palm all
	# the time. One short seed is enough to see it (its numbers are in notes/f1-feel.md).
	var steps := _steps(_block(_lines(), "  test:", 2))
	var bot: Array = Array(steps).filter(func(text: String) -> bool: return text.contains("name: Combat bot, the masher"))
	assert_eq(bot.size(), 1, "a third bot step, for the masher")
	if bot.size() == 1:
		assert_true(bot[0].contains("run_bot.gd -- --seeds=1 --frames=3600 --policy=mash"), "one seed, 3,600 frames, the mash policy: %s" % bot[0])
		assert_false(bot[0].contains("--reaction"), "at the bot's default reaction: %s" % bot[0])


func test_the_builds_are_uploaded_before_the_linux_build_runs() -> void:
	var steps := _steps(_block(_lines(), "  export:", 2))
	var uploads: Array[int] = []
	var checks: Array[int] = []
	for i in steps.size():
		var text := steps[i]
		if text.contains("uses: actions/upload-artifact@"):
			uploads.append(i)
		for check in RUN_CHECKS:
			if text.contains("name: " + check):
				checks.append(i)
	assert_eq(uploads.size(), 3, "three uploads: Linux, Windows, Web")
	assert_eq(checks.size(), RUN_CHECKS.size(), "both run checks are there")
	if uploads.is_empty() or checks.is_empty():
		return
	assert_true(uploads.max() < checks.min(), "every upload (steps %s) comes before the run checks (steps %s)" % [uploads, checks])


func test_the_render_job_runs_the_whole_suite_in_shards() -> void:
	# A software renderer draws every frame of every test, so the suite is split over parallel jobs: the matrix
	# must name every shard from 1 to n, and the run line must pass each one of the same n.
	var job := _block(_lines(), "  render:", 2)
	assert_false(job.is_empty(), "there is a render job")
	var shards := PackedStringArray()
	var count := ""
	for line in job:
		var body := line.strip_edges()
		if body.begins_with("shard: ["):
			shards = body.trim_prefix("shard: [").trim_suffix("]").replace(" ", "").split(",")
		if body.begins_with("run: tools/test.sh --render --shard=${{ matrix.shard }}/"):
			count = body.get_slice("/", body.get_slice_count("/") - 1)
	assert_true(shards.size() >= 2, "the matrix lists the shards (%s)" % [shards])
	assert_eq(count, str(shards.size()), "the run line splits the suite into as many shards as the matrix lists")
	for i in shards.size():
		assert_eq(shards[i], str(i + 1), "the shards are 1 to %d, each once" % shards.size())
	assert_true(job.has("      fail-fast: false"), "one shard failing does not stop the others")


# test.sh stops a shard after TEST_TIMEOUT seconds: a guard against a hung test, not a budget. By the weights (seconds in a
# render shard, tests/shard_weights.txt) no shard may come near it: when this fails, add a shard to the matrix and the run line,
# or refresh the weights from CI's logs if they have gone stale.
func test_no_render_shard_is_dealt_more_than_three_quarters_of_its_cap() -> void:
	var job := _block(_lines(), "  render:", 2)
	var count := 0
	var cap := 0
	for line in job:
		var body := line.strip_edges()
		if body.begins_with("run: tools/test.sh --render --shard=${{ matrix.shard }}/"):
			count = body.get_slice("/", body.get_slice_count("/") - 1).to_int()
		if body.begins_with("TEST_TIMEOUT:"):
			cap = body.trim_prefix("TEST_TIMEOUT:").replace('"', "").strip_edges().to_int()
	assert_true(count >= 2 and cap > 0, "the render job names its shards (%d) and its cap (%d s)" % [count, cap])
	if count < 2 or cap <= 0:
		return
	var files := TestRunner.discover("res://tests", true)
	var weights := TestRunner.read_weights(TestRunner.WEIGHTS)
	var loads := PackedInt32Array()
	for index in range(1, count + 1):
		var total := 0.0
		for path in TestRunner.shard_for_run(files, index, count):
			total += float(weights.get(path, TestRunner.DEFAULT_WEIGHT))
		loads.append(int(total))
	var heaviest := 0
	for load in loads:
		heaviest = maxi(heaviest, load)
	assert_true(heaviest * 4 <= cap * 3, "the heaviest of %d shards is dealt %d s of a cap of %d s (%s)" % [count, heaviest, cap, loads])


func test_the_python_tools_step_installs_the_pinned_libraries_and_runs_the_portrait_tests() -> void:
	# The sketch tool needs Pillow and numpy, which the runner's own Python may not have: the step installs them at the
	# versions the tool was made with, before it runs the tool's tests. They go into a venv of the step's own, and the
	# portrait tests run with that venv's Python: a plain `pip install` on a runner lands in the user's site folder, which
	# the isolated mode the tests run in (-I) does not read (CI said "No module named 'numpy'").
	var steps := _steps(_block(_lines(), "  test:", 2))
	var found := ""
	for step in steps:
		if step.contains("name: Python tools' tests"):
			found = step
	assert_false(found.is_empty(), "the headless job has a Python tools' step")
	var venv := found.find("python3 -m venv \"$RUNNER_TEMP/tools-venv\"")
	var install := found.find("\"$RUNNER_TEMP/tools-venv/bin/python\" -m pip install --quiet pillow==12.3.0 numpy==2.5.3")
	var portraits := found.find("\"$RUNNER_TEMP/tools-venv/bin/python\" -I -m unittest discover -s tools/portraits/tests")
	assert_true(venv >= 0, "the step makes a venv of its own")
	assert_true(install >= 0, "the step installs pillow==12.3.0 and numpy==2.5.3 into the venv")
	assert_true(portraits >= 0, "the step runs the portrait tests with the venv's Python, isolated")
	assert_true(venv < install and install < portraits, "the venv is made, then the libraries are installed, then the portrait tests run")
	assert_true(found.contains("python3 -I -m unittest discover -s tools/test/tests"), "the step runs the tests of the shard-weights tool")
	assert_false(found.contains("\n          python3 -m pip install"), "nothing is installed into the runner's own Python (the isolated tests could not see it)")


func _lines() -> PackedStringArray:
	var path := ProjectSettings.globalize_path("res://").path_join(WORKFLOW).simplify_path()
	assert_true(FileAccess.file_exists(path), "%s is there" % path)
	return FileAccess.get_file_as_string(path).split("\n")


# The lines under `header` (a line at `indent` spaces), up to the next line at that indent or less.
# Blank lines and comments are left out.
func _block(lines: PackedStringArray, header: String, indent: int) -> PackedStringArray:
	var found := PackedStringArray()
	var inside := false
	for line in lines:
		var body := line.strip_edges()
		if body.is_empty() or body.begins_with("#"):
			continue
		var depth := line.length() - line.lstrip(" ").length()
		if inside and depth <= indent:
			break
		if inside:
			found.append(line.rstrip(" "))
		elif depth == indent and line.rstrip(" ") == header:
			inside = true
	return found


# A job's steps, each as its lines joined by newlines.
func _steps(job: PackedStringArray) -> PackedStringArray:
	var steps := PackedStringArray()
	var inside := false
	for line in job:
		if line == "    steps:":
			inside = true
		elif inside and line.begins_with("      - "):
			steps.append(line)
		elif inside and line.begins_with("        ") and not steps.is_empty():
			steps[-1] += "\n" + line
		elif inside and not line.begins_with("      "):
			inside = false
	return steps


func test_the_render_job_installs_ffmpeg_so_the_animatic_is_made_in_ci_and_not_skipped() -> void:
	# tests/render/test_story_shots.gd makes the animatic with tools/animatic.sh, which needs ffmpeg (and ffprobe, which comes with
	# it). The render job installs its own packages and the runner image is not promised to have it: the test fails there, and does
	# not skip, when it is missing, so the install line must name it.
	var steps := _steps(_block(_lines(), "  render:", 2))
	var installs: Array = Array(steps).filter(func(text: String) -> bool: return text.contains("apt-get install"))
	assert_eq(installs.size(), 1, "the render job installs its packages in one step")
	if installs.size() != 1:
		return
	var words := PackedStringArray()
	for line: String in String(installs[0]).split("\n"):
		if line.strip_edges().begins_with("sudo apt-get install"):
			words = line.strip_edges().split(" ")
	assert_true(words.has("xvfb"), "it still installs the virtual display: %s" % [words])
	assert_true(words.has("ffmpeg"), "and ffmpeg, for the animatic: %s" % [words])


func test_the_linux_builds_self_test_plays_the_yard_and_its_boot_check_is_a_players_run() -> void:
	# The game now starts in the town for a player's run (Main.parse_stretch). The self-test names itself (`-- --selftest`: the circuit
	# is the yard's Knuckle) and so is the yard's whatever the start is; the boot check gives no flag at all, so it boots the town as
	# a player's game does, and an error in the town's scenes or scripts in the exported build fails it.
	var steps := _steps(_block(_lines(), "  export:", 2))
	var self_test: Array = Array(steps).filter(func(text: String) -> bool: return text.contains("name: Self-test of the Linux build"))
	var boot: Array = Array(steps).filter(func(text: String) -> bool: return text.contains("name: The Linux build starts and quits cleanly"))
	assert_eq(self_test.size(), 1, "one self-test step")
	assert_eq(boot.size(), 1, "one boot step")
	if self_test.size() == 1:
		assert_true(self_test[0].contains("all-divine.x86_64 --headless -- --selftest"), "the self-test is `-- --selftest`: %s" % self_test[0])
		assert_false(self_test[0].contains("--stretch"), "and asks for no town: %s" % self_test[0])
	if boot.size() == 1:
		assert_true(boot[0].contains("all-divine.x86_64 --headless --quit-after 120"), "the boot check: %s" % boot[0])
		assert_false(boot[0].contains(" -- "), "with no user flag, so it is a player's run: %s" % boot[0])
