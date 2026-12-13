extends SceneTree

const SCENE: String = "res://scenes/workshop_game.tscn"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(SCENE) != OK:
		quit(1)
		return
	await scene_changed
	var game: WorkshopGame = current_scene as WorkshopGame
	_check(game != null and game.scene_file_path == SCENE, "four-wave mode can still start directly")
	_check(game.combat_weapon.equipped_form == GridPatternRecognizer.Form.STICK and game.ledger.strokes().size() == 1
		and game.player.rack.equipped_weapons() == [game.combat_weapon] and game.player.rack.slots.is_empty(), "slice equips one free active stick and no legacy slots")
	var arena_left := (game.get_canvas_transform() * InkRules.ARENA.position).x
	var hud_left := (game.hud.get_global_transform_with_canvas() * Vector2(24, 17)).x
	_check(is_equal_approx(arena_left, hud_left), "HUD and arena share the same screen margin")
	await _play_naturally(game)
	if game.finished and paused:
		_key(KEY_ENTER)
		await _ticks(5)
		var restarted: WorkshopGame = current_scene as WorkshopGame
		_check(restarted != null and restarted != game and not paused and restarted.ledger.balance == 0
			and restarted.wave == 1 and restarted.combat_weapon.equipped_form == GridPatternRecognizer.Form.STICK, "real Enter restart discards ink and shapes")
		if restarted != null and restarted != game:
			_verify_main_hand(restarted)
			await _verify_attacks(restarted)
			await _verify_recovery(restarted)
	await _verify_death_priority()
	_check(_checks >= 27, "all game paths ran")
	print("INK WORKSHOP RUN %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _verify_main_hand(game: WorkshopGame) -> void:
	var rack := game.player.rack
	var first := rack.main_hand
	var second := rack.mount(game.player, first.attack, game.shots)
	var hand_before := game.player._workshop_hand
	second._axis = Vector2.UP
	second.reset_attack()
	_check(rack.equipped_weapons() == [first, second] and game.player._workshop_hand == hand_before,
		"mounting a second weapon keeps both registered and preserves the main hand pose")
	rack.unmount(first)
	second.reset_attack()
	_check(rack.equipped_weapons() == [second] and game.combat_weapon == second and game.player._workshop_axis == Vector2.UP,
		"unmounting the main hand promotes the remaining weapon and its pose")
	second._axis = Vector2.RIGHT
	second.reset_attack()


func _play_naturally(game: WorkshopGame) -> void:
	var opened: int = 0
	var kinds: Dictionary[InkEnemy.Kind, bool] = {}
	var old_picker_absent: bool = game.get_node_or_null("UI/UpgradeBoard") == null
	for i: int in 830:
		if game.finished:
			break
		for node: Node in game.enemies.get_children():
			var enemy: InkEnemy = node as InkEnemy
			kinds[enemy.kind] = true
		if game.phase == WorkshopGame.Phase.WORKSHOP:
			_drive(Vector2.ZERO)
			opened += 1
			if not await _between_waves(game, opened):
				break
		else:
			_drive(_pilot(game))
		await _ticks(8)
	_drive(Vector2.ZERO)
	print("Workshop run: %.2fs, wave %d, %d kills, %d paid moves, %.0f HP" % [
		game.elapsed, game.wave, game.kills, game.ledger.purchases, game.player.health.current])
	_check(old_picker_absent and opened == 3, "three inter-wave boards replace all mid-combat upgrades")
	_check(kinds.size() == 3 and game.kills > 0, "fixed encounters have real enemies, impacts and kills")
	_check(game.finished and paused and game.wave == 4 and game.result.heading.text == "试笔完成", "natural four-wave route reaches victory")
	_check(is_equal_approx(game.elapsed, 72.0), "effective battle clock excludes recovery and editing")


func _between_waves(game: WorkshopGame, index: int) -> bool:
	var board: FreeWorkshop = game.editor
	var grid: WorkshopGrid = board.grid
	_check(paused and board.visible and game.enemies.get_child_count() == 0 and game.shots.get_child_count() == 0,
		"wave %d clears old threats before pausing" % index)
	var before: float = game.elapsed
	var ink_before: int = game.ledger.balance
	await _ticks(13)
	_check(is_equal_approx(game.elapsed, before) and game.ledger.balance == ink_before, "editing freezes time and income")
	match index:
		1:
			_drag(grid, Vector2i(3, 2), Vector2i(2, 0))
			_check(board._title.text == "折角" and "花 8.95" in board._wallet.text
				and ink_before >= 900 and game.ledger.strokes().size() == 1 and not board.depart_button.disabled,
				"first-wave rewards cover the exact length-priced drag without buying on preview")
		2:
			_tap_grid(grid, Vector2i(1, 2))
			_tap_grid(grid, Vector2i(2, 0))
			_check(board._title.text == "广角三角" and not board.depart_button.disabled, "real two-point click previews an affordable closed triangle")
			_key(KEY_Z, true)
			_check(board._title.text == "折角" and game.ledger.balance == ink_before, "Ctrl+Z keeps the fold without charging or refunding a trial stroke")
		3:
			var midpoint: Vector2 = _cell(grid, Vector2i(3, 2)).lerp(_cell(grid, Vector2i(2, 0)), 0.5)
			_mouse(midpoint, MOUSE_BUTTON_RIGHT, true)
			_mouse(midpoint, MOUSE_BUTTON_RIGHT, false)
			_check("返 5.37" in board._wallet.text and game.ledger.balance == ink_before, "real right-click shows a historical refund without writing it")
			_click(board.undo_button)
			_click(board.select_button)
			_mouse(midpoint, MOUSE_BUTTON_LEFT, true)
			_mouse(midpoint, MOUSE_BUTTON_LEFT, false)
			_click(board.thicken_button)
			_check("有效加粗 0 → 1" in board._details.text and "花 5 " in board._wallet.text
				and game.ledger.balance == ink_before, "thickening previews its own flat price and does not change the wallet")
			_click(board.undo_button)
			_click(board.select_button)
			_drag(grid, Vector2i(1, 2), Vector2i(2, 0))
			_check(board._title.text == "广角三角" and not board.depart_button.disabled, "final draft can switch to a different behavior")
	var previewed: WorkshopAttack = board._preview.attack
	_click(board.depart_button)
	await _ticks(2)
	var departed: bool = not paused and not board.visible and game.wave == index + 1
	_check(departed, "real departure advances only one wave")
	if departed:
		var expected: GridPatternRecognizer.Form = GridPatternRecognizer.Form.WIDE_TRIANGLE if index == 3 else GridPatternRecognizer.Form.BEND
		_check(game.combat_weapon.equipped_form == expected and game.combat_weapon.attack == previewed,
			"battle freezes exactly the attack snapshot that the draft preview showed")
		if expected == GridPatternRecognizer.Form.BEND:
			_check(game.combat_weapon.attack.mode == WorkshopSliceConfig.Mode.BOOMERANG,
				"the official wave equips the returning fold, never the sandbox comparison")
		_check(game.ledger.balance == ink_before - (0 if index == 2 else 895),
			"formal departure settles exactly what the draft quoted")
	return departed


func _verify_attacks(game: WorkshopGame) -> void:
	game._next_spawn = game.config.waves[0].spawns.size()
	var center: Vector2 = game.player.global_position
	var weapon: WorkshopWeapon = game.combat_weapon
	weapon.set_physics_process(false)
	await _verify_direct_swing(game)
	var fold: Array[BoardStroke] = [
		BoardStroke.new(1, Vector2i(1, 2), Vector2i(3, 2)), BoardStroke.new(2, Vector2i(3, 2), Vector2i(2, 0))]
	var fold_result: GridPatternRecognizer.MatchResult = GridPatternRecognizer.recognize(fold, game.config.board)
	weapon.equip_attack(WorkshopAttack.resolve(game.config, fold_result, fold, true), game.shots)
	var front: InkEnemy = _test_enemy(game, center + Vector2(52.0, 0.0))
	var top: InkEnemy = _test_enemy(game, center + Vector2.from_angle(-1.0) * 87.0)
	var bottom: InkEnemy = _test_enemy(game, center + Vector2.from_angle(1.0) * 87.0)
	var immune: InkEnemy = _test_enemy(game, center + Vector2(70.0, -32.0))
	immune.health.immunity_left = 5.0
	await _ticks(3)
	weapon.set_physics_process(true)
	await _ticks(4)
	_check(front.health.current == 120.0 and game.shots.get_child_count() == 0,
		"the windup neither deals damage nor emits a hit effect")
	await _ticks(4)
	var front_after_first: float = front.health.current
	_check(top.health.current < 120.0 and front_after_first < 120.0 and bottom.health.current == 120.0,
		"fold first beat hits the nearer target on the aim axis and only one flank")
	_check(immune.health.current == 120.0 and game.shots.get_child_count() == 2,
		"target sparks are emitted for damage, not for the immune target")
	await _ticks(9)
	_check(bottom.health.current < 120.0 and front.health.current == front_after_first
		and is_equal_approx(top.health.current, bottom.health.current),
		"fold's second beat hits its exclusive flank without repeating damage in the overlap")
	weapon.set_physics_process(false)
	game._remove_children(game.enemies)
	game._remove_children(game.shots)
	await _verify_flying_ink_contact(game)
	await _verify_returning_fold(game, fold, fold_result)
	weapon.equip(game.config, fold_result, fold, game.shots)
	game._spawn_enemy_at(&"enemy.dot", center + Vector2(176.0, 0.0), 0.0)
	var pursuer: InkEnemy = game.enemies.get_child(-1) as InkEnemy
	pursuer.health.maximum = 120.0
	pursuer.health.current = 120.0
	weapon.set_physics_process(true)
	await _ticks(70)
	_check(is_instance_valid(pursuer) and pursuer.global_position.distance_to(center) < 176.0 and pursuer.health.current < 120.0,
		"the returning fold damages a live pursuer approaching along the auto-aim axis")
	weapon.set_physics_process(false)
	game._remove_children(game.enemies)
	game._remove_children(game.shots)
	await _ticks(2)
	for broad: bool in [false, true]:
		var point: Vector2i = Vector2i(2, 0) if broad else Vector2i(0, 0)
		var lines: Array[BoardStroke] = [
			BoardStroke.new(1, Vector2i(1, 2), Vector2i(3, 2)),
			BoardStroke.new(2, Vector2i(3, 2), point), BoardStroke.new(3, Vector2i(1, 2), point)]
		weapon.equip(game.config, GridPatternRecognizer.recognize(lines, game.config.board), lines, game.shots)
		_test_enemy(game, center + Vector2(165.0, 0.0))
		await _ticks(3)
		var origins: Array[Vector2] = []
		game.shots.child_entered_tree.connect(func(node: Node) -> void:
			origins.append((node as InkProjectile).global_position), CONNECT_ONE_SHOT)
		weapon.set_physics_process(true)
		await _ticks(ceili(weapon.attack.beats[0].at * 60.0) + 2)
		_check(game.shots.get_child_count() == (3 if broad else 1), "triangle sends its actual configured projectile count")
		_check(origins.size() == 1 and origins[0].is_equal_approx(center + weapon.attack.beats[0].origin),
			"live projectile release starts at the same origin as the hand and preview")
		weapon.set_physics_process(false)
		game._remove_children(game.enemies)
		game._remove_children(game.shots)
		await _ticks(2)


func _verify_flying_ink_contact(game: WorkshopGame) -> void:
	# A broad right angle leaves a large gap between the ends of its two arms.
	# A hit disc around the spin center would damage a target in that gap.
	var lines: Array[BoardStroke] = [
		BoardStroke.new(1, Vector2i.ZERO, Vector2i(4, 0)),
		BoardStroke.new(2, Vector2i(4, 0), Vector2i(4, 4))]
	var weapon := game.combat_weapon
	weapon.equip(game.config, GridPatternRecognizer.recognize(lines, game.config.board), lines, game.shots)
	weapon._axis = Vector2.from_angle(-0.45)
	var attack := weapon.attack
	var aim := Transform2D(weapon._axis.angle(), weapon.global_position)
	var held_at_release := aim * attack.reference_pose(attack.beats[0].at)
	var end_a := held_at_release * attack.endpoints[0]
	var end_b := held_at_release * attack.endpoints[-1]
	var on_tip := _test_enemy(game, end_b)
	var in_gap := _test_enemy(game, end_a.lerp(end_b, 0.5))
	await _ticks(2)
	weapon._strike(attack.beats[0])
	var drawn := Transform2D(weapon._flight.spin, weapon._flight.position)
	_check((drawn * attack.flight_ink[0]).is_equal_approx(end_a)
		and (drawn * attack.flight_ink[-1]).is_equal_approx(end_b),
		"the live flying arms start at exactly the endpoints seen in the hand")
	weapon._advance_flight(1.0 / 600.0)
	_check(on_tip.health.current < 120.0 and in_gap.health.current == 120.0,
		"contact follows visible flying ink all the way to its tip and leaves empty interior space harmless")
	weapon._advance_flight(0.10)
	var predicted := aim * attack.flight_pose(weapon._flight.progress)
	drawn = Transform2D(weapon._flight.spin, weapon._flight.position)
	_check(drawn.is_equal_approx(predicted), "live moving ink shares its rotated world pose and path with the preview")
	game._remove_children(game.enemies)
	game._remove_children(game.shots)
	await _ticks(2)


func _verify_returning_fold(game: WorkshopGame, fold: Array[BoardStroke], match_result: GridPatternRecognizer.MatchResult) -> void:
	var center: Vector2 = game.player.global_position
	var weapon: WorkshopWeapon = game.combat_weapon
	weapon.equip(game.config, match_result, fold, game.shots)
	var front: InkEnemy = _test_enemy(game, center + Vector2(52.0, 0.0))
	var lateral: InkEnemy = _test_enemy(game, center + Vector2(87.0, -49.0))
	await _ticks(3)
	weapon.set_physics_process(true)
	for i: int in 35:
		if weapon.is_returning():
			break
		await _ticks(1)
	var first_hp: float = front.health.current
	_check(weapon.is_returning() and first_hp < 120.0 and lateral.health.current == 120.0,
		"the outward fold hits the front target and reverses at the authored end")
	game.player.global_position = center + Vector2(0.0, -118.0)
	if weapon.is_returning():
		var before: Vector2 = weapon._flight.position
		await _ticks(4)
		_check(weapon.is_returning() and weapon._flight.position.y < before.y - 5.0,
			"the return path bends toward the player's live shifted position")
		await _capture_expressive("Return")
	for i: int in 45:
		if not weapon.is_in_flight():
			break
		await _ticks(1)
	_check(not weapon.is_in_flight() and weapon._catch_left > 0.0 and lateral.health.current < 120.0
		and front.health.current == first_hp, "the curved return covers a new lane and is caught without stacking the hit")
	weapon.set_physics_process(false)
	game.player.global_position = center
	game._remove_children(game.enemies)
	game._remove_children(game.shots)
	await _ticks(2)
	weapon.equip(game.config, match_result, fold, game.shots)
	var overlap: InkEnemy = _test_enemy(game, center + Vector2(57.0, 0.0))
	await _ticks(2)
	weapon.set_physics_process(true)
	for i: int in 55:
		if weapon._catch_left > 0.0:
			break
		await _ticks(1)
	_check(weapon._catch_left > 0.0 and is_equal_approx(overlap.health.current, 120.0 - weapon.attack.damage),
		"overlapping outgoing and returning contacts admit one hit for a single throw")
	weapon.set_physics_process(false)
	game._remove_children(game.enemies)
	game._remove_children(game.shots)
	await _ticks(2)


func _verify_direct_swing(game: WorkshopGame) -> void:
	var center: Vector2 = game.player.global_position
	var long_ink: Array[BoardStroke] = [BoardStroke.new(1, Vector2i(0, 2), Vector2i(4, 2))]
	var weapon: WorkshopWeapon = game.combat_weapon
	weapon.equip(game.config, GridPatternRecognizer.recognize(long_ink, game.config.board), long_ink, game.shots)
	var front: InkEnemy = _test_enemy(game, center + Vector2(129.0, 0.0))
	var first_wing: InkEnemy = _test_enemy(game, center + Vector2.from_angle(-1.25) * 136.0)
	var outside: InkEnemy = _test_enemy(game, center + Vector2(174.0, 0.0))
	await _ticks(2)
	weapon.set_physics_process(true)
	await _ticks(8)
	_check(first_wing.health.current < 120.0 and front.health.current == 120.0,
		"the visible early stroke hits the first wing before it reaches the front")
	await _ticks(4)
	_check(front.health.current < 120.0 and outside.health.current == 120.0,
		"the front is hit later when the visible stroke reaches it and the outside target remains out of reach")
	weapon.set_physics_process(false)
	await _capture_expressive("Staff")
	game._remove_children(game.enemies)
	game._remove_children(game.shots)
	await _ticks(2)


func _capture_expressive(label: String) -> void:
	if not "--capture-expressive" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://builds/previews/workshop-%s.png" % label.to_lower())
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error == OK:
		error = root.get_texture().get_image().save_png(path)
	_check(error == OK, "capture the actual %s combat frame at %s: %s" % [label, path, error_string(error)])


func _verify_recovery(game: WorkshopGame) -> void:
	var center: Vector2 = game.player.global_position
	_check(game.ledger.expand_grid(Vector2i(11, 9)), "grow a running slice between editing sessions")
	_test_drop(game, center + Vector2(46, 0), 20)
	_test_drop(game, center + Vector2(245, 0), 7)
	var kills: int = game.kills
	_test_enemy(game, center + Vector2(165, 0))
	game.wave_elapsed = game.config.waves[0].seconds - 0.005
	await _ticks(5)
	_check(game.phase == WorkshopGame.Phase.RECOVERY and game.enemies.get_child_count() == 0 and game.kills == kills,
		"recovery clears living enemies without kill rewards")
	var battle_end: float = game.elapsed
	await _ticks(195)
	_check(game.phase == WorkshopGame.Phase.WORKSHOP and game.drops.get_child_count() == 0 and game.ledger.balance == 2900
		and game.hud.ink == 2900 and game.hud.ink_target == 400,
		"only the nearby drop is collected during safe recovery; untouched ink is not credited")
	_check(is_equal_approx(game.elapsed, battle_end), "safe recovery is excluded from effective combat time")
	_check(game.editor._grid_caption.text.begins_with("11 × 9"), "live board adopts both expanded axes")
	_drag(game.editor.grid, Vector2i(3, 2), Vector2i(10, 2))
	_check(game.editor._title.text == "接长长棍" and not game.editor.depart_button.disabled, "expanded UI can snap to the new right edge outside the original nine columns")
	_click(game.editor.depart_button)
	await _ticks(2)
	_check(game.combat_weapon.equipped_form == GridPatternRecognizer.Form.LONG_STICK
		and game.ledger.strokes()[0].id == 1 and game.ledger.strokes()[0].b == Vector2i(3, 2)
		and game.ledger.strokes()[1].b == Vector2i(10, 2) and is_equal_approx(game.combat_weapon.attack.span, 9.0),
		"the post-expansion commit equips the longer attack and preserves the starter")


func _verify_death_priority() -> void:
	paused = false
	if change_scene_to_file(SCENE) != OK:
		_check(false, "load death-priority fixture")
		return
	await scene_changed
	var game: WorkshopGame = current_scene as WorkshopGame
	game._next_spawn = game.config.waves[0].spawns.size()
	game.wave_elapsed = game.config.waves[0].seconds - 0.005
	game._battle(0.016)
	game.player.health.take_damage(999.0)
	await _ticks(3)
	_check(game.finished and game.result.heading.text == "纸面已破损" and not game.editor.visible and game.ledger.balance == 0,
		"a lethal hit on the wave-end frame beats clearing and no workshop reward is paid")


func _test_enemy(game: WorkshopGame, location: Vector2) -> InkEnemy:
	game._spawn_enemy_at(&"enemy.dot", location, 0.0)
	var enemy: InkEnemy = game.enemies.get_child(-1) as InkEnemy
	enemy.health.maximum = 120.0
	enemy.health.current = 120.0
	enemy.set_physics_process(false)
	return enemy


func _test_drop(game: WorkshopGame, location: Vector2, value: int) -> void:
	var drop: InkPickup = InkGame.PICKUP_SCENE.instantiate() as InkPickup
	drop.position = game.drops.to_local(location)
	drop.setup(game.player, false, value)
	drop.collected.connect(game._collect_ink)
	game.drops.add_child(drop)


func _pilot(game: WorkshopGame) -> Vector2:
	var player_pos: Vector2 = game.player.global_position
	var best_direction: Vector2 = Vector2.ZERO
	var best: float = -INF
	var targets: Array[Node] = game.enemies.get_children()
	var available_ink: InkPickup
	var ink_score: float = 270.0
	for child: Node in game.drops.get_children():
		var drop: InkPickup = child as InkPickup
		var rank: float = player_pos.distance_to(drop.global_position)
		if not drop.magnetized and rank < ink_score:
			available_ink = drop
			ink_score = rank
	for i: int in 13:
		var candidate: Vector2 = Vector2.from_angle(TAU * i / 12.0) if i < 12 else Vector2.ZERO
		var destination: Vector2 = InkRules.clamp_to_arena(player_pos + candidate * 78.0, 27.0)
		var score: float = -destination.distance_to(InkRules.ARENA.get_center()) * 0.045
		var nearest: float = INF
		for node: Node in targets:
			var enemy: InkEnemy = node as InkEnemy
			var distance: float = minf(destination.distance_to(enemy.global_position), player_pos.lerp(destination, 0.5).distance_to(enemy.global_position) + 10)
			score -= maxf(0.0, (92.0 if enemy.kind == InkEnemy.Kind.BULWARK else 68.0) - distance) * 2.4
			nearest = minf(nearest, distance)
			if enemy.kind == InkEnemy.Kind.SNIPER and enemy.action == InkEnemy.Action.AIM:
				var rel: Vector2 = destination - enemy.global_position
				if rel.dot(enemy.aim) > 0.0:
					score -= maxf(0.0, 45.0 - absf(rel.cross(enemy.aim))) * (2.5 if enemy.action_left < 0.45 else 0.75)
		if available_ink != null:
			score -= destination.distance_to(available_ink.global_position) * 0.34
		elif nearest < INF:
			var comfort: float = 139.0 if game.combat_weapon.equipped_form == GridPatternRecognizer.Form.WIDE_TRIANGLE else 83.0
			score -= absf(nearest - comfort) * 0.22
		if score > best:
			best = score
			best_direction = candidate
	return best_direction


func _drive(axis: Vector2) -> void:
	Input.action_release(&"move_left")
	Input.action_release(&"move_right")
	Input.action_release(&"move_up")
	Input.action_release(&"move_down")
	if absf(axis.x) > 0.001:
		Input.action_press(&"move_right" if axis.x > 0.0 else &"move_left", absf(axis.x))
	if absf(axis.y) > 0.001:
		Input.action_press(&"move_down" if axis.y > 0.0 else &"move_up", absf(axis.y))


func _key(code: Key, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.ctrl_pressed = ctrl
		root.push_input(event, true)


func _mouse(point: Vector2, button: MouseButton, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)


func _cell(grid: WorkshopGrid, point: Vector2i) -> Vector2:
	return grid.get_global_transform() * grid.cell_center(point)


func _drag(grid: WorkshopGrid, from: Vector2i, to: Vector2i) -> void:
	_mouse(_cell(grid, from), MOUSE_BUTTON_LEFT, true)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = _cell(grid, to)
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_mouse(motion.position, MOUSE_BUTTON_LEFT, false)


func _tap_grid(grid: WorkshopGrid, point: Vector2i) -> void:
	_mouse(_cell(grid, point), MOUSE_BUTTON_LEFT, true)
	_mouse(_cell(grid, point), MOUSE_BUTTON_LEFT, false)


func _click(control: Control) -> void:
	_mouse(control.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, true)
	_mouse(control.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, false)


func _ticks(count: int) -> void:
	for i: int in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
