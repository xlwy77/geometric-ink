extends "res://tests/workshop_run_test.gd"

## Replay a saving route with the same movement policy as the four-wave
## integration test. No injected enemies, pickups, credits or free drawings.
const PILOT_PERIOD := 6
var _profile := "user://catalog-budget-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _balances: Array[int] = []
var _priced := 0
var _highest := 0
var _chosen: WorkshopPatternRule


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var game := preload(SCENE).instantiate() as WorkshopGame
	game.blueprint_path = _profile
	root.add_child(game)
	_check(not game.inkhouse_trial and game.ledger.balance == 0 and game.config.waves.size() == 4,
		"the formal four-wave route starts without bonus ink")
	for tick in 5600:
		if game.finished:
			break
		if game.phase == WorkshopGame.Phase.WORKSHOP:
			_drive(Vector2.ZERO)
			_visit(game)
			if _failures > 0:
				break
		elif tick % PILOT_PERIOD == 0:
			_drive(_pilot(game))
		await physics_frame
	_drive(Vector2.ZERO)
	_check(_balances.size() == 3 and _priced == game.config.board.patterns.size() and _priced >= 56,
		"all templates are affordable on one uninterrupted route to the third workshop")
	_check(game.finished and game.wave == 4 and game.result.heading.text == "试笔完成",
		"the most expensive purchase survives the fourth wave")
	print("CATALOG BUDGET centi-ink=%s affordable=%d highest=%s price=%s kills=%d hp=%.0f" % [
		_balances, _priced, _chosen.id if _chosen else &"", BoardRules.format_ink(_highest),
		game.kills, game.player.health.current])
	paused = false
	game.queue_free()
	await process_frame
	if FileAccess.file_exists(_profile):
		DirAccess.remove_absolute(_profile)
	print("INK CATALOG BUDGET %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _visit(game: WorkshopGame) -> void:
	var ledger := game.ledger
	var before := ledger.balance
	_balances.append(before)
	_check(game.wave == _balances.size() and ledger.purchases == 0 and ledger.slot_strokes(1).is_empty()
		and game.combat_weapon.equipped_form == WorkshopForms.Form.STICK,
		"save every drop and fight only with the free stick until the final workshop")
	if game.wave < 3:
		game.editor._request_departure()
		_check(not paused and ledger.balance == before, "unchanged loadout costs nothing")
		return
	var draft := game.editor._draft
	var board := game.config.board
	for rule in board.patterns:
		var trial := draft.fork_for_preview()
		trial.edit_slot(1)
		var lines := rule.example(board.grid_size)
		var error := trial.draw_batch(lines, false)
		var quote := ledger.preview_quote(draft, trial)
		var valid := error.is_empty() and quote.error.is_empty() and quote.spent > 0 and quote.refunded == 0 \
			and quote.balance_after == before - quote.spent and quote.balance_after >= 0 \
			and quote.match_result.rule_id == rule.id and quote.match_result.form == rule.form
		_check(valid, "%s cannot be bought in the empty second slot with %d centi-ink: %s %s" % [
			rule.id, before, error, quote.error])
		if valid:
			_priced += 1
			if quote.spent > _highest:
				_highest = quote.spent
				_chosen = rule
	_check(draft.slot_strokes(1).is_empty() and ledger.balance == before and ledger.purchases == 0,
		"previewing all alternatives leaves both draft and wallet unchanged")
	if _chosen == null or _failures > 0:
		return
	draft.edit_slot(1)
	for stroke in _chosen.example(board.grid_size):
		_check(draft.append_stroke(stroke).is_empty(), "the selected example can be drawn stroke by stroke")
	game.editor._refresh()
	game.editor._request_departure()
	_check(not paused and game.wave == 4 and ledger.balance == before - _highest
		and game.player.rack.off_hand != null and game.player.rack.off_hand.equipped_form == _chosen.form,
		"the exact quoted price is charged once and the selected weapon is equipped for wave four")
