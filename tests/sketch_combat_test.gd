extends SceneTree

const Form = GridPatternRecognizer.Form
const Join = preload("res://scripts/progression/workshop/workshop_join.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failures += 1


func _run() -> void:
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	var game := current_scene as WeaponSandbox
	var board := game.editor
	_geometry(game.config.board)
	_split_fish(game.config)
	for i in range(1, 13):
		game.clear_field()
		game._toggle_workshop()
		await process_frame
		var menu := board.example_menu
		menu.select(i)
		board._show_example(i)
		var rule := game.config.board.patterns[menu.get_selected_id()]
		var name := menu.get_item_text(i)
		var previous := board._draft.strokes()
		board._load_example()
		_check(board._resolved != null and board._resolved.form == rule.form, name + " preview")
		board._undo()
		_check(board._draft.strokes().size() == previous.size() and board._draft.strokes()[0].same_path(previous[0]), name + " undo")
		menu.select(i)
		board._load_example()
		await process_frame
		if rule.form == Form.FISH:
			# Reproduce the player drawing the body first, then the three tail edges.
			for stroke in board._draft.strokes():
				board._erase(stroke.id)
			for edge in _fish_lines(3):
				for point in [edge.a, edge.b]:
					_tap(board.grid.get_global_transform_with_canvas() * board.grid.cell_center(point))
			_check(board._draft.strokes().size() == 7 and board._resolved != null
				and board._resolved.form == Form.FISH, "seven-stroke fish mouse preview")
		board._request_departure()
		_check(game.combat_weapon.equipped_form == rule.form, name + " equipped")
		game._spawn_preset(WeaponSandbox.TargetKind.DUMMY, WeaponSandbox.Preset.FRONT)
		var target := game.targets.get_child(0) as SandboxDummy
		if rule.form == Form.STAR:
			for dist in [200.0, 250.0]:
				game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + Vector2.RIGHT * dist, game.START)
		if rule.form == Form.ANCHOR:
			var end := game.combat_weapon.attack.flight_point(1.0)
			game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + end, game.START)
		var shots := 0
		var forks := 0
		var volley := {}
		for frame in 68:
			await physics_frame
			var amount := 0
			for child in game.player_effects.get_children():
				if child is InkProjectile:
					amount += 1
					if rule.form == Form.STAR and volley.size() < 5:
						volley[child.get_instance_id()] = [child.lead_star, child.hitbox.damage]
					if child.motif == InkProjectile.Motif.SPARK and not child.is_queued_for_deletion():
						forks += 1
			shots = maxi(shots, amount)
		var dealt := target.health.maximum - target.health.current
		_check(dealt > 0.0, name + " damages the sandbox dummy")
		print(name," damage ", dealt," simultaneous shots ", shots)
		match rule.form:
			Form.STAR:
				_check(shots == 5, name + " five simultaneous rays")
				_check(volley.values().count([true, 21.0]) == 1 and volley.values().count([false, 17.0]) == 4,
					"only the leading star gets opening dot damage")
				var middle := game.targets.get_child(1) as SandboxDummy
				var last := game.targets.get_child(2) as SandboxDummy
				_check(middle.health.current < middle.health.maximum and last.health.current == last.health.maximum,"each star shot can hit exactly two aligned dummies")
			Form.ANCHOR:
				var distant := game.targets.get_child(1) as SandboxDummy
				_check(dealt >= game.combat_weapon.attack.damage * 2,"anchor has a second return hit window")
				_check(distant.health.current < distant.health.maximum,"anchor detonates at the end of the path")
			Form.FISH: _check(shots == 2, name + " twin fish")
			Form.LIGHTNING: _check(forks >= 3, name + " branches after contact")
			Form.MORNING_STAR: _check(dealt > game.combat_weapon.attack.damage, name + " repeated damage")
			Form.BOW: _check(dealt >= 2 * game.combat_weapon.attack.damage, name + " rapid fire")
			Form.CANE: _check(dealt >= 2 * game.combat_weapon.attack.damage, name + " second pulse")
	await _branch(game)
	await _combat_changes(game)
	await _vertical_fish()
	await _formal()
	print("INK SKETCH COMBAT %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _equip_example(game: WeaponSandbox, form: Form) -> WorkshopAttack:
	game.clear_field()
	game.reset_player()
	for rule in game.config.board.patterns:
		if rule.form == form:
			var lines := rule.example(game.config.board.grid_size)
			game.combat_weapon.equip(game.config, GridPatternRecognizer.recognize(lines, game.config.board), lines, game.player_effects)
			game.combat_weapon._axis = Vector2.RIGHT
			return game.combat_weapon.attack
	return null


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _dummy(game: WeaponSandbox, x: float, y := 0.0) -> SandboxDummy:
	game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + Vector2(x, y), game.START)
	return game.targets.get_child(-1) as SandboxDummy


