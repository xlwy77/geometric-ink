extends "res://tests/sandbox_trials.gd"
## Manual soak. Pass -- 150 or -- 600. No rewards, purchases or save-game writes.
## The player holds four standard examples. Forced waves supplement the normal stream.
var _last := 0
var _gaps: Array[float] = []
var _samples := 0
var _peak := 0
var _tracked := 0

func _frame() -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		_gaps.append((now - _last) / 1000.0)
	_last = now


func _report(game: WeaponSandbox, seconds: int) -> void:
	var stats := game.stream
	print("SOAK t=%d stage=%d spawned=%d kills=%d active=%d shots=%d fx=%d nodes=%d orphans=%d mem=%.2f" % [
		seconds, stats.stage, stats.spawned, stats.kills, game.stream_targets.get_child_count(),
		game.enemy_shots.get_child_count(), game.player_effects.get_child_count(),
		get_node_count(), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		OS.get_static_memory_usage() / 1048576.0])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := 150 if args.is_empty() else int(args[0])
	if seconds < 30 or seconds > 3600:
		push_error("Expected 30–3600 seconds")
		quit(1)
		return
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	var game := current_scene as WeaponSandbox
	var loadout: Array[WorkshopAttack] = []
	for form in [Form.STAR, Form.BRANCH, Form.OCTAGON, Form.RING]:
		var ink := _lines(form, game.config.board)
		var hit := GridPatternRecognizer.recognize(ink, game.config.board)
		if hit.form != form:
			push_error("Unexpected form")
			quit(1)
			return
		loadout.append(WorkshopAttack.resolve(game.config, hit, ink))
	game.player.rack.set_loadout(game.player, loadout, game.player_effects)
	await physics_frame
	_report(game, 0)
	var initial := get_node_count()
	var initial_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var hz := Engine.physics_ticks_per_second
	var corner := 0
	game.set_streaming(true)
	process_frame.connect(_frame)
	for tick in range(1, seconds * hz + 1):
		var pos := game.player.global_position
		if pos.distance_to(ROUTE[corner]) < 27.0:
			corner = (corner + 1) % ROUTE.size()
		_steer(ROUTE[corner] - pos)
		# Fill to the normal late-game cap every 15 s. Count the extra enemies.
		if tick % (15 * hz) == 1:
			for i in range(game.stream_targets.get_child_count(), 40):
				var id := &"enemy.sniper" if i % 8 == 0 else &"enemy.dot"
				game._spawn_enemy(id, InkRules.ARENA.get_center() + Vector2.from_angle(i * TAU / 40.0) * 246.0, true)
				game.stream.spawned += 1
				_samples += 1
		await physics_frame
		_peak = maxi(_peak, game.stream_targets.get_child_count())
		_tracked = maxi(_tracked, game.player_effects.get_child_count() + game.enemy_shots.get_child_count())
		if tick % (hz * 30) == 0:
			_report(game, tick / hz)
	process_frame.disconnect(_frame)
	_steer(Vector2.ZERO)
	_gaps.sort()
	if _gaps.size() > 0:
		var wall := float(_gaps.reduce(func(a,b): return a+b, 0.0)) / 1000.0
		var slow := _gaps.filter(func(ms): return ms > 33.34).size()
		print("SOAK frames=%d wall=%.2f fps=%.2f p95_ms=%.2f p99_ms=%.2f max_ms=%.2f over33=%d" % [
			_gaps.size(), wall, _gaps.size() / wall, _gaps[floori(0.95 * _gaps.size())],
			_gaps[floori(0.99 * _gaps.size())], _gaps.back(), slow])
	var valid := game.stream.kills > 0 and game.stream.damage > 0 and _peak >= 35 and _tracked > 0
	game.clear_field()
	for i in 12:
		await physics_frame
	_report(game, seconds)
	var cleared := game.targets.get_child_count() + game.stream_targets.get_child_count() + game.enemy_shots.get_child_count()
	# The ring casts even with no targets, so also unequip it before counting idle nodes.
	game.player.rack.set_loadout(game.player, [], game.player_effects)
	game.clear_field()
	for i in 12:
		await physics_frame
	print("SOAK extra=%d peak_enemies=%d peak_shots_fx=%d initial_nodes=%d final_nodes=%d orphans_before=%d after=%d" % [
		_samples, _peak, _tracked, initial, get_node_count(), initial_orphans,
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	if not valid or cleared != 0 or get_node_count() > initial or game.player_effects.get_child_count() != 0 \
			or initial_orphans < Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT):
		push_error("Stress or cleanup check failed")
		quit(1)
		return
	print("SOAK PASS")
	quit(0)
