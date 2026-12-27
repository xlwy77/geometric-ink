extends RefCounted
## Find a supported placement without charging a second time for any part
## of an existing line. The workshop remains the only authority on prices.

const Book = preload("res://scripts/blueprints/blueprint_book.gd")
const Join = preload("res://scripts/progression/workshop/workshop_join.gd")


class Plan:
	var preview: WorkshopDraft
	var quote: WorkshopLedger.Quote
	var added: Array[BoardStroke] = []
	var replacing := false
	var issue := ""
	var label := ""

	func check(ledger: WorkshopLedger, draft: WorkshopDraft, confirmed: bool) -> String:
		if not issue.is_empty():
			return issue
		if preview == null or not preview.is_preview_of(draft):
			return "画板已变化。请重新选择图纸。"
		if replacing and not confirmed:
			return "与当前图形冲突。请另选空栏，或确认替换。"
		if added.is_empty():
			return "这栏已经画好了。"
		return ledger.preview_quote(draft, preview).error


static func plan(book: Book, id: StringName, ledger: WorkshopLedger, draft: WorkshopDraft,
		pattern_id: StringName = &"") -> Plan:
	var result := Plan.new()
	if not book.knows(id):
		result.issue = "尚未在实战中发现此图纸。"
		return result
	if not book.rules.has(id) or draft.is_house(draft.editing_slot):
		result.issue = "造物仅可通过配方制成，无法用画笔替换。"
		return result
	if draft.editing_slot < 0:
		result.issue = "请先点击一个要使用的栏位。"
		return result
	var rule := book.rules[id] if pattern_id.is_empty() else book.templates.get(pattern_id) as WorkshopPatternRule
	if rule == null or rule.blueprint_id != id:
		result.issue = "该范本不属于此图纸。"
		return result
	var board := ledger.rules()
	var example := rule.example(board.grid_size)
	var current := draft.strokes()
	var history := draft.editing_originals()
	var erased := history.duplicate()
	for line in current:
		if line.id > 0:
			var index := erased.find_custom(func(old: BoardStroke): return old.id == line.id)
			if index >= 0:
				erased.remove_at(index)
	_search(result, example, current, erased, board, ledger, draft, rule)
	if result.preview == null and not current.is_empty():
		result.replacing = true
		_search(result, example, [], history, board, ledger, draft, rule)
	if result.preview == null:
		result.issue = "无法按当前格点、笔数或识别规则复现。"
		return result
	if result.replacing:
		result.label = "有冲突"
	elif result.added.is_empty():
		result.label = "已画好"
	elif current.is_empty():
		result.label = "可新画"
	else:
		result.label = "可补齐"
	if not result.quote.error.is_empty():
		result.issue = result.quote.error
		if result.quote.balance_after < 0:
			result.label = "有冲突 · 墨不足" if result.replacing else "墨不足"
	return result


static func _search(best: Plan, example: Array[BoardStroke], current: Array[BoardStroke],
		history: Array[BoardStroke], board: BoardRules, ledger: WorkshopLedger,
		draft: WorkshopDraft, rule: WorkshopPatternRule) -> void:
	var ordinary_quoted := false
	# A reflected template can already be paid for. Try the original rotations
	# first, then the reflected rotations, checking every result with the same
	# rule as the hand-drawn version before suggesting a replacement.
	for pose in 8:
		if pose == 4:
			example = BoardStroke.copies(example)
			for line in example:
				line.a.x = -line.a.x
				line.b.x = -line.b.x
				line.via.x = -line.via.x
		var rotated := Join.transform(example, Vector2i.ZERO, pose % 4)
		var offsets := _offsets(rotated, current, history, board.grid_size)
		for offset in offsets:
			if ordinary_quoted and not offsets[offset]:
				continue
			var template := Join.transform(rotated, offset, 0)
			var missing: Array[BoardStroke] = []
			if not _subtract(template, current, missing):
				continue
			if missing.size() + current.size() > board.stroke_limit:
				continue
			var trial := draft.fork_for_preview()
			if best.replacing:
				for line in trial.strokes():
					trial.erase(line.id)
			if not _draw(trial, missing):
				continue
			var quote := ledger.preview_quote(draft, trial)
			if quote.match_result == null or quote.match_result.rule_id != rule.id:
				continue
			if not offsets[offset]:
				ordinary_quoted = true
			# Highest final balance wins, then the first stable rotation and offset.
			if best.preview == null or quote.balance_after > best.quote.balance_after:
				best.preview = trial
				best.quote = quote
				best.added = missing
			# Without historical ink every placement adds exactly the same
			# lattice segments and curves, and hence has the same quote.
			if history.is_empty() or missing.is_empty():
				return


static func _draw(trial: WorkshopDraft, lines: Array[BoardStroke]) -> bool:
	for line in lines:
		if not trial.append_stroke(line).is_empty():
			return false
	return true


static func _offsets(template: Array[BoardStroke], current: Array[BoardStroke],
		history: Array[BoardStroke], grid: Vector2i) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	if current.is_empty():
		# All translations on a blank drawing are equivalent except those
		# that can restore a historical stroke at its recorded position.
		var bounds := template[0].bounds()
		for line in template:
			bounds = bounds.merge(line.bounds())
		var center := Vector2(grid - Vector2i.ONE) * 0.5
		result[Vector2i((center - bounds.get_center()).round())] = false
		for old in history:
			for line in template:
				if old.kind != line.kind:
					continue
				var shift := old.a - line.a
				if old.same_path(BoardStroke.new(0, old.a, line.b + shift, 0, 0, line.kind, line.via + shift)):
					result[shift] = true
		return result
	# Any legal translation must cover the first primitive interval/curve.
	var first := current[0]
	for line in template:
		if first.kind != line.kind:
			continue
		if first.kind != BoardStroke.Kind.LINE:
			result[first.a - line.a] = true
		elif _step(first) == _step(line):
			var point := line.a
			var unit := _step(line)
			while point != line.b:
				result[first.a - point] = true
				point += unit
	return result


static func _step(line: BoardStroke) -> Vector2i:
	var delta := line.b - line.a
	var a := absi(delta.x)
	var b := absi(delta.y)
	while b > 0:
		var remainder := a % b
		a = b
		b = remainder
	return delta / a


static func _subtract(template: Array[BoardStroke], current: Array[BoardStroke],
		missing: Array[BoardStroke]) -> bool:
	# A committed segment can span two template edges, or cover only the
	# middle of an edge. Work on the canonical oriented lattice intervals.
	var covered: Dictionary[Vector4i, bool] = {}
	var curves: Array[BoardStroke] = []
	for old in current:
		if old.kind != BoardStroke.Kind.LINE:
			curves.append(old)
			continue
		var unit := _step(old)
		var point := old.a
		while point != old.b:
			covered[Vector4i(point.x, point.y, unit.x, unit.y)] = true
			point += unit
	for line in template:
		if line.kind != BoardStroke.Kind.LINE:
			var index := curves.find_custom(line.same_path)
			if index < 0:
				missing.append(line)
			else:
				curves.remove_at(index)
			continue
		var unit := _step(line)
		var point := line.a
		var start := point
		while point != line.b:
			if covered.erase(Vector4i(point.x, point.y, unit.x, unit.y)):
				if start != point:
					missing.append(BoardStroke.new(0, start, point))
				start = point + unit
			point += unit
		if start != line.b:
			missing.append(BoardStroke.new(0, start, line.b))
	return covered.is_empty() and curves.is_empty()
