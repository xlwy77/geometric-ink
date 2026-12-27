extends SceneTree
## Use an isolated book and the regular ledger. Every restored stroke must
## retain its real ID, payment and thickness, even on a reflected drawing.

const Book = preload("res://scripts/blueprints/blueprint_book.gd")
const Planner = preload("res://scripts/blueprints/blueprint_planner.gd")
var checks := 0
var failures := 0
var path := "user://economy-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var board := ContentCatalog.current().workshop_slice().board
	_corrupt_book(board)
	_restoration(board)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	print("INK ECONOMY INTEGRITY %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _write(data: Dictionary) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	var content := JSON.stringify(data)
	file.store_string(content)
	file.close()
	return content


func _corrupt_book(board: BoardRules) -> void:
	for version in ["1", true, [], {}, null, 1.5, 2]:
		var corrupt := _write({"version": version, "discovered": ["blueprint.fish"]})
		var book := Book.new(board, path)
		var events: Array[StringName] = []
		book.discovered.connect(func(id: StringName): events.append(id))
		_check(not book.issue.is_empty() and not book.knows(&"blueprint.fish"),
				"malformed version shows a retry reason: %s" % [version])
		book.record(&"blueprint.star")
		_check(not book.issue.is_empty() and not book.knows(&"blueprint.star") and events.is_empty()
				and FileAccess.get_file_as_string(path) == corrupt, "bad version leaves the original intact")
		_write({"version": 1, "discovered": ["blueprint.fish"]})
		_check(book.retry() and book.issue.is_empty() and events == [&"blueprint.star"],
				"successful retry reports the pending discovery once")
		var restored := Book.new(board, path)
		_check(restored.knows(&"blueprint.fish") and restored.knows(&"blueprint.star"),
				"repair retains both historical and pending discoveries across restarts")
	var partial := _write({"version": 1, "discovered": ["blueprint.fish", {}]})
	var bad := Book.new(board, path)
	_check(not bad.issue.is_empty() and not bad.knows(&"blueprint.fish")
			and FileAccess.get_file_as_string(path) == partial, "a damaged list cannot partially unlock")
	DirAccess.remove_absolute(path)


func _restoration(board: BoardRules) -> void:
	var book := Book.new(board, path)
	for rule in board.patterns:
		book.record(rule.blueprint_id)
		var ledger := WorkshopLedger.new(board, Vector2i(3, 3), Vector2i(5, 3))
		ledger.credit(20000)
		var draft := ledger.begin()
		draft.edit_slot(1)
		var expected := board.thicken_price_centi
		for line in rule.example(board.grid_size):
			var reflected := BoardStroke.new(0, _flip(line.a, board), _flip(line.b, board),
					0, 0, line.kind, _flip(line.via, board))
			expected += board.stroke_cost(reflected)
			_check(draft.append_stroke(reflected).is_empty(), "draw reflected " + rule.id)
		var description := "reflected " + rule.id
		_check(draft.thicken(draft.strokes()[0].id).is_empty() and draft.recognized_slot(1).rule_id == rule.id,
				"reinforce the first stroke of " + description)
		var paid := ledger.commit(draft)
		_check(paid.committed and paid.spent == expected and paid.refunded == 0, "buy " + description)
		var remaining := ledger.balance
		draft = ledger.begin()
		draft.edit_slot(1)
		var complete := Planner.plan(book, rule.blueprint_id, ledger, draft, rule.id)
		_check(not complete.replacing and complete.added.is_empty() and complete.issue.is_empty()
				and complete.quote.balance_after == remaining, "already drawn " + description)
		for old in ledger.slot_strokes(1):
			_check(draft.erase(old.id) and ledger.quote(draft).refunded == board.refund(old.paid_black_ink),
					"removing one stroke only refunds its actual structural price")
			var plan := Planner.plan(book, rule.blueprint_id, ledger, draft, rule.id)
			_check(not plan.replacing and plan.check(ledger, draft, false).is_empty()
					and plan.added.size() == 1 and plan.added[0].same_path(old)
					and plan.quote.spent == 0 and plan.quote.refunded == 0, "restore the erased stroke of " + description)
			if failures > 0:
				return
			var applied := draft.draw_batch(plan.added, false)
			var quote := ledger.quote(draft)
			var kept := draft.strokes().any(func(line: BoardStroke):
				return line.id == old.id and line.same_path(old) and line.thickness == old.thickness \
						and line.paid_black_ink == old.paid_black_ink)
			_check(applied.is_empty() and kept and quote.balance_after == remaining and quote.match_result.rule_id == rule.id,
					"same identity and settlement after applying " + description)
			_check(draft.undo() and draft.undo() and not plan.check(ledger, draft, true).is_empty(),
					"undo restores the purchase and invalidates the old preview")
		_check(ledger.commit(draft).committed and not ledger.commit(draft).committed
				and ledger.balance == remaining, "no repeated billing after restore and undo")


func _flip(point: Vector2i, board: BoardRules) -> Vector2i:
	return Vector2i(board.grid_size.x - 1 - point.x, point.y)
