extends SceneTree

const GAME: String = "res://scenes/game.tscn"
const PROJECTILE: PackedScene = preload("res://scenes/combat/projectile.tscn")

var failures: int = 0
var assertions: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func _ticks(count: int) -> void:
	for _index: int in range(count):
		await physics_frame


func _key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	event = InputEventKey.new()
	event.keycode = code
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _choose(number: Key) -> void:
	_key(number)
	await _ticks(2)


func _click(control: Control) -> void:
	var point: Vector2 = control.get_global_rect().get_center()
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)


func _fund(game: InkGame) -> void:
	game._collect_ink(maxi(0, InkRules.ink_cost(game.level) - game.ink))
	await _ticks(3)


func _select_slot(game: InkGame, slot: int) -> void:
	var button: Button = game.workshop.get_node("Sheet/Slots/Slot%d" % (slot + 1)) as Button
	button.pressed.emit()


func _target(game: InkGame, location: Vector2, kind: InkEnemy.Kind, moving: bool, real_drop: bool) -> InkEnemy:
	var enemy: InkEnemy = InkGame.ENEMY_SCENE.instantiate() as InkEnemy
	enemy.position = game.enemies.to_local(location)
	enemy.setup(kind, game.player, game.shots, 1, 0.0)
	if real_drop:
		enemy.defeated.connect(game._on_enemy_defeated)
	game.enemies.add_child(enemy)
	enemy.set_physics_process(moving)
	return enemy


func _shot(game: InkGame, origin: Vector2, direction: Vector2, hostile: bool, contacts: int = 1) -> InkProjectile:
	var bullet: InkProjectile = PROJECTILE.instantiate() as InkProjectile
	bullet.position = game.shots.to_local(origin)
	bullet.setup(direction, 1720.0, 340.0, 15.0, 0.0, contacts, hostile, InkArt.RED if hostile else InkArt.TEAL)
	game.shots.add_child(bullet)
	return bullet


func _draw_form(game: InkGame, slot: int, shape_key: Key, strokes: int) -> void:
	for _index: int in range(strokes - 1):
		await _fund(game)
		_select_slot(game, slot)
		await _choose(KEY_2)
		await _choose(shape_key)
	_check(game.player.rack.slots[slot].state == InkWeapon.FormState.CLOSING, "final stroke starts closing Tween")
	await _ticks(33)
	_check(game.player.rack.slots[slot].state == InkWeapon.FormState.CLOSED, "closing Tween enables the new weapon")


