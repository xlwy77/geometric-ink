extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/workshop_game.tscn")
	await scene_changed
	await _two_staves(current_scene as WorkshopGame)
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	await _secondary_fold(current_scene as WeaponSandbox)
	print("INK DUAL LOADOUT %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _two_staves(game: WorkshopGame) -> void:
	var first := game.combat_weapon
	game._finish_battle(1)
	var draft := game.editor._draft
	draft.edit_slot(1)
	game.editor._edit_line(Vector2i(1, 2), Vector2i(3, 2))
	var previews := game.editor.equipped_attacks(draft)
	game._depart(draft)
	var second := game.player.rack.off_hand
	_check(game.combat_weapon == first and second != null and previews.size() == 2,
			"departure reuses the main weapon node and mounts a second staff")
	if second == null or previews.size() != 2:
		paused = false
		return
	_check(first.attack == previews[0] and second.attack == previews[1],
			"both equipped weapons use the exact previewed snapshots")
	_check(first.grip_position().distance_to(second.grip_position()) > 12.0
			and "主手" in game.hud.workshop_status and "副手" in game.hud.workshop_status,
			"identical weapons have separate idle grips and both appear in the battle HUD")
	game._next_spawn = game.config.waves[game.wave - 1].spawns.size()
	game._spawn_enemy_at(&"enemy.dot", game.player.global_position + Vector2(53, 0), 0.0)
	var enemy := game.enemies.get_child(-1) as InkEnemy
	enemy.set_physics_process(false)
	enemy.health.maximum = 200
	enemy.health.current = 200
	var hits: Array[int] = []
	enemy.health.damaged.connect(func(_amount: float) -> void: hits.append(Engine.get_physics_frames()))
	for i in 28:
		await physics_frame
	_check(hits.size() == 2 and hits[1] > hits[0] and first._hitbox.hits.has(enemy.hurtbox.get_instance_id())
			and second._hitbox.hits.has(enemy.hurtbox.get_instance_id()),
			"identical staves each hit the same enemy on a distinct physics frame")
	_check(is_equal_approx(enemy.health.current, 200.0 - first.attack.damage - second.attack.damage),
			"damage includes exactly one strike from each independent hitbox")
	game._finish_battle(2)
	_check(not first.is_physics_processing() and not second.is_physics_processing()
			and not first.has_trails() and not second.has_trails()
			and not first.has_pending_beat() and not second.has_pending_beat(),
			"wave recovery clears and stops both weapons")
	draft = game.editor._draft
	draft.swap_slots(0, 2)
	game.editor._refresh()
	game._depart(draft)
	_check(game.player.rack.equipped_weapons() == [first] and first.is_physics_processing()
			and game.ledger.slot_strokes(0).is_empty() and not game.ledger.slot_strokes(1).is_empty()
			and not game.ledger.slot_strokes(2).is_empty(),
			"the remaining active slot resumes as main hand and the reserve weapon stays off the rack")


func _secondary_fold(sandbox: WeaponSandbox) -> void:
	sandbox._toggle_workshop()
	var draft := sandbox.editor._draft
	draft.edit_slot(1)
	sandbox.editor._edit_line(Vector2i(1, 2), Vector2i(3, 2))
	sandbox.editor._edit_line(Vector2i(3, 2), Vector2i(2, 0))
	sandbox._apply(draft)
	var second := sandbox.player.rack.off_hand
	_check(second != null and second.equipped_form == GridPatternRecognizer.Form.BEND,
			"the sandbox equips a fold in the second active slot")
	if second == null:
		paused = false
		return
	var main := sandbox.combat_weapon
	var staff_attack := main.attack
	sandbox._spawn_preset(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.FRONT)
	for i in 3:
		await physics_frame
	var first_age := main._age
	var existing_effect := Node2D.new()
	sandbox.player_effects.add_child(existing_effect)
	sandbox._set_comparison_fold(true)
	_check(second.attack.mode == WorkshopSliceConfig.Mode.SPLIT_SWEEP
			and main.attack == staff_attack and main._age == first_age and first_age >= 0
			and existing_effect.get_parent() == sandbox.player_effects,
			"changing fold mode affects the off-hand fold without cancelling the staff")
	var comparison := second.attack
	sandbox._toggle_workshop()
	sandbox.editor._draft.swap_slots(1, 2)
	sandbox._cancel()
	_check(sandbox.player.rack.off_hand == second and second.attack == comparison
			and not sandbox.ledger.slot_strokes(1).is_empty() and sandbox.ledger.slot_strokes(2).is_empty(),
			"cancelling a swap preserves both committed weapons and their current attack snapshots")
	sandbox._set_comparison_fold(false)
	_check(second.attack.mode == WorkshopSliceConfig.Mode.BOOMERANG and main.attack == staff_attack,
			"the off-hand fold can return to its normal flight behavior")
	sandbox.clear_field()
	_check(sandbox.targets.get_child_count() == 0 and sandbox.player_effects.get_child_count() == 0
			and main._age < 0 and second._age < 0 and sandbox.player.rack.off_hand == second,
			"clearing the sandbox resets both attacks and keeps both weapons equipped")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
