extends SceneTree

var checks := 0
var failures := 0
var _pointer_position := Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file("res://scenes/weapon_sandbox.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var sandbox := current_scene as WeaponSandbox
	await _test_reserves(sandbox)
	await _test_workshop(sandbox)
	if change_scene_to_file("res://scenes/workshop_game.tscn") != OK:
		quit(1)
		return
	await scene_changed
	await _test_official(current_scene as WorkshopGame)
	print("INK WORKSHOP FUSION UI %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _test_reserves(sandbox: WeaponSandbox) -> void:
	_key(KEY_TAB)
	await process_frame
	var board := sandbox.editor
	var balance := sandbox.ledger.balance
	_click(board.slot_cards[2])
	_drag(_cell(board, 1, 4), _cell(board, 3, 4))
	_click(board.slot_cards[3])
	_drag(_cell(board, 3, 4), _cell(board, 3, 6))
	var before := _snapshot(board)
	var panel := board._fusion
	_click(board.fusion_button)
	await process_frame
	_check(panel.visible and panel.first == 3 and panel.second < 0 and board.fuse_confirm_button.disabled,
			"with three drawings the editor waits for a second input instead of silently choosing one")
	_click(board.slot_cards[0])
	await process_frame
	_check(panel.second == 0 and _snapshot(board) == before, "a weapon card selects a partner without changing the board")
	_tap(_cell(board, 1, 4).lerp(_cell(board, 2, 4), 0.5))
	await process_frame
	_check(panel.second == 2 and _result(board) == GridPatternRecognizer.Form.BEND,
			"clicking a reserve line on the board replaces the partner and previews the touching elbow")
	_click(panel.swap_button)
	await process_frame
	_check(panel.first == 2 and panel.second == 3 and _snapshot(board) == before, "swapping the anchor only changes the preview")
	_click(board.fuse_confirm_button)
	await process_frame
	_check(not panel.visible and board._draft.editing_slot == 2 and board._draft.strokes().size() == 2
			and board._draft.slot_strokes(3).is_empty() and _original_stick(board._draft.slot_strokes(0))
			and board._plan.spent == 1600 and board._plan.refunded == 0,
			"two reserves combine in the chosen anchor slot without changing the equipped starter or line prices")
	_click(board.cancel_button)
	await process_frame
	_check(not paused and sandbox.ledger.balance == balance and sandbox.ledger.purchases == 0
			and sandbox.ledger.slot_strokes(2).is_empty() and sandbox.ledger.slot_strokes(3).is_empty(),
			"canceling the whole sandbox draft after confirming a join discards its purchases")


func _test_workshop(sandbox: WeaponSandbox) -> void:
	_key(KEY_TAB)
	await process_frame
	var board := sandbox.editor
	var balance := sandbox.ledger.balance
	var panel := board._fusion
	_click(board.slot_cards[2])
	_drag(_cell(board, 5, 4), _cell(board, 7, 4))
	_click(board.slot_cards[0])
	var before := _snapshot(board)
	var serial := board._draft.edit_serial
	_click(board.fusion_button)
	await process_frame
	_check(panel.visible and panel.first == 0 and panel.second == 2 and not board.fuse_confirm_button.disabled,
			"the only other piece is chosen automatically, with an available fit for two separate sticks")
	var outcomes: Array[int] = []
	for option: Button in panel.options:
		if not option.is_visible_in_tree() or option.disabled:
			continue
		_click(option)
		await process_frame
		var form := _result(board)
		_check(form != GridPatternRecognizer.Form.EMPTY and not board.fuse_confirm_button.disabled,
				"the suggested placement previews an actionable attack")
		if not form in outcomes:
			outcomes.append(form)
	_check(GridPatternRecognizer.Form.LONG_STICK in outcomes and GridPatternRecognizer.Form.BEND in outcomes,
			"the same lines can be joined as an extension or an elbow through recommendation cards")
	_click(panel.rotate_button)
	await process_frame
	_check(_snapshot(board) == before and board._draft.edit_serial == serial,
			"trying several previews and rotating a part do not edit either input or change the quote")
	_click(board.fuse_cancel_button)
	await process_frame
	_check(not panel.visible and _snapshot(board) == before and board._draft.edit_serial == serial,
			"cancel leaves the layout, focus and undo history untouched")
	_click(board.fusion_button)
	await process_frame
	_key(KEY_ESCAPE)
	await process_frame
	_check(not panel.visible and board.visible and paused and _snapshot(board) == before,
			"Escape dismisses just the preview, keeping the workshop open")
	_click(board.fusion_button)
	await process_frame
	_click(panel.original_button)
	await process_frame
	_check(panel.result == null and board.fuse_confirm_button.disabled,
			"original positions show that disconnected pieces cannot be joined")
	_click(board.fuse_confirm_button)
	_check(panel.visible and _snapshot(board) == before, "clicking disabled confirmation cannot consume inputs")
	# Move the second piece first onto the starter, then two cells right to meet its end.
	var middle := _cell(board, 5, 4).lerp(_cell(board, 6, 4), 0.5)
	var overlap := _cell(board, 1, 2).lerp(_cell(board, 2, 2), 0.5)
	_drag(middle, overlap)
	await process_frame
	_check(panel.result == null and board.fuse_confirm_button.disabled and _snapshot(board) == before,
			"coincident lines cannot be confirmed, and dragging the preview does not move the original")
	_drag(overlap, _cell(board, 3, 2).lerp(_cell(board, 4, 2), 0.5))
	await process_frame
	_check(_result(board) == GridPatternRecognizer.Form.LONG_STICK and not board.fuse_confirm_button.disabled
			and _snapshot(board) == before, "dragging to a shared endpoint previews the four-cell extension")
	_click(board.fuse_confirm_button)
	await process_frame
	_check(not panel.visible and board._draft.editing_slot == 0 and _extension(board._draft.strokes())
			and board._draft.slot_strokes(2).is_empty() and board._plan.spent == 800 and board._plan.refunded == 0
			and _original_stick(sandbox.ledger.slot_strokes(0)) and sandbox.ledger.purchases == 0,
			"confirmation joins only the draft and charges just the single new line")
	_key(KEY_Z, true)
	await process_frame
	_check(_snapshot(board) == before, "one Ctrl+Z restores both independent positions and the full quote")
	# Reverse the selection to prove the weapon has priority over the reserve as the output slot.
	_click(board.slot_cards[2])
	_click(board.fusion_button)
	await process_frame
	var choice := _result(board)
	_check(panel.first == 2 and panel.second == 0 and choice != GridPatternRecognizer.Form.EMPTY,
			"the reserve can be the fixed piece even when the weapon receives the result")
	_click(board.fuse_confirm_button)
	await process_frame
	_check(board._draft.editing_slot == 0 and board._draft.slot_strokes(2).is_empty()
			and board._resolved != null and board._resolved.form == choice,
			"the weapon slot receives exactly the previewed form")
	_click(board.depart_button)
	await process_frame
	_check(not paused and sandbox.ledger.purchases == 1 and sandbox.ledger.balance == balance - 800
			and sandbox.player.rack.equipped_weapons().size() == 1 and sandbox.combat_weapon.equipped_form == choice,
			"applying the joined weapon equips the previewed attack and settles its ink once")
	_key(KEY_TAB)
	await process_frame
	_check(board._draft.on_board(0) and board._draft.slot_strokes(0).size() == 2
			and board._draft.slot_strokes(2).is_empty() and board._plan.spent == 0 and board._plan.refunded == 0
			and not board._draft.can_undo(), "reopen retains a single paid drawing with no obsolete fusion undo")
	_click(board.cancel_button)


func _test_official(game: WorkshopGame) -> void:
	game._collect_ink(50)
	game._finish_battle(game.wave)
	await process_frame
	var board := game.editor
	var balance := game.ledger.balance
	_click(board.slot_cards[1])
	_drag(_cell(board, 3, 2), _cell(board, 3, 4))
	_check(board._draft.on_board(0) and board._draft.on_board(1) and board._draft.strokes().size() == 1,
			"touching the starter while drawing does not automatically fuse the two weapons")
	_click(board.fusion_button)
	await process_frame
	_check(_result(board) == GridPatternRecognizer.Form.BEND and board._fusion.offset == Vector2i.ZERO
			and board._fusion.turns == 0, "two touching weapons default to the exact arrangement on the board")
	_click(board.fuse_confirm_button)
	await process_frame
	_check(board._draft.slot_strokes(0).is_empty() and board._draft.slot_strokes(1).size() == 2
			and not board.depart_button.disabled, "a join anchored in the second weapon slot permits departure")
	_click(board.depart_button)
	await process_frame
	_check(game.wave == 2 and not paused and game.ledger.balance == balance - 800
			and game.player.rack.equipped_weapons().size() == 1 and game.player.rack.main_hand != null
			and game.player.rack.main_hand.equipped_form == GridPatternRecognizer.Form.BEND,
			"the next battle mounts one combined weapon and removes the redundant hand")
	game._finish_battle(game.wave)
	await process_frame
	_check(board.visible and board._draft.editing_slot == 1 and board._draft.on_board(1)
			and board._draft.strokes().size() == 2 and board._draft.slot_strokes(0).is_empty()
			and board._plan.spent == 0 and board._plan.refunded == 0, "the official workshop restores the joined loadout")
	paused = false


func _result(board: FreeWorkshop) -> int:
	return board._fusion.result.form if board._fusion.result != null else GridPatternRecognizer.Form.EMPTY


func _snapshot(board: FreeWorkshop) -> Array:
	var state := [board._draft.editing_slot, board._plan.spent, board._plan.refunded, board._plan.balance_after]
	for i in WorkshopDraft.SLOT_COUNT:
		state.append(board._draft.on_board(i))
		for line in board._draft.slot_strokes(i):
			state.append([i, line.id, line.a, line.b, line.paid_black_ink, line.thickness])
	return state


func _original_stick(lines: Array[BoardStroke]) -> bool:
	return lines.size() == 1 and lines[0].id == 1 and lines[0].a == Vector2i(1, 2) and lines[0].b == Vector2i(3, 2)


func _extension(lines: Array[BoardStroke]) -> bool:
	return lines.size() == 2 and lines.any(func(l: BoardStroke) -> bool: return l.id == 1 and l.b == Vector2i(3, 2)) \
			and lines.any(func(l: BoardStroke) -> bool: return l.a == Vector2i(3, 2) and l.b == Vector2i(5, 2))


func _cell(board: FreeWorkshop, x: int, y: int) -> Vector2:
	return board.grid.get_global_transform_with_canvas() * board.grid.cell_center(Vector2i(x, y))


func _drag(start: Vector2, finish: Vector2) -> void:
	_motion(start)
	_button(start, true)
	_motion(start.lerp(finish, 0.25), MOUSE_BUTTON_MASK_LEFT)
	_motion(finish, MOUSE_BUTTON_MASK_LEFT)
	_button(finish, false)


func _click(control: Control) -> void:
	_tap(control.get_global_rect().get_center())


func _tap(point: Vector2) -> void:
	_motion(point)
	_button(point, true)
	_button(point, false)


func _motion(point: Vector2, mask: MouseButtonMask = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = point - _pointer_position
	event.button_mask = mask
	_pointer_position = point
	root.push_input(event, true)


func _button(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func _key(code: Key, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
