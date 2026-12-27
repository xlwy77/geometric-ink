class_name InkMainMenu
extends Control

const FOUR_WAVES: String = "res://scenes/workshop_game.tscn"
const SANDBOX: String = "res://scenes/weapon_sandbox.tscn"
const INKHOUSE := "res://scenes/inkhouse_trial.tscn"

var _loading: bool = false

@onready var battle_button: Button = %FourWaves
@onready var sandbox_button: Button = %Sandbox
@onready var house_button: Button = %Inkhouse
@onready var _notice: Label = %Notice
@onready var _sheet: PanelContainer = $Center/Sheet


func _ready() -> void:
	if not ContentBootstrap.start(get_tree()):
		return
	# A result or a workshop can leave the SceneTree paused across a scene switch.
	get_tree().paused = false
	theme = InkType.theme()
	_sheet.add_theme_stylebox_override(&"panel", theme.get_stylebox(&"panel", &"Panel"))
	_notice.add_theme_color_override(&"font_color", InkArt.RED)
	battle_button.pressed.connect(_open_mode.bind(FOUR_WAVES, battle_button))
	sandbox_button.pressed.connect(_open_mode.bind(SANDBOX, sandbox_button))
	house_button.pressed.connect(_open_mode.bind(INKHOUSE, house_button))
	battle_button.grab_focus()


func _open_mode(path: String, source: Button) -> void:
	if _loading:
		return
	_loading = true
	battle_button.disabled = true
	sandbox_button.disabled = true
	house_button.disabled = true
	var status: Error = get_tree().change_scene_to_file(path)
	if status != OK:
		_loading = false
		battle_button.disabled = false
		sandbox_button.disabled = false
		house_button.disabled = false
		_notice.text = "无法进入该模式，请重试。"
		_notice.show()
		source.grab_focus()
		push_error("%s: %s" % [path, error_string(status)])