func _branch(game: WeaponSandbox) -> void:
	var attack := _equip_example(game, Form.BRANCH)
	var targets: Array[SandboxDummy] = []
	var origin := attack.beats[0].origin
	for i in 3:
		var axis := Vector2.from_angle(TAU * i / 3.0)
		var position := origin + axis * (64.0 if i == 0 else 135.0)
		targets.append(_dummy(game, position.x, position.y))
	await _ticks(27)
	_check(attack.rays.size() == 3 and targets.all(func(d: SandboxDummy): return d.health.current == 1000 - attack.damage),
		"Y strikes three separate bearings in a single volley")


func _combat_changes(game: WeaponSandbox) -> void:
	var weapon := game.combat_weapon
	_equip_example(game, Form.STAR)
	var moving := _dummy(game, 136)
	await _ticks(4)
	moving.global_position += Vector2.DOWN * 68
	await _ticks(26)
	_check(moving.health.current == moving.health.maximum - 21, "lead star follows lateral movement before launch")
	var umbrella := _equip_example(game, Form.UMBRELLA)
	var front := _dummy(game, 55)
	var rear := _dummy(game, -80)
	await _ticks(11)
	_check(weapon._guard != null and front.health.current < 1000 and rear.health.current == 1000, "canopy pushes forward only")
	var incoming := WorkshopWeapon.PROJECTILE.instantiate() as InkProjectile
	incoming.position = game.START + Vector2(155, 0)
	incoming.setup(Vector2.LEFT, 600, 300, 10, 0, 1, true, InkArt.RED)
	game.enemy_shots.add_child(incoming)
	await _ticks(8)
	_check(not is_instance_valid(incoming), "open triangular canopy intercepts a live enemy shot before it reaches the player")
	await _ticks(11)
	_check(weapon._guard == null and front.health.current == 1000 - umbrella.damage, "guard ends and the push only hits once")

	var blade := _equip_example(game, Form.BLADE)
	front = _dummy(game, 60)
	var far := _dummy(game, blade.reach - 12)
	var side := _dummy(game, 90, blade.effect_radius + 22)
	await _ticks(12)
	_check(front.health.current == 1000 and far.health.current == 1000, "blade windup harmless")
	await _ticks(10)
	_check(front.health.current == 1000 - blade.damage and far.health.current == front.health.current
		and side.health.current == 1000, "cleave hits along the cut and leaves its flanks clear")

	var fork := _equip_example(game, Form.FORK)
	far = _dummy(game, 198)
	var outside := _dummy(game, fork.reach + 18)
	await _ticks(19)
	_check(fork.reach > 210 and far.health.current == 1000 - fork.damage and outside.health.current == 1000,
		"extended fork reaches beyond the old limit but not beyond the visible teeth")
	_check(weapon.grip_position().distance_to(game.START) <= 32.01, "fork shaft extends without stretching the hand")

	var cane := _equip_example(game, Form.CANE)
	front = _dummy(game, 145)
	game._spawn_enemy(&"enemy.dot", game.START + Vector2(155, 5))
	var enemy := game.targets.get_child(-1) as InkEnemy
	enemy.set_physics_process(false)
	enemy.health.maximum = 200
	enemy.health.current = 200
	await _ticks(15)
	_check(front.health.current == 1000 - cane.damage and enemy.slow_left > 0.0, "ink seal slows on first pulse")
	front.position += Vector2.DOWN * 120
	await _ticks(26)
	_check(front.health.current == 1000 - cane.damage and enemy.health.current == 200 - cane.damage * 2,
		"second pulse stays at the first location")

	var bow := _equip_example(game, Form.BOW)
	weapon.set_physics_process(false)
	var row: Array[SandboxDummy] = []
	for i in 7:
		row.append(_dummy(game, bow.beats[0].origin.x + 23 + 43 * i))
	outside = _dummy(game, bow.acquisition_reach() + 16)
	await _ticks(2)
	weapon._strike(bow.beats[0])
	await _ticks(44)
	_check(row.all(func(d: SandboxDummy): return d.health.current == 1000 - bow.damage)
		and outside.health.current == 1000, "one arrow pierces seven targets once each and expires at range")
	weapon.set_physics_process(true)

	for rule in game.config.board.patterns:
		var lines := rule.example(game.config.board.grid_size)
		var attack := WorkshopAttack.resolve(game.config, GridPatternRecognizer.recognize(lines, game.config.board), lines)
		var compact := attack.mode in [WorkshopSliceConfig.Mode.PROJECTILES, WorkshopSliceConfig.Mode.PULSE,
			WorkshopSliceConfig.Mode.BOOMERANG, WorkshopSliceConfig.Mode.CANE, WorkshopSliceConfig.Mode.DRIFT, WorkshopSliceConfig.Mode.LOB, WorkshopSliceConfig.Mode.POLYGON, WorkshopSliceConfig.Mode.TRACE]
		var fit := true
		for i in 41:
			var pose := attack.reference_pose(attack.action_duration() * i / 40.0)
			if compact:
				fit = fit and pose.x.length() * attack.span * game.config.board.world_px_per_grid <= 36.01
			else:
				fit = fit and is_equal_approx(pose.x.length(), 1.0)
		_check(fit, attack.title + " scale through windup and recovery")
	var hammer := _equip_example(game, Form.HAMMER)
	var second := game.player.rack.mount(game.player, bow, game.player_effects)
	for t in [0.0, 0.08, 0.17, hammer.hammer_raised_at, hammer.beats[0].at]:
		weapon._axis = Vector2.LEFT
		second._axis = Vector2.RIGHT
		weapon._set_pose(t)
		second._set_pose(t)
		_check(is_equal_approx(weapon._hand.x.length(), 1.0)
			and is_equal_approx(second._hand.x.length(), bow.held_scale)
			and is_equal_approx(second.grip_position().distance_to(second.global_position), WorkshopAttack.GRIP_RADIUS),
			"dual wield keeps the hammer full size and the bow compact")
	game.player.rack.unmount(second)
	for sign_side in [-1.0, 1.0]:
		for point: Vector2 in [Vector2.ZERO, Vector2(6, -5), Vector2(-120, 140)]:
			var joints := InkPlayer.arm_joints(Vector2.ZERO, point, sign_side)
			_check(is_equal_approx(joints[0].length(), InkPlayer.ARM_BONE)
				and is_equal_approx(joints[0].distance_to(joints[1]), InkPlayer.ARM_BONE), "both arm bones retain length")


