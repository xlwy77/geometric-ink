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
	await _test_overlapping_drawings(sandbox)
	await _test_sandbox(sandbox)
	if change_scene_to_file("res://scenes/workshop_game.tscn") != OK:
		quit(1)
		return
	await scene_changed
	await _test_formal_run(current_scene as WorkshopGame)
	print("INK WORKSHOP DRAG %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _test_overlapping_drawings(sandbox: WeaponSandbox) -> void:
	var board := sandbox.editor
	_key(KEY_TAB)
	await process_frame
	for i in range(1, WorkshopDraft.SLOT_COUNT):
		_click(board.slot_cards[i])
		_draw(board, Vector2i(1, 2), Vector2i(3, 2))
	_check(_stack_matches(board) and board._plan.spent == 4000,
			"all six coincident drawings are visible and only the five new lines cost ink")
	for i in WorkshopDraft.SLOT_COUNT:
		if not board.grid._badges.has(i):
			_check(false, "missing grip for overlapping drawing %d" % i)
			_click(board.cancel_button)
			return
		_tap(_grip(board, i))
		_check(board._draft.editing_slot == i, "grip %d selects its own drawing in a six-way overlap" % i)
	var grip := _grip(board, 3)
	_drag(grip, grip + _cell(board, Vector2i(1, 4)) - _cell(board, Vector2i(1, 2)))
	_check(board._draft.editing_slot == 3 and _stack_matches(board, 3),
			"dragging a background grip shifts only its material two rows")
	_click(board.stow_button)
	_check(_stack_matches(board, 3, true) and not board.grid._badges.has(3),
			"stowing the shifted material leaves the other five visible and preserves its coordinates")
	_key(KEY_Z, true)
	_check(_stack_matches(board, 3) and board._draft.editing_slot == 3 and board.grid._badges.has(3),
			"Ctrl+Z restores the material at its new position and returns its grip and focus")
	_key(KEY_Z, true)
	_check(_stack_matches(board) and board._plan.spent == 4000 and board._plan.refunded == 0,
			"undoing the move restores the six-way overlap without altering the quote")
	_click(board.cancel_button)
	_check(not paused and _has_starter(sandbox.ledger.strokes()) and sandbox.ledger.purchases == 0,
			"cancel closes the overlap trial without changing the starter or buying any lines")


func _stack_matches(board: FreeWorkshop, shifted: int = -1, stowed: bool = false) -> bool:
	for i in WorkshopDraft.SLOT_COUNT:
		var lines := board._draft.slot_strokes(i)
		var row := 4 if i == shifted else 2
		if lines.size() != 1 or lines[0].a != Vector2i(1, row) or lines[0].b != Vector2i(3, row):
			return false
		if board._draft.on_board(i) != (i != shifted or not stowed):
			return false
	return true


func _grip(board: FreeWorkshop, index: int) -> Vector2:
	return board.grid.get_global_transform_with_canvas() * board.grid._badges[index].get_center()


func _test_sandbox(sandbox: WeaponSandbox) -> void:
	var board := sandbox.editor
	var previous_attack := sandbox.combat_weapon.attack
	var balance := sandbox.ledger.balance
	_key(KEY_TAB)
	await process_frame
	_check(board.visible and paused and board.slot_cards.size() == 6 and board._draft.editing_slot == 0
			and board._draft.rules().grid_size == Vector2i(9, 7) and board._draft.on_board(0),
			"the sandbox opens on a 9 by 7 board with the starter visible and all six slots available")
	var starter := _cell(board, Vector2i(1, 2)).lerp(_cell(board, Vector2i(2, 2)), 0.5)
	_drag(starter, Vector2(2, 2))
	_check(board._draft.editing_slot == 0 and not board._draft.can_undo() and _has_starter(board._draft.strokes()),
			"releasing the starter outside all drop targets leaves the picture, focus and undo history intact")
	_motion(starter)
	_button(starter, true)
	_motion(_slot(board, 1), MOUSE_BUTTON_MASK_LEFT)
	_key(KEY_ESCAPE)
	_button(_slot(board, 1), false)
	_check(_has_starter(board._draft.strokes()) and not board._draft.can_undo() and board._draft.slot_strokes(1).is_empty(),
			"Escape cancels an in-flight picture even above a valid weapon slot")
	_drag(starter, _slot(board, 0))
	_check(board._draft.editing_slot == -1 and board._draft.strokes().is_empty() and not board.depart_button.disabled,
			"docking to the original slot frees the canvas and keeps the weapon ready")
	_drag(_slot(board, 0), _cell(board, Vector2i(2, 2)))
	_check(board._draft.editing_slot == 0 and _has_starter(board._draft.strokes()),
			"dropping on the original center restores the starter at its original grid position")
	for i in range(2, 6):
		# The center grid point lies on the starter. The other probes use the line body between points.
		var start := _cell(board, Vector2i(2, 2)) if i == 5 else starter
		_drag(start, _slot(board, i))
		_check(board._draft.editing_slot == -1 and board._draft.strokes().is_empty() and _has_starter(board._draft.slot_strokes(i))
				and board.depart_button.disabled, "reserve %d takes the starter and leaves no active weapon" % i)
		_click(board.undo_button)
		_check(board._draft.editing_slot == 0 and _has_starter(board._draft.strokes()) and board._draft.slot_strokes(i).is_empty(),
				"undo restores the original grid coordinates, ID and editing slot from reserve %d" % i)
	_click(board.slot_cards[4])
	_draw(board, Vector2i(0, 1), Vector2i(2, 1))
	_check(board._draft.editing_slot == 4 and board._draft.slot_strokes(4).size() == 1 and _has_starter(board._draft.slot_strokes(0))
			and board._draft.on_board(0) and board._draft.on_board(4),
			"selecting an empty reserve draws beside the starter and keeps both pieces on the board")
	_draw(board, Vector2i(2, 1), Vector2i(2, 2))
	_check(board._draft.slot_strokes(4).size() == 2 and _has_starter(board._draft.slot_strokes(0)) and board._plan.spent == 1200,
			"ending a new reserve stroke on the starter's midpoint keeps the two drawings and their costs independent")
	var material := _cell(board, Vector2i(0, 1)).lerp(_cell(board, Vector2i(1, 1)), 0.5)
	_drag(material, _slot(board, 0))
	_check(_has_starter(board._draft.slot_strokes(4)) and board._draft.slot_strokes(0)[0].a == Vector2i(0, 1)
			and board._draft.on_board(4) and not board._draft.on_board(0),
			"docking one piece into an occupied weapon slot swaps their storage and leaves the other piece on the board")
	_click(board.undo_button)
	_check(board._draft.editing_slot == 4 and _has_starter(board._draft.slot_strokes(0))
			and board._draft.strokes()[0].a == Vector2i(0, 1), "undo recovers both drawings and the active material")
	_click(board.cancel_button)
	_check(not paused and sandbox.ledger.slot_strokes(4).is_empty() and sandbox.combat_weapon.attack == previous_attack
			and sandbox.ledger.balance == balance and sandbox.ledger.purchases == 0,
			"cancel discards reserve ink and keeps the equipped attack, wallet and purchase history")
	_key(KEY_TAB)
	await process_frame
	_build_loadout(board)
	_click(board.depart_button)
	await process_frame
	_check(not paused and not board.visible and sandbox.ledger.purchases == 3 and sandbox.ledger.balance == balance - 3600
			and _loadout_committed(sandbox.ledger, sandbox.player.rack),
			"Apply equips only the two weapon pictures, retains the reserve and charges only three drawn strokes")
	var station := sandbox.player.global_position
	sandbox._spawn_group(WeaponSandbox.TargetKind.DUMMY, [station + Vector2.RIGHT * 43.0], station)
	var weapons := sandbox.player.rack.equipped_weapons()
	if weapons.size() == 2:
		var saw_sweep := false
		var saw_throw := false
		for i in 24:
			await physics_frame
			saw_sweep = saw_sweep or weapons[0].has_trails()
			saw_throw = saw_throw or weapons[1].is_in_flight()
		var reading := sandbox._readings[1]
		_check(saw_sweep and saw_throw and reading.hits == 2
				and is_equal_approx(reading.damage, weapons[0].attack.damage + weapons[1].attack.damage),
				"the sweep and airborne fold each deal their real damage within the first attack cycle")
	_key(KEY_TAB)
	await process_frame
	_check(_restored_layout(board), "Tab restores the committed coordinates and all three visible pieces, focusing the first weapon")
	_check(board._plan.spent == 0 and board._plan.refunded == 0, "reopening the shared board costs no additional ink")
	var elbow := _cell(board, Vector2i(8, 4)).lerp(_cell(board, Vector2i(8, 5)), 0.5)
	var left_one_cell := _cell(board, Vector2i(7, 4)) - _cell(board, Vector2i(8, 4))
	_drag(elbow, elbow + left_one_cell)
	var moved := board._draft.slot_strokes(1)
	var paid := sandbox.ledger.slot_strokes(1)
	_check(moved.size() == 2 and paid.size() == 2 and moved[0].a == Vector2i(4, 4)
			and moved[0].id == paid[0].id and moved[0].paid_black_ink == paid[0].paid_black_ink
			and board._plan.spent == 0 and board._plan.refunded == 0,
			"moving a paid piece in the reopened board preserves its purchase and refund history")
	_click(board.cancel_button)
	_check(sandbox.ledger.slot_strokes(1)[0].a == Vector2i(5, 4) and sandbox.ledger.purchases == 3,
			"canceling the translation preserves the last committed placement")
	_key(KEY_TAB)
	await process_frame
	_drag(starter, _slot(board, 2))
	_click(board.depart_button)
	_key(KEY_TAB)
	await process_frame
	_check(board._draft.on_board(0) and board._draft.on_board(1) and not board._draft.on_board(2)
			and _has_starter(board._draft.slot_strokes(2)) and sandbox.ledger.balance == balance - 3600,
			"committing a single dock keeps that reserve hidden across reopen while the two weapons remain visible")
	var shaft := _cell(board, Vector2i(0, 3)).lerp(_cell(board, Vector2i(1, 3)), 0.5)
	_drag(shaft, _slot(board, 0))
	_drag(elbow, _slot(board, 1))
	_check(not board._draft.on_board(0) and not board._draft.on_board(1) and not board.depart_button.disabled,
			"storing all the pictures clears the shared canvas while both weapons are still equipped")
	_click(board.depart_button)
	_key(KEY_TAB)
	await process_frame
	_check(board._draft.editing_slot == 0 and board._draft.on_board(0) and not board._draft.on_board(1)
			and not board._draft.on_board(2), "reopening a fully cleared canvas brings back the first equipped weapon")
	_click(board.cancel_button)


func _build_loadout(board: FreeWorkshop) -> void:
	# Start with the free stick in weapon 1. Draw a two-stroke fold on the blank canvas.
	_drag(_cell(board, Vector2i(1, 2)).lerp(_cell(board, Vector2i(2, 2)), 0.5), _slot(board, 1))
	_draw(board, Vector2i(0, 0), Vector2i(3, 0))
	_draw(board, Vector2i(3, 0), Vector2i(3, 2))
	_check(board._draft.editing_slot == 0 and board._draft.slot_strokes(0).size() == 2
			and _has_starter(board._draft.slot_strokes(1)), "drawing on the blank board selects the first free slot")
	_drag(_cell(board, Vector2i(1, 0)).lerp(_cell(board, Vector2i(2, 0)), 0.5), _slot(board, 2))
	_check(board._draft.editing_slot == -1 and board._draft.strokes().is_empty() and board._draft.slot_strokes(2).size() == 2,
			"dragging one stroke of a fold stores the whole two-stroke picture in reserve")
	_draw(board, Vector2i(0, 3), Vector2i(4, 3))
	# The fold bounds span (0,0)..(3,2). Its rounded center is (2,1).
	_drag(_slot(board, 2), _cell(board, Vector2i(2, 4)))
	var restored := board._draft.strokes()
	_check(board._draft.editing_slot == 2 and board._draft.on_board(0) and board._draft.on_board(2)
			and _fold_at(restored, Vector2i(0, 3)) and board._draft.slot_strokes(0).size() == 1
			and board._plan.spent == 3600 and board._plan.refunded == 0,
			"dropping a fold on top of a staff honors its rounded center; overlapping strokes stay separate and each is billed once")
	var staff_tip := _cell(board, Vector2i(3, 3)).lerp(_cell(board, Vector2i(4, 3)), 0.5)
	_tap(staff_tip)
	_check(board._draft.editing_slot == 0 and board._draft.on_board(2),
			"clicking an exposed part of the background staff selects it without hiding the overlapping fold")
	var wing := _cell(board, Vector2i(3, 4)).lerp(_cell(board, Vector2i(3, 5)), 0.5)
	var shift := _cell(board, Vector2i(6, 5)) - _cell(board, Vector2i(3, 4))
	_drag(wing, wing + shift)
	_check(_fold_at(board._draft.slot_strokes(2), Vector2i(3, 4)) and board._draft.slot_strokes(0)[0].a == Vector2i(0, 3)
			and board._draft.on_board(0) and board._draft.on_board(2) and board._plan.spent == 3600,
			"dragging the inactive fold by its line body translates both arms by the grid delta without moving the staff")
	_click(board.undo_button)
	_check(_fold_at(board._draft.slot_strokes(2), Vector2i(0, 3)) and board._draft.on_board(0) and board._draft.on_board(2),
			"undo restores the prior shared-board placement")
	_drag(wing, _slot(board, 2))
	_check(not board._draft.on_board(2) and board._draft.on_board(0) and _fold_at(board._draft.slot_strokes(2), Vector2i(0, 3)),
			"docking just the fold in its own card keeps its stored coordinates and the staff on the board")
	_click(board.undo_button)
	_check(board._draft.on_board(0) and board._draft.on_board(2) and _fold_at(board._draft.slot_strokes(2), Vector2i(0, 3)),
			"undoing a dock restores the visible fold alongside the staff")
	_drag(_slot(board, 2), _cell(board, Vector2i(8, 6)))
	_check(_fold_at(board._draft.slot_strokes(2), Vector2i(5, 4)) and board._draft.on_board(0),
			"a card dropped at the bottom right is clamped as a whole to column eight and row six")
	_drag(_slot(board, 2), _slot(board, 1))
	_check(board._draft.slot_strokes(1).size() == 2 and _has_starter(board._draft.slot_strokes(2))
			and not board.depart_button.disabled, "occupied cards exchange their whole pictures before settlement")
	_click(board.slot_cards[2])
	_check(board._draft.on_board(0) and board._draft.on_board(1) and board._draft.on_board(2) and board._draft.editing_slot == 2,
			"clicking a stored starter adds it alongside both visible weapons")


func _test_formal_run(game: WorkshopGame) -> void:
	game._collect_ink(50)
	game._finish_battle(game.wave)
	await process_frame
	_check(paused and game.phase == WorkshopGame.Phase.WORKSHOP and game.editor.visible
			and game.editor._draft.rules().grid_size == Vector2i(9, 7),
			"the official wave transition opens the same drag interface")
	_build_loadout(game.editor)
	_click(game.editor.depart_button)
	await process_frame
	_check(game.wave == 2 and not paused and game.phase == WorkshopGame.Phase.BATTLE
			and _loadout_committed(game.ledger, game.player.rack),
			"official departure mounts both weapons and preserves the unused starter for later")
	game._finish_battle(game.wave)
	await process_frame
	_check(game.editor.visible and _restored_layout(game.editor),
			"the next official wave workshop restores the shared board and focuses the first weapon")
	paused = false


func _loadout_committed(ledger: WorkshopLedger, rack: WeaponRack) -> bool:
	var weapons := rack.equipped_weapons()
	return weapons.size() == 2 and weapons[0].equipped_form == GridPatternRecognizer.Form.LONG_STICK \
			and weapons[1].equipped_form == GridPatternRecognizer.Form.BEND and ledger.slot_strokes(0).size() == 1 \
			and ledger.slot_strokes(1).size() == 2 and _has_starter(ledger.slot_strokes(2))


func _has_starter(strokes: Array[BoardStroke]) -> bool:
	return strokes.size() == 1 and strokes[0].id == 1 and strokes[0].a == Vector2i(1, 2) and strokes[0].b == Vector2i(3, 2)


func _fold_at(strokes: Array[BoardStroke], origin: Vector2i) -> bool:
	return strokes.size() == 2 and strokes[0].a == origin and strokes[0].b == origin + Vector2i(3, 0) \
			and strokes[1].a == origin + Vector2i(3, 0) and strokes[1].b == origin + Vector2i(3, 2)


func _restored_layout(board: FreeWorkshop) -> bool:
	var draft := board._draft
	return draft.editing_slot == 0 and draft.on_board(0) and draft.on_board(1) and draft.on_board(2) \
			and _fold_at(draft.slot_strokes(1), Vector2i(5, 4)) and _has_starter(draft.slot_strokes(2))


func _draw(board: FreeWorkshop, start: Vector2i, end: Vector2i) -> void:
	_drag(_cell(board, start), _cell(board, end))


func _cell(board: FreeWorkshop, point: Vector2i) -> Vector2:
	return board.grid.get_global_transform_with_canvas() * board.grid.cell_center(point)


func _slot(board: FreeWorkshop, index: int) -> Vector2:
	return board.slot_cards[index].get_global_rect().get_center()


func _drag(start: Vector2, end: Vector2) -> void:
	_motion(start)
	_button(start, true)
	_motion(start.lerp(end, 0.25), MOUSE_BUTTON_MASK_LEFT)
	_motion(end, MOUSE_BUTTON_MASK_LEFT)
	_button(end, false)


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
