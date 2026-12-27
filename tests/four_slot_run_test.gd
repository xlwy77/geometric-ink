extends "res://tests/workshop_run_test.gd"
## Follow the usual movement policy. The starter stays equipped. No credits.
const PLAN := [WorkshopForms.Form.BELL, WorkshopForms.Form.ARC_BLADE, WorkshopForms.Form.BRANCH]


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var game := preload(SCENE).instantiate() as WorkshopGame
	var profile := "user://four-slot-run-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.blueprint_path = profile
	root.add_child(game)
	_check(game.ledger.balance == 0 and game.ledger.purchases == 0, "start with the free weapon only")
	var visits := 0
	for tick in 5600:
		if game.finished or _failures:
			break
		if game.phase == WorkshopGame.Phase.WORKSHOP:
			_drive(Vector2.ZERO)
			_visit(game, visits)
			visits += 1
		elif tick % 6 == 0:
			_drive(_pilot(game))
		await physics_frame
	_drive(Vector2.ZERO)
	print("FOUR SLOT RESULT visits=%d kills=%d hp=%d wallet=%s" % [
		visits, game.kills, game.player.health.current, BoardRules.format_ink(game.ledger.balance)])
	_check(visits == 3 and game.finished and game.result.heading.text == "试笔完成", "four paid slots reach victory")
	_check(game.player.rack.equipped_weapons().size() == 4, "all four weapons survived the wave changes")
	paused = false
	game.queue_free()
	await process_frame
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
	print("INK FOUR SLOT RUN %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _visit(game: WorkshopGame, visit: int) -> void:
	var draft := game.editor._draft
	var board := game.config.board
	if visit > 0:
		_check(draft.expand_slot(true).is_empty(), "capacity expansion staged")
	var slot := WorkshopDraft.WEAPON_SLOTS[visit + 1]
	draft.edit_slot(slot)
	for rule in board.patterns:
		if rule.form == PLAN[visit]:
			for line in rule.example(board.grid_size):
				_check(draft.append_stroke(line).is_empty(), "hand-drawn line accepted")
			break
	game.editor._refresh()
	var quote := game.ledger.quote(draft)
	print("FOUR SLOT wave=%d balance=%s cost=%s left=%s" % [
		game.wave, BoardRules.format_ink(game.ledger.balance), BoardRules.format_ink(quote.spent),
		BoardRules.format_ink(quote.balance_after)])
	_check(quote.error.is_empty() and quote.spent > 0 and quote.refunded == 0 and quote.balance_after >= 0,
		"earn each upgrade before buying it")
	game.editor._request_departure()
	var carried := game.player.rack.equipped_weapons()
	_check(not paused and carried.size() == visit + 2 and carried.back().attack.form == PLAN[visit]
		and game.ledger.balance == quote.balance_after, "pay and equip the expected form")