func _fish_lines(split: int) -> Array[BoardStroke]:
	var mouth := Vector2i(2, 3)
	var top := Vector2i(4, 2)
	var bottom := Vector2i(4, 4)
	var joint := Vector2i(5, 3)
	var high := Vector2i(6, 2)
	var low := Vector2i(6, 4)
	var lines: Array[BoardStroke] = [
		BoardStroke.new(1, mouth, top),
		BoardStroke.new(2, top, joint if split & 1 else low),
		BoardStroke.new(3, bottom, joint if split & 2 else high),
		BoardStroke.new(4, bottom, mouth),
	]
	if split & 2:
		lines.append(BoardStroke.new(5, joint, high))
	lines.append(BoardStroke.new(6, high, low))
	if split & 1:
		lines.append(BoardStroke.new(7, low, joint))
	return lines


func _split_fish(config: WorkshopSliceConfig) -> void:
	var rules := config.board
	var baseline: WorkshopAttack
	for split in 4:
		var lines := _fish_lines(split)
		var facts := GridPatternRecognizer.recognize(lines, rules)
		var attack := WorkshopAttack.resolve(config, facts, lines)
		if split == 0:
			baseline = attack
		var cost := 0
		for line in lines:
			cost += rules.stroke_cost(line)
		_check(facts.form == Form.FISH and facts.rule_id == &"pattern.fish", "fish crossing split mask %d" % split)
		_check(facts.usable_strokes.size() == lines.size() and cost == 4850, "fish keeps every stroke and the same price")
		_check(attack.rays == baseline.rays and attack.damage == baseline.damage and attack.reach == baseline.reach
			and attack.cooldown == baseline.cooldown and attack.beats[0].origin == baseline.beats[0].origin, "fish combat profile unchanged")
		lines.reverse()
		for i in lines.size():
			lines[i].id = i + 1
		_check(GridPatternRecognizer.recognize(lines, rules).form == Form.FISH, "tail first, split mask %d" % split)
	var parts := _fish_lines(3)
	var body := parts.slice(0, 4)
	var tail := parts.slice(4)
	_check(Join.error(body, tail, rules).is_empty() and GridPatternRecognizer.recognize(body + tail, rules).form == Form.FISH,
		"fusion of body and tail")
	_check(GridPatternRecognizer.recognize(body, rules).form != Form.FISH, "missing tail")
	var mirrored: Array[BoardStroke] = []
	for line in parts:
		var flip := Vector2i(-1, 1)
		var shift := Vector2i(8, 0)
		mirrored.append(BoardStroke.new(line.id, line.a * flip + shift, line.b * flip + shift))
	_check(GridPatternRecognizer.recognize(mirrored, rules).form == Form.FISH, "mirrored joined fish")
	var uneven := _fish_lines(3)
	uneven[4] = BoardStroke.new(5, Vector2i(5, 3), Vector2i(6, 1))
	uneven[5] = BoardStroke.new(6, Vector2i(6, 1), Vector2i(6, 4))
	_check(GridPatternRecognizer.recognize(uneven, rules).form == Form.FISH, "joined fish with a taller tail")
	uneven[4] = BoardStroke.new(5, Vector2i(5, 3), Vector2i(7, 1))
	uneven[5] = BoardStroke.new(6, Vector2i(7, 1), Vector2i(6, 4))
	_check(GridPatternRecognizer.recognize(uneven, rules).form != Form.FISH, "slanted tail edge")
	var flat := _fish_lines(3)
	flat[0] = BoardStroke.new(1, Vector2i(2, 2), Vector2i(4, 2))
	flat[3] = BoardStroke.new(4, Vector2i(4, 4), Vector2i(2, 2))
	_check(GridPatternRecognizer.recognize(flat, rules).form != Form.FISH, "mouth level with top of head")
	parts.append(BoardStroke.new(8, Vector2i(5, 3), Vector2i(5, 1)))
	_check(GridPatternRecognizer.recognize(parts, rules).form != Form.FISH, "extra branch at fish joint")


