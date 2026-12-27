extends SceneTree

const Trace = preload("res://scripts/combat/ink_trace.gd")
const Form = WorkshopForms.Form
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
	var game := current_scene as WeaponSandbox
	var board := game.config.board
	var weapon := game.combat_weapon
	weapon.set_physics_process(false)
	for rule in board.patterns:
		var lines := rule.example(board.grid_size)
		var match_result := GridPatternRecognizer.recognize(lines, board)
		var attack := WorkshopAttack.resolve(game.config, match_result, lines)
		if attack.mode != WorkshopSliceConfig.Mode.TRACE:
			continue
		var label := attack.title
		_split(rule, board)
		# A cast is part of combat even after the player moves past its origin.
		game.clear_field()
		var distance := attack.reach * 0.48
		game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + Vector2.RIGHT * distance, game.START)
		var target := game.targets.get_child(0) as SandboxDummy
		game._spawn_dummy(WeaponSandbox.TargetKind.DUMMY, game.START + Vector2.DOWN * 310, game.START)
		var beyond := game.targets.get_child(1) as SandboxDummy
		await physics_frame
		weapon.equip_attack(attack, game.player_effects)
		weapon._axis = Vector2.RIGHT
		weapon._target_distance = distance
		weapon._strike(attack.beats[0])
		var frame_ok := true
		var windows := {}
		for i in 21:
			var step := Trace.sample(attack, i / 20.0, distance, Vector2.ZERO)
			windows[step.window] = true
			frame_ok = frame_ok and step.segments.size() == step.radii.size() * 2
			for v in step.segments:
				frame_ok = frame_ok and v.is_finite()
		_check(frame_ok, label + " finite preview and collision samples")
		for tick in ceili(attack.duration * 60.0) + 3:
			await physics_frame
		var dealt := target.health.maximum - target.health.current
		_check(dealt > 0 and dealt <= attack.damage * windows.size() + 0.01, label + " hits a near target at most once per window, actual " + str(dealt))
		_check(beyond.health.current == beyond.health.maximum, label + " outside target unharmed")
		_check(not game.player_effects.get_children().any(func(child): return child is Trace), label + " cast expires")
		if attack.form == Form.SPINDLE:
			var moved := Trace.sample(attack, 0.5, distance, Vector2.DOWN * 75.0)
			_check(moved.segments[0] == Vector2.DOWN * 75.0 and moved.segments[1].y == 0.0, "spool anchored while the hand moves")
		if attack.form == Form.HARPOON:
			_check(not Trace.sample(attack, 0.3, distance, Vector2.ZERO).pull
				and Trace.sample(attack, 0.7, distance, Vector2.ZERO).pull, "only the returning hook pulls")
	await _collection(game)
	print("INK TRACE %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _split(rule: WorkshopPatternRule, board: BoardRules) -> void:
	var lines := rule.example(board.grid_size)
	for i in lines.size():
		var edge := lines[i]
		if edge.kind != BoardStroke.Kind.LINE:
			continue
		for x in board.grid_size.x:
			for y in board.grid_size.y:
				var mid := Vector2i(x, y)
				if mid == edge.a or mid == edge.b or not BoardStroke.on_segment(mid, edge.a, edge.b):
					continue
				var pieces := BoardStroke.copies(lines)
				pieces[i] = BoardStroke.new(edge.id, edge.a, mid)
				pieces.append(BoardStroke.new(lines.size() + 1, mid, edge.b))
				pieces.reverse()
				_check(GridPatternRecognizer.recognize(pieces, board).form == rule.form, "%s split at %s" % [rule.id, mid])

func _collection(game: WeaponSandbox) -> void:
	game.clear_field()
	var rules := game.config.board
	var arcs: Array[BoardStroke] = [
		BoardStroke.new(1, Vector2i(2, 2), Vector2i(4, 2), 0, 0, BoardStroke.Kind.ARC, Vector2i(3, 1)),
		BoardStroke.new(2, Vector2i(2, 2), Vector2i(4, 2), 0, 0, BoardStroke.Kind.ARC, Vector2i(3, 3)),
	]
	var result := GridPatternRecognizer.recognize(arcs, rules)
	_check(result.form == Form.RING, "two complementary arcs also make a return ring")
	var ring := WorkshopAttack.resolve(game.config, result, arcs)
	_check(is_equal_approx(ring.reach, 188.0), "ring size uses the diameter")
	var collected: Array[int] = []
	var uses: Array[int] = []
	ring.effective_use.connect(func(source): uses.append(source.form))
	var pickups: Array[InkPickup] = []
	for distance in [176.0, 265.0]:
		var drop := preload("res://scenes/world/ink_pickup.tscn").instantiate() as InkPickup
		drop.setup(game.player, false, 3)
		drop.position = game.START + Vector2.RIGHT * distance
		drop.collected.connect(func(value): collected.append(value))
		game.add_child(drop)
		pickups.append(drop)
	var weapon := game.combat_weapon
	weapon.equip_attack(ring, game.player_effects)
	weapon.set_physics_process(true)
	for tick in 21:
		await physics_frame
	_check(not pickups[0].magnetized and uses.is_empty(), "outbound wave does not give income or discovery")
	for tick in 15:
		await physics_frame
	_check(pickups[0].magnetized and not pickups[1].magnetized and uses == [Form.RING], "return wave attracts once only within reach")
	for tick in 45:
		await physics_frame
	_check(collected == [3] and not is_instance_valid(pickups[0]) and not pickups[1].magnetized,
		"one physical pickup collected at face value, no synthetic drops")
