extends SceneTree

const MENU: String = "res://scenes/main_menu.tscn"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var entry: String = ProjectSettings.get_setting("application/run/main_scene") as String
	_check(entry == MENU, "project launch opens the mode-selection menu")
	if change_scene_to_file(entry) != OK:
		quit(1)
		return
	await scene_changed
	await process_frame
	var menu: InkMainMenu = current_scene as InkMainMenu
	if menu == null:
		_check(false, "menu is the active scene before a mode is chosen")
		quit(1)
		return
	_check(not paused and menu.battle_button.visible and menu.sandbox_button.visible
		and menu.battle_button.text == "正式四波" and menu.sandbox_button.text == "试笔沙盒",
		"both controls are visible and ready on startup")
	_click(menu.battle_button)
	await process_frame
	var battle: WorkshopGame = current_scene as WorkshopGame
	_check(battle != null and not paused and battle.wave == 1 and battle.ledger.balance == 0,
		"a real left click starts the formal four-wave mode in a clean state")

	if change_scene_to_file(MENU) != OK:
		quit(1)
		return
	await scene_changed
	await process_frame
	menu = current_scene as InkMainMenu
	_check(root.gui_get_focus_owner() == menu.battle_button, "opening the menu sets keyboard focus")
	_key(KEY_DOWN)
	_check(root.gui_get_focus_owner() == menu.sandbox_button, "keyboard can select the second mode")
	_key(KEY_ENTER)
	await process_frame
	var sandbox: WeaponSandbox = current_scene as WeaponSandbox
	_check(sandbox != null and not paused and sandbox.unlimited and not sandbox.editor.visible,
		"Enter on the second control starts the isolated sandbox")
	if sandbox != null:
		_key(KEY_TAB)
		_check(paused and sandbox.editor.visible, "sandbox still accepts Tab after launching from the menu")
		_key(KEY_TAB)
	print("INK MAIN MENU %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _click(button: Button) -> void:
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
