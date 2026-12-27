extends SceneTree

const Picker = preload("res://scripts/ui/pattern_picker.gd")
const FORMAL := preload("res://scenes/workshop_game.tscn")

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
	var game := FORMAL.instantiate() as WorkshopGame
	game.blueprint_path = "user://pattern-picker-%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	game._finish_battle(1)
	await process_frame
	await _reference(game)
	paused = false
	game.queue_free()
	await process_frame
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	await _sandbox(current_scene as WeaponSandbox)
	print("INK PATTERN PICKER %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _reference(game: WorkshopGame) -> void:
	var board := game.editor
	var picker := board.example_picker
	var rules := game.config.board.patterns
	var draft := board._draft
	var editing := draft.edit_serial
	var balance := game.ledger.balance
	var discovered := game.blueprints.entries()
	_click(board.example_entry)
	await process_frame
	await process_frame
	_check(picker.visible and picker.matches.size() == rules.size() and board.example_menu.item_count == rules.size() + 1,
		"every rule is browsable, including basic weapons")
	_check(not picker.load_button.visible and not board.example_button.visible and not board.grid.is_visible_in_tree(),
		"formal gallery only traces and hides the underlying controls")
	_check(rules[board.example_menu.get_item_id(1)].form == WorkshopForms.Form.STAR, "legacy sketch index")
	if not picker.visible:
		return
	picker._choose(true)
	board._open_blueprints()
	board._request_departure()
	_check(picker.visible and not board.blueprint_page.visible and game.phase == WorkshopGame.Phase.WORKSHOP,
		"no draft replacement, second modal or premature departure")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = picker.cards[0].get_global_rect().get_center()
	wheel.global_position = wheel.position
	wheel.pressed = true
	root.push_input(wheel, true)
	wheel.pressed = false
	root.push_input(wheel, true)
	_check(picker.page == 1 and picker.selected == Picker.PAGE_SIZE, "scroll wheel over a thumbnail turns one page")
	_click(picker._previous)
	await process_frame
	var browsed := {}
	for page in ceili(float(rules.size()) / Picker.PAGE_SIZE):
		if page > 0:
			_click(picker._next)
			await process_frame
		for card in picker.cards:
			if not card.visible:
				continue
			_click(card)
			browsed[rules[picker.selected].id] = true
	_check(browsed.size() == rules.size() and picker._next.disabled, "all pages expose distinct clickable previews")
	for category in range(1, picker.tabs.size()):
		_click(picker.tabs[category])
		_check(not picker.matches.is_empty() and picker.page == 0, "filter resets pagination")
		for i in picker.matches:
			var entry := picker._examples[i]
			_check(entry.strokes.size() <= 3 if category == 4 else entry.group == category, "only matching templates appear")
	_click(picker.tabs[0])
	_search(picker, "  弓箭  ")
	await process_frame
	_check(picker.selected >= 0 and rules[picker.selected].form == WorkshopForms.Form.BOW, "trimmed Chinese title search")
	_click(picker._steps.back())
	_check(picker._step == 0 and "三点弧" in picker._coordinates.text and "→" in picker._coordinates.text,
		"stepper describes all three arc control points")
	_click(picker.trace_button)
	await process_frame
	_check(not picker.visible and board.example_clear.visible and board.grid.guide_lines.size() == 3
			and not board.example_button.visible and "弧经过" in board.example_cost.text, "tracing returns the correct guide")
	var selected := board.example_menu.get_selected_id()
	board._load_example()
	_click(board.example_entry)
	await process_frame
	_check(picker.selected == selected and picker.page == floori(float(selected) / Picker.PAGE_SIZE),
		"reopening returns to the traced item and page")
	_search(picker, "不存在的画法")
	_check(picker.matches.is_empty() and picker.selected < 0 and not picker.trace_button.is_visible_in_tree(), "empty search cannot apply a hidden result")
	_search(picker, "穿透")
	_check(not picker.matches.is_empty(), "combat summary search")
	_key(KEY_ESCAPE)
	_check(not picker.visible and board.example_menu.get_selected_id() == selected, "escape preserves the previous guide")
	await process_frame
	_click(board.example_clear)
	_check(board.grid.guide_lines.is_empty() and not board.example_clear.visible, "remove just the tracing layer")
	_check(draft.edit_serial == editing and not draft.can_undo() and game.ledger.balance == balance
			and game.blueprints.entries() == discovered, "no ink, edits or progression from browsing and tracing")


func _sandbox(game: WeaponSandbox) -> void:
	game._toggle_workshop()
	await process_frame
	var board := game.editor
	var picker := board.example_picker
	_click(board.slot_cards[2])
	board._edit_line(Vector2i(2, 1), Vector2i(3, 1))
	var previous := board._draft.strokes()
	var price := board._plan.spent
	_click(board.example_entry)
	await process_frame
	_search(picker, "pattern.hammer")
	await process_frame
	_check(picker.visible and picker.load_button.visible and picker.matches.size() == 1, "sandbox can load a basic weapon")
	_click(picker.load_button)
	await process_frame
	_check(not picker.visible and board._draft.editing_slot == 2 and board._resolved.form == WorkshopForms.Form.HAMMER
			and board.grid.guide_lines.is_empty() and board._draft.slot_strokes(0)[0].id == 1, "replace only the selected reserve drawing")
	_click(board.undo_button)
	_check(board._draft.strokes().size() == previous.size() and board._draft.strokes()[0].same_path(previous[0])
			and board._plan.spent == price, "one undo restores the original ink and cost")
	_click(board.example_entry)
	await process_frame
	game._cancel()
	_check(not picker.visible and not paused and game.ledger.slot_strokes(2).is_empty(), "cancel closes both layers and forgets edits")


func _search(picker: Picker, query: String) -> void:
	picker.search.text = query
	picker.search.text_changed.emit(query)


func _click(control: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.pressed = pressed
		event.keycode = key
		root.push_input(event, true)
