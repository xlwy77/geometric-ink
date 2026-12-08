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
	await _edit_and_apply(sandbox)
	await _targets_and_reset(sandbox)
	_key(KEY_TAB)
	_check(paused, "scene can be left with the workshop open")
	if change_scene_to_file("res://scenes/workshop_game.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var official: WorkshopGame = current_scene as WorkshopGame
	_check(not paused and official.wave == 1 and official.ledger.balance == 0 and official.ledger.purchases == 0
		and official.ledger.strokes().size() == 1 and not official.ledger.set_sandbox_budget(99, true),
		"leaving an open trial unpauses the tree and does not leak weapon, wallet or overdraft")
	print("INK WEAPON SANDBOX %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _edit_and_apply(sandbox: WeaponSandbox) -> void:
	var board: FreeWorkshop = sandbox.editor
	var weapon: WorkshopWeapon = sandbox.combat_weapon
	weapon.set_physics_process(false)
	sandbox.tools._budget_mode.select(1)
	sandbox.tools._budget_mode.item_selected.emit(1)
	sandbox.tools._budget.get_line_edit().text = "0"
	_click(sandbox.tools._set_budget)
	sandbox.tools.preset_requested.emit(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.FLANKS)
	_check(not sandbox.unlimited and sandbox.ledger.balance == 0 and sandbox.targets.get_child_count() == 3,
		"the wallet selector and Set Balance button establish a zero budget; the arena spawns three stationary positions")
	var front: SandboxDummy = sandbox.targets.get_child(0) as SandboxDummy
	var front_position: Vector2 = front.global_position
	var player_position: Vector2 = sandbox.player.global_position
	var old_shot: InkProjectile = _add_shot(sandbox.player_effects, player_position, false)
	var enemy_shot: InkProjectile = _add_shot(sandbox.enemy_shots, player_position + Vector2(10.0, 0.0), true)
	_key(KEY_TAB)
	_check(paused and sandbox.editing and board.visible and board.depart_button.text == "应用" and board.cancel_button.visible,
		"real Tab opens the reused workshop with Apply and Cancel")
	await process_frame
	_line(board.grid, Vector2i(3, 2), Vector2i(2, 0))
	var refused: WorkshopDraft = board._draft
	_check(board.depart_button.disabled and "花 8" in board._wallet.text and "黑墨不足" in board._status.text,
		"finite mode shows the official quote and refuses an unaffordable trial")
	sandbox._apply(refused)
	_check(paused and board._draft == refused and sandbox.ledger.balance == 0 and sandbox.ledger.strokes().size() == 1
		and old_shot.get_parent() == sandbox.player_effects and enemy_shot.get_parent() == sandbox.enemy_shots,
		"failed apply preserves the draft, wallet, and both projectile branches")
	_key(KEY_TAB)
	_check(not paused and not board.visible and not sandbox.editing and sandbox.ledger.quote(refused).match_result == null
		and old_shot.get_parent() == sandbox.player_effects and front.global_position == front_position,
		"Tab cancels without changing position or attacks, and invalidates the cancelled draft")

	sandbox.tools.budget_requested.emit(8, false)
	_key(KEY_TAB)
	await process_frame
	_line(board.grid, Vector2i(3, 2), Vector2i(2, 0))
	var paid: WorkshopDraft = board._draft
	_check(not board.depart_button.disabled and "花 8" in board._wallet.text, "finite mode allows the same draft with exactly enough ink")
	var old_effect: Node2D = Node2D.new()
	sandbox.player_effects.add_child(old_effect)
	_click(board.depart_button)
	_check(not paused and not board.visible and weapon.equipped_form == GridPatternRecognizer.Form.BEND
		and sandbox.ledger.balance == 0 and sandbox.ledger.purchases == 1 and sandbox.ledger.strokes().size() == 2,
		"the real Apply button commits and equips the fold in the same scene")
	_check(sandbox.player.global_position == player_position and front.global_position == front_position
		and old_shot.get_parent() == null and old_effect.get_parent() == null and enemy_shot.get_parent() == sandbox.enemy_shots,
		"Apply leaves positions and hostile shots untouched, and clears all prior player effects")
	sandbox._apply(paid)
	_check(sandbox.ledger.purchases == 1, "duplicate Apply after exit has no effect")

	weapon.set_physics_process(true)
	await _ticks(3)
	_check(weapon._second_left > 0.0 and weapon._effect_left > 0.0,
		"the baseline fold can start a real timed sweep against the flanks")
	# Keep the timer and shots inspectable immediately before/after swapping.
	weapon.set_physics_process(false)
	sandbox.tools.budget_requested.emit(0, true)
	_key(KEY_TAB)
	await process_frame
	sandbox._apply(paid)
	_check(paused and sandbox.ledger.purchases == 1 and weapon._second_left > 0.0,
		"even unlimited mode cannot accept a stale draft or cancel a pending attack on failure")
	_line(board.grid, Vector2i(1, 2), Vector2i(2, 0))
	_check("无限试画" in board._wallet.text and "花 10" in board._wallet.text and not board.depart_button.disabled,
		"unlimited mode keeps the exact next action price but permits an overdraw")
	_click(board.depart_button)
	_check(not paused and weapon.equipped_form == GridPatternRecognizer.Form.WIDE_TRIANGLE and sandbox.ledger.balance == -10
		and weapon._second_left == 0.0 and weapon._effect_left == 0.0 and enemy_shot.get_parent() == sandbox.enemy_shots,
		"successful swap clears actual fold wind-up and trail without removing the hostile shot")
	sandbox.tools.budget_requested.emit(0, false)
	_key(KEY_TAB)
	await process_frame
	var refund_line: Vector2 = _cell(board.grid, Vector2i(1, 2)).lerp(_cell(board.grid, Vector2i(2, 0)), 0.5)
	_mouse(refund_line, MOUSE_BUTTON_RIGHT)
	_check("返 6" in board._wallet.text and not board.depart_button.disabled, "finite mode uses the original paid amount for a normal refund")
	_click(board.cancel_button)
	_check(not paused and sandbox.ledger.balance == 0 and sandbox.ledger.strokes().size() == 3,
		"the real Cancel button does not credit a previewed refund")

	sandbox.tools.budget_requested.emit(0, true)
	_key(KEY_TAB)
	for line: BoardStroke in board._draft.strokes():
		board._erase(line.id)
	_check(board.depart_button.disabled and "至少保留一笔" in board._status.text, "unlimited relaxes only the budget, not the usable-weapon rule")
	_key(KEY_TAB)


func _targets_and_reset(sandbox: WeaponSandbox) -> void:
	sandbox.tools.clear_requested.emit()
	_check(sandbox.targets.get_child_count() == 0 and sandbox.enemy_shots.get_child_count() == 0
		and sandbox.player_effects.get_child_count() == 0 and sandbox._readings.is_empty() and sandbox.ledger.purchases == 2,
		"clear removes arena fixtures and readings but keeps the weapon and purchase history")
	sandbox.player.global_position += Vector2(100.0, 20.0)
	sandbox.tools.target_picker.select(WeaponSandbox.TargetKind.DUMMY)
	_click(sandbox.tools.placement_button)
	var point: Vector2 = Vector2(804.0, 455.0)
	_mouse(point, MOUSE_BUTTON_LEFT)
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
		await _ticks(10)
		sandbox.combat_weapon.set_physics_process(false)
		var reading: WeaponSandbox.Reading = sandbox._readings[1]
		guard_damage.append(reading.damage)
		_check(reading.hits > 0 and is_equal_approx(reading.damage, target.health.maximum - target.health.current)
			and target.global_position == start and "#01" in sandbox._notice,
			"stationary guarded dummy records actual projectile damage and never moves")
	_check(guard_damage[0] > 0.0 and guard_damage[1] > guard_damage[0], "the official front guard reduces damage relative to its back")

	sandbox.clear_field()
	sandbox.tools.preset_requested.emit(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.RANGE_EDGE)
	var inside: Node2D = sandbox.targets.get_child(0) as Node2D
	var outside: Node2D = sandbox.targets.get_child(1) as Node2D
	var reach: float = sandbox.config.profile(sandbox.combat_weapon.equipped_form).reach
	_check(inside.global_position.distance_to(WeaponSandbox.START) < reach
		and outside.global_position.distance_to(WeaponSandbox.START) > reach, "range preset brackets the currently equipped profile")
	sandbox.combat_weapon.set_physics_process(true)
	await _ticks(30)
	sandbox.combat_weapon.set_physics_process(false)
	_check(sandbox._readings[1].hits > 0 and sandbox._readings[2].hits == 0,
		"the real projectiles hit the inside dummy but not the outside one")

	sandbox.clear_field()
	for kind: int in [WeaponSandbox.TargetKind.DOT, WeaponSandbox.TargetKind.SNIPER, WeaponSandbox.TargetKind.BULWARK]:
		sandbox.tools.preset_requested.emit(kind, WeaponSandbox.Preset.RANGE_EDGE)
		var enemy: InkEnemy = sandbox.targets.get_child(-1) as InkEnemy
		var origin: Vector2 = enemy.global_position
		_check(enemy.kind == kind - WeaponSandbox.TargetKind.DOT and enemy.target == sandbox.player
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
