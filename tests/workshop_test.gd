extends SceneTree

const PATTERNS: String = "res://tests/fixtures/workshop/patterns.json"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rules: BoardRules = _rules()
	var errors: Array[String] = []
	var fixtures: Array = DataLoader.read_json(PATTERNS, errors)
	_check(fixtures.size() >= 14 and errors.is_empty(), "fixed geometry fixtures load")
	for fixture: Dictionary in fixtures:
		_verify_fixture(fixture, rules)
	_verify_ledger(rules)
	_check(_checks >= 40, "all fixture and ledger branches ran")
	print("INK WORKSHOP %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _rules() -> BoardRules:
	return ContentCatalog.current().workshop_slice().board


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
			var shifted: Array[BoardStroke] = []
			var rotated: Array[BoardStroke] = []
			var mirrored: Array[BoardStroke] = []
			for line: BoardStroke in lines:
				shifted.append(BoardStroke.new(line.id, line.a + Vector2i(3, 5), line.b + Vector2i(3, 5)))
				rotated.append(BoardStroke.new(line.id, Vector2i(4 - line.a.y, line.a.x), Vector2i(4 - line.b.y, line.b.x)))
				mirrored.append(BoardStroke.new(line.id, Vector2i(4 - line.a.x, line.a.y), Vector2i(4 - line.b.x, line.b.y)))
			var bigger: BoardRules = rules.copy()
			bigger.grid_size = Vector2i(10, 11)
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
			_check(match_result.tail_id == 4 and match_result.usable_strokes == [1, 2, 3], "one dangling tail doesn't give a triangle extra power")
			lines.append(BoardStroke.new(5, Vector2i(4, 3), Vector2i(4, 4)))
			_check(GridPatternRecognizer.recognize(lines, rules).form == GridPatternRecognizer.Form.FALLBACK_HAMMER, "two tails cannot be pruned")
		"line_split":
			_check(match_result.edges == 1 and match_result.usable_strokes.size() == 2, "collinear merge changes the graph, not the ledger")
		"star":
			_check(match_result.crossings == 5 and match_result.junctions.is_empty(), "star intersections remain unconnected")
		"bow_tie":
			_check(match_result.crossings == 1, "bow tie is not mistaken for a square")


func _verify_priority(lines: Array[BoardStroke], rules: BoardRules) -> void:
	var conflicted: BoardRules = rules.copy()
	var duplicate_rule: WorkshopPatternRule = WorkshopPatternRule.new()
	for rule: WorkshopPatternRule in conflicted.patterns:
		if rule.form == GridPatternRecognizer.Form.TIP_TRIANGLE:
			duplicate_rule.geometry_rule_id = rule.geometry_rule_id
			duplicate_rule.priority = rule.priority
	duplicate_rule.form = GridPatternRecognizer.Form.WIDE_TRIANGLE
	conflicted.patterns.append(duplicate_rule)
	_check(GridPatternRecognizer.recognize(lines, conflicted).form == GridPatternRecognizer.Form.FALLBACK_HAMMER, "equal priority with different effects falls back")
	duplicate_rule.priority += 1
	_check(GridPatternRecognizer.recognize(lines, conflicted).form == GridPatternRecognizer.Form.WIDE_TRIANGLE, "explicit higher priority resolves a competing rule")


func _verify_ledger(rules: BoardRules) -> void:
	var ledger: WorkshopLedger = WorkshopLedger.new(rules, Vector2i(1, 2), Vector2i(3, 2))
	ledger.credit(9)
	var draft: WorkshopDraft = ledger.begin()
	_check(not ledger.expand_grid(Vector2i(6, 6)), "expansion waits until no draft is pending")
	_check(not draft.append_line(Vector2i(2, 2), Vector2i(4, 2)).is_empty(), "partial collinear overlap costs nothing")
	_check(not draft.append_line(Vector2i(3, 2), Vector2i(1, 2)).is_empty(), "reverse repeated line rejected")
	_check(draft.append_line(Vector2i(3, 2), Vector2i(3, 4)).is_empty(), "append fold")
	_check(draft.append_line(Vector2i(3, 4), Vector2i(1, 2)).is_empty(), "draft triangle")
	_check(not ledger.commit(draft).committed and ledger.purchases == 0 and ledger.strokes().size() == 1 and ledger.balance == 9,
		"over-budget attempt leaves wallet/equipment untouched")
	_check(draft.undo() and ledger.quote(draft).spent == 8 and ledger.quote(draft).refunded == 0, "undo of a trial stroke has no refund or price inflation")
	_check(ledger.commit(draft).committed and ledger.balance == 1 and ledger.purchases == 1, "fold commits once")
	_check(not ledger.commit(draft).committed, "double submit is rejected")
	var fold: BoardStroke = ledger.strokes()[1]
	_check(fold.id > 1 and fold.paid_black_ink == 8 and ledger.recognize().form == GridPatternRecognizer.Form.BEND,
		"persistent stroke has stable ID, paid cost and real fold")
	_check(ledger.expand_grid(Vector2i(8, 7)) and ledger.strokes()[1].id == fold.id and ledger.strokes()[1].a == fold.a
		and ledger.strokes()[1].paid_black_ink == 8 and ledger.rules().stroke_limit == 12, "growth preserves geometry, IDs, money and independent stroke ceiling")
	_check(not ledger.expand_grid(Vector2i(7, 8)), "expansion cannot shrink either axis")
	draft = ledger.begin()
	draft.erase(fold.id)
	_check(ledger.quote(draft).refunded == 4, "floor is applied per historical stroke")
	draft.append_line(fold.b, fold.a)
	_check(ledger.quote(draft).refunded == 0 and ledger.quote(draft).spent == 0 and draft.strokes()[1].id == fold.id,
		"restoring the same historic stroke does not buy or refund it")
	draft.erase(fold.id)
	draft.erase(1)
	_check(not ledger.commit(draft).committed and ledger.balance == 1, "all erased is not a weapon; no partial refund")
	draft.undo()
	_check(ledger.commit(draft).committed and ledger.balance == 5 and ledger.purchases == 1, "paid stroke refunds four and erase doesn't reduce next price")

	ledger.credit(99)
	draft = ledger.begin()
	draft.thicken(1)
	_check(ledger.commit(draft).committed and ledger.strokes()[0].thickness == 1 and ledger.balance == 94,
		"thickening costs the next price and survives a wave")
	draft = ledger.begin()
	draft.erase(1)
	draft.append_line(Vector2i(5, 1), Vector2i(5, 3))
	_check(ledger.quote(draft).refunded == 0, "free starter and its nonrefundable reinforcement do not award ink")
	var obsolete: WorkshopDraft = draft
	draft = ledger.begin()
	_check(not ledger.commit(obsolete).committed and ledger.quote(draft).spent == 0, "new draft invalidates previous revision owner")
	ledger.credit(1)
	_check(not ledger.commit(draft).committed, "wallet revision change invalidates stale draft")

	var first: WorkshopLedger = WorkshopLedger.new(rules, Vector2i(1, 2), Vector2i(3, 2))
	var second: WorkshopLedger = WorkshopLedger.new(rules, Vector2i(1, 2), Vector2i(3, 2))
	for ledger_to_buy: WorkshopLedger in [first, second]:
		ledger_to_buy.credit(30)
		var draft_to_buy: WorkshopDraft = ledger_to_buy.begin()
		var order: Array[Vector2i] = [Vector2i(1, 2), Vector2i(3, 2)]
		if ledger_to_buy == second:
			order.reverse()
		for start: Vector2i in order:
			draft_to_buy.append_line(start, Vector2i(2, 0))
		_check(ledger_to_buy.commit(draft_to_buy).committed, "two strokes bought in either order")
	_check(first.strokes()[1].paid_black_ink == second.strokes()[2].paid_black_ink and first.balance == second.balance,
		"same geometry is priced in stable order, not click order")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
