extends TestCase
## The notice's words (F3 systems Task 6, the fix round F5): since the owner's amendment the Bell slows the Pack and does not get rid of it,
## so the notice says "slows" and no line says "breaks". (The hint test, test_items_notes.gd, holds that the notice mentions the bell.)


func test_the_notice_does_not_say_the_bell_breaks_the_pack() -> void:
	var note := Registry.fetch(&"stretch", &"note_rack") as NoteDef
	var text := " ".join(note.lines).to_lower()
	assert_true(text.contains("slows"), "the notice says the bell slows it (%s)" % text)
	for line in note.lines:
		assert_false(line.to_lower().contains("breaks"), "no line says it breaks: %s" % line)
	assert_eq(note.lines, PackedStringArray(["POSTED: The Pack keeps the yard's time.", "A bell kept where the lamp is lit", "slows it."]), "its three lines")
	assert_true(note.placeholder, "(still a placeholder)")
