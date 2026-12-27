extends SceneTree

const House = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")
const Deployed = preload("res://scripts/combat/inkhouse.gd")
const Book = preload("res://scripts/blueprints/blueprint_book.gd")
const TRIAL = preload("res://scenes/inkhouse_trial.tscn")
const FORMAL = preload("res://scenes/workshop_game.tscn")
const Form = GridPatternRecognizer.Form

var checks := 0
var failures := 0
var path := "user://inkhouse-tests-%d.json" % Time.get_ticks_usec()
var config: WorkshopSliceConfig


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	config = ContentCatalog.current().workshop_slice()
	_gates()
	_accounting()
	_capacity()
	await _trial()
	await _review()
	await _play()
	await _menu()
	DirAccess.remove_absolute(path)
	print("INK INKHOUSE %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _ledger(wave := 10, color := 2, black := 40000, sandbox := false) -> WorkshopLedger:
	var result := WorkshopLedger.new(config.board, config.starter_from, config.starter_to, sandbox)
	result.credit(black)
	result.credit_color(color)
	result.prepare_wave(wave)
	return result


func _shape(draft: WorkshopDraft, slot: int, form: Form) -> void:
	draft.edit_slot(slot)
	for rule in config.board.patterns:
		if rule.form == form:
			_check(draft.draw_batch(rule.example(config.board.grid_size), true).is_empty(), "prepare " + rule.id)
			return
	_check(false, "missing ingredient")


func _pair(ledger: WorkshopLedger) -> WorkshopDraft:
	var draft := ledger.begin()
	_shape(draft, 0, Form.TIP_TRIANGLE)
	_shape(draft, 1, Form.SQUARE)
	return draft


func _gates() -> void:
	var drawing := House.outline(config.board.grid_size)
	_check(GridPatternRecognizer.recognize(drawing, config.board).form != Form.INKHOUSE, "no single-frame shortcut")
	for ledger in [_ledger(9), _ledger(10, 1), _ledger(10, 2, 100), _ledger(10, 2, 40000, true)]:
		var draft := _pair(ledger)
		var before := draft.edit_serial
		_check(not ledger.stage_house(draft, 0, 1).is_empty() and draft.edit_serial == before
				and not draft.is_house(0), "wave, color, black and sandbox gates are side-effect free")
	var ledger := _ledger()
	var draft := _pair(ledger)
	_check(not ledger.stage_house(draft, 0, 0).is_empty() and not ledger.stage_house(draft, 0, 2).is_empty(),
			"cannot borrow one item twice or use an empty slot")
	_shape(draft, 1, Form.RECTANGLE)
	_check(not ledger.stage_house(draft, 1, 0).is_empty(), "a non-square rectangle is not a shield ingredient")
	_shape(draft, 1, Form.SQUARE)
	ledger.credit(1)
	_check(not ledger.stage_house(draft, 0, 1).is_empty(), "cannot apply a stale preview")


func _accounting() -> void:
	var ledger := _ledger()
	var draft := _pair(ledger)
	var price := ledger.quote(draft).spent
	var balance := ledger.balance
	var preview := ledger.preview_house(draft, 1, 0)
	_check(preview.error.is_empty() and preview.spent == price and preview.refunded == 0 and preview.color_spent == 2
			and ledger.balance == balance and ledger.color_ink == 2, "fresh ingredients incur full pencil price at departure")
	_check(ledger.stage_house(draft, 0, 1).is_empty() and draft.is_house(0) and draft.slot_strokes(1).is_empty(),
			"two complete instances become one staged house")
	_check(draft.undo() and draft.recognized_slot(0).form == Form.TIP_TRIANGLE and draft.recognized_slot(1).form == Form.SQUARE
			and ledger.color_ink == 2, "undo restores the exact pair at no charge")
	draft.edit_slot(1)
	var key := draft.strokes()[0].id
	draft.thicken(key)
	draft.thicken(key)
	_check(ledger.commit(draft).committed, "commit paid and reinforced materials")
	balance = ledger.balance
	var starter_id := ledger.slot_strokes(0)[0].id
	draft = ledger.begin()
	_check(ledger.stage_house(draft, 0, 1).is_empty(), "stage paid materials")
	ledger.discard()
	_check(ledger.balance == balance and ledger.color_ink == 2 and ledger.slot_strokes(0)[0].id == starter_id
			and ledger.slot_strokes(1)[0].thickness == 2, "cancel restores IDs and levels")
	draft = ledger.begin()
	ledger.stage_house(draft, 0, 1)
	var quote := ledger.quote(draft)
	_check(quote.weapon_weight == 2 and quote.spent == 0 and quote.refunded == 0 and quote.lost_thickened_strokes == 0
			and quote.match_result.thickness == 1, "weight equals inputs, max level halved, no refund")
	var attack := WorkshopAttack.resolve(config, quote.match_result, draft.strokes())
	_check(attack.damage == 22 and attack.widths.size() == 6 and attack.endpoints.size() == 12,
			"inherited level and contour reach the attack snapshot")
	var committed := ledger.commit(draft)
	_check(committed.committed and ledger.balance == balance and ledger.color_ink == 0 and ledger.slot_strokes(1).is_empty()
			and ledger.recognize().form == Form.INKHOUSE, "two color charged once and only the house persists")
	_check(not ledger.commit(draft).committed, "no duplicate departure")
	ledger.credit_color(2)
	draft = ledger.begin()
	_check(draft.is_house(0) and not draft.erase(draft.strokes()[0].id) and not draft.thicken(draft.strokes()[0].id).is_empty()
			and not draft.append_line(Vector2i.ZERO, Vector2i.RIGHT).is_empty(), "house cannot be split or painted over")
	_check(not draft.draw_batch(draft.strokes(), true).is_empty() and ledger.quote(draft).refunded == 0,
			"zero refundable value and no bypass via batch drawing")
	_shape(draft, 2, Form.WIDE_TRIANGLE)
	_shape(draft, 3, Form.SQUARE)
	_check(not ledger.stage_house(draft, 2, 3).is_empty() and not draft.fusion_error(0, 2, Vector2i.ZERO).is_empty(),
			"the single recipe use persists even with fresh color and ingredients")


func _capacity() -> void:
	var ledger := _ledger()
	var draft := ledger.begin()
	_shape(draft, 2, Form.WIDE_TRIANGLE)
	_shape(draft, 3, Form.SQUARE)
	_check(ledger.stage_house(draft, 2, 3).is_empty() and draft.is_house(2) and ledger.quote(draft).weapon_weight == 1,
			"a crafted reserve takes one drawing, either triangle qualifies")
	draft.swap_slots(2, 1)
	var quote := ledger.quote(draft)
	_check(quote.weapon_weight == 3 and not quote.error.is_empty() and not ledger.commit(draft).committed
			and ledger.color_ink == 2 and ledger.balance == 40000, "heavy oversubscription cannot charge partially")
	draft.expand_slot(true)
	_check(ledger.commit(draft).committed and ledger.capacity.x == 3 and ledger.color_ink == 0,
			"expansion and crafting settle together")
	draft = ledger.begin()
	draft.swap_slots(1, 3)
	_check(ledger.quote(draft).weapon_weight == 1 and ledger.quote(draft).spent == 0 and ledger.commit(draft).committed
			and ledger.recognized_slot(3).form == Form.INKHOUSE, "a committed house can be stored without double billing")


func _start(scene: PackedScene) -> WorkshopGame:
	paused = false
	var game := scene.instantiate() as WorkshopGame
	game.blueprint_path = path
	root.add_child(game)
	return game


func _trial() -> void:
	var game := _start(TRIAL)
	await process_frame
	var board := game.editor
	var page := board.house_page
	_check(paused and board.visible and board.house_button.visible and game.ledger.next_wave == 10
			and game.ledger.slot_strokes(0)[0].paid_black_ink > 0, "paid trial pair and actual wave-ten gate")
	_click(board.house_button)
	await process_frame
	_check(page.visible and not page._confirm.disabled and game.ledger.color_ink == 2, "auto-select existing ingredients")
	_click(page._back)
	_check(not page.visible and not board._draft.is_house(0), "preview cancellation changes nothing")
	_click(board.house_button)
	await process_frame
	_click(page._confirm)
	_check(not page.visible and board._resolved.form == Form.INKHOUSE and not game.blueprints.knows(House.BLUEPRINT),
			"assembly alone gives no discovery")
	board._undo()
	_check(not board._draft.is_house(0) and not board._draft.slot_strokes(1).is_empty(), "UI undo restores two slots")
	_click(board.house_button)
	await process_frame
	_click(page._confirm)
	await process_frame
	_click(board.depart_button)
	_check(not paused and game.wave == 10 and game.ledger.color_ink == 0 and game.combat_weapon.attack.form == Form.INKHOUSE,
			"real departure starts the one-wave encounter")
	game._next_spawn = game.config.waves[-1].spawns.size()
	await _ticks(24)
	_check(_houses(game).is_empty(), "standing still never spawns a house")
	Input.action_press("move_right")
	await _ticks(64)
	Input.action_release("move_right")
	var houses := _houses(game)
	_check(houses.size() == 1 and not game.blueprints.knows(House.BLUEPRINT), "movement casts without discovering on creation")
	if houses.is_empty():
		return
	var placed: Deployed = houses[0]
	var center := placed.global_position
	var incoming := _hostile(game, center)
	await _ticks(9)
	_check(not is_instance_valid(incoming) and game.blueprints.knows(House.BLUEPRINT), "a real blocked projectile discovers the recipe")
	var second := _hostile(game, center)
	await _ticks(9)
	_check(is_instance_valid(second) and second.global_position.x > center.x, "one house intercepts exactly one projectile")
	game._spawn_enemy_at(&"enemy.dot", center - Vector2(120, 0), 0.0)
	var enemy := game.enemies.get_child(-1) as InkEnemy
	enemy.health.maximum = 1000
	enemy.health.current = 1000
	enemy.set_physics_process(false)
	await _ticks(4)
	var shots := game.shots.get_children().filter(func(node: Node): return node is InkProjectile and not node.hostile)
	_check(shots.size() == 3 and placed.global_position == center, "stationary house launches a three-way volley")
	await _ticks(17)
	_check(enemy.health.current < 1000, "door volley can damage a real target")
	await _ticks(145)
	_check(_houses(game).is_empty(), "temporary deployable expires")
	game._finish_battle(10)
	_check(game.finished and Book.new(config.board, path).knows(House.BLUEPRINT), "recipe is retained on disk")
	game.queue_free()
	await process_frame


func _review() -> void:
	var game := _start(FORMAL)
	game._finish_battle(1)
	await process_frame
	var board := game.editor
	_check(not board.house_button.visible and game.ledger.next_wave == 2, "no trial materials or craft button in normal waves")
	_click(board.blueprint_button)
	await process_frame
	_click(board.blueprint_page._buttons.get_child(-1))
	await process_frame
	_check(board.house_page.visible and board.house_page._confirm.disabled and "10" in board.house_page._status.text,
			"an unlocked recipe can be read but does not bypass the wave threshold")
	game.queue_free()
	await process_frame


func _play() -> void:
	var game := _start(TRIAL)
	var board := game.editor
	board._open_house()
	board.house_page._accept()
	board._request_departure()
	var max_count := 0
	var directions := ["move_right", "move_down", "move_left", "move_up"]
	for i in 24:
		var action: StringName = directions[i % 4]
		Input.action_press(action)
		for t in 60:
			await physics_frame
			max_count = maxi(max_count, _houses(game).size())
			if game.finished:
				break
		Input.action_release(action)
		if game.finished:
			break
	print("Inkhouse trial %.2fs, %d kills, %.0f HP, %d houses at once" % [game.elapsed, game.kills, game.player.health.current, max_count])
	_check(max_count == 2 and game.finished and game.shots.get_child_count() == 0 and game.kills > 0,
			"fixed trial can finish, cap two houses and clear all effects")
	game.queue_free()
	await process_frame
	paused = false


func _menu() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene as InkMainMenu
	_click(menu.house_button)
	await process_frame
	var trial := current_scene as WorkshopGame
	_check(trial != null and trial.inkhouse_trial and trial.editor.visible and paused, "menu opens the isolated trial")


func _houses(game: WorkshopGame) -> Array:
	return game.shots.get_children().filter(func(node: Node): return node is Deployed)


func _hostile(game: WorkshopGame, center: Vector2) -> InkProjectile:
	var bolt := WorkshopWeapon.PROJECTILE.instantiate() as InkProjectile
	bolt.position = center - Vector2(60, 0)
	bolt.setup(Vector2.RIGHT, 600, 180, 10, 0, 1, true, InkArt.RED)
	game.shots.add_child(bolt)
	return bolt


func _click(button: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_transform_with_canvas() * (button.size * 0.5)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
