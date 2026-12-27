extends SceneTree
## Headless sandbox comparison, outside the routine regression suite.
## godot --headless --fixed-fps 60 --script res://tests/sandbox_trials.gd -- --seconds=90 --start=0 --count=20 --path=clockwise
## Use --pair=12,18 or --pair=12,18,25,38 instead of start/count for one loadout.
## Ink includes only the reference drawings, never slot expansion charges.
## Indices are GridPatternRecognizer.Form minus one. Each row is cumulative.
## For a single hammer, count impact frames with no damage. "brake" releases
## movement during the wind-up on the same route as "clockwise".

const Form = GridPatternRecognizer.Form
const ROUTE := [Vector2(900, 220), Vector2(900, 576), Vector2(252, 576), Vector2(252, 220)]
const ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var options := {"seconds": "90", "start": "0", "count": str(WorkshopForms.PROFILES.size()),
		"path": "clockwise", "pair": "", "interval": "0"}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2 or not options.has(parts[0]):
			push_error("Unknown trial option: " + arg)
			quit(1)
			return
		options[parts[0]] = parts[1]
	for key in ["seconds", "start", "count", "interval"]:
		if not options[key].is_valid_int() or options[key].to_int() < 0:
			push_error("Expected a nonnegative integer for " + key)
			quit(1)
			return
	var start := int(options.start)
	var count := int(options.count)
	var seconds := int(options.seconds)
	var interval := int(options.interval)
	var path: String = options.path
	if seconds == 0 or count == 0 or start >= WorkshopForms.PROFILES.size() or path not in ["clockwise", "counter", "still", "brake"]:
		push_error("Invalid trial range or path")
		quit(1)
		return
	var trials := []
	if options.pair != "" or "--pair=" in OS.get_cmdline_user_args():
		var pair: PackedStringArray = options.pair.split(",")
		if pair.size() < 2 or pair.size() > WorkshopDraft.MAX_CAPACITY.x:
			push_error("Expected 2 to %d weapon indices in --pair" % WorkshopDraft.MAX_CAPACITY.x)
			quit(1)
			return
		var selected: Array[int] = []
		for index in pair:
			if not index.is_valid_int() or int(index) < 0 or int(index) >= WorkshopForms.PROFILES.size():
				push_error("Invalid weapon index: " + index)
				quit(1)
				return
			selected.append(int(index))
		trials.append(selected)
	else:
		for i in range(start, mini(start + count, WorkshopForms.PROFILES.size())):
			trials.append([i])
	print("TRIAL,index,name,path,seconds,ink,kills,damage,taken,defeats,first_death_s,alive,spawned,slams,missed_slams")
	for indices in trials:
		change_scene_to_file("res://scenes/weapon_sandbox.tscn")
		await scene_changed
		var game := current_scene as WeaponSandbox
		var loadout: Array[WorkshopAttack] = []
		var labels := PackedStringArray()
		var ids := PackedStringArray()
		var cost := 0
		var weight := 0
		for index in indices:
			var lines := _lines(index + 1, game.config.board)
			var facts := GridPatternRecognizer.recognize(lines, game.config.board)
			if lines.is_empty() or facts.form != index + 1:
				push_error("Example mismatch for weapon %d" % index)
				quit(1)
				return
			var attack := WorkshopAttack.resolve(game.config, facts, lines)
			weight += game.config.board.slot_weights.get(facts.shape_id, 1)
			if attack == null or weight > WorkshopDraft.MAX_CAPACITY.x:
				push_error("Unavailable or overweight trial loadout: " + str(indices))
				quit(1)
				return
			loadout.append(attack)
			labels.append(attack.title)
			ids.append(str(index))
			for line in lines:
				cost += game.config.board.stroke_cost(line)
		game.player.rack.set_loadout(game.player, loadout, game.player_effects)
		if game.player.rack.equipped_weapons().size() != indices.size():
			push_error("Failed to equip every trial weapon: " + str(indices))
			quit(1)
			return
		await physics_frame
		game.set_streaming(true)
		var clockwise := path != "counter"
		var corner := 0 if clockwise else 3
		var hammer := loadout.size() == 1 and loadout[0].mode == WorkshopSliceConfig.Mode.HAMMER
		var slams := 0
		var misses := 0
		var stats := game.stream
		var ticks := Engine.physics_ticks_per_second
		for tick in range(1, seconds * ticks + 1):
			var winding_up := hammer and game.combat_weapon.has_pending_beat()
			var before := stats.damage
			if path == "brake" and winding_up:
				_steer(Vector2.ZERO)
			elif path != "still":
				var point := game.player.global_position
				if point.distance_to(ROUTE[corner]) < 27.0:
					corner = posmod(corner + (1 if clockwise else -1), ROUTE.size())
				_steer(ROUTE[corner] - point)
			await physics_frame
			if winding_up and not game.combat_weapon.has_pending_beat():
				slams += 1
				if stats.damage == before:
					misses += 1
			if tick == seconds * ticks or (interval > 0 and tick % (interval * ticks) == 0):
				print("TRIAL,%s,%s,%s,%.2f,%.2f,%d,%.2f,%.2f,%d,%s,%d,%d,%s,%s" % [
					"+".join(ids), "+".join(labels), path, stats.elapsed,
					float(cost) / BoardRules.CENTI_PER_INK, stats.kills, stats.damage, stats.taken,
					stats.defeats, "%.2f" % stats.first_defeat if stats.defeats else "",
					stats.spawned - stats.kills, stats.spawned, str(slams) if hammer else "", str(misses) if hammer else ""])
		_steer(Vector2.ZERO)
	quit()


func _steer(delta: Vector2) -> void:
	# Use ordinary directional input so acceleration, collisions and knockback apply.
	var directions := [-delta.x, delta.x, -delta.y, delta.y]
	for i in ACTIONS.size():
		if directions[i] > 14.0:
			Input.action_press(ACTIONS[i])
		else:
			Input.action_release(ACTIONS[i])


func _lines(form: int, rules: BoardRules) -> Array[BoardStroke]:
	for rule in rules.patterns:
		if rule.form == form:
			return rule.example(rules.grid_size)
	# Keep the closed example skewed so it cannot activate a square shield.
	if form == Form.FALLBACK_WHIP:
		return [BoardStroke.new(1, Vector2i(0, 2), Vector2i(4, 2)),
			BoardStroke.new(2, Vector2i(2, 2), Vector2i(2, 0))]
	if form == Form.FALLBACK_HAMMER:
		return [BoardStroke.new(1, Vector2i(1, 1), Vector2i(3, 1)),
			BoardStroke.new(2, Vector2i(3, 1), Vector2i(3, 3)),
			BoardStroke.new(3, Vector2i(3, 3), Vector2i(0, 3)),
			BoardStroke.new(4, Vector2i(0, 3), Vector2i(1, 1))]
	return []
