extends SceneTree

const START := Vector2i(1, 2)
const END := Vector2i(3, 2)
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
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	var sandbox := current_scene as WeaponSandbox
	_capacity(sandbox.config.board)
	_weight(sandbox.config.board)
	_badge_packing()
	await _editor(sandbox)
	change_scene_to_file("res://scenes/workshop_game.tscn")
	await scene_changed
	await _battle(current_scene as WorkshopGame)
	print("INK SLOT EXPANSION %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _capacity(rules: BoardRules) -> void:
	var ledger := WorkshopLedger.new(rules, START, END)
	var draft := ledger.begin()
	_check(ledger.capacity == Vector2i(2, 4) and draft.capacity == ledger.capacity,
		"defaults preserve the two weapons and four reserves")
	draft.swap_slots(0, 6)
	draft.edit_slot(8)
	draft.store_in(9, 0)
	_check(draft.editing_slot == 0 and not draft.can_undo() and draft.strokes()[0].id == 1,
		"locked slots cannot be selected, exchanged or used as storage")
	_check(draft.expansion_price(true) == 1200 and draft.expansion_price(false) == 400, "independent initial prices")
	draft.expand_slot(false)
	_check(draft.slot_open(8) and not draft.slot_open(6) and not draft.slot_open(9)
			and draft.capacity == Vector2i(2, 5) and draft.expansion_price(false) == 600,
		"reserve expansion does not silently open weapons")
	var rejected := ledger.commit(draft)
	_check(not rejected.committed and rejected.spent == 400 and rejected.balance_after == -400
			and ledger.capacity == Vector2i(2, 4) and ledger.balance == 0, "an unfunded order stays a draft")
	var preview := draft.fork_for_preview()
	preview.expand_slot(true)
	var tentative := ledger.preview_quote(draft, preview)
	_check(tentative.expansion_cost == 1600 and draft.capacity == Vector2i(2, 5), "preview copies both capacity tracks")
	draft.undo()
	_check(draft.capacity == ledger.capacity and not ledger.preview_quote(draft, preview).error.is_empty(),
		"undo removes uncommitted capacity and invalidates previous quotes")
	draft.expand_slot(true)
	ledger.credit(4000)
	_check(not ledger.commit(draft).committed and ledger.capacity == Vector2i(2, 4), "stale purchase cannot use a later credit")
	draft = ledger.begin()
	draft.expand_slot(true)
	draft.expand_slot(false)
	_check(draft.expansion_price(true) == 1800 and ledger.quote(draft).expansion_cost == 1600, "second weapon quote")
	draft.expand_slot(false)
	draft.expand_slot(true)
	var serial := draft.edit_serial
	_check(not draft.expand_slot(true).is_empty() and not draft.expand_slot(false).is_empty()
			and draft.edit_serial == serial and draft.capacity == Vector2i(4, 6), "hard limits do not create undo steps")
	var bought := ledger.commit(draft)
	_check(bought.committed and bought.expansion_cost == 4000 and bought.refunded == 0
			and ledger.balance == 0 and ledger.purchases == 4, "all capacity steps settle together once")
	_check(not ledger.commit(draft).committed and ledger.balance == 0 and ledger.purchases == 4, "repeat commit is inert")
	draft = ledger.begin()
	_check(not draft.can_undo() and ledger.quote(draft).spent == 0 and draft.capacity == Vector2i(4, 6),
		"settled capacity lasts through subsequent boards without new charges")
	draft.swap_slots(0, 9)
	_check(not ledger.commit(draft).committed, "sixth reserve is not an active slot")
	draft.swap_slots(9, 7)
	_check(ledger.commit(draft).committed and ledger.main_slot() == 7 and ledger.strokes()[0].id == 1,
		"the fourth active slot can be the only weapon")
	draft = ledger.begin()
	draft.edit_slot(8)
	draft.append_line(END, Vector2i(3, 3))
	_check(draft.fuse_slots(8, 7, Vector2i.ZERO).is_empty() and draft.editing_slot == 7
			and draft.strokes().size() == 2 and draft.slot_strokes(8).is_empty(), "mixed fusion keeps the active expansion slot")
	draft.undo()
	_check(draft.slot_strokes(7).size() == 1 and draft.slot_strokes(8).size() == 1,
		"undo restores both expanded slots")
	ledger.discard()


func _weight(rules: BoardRules) -> void:
	var weighted := rules.copy()
	# Simulate a heavy registered profile without changing the playable data.
	weighted.slot_weights[&"shape.bend"] = 2
	var ledger := WorkshopLedger.new(weighted, START, END, true)
	ledger.set_sandbox_budget(0, true)
	var draft := ledger.begin()
	draft.edit_slot(1)
	draft.append_line(START, END)
	draft.append_line(END, Vector2i(4, 3))
	var over := ledger.commit(draft)
	_check(not over.committed and over.weapon_weight == 3 and over.error.contains("容量"),
		"unlimited ink cannot bypass weapon weight")
	draft.swap_slots(1, 2)
	_check(ledger.quote(draft).error.is_empty() and draft.slot_weight(2) == 2 and ledger.quote(draft).weapon_weight == 1,
		"one heavy reserve occupies one card and consumes no active weight")
	draft.expand_slot(true)
	draft.swap_slots(2, 6)
	var allowed := ledger.commit(draft)
	_check(allowed.committed and allowed.weapon_weight == 3 and ledger.capacity == Vector2i(3, 4),
		"expansion pays for the heavy item's extra weight, even with one card empty")
	draft = ledger.begin()
	draft.edit_slot(1)
	draft.append_line(START, END)
	_check(ledger.quote(draft).weapon_weight == 4 and not ledger.commit(draft).committed, "stored weights survive reopening")
	draft.undo()
	draft.swap_slots(6, 4)
	_check(ledger.quote(draft).refunded == 0 and ledger.quote(draft).spent == 0, "free transfer never refunds capacity")


func _badge_packing() -> void:
	var grid := WorkshopGrid.new()
	grid.size = Vector2(580, 410)
	grid._dimensions = Vector2i(9, 7)
	var separated := true
	for column: int in [2, 2, 3, 4, 7, 3, 2, 8, 4, 8]:
		var x := grid.cell_center(Vector2i(column, 0)).x
		var rect := grid._free_badge_rect(x, 6.0)
		separated = separated and not grid._badge_overlaps(rect)
		grid._badges[grid._badges.size()] = rect
	_check(separated, "fragmented horizontal gaps spill into an unoccupied row")
	grid.free()


func _editor(sandbox: WeaponSandbox) -> void:
	var editor := sandbox.editor
	var initial_balance := sandbox.ledger.balance
	sandbox._toggle_workshop()
	await process_frame
	_click(editor._slots.expand_reserve)
	await process_frame
	_check(editor._draft.capacity == Vector2i(2, 5) and editor._plan.expansion_cost == 400
			and editor.slot_cards[8].visible and not editor.slot_cards[6].visible, "reserve-only UI exposes the right card")
	_click(editor.undo_button)
	_check(editor.slot_cards.size() == 6 and editor._plan.expansion_cost == 0, "undo returns to the six-card layout")
	await process_frame
	_click(editor._slots.expand_weapon)
	await process_frame
	_click(editor.cancel_button)
	_check(not paused and sandbox.ledger.capacity == Vector2i(2, 4) and sandbox.ledger.purchases == 0,
		"sandbox cancellation keeps capacity, wallet and equipment")
	sandbox._toggle_workshop()
	for i in 2:
		await process_frame
		_click(editor._slots.expand_weapon)
		await process_frame
		_click(editor._slots.expand_reserve)
	await process_frame
	await process_frame
	_check(editor.slot_cards.size() == 10 and editor._slots.expand_weapon.disabled and editor._slots.expand_reserve.disabled,
		"both tracks stop at ten cards")
	if editor.slot_cards.size() != 10:
		sandbox._cancel()
		return
	for i in range(1, 10):
		_click(editor.slot_cards[i])
		editor._edit_line(START, END)
		_check(editor._draft.editing_slot == i and editor.slot_cards[i].get_global_rect().end.y < editor.depart_button.global_position.y,
			"every card in expanded layout remains clickable %d" % i)
	_check(editor.grid._badges.size() == 10 and editor._plan.spent == 11200 and editor._wallet.text.contains("含扩容 40"),
		"ten coincident drawings, nine charged strokes, four expansion fees")
	for i in 10:
		_tap(editor.grid.get_global_transform_with_canvas() * editor.grid._badges[i].get_center())
		_check(editor._draft.editing_slot == i, "individually selectable overlapping tag %d" % i)
	_click(editor.depart_button)
	_check(sandbox.player.rack.equipped_weapons().size() == 4 and sandbox.ledger.capacity == Vector2i(4, 6)
			and sandbox.ledger.balance == initial_balance - 11200, "sandbox settles once and mounts only the active four")
	sandbox._toggle_workshop()
	_check(editor._plan.spent == 0 and editor.slot_cards.size() == 10, "reopened expanded sandbox carries all cards")
	sandbox._cancel()


func _battle(game: WorkshopGame) -> void:
	game.ledger.credit(5400)
	game._finish_battle(1)
	var draft := game.editor._draft
	draft.expand_slot(true)
	draft.expand_slot(true)
	for i in [1, 6, 7]:
		draft.edit_slot(i)
		game.editor._edit_line(START, END)
	var previews := game.editor.equipped_attacks(draft)
	var before := game.ledger.balance
	game._depart(draft)
	var equipped := game.player.rack.equipped_weapons()
	_check(equipped.size() == 4 and before - game.ledger.balance == 5400 and "浮 4" in game.hud.workshop_status,
		"four formal weapons and exact combined charge on wave two")
	if equipped.size() != 4:
		paused = false
		return
	var origins := []
	for i in 4:
		_check(equipped[i].attack == previews[i] and equipped[i].position not in origins,
			"each socket has its own origin and preview snapshot %d" % i)
		origins.append(equipped[i].position)
	game._next_spawn = game.config.waves[game.wave - 1].spawns.size()
	game._spawn_enemy_at(&"enemy.dot", game.player.global_position + Vector2(45, 0), 0.0)
	var enemy := game.enemies.get_child(-1) as InkEnemy
	enemy.set_physics_process(false)
	enemy.health.maximum = 500
	enemy.health.current = 500
	var hits: Array[int] = []
	var hit_by: Array[WorkshopWeapon] = []
	enemy.health.damaged.connect(func(_amount: float): hits.append(Engine.get_physics_frames()))
	for i in 36:
		await physics_frame
		for weapon in equipped:
			if weapon not in hit_by and weapon._hitbox.hits.has(enemy.hurtbox.get_instance_id()):
				hit_by.append(weapon)
	_check(hits.size() >= 4 and hits[0] < hits[1] and hits[1] < hits[2] and hits[2] < hits[3],
		"four identical staves make independent contacts on staggered frames: %s" % [hits])
	for weapon in equipped:
		_check(weapon in hit_by, "contact resolved independently per weapon")
	game._finish_battle(2)
	draft = game.editor._draft
	for i in [0, 1, 6]:
		draft.swap_slots(i, 2 + WorkshopDraft.WEAPON_SLOTS.find(i))
	game.editor._refresh()
	game._depart(draft)
	_check(game.player.rack.equipped_weapons().size() == 1 and game.ledger.main_slot() == 7
			and game.player.rack.main_hand.position == Vector2.ZERO, "empty lower slots promote the last survivor to main hand")


func _click(control: Control) -> void:
	_tap(control.get_global_rect().get_center())


func _tap(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)
