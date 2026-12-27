extends "res://tests/main_menu_test.gd"
## Return by switching scenes in the harness. There is no menu shortcut in combat.


func _run() -> void:
	change_scene_to_file(MENU)
	await scene_changed
	await process_frame
	var menu := current_scene as InkMainMenu
	_click(menu.battle_button)
	await scene_changed
	var battle := current_scene as WorkshopGame
	battle.player.health.take_damage(999)
	await process_frame
	_check(paused and battle.finished and battle.result.visible and not battle.editor.visible, "loss pauses with result")
	var first: WeakRef = weakref(battle)
	_key(KEY_ENTER)
	await scene_changed
	await process_frame
	battle = current_scene as WorkshopGame
	_check(first.get_ref() == null and not paused and battle.ledger.balance == 0 and battle.kills == 0,
		"restart releases old run and its signals")
	_check(battle.player.health.died.get_connections().size() == 1 and battle.shots.get_child_count() == 0,
		"fresh health and no inherited shots")
	for cycle in 2:
		change_scene_to_file(MENU)
		await scene_changed
		await process_frame
		menu = current_scene as InkMainMenu
		_check(not paused and root.gui_get_focus_owner() == menu.battle_button, "menu accepts input after leaving a paused run")
		if paused:
			quit(1)
			return
		_key(KEY_UP)
		_check(root.gui_get_focus_owner() == menu.house_button, "keyboard wraps to the third entry")
		_key(KEY_ENTER)
		await scene_changed
		await process_frame
		var trial := current_scene as WorkshopGame
		_check(paused and trial.inkhouse_trial and trial.editor.visible, "trial opens with a paused workbench")
		trial.editor._open_house()
		_key(KEY_ESCAPE)
		await process_frame
		_check(not trial.editor.house_page.visible and trial.editor.visible, "recipe escape restores current sheet")
		trial.editor._request_departure()
		await physics_frame
		_check(not paused and trial.wave == 10 and trial.player.rack.equipped_weapons().size() == 2, "uncombined materials can fight")
		trial.player.health.take_damage(999)
		await process_frame
		_check(paused and trial.result.heading.text == "墨屋试炼结束", "trial loss reports the correct mode")
		_click(trial.result.restart_button)
		await scene_changed
		await process_frame
		trial = current_scene as WorkshopGame
		_check(paused and trial.editor.visible and trial.wave == 9 and trial.ledger.balance == 8350,
			"restart from trial loss restores the initial two paid ingredients")
	change_scene_to_file(MENU)
	await scene_changed
	await process_frame
	menu = current_scene as InkMainMenu
	_check(not paused, "trial pause cannot leak into the next mode")
	if paused:
		quit(1)
		return
	_click(menu.sandbox_button)
	await scene_changed
	await process_frame
	var game := current_scene as WeaponSandbox
	for cycle in 4:
		_click(game.tools.stream_button)
		for tick in 20:
			await physics_frame
		_key(KEY_TAB)
		_check(paused and game.editor.visible and game.stream.spawned > 0, "Tab pauses a live stream")
		var before := game.stream.elapsed
		for tick in 5:
			await physics_frame
		_check(game.stream.elapsed == before, "editing freezes the stream clock")
		_key(KEY_TAB)
		await physics_frame
		_check(not paused and game.stream.active and game.tools.visible, "Tab restores the same stream")
		game.clear_field()
		await process_frame
		_check(game.stream_targets.get_child_count() == 0 and game.player_effects.get_child_count() == 0
			and game.stream.spawned == 0 and not game.stream.active, "clear resets counters and combat effects")
	_key(KEY_TAB)
	change_scene_to_file(MENU)
	await scene_changed
	await process_frame
	_check(not paused and current_scene is InkMainMenu, "closing the sandbox while editing releases the pause")
	print("INK SESSION CYCLE %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)
