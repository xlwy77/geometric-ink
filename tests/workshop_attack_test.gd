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
	var capped: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(12, 0)]))
	var beyond: WorkshopAttack = _attack(config, _lines([Vector2i(0, 0), Vector2i(15, 15)]))
	_check(is_equal_approx(short.reach, 92.0) and is_equal_approx(long.reach, 144.0),
		"two- and four-grid staff use the authored reach calibration")
	_check(is_equal_approx(threshold.reach, (short.reach + long.reach) * 0.5)
		and short.form != long.form and short.damage == long.damage and short.cooldown < long.cooldown,
		"the extended name does not switch the continuous staff curve or increase damage")
	_check(split.span == long.span and split.reach == long.reach and rotated.reach == long.reach,
		"a subdivided, translated or exactly rotated stroke preserves span and reach")
	_check(capped.reach == beyond.reach and capped.cooldown == beyond.cooldown and beyond.span > capped.span,
		"a larger supported board does not bypass either combat cap")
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
	_check(returning.mode == WorkshopSliceConfig.Mode.BOOMERANG and returning.beats.size() == 1
		and returning.flight_point(0.0).is_equal_approx(returning.reference_pose(returning.beats[0].at).origin)
		and is_equal_approx(returning.flight_point(1.0).x + returning.flight_radius, returning.acquisition_reach())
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
	fold["size_curve"]["max_reach_px"] = 1.0
	WorkshopCombatLoader.parse(check, fold, "BEND")
	var messages: String = "\n".join(errors)
	_check("offset_deg" in messages and "motion" in messages and "max_reach_px" in messages and "return_speed_px_s" in messages,
		"config rejects a front gap, overlapping timing, inverted range bounds and a flight slower than the player")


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
