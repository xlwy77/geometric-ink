extends SceneTree

const Form = GridPatternRecognizer.Form
const Field = preload("res://scripts/combat/polygon_field.gd")
var game: WeaponSandbox
var checks := 0
var failures := 0
var uses := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	game = current_scene as WeaponSandbox
	await _square()
	await _rectangle()
	await _hexagon()
	await _octagon()
	await _automatic()
	print("INK POLYGON FIELD %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _example(form: Form) -> WorkshopAttack:
	game.combat_weapon.set_physics_process(false)
	game.clear_field()
	game.reset_player()
	uses = 0
	var rules := game.config.board
	for rule in rules.patterns:
		if rule.form == form:
			var lines := rule.example(rules.grid_size)
			var attack := WorkshopAttack.resolve(game.config, GridPatternRecognizer.recognize(lines, rules), lines)
			_check(attack != null and attack.form == form and attack.guard_time < attack.cooldown,
				"example resolves with a gap between casts")
			attack.effective_use.connect(func(_source: WorkshopAttack): uses += 1)
			return attack
	return null


func _cast(attack: WorkshopAttack, axis := Vector2.RIGHT, defend := false) -> Field:
	var field := Field.new()
	field.setup(attack, game.player.global_position, axis, defend, game.player)
	game.player_effects.add_child(field)
	return field


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _dummy(offset: Vector2, kind := WeaponSandbox.TargetKind.DUMMY) -> SandboxDummy:
	game._spawn_dummy(kind, game.START + offset, game.START)
	return game.targets.get_child(-1) as SandboxDummy


func _shoot(offset: Vector2) -> void:
	var shot := WorkshopWeapon.PROJECTILE.instantiate() as InkProjectile
	shot.position = game.enemy_shots.to_local(game.player.global_position + offset)
	shot.setup(-offset.normalized(), 1200, 400, 10, 0, 1, true, InkArt.RED)
	game.enemy_shots.add_child(shot)


func _square() -> void:
	var attack := _example(Form.SQUARE)
	var half := attack.effect_radius * sqrt(0.5)
	var corner := _dummy(Vector2.ONE * half)
	var inside := _dummy(Vector2.LEFT * 20)
	var outside := _dummy(Vector2.RIGHT * (half + 18))
	await _ticks(2)
	var field := _cast(attack)
	await _ticks(2)
	_check(corner.health.current == 1000 - attack.damage and uses == 1,
		"a corner crossing two edges registers a single effective hit")
	_check(inside.health.current == 1000 and outside.health.current == 1000, "square deals damage at the rim only")
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_shoot(direction * (half + 35))
	await _ticks(7)
	_check(game.player.health.current == game.player.health.maximum and uses == 5,
		"each of the four edges blocks a real shot and reports use")
	_shoot(Vector2.RIGHT * (half - 12))
	await _ticks(5)
	_check(game.player.health.current < game.player.health.maximum, "a shot inside the hollow ring can hit")
	game.player.global_position += Vector2.DOWN * 80
	await _ticks(2)
	_check(field.global_position.is_equal_approx(game.player.global_position), "ring follows its wearer")
	await _ticks(ceili(attack.guard_time * 60))
	game.reset_player()
	_shoot(Vector2.RIGHT * (half + 35))
	await _ticks(10)
	_check(not is_instance_valid(field) and game.player.health.current < game.player.health.maximum,
		"guard expires and leaves a real opening")


func _rectangle() -> void:
	var attack := _example(Form.RECTANGLE)
	var end := Vector2(attack.effect_radius, Field.PANEL_DISTANCE)
	var touched := _dummy(end)
	var beyond := _dummy(end + Vector2.RIGHT * 20)
	var rear := _dummy(Vector2.UP * Field.PANEL_DISTANCE)
	await _ticks(2)
	_cast(attack, Vector2.DOWN)
	await _ticks(2)
	_shoot(Vector2.DOWN * 120)
	await _ticks(8)
	_check(touched.health.current == 1000 - attack.damage and beyond.health.current == 1000
		and rear.health.current == 1000, "rotated panel hits its endpoint once, leaving side and rear open")
	_check(game.player.health.current == game.player.health.maximum and uses == 2, "panel blocks in the aimed direction")
	_shoot(Vector2.UP * 120)
	await _ticks(8)
	_check(game.player.health.current < game.player.health.maximum, "a rear shot bypasses the panel")


func _hexagon() -> void:
	var attack := _example(Form.HEXAGON)
	var near_tip := _dummy(Vector2.RIGHT * (attack.effect_radius - 2.0))
	var beyond_flat := _dummy(Vector2.DOWN * (attack.effect_radius * cos(PI / 6.0) + 14.0))
	await _ticks(2)
	_cast(attack)
	await _ticks(3)
	_check(near_tip.health.current == 1000, "hexagon grows before reaching its vertex")
	_shoot(Vector2.RIGHT * (attack.effect_radius + 35.0))
	await _ticks(ceili(attack.guard_time * 60))
	_check(game.player.health.current < game.player.health.maximum,
		"the offensive pulse cannot shield the player")
	_check(near_tip.health.current == 1000 - attack.damage and beyond_flat.health.current == 1000 and uses == 1,
		"hexagonal pulse uses its visible vertices and flats, once per target")
	game.reset_player()
	_cast(attack, Vector2.RIGHT, true)
	await _ticks(2)
	_shoot(Vector2.RIGHT * (attack.effect_radius + 35.0))
	await _ticks(12)
	_check(game.player.health.current == game.player.health.maximum and near_tip.health.current == 1000 - attack.damage
		and uses == 2, "defensive hexagon blocks without dealing extra damage")


func _octagon() -> void:
	var attack := _example(Form.OCTAGON)
	var guard := _dummy(Vector2.RIGHT * 44, WeaponSandbox.TargetKind.GUARD_FRONT)
	var outside := _dummy(Vector2.UP * (attack.effect_radius + 16))
	game._spawn_enemy(&"enemy.dot", game.START + Vector2.LEFT * 40)
	var enemy := game.targets.get_child(-1) as InkEnemy
	enemy.set_physics_process(false)
	enemy.health.maximum = 200
	enemy.health.current = 200
	await _ticks(2)
	var field := _cast(attack)
	var corner := field._outline[0]
	await _ticks(2)
	_check(guard.health.current == 1000 - attack.damage and enemy.slow_left > 0.0,
		"first pulse bypasses a frontal guard and slows a real enemy")
	game.player.global_position += Vector2.LEFT * 180
	await _ticks(8)
	_check(field.global_position.is_equal_approx(game.START) and not corner.is_equal_approx(field._outline[0]),
		"the rotating formation stays at the cast site")
	await _ticks(ceili(attack.guard_time * 60))
	_check(guard.health.current == 1000 - attack.damage * 4 and enemy.health.current == 200 - attack.damage * 4,
		"the formation has exactly four damage windows")
	_check(outside.health.current == 1000 and not is_instance_valid(field), "formation respects its boundary and lifetime")


func _automatic() -> void:
	for form in [Form.SQUARE, Form.RECTANGLE, Form.HEXAGON, Form.OCTAGON]:
		var attack := _example(form)
		var weapon := game.combat_weapon
		if form in [Form.HEXAGON, Form.OCTAGON]:
			_dummy(Vector2.RIGHT * 48)
		weapon.equip_attack(attack, game.player_effects)
		weapon.set_physics_process(true)
		var casts: Array[bool] = []
		var last := 0
		for tick in ceili(attack.cooldown * 60 * 2.5):
			await physics_frame
			for effect in game.player_effects.get_children():
				if effect is Field and effect.get_instance_id() != last:
					last = effect.get_instance_id()
					casts.append(effect.defensive)
			if casts.size() == 2:
				break
		_check(casts.size() == 2, attack.title + " activates and recasts in the real sandbox")
		if form == Form.HEXAGON:
			_check(casts.size() == 2 and casts[0] != casts[1], "hexagon alternates attack and defense")
		elif form in [Form.SQUARE, Form.RECTANGLE]:
			_check(uses == 0, "empty shield casts cannot unlock a blueprint")
