extends "res://tests/sandbox_trials.gd"
## Ten seconds against the ordinary stationary front dummy at each
## weapon's own preset distance. Counts actual injuries, not expected hits.
const SECONDS := 10


func _run() -> void:
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	var game := current_scene as WeaponSandbox
	var board := game.config.board
	var weapon := game.combat_weapon
	var tested := 0
	var failures := 0
	var ticks := SECONDS * Engine.physics_ticks_per_second
	print("DUMMY,index,name,distance,reach,cooldown,casts,hits,first_hit_s,damage,dps")
	for f in range(1, WorkshopForms.PROFILES.size() + 1):
		game.clear_field()
		game.reset_player()
		var lines := _lines(f, board)
		var hit := GridPatternRecognizer.recognize(lines, board)
		if hit.form != f:
			push_error("Unrecognized template %d" % f)
			quit(1)
			return
		weapon.equip(game.config, hit, lines, game.player_effects)
		game._spawn_preset(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.FRONT)
		var dummy := game.targets.get_child(0) as SandboxDummy
		var record := game._readings[1] as WeaponSandbox.Reading
		var first := -1.0
		var casts := 0
		var distance := game.START.distance_to(dummy.global_position)
		for tick in ticks:
			await physics_frame
			if weapon._age == 0.0:
				casts += 1
			if first < 0 and record.hits > 0:
				first = float(tick + 1) / Engine.physics_ticks_per_second
		var attack := weapon.attack
		print("DUMMY,%d,%s,%.2f,%.2f,%.3f,%d,%d,%.3f,%.2f,%.2f" % [f - 1, attack.title,
			distance, attack.acquisition_reach(), attack.cooldown, casts, record.hits, first, record.damage, record.damage / SECONDS])
		if record.hits == 0 or record.damage <= 0 or casts == 0:
			push_error("No front dummy attack: " + attack.title)
			failures += 1
		tested += 1
	game.clear_field()
	await process_frame
	print("DUMMY RESULTS %d weapons, %d failures" % [tested, failures])
	quit(0 if failures == 0 else 1)
