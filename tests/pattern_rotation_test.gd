extends SceneTree

const Form = GridPatternRecognizer.Form
const CENTER := Vector2i(4, 3)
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
	if not ContentBootstrap.start(self):
		return
	var config := ContentCatalog.current().workshop_slice()
	for rule in config.board.patterns:
		_rotations(config, rule.form, rule.example(config.board.grid_size))
	_rotations(config, Form.FALLBACK_WHIP, [
		BoardStroke.new(1, Vector2i(2, 3), Vector2i(6, 3)),
		BoardStroke.new(2, Vector2i(4, 1), Vector2i(4, 3))])
	_rotations(config, Form.FALLBACK_HAMMER, _loop([
		Vector2i(3, 2), Vector2i(5, 2), Vector2i(5, 4), Vector2i(2, 4)]))
	_fish(config)
	_eyes(config)
	print("INK PATTERN ROTATION %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _fish(config: WorkshopSliceConfig) -> void:
	# Screenshot in reserve slot 2, plus either or both diagonals split at the joint.
	for split in 4:
		var points: Array[Vector2i] = [Vector2i(3, 1), Vector2i(5, 1)]
		if split & 1:
			points.append(Vector2i(4, 2))
		points.append_array([Vector2i(3, 3), Vector2i(4, 4), Vector2i(5, 3)])
		if split & 2:
			points.append(Vector2i(4, 2))
		var lines := _loop(points)
		var cost := 0
		for line in lines:
			cost += config.board.stroke_cost(line)
		_check(cost == 4190, "vertical fish costs 41.9 ink")
		var fish := GridPatternRecognizer.recognize(lines, config.board)
		_check(fish.form == Form.FISH and fish.sketch.tip == Vector2(4, 4) and fish.sketch.grip == Vector2(4, 1),
			"vertical fish points from its tail down to its mouth")
		_rotations(config, Form.FISH, lines)
	var slanted := _loop([Vector2i(3, 1), Vector2i(5, 0), Vector2i(3, 3), Vector2i(4, 4), Vector2i(5, 3)])
	for i in 4:
		_check(GridPatternRecognizer.recognize(slanted, config.board).form != Form.FISH,
			"a skewed tail must be rejected at %d degrees" % (90 * i))
		slanted = _rotate(slanted, CENTER)


func _eyes(config: WorkshopSliceConfig) -> void:
	# A symmetric diamond would hide an assumption about the pupil's axis.
	var eye := _loop([Vector2i(0, 2), Vector2i(3, 0), Vector2i(6, 2), Vector2i(3, 5)])
	eye.append(BoardStroke.new(5, Vector2i(3, 2), Vector2i(4, 2), 0, 0, BoardStroke.Kind.CIRCLE))
	var pivot := Vector2i(3, 3)
	_rotations(config, Form.EYE, eye, pivot)
	var uneven := _loop([Vector2i(0, 2), Vector2i(2, 0), Vector2i(5, 2), Vector2i(2, 5)])
	uneven.append(BoardStroke.new(5, Vector2i(2, 2), Vector2i(3, 2), 0, 0, BoardStroke.Kind.CIRCLE))
	for i in 4:
		_check(GridPatternRecognizer.recognize(uneven, config.board).form != Form.EYE,
			"an eye asymmetric on both axes must be rejected at %d degrees" % (90 * i))
		uneven = _rotate(uneven, pivot)


func _loop(points: Array[Vector2i]) -> Array[BoardStroke]:
	var lines: Array[BoardStroke] = []
	for i in points.size():
		lines.append(BoardStroke.new(i + 1, points[i - 1], points[i]))
	return lines


func _turn(p: Vector2i, pivot: Vector2i) -> Vector2i:
	return pivot + Vector2i(pivot.y - p.y, p.x - pivot.x)


func _rotate(lines: Array[BoardStroke], pivot: Vector2i) -> Array[BoardStroke]:
	var rotated: Array[BoardStroke] = []
	for part in lines:
		rotated.append(BoardStroke.new(part.id, _turn(part.a, pivot), _turn(part.b, pivot),
			part.paid_black_ink, part.thickness, part.kind, _turn(part.via, pivot)))
	return rotated


func _unchanged(lines: Array[BoardStroke], saved: Array[BoardStroke], rules: BoardRules) -> bool:
	if lines.size() != saved.size():
		return false
	for i in lines.size():
		var a := lines[i]
		var b := saved[i]
		if a.id != b.id or a.kind != b.kind or a.a != b.a or a.b != b.b or a.via != b.via \
				or a.thickness != b.thickness or a.paid_black_ink != b.paid_black_ink \
				or rules.stroke_cost(a) != b.paid_black_ink:
			return false
	return true


func _rotations(config: WorkshopSliceConfig, form: int, lines: Array[BoardStroke], pivot := CENTER) -> void:
	for line in lines:
		line.paid_black_ink = config.board.stroke_cost(line)
	lines[0].thickness = 1
	var original := GridPatternRecognizer.recognize(BoardStroke.copies(lines), config.board)
	var ref := WorkshopAttack.resolve(config, original, BoardStroke.copies(lines))
	for i in 4:
		var label := "%s (%d strokes) rotated %d degrees" % [Form.keys()[form], lines.size(), 90 * i]
		var saved := BoardStroke.copies(lines)
		var result := GridPatternRecognizer.recognize(lines, config.board)
		_check(result.form == form, label + " became " + Form.keys()[result.form])
		if result.form == form and original.form == form:
			_check(result.rule_id == original.rule_id and result.shape_id == original.shape_id
				and result.blueprint_id == original.blueprint_id and result.variant_id == original.variant_id
				and result.usable_strokes == original.usable_strokes and result.thickness == 1,
				label + " binding and usable ink")
			if form == Form.FISH:
				var mouth := Vector2i(original.sketch.tip)
				var tail := Vector2i(original.sketch.grip)
				for turn in i:
					mouth = _turn(mouth, pivot)
					tail = _turn(tail, pivot)
				_check(result.sketch.tip == Vector2(mouth) and result.sketch.grip == Vector2(tail),
					label + " fish mouth and tail stay in board coordinates")
			var attack := WorkshopAttack.resolve(config, result, lines)
			_check(is_equal_approx(attack.reach, ref.reach) and is_equal_approx(attack.span, ref.span)
				and is_equal_approx(attack.effect_radius, ref.effect_radius)
				and is_equal_approx(attack.flight_radius, ref.flight_radius), label + " attack dimensions")
			_check(attack.mode == ref.mode and attack.action == ref.action and attack.rays == ref.rays
				and is_equal_approx(attack.damage, ref.damage) and is_equal_approx(attack.cooldown, ref.cooldown),
				label + " attack profile")
			_check(attack.beats[0].origin.distance_to(ref.beats[0].origin) < 0.005,
				label + " origin %s (was %s)" % [attack.beats[0].origin, ref.beats[0].origin])
		_check(_unchanged(lines, saved, config.board), label + " preserves the drawing and ink price")
		lines = _rotate(lines, pivot)