func _run() -> void:
	var opened: Error = change_scene_to_file(GAME)
	if opened != OK:
		push_error(error_string(opened))
		quit(1)
		return
	await scene_changed
	var game: InkGame = current_scene as InkGame
	game._rng.seed = 1986
	game._spawn_left = 100.0
	var rack: WeaponRack = game.player.rack
	var stick: InkWeapon = rack.slots[0]
	_check(rack.slots.size() == 1 and stick.recipe == RecipeBook.STICK, "starts with one auto-swinging stick")
	var origin: Vector2 = game.player.global_position
	Input.action_press(&"move_right")
	await _ticks(27)
	Input.action_release(&"move_right")
	_check(game.player.global_position.x - origin.x > 62.0, "input moves player to the right")
	await _ticks(16)
	_check(game.player.drive.is_zero_approx(), "movement decelerates after releasing input")

	_target(game, game.player.global_position + Vector2(59.0, 0.0), InkEnemy.Kind.DOT, false, true)
	await _ticks(40)
	_check(game.kills == 1 and game.ink > 0, "automatic stick kills a dot and the real drop magnetizes into the player")

	var rare: InkPickup = InkGame.PICKUP_SCENE.instantiate() as InkPickup
	rare.position = game.drops.to_local(game.player.global_position + Vector2.LEFT * 125.0)
	rare.setup(game.player, true, InkRules.ink_cost(game.level) - game.ink + 3)
	rare.collected.connect(game._collect_ink)
	game.drops.add_child(rare)
	await _ticks(56)
	_check(paused and game.workshop.visible, "rare ink magnetizes from outside the normal radius and opens the board")
	var time_before: float = game.elapsed
	await _ticks(6)
	_check(is_equal_approx(game.elapsed, time_before), "physics clock stops during the board")
	var bank: int = game.ink
	await _choose(KEY_2)
	_key(KEY_ESCAPE)
	await _ticks(2)
	_check(paused and bank == game.ink, "preview and back do not spend ink")
	var strengthen_card: UpgradeCard = game.workshop.get_node("Sheet/Cards/Card1") as UpgradeCard
	_check(strengthen_card.size.x > 240.0 and strengthen_card.size.y >= 224.0, "upgrade card has room for its three lines of copy")
	_click(strengthen_card)
	_check(game.workshop.title_label.text == "画板 / 强化笔画", "click opens the upgrade subpanel while the world is paused")
	await _choose(KEY_1)
	_check(not paused and game.level == 1 and stick.heavy_level == 1 and game.ink == 3, "thicken uses exactly one level and preserves excess ink")

	await _fund(game)
	await _choose(KEY_2)
	await _choose(KEY_1)
	_check(stick.stroke_count == 2 and stick.recipe == RecipeBook.STICK and stick.state == InkWeapon.FormState.OPEN, "the second stroke does not yet change the attack")
	await _fund(game)
	await _choose(KEY_2)
	await _choose(KEY_1)
	_check(stick.stroke_count == 3 and stick.recipe == RecipeBook.TRIANGLE and stick.state == InkWeapon.FormState.CLOSING, "third stroke commits to the triangle")
	await _ticks(34)
	_check(stick.state == InkWeapon.FormState.CLOSED, "triangle closure completes after its Tween")

	var first: InkEnemy = _target(game, game.player.global_position + Vector2.RIGHT * 138.0, InkEnemy.Kind.DOT, false, false)
	var second: InkEnemy = _target(game, game.player.global_position + Vector2.RIGHT * 184.0, InkEnemy.Kind.DOT, false, false)
	await _ticks(15)
	_check(is_instance_valid(first) and first.health.current < 21.0, "triangle rifle automatically hits its nearest target")
	_check(is_instance_valid(second) and second.health.current < 21.0, "one triangle dart penetrates a second target")
	if is_instance_valid(first):
		first.queue_free()
	if is_instance_valid(second):
		second.queue_free()
	stick.set_physics_process(false)
	await _ticks(38)

	var marksman: InkEnemy = _target(game, game.player.global_position + Vector2.LEFT * 205.0, InkEnemy.Kind.SNIPER, true, false)
	await _ticks(40)
	_check(marksman.action == InkEnemy.Action.AIM, "triangle enemy telegraphs with a locked aim state")
	var pre_shot: float = game.player.health.current
	await _ticks(78)
	_check(game.player.health.current < pre_shot, "a sniper's aimed ray damages the player")
	marksman.queue_free()
	await _ticks(44)

	await _fund(game)
	await _choose(KEY_3)
	_check(rack.slots.size() == 2, "board creates a new independent stick slot")
	await _draw_form(game, 1, KEY_2, 4)
	var shield: InkWeapon = rack.slots[1]
	_check(shield.recipe == RecipeBook.SQUARE and shield.interceptor.collision_layer == InkRules.SHIELD, "closed square enables its interceptor on layer 8")
	shield.set_physics_process(false)
	var player_pos: Vector2 = game.player.global_position
	var shield_ray: Vector2 = player_pos.direction_to(shield.interceptor.global_position)
	pre_shot = game.player.health.current
	var blocked: InkProjectile = _shot(game, player_pos + shield_ray * 95.0, -shield_ray, true)
	await _ticks(12)
	_check(not is_instance_valid(blocked) and is_equal_approx(game.player.health.current, pre_shot), "shield consumes a ray before it can hit the player")
	_shot(game, player_pos - shield_ray * 80.0, shield_ray, true)
	await _ticks(10)
	_check(game.player.health.current < pre_shot, "uncovered side remains vulnerable to hostile rays")

	await _fund(game)
	await _choose(KEY_3)
	await _draw_form(game, 2, KEY_3, 8)
	var rune: InkWeapon = rack.slots[2]
	_check(rack.slots.size() == 3 and rune.recipe == RecipeBook.OCTAGON and rune.stroke_count == 8, "eight structural strokes unlock the octagon in slot 3")
	await _fund(game)
	_select_slot(game, 0)
	await _choose(KEY_3)
	_check(stick.tempo_level == 1 and rack.slots.size() == 3, "the third board choice switches to rhythm at the slot cap")
	await _fund(game)
	_select_slot(game, 0)
	await _choose(KEY_2)
	_check(stick.reach_level == 1, "an already closed rifle can extend its range")

	var bulwark: InkEnemy = _target(game, game.player.global_position + Vector2.LEFT * 53.0, InkEnemy.Kind.BULWARK, false, false)
	rune._cooldown_left = 3.0
	rune._field_left = 0.0
	var health: float = bulwark.health.current
	bulwark.hurtbox.receive_hit(20.0, bulwark.global_position + bulwark.facing * 12.0, 0.0, 0.0, false)
	_check(absf((health - bulwark.health.current) - 6.8) < 0.01, "bulwark reduces damage from its front")
	health = bulwark.health.current
	bulwark.hurtbox.receive_hit(20.0, bulwark.global_position - bulwark.facing * 12.0, 0.0, 0.0, false)
	_check(is_equal_approx(health - bulwark.health.current, 20.0), "bulwark takes full damage from its rear")
	health = bulwark.health.current
	rune._cooldown_left = 0.0
	await _ticks(5)
	_check(is_equal_approx(health - bulwark.health.current, rune.recipe.damage) and bulwark.slow_left > 0.0, "octagon area ticks ignore guard and apply slow")
	var field_center: Vector2 = rune._field_center
	game.player.position += Vector2.RIGHT * 43.0
	await _ticks(4)
	_check(rune._field_center == field_center, "the field remains at its original world position")

	var combined: WeaponRecipe = WeaponRecipe.new()
	combined.component_ids = [&"triangle", &"square", &"square"]
	_check(combined.matches_components([&"square", &"triangle", &"square"]) and not combined.matches_components([&"square", &"triangle", &"triangle"]), "future composition respects ingredient multiplicity without requiring order")
	combined.required_strokes = 2
	combined.composition_edges = PackedVector2Array([Vector2.LEFT, Vector2.UP, Vector2.UP, Vector2.RIGHT])
	_check(combined.preview() == combined.composition_edges and combined.preview(1).size() == 2, "composite recipe displays its own line pairs")

	game.player.health.immunity_left = 0.0
	game.player.health.take_damage(999.0)
	_check(game.finished and paused and game.result.visible, "death shows the result overlay and pauses")
	_key(KEY_ENTER)
	await _ticks(6)
	game = current_scene as InkGame
	if game == null or game.finished:
		_check(false, "Enter can reload the real game scene")
		_end()
		return
	_check(not paused and game.player.rack.slots.size() == 1 and game.level == 0 and game.player.health.current == 100.0, "replay clears old stats, equipment, and pause")
	await _verify_natural_run(game)
	_end()