func _geometry(rules: BoardRules) -> void:
	for rule in rules.patterns:
		if rule.form < Form.STAR:
			continue
		var lines := rule.example(rules.grid_size)
		lines.reverse()
		_check(GridPatternRecognizer.recognize(lines, rules).form == rule.form,"%s independent of stroke order"%rule.id)
		var reflected: Array[BoardStroke] = []
		for s in lines:
			var left := Vector2i(-1, 1)
			var shift := Vector2i(8, 0)
			reflected.append(BoardStroke.new(s.id, s.b * left + shift, s.a * left + shift, 0, 0, s.kind, s.via * left + shift) if s.kind != BoardStroke.Kind.CIRCLE else
				BoardStroke.new(s.id, s.a * left + shift, s.b * left + shift, 0, 0, s.kind))
		_check(GridPatternRecognizer.recognize(reflected, rules).form == rule.form,"%s mirrored"%rule.id)
	var circle := BoardStroke.new(1, Vector2i(2, 2), Vector2i(2, 3), 0, 0, BoardStroke.Kind.CIRCLE)
	var arc := BoardStroke.new(2, Vector2i(1, 2), Vector2i(3, 2), 0, 0, BoardStroke.Kind.ARC, Vector2i(2, 1))
	_check(rules.stroke_cost(circle) == 2515 and rules.stroke_cost(arc) == 1255,"actual circumference and semicircle quotes")
	_check(BoardStroke.overlap(circle, arc),"arc on the same circle overlaps")
	_check(not BoardStroke.overlap(circle, BoardStroke.new(3, circle.a, circle.b)),"a radius is not the circumference")
	var rotated := Join.transform([arc], Vector2i(5, 0), 1)[0]
	_check(rotated.kind == arc.kind and rotated.via == Vector2i(4, 2) and rules.stroke_cost(rotated) == 1255,"arc retains middle point on rotation")
	var eye: Array[BoardStroke] = [
		BoardStroke.new(11, Vector2i(0, 2), Vector2i(2, 0)), BoardStroke.new(12, Vector2i(2, 0), Vector2i(4, 2)),
		BoardStroke.new(13, Vector2i(4, 2), Vector2i(2, 4)), BoardStroke.new(14, Vector2i(2, 4), Vector2i(0, 2))]
	var pupil: Array[BoardStroke] = [circle]
	_check(Join.error(eye, pupil, rules).is_empty(),"a centered pupil can be fused without touching the eye frame")
	var displaced := Join.transform(pupil, Vector2i(4, 0), 1)
	_check(not Join.error(eye, Join.transform(pupil, Vector2i(4, 0), 0), rules).is_empty(),"detached circle still rejected")
	_check(displaced[0].a == circle.a and displaced[0].b == Vector2i(1, 2),"circle rotation keeps center and rim distinct")
	var bow: Array[BoardStroke] = [arc, BoardStroke.new(4, arc.a, arc.b)]
	var arrow: Array[BoardStroke] = [BoardStroke.new(5, Vector2i(2, 0), Vector2i(2, 3))]
	_check(Join.error(bow, arrow, rules).is_empty(),"perpendicular midpoint crossing is a legal bow")
	_check(GridPatternRecognizer.recognize(bow + Join.transform(arrow, Vector2i.RIGHT, 0), rules).form != Form.BOW,"off-center arrow is not a bow")
	arrow[0] = BoardStroke.new(5, Vector2i(1, 0), Vector2i(3, 4))
	_check(GridPatternRecognizer.recognize(bow + arrow, rules).form != Form.BOW,"slanted arrow through midpoint is not a bow")
	_check(not BoardStroke.new(9, Vector2i(0, 0), Vector2i(1, 0), 0, 0, BoardStroke.Kind.CIRCLE).fits(rules.grid_size),"full circle must fit")
	_check(not BoardStroke.new(9, Vector2i(0, 0), Vector2i(2, 0), 0, 0, BoardStroke.Kind.ARC, Vector2i(1, 0)).fits(rules.grid_size),"collinear points rejected")
	var test := WorkshopLedger.new(rules, Vector2i(1, 2), Vector2i(3, 2))
	test.credit(5000)
	var draft := test.begin()
	draft.edit_slot(1)
	_check(draft.append_stroke(circle).is_empty() and not draft.append_stroke(arc).is_empty(),"reject re-tracing")
	_check(draft.clamp_delta(1, Vector2i(-6, 6)) == Vector2i(-1, 3),"clamp full circumference")
	_check(test.commit(draft).committed and test.balance == 2485,"actual circle payment")
	draft = test.begin()
	draft.edit_slot(1)
	var id := draft.strokes()[0].id
	draft.erase(id)
	_check(test.quote(draft).refunded == 1509,"curve refund")
	circle.b = Vector2i(3, 2)
	draft.append_stroke(circle)
	_check(draft.strokes()[0].id == id and test.quote(draft).spent == 0,"redrawing an equivalent circle restores the paid stroke")


