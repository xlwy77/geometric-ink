extends SceneTree
## Compare the real hand-drawn scale, the visible cast, and automatic targeting.
const Form = WorkshopForms.Form
const Trace = preload("res://scripts/combat/ink_trace.gd")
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
	game.combat_weapon.set_physics_process(false)
	var board := game.config.board
	for rule in board.patterns:
		var attack := _resolve(rule.example(board.grid_size))
		if attack.mode in [WorkshopSliceConfig.Mode.TRACE, WorkshopSliceConfig.Mode.POLYGON]:
			_check(absf(attack.reach - game.config.profile(rule.form).reach) < 0.01,
				attack.title + " reference size still reaches its authored distance")
	var large := _resolve([
		BoardStroke.new(1, Vector2i.ZERO, Vector2i(8,6), 0, 0, BoardStroke.Kind.ARC, Vector2i(3,2)),
		BoardStroke.new(2, Vector2i.ZERO, Vector2i(8,6))])
	_check(large.form == Form.BELL and is_equal_approx(large.span, 10.0), "ten-grid bell remains intact")
	_check(large.reach > 350 and large.reach < 380 and large.cooldown > 1.0, "large bell reach has diminishing returns")
	var pulse := Trace.sample(large, 1.0, large.reach, Vector2.ZERO)
	_check(is_equal_approx(pulse.segments[0].x, large.reach * 1.4), "visible outer ripple shares the reduced reach")
	var shield := _resolve(_edges([[0,0,6,0],[6,0,6,6],[6,6,0,6],[0,6,0,0]]))
	_check(shield.form == Form.SQUARE and shield.reach > 85 and shield.reach < 146
		and shield.effect_radius == shield.reach, "large square still grows, within field bound")
	var small := _resolve(_edges([[0,0,1,0],[1,0,1,1],[1,1,0,1],[0,1,0,0]]))
	_check(absf(small.reach - 42.5) < 0.01, "below-reference field scales linearly")
	var stick := _resolve(_edges([[0,0,8,0]]))
	_check(stick.form == Form.LONG_STICK and stick.reach > 8 * board.world_px_per_grid,
		"physical melee reach retains the whole drawing")
	var moon := _resolve([
		BoardStroke.new(1, Vector2i(0,3), Vector2i(8,3), 0, 0, BoardStroke.Kind.ARC, Vector2i(4,0)),
		BoardStroke.new(2, Vector2i(0,3), Vector2i(8,3), 0, 0, BoardStroke.Kind.ARC, Vector2i(4,2))])
	var lantern := _resolve(_edges([[0,1,8,1],[8,1,8,5],[8,5,0,5],[0,5,0,1],[4,0,4,1],[4,5,4,6]]))
	_check(moon.form == Form.MOON and lantern.form == Form.LANTERN, "oversized drawings remain identifiable")
	await _auto_aim(moon)
	await _auto_aim(lantern)
	print("INK TRACE SCALE %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _resolve(lines: Array[BoardStroke]) -> WorkshopAttack:
	return WorkshopAttack.resolve(game.config, GridPatternRecognizer.recognize(lines, game.config.board), lines)


func _edges(coords: Array) -> Array[BoardStroke]:
	var lines: Array[BoardStroke] = []
	for edge in coords:
		lines.append(BoardStroke.new(lines.size() + 1, Vector2i(edge[0],edge[1]), Vector2i(edge[2],edge[3])))
	return lines


func _auto_aim(attack: WorkshopAttack) -> void:
	game.clear_field()
	var weapon := game.combat_weapon
	weapon.equip_attack(attack, game.player_effects)
	game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + Vector2.LEFT * 24, game.START)
	var near := game.targets.get_child(0) as SandboxDummy
	await physics_frame
	_check(weapon._nearest(attack.acquisition_reach()) == null, attack.title + " skips an unreachable target")
	near.position.x = game.START.x - attack.minimum_reach() + near.hurt_radius() * 0.5
	_check(weapon._nearest(attack.acquisition_reach()) == near, attack.title + " includes overlapping hurt circles")
	near.position.x = game.START.x - 24
	game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + Vector2.RIGHT * attack.reach * 0.65, game.START)
	var far := game.targets.get_child(1) as SandboxDummy
	await physics_frame
	_check(weapon._nearest(attack.acquisition_reach()) == far, attack.title + " prefers the reachable target")
	weapon.set_physics_process(true)
	for tick in ceili((attack.duration + attack.beats[0].at) * 60.0) + 5:
		await physics_frame
	weapon.set_physics_process(false)
	_check(far.health.current < far.health.maximum and near.health.current == near.health.maximum,
		attack.title + " automatic casts hit only the real band")
