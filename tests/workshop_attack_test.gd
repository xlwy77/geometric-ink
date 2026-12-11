extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var catalog: ContentCatalog = ContentCatalog.current()
	if catalog == null:
		quit(1)
		return
	var config: WorkshopSliceConfig = catalog.workshop_slice()
	config.board.grid_size = Vector2i(16, 16)
	var short: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(2, 0)]))
	var threshold: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(3, 0)]))
	var long: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(4, 0)]))
	var split: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(2, 0), Vector2i(4, 0)]))
	var rotated: WorkshopAttack = _attack(config, _lines([Vector2i(9, 8), Vector2i(9, 4)]))
	var expanded: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(12, 0)]))
	var beyond: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(15, 15)]))
	_check(is_equal_approx(short.reach, WorkshopAttack.GRIP_RADIUS + 60.0 + short.widths[0] * 0.5)
		and is_equal_approx(long.reach, WorkshopAttack.GRIP_RADIUS + 120.0 + long.widths[0] * 0.5),
		"staff reach includes the grip offset, physical length and visible tip radius")
	_check(is_equal_approx(threshold.reach, (short.reach + long.reach) * 0.5)
		and short.form != long.form and short.damage == long.damage and short.cooldown < long.cooldown,
		"the extended name does not switch the continuous staff curve or increase damage")
	_check(split.span == long.span and split.reach == long.reach and rotated.reach == long.reach,
		"a subdivided, translated or exactly rotated stroke preserves span and reach")
	_check(is_equal_approx(expanded.endpoints[0].distance_to(expanded.endpoints[1]), 12.0 * 30.0)
		and is_equal_approx(beyond.endpoints[0].distance_to(beyond.endpoints[1]), Vector2(15, 15).length() * 30.0)
		and beyond.reach > expanded.reach and beyond.cooldown == expanded.cooldown,
		"even large diagonal ink keeps the board scale and grows its contact range while cooldown stays capped")
	_check(short.endpoints[0].distance_to(short.endpoints[-1]) < long.endpoints[0].distance_to(long.endpoints[-1]),
		"the actual handheld ink grows visibly with its size")
	_check(short.endpoints[0].distance_to(short.endpoints[-1]) > 50.0
		and long.endpoints[0].distance_to(long.endpoints[-1]) > 100.0,
		"M2 intentionally renders staves larger than the stick figure")
	for staff: WorkshopAttack in [short, long, split]:
		for i: int in 3:
			var age: float = staff.beats[0].at + staff.sweep_time * (i * 0.5)
			var pose: Transform2D = staff.reference_pose(age)
			var edge: float = 0.0
			for j: int in staff.endpoints.size():
				edge = maxf(edge, (pose * staff.endpoints[j]).length() + staff.widths[j >> 1] * 0.5)
			_check(is_equal_approx(edge, staff.reach), "visible staff edge equals combat reach throughout the swing")
	var inactive_lines: Array[BoardStroke] = _lines([Vector2i(0, 0), Vector2i(2, 0)])
	inactive_lines.append(BoardStroke.new(2, Vector2i(0, 8), Vector2i(15, 8), 0, 2))
	var inactive: WorkshopAttack = _attack(config, inactive_lines)
	_check(inactive.span == short.span and inactive.damage == short.damage and inactive.widths.size() == 1,
		"a disconnected, heavy, much longer stroke affects neither the weapon geometry nor its damage")
	var bend_lines: Array[BoardStroke] = _lines([Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 0)])
	var returning: WorkshopAttack = _attack(config, bend_lines)
	var outer_at_turn := -INF
	for i in returning.flight_ink.size():
		var tip_at_turn := returning.flight_pose(1.0) * returning.flight_ink[i]
		outer_at_turn = maxf(outer_at_turn, tip_at_turn.x + returning.widths[i >> 1] * 0.5)
	_check(returning.mode == WorkshopSliceConfig.Mode.BOOMERANG and returning.beats.size() == 1
		and _continuous_release(returning)
		and is_equal_approx(returning.flight_point(1.0).x + returning.flight_radius, returning.acquisition_reach())
		and is_equal_approx(outer_at_turn, returning.acquisition_reach())
		and returning.flight_point(0.5).y > returning.flight_point(0.0).y,
		"the real folded ink leaves the hand and follows the preview's curved approach and outer boundary")
	var fold: WorkshopAttack = WorkshopAttack.resolve(config, GridPatternRecognizer.recognize(bend_lines, config.board), bend_lines, true)
	_check(fold.beats.size() == 2 and fold.beats[0].at > 0.0 and fold.beats[1].at > fold.beats[0].at
		and absf(fold.beats[0].offset) < fold.beats[0].half_angle
		and absf(fold.beats[1].offset) < fold.beats[1].half_angle, "fold resolves distinct timed beats covering the aim axis")
	_check(not fold.reference_pose(fold.beats[0].at).is_equal_approx(fold.reference_pose(fold.beats[1].at)),
		"fold contacts produce distinct weapon poses")
	var wide_lines: Array[BoardStroke] = _lines([Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 0), Vector2i(1, 2)])
	var wide: WorkshopAttack = _attack(config, wide_lines)
	wide_lines.append(BoardStroke.new(4, Vector2i(2, 0), Vector2i(14, 0)))
	var tailed: WorkshopAttack = _attack(config, wide_lines)
	var tip: WorkshopAttack = _attack(config, _lines([Vector2i(1, 2), Vector2i(3, 2), Vector2i(0, 0), Vector2i(1, 2)]))
	_check(wide.rays.size() == 3 and tip.rays.size() == 1 and tip.reach > wide.reach,
		"sharp triangle and spread triangle resolve distinct counts and ranges")
	_check(wide.span == tailed.span and wide.reach == tailed.reach and wide.endpoints == tailed.endpoints,
		"a permitted ignored tail is not held and does not increase the projectile reach")
	_check(_tip_is_at_origin(wide) and _tip_is_at_origin(tip),
		"the projectile origins lie on the drawn triangle tips at the precise release pose")
	var hammer: WorkshopAttack = _attack(config,
		_lines([Vector2i(1, 1), Vector2i(3, 1), Vector2i(3, 3), Vector2i(1, 3), Vector2i(1, 1)]))
	_check(is_equal_approx(hammer.beats[0].half_angle, PI) and hammer.beats[0].origin.x > 0.0 and _tip_is_at_origin(hammer),
		"the hammer lands at the displayed forward origin and uses a round area")
	for attack: WorkshopAttack in [short, long, returning, tip, wide, hammer]:
		_check(_keeps_head_clear(attack), "ink stays out of the head zone throughout the action: " + attack.title)
	_verify_handled_hammer(config)
	_verify_board_scale(config)
	_verify_world_scale(config)
	_verify_config()
	print("INK WORKSHOP ATTACK %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _tip_is_at_origin(attack: WorkshopAttack) -> bool:
	var beat: WorkshopAttack.Beat = attack.beats[0]
	var pose: Transform2D = attack.reference_pose(beat.at)
	for endpoint: Vector2 in attack.endpoints:
		if (pose * endpoint).is_equal_approx(beat.origin):
			return true
	return false


func _continuous_release(attack: WorkshopAttack) -> bool:
	var held := attack.reference_pose(attack.beats[0].at)
	var takeoff := attack.flight_pose(0.0)
	if attack.endpoints.size() != attack.flight_ink.size():
		return false
	for i in attack.endpoints.size():
		if not (held * attack.endpoints[i]).is_equal_approx(takeoff * attack.flight_ink[i]):
			return false
	return true


func _verify_handled_hammer(config: WorkshopSliceConfig) -> void:
	# Snapshot of the five strokes of the tier-2 锤子 manuscript, in authored order.
	var authored: Array[BoardStroke] = [
		BoardStroke.new(1, Vector2i(4, 3), Vector2i(6, 3)),
		BoardStroke.new(2, Vector2i(4, 3), Vector2i(4, 4)),
		BoardStroke.new(3, Vector2i(4, 4), Vector2i(6, 4)),
		BoardStroke.new(4, Vector2i(6, 3), Vector2i(6, 4)),
		BoardStroke.new(5, Vector2i(5, 4), Vector2i(5, 6)),
	]
	var hammer := _attack(config, authored)
	var longer := _attack(config, _hammer_lines(2, 3))
	var wider := _attack(config, _hammer_lines(4, 2))
	var deeper := _attack(config, _hammer_lines(4, 2, 2))
	var plain := _attack(config, _lines([Vector2i(1, 1), Vector2i(1, 3)]))
	_check(hammer.form == GridPatternRecognizer.Form.HAMMER and hammer.action == WorkshopSliceConfig.Action.HAMMER_SLAM,
		"the named hammer has its own action")
	if hammer.form != GridPatternRecognizer.Form.HAMMER:
		return
	var beat := hammer.beats[0]
	_check(_same_metric(authored, hammer.endpoints, 30.0)
		and hammer.endpoints[9].is_zero_approx() and hammer.endpoints[8].is_equal_approx(hammer.hammer_handle),
		"the tier-2 hammer is held at its authored free end with a rigid 60 by 30 pixel head")
	_check(is_equal_approx(hammer.hammer_handle.length(), plain.endpoints[0].distance_to(plain.endpoints[1]))
		and is_equal_approx(hammer.hammer_handle.length(), 60.0),
		"adding a rectangular head to a two-cell stick preserves the full shaft length")
	_check(is_equal_approx(beat.origin.x, WorkshopAttack.GRIP_RADIUS + 75.0)
		and is_equal_approx(deeper.beats[0].origin.x, WorkshopAttack.GRIP_RADIUS + 90.0)
		and is_equal_approx(deeper.hammer_handle.length(), 60.0),
		"head depth extends beyond the joint at full scale, moving the centroid independently of shaft length")
	_check(longer.beats[0].origin.x > beat.origin.x and is_equal_approx(longer.reach, hammer.reach),
		"extending only the handle moves the landing point without changing the shock radius")
	_check(wider.reach > hammer.reach and wider.beats[0].origin.is_equal_approx(beat.origin),
		"enlarging only the head grows the shock circle without shifting its center")
	var head_center := Vector2.ZERO
	for i: int in 8:
		head_center += hammer.endpoints[i] / 8.0
	var impact_pose := hammer.reference_pose(beat.at)
	var peak_pose := hammer.reference_pose(hammer.hammer_raised_at)
	_check((impact_pose * head_center).is_equal_approx(beat.origin) and (peak_pose * head_center).y < beat.origin.y - 20.0,
		"the visible head travels from the raised pose to the exact center of the damage circle")
	_check(hammer.beats.size() == 1 and hammer.hammer_raised_at < beat.at
		and is_equal_approx(hammer.effort_at(hammer.hammer_raised_at), -1.0) and is_equal_approx(hammer.effort_at(beat.at), 1.0),
		"the only damage beat follows the lift and coincides with full body effort at impact")
	_check(_keeps_head_clear(hammer), "the authored hammer stays clear of the character during its swing")


func _hammer_lines(width: int, handle_length: int, depth: int = 1) -> Array[BoardStroke]:
	var lines := _lines([Vector2i.ZERO, Vector2i(width, 0), Vector2i(width, depth), Vector2i(0, depth), Vector2i.ZERO])
	@warning_ignore("integer_division")
	var junction := Vector2i(width / 2, depth)
	lines.append(BoardStroke.new(5, junction, junction + Vector2i.DOWN * handle_length))
	return lines


func _verify_board_scale(config: WorkshopSliceConfig) -> void:
	# All pairwise distances, including across different strokes, must survive
	# the grip translation and rotation. Segment lengths alone miss warped joints.
	var examples: Array[Array] = [
		_lines([Vector2i(1, 1), Vector2i(2, 3)]),
		_lines([Vector2i(4, 0), Vector2i(0, 4)]),
		_lines([Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 0)]),
		_lines([Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 0), Vector2i(1, 2)]),
		_lines([Vector2i(1, 2), Vector2i(3, 2), Vector2i(0, 0), Vector2i(1, 2)]),
		_lines([Vector2i(0, 0), Vector2i(1, 2), Vector2i(2, 1), Vector2i(3, 3)]),
		_lines([Vector2i(0, 0), Vector2i(4, 0), Vector2i(4, 2), Vector2i(0, 2), Vector2i(0, 0)]),
		_hammer_lines(2, 2),
	]
	for lines in examples:
		var attack := _attack(config, lines)
		_check(_same_metric(lines, attack.endpoints, 30.0), "all held points use 30 pixels per cell: " + attack.title)
		if attack.mode == WorkshopSliceConfig.Mode.BOOMERANG:
			_check(_same_metric(lines, attack.flight_ink, 30.0), "airborne fold keeps every authored distance")
	# Rotate 45 degrees and scale by sqrt(2) on the lattice. Reverse both
	# authored order and stroke direction, then verify the grip and centroid.
	var diagonal: Array[BoardStroke] = []
	for line in _hammer_lines(2, 2):
		var a := line.a
		var b := line.b
		diagonal.push_front(BoardStroke.new(line.id,
			Vector2i(5 + b.x - b.y, b.x + b.y), Vector2i(5 + a.x - a.y, a.x + a.y)))
	var changed := _attack(config, diagonal)
	_check(changed.form == GridPatternRecognizer.Form.HAMMER and _same_metric(diagonal, changed.endpoints, 30.0)
		and is_equal_approx(changed.hammer_handle.length(), sqrt(2.0) * 60.0)
		and is_equal_approx(changed.beats[0].origin.x, WorkshopAttack.GRIP_RADIUS + sqrt(2.0) * 75.0),
		"scaled rotated hammer with reversed strokes preserves handle, head and center of the impact")


func _verify_world_scale(config: WorkshopSliceConfig) -> void:
	var examples: Array[Array] = [
		_lines([Vector2i.ZERO, Vector2i(3, 0), Vector2i(2, 2)]),
		_lines([Vector2i.ZERO, Vector2i(3, 0), Vector2i(2, 2), Vector2i.ZERO]),
		_hammer_lines(2, 2),
	]
	examples[0][0].thickness = 2
	var old_scale := config.board.world_px_per_grid
	for lines in examples:
		var before := _attack(config, lines)
		config.board.world_px_per_grid = old_scale * 2.0
		var larger := _attack(config, lines)
		config.board.world_px_per_grid = old_scale
		_check(_same_metric(lines, larger.endpoints, old_scale * 2.0)
			and is_equal_approx(larger.widths[0], before.widths[0] * 2.0)
			and is_equal_approx(larger.reach, before.reach * 2.0) and is_equal_approx(larger.cooldown, before.cooldown),
			"doubling board scale doubles physical ink and effect distance while keeping cadence: " + before.title)
		if before.mode == WorkshopSliceConfig.Mode.BOOMERANG:
			_check(_same_metric(lines, larger.flight_ink, old_scale * 2.0)
				and is_equal_approx(larger.flight_bend, before.flight_bend * 2.0) and _continuous_release(larger),
				"outbound ink, bend and release follow the same configured cell size")


