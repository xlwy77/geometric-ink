extends SceneTree

const A := Vector2i(1, 2)
const B := Vector2i(3, 2)
const C := Vector2i(3, 4)
const ORIGIN := Vector2i.ZERO
const TIP := Vector2i(2, 0)
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var rules := ContentCatalog.current().workshop_slice().board
	_preview_and_confirm(rules)
	_chain_and_cancel(rules)
	_invalid_pairs(rules)
	_paid_history(rules)
	_overlapping_histories(rules)
	print("INK WORKSHOP FUSION %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _preview_and_confirm(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, A, B)
	ledger.credit(1300)
	var draft := ledger.begin()
	draft.edit_slot(2)
	draft.append_line(ORIGIN, TIP)
	draft.thicken(draft.strokes()[0].id)
	draft.store_in(2)
	var serial := draft.edit_serial
	var straight := draft.fork_for_preview()
	var elbow := draft.fork_for_preview()
	_check(straight.fuse_slots(0, 2, B).is_empty() and elbow.fuse_slots(0, 2, B, 1).is_empty(),
			"one stored material permits both end-to-end and quarter-turn previews")
	var plan := ledger.preview_quote(draft, elbow)
	_check(plan.match_result.form == GridPatternRecognizer.Form.BEND and plan.spent == 1300
			and plan.refunded == 0 and plan.balance_after == 0 and plan.next_purchases == 2,
			"rotating keeps the temporary line and its reinforcement quoted exactly once")
	_check(ledger.preview_quote(draft, straight).match_result.form == GridPatternRecognizer.Form.LONG_STICK,
			"another preview sees the extended staff from the same two items")
	_check(draft.edit_serial == serial and draft.editing_slot == -1 and not draft.on_board(2)
			and draft.slot_strokes(2)[0].a == ORIGIN and draft.slot_strokes(0).size() == 1
			and ledger.balance == 1300 and ledger.slot_strokes(2).is_empty(), "previews leave draft and equipment untouched")
	_check(not ledger.commit(elbow).committed, "a preview cannot bypass confirmation or commit itself")
	_check(draft.fuse_slots(0, 2, B, 1).is_empty() and draft.edit_serial == serial + 1
			and draft.editing_slot == 0 and draft.on_board(0) and draft.slot_strokes(2).is_empty()
			and draft.strokes()[1].a == B and draft.strokes()[1].b == C, "one edit joins and frees the donor")
	_check(not ledger.preview_quote(draft, straight).error.is_empty(), "confirming invalidates earlier previews")
	_check(draft.undo() and draft.editing_slot == -1 and draft.on_board(0) and not draft.on_board(2)
			and draft.slot_strokes(2)[0].a == ORIGIN and draft.slot_strokes(2)[0].thickness == 1,
			"undo restores both original slots, storage state, orientation, thickness and focus")
	_check(draft.fuse_slots(2, 0, Vector2i(2, -1), 1).is_empty() and draft.editing_slot == 0
			and draft.slot_strokes(2).is_empty() and draft.strokes()[0].id == 1 and draft.strokes()[0].a == ORIGIN,
			"when a material is selected first the result still occupies the weapon slot")
	plan = ledger.commit(draft)
	_check(plan.committed and plan.match_result.form == GridPatternRecognizer.Form.BEND and ledger.balance == 0
			and ledger.strokes()[1].paid_black_ink == 800 and ledger.strokes()[1].thickness == 1,
			"departure settles the resulting weapon without an additional join fee")
	_check(not ledger.commit(draft).committed and ledger.purchases == 2, "resubmission cannot duplicate the join")
	draft = ledger.begin()
	_check(draft.strokes().size() == 2 and draft.on_board(0) and draft.slot_strokes(2).is_empty()
			and not draft.can_undo() and ledger.quote(draft).spent == 0, "the next session reopens the composite only")


func _chain_and_cancel(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, A, B)
	ledger.credit(5000)
	var draft := ledger.begin()
	draft.edit_slot(5)
	draft.append_line(B, C)
	draft.edit_slot(3)
	draft.append_line(C, A)
	var cost := ledger.quote(draft).spent
	_check(draft.fuse_slots(5, 3, ORIGIN).is_empty() and draft.editing_slot == 5 and draft.on_board(5)
			and draft.slot_strokes(3).is_empty() and draft.slot_strokes(0).size() == 1,
			"two materials produce one reserve item at the first slot without equipping it")
	draft.swap_slots(5, 1)
	_check(draft.fuse_slots(1, 0, ORIGIN).is_empty() and draft.editing_slot == 1 and draft.slot_strokes(0).is_empty()
			and ledger.quote(draft).match_result.form == GridPatternRecognizer.Form.WIDE_TRIANGLE
			and ledger.quote(draft).spent == cost, "two weapons can close a triangle at their current shared coordinates")
	_check(draft.undo() and draft.on_board(0) and draft.on_board(1) and draft.strokes().size() == 2,
			"one undo restores the previous composite")
	_check(draft.undo() and draft.undo() and draft.on_board(5) and draft.on_board(3),
			"the earlier swap and the earlier join have separate undo steps")
	draft.fuse_slots(3, 5, ORIGIN)
	ledger.discard()
	_check(ledger.balance == 5000 and ledger.purchases == 0 and ledger.strokes().size() == 1
			and not ledger.commit(draft).committed, "cancel drops all pending joins and purchases")


func _invalid_pairs(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, A, B)
	ledger.credit(800)
	var draft := ledger.begin()
	draft.edit_slot(1)
	draft.append_line(ORIGIN, TIP)
	ledger.commit(draft)
	draft = ledger.begin()
	for pair in [[0, 0], [-1, 1], [0, 6], [0, 4]]:
		_check(not draft.fuse_slots(pair[0], pair[1], B).is_empty(), "same, invalid or empty slot rejected: %s" % [pair])
	for pose in [[A, 0], [ORIGIN, 0], [Vector2i(2, 1), 1], [Vector2i(3, 6), 1]]:
		var error := draft.fusion_error(0, 1, pose[0], pose[1])
		_check(not error.is_empty() and draft.fuse_slots(0, 1, pose[0], pose[1]) == error,
				"preview and confirmation reject overlap, disconnected, crossing-only and outside placements: %s" % [pose])
	_check(not draft.can_undo() and draft.edit_serial == 0 and draft.on_board(0) and draft.on_board(1)
			and ledger.quote(draft).spent == 0, "invalid attempts leave both pieces and history intact")
	var limited := rules.copy()
	limited.stroke_limit = 1
	draft = WorkshopLedger.new(limited, A, B).begin()
	draft.edit_slot(2)
	draft.append_line(B, C)
	_check(not draft.fuse_slots(0, 2, ORIGIN).is_empty(), "the combined drawing must fit the per-item cap")


func _paid_history(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, A, B)
	ledger.credit(1700)
	var draft := ledger.begin()
	draft.edit_slot(2)
	draft.append_line(ORIGIN, TIP)
	draft.append_line(TIP, Vector2i(2, 1))
	draft.thicken(draft.strokes()[1].id)
	ledger.commit(draft)
	draft = ledger.begin()
	draft.place_slot(2, Vector2i.ONE)
	draft.erase(3)
	_check(draft.fuse_slots(0, 2, Vector2i(4, 1), 1).is_empty(), "an erased paid extension can travel with a rotated donor")
	draft.place_slot(0, Vector2i.RIGHT)
	_check(ledger.quote(draft).refunded == 240 and ledger.quote(draft).lost_thickened_strokes == 1,
			"the absent stroke still generates exactly its original refund")
	draft.append_line(Vector2i(4, 4), Vector2i(3, 4))
	var plan := ledger.quote(draft)
	_check(draft.strokes().size() == 3 and draft.strokes()[2].id == 3 and draft.strokes()[2].thickness == 1
			and plan.spent == 0 and plan.refunded == 0 and plan.lost_thickened_strokes == 0,
			"redrawing the missing rotated segment restores price, ID and thickness at its new coordinates")
	draft.erase(2)
	draft.append_line(Vector2i(4, 4), Vector2i(4, 2))
	_check(draft.strokes()[1].id == 2 and draft.strokes()[1].paid_black_ink == 800
			and ledger.quote(draft).spent == 0, "a paid live line can also be restored after fusion")
	draft.edit_slot(2)
	draft.append_line(Vector2i(4, 4), Vector2i(4, 2))
	_check(draft.strokes()[0].id < 0 and ledger.quote(draft).spent == 800
			and not ledger.commit(draft).committed, "a released donor cannot resurrect or duplicate paid lines")
	_check(draft.undo() and ledger.commit(draft).committed and ledger.balance == 0 and ledger.purchases == 3,
			"joining paid items with an empty wallet costs nothing")


func _overlapping_histories(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, A, B)
	ledger.credit(2100)
	var draft := ledger.begin()
	draft.append_line(B, C)
	draft.edit_slot(2)
	draft.append_line(B, C)
	draft.thicken(draft.strokes()[0].id)
	ledger.commit(draft)
	draft = ledger.begin()
	draft.erase(2)
	draft.fuse_slots(0, 2, ORIGIN)
	draft.erase(3)
	draft.append_line(C, B)
	_check(draft.strokes().size() == 2 and draft.strokes()[1].id == 3 and draft.strokes()[1].thickness == 1
			and ledger.quote(draft).refunded == 480 and ledger.quote(draft).lost_thickened_strokes == 0,
			"when erased coordinates coincide, restoring the last erasure preserves the right payment and thickness")
	draft.undo()
	draft.undo()
	draft.undo()
	draft.append_line(B, C)
	_check(draft.strokes()[1].id == 2 and draft.slot_strokes(2)[0].id == 3 and ledger.quote(draft).refunded == 0,
			"undo restores independent histories without aliasing the joined originals")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
