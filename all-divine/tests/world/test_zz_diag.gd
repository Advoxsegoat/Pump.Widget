extends TestCase

func _stand_str(sq: Squad) -> String:
	var s := ""
	for c in 36:
		s += ("S" if sq._stand[c] == 1 else ("p" if sq._cells[c] == 1 else "."))
	return s

func test_diag() -> void:
	var pr := float(OS.get_environment("PR")) if OS.get_environment("PR") != "" else 1.4
	var z := float(OS.get_environment("Z")) if OS.get_environment("Z") != "" else -12.0
	var every := int(OS.get_environment("EVERY")) if OS.get_environment("EVERY") != "" else 20
	var total := int(OS.get_environment("TOTAL")) if OS.get_environment("TOTAL") != "" else 900
	var s0 := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
	(Registry.fetch(&"squads", &"hands_pack") as SquadDef).pass_range = pr
	var w: Dictionary = await PackStage.rack_walk(self, s0, Brain.new(), Vector3(-32.5, 0, z), 0.0, {tough = true, ordinary = OS.get_environment("ORD") != ""})
	await frames(2)
	for m in w.members:
		(m.brain as EnemyBrain).engage_now()
	var sq: Squad = w.squad
	var p: Actor = w.player
	for f in total:
		await frames(1)
		if f % every == 0:
			var out := "f%d " % f
			for m in w.members:
				var b := m.brain as EnemyBrain
				var sl := sq.slot_of(m) if sq != null else NAN
				out += "[%s (%.2f,%.2f) b %.0f d %.1f spot %s mode %d plan %s commit %d push %s nw %s fr %s fw %s] " % [String(m.name).substr(11), m.global_position.x, m.global_position.z, fposmod(rad_to_deg(atan2(m.global_position.x - p.global_position.x, m.global_position.z - p.global_position.z)),360.0), Vector2(m.global_position.x - p.global_position.x, m.global_position.z - p.global_position.z).length(), "nan" if is_nan(sl) else str(snappedf(rad_to_deg(sl), 1.0)), b.mode, str(b.plan() != null), b.commit_at, "1" if b.pushed.length() > 0.1 else "0", "1" if b._no_way else "0", "-" if is_nan(b.flank_range) else str(snappedf(b.flank_range,0.1)), str(b.flank_way)]
			if sq != null:
				out += " " + _stand_str(sq)
			print("DIAG ", out)
	await PackStage.free_walk(self, w)
