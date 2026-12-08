class_name WeaponSandboxTools
extends Control

signal workshop_requested
signal budget_requested(amount: int, unlimited: bool)
signal preset_requested(target_kind: int, preset: int)
signal placement_changed(enabled: bool)
signal clear_requested
signal reset_requested

var target_picker: OptionButton
var preset_picker: OptionButton
var placement_button: Button
var _budget_mode: OptionButton
var _budget: SpinBox
var _set_budget: Button
var _summary: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = InkType.theme()
	var frame: PanelContainer = PanelContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	frame.offset_left = 24.0
	frame.offset_right = -24.0
	frame.offset_top = 9.0
	frame.add_theme_stylebox_override(&"panel", InkType.box(InkArt.PAPER, InkArt.MUTED))

	var toolbar: VBoxContainer = VBoxContainer.new()
	toolbar.add_theme_constant_override(&"separation", 3)
	frame.add_child(toolbar)
	var session: HBoxContainer = HBoxContainer.new()
	toolbar.add_child(session)
	var title: Label = _label(session, "试笔沙盒", 19)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(session, "画板 [Tab]", func() -> void: workshop_requested.emit())
	_budget_mode = _options(session, ["无限试画", "有限黑墨"])
	_budget_mode.item_selected.connect(_change_mode)
	_budget = SpinBox.new()
	_budget.max_value = 9999
	_budget.custom_minimum_size.x = 83.0
	_budget.get_line_edit().add_theme_color_override(&"font_color", InkArt.INK)
	_budget.get_line_edit().add_theme_stylebox_override(&"normal", InkType.box(InkArt.PAPER, InkArt.MUTED))
	_budget.get_line_edit().add_theme_stylebox_override(&"focus", InkType.box(InkArt.PAPER, InkArt.TEAL))
	session.add_child(_budget)
	_set_budget = _button(session, "设置余额", _apply_budget)
	_set_budget.tooltip_text = "设置有限模式的本地余额；不会更换武器或清空购买历史。"
	_budget.get_line_edit().text_submitted.connect(func(_text: String) -> void: _apply_budget())

	var targets: HBoxContainer = HBoxContainer.new()
	toolbar.add_child(targets)
	target_picker = _options(targets, ["普通木桩", "木桩 · 壁垒正面", "木桩 · 壁垒背面", "点怪 AI", "狙击 AI", "壁垒 AI"])
	preset_picker = _options(targets, ["正前", "正前＋两翼", "射程内外"])
	_button(targets, "按预设生成", func() -> void: preset_requested.emit(target_picker.selected, preset_picker.selected))
	placement_button = _button(targets, "场内点放", Callable())
	placement_button.toggle_mode = true
	placement_button.toggled.connect(func(enabled: bool) -> void: placement_changed.emit(enabled))
	_button(targets, "复位玩家", func() -> void: reset_requested.emit())
	_button(targets, "清场", func() -> void: clear_requested.emit())

	_summary = _label(toolbar, "", 13)
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func sync_budget(amount: int, unlimited: bool) -> void:
	_budget_mode.select(0 if unlimited else 1)
	_budget.max_value = maxf(9999.0, float(amount))
	_budget.set_value_no_signal(float(amount))
	_budget.editable = not unlimited
	_set_budget.disabled = unlimited


func show_summary(message: String) -> void:
	_summary.text = message


func disarm() -> void:
	placement_button.set_pressed_no_signal(false)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_TAB and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		workshop_requested.emit()


func _change_mode(index: int) -> void:
	_budget.apply()
	budget_requested.emit(int(_budget.value), index == 0)


func _apply_budget() -> void:
	_budget.apply()
	if _budget_mode.selected == 1:
		budget_requested.emit(int(_budget.value), false)


func _options(parent: Control, names: Array[String]) -> OptionButton:
	var button: OptionButton = OptionButton.new()
	for item: String in names:
		button.add_item(item)
	for color: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		button.add_theme_color_override(color, InkArt.INK)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		button.add_theme_stylebox_override(state, theme.get_stylebox(state, &"Button"))
	parent.add_child(button)
	return button


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = title
	parent.add_child(button)
	if action.is_valid():
		button.pressed.connect(action)
	return button


func _label(parent: Control, title: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = title
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label
