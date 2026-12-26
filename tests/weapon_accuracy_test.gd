extends SceneTree

const Form = GridPatternRecognizer.Form
const Field = preload("res://scripts/combat/sketch_field.gd")
var game: WeaponSandbox
var weapon: WorkshopWeapon
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	game = current_scene as WeaponSandbox
	weapon = game.combat_weapon
	await _hammer()
	await _seal()
	print("INK WEAPON ACCURACY %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failures += 1


func _equip(form: Form) -> WorkshopAttack:
	game.clear_field()
	game.reset_player()
	for rule in game.config.board.patterns:
		if rule.form == form:
			var lines := rule.example(game.config.board.grid_size)
			weapon.equip(game.config, GridPatternRecognizer.recognize(lines, game.config.board), lines, game.player_effects)
			return weapon.attack
	return null


func _dummy(point: Vector2) -> SandboxDummy:
	game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, point, game.START)
	return game.targets.get_child(-1) as SandboxDummy


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _hammer() -> void:
	var hammer := _equip(Form.HAMMER)
	var front := _dummy(game.START + hammer.beats[0].origin)
	await _ticks(3)
	var before := weapon._axis
	var shift := Vector2.UP * (hammer.reach + front.hurt_radius() + 18.0)
	game.player.global_position += shift
	await _ticks(ceili(hammer.hammer_raised_at * 60))
	var locked := weapon._axis
	var turn := before.angle_to(locked)
	_check(turn > 0.3 and turn <= PI * hammer.hammer_raised_at + 0.001,
		"bounded turn while lifting corrects a lateral miss")
	_check(weapon.has_pending_beat() and front.health.current == 1000, "telegraph deals no damage")
	# The player can still move the head after the bearing locks.
	game.player.global_position += Vector2.RIGHT * 12
	var landing := weapon.global_position + weapon._impact_offset()
	var outside := _dummy(landing + locked * (hammer.reach + 19.0))
	for tick in 30:
		await physics_frame
		if not weapon.has_pending_beat():
			break
	_check(weapon._axis.is_equal_approx(locked), "bearing cannot change during the downswing")
	_check(weapon.to_global(weapon._hand * hammer._tip).is_equal_approx(landing)
		and weapon._trails.back().center.is_equal_approx(landing),
		"projected landing, contact pose and damage stay aligned")
	_check(front.health.current == 1000 - hammer.damage and outside.health.current == 1000,
		"moving hammer hits once without extending the radius")
	hammer = _equip(Form.HAMMER)
	front = _dummy(game.START + hammer.beats[0].origin)
	await _ticks(3)
	front.global_position = game.START - hammer.beats[0].origin
	await _ticks(ceili(hammer.beats[0].at * 60))
	_check(front.health.current == 1000 and weapon._axis.x > 0.0, "no instant turn to a target behind the player")


func _seal() -> void:
	var cane := _equip(Form.CANE)
	var target := _dummy(game.START + Vector2.RIGHT * 110.0)
	await _ticks(3)
	var mark := target.global_position + Vector2.DOWN * 130.0
	target.global_position = mark
	game.player.global_position += Vector2.RIGHT * 40.0
	var lure := _dummy(game.START + Vector2.RIGHT * 100.0)
	await _ticks(10)
	_check(target.health.current == 1000 - cane.damage and lure.health.current == 1000,
		"first pulse follows the original target through caster and enemy movement")
	var seal := _field()
	_check(seal != null and seal.global_position.is_equal_approx(mark), "seal lands under the moving target")
	target.global_position += Vector2.DOWN * 140.0
	lure.global_position = mark
	await _ticks(26)
	_check(target.health.current == 1000 - cane.damage and lure.health.current == 1000 - cane.damage,
		"second pulse stays at the first impact and can catch a new enemy")
	cane = _equip(Form.CANE)
	target = _dummy(game.START + Vector2.RIGHT * 100.0)
	await _ticks(3)
	target.global_position = game.START + Vector2.RIGHT * (cane.reach + cane.effect_radius + 40.0)
	await _ticks(10)
	seal = _field()
	_check(seal != null and seal.global_position.is_equal_approx(game.START + Vector2.RIGHT * cane.reach)
		and target.health.current == 1000, "tracking cannot extend seal range")
	_equip(Form.CANE)
	target = _dummy(game.START + Vector2.RIGHT * 120.0)
	await _ticks(3)
	target.queue_free()
	await _ticks(10)
	_check(_field() != null and not weapon.has_pending_beat(), "deleting the target safely completes the cast")


func _field() -> Field:
	for effect in game.player_effects.get_children():
		if effect is Field:
			return effect
	return null
