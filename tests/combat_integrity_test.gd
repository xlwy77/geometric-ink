extends SceneTree
## Exercise the actual sandbox presets as a player would see them, with
## automatic aim, real hurtboxes, the visible preview and no forced hits.
const Form = WorkshopForms.Form
const Preset = WeaponSandbox.Preset
const DUMMY := WeaponSandbox.TargetKind.DUMMY
var game: WeaponSandbox
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	game = current_scene as WeaponSandbox
	var board := game.config.board
	var examples := {}
	for rule in board.patterns:
		var attack := _resolve(rule.example(board.grid_size))
		examples[rule.form] = attack
		_check(attack.form == rule.form, "correct form for " + str(rule.id))
		await _front(attack)
	_check(examples.size() >= 56, "all named combat forms exercised")
	for form in [Form.STICK, Form.BEND, Form.HAMMER, Form.EYE, Form.SQUARE, Form.RECTANGLE, Form.MOON]:
		await _edge(examples[form])
	await _aim(examples[Form.FISH], examples[Form.EYE])
	for form in [Form.STICK, Form.LONG_STICK, Form.FORK, Form.BEND, Form.ANCHOR, Form.BLADE]:
		await _inner(examples[form])
	await _custom()
	await _replace()
	print("INK COMBAT INTEGRITY %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _resolve(lines: Array[BoardStroke]) -> WorkshopAttack:
	return WorkshopAttack.resolve(game.config, GridPatternRecognizer.recognize(lines, game.config.board), lines)


func _arm(attack: WorkshopAttack) -> WorkshopWeapon:
	game.clear_field()
	var weapon := game.combat_weapon
	weapon.equip_attack(attack, game.player_effects)
	return weapon


func _front(attack: WorkshopAttack) -> void:
	var weapon := _arm(attack)
	var bounds := game.editor._preview._bounds(attack)
	_check(bounds.is_finite() and bounds.has_point(Vector2.ZERO), attack.title + " has valid preview bounds")
	game._spawn_preset(DUMMY, Preset.FRONT)
	var dummy := game.targets.get_child(0) as SandboxDummy
	var grip_ok := true
	for tick in 132:
		await physics_frame
		var grip := weapon.grip_position()
		grip_ok = grip_ok and grip.is_finite() and grip.distance_to(weapon.global_position) < 40.0
		if dummy.health.current < dummy.health.maximum:
			break
	_check(grip_ok, attack.title + " keeps the grip near the body")
	_check(dummy.health.current < dummy.health.maximum, attack.title + " reaches its own front preset")
	game.clear_field()
	_check(game.player_effects.get_child_count() == 0 and not weapon.has_trails() and not weapon.is_in_flight()
		and not weapon.has_pending_beat() and weapon._guard == null, attack.title + " clears all attack state")


func _edge(attack: WorkshopAttack) -> void:
	_arm(attack)
	game._spawn_preset(DUMMY, Preset.RANGE_EDGE)
	var inside := game.targets.get_child(0) as SandboxDummy
	var outside := game.targets.get_child(1) as SandboxDummy
	for tick in 90:
		await physics_frame
	_check(inside.health.current < inside.health.maximum and outside.health.current == outside.health.maximum,
		attack.title + " range preset brackets actual contact")


func _aim(fish: WorkshopAttack, eye: WorkshopAttack) -> void:
	for distance: float in [90.0, 93.0, 96.0, 99.0, fish.acquisition_reach()]:
		_arm(fish)
		game._spawn_dummy(DUMMY, game.START + Vector2.RIGHT * distance, game.START)
		var dummy := game.targets.get_child(0) as SandboxDummy
		for tick in 90:
			await physics_frame
			if dummy.health.current < dummy.health.maximum:
				break
		_check(dummy.health.current < dummy.health.maximum, "fish converge on a stationary dummy at %.1f" % distance)
	var weapon := _arm(fish)
	game._spawn_dummy(DUMMY, game.START + Vector2.RIGHT * (fish.acquisition_reach() + 9.0), game.START)
	_check(weapon._nearest(fish.acquisition_reach()) == null, "fish respect the curved path budget")
	weapon = _arm(eye)
	game._spawn_dummy(DUMMY, game.START + Vector2.LEFT * (eye.beats[0].origin.length() - 5.0), game.START)
	game._spawn_dummy(DUMMY, game.START + Vector2.RIGHT * 110.0, game.START)
	var near := game.targets.get_child(0) as SandboxDummy
	var far := game.targets.get_child(1) as SandboxDummy
	_check(weapon._nearest(eye.acquisition_reach()) == far, "a center behind the pupil cannot divert the pulse")
	for tick in 28:
		await physics_frame
	_check(near.health.current == near.health.maximum and far.health.current == far.health.maximum - eye.damage,
		"pulse strikes the reachable target once")


func _custom() -> void:
	# A hollow shield hits only its rim, even at non-template sizes.
	for size in [Vector2i(1,1), Vector2i(6,6), Vector2i(8,2)]:
		var attack := _resolve([
			BoardStroke.new(1, Vector2i.ZERO, Vector2i(size.x, 0)),
			BoardStroke.new(2, Vector2i(size.x, 0), size),
			BoardStroke.new(3, size, Vector2i(0, size.y)),
			BoardStroke.new(4, Vector2i(0, size.y), Vector2i.ZERO)])
		_check(attack.form == (Form.SQUARE if size.x == size.y else Form.RECTANGLE), "valid custom shield")
		await _front(attack)
		await _edge(attack)
	var long_hammer := _resolve([
		BoardStroke.new(1, Vector2i(0, 2), Vector2i(7, 2)),
		BoardStroke.new(2, Vector2i(7, 1), Vector2i(7, 3)),
		BoardStroke.new(3, Vector2i(7, 3), Vector2i(8, 3)),
		BoardStroke.new(4, Vector2i(8, 3), Vector2i(8, 1)),
		BoardStroke.new(5, Vector2i(8, 1), Vector2i(7, 1))])
	_check(long_hammer.form == Form.HAMMER, "long handle remains a hammer")
	await _front(long_hammer)


func _inner(attack: WorkshopAttack) -> void:
	var weapon := _arm(attack)
	var reach := attack.acquisition_reach()
	var gap := attack.minimum_reach()
	_check(gap > 10, attack.title + " has an inner edge on its standard drawing")
	# A small dot is wholly inside the grip. A larger bulwark at exactly
	# the same center touches the visible ink and must remain hittable.
	var point := game.START + Vector2.RIGHT * (gap - 12.0)
	game._spawn_dummy(DUMMY, point, game.START)
	var near := game.targets.get_child(0) as SandboxDummy
	var near_radius := near.hurt_radius()
	var throwable := attack.mode == WorkshopSliceConfig.Mode.BOOMERANG
	_check(weapon._nearest(reach) == (near if throwable else null), attack.title + " preserves possible return hits")
	game._spawn_dummy(DUMMY, game.START + Vector2.LEFT * 68.0, game.START)
	var far := game.targets.get_child(1) as SandboxDummy
	_check(weapon._nearest(reach) == far, attack.title + " selects an accessible target over the grip gap")
	for tick in 90:
		await physics_frame
		if far.health.current < far.health.maximum:
			break
	_check(far.health.current < far.health.maximum, attack.title + " lands a real hit in the opposite direction")
	_arm(attack)
	game._spawn_dummy(WeaponSandbox.TargetKind.GUARD_BACK, point, game.START)
	var wide := game.targets.get_child(0) as SandboxDummy
	_check(wide.hurt_radius() > near_radius and weapon._nearest(reach) == wide,
		attack.title + " retains a target whose hurt circle overlaps the grip edge")
	for tick in 90:
		await physics_frame
		if wide.health.current < wide.health.maximum:
			break
	_check(wide.health.current < wide.health.maximum, attack.title + " real rim contact")


func _replace() -> void:
	game.clear_field()
	var rack := game.player.rack
	game._toggle_workshop()
	var draft := game.editor._draft
	for i in 2:
		draft.expand_slot(true)
	var forms := [Form.BOMB, Form.RING, Form.SQUARE, Form.BEND]
	for i in forms.size():
		draft.edit_slot(WorkshopDraft.WEAPON_SLOTS[i])
		for rule in game.config.board.patterns:
			if rule.form == forms[i]:
				_check(draft.try_example(rule).is_empty(), "load " + str(rule.id))
				break
	game.editor._refresh()
	game._apply(draft)
	_check(rack.equipped_weapons().size() == 4 and rack.main_hand.equipped_form == Form.BOMB,
		"sandbox equips all four paid shapes")
	game._spawn_dummy(DUMMY, game.START + Vector2.RIGHT * 140.0, game.START)
	for tick in 30:
		await physics_frame
	_check(game.player_effects.get_child_count() > 0, "pending effects before replacing the rack")
	game._toggle_workshop()
	draft = game.editor._draft
	for i in 4:
		draft.swap_slots(WorkshopDraft.WEAPON_SLOTS[i], WorkshopDraft.RESERVE_SLOTS[i])
	draft.edit_slot(0)
	game.editor._edit_line(Vector2i(3, 3), Vector2i(5, 3))
	game._apply(draft)
	_check(not paused and rack.equipped_weapons().size() == 1 and rack.main_hand.equipped_form == Form.STICK
		and game.player_effects.get_child_count() == 0, "sandbox apply drops previous effects and extra weapons")
	var dummy := game.targets.get_child(0) as SandboxDummy
	var hp := dummy.health.current
	for tick in 90:
		await physics_frame
	_check(dummy.health.current == hp, "old casts cannot damage a retained dummy after re-equipping")