func _tap(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event, true)


func _vertical_fish() -> void:
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	var game := current_scene as WeaponSandbox
	var board := game.editor
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.pressed = down
		root.push_input(event, true)
	await process_frame
	_tap(board.slot_cards[3].get_global_rect().get_center())
	var path := [Vector2i(3, 1), Vector2i(5, 1), Vector2i(3, 3), Vector2i(4, 4), Vector2i(5, 3), Vector2i(3, 1)]
	for i in range(1, path.size()):
		for point in [path[i - 1], path[i]]:
			_tap(board.grid.get_global_transform_with_canvas() * board.grid.cell_center(point))
	_check(board._draft.slot_strokes(3).size() == 5 and board._plan.spent == 4190,
		"vertical fish in reserve 2 costs 41.9 ink")
	_check(board._resolved != null and board._resolved.form == Form.FISH, "vertical fish reserve preview")
	board._transfer(3, 0)
	_tap(board.depart_button.get_global_rect().get_center())
	_check(not paused and game.combat_weapon.equipped_form == Form.FISH, "vertical fish equipped from reserve")
	var target := _dummy(game, 120)
	await _ticks(12)
	var fish := game.player_effects.get_children().filter(func(child: Node) -> bool:
		return child is InkProjectile and child.motif == InkProjectile.Motif.FISH)
	_check(fish.size() == 2, "vertical fish launches two fish projectiles")
	await _ticks(40)
	_check(target.health.current < target.health.maximum, "vertical fish damages a dummy")


