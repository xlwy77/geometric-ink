extends SceneTree

var _checks := 0
var _failures := 0
const START := Vector2i(1, 2)
const END := Vector2i(3, 2)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var rules := ContentCatalog.current().workshop_slice().board
	_slot_transactions(rules)
	_capacity_and_cancel(rules)
	_shared_board(rules)
	print("INK WORKSHOP LOADOUT %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _slot_transactions(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, START, END)
	ledger.credit(2200)
	var draft := ledger.begin()
	_check(draft.editing_slot == 0 and draft.strokes()[0].id == 1, "first weapon starts on the board")
	draft.store_in(2)
	_check(draft.editing_slot == -1 and draft.strokes().is_empty() and draft.slot_strokes(2)[0].id == 1,
			"storing the starter clears the board and moves its line")
	_check(not ledger.commit(draft).committed and ledger.balance == 2200 and ledger.strokes()[0].id == 1,
			"a material cannot be the only active weapon")
	_check(draft.undo() and draft.editing_slot == 0 and draft.slot_strokes(2).is_empty(),
			"undo restores the old slots and editor")
	draft.store_in(0)
	var plan := ledger.quote(draft)
	_check(plan.error.is_empty() and plan.match_result.form == GridPatternRecognizer.Form.EMPTY
			and plan.spent == 0 and plan.refunded == 0, "storing in place leaves a valid loadout and a blank board")
	draft.edit_slot(4)
	draft.append_line(START, END)
	var material_id := draft.strokes()[0].id
	draft.thicken(material_id)
	draft.edit_slot(1)
	draft.append_line(START, END)
	var weapon_id := draft.strokes()[0].id
	_check(material_id < 0 and weapon_id < material_id, "equal geometry in two slots has distinct temporary identities")
	var trial := draft.fork_for_preview()
	trial.thicken(weapon_id)
	plan = ledger.preview_quote(draft, trial)
	_check(plan.spent == 2600 and plan.balance_after == -400 and not plan.error.is_empty()
			and ledger.quote(draft).spent == 2100 and draft.strokes()[0].thickness == 0,
			"a trial includes the whole inventory and leaves real prices and lines untouched")
	draft.store_in(0)
	_check(draft.editing_slot == -1 and draft.slot_strokes(0)[0].id == weapon_id and draft.slot_strokes(1)[0].id == 1,
			"storing over an occupied weapon exchanges the drawings")
	_check(not ledger.preview_quote(draft, trial).error.is_empty(), "editing again invalidates the earlier preview")
	plan = ledger.commit(draft)
	_check(plan.committed and plan.match_result.form == GridPatternRecognizer.Form.STICK and plan.match_result.usable_strokes == [3]
			and ledger.balance == 100 and ledger.purchases == 3, "a blank board applies the first weapon and settles every purchase once")
	_check(ledger.slot_strokes(4)[0].id == 2 and ledger.slot_strokes(4)[0].paid_black_ink == 800
			and ledger.slot_strokes(4)[0].thickness == 1 and ledger.strokes()[0].id == 3
			and ledger.slot_strokes(1)[0].paid_black_ink == 0, "permanent IDs follow drawing time and keep independent original payments")

	draft = ledger.begin()
	draft.edit_slot(4)
	draft.swap_slots(4, 2)
	_check(draft.editing_slot == 2 and draft.strokes()[0].id == 2 and ledger.quote(draft).spent == 0,
			"slot exchange carries editor focus, reinforcement and cost history")
	draft.erase(2)
	draft.edit_slot(3)
	draft.append_line(END, START)
	plan = ledger.quote(draft)
	_check(draft.strokes()[0].id < 0 and plan.refunded == 480 and plan.spent == 800 and plan.lost_thickened_strokes == 1,
			"repeating the same coordinates in another drawing cannot claim the deleted paid stroke")
	draft.undo()
	draft.edit_slot(2)
	draft.append_line(END, START)
	plan = ledger.quote(draft)
	_check(draft.strokes()[0].id == 2 and draft.strokes()[0].thickness == 1 and plan.refunded == 0
			and plan.spent == 0 and plan.lost_thickened_strokes == 0, "restoring the moved material recovers its own reinforced stroke")
	draft.swap_slots(0, 5)
	plan = ledger.commit(draft)
	_check(plan.committed and ledger.slot_strokes(0).is_empty() and ledger.strokes()[0].id == 1
			and ledger.recognize().usable_strokes == [1] and ledger.slot_strokes(5)[0].id == 3,
			"slot one becomes the primary weapon when slot zero is empty")
	_check(ledger.expand_grid(Vector2i(11, 9)) and ledger.slot_strokes(2)[0].paid_black_ink == 800
			and ledger.slot_strokes(2)[0].thickness == 1, "expanding the board preserves stored materials")
	draft = ledger.begin()
	_check(draft.editing_slot == 2 and draft.on_board(2) and not draft.on_board(1),
			"reopening selects the placed material when both weapons are stored")
	draft.edit_slot(2)
	draft.erase(2)
	plan = ledger.commit(draft)
	_check(plan.committed and ledger.balance == 580 and plan.refunded == 480 and plan.lost_thickened_strokes == 1
			and not ledger.commit(draft).committed and ledger.balance == 580, "deleting stored material refunds its structure just once")


func _capacity_and_cancel(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, START, END, true)
	ledger.set_sandbox_budget(0, true)
	var draft := ledger.begin()
	draft.store_in(0)
	for i in range(1, WorkshopDraft.SLOT_COUNT):
		_check(draft.append_line(START, END).is_empty() and draft.editing_slot == i,
				"a new drawing claims the first empty slot %d" % i)
		draft.store_in(i)
	var serial := draft.edit_serial
	_check(not draft.append_line(START, END).is_empty() and draft.editing_slot == -1 and draft.edit_serial == serial,
			"a full loadout rejects a seventh drawing without changing history")
	var plan := ledger.quote(draft)
	_check(plan.error.is_empty() and plan.spent == 4000 and plan.balance_after == -4000
			and plan.match_result.form == GridPatternRecognizer.Form.EMPTY, "unlimited sandbox quotes all six distinct drawings")
	draft.slot_strokes(5)[0].id = 99
	_check(draft.slot_strokes(5)[0].id == -5, "slot snapshots cannot corrupt the draft")
	var stale := draft.fork_for_preview()
	ledger.discard()
	draft = ledger.begin()
	_check(not ledger.preview_quote(draft, stale).error.is_empty() and draft.slot_strokes(5).is_empty()
			and ledger.balance == 0 and ledger.purchases == 0, "discard preserves the wallet and rejects previews from the old session")
	draft.swap_slots(0, 1)
	ledger.credit(400)
	_check(not ledger.commit(draft).committed and ledger.slot_strokes(0)[0].id == 1 and ledger.balance == 400,
			"a stale move cannot mutate equipment or spend a later credit")


func _shared_board(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, START, END)
	ledger.credit(5000)
	var draft := ledger.begin()
	_check(draft.on_board(0) and not draft.on_board(2), "the starter alone is on the new board")
	draft.edit_slot(2)
	_check(draft.editing_slot == 2 and not draft.on_board(2) and draft.on_board(0), "selecting an empty slot keeps the starter in view")
	draft.append_line(START, END)
	draft.thicken(draft.strokes()[0].id)
	var tip := Vector2i(4, 3)
	draft.append_line(END, tip)
	_check(draft.on_board(0) and draft.on_board(2) and ledger.quote(draft).match_result.form == GridPatternRecognizer.Form.BEND,
			"two drawings can overlap exactly while their recognition stays independent")
	_check(ledger.commit(draft).committed, "overlapping drawings commit")
	draft = ledger.begin()
	_check(draft.editing_slot == 0 and draft.on_board(0) and draft.on_board(2), "reopening a shared board prioritizes its first placed weapon")
	var material := draft.slot_strokes(2)[0]
	var limit := rules.grid_size - Vector2i.ONE - tip
	var trial := draft.fork_for_preview()
	_check(trial.clamp_delta(2, Vector2i(99, 99)) == limit and trial.clamp_delta(2, Vector2i(-99, -99)) == -START,
			"drag limits enclose both axes of the entire drawing")
	trial.place_slot(2, Vector2i(99, 99))
	_check(trial.strokes()[1].b == rules.grid_size - Vector2i.ONE and draft.slot_strokes(2)[0].a == START
			and ledger.preview_quote(draft, trial).spent == 0, "a clamped drag preview moves the whole drawing and never charges or mutates the real board")
	draft.edit_slot(2)
	draft.erase(material.id)
	draft.place_slot(2, Vector2i.LEFT)
	draft.append_line(START, END)
	var plan := ledger.quote(draft)
	_check(draft.strokes()[-1].id < 0 and plan.spent == 800 and plan.refunded == 480,
			"manual redraw at the former coordinates is priced as a replacement")
	draft.undo()
	draft.append_line(END + Vector2i.LEFT, START + Vector2i.LEFT)
	plan = ledger.quote(draft)
	var restored := draft.strokes()[0]
	_check(restored.a == START + Vector2i.LEFT and restored.id == material.id and restored.thickness == 1
			and restored.paid_black_ink == material.paid_black_ink and plan.spent == 0 and plan.refunded == 0,
			"even a previously erased line follows a board drag for historical restoration")
	draft.edit_slot(0)
	draft.store_in(0, 2)
	_check(draft.editing_slot == 2 and draft.on_board(2) and draft.strokes()[0].id == 1 and not draft.on_board(0)
			and draft.slot_strokes(0)[0].id == material.id, "storing a non-active item exchanges slots and preserves focus on the other visible drawing")
	draft.edit_slot(0)
	_check(draft.on_board(0) and draft.on_board(2) and draft.editing_slot == 0
			and draft.strokes()[0].a == START + Vector2i.LEFT, "selecting a stored drawing adds it at its saved position")
	draft.undo()
	draft.place_slot(0, Vector2i(0, -99))
	_check(draft.on_board(0) and draft.on_board(2) and draft.strokes()[0].a == Vector2i.ZERO,
			"placing a stored drawing clamps it into view alongside the other drawing")
	draft.undo()
	_check(not draft.on_board(0) and draft.on_board(2) and draft.editing_slot == 2
			and draft.slot_strokes(0)[0].a == START + Vector2i.LEFT, "undo places the drawing back in storage with its prior position")
	draft.undo()
	_check(draft.on_board(0) and draft.on_board(2) and draft.editing_slot == 0 and draft.slot_strokes(2)[0].id == material.id,
			"undo of a cross-slot store restores both visibility flags, positions and identities")
	draft.swap_slots(2, 4)
	_check(draft.on_board(4) and not draft.on_board(2), "visibility travels with the drawing in a slot swap")
	plan = ledger.commit(draft)
	_check(plan.committed and plan.spent == 0 and plan.refunded == 0, "a move and a slot swap settle without charging for the original ink")
	draft = ledger.begin()
	_check(draft.on_board(0) and draft.on_board(4) and draft.slot_strokes(4)[0].a == START + Vector2i.LEFT,
			"committed placements and coordinates survive across editing sessions")
	draft.place_slot(4, Vector2i.RIGHT)
	draft.store_in(4)
	ledger.discard()
	draft = ledger.begin()
	_check(draft.on_board(4) and draft.slot_strokes(4)[0].a == START + Vector2i.LEFT,
			"cancel discards movement and hiding without touching the committed drawing")
	draft.store_in(0)
	draft.store_in(4, 4)
	ledger.commit(draft)
	draft = ledger.begin()
	_check(draft.editing_slot == 0 and draft.on_board(0) and not draft.on_board(4), "an entirely stored board reopens with its first weapon")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
