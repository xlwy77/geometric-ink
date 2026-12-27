extends SceneTree
## Exercise the actual board limits, including strokes ending at an interior
## crossing. This suite uses only runtime data so it can run against an export.
const Form = WorkshopForms.Form
const Join = preload("res://scripts/progression/workshop/workshop_join.gd")
var config: WorkshopSliceConfig
var board: BoardRules
var checks := 0
var failures := 0
var placements := 0
var splits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	config = ContentCatalog.current().workshop_slice()
	board = config.board
	for rule in board.patterns:
		_variants(rule)
	_star_joints()
	_check(board.patterns.size() >= 56, "the full workshop catalog is present")
	print("FORMS patterns=%d placements=%d split_strokes=%d" % [board.patterns.size(), placements, splits])
	print("INK FORM VARIANTS %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _variants(rule: WorkshopPatternRule) -> void:
	var source := rule.example(board.grid_size)
	var base := WorkshopAttack.resolve(config, GridPatternRecognizer.recognize(source, board), source)
	var standard := 0
	for orientation in 8:
		for factor in range(1, 5):
			var lines := _redraw(source, orientation, factor)
			var box := lines[0].bounds()
			for edge in lines:
				box = box.merge(edge.bounds())
			# The curve can extend past its endpoints. Move the entire ink box
			# to opposite corners, not just the first and last grid points.
			box = box.grow(-0.0001)
			var first := -Vector2i(box.position.floor())
			var last := board.grid_size - Vector2i.ONE - Vector2i(box.end.ceil())
			if first.x > last.x or first.y > last.y:
				continue
			var expected := rule.form
			if expected == Form.STICK and lines[0].a.distance_to(lines[0].b) >= board.long_stick_length:
				expected = Form.LONG_STICK
			var price := _price(lines)
			for offset: Vector2i in [first, last]:
				var placed := Join.transform(lines, offset, 0)
				var hit := GridPatternRecognizer.recognize(placed, board)
				var attack := WorkshopAttack.resolve(config, hit, placed)
				var label := "%s orientation %d scale %d shift %s" % [rule.id, orientation, factor, offset]
				placements += 1
				_check(hit.form == expected and not hit.ambiguous and hit.shape_id == rule.shape_id
					and hit.blueprint_id == rule.blueprint_id and hit.usable_strokes.size() == placed.size()
					and _price(placed) == price and attack != null
					and (factor != 1 or _equivalent(attack, base)), label + " changed its binding, price or attack")
				if factor == 1:
					standard += 1
				if attack != null and offset == first and placed.size() < board.stroke_limit:
					_split(placed, hit, attack, price, label)
	_check(standard == 16, "%s fits in both corners in all eight orientations" % rule.id)


func _redraw(source: Array[BoardStroke], orientation: int, factor: int) -> Array[BoardStroke]:
	var lines: Array[BoardStroke] = []
	for i in source.size():
		# Reverse stroke age as well as the drawing direction. A circle's
		# first point has to remain its center.
		var edge := source[-1 - i]
		var a := _orient(edge.a, orientation) * factor
		var b := _orient(edge.b, orientation) * factor
		if edge.kind == BoardStroke.Kind.CIRCLE:
			var radial := b - a
			b = a + Vector2i(-radial.y, radial.x)
		else:
			var old := a
			a = b
			b = old
		lines.append(BoardStroke.new(-1 - i, a, b, 0, 0, edge.kind, _orient(edge.via, orientation) * factor))
	return lines


func _orient(point: Vector2i, orientation: int) -> Vector2i:
	var p := Vector2i(point.y, point.x) if orientation & 1 else point
	return Vector2i(-p.x if orientation & 2 else p.x, -p.y if orientation & 4 else p.y)


func _price(lines: Array[BoardStroke]) -> int:
	var total := 0
	for edge in lines:
		total += board.stroke_cost(edge)
	return total


func _equivalent(a: WorkshopAttack, b: WorkshopAttack) -> bool:
	return a != null and b != null and a.form == b.form and is_equal_approx(a.reach, b.reach) \
		and is_equal_approx(a.span, b.span) and is_equal_approx(a.effect_radius, b.effect_radius) \
		and is_equal_approx(a.star_radius, b.star_radius) and is_equal_approx(a.cooldown, b.cooldown)


func _split(lines: Array[BoardStroke], original: GridPatternRecognizer.MatchResult,
		attack: WorkshopAttack, price: int, label: String) -> void:
	for i in lines.size():
		var edge := lines[i]
		if edge.kind != BoardStroke.Kind.LINE:
			continue
		var delta := edge.b - edge.a
		var steps := BoardRules._gcd(absi(delta.x), absi(delta.y))
		for j in range(1, steps):
			@warning_ignore("integer_division")
			var mid := edge.a + delta * j / steps
			var pieces := lines.duplicate()
			pieces[i] = BoardStroke.new(edge.id, mid, edge.a)
			pieces.append(BoardStroke.new(-1 - lines.size(), edge.b, mid))
			pieces.reverse()
			var hit := GridPatternRecognizer.recognize(pieces, board)
			splits += 1
			_check(hit.rule_id == original.rule_id and hit.usable_strokes.size() == pieces.size()
				and _price(pieces) == price and _equivalent(WorkshopAttack.resolve(config, hit, pieces), attack),
				"%s split stroke %d at %s gave %s" % [label, i, mid, Form.keys()[hit.form]])


func _star_joints() -> void:
	# Both sides stop at (1,2) and (3,2). The final crossbar is assembled
	# separately and the pieces must still be a valid workshop fusion.
	var tips: Array[BoardStroke] = []
	var bar: Array[BoardStroke] = []
	var points := [Vector2i(0,2), Vector2i(4,4), Vector2i(3,2), Vector2i(2,0),
		Vector2i(1,2), Vector2i(0,4), Vector2i(4,2)]
	for i in points.size() - 1:
		tips.append(BoardStroke.new(i + 1, points[i], points[i + 1]))
	bar.append(BoardStroke.new(7, Vector2i(0,2), Vector2i(1,2)))
	bar.append(BoardStroke.new(8, Vector2i(1,2), Vector2i(3,2)))
	bar.append(BoardStroke.new(9, Vector2i(3,2), Vector2i(4,2)))
	var hit := GridPatternRecognizer.recognize(tips + bar, board)
	_check(Join.error(tips, bar, board).is_empty() and hit.form == Form.STAR
		and hit.usable_strokes.size() == 9 and hit.blueprint_id == &"blueprint.star",
		"a star can be joined at two grid crossings with nine paid segments")
	_check(GridPatternRecognizer.recognize(tips, board).form != Form.STAR, "a missing diagonal cannot form the star")
	bar[0] = BoardStroke.new(7, Vector2i(0,2), Vector2i(3,2))
	_check(GridPatternRecognizer.recognize(tips + bar, board).form == Form.EMPTY
		and not Join.error(tips, bar, board).is_empty(), "overlap remains invalid even if the final silhouette is a star")
