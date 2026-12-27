extends SceneTree

const SCENE: String = "res://scenes/weapon_sandbox.tscn"
const PROJECTILE: PackedScene = preload("res://scenes/combat/projectile.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(SCENE) != OK:
		quit(1)
		return
	await scene_changed
	var sandbox: WeaponSandbox = current_scene as WeaponSandbox
	_check(sandbox != null and not paused and sandbox.unlimited and sandbox.targets.get_child_count() == 0,
		"sandbox opens independently with a free stick, unlimited trial, and an empty arena")
	_check(sandbox != null and sandbox.scene_file_path == SCENE, "sandbox can still start directly")
	_check(not sandbox.tools.fold_comparison_button.button_pressed and sandbox.tools.fold_comparison_button.text == "折角：回旋",
		"the sandbox defaults to the returning fold")
	var tooltip := sandbox.tools.stream_button.get_theme_stylebox(&"panel", &"TooltipPanel") as StyleBoxFlat
	var text := sandbox.tools.stream_button.get_theme_color(&"font_color", &"TooltipLabel")
	_check(tooltip != null and tooltip.bg_color.a == 1.0 and tooltip.bg_color.get_luminance() - text.get_luminance() > 0.6,
		"toolbar instructions have an opaque high-contrast background above the second row")
	await _edit_and_apply(sandbox)
	await _targets_and_reset(sandbox)
	await _melee_growth(sandbox)
	_key(KEY_TAB)
	_check(paused and sandbox.tools.fold_comparison_button.button_pressed,
		"scene can be left with an open workshop and the comparison enabled")
	if change_scene_to_file("res://scenes/workshop_game.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var official: WorkshopGame = current_scene as WorkshopGame
	_check(not paused and official.wave == 1 and official.ledger.balance == 0 and official.ledger.purchases == 0
		and official.ledger.strokes().size() == 1 and not official.ledger.set_sandbox_budget(99, true),
		"leaving an open trial unpauses the tree and does not leak weapon, wallet or overdraft")
	var official_lines: Array[BoardStroke] = official.ledger.strokes()
	official_lines.append(BoardStroke.new(2, Vector2i(3, 2), Vector2i(2, 0)))
	var official_fold: WorkshopAttack = WorkshopAttack.resolve(official.config,
		GridPatternRecognizer.recognize(official_lines, official.config.board), official_lines)
	_check(official_fold.mode == WorkshopSliceConfig.Mode.BOOMERANG, "the same fold still resolves as a returning weapon in official play")
	if change_scene_to_file(SCENE) != OK:
		quit(1)
		return
	await scene_changed
	await _hammer_from_starter(current_scene as WeaponSandbox)
	_stream_timing()
	await _continuous_trial(current_scene as WeaponSandbox)
	print("INK WEAPON SANDBOX %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _stream_timing() -> void:
	var stream := WeaponSandbox.Stream.new()
	stream.active = true
	var last := 0
	var count := 0
	var rising := true
	for stage in WeaponSandbox.Stream.INTERVALS.size():
		var start := stream.spawned
		for frame in 900:
			stream.due(1.0 / 60.0, 0)
		count = stream.spawned - start
		rising = rising and count > last
		last = count
	_check(rising and stream.stage == 8 and stream.limit() == 40, "each 15s interval adds pressure up to tier 8")
	var at_limit := stream.spawned
	for frame in 1800:
		stream.due(1.0 / 60.0, stream.limit())
	_check(stream.spawned == at_limit and stream.due(1.0 / 60.0, 0) and not stream.due(1.0 / 60.0, 1),
		"after a long time at capacity, freed slots do not cause a burst")


func _continuous_trial(game: WeaponSandbox) -> void:
	game.clear_field()
	game.reset_player()
	var toggle := game.tools.stream_button
	var weapon := game.combat_weapon
	var balance := game.ledger.balance
	var equipment := weapon.attack
	await _ticks(4)
	_check(not game.stream.started and game.stream_targets.get_child_count() == 0, "idle sandbox stays empty")
	_click(toggle)
	await _ticks(3)
	_check(game.stream.active and game.stream.spawned == 1 and game._readings.is_empty(),
		"button starts mixed enemies without the individual target captions")
	if not game.stream.active:
		return
	var first := game.stream_targets.get_child(0) as InkEnemy
	var early_hp := first.health.maximum
	var original := first.global_position
	_check(first.kind == InkEnemy.Kind.DOT and first.target == game.player and first.shots == game.enemy_shots,
		"starts with the same live dot as the official game")
	_click(toggle)
	var stopped := game.stream.elapsed
	await _ticks(80)
	_check(not game.stream.active and game.stream.elapsed == stopped and game.stream.spawned == 1
		and first.global_position.distance_to(original) > 50.0, "pause freezes arrivals, not the enemies")
	first.health.take_damage(999.0)
	await _ticks(2)
	_check(game.stream.kills == 1 and game.stream.damage == early_hp, "overkill is excluded and paused enemies count")
	game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + Vector2.RIGHT * 400, game.START)
	(game.targets.get_child(0) as SandboxDummy).health.take_damage(45.0)
	_check(game.stream.damage == early_hp and game._readings[1].hits == 1, "manual dummy damage stays independent")
	_click(toggle)
	await _ticks(4)
	_key(KEY_TAB)
	var empty_time := game.stream.elapsed
	await _ticks(5)
	_check(paused and game.stream.active and game.stream.elapsed == empty_time, "workshop pauses the entire trial")
	game.editor._request_departure()
	await _ticks(3)
	_check(not paused and game.stream.active and game.stream.elapsed > empty_time and game.stream.kills == 1,
		"applying a loadout resumes the same trial")
	game.player.health.take_damage(150.0)
	var death_time := game.stream.elapsed
	_check(game.stream.taken == game.player.health.maximum and game.stream.defeats == 1
		and game.stream.first_defeat == death_time and game.player.health.current == game.player.health.maximum,
		"automatic recovery records one defeat and its time")
	game.reset_player()
	_check(game.stream.defeats == 1 and game.stream.kills == 1, "player reset does not restart the trial")

	# Advance only the director. No movement or weapon hits until after the cap check.
	game.player.global_position = InkRules.ARENA.position + Vector2(35, 50)
	var safe := true
	var snipers := 0
	var bulwarks := 0
	var late_dot: InkEnemy
	for i in 200:
		var before := game.stream.spawned
		game._physics_process(1.0)
		if before == game.stream.spawned:
			continue
		var unit := game.stream_targets.get_child(-1) as InkEnemy
		safe = safe and unit.global_position.distance_to(game.player.global_position) >= WeaponSandbox.Stream.SAFE_DISTANCE
		match unit.kind:
			InkEnemy.Kind.DOT: late_dot = unit
			InkEnemy.Kind.SNIPER: snipers += 1
			InkEnemy.Kind.BULWARK: bulwarks += 1
	_check(safe and late_dot != null and late_dot.health.maximum > early_hp, "safe perimeter and stronger reinforcements")
	_check(snipers > 0 and snipers <= WeaponSandbox.Stream.MAX_SNIPERS
		and bulwarks > 0 and bulwarks <= WeaponSandbox.Stream.MAX_BULWARKS, "special enemies join in limited numbers")
	var capacity := game.stream.limit()
	_check(game.stream_targets.get_child_count() == capacity and game.targets.get_child_count() == 1,
		"soft cap keeps manual targets available")
	game.player.health.take_damage(150.0)
	_check(game.stream.defeats == 2 and game.stream.first_defeat == death_time, "first defeat time stays stable")
	late_dot.health.take_damage(999.0)
	await _ticks(4)
	_check(game.stream_targets.get_child_count() == capacity and game.stream.kills == 2, "a vacancy refills during sustained pressure")
	game.tools.clear_requested.emit()
	_check(not toggle.button_pressed and not game.stream.started and game.stream.elapsed == 0 and game.stream.kills == 0
		and game.stream.first_defeat < 0.0 and game.stream.damage == 0.0 and game.stream.taken == 0.0
		and game.stream_targets.get_child_count() == 0 and game.targets.get_child_count() == 0
		and game.ledger.balance == balance and weapon.attack.form == equipment.form, "clear resets stream only, preserving loadout and ink")
	game.reset_player()
	_click(toggle)
	await _ticks(3)
	_check((game.stream_targets.get_child(0) as InkEnemy).global_position.distance_to(original) < 4.0, "repeatable opening after clear")
	game.clear_field()


func _hammer_from_starter(sandbox: WeaponSandbox) -> void:
	# Keep the starter as the shaft. Only add the four outline strokes at its tip.
	var board := sandbox.editor
	var starter := sandbox.combat_weapon.attack
	var starter_length := starter.endpoints[0].distance_to(starter.endpoints[1])
	_key(KEY_TAB)
	await process_frame
	_line(board.grid, Vector2i(3, 1), Vector2i(3, 3))
	_line(board.grid, Vector2i(3, 3), Vector2i(4, 3))
	_line(board.grid, Vector2i(4, 3), Vector2i(4, 1))
	_line(board.grid, Vector2i(4, 1), Vector2i(3, 1))
	var previewed := board._preview.attack
	_check(board._preview._previous == starter and is_equal_approx(board._preview._grid_pixels, 30.0)
			and "每格 30 px" in board._grid_caption.text,
			"side-by-side preview compares the current shaft with the new head using the battle grid scale")
	_check(previewed != null and previewed.form == GridPatternRecognizer.Form.HAMMER and not board.depart_button.disabled,
			"four added lines turn the starter into the named hammer in the real board preview")
	_check("柄长 2.00 格" in board._details.text and "锤头面积 2.00 平方格" in board._details.text and "冲击半径" in board._details.text,
			"the workshop shows independent reach and impact measurements for the author's drawing")
	if previewed == null or previewed.form != GridPatternRecognizer.Form.HAMMER:
		return
	_check(is_equal_approx(starter_length, 60.0) and is_equal_approx(previewed.hammer_handle.length(), starter_length)
			and is_equal_approx(previewed.endpoints[0].distance_to(previewed.endpoints[1]), starter_length),
			"the starter remains a 60-pixel shaft when a head is added in the actual workshop")
	var contact_pose := previewed.reference_pose(previewed.beats[0].at)
	var far_edge: float = -INF
	for endpoint in previewed.endpoints:
		far_edge = maxf(far_edge, (contact_pose * endpoint).x - contact_pose.origin.x)
	_check(is_equal_approx(far_edge, starter_length + 30.0), "the full head extends one more cell beyond the original shaft")
	_click(board.depart_button)
	var weapon := sandbox.combat_weapon
	_check(not paused and weapon.attack == previewed and sandbox.ledger.recognize().rule_id == &"pattern.hammer",
			"applying the preview equips the same hammer snapshot and commits its rule")
	var player_pos := sandbox.player.global_position
	var center := player_pos + previewed.beats[0].origin
	var radius := previewed.reach
	sandbox._spawn_group(WeaponSandbox.TargetKind.DUMMY, [center, center + Vector2.UP * radius * 0.6,
			center + Vector2.DOWN * (radius + 32.0), player_pos + Vector2.UP * 5.0], player_pos)
	await _ticks(maxi(2, floori(previewed.beats[0].at * 30)))
	_check(sandbox._readings[1].hits == 0 and sandbox._readings[2].hits == 0, "hammer windup leaves both dummies unharmed")
	await _ticks(ceili(previewed.beats[0].at * 60) + 2)
	_check(sandbox._readings[1].hits == 1 and sandbox._readings[2].hits == 1 and sandbox._readings[3].hits == 0
			and sandbox._readings[4].hits == 0,
			"the unreachable nearby dummy cannot divert the hammer from the two dummies in its impact disc")
	sandbox.clear_field()
	weapon.reset_attack()
	var shift := Vector2.DOWN * (radius + 48.0)
	var left_center := player_pos - previewed.beats[0].origin
	sandbox._spawn_group(WeaponSandbox.TargetKind.DUMMY, [left_center, left_center + shift], player_pos)
	await _ticks(5)
	sandbox.player.global_position += shift
	for tick in ceili(previewed.beats[0].at * 60) + 4:
		await physics_frame
		if sandbox._readings[2].hits > 0:
			break
	# Each corner appears twice in the four rectangular outline strokes.
	var head_center := Vector2.ZERO
	for i in range(2, 10):
		head_center += previewed.endpoints[i] / 8.0
	var drawn_center := weapon.to_global(weapon._hand * head_center)
	_check(sandbox._readings[1].hits == 0 and sandbox._readings[2].hits == 1 and drawn_center.is_equal_approx(left_center + shift),
			"when facing left and moving during windup, the visible hammer head hits at its new world position")


func _edit_and_apply(sandbox: WeaponSandbox) -> void:
	var board: FreeWorkshop = sandbox.editor
	var weapon: WorkshopWeapon = sandbox.combat_weapon
	weapon.set_physics_process(false)
	sandbox.tools._budget_mode.select(1)
	sandbox.tools._budget_mode.item_selected.emit(1)
	await process_frame
	sandbox.tools._budget.text = "8.941"
	_click(sandbox.tools._set_budget)
	_check(sandbox.ledger.balance == 2400 and "最多两位小数" in sandbox._notice,
		"invalid sub-cent input leaves the wallet intact")
	sandbox.tools._budget.text = "8.94"
	_click(sandbox.tools._set_budget)
	sandbox.tools.preset_picker.select(WeaponSandbox.Preset.FLANKS)
	sandbox.tools.preset_requested.emit(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.FLANKS)
	_check(not sandbox.unlimited and sandbox.ledger.balance == 894 and sandbox.tools._budget.text == "8.94"
		and sandbox.targets.get_child_count() == 3, "finite centi-ink input; unlimited=%s, balance=%d, field=%s, targets=%d" % [
			sandbox.unlimited, sandbox.ledger.balance, sandbox.tools._budget.text, sandbox.targets.get_child_count()])
	var front: SandboxDummy = sandbox.targets.get_child(0) as SandboxDummy
	var front_position: Vector2 = front.global_position
	var player_position: Vector2 = sandbox.player.global_position
	var old_shot: InkProjectile = _add_shot(sandbox.player_effects, player_position, false)
	var enemy_shot: InkProjectile = _add_shot(sandbox.enemy_shots, player_position + Vector2(10.0, 0.0), true)
	var starter: WorkshopAttack = weapon.attack
	var comparison: Button = sandbox.tools.fold_comparison_button
	_click(comparison)
	_check(comparison.button_pressed and weapon.attack == starter and old_shot.get_parent() == sandbox.player_effects,
		"selecting comparison on the starter only affects future folds, not unrelated attacks")
	await process_frame
	_click(comparison)
	_key(KEY_TAB)
	_check(paused and sandbox.editing and board.visible and board.depart_button.text == "应用" and board.cancel_button.visible,
		"real Tab opens the reused workshop with Apply and Cancel")
	await process_frame
	_mouse(_cell(board.grid, Vector2i(3, 2)), MOUSE_BUTTON_LEFT)
	var hover: InputEventMouseMotion = InputEventMouseMotion.new()
	hover.position = _cell(board.grid, Vector2i(2, 0))
	hover.global_position = hover.position
	root.push_input(hover, true)
	_check("折角" in board._candidate.text and "8.95" in board._candidate.text and "0.01" in board._candidate.text
		and board._draft.strokes().size() == 1 and not board._draft.can_undo() and sandbox.ledger.balance == 894,
		"hover predicts shape, price and shortage without modifying the draft or balance")
	_mouse(hover.position, MOUSE_BUTTON_LEFT)
	var refused: WorkshopDraft = board._draft
	_check(board.depart_button.disabled and "花 8.95" in board._wallet.text and "黑墨不足，还差 0.01" in board._status.text,
		"finite mode uses the official quote and refuses a draft short by one cent")
	sandbox._apply(refused)
	_check(paused and board._draft == refused and sandbox.ledger.balance == 894 and sandbox.ledger.strokes().size() == 1
		and old_shot.get_parent() == sandbox.player_effects and enemy_shot.get_parent() == sandbox.enemy_shots,
		"failed apply preserves the draft, wallet, and both projectile branches")
	_key(KEY_TAB)
	_check(not paused and not board.visible and not sandbox.editing and sandbox.ledger.quote(refused).match_result == null
		and old_shot.get_parent() == sandbox.player_effects and front.global_position == front_position,
		"Tab cancels without changing position or attacks, and invalidates the cancelled draft")

	sandbox.tools._budget.text = "8.95"
	_click(sandbox.tools._set_budget)
	_key(KEY_TAB)
	await process_frame
	_line(board.grid, Vector2i(3, 2), Vector2i(2, 0))
	var paid: WorkshopDraft = board._draft
	_check(not board.depart_button.disabled and "花 8.95" in board._wallet.text, "finite mode allows the same draft with exactly enough ink")
	var previewed: WorkshopAttack = board._preview.attack
	var old_effect: Node2D = Node2D.new()
	sandbox.player_effects.add_child(old_effect)
	_click(board.depart_button)
	_check(not paused and not board.visible and weapon.equipped_form == GridPatternRecognizer.Form.BEND
		and sandbox.ledger.balance == 0 and sandbox.tools._budget.text == "0"
		and sandbox.ledger.purchases == 1 and sandbox.ledger.strokes().size() == 2 and weapon.attack == previewed,
		"the real Apply button commits and freezes the exact previewed attack in the same scene")
	_check(weapon.attack.mode == WorkshopSliceConfig.Mode.BOOMERANG and weapon.attack.title == "折角"
		and "回旋镖" in weapon.attack.summary, "the default draft preview and equipped fold use the returning attack")
	_check(sandbox.player.global_position == player_position and front.global_position == front_position
		and old_shot.get_parent() == null and old_effect.get_parent() == null and enemy_shot.get_parent() == sandbox.enemy_shots,
		"Apply leaves positions and hostile shots untouched, and clears all prior player effects")
	sandbox._apply(paid)
	_check(sandbox.ledger.purchases == 1, "duplicate Apply after exit has no effect")
	await _enable_comparison(sandbox, front, enemy_shot)

	weapon.set_physics_process(true)
	await _ticks(8)
	_check(weapon.has_pending_beat() and weapon.has_trails() and sandbox._readings[1].hits == 1
		and sandbox._readings[2].hits == 1 and sandbox._readings[3].hits == 0,
		"the sandbox preset displays the fold's first beat hitting the front and first flank")
	# Keep the timer and shots inspectable immediately before/after swapping.
	weapon.set_physics_process(false)
	if "--capture-fold" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://builds/previews/sandbox-fold.png")
		var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if error == OK:
			error = root.get_texture().get_image().save_png(path)
		_check(error == OK, "capture the actual first fold strike at %s: %s" % [path, error_string(error)])
	sandbox.tools.fold_comparison_requested.emit(true)
	_check(weapon.has_pending_beat() and weapon.has_trails(), "requesting the already active mode does not interrupt an attack")
	_click(comparison)
	_check(weapon.attack.mode == WorkshopSliceConfig.Mode.BOOMERANG and not weapon.has_pending_beat()
		and not weapon.has_trails() and sandbox.player_effects.get_child_count() == 0
		and enemy_shot.get_parent() == sandbox.enemy_shots, "switching to returning mode clears the timed beat, trail and player effects only")
	await process_frame
	_click(comparison)
	weapon.set_physics_process(true)
	await _ticks(8)
	weapon.set_physics_process(false)
	sandbox.tools.budget_requested.emit(0, true)
	_key(KEY_TAB)
	await process_frame
	sandbox._apply(paid)
	_check(paused and sandbox.ledger.purchases == 1 and weapon.has_pending_beat(),
		"even unlimited mode cannot accept a stale draft or cancel a pending attack on failure")
	_line(board.grid, Vector2i(1, 2), Vector2i(2, 0))
	_check("无限试画" in board._wallet.text and "花 8.95" in board._wallet.text and not board.depart_button.disabled,
		"unlimited mode uses the same length quote and permits an overdraw")
	_click(board.depart_button)
	_check(not paused and weapon.equipped_form == GridPatternRecognizer.Form.WIDE_TRIANGLE and sandbox.ledger.balance == -895
		and not weapon.has_pending_beat() and not weapon.has_trails() and enemy_shot.get_parent() == sandbox.enemy_shots,
		"successful swap clears actual fold wind-up and trail without removing the hostile shot")
	sandbox.tools.budget_requested.emit(0, false)
	_key(KEY_TAB)
	await process_frame
	var refund_line: Vector2 = _cell(board.grid, Vector2i(1, 2)).lerp(_cell(board.grid, Vector2i(2, 0)), 0.5)
	_mouse(refund_line, MOUSE_BUTTON_RIGHT)
	_check("返 5.37" in board._wallet.text and not board.depart_button.disabled, "finite mode uses the recorded structure payment for a centi-ink refund")
	_click(board.cancel_button)
	_check(not paused and sandbox.ledger.balance == 0 and sandbox.ledger.strokes().size() == 3,
		"the real Cancel button does not credit a previewed refund")

	sandbox.tools.budget_requested.emit(0, true)
	_key(KEY_TAB)
	for line: BoardStroke in board._draft.strokes():
		board._erase(line.id)
	_check(board.depart_button.disabled and "至少保留一笔" in board._status.text, "unlimited relaxes only the budget, not the usable-weapon rule")
	_key(KEY_TAB)


func _enable_comparison(sandbox: WeaponSandbox, front: SandboxDummy, hostile: InkProjectile) -> void:
	var weapon: WorkshopWeapon = sandbox.combat_weapon
	var reach: float = weapon.attack.acquisition_reach()
	var previous_targets: int = sandbox.targets.get_child_count()
	sandbox.tools.preset_requested.emit(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.RANGE_EDGE)
	var has_pair: bool = sandbox.targets.get_child_count() == previous_targets + 2
	_check(has_pair, "the returning fold's range edge fits on the sandbox paper")
	if has_pair:
		var inside: Node2D = sandbox.targets.get_child(previous_targets) as Node2D
		var outside: Node2D = sandbox.targets.get_child(previous_targets + 1) as Node2D
		_check(is_equal_approx(inside.global_position.distance_to(WeaponSandbox.START), reach - 26.0)
			and is_equal_approx(outside.global_position.distance_to(WeaponSandbox.START), reach + 26.0),
			"the boomerang range preset brackets the advertised forward limit from the player")

	var strokes: Array[BoardStroke] = sandbox.ledger.strokes()
	var balance: int = sandbox.ledger.balance
	var purchases: int = sandbox.ledger.purchases
	var player_position: Vector2 = sandbox.player.global_position
	var target_position: Vector2 = front.global_position
	var hostile_position: Vector2 = hostile.global_position
	var effect: InkProjectile = _add_shot(sandbox.player_effects, player_position, false)
	var comparison: Button = sandbox.tools.fold_comparison_button
	await process_frame
	_click(comparison)
	_check(comparison.button_pressed and comparison.text == "折角：两拍对照"
		and weapon.attack.mode == WorkshopSliceConfig.Mode.SPLIT_SWEEP and weapon.attack.beats.size() == 2,
		"the real sandbox button immediately equips the original timed fold")
	_check(sandbox.ledger.balance == balance and sandbox.ledger.purchases == purchases and _same_strokes(strokes, sandbox.ledger.strokes())
		and effect.get_parent() == null and sandbox.player.global_position == player_position
		and front.get_parent() == sandbox.targets and front.global_position == target_position
		and hostile.get_parent() == sandbox.enemy_shots and hostile.global_position == hostile_position,
		"mode changes preserve the wallet, stroke history, player, targets and hostile shots")
	_key(KEY_TAB)
	var board: FreeWorkshop = sandbox.editor
	board._select(strokes[0].id)
	board._thicken()
	_check(board._preview.attack.mode == WorkshopSliceConfig.Mode.SPLIT_SWEEP
		and board._preview.attack.thickness > weapon.attack.thickness,
		"new fold drafts also preview the selected comparison before committing")
	_key(KEY_TAB)


func _same_strokes(before: Array[BoardStroke], after: Array[BoardStroke]) -> bool:
	if before.size() != after.size():
		return false
	for i: int in before.size():
		if before[i].id != after[i].id or before[i].a != after[i].a or before[i].b != after[i].b \
			or before[i].paid_black_ink != after[i].paid_black_ink or before[i].thickness != after[i].thickness:
			return false
	return true


func _targets_and_reset(sandbox: WeaponSandbox) -> void:
	sandbox.tools.clear_requested.emit()
	_check(sandbox.targets.get_child_count() == 0 and sandbox.enemy_shots.get_child_count() == 0
		and sandbox.player_effects.get_child_count() == 0 and sandbox._readings.is_empty() and sandbox.ledger.purchases == 2,
		"clear removes arena fixtures and readings but keeps the weapon and purchase history")
	sandbox.player.global_position += Vector2(100.0, 20.0)
	sandbox.tools.target_picker.select(WeaponSandbox.TargetKind.DUMMY)
	_click(sandbox.tools.placement_button)
	var point: Vector2 = Vector2(804.0, 455.0)
	_mouse(sandbox.get_canvas_transform() * point, MOUSE_BUTTON_LEFT)
	_check(sandbox.targets.get_child_count() == 1 and (sandbox.targets.get_child(0) as Node2D).global_position.is_equal_approx(point)
		and not sandbox.tools.placement_button.button_pressed, "real arena mouse input places exactly one target and disarms")
	sandbox.tools.reset_requested.emit()
	_check(sandbox.player.global_position == WeaponSandbox.START and (sandbox.targets.get_child(0) as Node2D).global_position.is_equal_approx(point),
		"reset brings the player to the fixed station without moving the target")

	var guard_damage: Array[float] = []
	for kind: int in [WeaponSandbox.TargetKind.GUARD_FRONT, WeaponSandbox.TargetKind.GUARD_BACK]:
		sandbox.clear_field()
		sandbox.tools.preset_requested.emit(kind, WeaponSandbox.Preset.FRONT)
		var target: SandboxDummy = sandbox.targets.get_child(0) as SandboxDummy
		var start: Vector2 = target.global_position
		sandbox.combat_weapon.set_physics_process(true)
		await _ticks(12)
		sandbox.combat_weapon.set_physics_process(false)
		var reading: WeaponSandbox.Reading = sandbox._readings[1]
		guard_damage.append(reading.damage)
		_check(reading.hits > 0 and is_equal_approx(reading.damage, target.health.maximum - target.health.current)
			and target.global_position == start and "#01" in sandbox._notice,
			"stationary guarded dummy records actual projectile damage and never moves")
	_check(guard_damage[0] > 0.0 and guard_damage[1] > guard_damage[0], "the official front guard reduces damage relative to its back")

	sandbox.clear_field()
	var muzzle: Vector2 = WeaponSandbox.START + sandbox.combat_weapon.attack.beats[0].origin
	sandbox._spawn_group(WeaponSandbox.TargetKind.DUMMY, [WeaponSandbox.START + Vector2.UP * 5.0,
			muzzle + Vector2.RIGHT * 45.0], WeaponSandbox.START)
	sandbox.combat_weapon.set_physics_process(true)
	await _ticks(25)
	sandbox.combat_weapon.set_physics_process(false)
	_check(sandbox._readings[1].hits == 0 and sandbox._readings[2].hits > 0,
		"a closer dummy behind the muzzle cannot divert fire from the reachable forward target")

	sandbox.clear_field()
	sandbox.tools.preset_requested.emit(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.RANGE_EDGE)
	var inside: Node2D = sandbox.targets.get_child(0) as Node2D
	var outside: Node2D = sandbox.targets.get_child(1) as Node2D
	var reach: float = sandbox.combat_weapon.attack.reach
	_check(inside.global_position.distance_to(muzzle) < reach
		and outside.global_position.distance_to(muzzle) > reach, "range preset brackets the resolved distance from the muzzle")
	sandbox.combat_weapon.set_physics_process(true)
	await _ticks(30)
	sandbox.combat_weapon.set_physics_process(false)
	_check(sandbox._readings[1].hits > 0 and sandbox._readings[2].hits == 0,
		"the real projectiles hit the inside dummy but not the outside one")

	sandbox.clear_field()
	var expected_kinds := {
		WeaponSandbox.TargetKind.DOT: InkEnemy.Kind.DOT,
		WeaponSandbox.TargetKind.SNIPER: InkEnemy.Kind.SNIPER,
		WeaponSandbox.TargetKind.BULWARK: InkEnemy.Kind.BULWARK,
	}
	for kind: int in expected_kinds:
		sandbox.tools.preset_requested.emit(kind, WeaponSandbox.Preset.RANGE_EDGE)
		var enemy: InkEnemy = sandbox.targets.get_child(-1) as InkEnemy
		var origin: Vector2 = enemy.global_position
		_check(enemy.kind == expected_kinds[kind] and enemy.target == sandbox.player
			and enemy.shots == sandbox.enemy_shots, "real enemy types use the standard actor and isolated hostile branch")
		await _ticks(4)
		_check(enemy.global_position.distance_to(origin) > 0.1, "standard AI actually moves without a wave director")
	var sniper: InkEnemy = sandbox.targets.get_child(2) as InkEnemy
	sniper.action = InkEnemy.Action.AIM
	sniper.aim = Vector2.LEFT
	sniper.action_left = 0.0
	await _ticks(3)
	_check(sandbox.enemy_shots.get_child_count() >= 1 and (sandbox.enemy_shots.get_child(0) as InkProjectile).hostile,
		"real sniper emits a hostile shot into the branch retained on Apply")


func _add_shot(parent: Node2D, point: Vector2, hostile: bool) -> InkProjectile:
	var shot: InkProjectile = PROJECTILE.instantiate() as InkProjectile
	shot.position = point
	shot.setup(Vector2.RIGHT, 500.0, 300.0, 2.0, 0.0, 1, hostile, InkArt.INK)
	parent.add_child(shot)
	shot.set_physics_process(false)
	return shot


func _melee_growth(sandbox: WeaponSandbox) -> void:
	sandbox.clear_field()
	sandbox.reset_player()
	var weapon: WorkshopWeapon = sandbox.combat_weapon
	var previous: WorkshopAttack = weapon.attack
	var start: Vector2 = WeaponSandbox.START
	var lines: Array[BoardStroke] = [BoardStroke.new(1, Vector2i(1, 2), Vector2i(3, 2))]
	weapon.equip(sandbox.config, GridPatternRecognizer.recognize(lines, sandbox.config.board), lines, sandbox.player_effects)
	sandbox._spawn_group(WeaponSandbox.TargetKind.DUMMY, [start + Vector2(129.0, 0.0), start + Vector2(170.0, 0.0)], start)
	weapon.set_physics_process(true)
	await _ticks(20)
	_check(sandbox._readings[1].hits == 0 and not weapon.has_trails(),
		"the starter staff cannot reach the forward dummy between the two reach profiles")
	lines = [BoardStroke.new(1, Vector2i(0, 2), Vector2i(4, 2))]
	weapon.equip(sandbox.config, GridPatternRecognizer.recognize(lines, sandbox.config.board), lines, sandbox.player_effects)
	await _ticks(12)
	_check(sandbox._readings[1].hits == 1 and sandbox._readings[2].hits == 0 and weapon.has_trails(),
		"the extended staff hits the same inside dummy and leaves the target beyond its sweep unharmed")
	sandbox.clear_field()
	weapon.reset_attack()
	var reach := weapon.attack.reach
	sandbox._spawn_group(WeaponSandbox.TargetKind.DUMMY, [start + Vector2.RIGHT * (reach + 5.0)], start)
	var edge_dummy := sandbox.targets.get_child(0) as SandboxDummy
	var distance := start.distance_to(edge_dummy.global_position)
	await _ticks(ceili((weapon.attack.beats[0].at + weapon.attack.sweep_time) * 60.0) + 2)
	_check(distance > reach and distance - edge_dummy.hurt_radius() < reach
		and sandbox._readings[1].hits == 1 and edge_dummy.health.current < edge_dummy.health.maximum,
		"a lone dummy whose near edge overlaps the staff tip triggers an automatic swing and takes damage")
	sandbox.clear_field()
	weapon.equip_attack(previous, sandbox.player_effects)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _mouse(point: Vector2, button: MouseButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)


func _click(control: Control) -> void:
	_mouse(control.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)


func _cell(grid: WorkshopGrid, point: Vector2i) -> Vector2:
	return grid.get_global_transform() * grid.cell_center(point)


func _line(grid: WorkshopGrid, a: Vector2i, b: Vector2i) -> void:
	_mouse(_cell(grid, a), MOUSE_BUTTON_LEFT)
	_mouse(_cell(grid, b), MOUSE_BUTTON_LEFT)


func _ticks(count: int) -> void:
	for i: int in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