func _verify_natural_run(game: InkGame) -> void:
	game._rng.seed = 3117
	var kinds: Dictionary[InkEnemy.Kind, bool] = {}
	var boards: int = 0
	for _index: int in range(1140):
		if game.finished:
			break
		for node: Node in game.enemies.get_children():
			var enemy: InkEnemy = node as InkEnemy
			kinds[enemy.kind] = true
		if game.workshop.visible:
			boards += 1
			await _pilot_upgrade(game)
		_drive(_pilot_direction(game))
		await _ticks(10)
	_drive(Vector2.ZERO)
	print("Natural run: %.2fs, wave %d, %d kills, %d upgrades, %.0f HP" % [game.elapsed, game.wave, game.kills, game.level, game.player.health.current])
	_check(kinds.size() == 3 and game.kills > 0 and boards > 0, "natural early waves spawn all three enemies and earn an upgrade without injected ink")
	var rack: WeaponRack = game.player.rack
	_check(rack.slots.size() == 3 and rack.slots[2].recipe == RecipeBook.OCTAGON, "the natural run earns enough ink to build the eight-stroke rune")
	_check(game.finished and paused and game.wave == InkRules.WAVE_COUNT and game.result.heading.text == "草稿完成", "survival clock reaches the victory overlay")


func _pilot_upgrade(game: InkGame) -> void:
	_select_slot(game, 0)
	if game.level == 0:
		await _choose(KEY_3)
	elif game.level <= 2:
		await _choose(KEY_2)
		await _choose(KEY_1)
	elif game.level == 3:
		await _choose(KEY_3)
	elif game.level >= 6 and game.level <= 12:
		_select_slot(game, 2)
		await _choose(KEY_2)
		await _choose(KEY_3)
	else:
		await _choose(KEY_1)
		await _choose(KEY_1 if game.level % 4 != 0 else KEY_3)