func _formal() -> void:
	change_scene_to_file("res://scenes/workshop_game.tscn")
	await scene_changed
	var game := current_scene as WorkshopGame
	game.ledger.credit(15000)
	game._finish_battle(1)
	var board := game.editor
	await process_frame
	await process_frame
	_check(board.visible and not board.example_button.visible,"story mode only offers tracing")
	_check(board.grid.get_global_rect().end.y < 720 and board.depart_button.get_global_rect().end.y <= 720,"board fits viewport")
	board._erase(board._draft.strokes()[0].id)
	_tap(board.drawing_tools[1].get_global_rect().get_center())
	for point in [Vector2i(3, 3), Vector2i(3, 2)]:
		_tap(board.grid.get_global_transform_with_canvas() * board.grid.cell_center(point))
	_check(board._draft.strokes().size() == 1 and board._draft.strokes()[0].kind == BoardStroke.Kind.CIRCLE,"formal compass mouse")
	_tap(board.drawing_tools[0].get_global_rect().get_center())
	for point in [Vector2i(3, 2), Vector2i(3, 1)]:
		_tap(board.grid.get_global_transform_with_canvas() * board.grid.cell_center(point))
	_check(board._resolved != null and board._resolved.form == Form.BOMB,"circle and fuse")
	_tap(board.slot_cards[1].get_global_rect().get_center())
	_tap(board.drawing_tools[2].get_global_rect().get_center())
	for point in [Vector2i(5, 3), Vector2i(6, 2), Vector2i(7, 3)]:
		_tap(board.grid.get_global_transform_with_canvas() * board.grid.cell_center(point))
	_check(board._draft.strokes().size() == 1 and board._draft.strokes()[0].kind == BoardStroke.Kind.ARC,"formal three-click arc")
	_tap(board.drawing_tools[0].get_global_rect().get_center())
	for point in [Vector2i(5, 3), Vector2i(7, 3), Vector2i(6, 4), Vector2i(6, 1)]:
		_tap(board.grid.get_global_transform_with_canvas() * board.grid.cell_center(point))
	_check(board._resolved != null and board._resolved.form == Form.BOW,"弓箭")
	board._request_departure()
	_check(game.wave == 2 and game.combat_weapon.equipped_form == Form.BOMB and game.player.rack.off_hand != null and game.player.rack.off_hand.equipped_form == Form.BOW,"both playable in wave two")