func _same_metric(lines: Array[BoardStroke], points: PackedVector2Array, pixels_per_grid: float) -> bool:
	var grid := PackedVector2Array()
	for line in lines:
		grid.append(line.a)
		grid.append(line.b)
	if grid.size() != points.size():
		return false
	for i in grid.size():
		for j in i:
			if not is_equal_approx(points[i].distance_to(points[j]), grid[i].distance_to(grid[j]) * pixels_per_grid):
				return false
	return true


func _keeps_head_clear(attack: WorkshopAttack) -> bool:
	# All aim directions are rotations of this reference. Test the smallest
	# distance from any part of the ink to the center of the avatar.
	for i: int in 61:
		var pose: Transform2D = attack.reference_pose(attack.action_duration() * i / 60.0)
		for segment: int in attack.widths.size():
			var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2.ZERO,
				pose * attack.endpoints[segment * 2], pose * attack.endpoints[segment * 2 + 1])
			if nearest.length() - (attack.widths[segment] + WorkshopAttack.PAPER_RIM) * 0.5 < 28.0:
				return false
	return true


func _verify_config() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/workshop/slice.json"))
	var fold: Dictionary = raw["profiles"]["BEND"].duplicate(true)
	var errors: Array[String] = []
	var check: ConfigCheck = ConfigCheck.new("slice.profiles.BEND", errors)
	WorkshopCombatLoader.parse(check, fold, "BEND")
	_check(errors.is_empty(), "the authored fold resolves without configuration errors")
	fold["comparison_sweep"]["offset_deg"] = 56.0
	fold["flight"]["return_speed_px_s"] = 1.0
	fold["motion"]["recovery_s"] = 2.0
	fold["size_curve"]["base_span"] = 0.0
	WorkshopCombatLoader.parse(check, fold, "BEND")
	var messages: String = "\n".join(errors)
	_check("offset_deg" in messages and "motion" in messages and "base_span" in messages and "return_speed_px_s" in messages,
		"config rejects a front gap, overlapping timing, zero base span and a flight slower than the player")
	var hammer: Dictionary = raw["profiles"]["HAMMER"].duplicate(true)
	hammer.motion.downswing_s = hammer.cooldown_s
	hammer.radius_px_per_sqrt_area = 0.0
	errors.clear()
	WorkshopCombatLoader.parse(ConfigCheck.new("slice.profiles.HAMMER", errors), hammer, "HAMMER")
	messages = "\n".join(errors)
	_check("motion" in messages and "radius_px_per_sqrt_area" in messages,
		"hammer configuration requires a positive area coefficient and time for a complete swing")


func _lines(path: Array[Vector2i]) -> Array[BoardStroke]:
	var result: Array[BoardStroke] = []
	for i: int in range(1, path.size()):
		result.append(BoardStroke.new(i, path[i - 1], path[i]))
	return result


func _attack(config: WorkshopSliceConfig, lines: Array[BoardStroke]) -> WorkshopAttack:
	return WorkshopAttack.resolve(config, GridPatternRecognizer.recognize(lines, config.board), lines)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