func _drive(axis: Vector2) -> void:
	Input.action_release(&"move_left")
	Input.action_release(&"move_right")
	Input.action_release(&"move_up")
	Input.action_release(&"move_down")
	if absf(axis.x) > 0.001:
		Input.action_press(&"move_right" if axis.x > 0.0 else &"move_left", absf(axis.x))
	if absf(axis.y) > 0.001:
		Input.action_press(&"move_down" if axis.y > 0.0 else &"move_up", absf(axis.y))


func _pilot_direction(game: InkGame) -> Vector2:
	var player_pos: Vector2 = game.player.global_position
	var available_ink: InkPickup = null
	var ink_score: float = 320.0
	for node: Node in game.drops.get_children():
		var drop: InkPickup = node as InkPickup
		var rank: float = player_pos.distance_to(drop.global_position) / (1.45 if drop.rare else 1.0)
		if not drop.magnetized and rank < ink_score:
			available_ink = drop
			ink_score = rank
	var center: Vector2 = InkRules.ARENA.get_center()
	var best_direction: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	var active_enemies: Array[Node] = game.enemies.get_children()
	for index: int in range(13):
		var direction: Vector2 = Vector2.from_angle(float(index) * TAU / 12.0) if index < 12 else Vector2.ZERO
		var end: Vector2 = InkRules.clamp_to_arena(player_pos + direction * 84.0, 27.0)
		var mid: Vector2 = player_pos.lerp(end, 0.5)
		var score: float = -end.distance_to(center) * 0.039
		var closest: float = INF
		if available_ink != null:
			score -= end.distance_to(available_ink.global_position) * 0.38
		if direction != Vector2.ZERO:
			score += game.player.drive.normalized().dot(direction) * 5.0
		for node: Node in active_enemies:
			var enemy: InkEnemy = node as InkEnemy
			var distance: float = minf(end.distance_to(enemy.global_position), mid.distance_to(enemy.global_position) + 10.0)
			score -= maxf(0.0, (88.0 if enemy.kind == InkEnemy.Kind.BULWARK else 66.0) - distance) * 1.55
			closest = minf(closest, distance)
			if enemy.kind == InkEnemy.Kind.SNIPER and enemy.action == InkEnemy.Action.AIM:
				var rel: Vector2 = end - enemy.global_position
				if rel.dot(enemy.aim) > 0.0:
					score -= maxf(0.0, 40.0 - absf(rel.cross(enemy.aim))) * (2.1 if enemy.action_left < 0.39 else 0.55)
		if available_ink == null and closest < INF:
			score -= absf(closest - (88.0 if game.level <= 2 else 148.0)) * 0.22
		if score > best_score:
			best_score = score
			best_direction = direction
	return best_direction


func _end() -> void:
	if failures == 0:
		print("INK SMOKE PASS (%d assertions)" % assertions)
	else:
		push_error("INK SMOKE FAILED: %d / %d checks" % [failures, assertions])
	quit(0 if failures == 0 else 1)
