class_name WeaponSandboxTools
extends Control

signal workshop_requested
signal fold_comparison_requested(enabled: bool)
signal budget_requested(amount_centi: int, unlimited: bool)
signal budget_rejected(message: String)
signal preset_requested(target_kind: int, preset: int)
signal placement_changed(enabled: bool)
signal streaming_requested(enabled: bool)
signal clear_requested
signal reset_requested

var target_picker: OptionButton
var preset_picker: OptionButton
var placement_button: Button
var stream_button: Button
var fold_comparison_button: Button
var _budget_mode: OptionButton
var _budget: LineEdit
var _set_budget: Button
var _summary: Label
var _stream_stats: Label
var _stream_totals: Label
var _budget_centi: int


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
	_label(session, "试笔沙盒", 19)
	session.add_child(VSeparator.new())
	stream_button = _button(session, "连续出怪", Callable())
	stream_button.toggle_mode = true
	stream_button.tooltip_text = "敌人从场边持续入场。暂停出怪时，场内敌人仍会战斗。清场可重置强度与统计。"
	stream_button.add_theme_color_override(&"font_color", InkArt.TEAL)
	stream_button.add_theme_color_override(&"font_pressed_color", InkArt.PAPER)
	stream_button.add_theme_color_override(&"font_hover_pressed_color", InkArt.PAPER)
	stream_button.add_theme_stylebox_override(&"pressed", InkType.box(InkArt.TEAL, InkArt.TEAL))
	stream_button.add_theme_stylebox_override(&"hover_pressed", InkType.box(InkArt.TEAL, InkArt.TEAL))
	stream_button.toggled.connect(func(enabled: bool) -> void: streaming_requested.emit(enabled))
	_stream_stats = _label(session, "", 15)
	_stream_stats.add_theme_color_override(&"font_color", InkArt.TEAL)
	_stream_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stream_stats.clip_text = true
	_stream_stats.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_button(session, "画板 [Tab]", func() -> void: workshop_requested.emit())
	fold_comparison_button = _button(session, "折角：回旋", Callable())
	fold_comparison_button.toggle_mode = true
	fold_comparison_button.tooltip_text = "仅在沙盒试用两拍折角；不改画板或黑墨。"
	fold_comparison_button.toggled.connect(func(enabled: bool) -> void: fold_comparison_requested.emit(enabled))
	_budget_mode = _options(session, ["无限试画", "有限黑墨"])
	_budget_mode.item_selected.connect(_change_mode)
	_budget = LineEdit.new()
	_budget.custom_minimum_size.x = 106.0
	_budget.add_theme_color_override(&"font_color", InkArt.INK)
	_budget.add_theme_stylebox_override(&"normal", InkType.box(InkArt.PAPER, InkArt.MUTED))
	_budget.add_theme_stylebox_override(&"read_only", InkType.box(InkArt.PAPER, InkArt.MUTED))
	_budget.add_theme_stylebox_override(&"focus", InkType.box(InkArt.PAPER, InkArt.TEAL))
	session.add_child(_budget)
	_set_budget = _button(session, "设置余额", _apply_budget)
	_set_budget.tooltip_text = "设置有限模式的本地余额；不会更换武器或清空购买历史。"
	_budget.text_submitted.connect(func(_text: String) -> void: _apply_budget())

	var targets: HBoxContainer = HBoxContainer.new()
	toolbar.add_child(targets)
	target_picker = _options(targets, [])
	target_picker.add_item("普通木桩", WeaponSandbox.TargetKind.DUMMY)
	target_picker.add_item("木桩 · 壁垒正面", WeaponSandbox.TargetKind.GUARD_FRONT)
	target_picker.add_item("木桩 · 壁垒背面", WeaponSandbox.TargetKind.GUARD_BACK)
	target_picker.add_item("点怪 AI", WeaponSandbox.TargetKind.DOT)
	target_picker.add_item("狙击 AI", WeaponSandbox.TargetKind.SNIPER)
	target_picker.add_item("壁垒 AI", WeaponSandbox.TargetKind.BULWARK)
	preset_picker = _options(targets, ["正前", "正前＋两翼", "射程内外"])
	_button(targets, "按预设生成", func() -> void: preset_requested.emit(target_picker.get_selected_id(), preset_picker.selected))
	placement_button = _button(targets, "场内点放", Callable())
	placement_button.toggle_mode = true
	placement_button.toggled.connect(func(enabled: bool) -> void: placement_changed.emit(enabled))
	_button(targets, "复位玩家", func() -> void: reset_requested.emit())
	_button(targets, "清场", func() -> void: clear_requested.emit())
	_stream_totals = _label(targets, "", 15)
	_stream_totals.add_theme_color_override(&"font_color", InkArt.TEAL)
	_stream_totals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stream_totals.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stream_totals.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stream_totals.tooltip_text = "入场、场上、击杀和实伤仅统计连续出怪。承伤与倒下包括手动敌人。暂停出怪期间仍会记录战斗。"

	_summary = _label(toolbar, "", 13)
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func sync_stream(active: bool, started: bool, stats: String, totals: String) -> void:
	stream_button.set_pressed_no_signal(active)
	stream_button.text = "暂停出怪" if active else ("继续出怪" if started else "连续出怪")
	_stream_stats.text = stats if started else "  数量与强度逐步提升，清场重置"
	_stream_totals.text = totals if started else ""


func sync_fold_comparison(enabled: bool) -> void:
	fold_comparison_button.set_pressed_no_signal(enabled)
	fold_comparison_button.text = "折角：两拍对照" if enabled else "折角：回旋"


func sync_budget(amount_centi: int, unlimited: bool) -> void:
	_budget_mode.select(0 if unlimited else 1)
	_budget_centi = amount_centi
	_budget.text = BoardRules.format_ink(amount_centi)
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
	budget_requested.emit(_budget_centi, index == 0)


func _apply_budget() -> void:
	if _budget_mode.selected != 1:
		return
	var parts: PackedStringArray = _budget.text.strip_edges().split(".")
	var amount: int = -1
	if parts.size() <= 2 and parts[0].length() <= 8 and _digits(parts[0]):
		var fraction: String = parts[1] if parts.size() == 2 else ""
		if fraction.is_empty() or (fraction.length() <= 2 and _digits(fraction)):
			amount = parts[0].to_int() * BoardRules.CENTI_PER_INK + fraction.rpad(2, "0").to_int()
	if amount < 0 or amount > maxi(_budget_centi, 999900):
		budget_rejected.emit("请输入 0 到 9999 墨，最多两位小数（如 8.95）。")
		return
	budget_requested.emit(amount, false)


func _digits(text: String) -> bool:
	if text.is_empty():
		return false
	for character: String in text:
		if character not in "0123456789":
			return false
	return true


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
