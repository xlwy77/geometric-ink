extends SceneTree

const PATTERNS: String = "res://tests/fixtures/workshop/patterns.json"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var rules: BoardRules = _rules()
	var errors: Array[String] = []
	var fixtures: Array = DataLoader.read_json(PATTERNS, errors)
	_check(fixtures.size() >= 14 and errors.is_empty(), "fixed geometry fixtures load")
	for fixture: Dictionary in fixtures:
		_verify_fixture(fixture, rules)
	_verify_board_edges(rules)
	_verify_hammer(rules)
	_verify_component_selection(rules)
	_verify_length_prices(rules)
	_verify_ledger(rules)
	_check(_checks >= 40, "all fixture and ledger branches ran")
	print("INK WORKSHOP %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _rules() -> BoardRules:
	return ContentCatalog.current().workshop_slice().board


func _verify_board_edges(rules: BoardRules) -> void:
	var config := ContentCatalog.current().workshop_slice()
	var ledger := WorkshopLedger.new(rules, config.starter_from, config.starter_to)
	ledger.credit(4000)
	var draft := ledger.begin()
	draft.edit_slot(1)
	for outside: Vector2i in [Vector2i(9, 6), Vector2i(8, 7), Vector2i(-1, 0), Vector2i(0, -1)]:
		_check(not draft.append_line(Vector2i.ZERO, outside).is_empty(), "reject points just outside the board: %s" % outside)
	_check(draft.append_line(Vector2i.ZERO, Vector2i(8, 6)).is_empty()
			and ledger.quote(draft).spent == 4000 and ledger.commit(draft).committed,
			"the full diagonal reaches the last column and row and costs forty ink for ten grid units")
	var lines := ledger.slot_strokes(1)
	var identified := GridPatternRecognizer.recognize(lines, rules)
	var attack := WorkshopAttack.resolve(config, identified, lines)
	_check(attack != null and attack.form == GridPatternRecognizer.Form.LONG_STICK
			and is_equal_approx(attack.endpoints[0].distance_to(attack.endpoints[1]), 300.0)
			and is_equal_approx(attack.reach, WorkshopAttack.GRIP_RADIUS + 300.0 + attack.widths[0] * 0.5),
			"the corner-to-corner staff equips at its full world size with matching sweep reach")


func _verify_hammer(rules: BoardRules) -> void:
	# Same relative coordinates as the tier-2 original, translated to the grid origin.
	var outline: Array = [[0,0,2,0], [0,0,0,1], [0,1,2,1], [2,0,2,1], [1,1,1,3]]
	var hit := _recognize_edges(outline, rules)
	_check(hit.form == GridPatternRecognizer.Form.HAMMER and hit.rule_id == &"pattern.hammer"
		and hit.shape_id == &"shape.hammer" and hit.blueprint_id == &"blueprint.hammer"
		and hit.usable_strokes.size() == 5 and hit.tail_id == 0, "hammer uses the entire original including its handle")
	_check(hit.hammer_handle_length == 2 and hit.hammer_head_area == 2 and hit.hammer_grip == Vector2(1,3)
		and hit.hammer_junction == Vector2(1,1) and hit.hammer_head_center == Vector2(1,0.5), "exact grip, joint, half-grid center and area")
	var split: Array = [[1,2,1,3], [2,1,1,1], [1,0,0,0], [1,1,1,2], [1,0,2,0], [2,1,2,0], [0,1,1,1], [0,0,0,1]]
	var turned: Array = []
	var mirrored: Array = []
	for line: Array in split:
		turned.append([4-line[1], line[0], 4-line[3], line[2]])
		mirrored.append([4-line[0], line[1], 4-line[2], line[3]])
	for drawing: Array in [split, turned, mirrored]:
		hit = _recognize_edges(drawing, rules)
		_check(hit.form == GridPatternRecognizer.Form.HAMMER and hit.hammer_head_area == 2
			and hit.hammer_handle_length == 2 and hit.usable_strokes.size() == 8,
			"rotation, reflection, reorder and splitting preserve hammer geometry")
	var diagonal := _recognize_edges([[0,3,2,1], [2,1,3,2], [3,2,1,4], [1,4,0,3], [1,2,0,0]], rules)
	_check(diagonal.form == GridPatternRecognizer.Form.HAMMER and diagonal.hammer_head_area == 4
		and is_equal_approx(diagonal.hammer_handle_length, sqrt(5.0)) and diagonal.hammer_head_center == Vector2(1.5,2.5),
		"rotated rectangle accepts an oblique outward handle of Euclidean length sqrt(5)")
	var square: Array = [[0,0,2,0], [2,0,2,2], [2,2,0,2], [0,2,0,0]]
	_check(_recognize_edges(square + [[2,1,4,1]], rules).form == GridPatternRecognizer.Form.HAMMER,
		"a square allows a handle on either pair of equal-length sides")
	var head: Array = [[0,0,4,0], [4,0,4,2], [4,2,0,2], [0,2,0,0]]
	_check(_recognize_edges(head, rules).form == GridPatternRecognizer.Form.RECTANGLE, "only a plain rectangle is a directional guard")
	_check(_recognize_edges(head + [[0,2,0,4]], rules).form == GridPatternRecognizer.Form.BANNER,
		"a side extended at the corner makes a banner, never a hammer")
	var rejected := {
		"short handle": [[2,2,2,3]], "off-center": [[1,2,1,4]],
		"through head": [[2,0,2,2]],
		"extra branch": [[2,2,2,4],[1,2,1,4]], "bent handle": [[2,2,2,3],[2,3,3,4]],
	}
	for label: String in rejected:
		_check(_recognize_edges(head + rejected[label], rules).form == GridPatternRecognizer.Form.FALLBACK_HAMMER,
			"%s keeps the closed fallback" % label)
	var short_side: Array = [[0,0,2,0], [2,0,2,3], [2,3,0,3], [0,3,0,0], [1,3,3,4]]
	_check(_recognize_edges(short_side, rules).form == GridPatternRecognizer.Form.FALLBACK_HAMMER,
		"a long outward handle still fails at the midpoint of the rectangle's shorter side")
	_check(_recognize_edges([[0,0,4,0], [4,0,4,3], [4,3,0,3], [0,3,0,0], [2,3,2,1]], rules).form
		== GridPatternRecognizer.Form.FALLBACK_HAMMER, "inward handle ending inside the head is rejected")
	_check(_recognize_edges([[0,0,2,0], [2,0,3,1], [3,1,1,1], [1,1,0,0], [2,1,2,3]], rules).form
		== GridPatternRecognizer.Form.FALLBACK_HAMMER, "skew parallelogram lacks right angles")


func _recognize_edges(edges: Array, rules: BoardRules) -> GridPatternRecognizer.MatchResult:
	var lines: Array[BoardStroke] = []
	for edge: Array in edges:
		lines.append(BoardStroke.new(lines.size() + 1, Vector2i(edge[0], edge[1]), Vector2i(edge[2], edge[3])))
	return GridPatternRecognizer.recognize(lines, rules)


func _verify_fixture(fixture: Dictionary, rules: BoardRules) -> void:
	var points: Array[Vector2i] = []
	for pair: Array in fixture["points"]:
		points.append(Vector2i(int(pair[0]), int(pair[1])))
	var lines: Array[BoardStroke] = []
	for edge: Array in fixture["edges"]:
		lines.append(BoardStroke.new(lines.size() + 1, points[int(edge[0])], points[int(edge[1])]))
	var match_result: GridPatternRecognizer.MatchResult = GridPatternRecognizer.recognize(lines, rules)
	var id: String = fixture["id"]
	_check(GridPatternRecognizer.Shape.keys()[match_result.shape] == fixture["shape"]
		and GridPatternRecognizer.Form.keys()[match_result.form] == fixture["form"] and match_result.rings == int(fixture["rings"]), "%s fixture" % id)
	match id:
		"tip", "wide":
			_check(match_result.rule_id == StringName("pattern.triangle_" + id) and match_result.shape_id == &"shape.triangle"
				and match_result.variant_id == StringName("variant.triangle_" + id)
				and match_result.blueprint_id == StringName("blueprint.triangle_" + id), "%s keeps independent blueprint and shared fusion material" % id)
			var shifted: Array[BoardStroke] = []
			var rotated: Array[BoardStroke] = []
			var mirrored: Array[BoardStroke] = []
			for line: BoardStroke in lines:
				shifted.append(BoardStroke.new(line.id, line.a + Vector2i(6, 5), line.b + Vector2i(6, 5)))
				rotated.append(BoardStroke.new(line.id, Vector2i(4 - line.a.y, line.a.x), Vector2i(4 - line.b.y, line.b.x)))
				mirrored.append(BoardStroke.new(line.id, Vector2i(4 - line.a.x, line.a.y), Vector2i(4 - line.b.x, line.b.y)))
			var bigger: BoardRules = rules.copy()
			bigger.grid_size = Vector2i(11, 9)
			_check(GridPatternRecognizer.recognize(shifted, bigger).form == match_result.form, "%s is unchanged on an expanded, translated grid" % id)
			_check(GridPatternRecognizer.recognize(shifted, rules).form == GridPatternRecognizer.Form.EMPTY, "old board bounds still reject shifted geometry")
			_check(GridPatternRecognizer.recognize(rotated, rules).form == match_result.form, "%s survives exact 90-degree rotation" % id)
			_check(GridPatternRecognizer.recognize(mirrored, rules).form == match_result.form, "%s survives reflection" % id)
			if id == "tip":
				_verify_priority(lines, rules)
		"t_junction":
			lines.reverse()
			var reversed: GridPatternRecognizer.MatchResult = GridPatternRecognizer.recognize(lines, rules)
			_check(reversed.form == match_result.form and reversed.edges == 3 and reversed.junctions == [Vector2i(2, 2)],
				"T splits graph in either draw order, not the two original strokes")
		"cross_no_join":
			_check(match_result.junctions.is_empty() and match_result.usable_strokes == [1], "internal crossing does not join components; oldest line wins tie")
		"tip_with_tail":
			_check(match_result.blueprint_id == &"blueprint.triangle_tip" and match_result.shape_id == &"shape.triangle", "ignored tail preserves winning core identity")
			_check(match_result.tail_id == 4 and match_result.usable_strokes == [1, 2, 3], "one dangling tail doesn't give a triangle extra power")
			lines.append(BoardStroke.new(5, Vector2i(4, 3), Vector2i(4, 4)))
			_check(GridPatternRecognizer.recognize(lines, rules).form == GridPatternRecognizer.Form.FALLBACK_HAMMER, "two tails cannot be pruned")
		"line_split":
			_check(match_result.edges == 1 and match_result.usable_strokes.size() == 2, "collinear merge changes the graph, not the ledger")
		"star":
			_check(match_result.shape_id == &"shape.star" and match_result.rule_id == &"pattern.star",
				"five crossings activate the named star")
			_check(match_result.crossings == 5 and match_result.junctions.is_empty(), "star intersections remain unconnected")
		"bow_tie":
			_check(match_result.crossings == 1, "bow tie is not mistaken for a square")


func _verify_priority(lines: Array[BoardStroke], rules: BoardRules) -> void:
	var conflicted: BoardRules = rules.copy()
	var duplicate_rule: WorkshopPatternRule = WorkshopPatternRule.new()
	duplicate_rule.id = &"pattern.test_alternate"
	duplicate_rule.blueprint_id = &"blueprint.test_alternate"
	for rule: WorkshopPatternRule in conflicted.patterns:
		if rule.form == GridPatternRecognizer.Form.TIP_TRIANGLE:
			duplicate_rule.geometry_rule_id = rule.geometry_rule_id
			duplicate_rule.priority = rule.priority
			duplicate_rule.shape_id = rule.shape_id
			duplicate_rule.variant_id = rule.variant_id
			duplicate_rule.form = rule.form
	conflicted.patterns.append(duplicate_rule)
	_check(GridPatternRecognizer.recognize(lines, conflicted).rule_id.is_empty(),
		"equal-priority rules with distinct identities cannot arbitrarily award a blueprint")
	duplicate_rule.priority += 1
	var winner := GridPatternRecognizer.recognize(lines, conflicted)
	_check(winner.form == GridPatternRecognizer.Form.TIP_TRIANGLE and winner.rule_id == duplicate_rule.id
		and winner.blueprint_id == duplicate_rule.blueprint_id, "one attack profile can be selected by distinct, prioritized rules")
	duplicate_rule.priority -= 1
	duplicate_rule.form = GridPatternRecognizer.Form.WIDE_TRIANGLE
	_check(GridPatternRecognizer.recognize(lines, conflicted).form == GridPatternRecognizer.Form.FALLBACK_HAMMER, "equal priority with different effects falls back")
	duplicate_rule.priority += 1
	_check(GridPatternRecognizer.recognize(lines, conflicted).form == GridPatternRecognizer.Form.WIDE_TRIANGLE, "explicit higher priority resolves a competing rule")


func _verify_component_selection(rules: BoardRules) -> void:
	var lines: Array[BoardStroke] = [
		BoardStroke.new(1, Vector2i(0, 0), Vector2i(1, 0)),
		BoardStroke.new(2, Vector2i(1, 0), Vector2i(2, 0)),
		BoardStroke.new(3, Vector2i(2, 0), Vector2i(4, 0)),
		BoardStroke.new(4, Vector2i(0, 3), Vector2i(2, 3)),
		BoardStroke.new(5, Vector2i(2, 3), Vector2i(2, 4))]
	var result: GridPatternRecognizer.MatchResult = GridPatternRecognizer.recognize(lines, rules)
	_check(result.form == GridPatternRecognizer.Form.BEND and result.usable_strokes == [4, 5],
		"three collinear origins count as one edge, so a separate bend wins")
	lines = [
		BoardStroke.new(4, Vector2i(0, 3), Vector2i(2, 3)),
		BoardStroke.new(5, Vector2i(2, 3), Vector2i(2, 4)),
		BoardStroke.new(6, Vector2i(0, 0), Vector2i(4, 0)),
		BoardStroke.new(7, Vector2i(2, 0), Vector2i(2, 1))]
	result = GridPatternRecognizer.recognize(lines, rules)
	_check(result.edges == 3 and result.usable_strokes == [6, 7] and result.junctions == [Vector2i(2, 0)],
		"a virtual T split counts its three edges and keeps the two original IDs")
	lines = [
		BoardStroke.new(-3, Vector2i(1, 4), Vector2i(2, 4)),
		BoardStroke.new(-1, Vector2i(0, 0), Vector2i(2, 0)),
		BoardStroke.new(-2, Vector2i(0, 4), Vector2i(1, 4))]
	result = GridPatternRecognizer.recognize(lines, rules)
	_check(result.usable_strokes == [-1], "normalized ties keep the earliest trial even with reordered input")
	lines[0].id = 10
	result = GridPatternRecognizer.recognize(lines, rules)
	_check(result.usable_strokes == [10, -2], "a committed stroke is older than trials in a normalized tie")


func _verify_length_prices(rules: BoardRules) -> void:
	_check(rules.structure_cost(Vector2i.ZERO, Vector2i(2, 0)) == 800
		and rules.structure_cost(Vector2i.ZERO, Vector2i(0, 1)) == 400, "horizontal and vertical structure costs follow length")
	_check(rules.structure_cost(Vector2i(2, 2), Vector2i.ZERO) == 1130
		and rules.structure_cost(Vector2i.ZERO, Vector2i(1, 1)) == 565, "a diagonal is rounded once per primitive step")
	_check(rules.structure_cost(Vector2i.ZERO, Vector2i(4, 2)) == 1790
		and rules.structure_cost(Vector2i.ZERO, Vector2i(2, 1)) == 895, "non-45-degree primitives also round before multiplying")
	_check(BoardRules.format_ink(0) == "0" and BoardRules.format_ink(900) == "9"
		and BoardRules.format_ink(1130) == "11.3" and BoardRules.format_ink(5) == "0.05"
		and BoardRules.format_ink(-537) == "-5.37", "ink text is exact and trims unnecessary decimal zeroes")
	for split: bool in [false, true]:
		var ledger: WorkshopLedger = WorkshopLedger.new(rules, Vector2i(0, 4), Vector2i(1, 4))
		ledger.credit(1130)
		var draft: WorkshopDraft = ledger.begin()
		if split:
			draft.append_line(Vector2i.ZERO, Vector2i.ONE)
			draft.append_line(Vector2i.ONE, Vector2i(2, 2))
		else:
			draft.append_line(Vector2i.ZERO, Vector2i(2, 2))
		var quote: WorkshopLedger.Quote = ledger.commit(draft)
		_check(quote.committed and quote.spent == 1130 and ledger.balance == 0 and quote.match_result.usable_strokes == [1],
			"whole or split disjoint lines cost the same even when inactive")
		draft = ledger.begin()
		for line: BoardStroke in draft.strokes():
			if line.id != 1:
				draft.erase(line.id)
		quote = ledger.commit(draft)
		_check(quote.committed and quote.refunded == 678 and ledger.balance == 678,
			"the same structure refunds exactly 60% whether whole or split")


func _verify_ledger(rules: BoardRules) -> void:
	var ledger: WorkshopLedger = WorkshopLedger.new(rules, Vector2i(1, 2), Vector2i(3, 2))
	ledger.credit(900)
	var draft: WorkshopDraft = ledger.begin()
	_check(not ledger.expand_grid(Vector2i(11, 9)), "expansion waits until no draft is pending")
	_check(not draft.append_line(Vector2i(2, 2), Vector2i(4, 2)).is_empty(), "partial collinear overlap costs nothing")
	_check(not draft.append_line(Vector2i(3, 2), Vector2i(1, 2)).is_empty(), "reverse repeated line rejected")
	_check(draft.append_line(Vector2i(3, 2), Vector2i(2, 0)).is_empty(), "append fold")
	_check(draft.append_line(Vector2i(2, 0), Vector2i(1, 2)).is_empty(), "draft triangle")
	_check(not ledger.commit(draft).committed and ledger.purchases == 0 and ledger.strokes().size() == 1 and ledger.balance == 900,
		"over-budget attempt leaves wallet/equipment untouched")
	_check(draft.undo() and ledger.quote(draft).spent == 895 and ledger.quote(draft).refunded == 0, "undo of a trial stroke simply cancels its pending price")
	_check(ledger.commit(draft).committed and ledger.balance == 5 and ledger.purchases == 1, "nine-ink wave reward buys the fold with 0.05 left")
	_check(not ledger.commit(draft).committed, "double submit is rejected")
	var fold: BoardStroke = ledger.strokes()[1]
	_check(fold.id > 1 and fold.paid_black_ink == 895 and ledger.recognize().form == GridPatternRecognizer.Form.BEND,
		"persistent stroke has stable ID, paid cost and real fold")
	_check(ledger.expand_grid(Vector2i(11, 9)) and ledger.strokes()[1].id == fold.id and ledger.strokes()[1].a == fold.a
		and ledger.strokes()[1].paid_black_ink == 895 and ledger.rules().stroke_limit == 12, "growth preserves geometry, IDs, money and independent stroke ceiling")
	_check(not ledger.expand_grid(Vector2i(10, 10)), "expansion cannot shrink the width even when the height grows")
	draft = ledger.begin()
	draft.erase(fold.id)
	_check(ledger.quote(draft).refunded == 537, "historical refund is exactly 5.37")
	draft.append_line(fold.b, fold.a)
	_check(ledger.quote(draft).refunded == 0 and ledger.quote(draft).spent == 0 and draft.strokes()[1].id == fold.id,
		"restoring the same historic stroke does not buy or refund it")
	draft.erase(fold.id)
	draft.erase(1)
	_check(not ledger.commit(draft).committed and ledger.balance == 5, "all erased is not a weapon; no partial refund")
	draft.undo()
	_check(ledger.commit(draft).committed and ledger.balance == 542 and ledger.purchases == 1, "eligible refunds settle once on departure")

	draft = ledger.begin()
	draft.thicken(1)
	_check(ledger.commit(draft).committed and ledger.strokes()[0].thickness == 1 and ledger.balance == 42,
		"thickening still costs five after a structure purchase and survives a wave")
	draft = ledger.begin()
	draft.erase(1)
	draft.append_line(Vector2i(5, 1), Vector2i(5, 3))
	var quote: WorkshopLedger.Quote = ledger.quote(draft)
	_check(quote.refunded == 0 and quote.lost_thickened_strokes == 1 and quote.spent == 800,
		"free starter has no refund; deletion reports forfeited reinforcement and structure pricing remains independent")
	draft.append_line(Vector2i(3, 2), Vector2i(1, 2))
	quote = ledger.quote(draft)
	_check(quote.lost_thickened_strokes == 0 and quote.refunded == 0 and quote.spent == 800 and draft.strokes()[0].thickness == 1,
		"restoring the historical starter cancels the loss and keeps its reinforcement")
	var obsolete: WorkshopDraft = draft
	draft = ledger.begin()
	_check(not ledger.commit(obsolete).committed and ledger.quote(draft).spent == 0, "new draft invalidates previous revision owner")
	ledger.credit(1)
	_check(not ledger.commit(draft).committed, "wallet revision change invalidates stale draft")

	var first: WorkshopLedger = WorkshopLedger.new(rules, Vector2i(1, 2), Vector2i(3, 2))
	var second: WorkshopLedger = WorkshopLedger.new(rules, Vector2i(1, 2), Vector2i(3, 2))
	for ledger_to_buy: WorkshopLedger in [first, second]:
		ledger_to_buy.credit(3000)
		var draft_to_buy: WorkshopDraft = ledger_to_buy.begin()
		var order: Array[Vector2i] = [Vector2i(0, 4), Vector2i(2, 0), Vector2i(3, 2)]
		if ledger_to_buy == second:
			order.reverse()
		draft_to_buy.append_line(order[0], order[1])
		draft_to_buy.append_line(order[1], order[2])
		_check(ledger_to_buy.commit(draft_to_buy).committed, "two different-length strokes bought in either order")
	_check(first.strokes()[1].paid_black_ink == 1790 and second.strokes()[2].paid_black_ink == 1790
		and first.balance == 315 and second.balance == 315, "each origin is priced by geometry regardless of click or endpoint order")
	second.credit(185)
	draft = second.begin()
	var locked: BoardStroke = second.strokes()[2]
	draft.thicken(locked.id)
	_check(second.commit(draft).committed and second.balance == 0, "the same thickening fee still applies after two structure purchases")
	draft = second.begin()
	draft.erase(locked.id)
	draft.append_line(locked.b, locked.a)
	quote = second.quote(draft)
	_check(quote.spent == 0 and quote.refunded == 0 and quote.lost_thickened_strokes == 0
		and draft.strokes()[2].id == locked.id and draft.strokes()[2].paid_black_ink == 1790 and draft.strokes()[2].thickness == 1,
		"restoring a paid reinforced line keeps both kinds of history")
	draft.erase(locked.id)
	draft.append_line(locked.a, Vector2i(1, 2))
	quote = second.commit(draft)
	_check(quote.committed and quote.spent == 895 and quote.refunded == 1074 and quote.lost_thickened_strokes == 1
		and second.balance == 179 and second.strokes()[2].id != locked.id and second.strokes()[2].thickness == 0,
		"redrawing one end settles the old structure refund and the new purchase atomically, without refunding reinforcement")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
