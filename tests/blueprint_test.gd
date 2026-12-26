extends SceneTree

const Book = preload("res://scripts/blueprints/blueprint_book.gd")
const Planner = preload("res://scripts/blueprints/blueprint_planner.gd")
const FORMAL = preload("res://scenes/workshop_game.tscn")

var checks := 0
var failures := 0
var path := "user://blueprints-test-%d.json" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failures += 1


func _run() -> void:
	var game := _start()
	_test_plans(game.config.board)
	_test_retry(game.config.board)
	await _test_unlock(game)
	game.queue_free()
	await process_frame
	game = _start()
	await _test_page(game)
	await _test_block(game)
	game.queue_free()
	await process_frame
	paused = false
	change_scene_to_file("res://scenes/weapon_sandbox.tscn")
	await scene_changed
	var sandbox := current_scene as WeaponSandbox
	sandbox._toggle_workshop()
	sandbox.editor._open_blueprints()
	_check(sandbox.editor.blueprints == null and not sandbox.editor.blueprint_button.visible
			and not sandbox.editor.blueprint_page.visible, "no book, UI, or persistence in the sandbox")
	DirAccess.remove_absolute(path)
	print("INK BLUEPRINT %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _start() -> WorkshopGame:
	paused = false
	var game := FORMAL.instantiate() as WorkshopGame
	game.blueprint_path = path
	root.add_child(game)
	game._next_spawn = game.config.waves[0].spawns.size()
	return game


func _test_plans(board: BoardRules) -> void:
	var file := path + ".plans"
	var book := Book.new(board, file)
	var ledger := WorkshopLedger.new(board, Vector2i(3, 2), Vector2i(5, 2))
	var draft := ledger.begin()
	draft.edit_slot(1)
	_check(book.entries() == [Book.STARTER] and not FileAccess.file_exists(file), "only starter is visible by default")
	_check(Planner.plan(book, &"blueprint.hammer", ledger, draft).preview == null, "cannot reproduce a locked blueprint")
	var short := Planner.plan(book, Book.STARTER, ledger, draft)
	_check(short.label == "墨不足" and not short.check(ledger, draft, true).is_empty()
			and draft.strokes().is_empty(), "negative balances can be previewed but not applied")
	ledger.credit(50000)
	draft = ledger.begin()
	draft.edit_slot(1)
	var extended := Planner.plan(book, Book.STARTER, ledger, draft, &"pattern.line_extended")
	_check(extended.quote.match_result.form == GridPatternRecognizer.Form.LONG_STICK
			and extended.quote.spent == board.structure_cost(Vector2i.ZERO, Vector2i(4, 0)),
			"the starter also offers an extended staff with its full hand-drawn price")
	_check(Planner.plan(book, Book.STARTER, ledger, draft, &"pattern.fish").preview == null,
			"the variant selector cannot request a different locked weapon")
	for rule in board.patterns:
		_check(not rule.blueprint_id.is_empty(), "named rule has a stable discovery key " + rule.id)
	for id in book.rules:
		book.record(id)
		var plan := Planner.plan(book, id, ledger, draft)
		_check(plan.label == "可新画" and plan.check(ledger, draft, false).is_empty(), "empty slot " + id)
		if plan.preview == null:
			continue
		var before := ledger.balance
		for line in book.rules[id].example(board.grid_size):
			draft.append_stroke(line)
		_check(plan.quote.spent == ledger.quote(draft).spent and plan.quote.match_result.blueprint_id == id,
				"same quote and identity as hand drawing " + id)
		draft = ledger.begin()
		draft.edit_slot(1)
		var error := draft.draw_batch(plan.added, false)
		_check(error.is_empty() and ledger.quote(draft).spent == plan.quote.spent and ledger.balance == before
				and draft.undo() and draft.strokes().is_empty(), "one undo restores blank slot " + id)
	var vertical := BoardStroke.new(0, Vector2i(7, 3), Vector2i(7, 4))
	draft.append_stroke(vertical)
	draft.thicken(draft.strokes()[0].id)
	ledger.commit(draft)
	draft = ledger.begin()
	draft.edit_slot(1)
	var old := draft.strokes()[0]
	var plan := Planner.plan(book, Book.STARTER, ledger, draft)
	_check(plan.label == "可补齐" and plan.added.size() == 1 and plan.quote.spent == board.stroke_cost(vertical)
			and plan.quote.refunded == 0, "rotated subset only pays for uncovered length")
	var kept := plan.preview.strokes()[0]
	_check(kept.id == old.id and kept.paid_black_ink == old.paid_black_ink and kept.thickness == 1,
			"partial coverage keeps identity, historical price and reinforcement")
	draft.append_line(Vector2i.ZERO, Vector2i(8, 6))
	_check(not plan.check(ledger, draft, true).is_empty(), "an edit invalidates a stale plan")
	plan = Planner.plan(book, Book.STARTER, ledger, draft)
	_check(plan.replacing and not plan.check(ledger, draft, false).is_empty() and plan.check(ledger, draft, true).is_empty()
			and plan.quote.lost_thickened_strokes == 1, "conflict requires confirmation and warns about lost thickness")
	draft.edit_slot(2)
	draft.append_line(Vector2i(0, 1), Vector2i(2, 1))
	ledger.commit(draft)
	draft = ledger.begin()
	draft.edit_slot(2)
	var paid_id := draft.strokes()[0].id
	draft.erase(paid_id)
	plan = Planner.plan(book, Book.STARTER, ledger, draft)
	_check(plan.preview.strokes()[0].id == paid_id and plan.quote.spent == 0 and plan.quote.refunded == 0,
			"cheapest placement restores an off-center erased historical stroke")
	var gap: Array[BoardStroke] = []
	var valid := Planner._subtract([BoardStroke.new(0, Vector2i.ZERO, Vector2i(4, 0))],
			[BoardStroke.new(1, Vector2i.RIGHT, Vector2i(3, 0))], gap)
	_check(valid and gap.size() == 2 and gap[0].b == Vector2i.RIGHT and gap[1].a == Vector2i(3, 0),
			"partial line in the middle leaves two disjoint additions")
	for id in [&"blueprint.eye", &"blueprint.bow"]:
		draft = ledger.begin()
		draft.edit_slot(3)
		for line in book.rules[id].example(board.grid_size):
			if line.kind != BoardStroke.Kind.LINE:
				draft.append_stroke(line)
		plan = Planner.plan(book, id, ledger, draft)
		_check(plan.label == "可补齐" and plan.added.size() == book.rules[id].template_edges.size() - 1,
				"coincident curve is retained for " + id)
	var limited := board.copy()
	limited.stroke_limit = 1
	var small := WorkshopLedger.new(limited, Vector2i.ZERO, Vector2i.RIGHT)
	_check(Planner.plan(book, &"blueprint.eye", small, small.begin()).preview == null,
			"reproduction cannot bypass the cap")
	DirAccess.remove_absolute(file)


func _test_retry(board: BoardRules) -> void:
	var file := path + ".retry"
	var output := FileAccess.open(file, FileAccess.WRITE)
	output.store_string("{")
	output.close()
	var book := Book.new(board, file)
	var events: Array[StringName] = []
	book.discovered.connect(func(id: StringName): events.append(id))
	book.record(&"blueprint.fish")
	_check(not book.issue.is_empty() and not book.knows(&"blueprint.fish") and events.is_empty()
			and FileAccess.get_file_as_string(file) == "{", "unreadable saves are not overwritten or announced")
	DirAccess.remove_absolute(file)
	_check(book.retry() and book.issue.is_empty() and book.knows(&"blueprint.fish"), "retry after resolving a save failure")
	book.record(&"blueprint.fish")
	book.record(&"")
	_check(events == [&"blueprint.fish"], "duplicate hits and fallbacks award nothing extra")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	_check(saved.size() == 2 and saved.discovered == ["blueprint.fish"], "only version and stable IDs are saved")
	DirAccess.remove_absolute(file)


func _test_unlock(game: WorkshopGame) -> void:
	game.ledger.credit(20000)
	game._finish_battle(1)
	var board := game.editor
	var book := game.blueprints
	var ids := [&"blueprint.triangle_tip", &"blueprint.cane", &"blueprint.fish"]
	for i in ids.size():
		board._draft.edit_slot(i)
		for stroke in board._draft.strokes():
			board._erase(stroke.id)
		for stroke in book.rules[ids[i]].example(game.config.board.grid_size):
			board._edit_curve(stroke)
	_check(book.entries() == [Book.STARTER], "drawing, recognizing and previewing do not unlock")
	board._request_departure()
	game._next_spawn = game.config.waves[1].spawns.size()
	_check(game.phase == WorkshopGame.Phase.BATTLE and book.entries() == [Book.STARTER], "equipping is not a hit")
	var target := _target(game, 165)
	target.health.immunity_left = 3
	await _ticks(60)
	_check(book.entries() == [Book.STARTER], "shots and fields against immune targets do not count")
	target.health.immunity_left = 0
	await _ticks(90)
	_check(target.health.current < 1000 and book.knows(ids[0]) and book.knows(ids[1]),
			"real projectile and area damage discover both weapons")
	_check(not book.knows(ids[2]) and not book.knows(&"blueprint.triangle_wide"),
			"reserve and unused triangle variant stay locked")
	game.player.health.take_damage(9999)
	_check(game.finished and Book.new(game.config.board, path).entries() == book.entries(),
			"losing preserves successful discoveries immediately")


func _test_page(game: WorkshopGame) -> void:
	game.ledger.credit(15000)
	game._finish_battle(1)
	await process_frame
	var board := game.editor
	var page := board.blueprint_page
	var before := game.ledger.balance
	_click(board.blueprint_button)
	await process_frame
	_check(page.visible and page._buttons.get_child_count() == 3, "new game opens a discovered-only page")
	_click(page._variants.get_child(1))
	_check(page._title.text == "接长长棍" and page._plan.label == "可补齐" and page._plan.quote.spent == 800,
			"the second staff template charges only for extending the existing two cells")
	_click(page._buttons.get_child(1))
	_check(page._plan.label == "可补齐" and paused, "rotated triangle picks up the starter")
	_click(page._apply)
	await process_frame
	_check(not page.visible and board._resolved.form == GridPatternRecognizer.Form.TIP_TRIANGLE
			and game.ledger.balance == before, "UI applies to the original draft without charging")
	board._undo()
	_check(board._draft.strokes().size() == 1, "one undo removes the entire operation")
	board._edit_line(Vector2i.ZERO, Vector2i(8, 6))
	var serial := board._draft.edit_serial
	_click(board.blueprint_button)
	await process_frame
	_click(page._apply)
	_check(page.visible and page._confirmed and board._draft.edit_serial == serial, "first replacement click cannot erase")
	_click(page._back)
	_check(not page.visible and board._draft.edit_serial == serial, "cancel preserves draft")
	_click(board.blueprint_button)
	await process_frame
	_click(page._apply)
	_click(page._apply)
	_check(not page.visible and board._draft.strokes().size() == 3 and board._draft.undo()
			and board._draft.strokes().size() == 2, "confirmed replacement can also be undone")


func _test_block(game: WorkshopGame) -> void:
	var board := game.editor
	var id := &"blueprint.umbrella"
	var lines := game.blueprints.rules[id].example(game.config.board.grid_size)
	board._draft.draw_batch(lines, true)
	board._refresh()
	board._request_departure()
	game._next_spawn = game.config.waves[1].spawns.size()
	var target := _target(game, 55)
	target.health.immunity_left = 3
	await _ticks(11)
	_check(game.combat_weapon._guard != null and not game.blueprints.knows(id), "opening a guard alone does not count")
	var shot := WorkshopWeapon.PROJECTILE.instantiate() as InkProjectile
	shot.position = game.player.position + Vector2(155, 0)
	shot.setup(Vector2.LEFT, 600, 300, 10, 0, 1, true, InkArt.RED)
	game.shots.add_child(shot)
	await _ticks(8)
	_check(not is_instance_valid(shot) and game.blueprints.knows(id) and target.health.current == 1000,
			"a real block counts even without any attack damage")


func _target(game: WorkshopGame, distance: float) -> InkEnemy:
	game._spawn_enemy_at(&"enemy.dot", game.player.global_position + Vector2.RIGHT * distance, 0.0)
	var enemy := game.enemies.get_child(-1) as InkEnemy
	enemy.health.maximum = 1000
	enemy.health.current = 1000
	enemy.set_physics_process(false)
	return enemy


func _click(button: Control) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_transform_with_canvas() * (button.size * 0.5)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame
