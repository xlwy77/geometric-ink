class_name FreeWorkshop
extends Control

signal departure_requested(draft: WorkshopDraft)
signal cancel_requested

var grid: WorkshopGrid
var depart_button: Button
var cancel_button: Button
var undo_button: Button
var select_button: Button
var thicken_button: Button
var erase_button: Button
var _header: Label
var _instructions: Label
var _grid_caption: Label
var _candidate: Label
var _title: Label
var _summary: Label
var _details: Label
var _hint: Label
var _wallet: Label
var _status: Label
var _preview: WorkshopAttackPreview
var _ledger: WorkshopLedger
var _draft: WorkshopDraft
var _config: WorkshopSliceConfig
var _rules: BoardRules
var _equipped: WorkshopAttack
var _resolved: WorkshopAttack
var _resolved_serial: int = -1
var _plan: WorkshopLedger.Quote
var _selected_id: int = 0
var _message: String = ""
var _sandbox: bool = false
var _unlimited: bool = false
var _comparison_fold: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = InkType.theme()
	visible = false
	var shade: ColorRect = ColorRect.new()
	shade.color = Color("#282820b5")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var sheet: Panel = Panel.new()
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sheet.offset_left = -522.0
	sheet.offset_right = 522.0
	sheet.offset_top = -309.0
	sheet.offset_bottom = 309.0

	var stack: VBoxContainer = VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 10)
	sheet.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.offset_left = 30.0
	stack.offset_right = -30.0
	stack.offset_top = 18.0
	stack.offset_bottom = -18.0
	_header = _label(stack, 30)
	_instructions = _label(stack, 15)
	stack.add_child(HSeparator.new())

	var columns: HBoxContainer = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", 24)
	stack.add_child(columns)
	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size.x = 468.0
	left.add_theme_constant_override(&"separation", 7)
	columns.add_child(left)
	_grid_caption = _label(left, 15)
	grid = WorkshopGrid.new()
	grid.custom_minimum_size.y = 307.0
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(grid)
	grid.stroke_drawn.connect(_edit_line)
	grid.stroke_selected.connect(_select)
	grid.stroke_erased.connect(_erase)
	grid.notice.connect(show_issue)
	grid.candidate_changed.connect(_preview_candidate)
	_candidate = _label(left, 14)
	_candidate.add_theme_color_override(&"font_color", InkArt.TEAL)
	_candidate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_candidate.custom_minimum_size.y = 35.0
	var tools: HBoxContainer = HBoxContainer.new()
	left.add_child(tools)
	select_button = _button(tools, "选笔", Callable())
	select_button.toggle_mode = true
	select_button.toggled.connect(_set_select_mode)
	thicken_button = _button(tools, "加粗", _thicken)
	erase_button = _button(tools, "擦除", _erase_selected)
	undo_button = _button(tools, "撤销  Ctrl+Z", _undo)

	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 7)
	columns.add_child(right)
	_title = _label(right, 25)
	_summary = _label(right, 15)
	_summary.custom_minimum_size.y = 45.0
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview = WorkshopAttackPreview.new()
	_preview.custom_minimum_size.y = 131.0
	right.add_child(_preview)
	_details = _label(right, 15)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.custom_minimum_size.y = 53.0
	right.add_child(HSeparator.new())
	_hint = _label(right, 15)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	stack.add_child(HSeparator.new())
	_status = _label(stack, 14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var footer: HBoxContainer = HBoxContainer.new()
	stack.add_child(footer)
	_wallet = _label(footer, 18)
	_wallet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	depart_button = _button(footer, "出发", _request_departure)
	depart_button.custom_minimum_size = Vector2(158.0, 40.0)
	depart_button.add_theme_stylebox_override(&"normal", InkType.box(Color("#d4e5d6"), InkArt.TEAL, 2))
	cancel_button = _button(footer, "取消", func() -> void: cancel_requested.emit())
	cancel_button.hide()


func open(ledger: WorkshopLedger, config: WorkshopSliceConfig, next_wave: int, equipped: WorkshopAttack) -> void:
	_open_editor(ledger, config, false, false, equipped)
	_header.text = "波间画板  /  准备第 %d 波" % next_wave
	_hint.text = "下一波敌情\n" + config.waves[next_wave - 1].hint
	_refresh()
	show()


func open_sandbox(ledger: WorkshopLedger, config: WorkshopSliceConfig, unlimited: bool, equipped: WorkshopAttack, comparison_fold: bool = false) -> void:
	_open_editor(ledger, config, true, unlimited, equipped, comparison_fold)
	_header.text = "试笔沙盒  /  绘制测试武器"
	_hint.text = "应用后原地换装，保留目标和敌方射击。\n取消或按 Tab 原样返回。"
	_refresh()
	show()


func _open_editor(ledger: WorkshopLedger, config: WorkshopSliceConfig, sandbox: bool, unlimited: bool, equipped: WorkshopAttack, comparison_fold: bool = false) -> void:
	_ledger = ledger
	_config = config
	_sandbox = sandbox
	_unlimited = unlimited
	_comparison_fold = sandbox and comparison_fold
	depart_button.text = "应用" if sandbox else "出发"
	cancel_button.visible = sandbox
	_instructions.text = ("沙盒自由作画" if sandbox else "波间自由作画") + "  /  拖动或依次点两个格点连线；右击线段可擦除。"
	_rules = ledger.rules()
	_equipped = equipped
	_draft = ledger.begin()
	_resolved = null
	_resolved_serial = -1
	_plan = null
	_candidate.text = "连线时预览这笔的费用与效果。"
	_selected_id = 0
	_message = ""
	select_button.set_pressed_no_signal(false)
	select_button.text = "选笔"
	grid.select_mode = false
	grid.cancel_pencil()


func close() -> void:
	hide()
	_draft = null
	_resolved = null
	_plan = null
	grid.cancel_pencil()


func show_issue(message: String) -> void:
	_message = message
	_refresh()


func _edit_line(a: Vector2i, b: Vector2i) -> void:
	if _draft == null:
		return
	_message = _draft.append_line(a, b)
	if _message.is_empty():
		_selected_id = 0
	_refresh()


func _select(id: int) -> void:
	_selected_id = id
	_message = ""
	_refresh()


func _erase(id: int) -> void:
	if _draft == null or not _draft.erase(id):
		return
	_selected_id = 0
	_message = ""
	grid.cancel_pencil()
	_refresh()


func _erase_selected() -> void:
	_erase(_selected_id)


func _thicken() -> void:
	if _draft != null:
		show_issue(_draft.thicken(_selected_id))


func _undo() -> void:
	if _draft == null:
		return
	grid.cancel_pencil()
	if _draft.undo():
		_select(0)


func _set_select_mode(value: bool) -> void:
	grid.select_mode = value
	grid.cancel_pencil()
	select_button.text = "选笔中" if value else "选笔"
	_select(0)


func _shortcut_input(event: InputEvent) -> void:
	if not visible or _draft == null or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.ctrl_pressed and event.keycode == KEY_Z:
		_undo()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		grid.cancel_pencil()
		get_viewport().set_input_as_handled()


func _request_departure() -> void:
	if _draft != null and not depart_button.disabled:
		departure_requested.emit(_draft)


func attack_for(draft: WorkshopDraft) -> WorkshopAttack:
	if draft != null and draft == _draft and draft.edit_serial == _resolved_serial:
		return _resolved
	return null


func _preview_candidate(a: Vector2i, b: Vector2i) -> void:
	if _draft == null or _plan == null or a == WorkshopGrid.NO_POINT:
		_candidate.text = "连线时预览这笔的费用与效果。"
		return
	var trial: WorkshopDraft = _draft.fork_for_preview()
	var error: String = trial.append_line(a, b)
	if not error.is_empty():
		_candidate.text = "拟画 · " + error
		return
	var plan: WorkshopLedger.Quote = _ledger.preview_quote(_draft, trial)
	var strokes: Array[BoardStroke] = trial.strokes()
	var resolved: WorkshopAttack = WorkshopAttack.resolve(_config, plan.match_result, strokes, _comparison_fold)
	if resolved == null:
		_candidate.text = "拟画 · " + plan.error
		return
	var line: BoardStroke = BoardStroke.new(0, a, b)
	var used: bool = false
	for stroke: BoardStroke in strokes:
		if stroke.a == line.a and stroke.b == line.b:
			used = stroke.id in plan.match_result.usable_strokes
			break
	var cost: String = "＋%s 墨" % BoardRules.format_ink(plan.spent - _plan.spent)
	if plan.refunded < _plan.refunded:
		cost = "恢复历史笔 · 取消返 %s 墨" % BoardRules.format_ink(_plan.refunded - plan.refunded)
	var effect: String = _prediction(resolved, used)
	_candidate.text = "拟画 · %s  /  %s%s" % [cost, effect, "  /  " + plan.error if not plan.error.is_empty() else ""]


func _prediction(resolved: WorkshopAttack, used: bool) -> String:
	var effect := resolved.title + " · " + resolved.range_label()
	if _resolved != null and _resolved.form == resolved.form and _resolved.range_label() != resolved.range_label():
		effect = "%s · %s → %s" % [resolved.title, _resolved.range_label(), resolved.range_label()]
	return effect if used else "这笔暂不参战 · " + effect


func _refresh() -> void:
	if _draft == null:
		return
	var plan: WorkshopLedger.Quote = _ledger.quote(_draft)
	_plan = plan
	var strokes: Array[BoardStroke] = _draft.strokes()
	var selected: BoardStroke
	for line: BoardStroke in strokes:
		if line.id == _selected_id:
			selected = line
			break
	var identified: GridPatternRecognizer.MatchResult = plan.match_result
	grid.update_board(_rules.grid_size, strokes, identified, _selected_id)
	_grid_caption.text = "%d × %d 格点  /  %d/%d 笔  /  战场每格 %s px" % [
		_rules.grid_size.x, _rules.grid_size.y, strokes.size(), _rules.stroke_limit, str(_rules.world_px_per_grid).trim_suffix(".0")]
	undo_button.disabled = not _draft.can_undo()
	thicken_button.text = "加粗 · %s" % BoardRules.format_ink(_rules.thicken_price_centi)
	thicken_button.disabled = selected == null or selected.thickness >= _rules.thick_limit
	erase_button.disabled = selected == null
	depart_button.disabled = not plan.error.is_empty()
	var action: String = "应用" if _sandbox else "出发"
	var prefix: String = "无限试画 · 模拟黑墨" if _unlimited else "黑墨"
	_wallet.text = "%s %s   + 返 %s   − 花 %s   = %s剩 %s" % [prefix, BoardRules.format_ink(_ledger.balance),
		BoardRules.format_ink(plan.refunded), BoardRules.format_ink(plan.spent), action, BoardRules.format_ink(plan.balance_after)]
	_wallet.add_theme_color_override(&"font_color", InkArt.RED if plan.balance_after < 0 and not _unlimited else InkArt.INK)
	if _resolved_serial != _draft.edit_serial or identified == null:
		_resolved = _equipped if _draft.edit_serial == 0 and identified != null else WorkshopAttack.resolve(_config, identified, strokes, _comparison_fold)
		_resolved_serial = _draft.edit_serial
	_preview.show_attack(_resolved, _equipped, _rules.world_px_per_grid)
	_title.text = "空框" if _resolved == null else _resolved.title
	_title.add_theme_color_override(&"font_color", InkArt.MUTED if _resolved == null else _resolved.color)
	_summary.text = "空框不能出战。用两点画一笔，或撤销擦除。" if _resolved == null else _resolved.summary
	_details.text = ""
	if _resolved != null:
		var title_change: String = "保持 %s" % _resolved.title if _equipped.form == _resolved.form else "%s → %s" % [_equipped.title, _resolved.title]
		var distance := _resolved.range_label()
		if _equipped.form == _resolved.form and distance != _equipped.range_label():
			distance = _equipped.range_label() + " → " + distance
		_details.text = "%s\n%s  /  间隔 %.2f → %.2f 秒" % [
			title_change, distance, _equipped.cooldown, _resolved.cooldown]
		var changes: PackedStringArray = []
		if _resolved.form == GridPatternRecognizer.Form.HAMMER:
			changes.append("柄长 %.2f 格 · 锤头面积 %.2f 平方格" % [identified.hammer_handle_length, identified.hammer_head_area])
		else:
			changes.append("跨度 %.2f 格" % _resolved.span)
		changes.append("单击 %.0f" % _resolved.damage)
		if identified.shape == GridPatternRecognizer.Shape.TRIANGLE:
			changes.append("最小内角 %.1f°" % identified.min_angle_deg)
		if identified.thickness != _equipped.thickness:
			changes.append("有效加粗 %d → %d" % [_equipped.thickness, identified.thickness])
		if identified.tail_id != 0:
			changes.append("单尾不加战力")
		if not changes.is_empty():
			_details.text += "\n" + "  /  ".join(changes)
	var status: String = "未%s前可免费撤销。" % action
	if selected != null:
		if selected.id > 0:
			status = "选中历史笔：实付 %s 黑墨，删除可返 %s。" % [BoardRules.format_ink(selected.paid_black_ink),
				BoardRules.format_ink(_rules.refund(selected.paid_black_ink))]
			if selected.thickness > 0:
				status += " 删除会失去加粗，加粗费不退。"
		else:
			status = "选中本次试画：%s时结构线花 %s；撤销不会产生退款。" % [
				action, BoardRules.format_ink(plan.new_costs.get(selected.id, 0))]
	if not plan.error.is_empty():
		status = plan.error
	if not _message.is_empty():
		status = _message
	if plan.lost_thickened_strokes > 0:
		status += " %s将失去 %d 笔历史加粗，加粗费不退。" % [action, plan.lost_thickened_strokes]
	_status.text = status
	_status.add_theme_color_override(&"font_color", InkArt.RED if not _message.is_empty() or not plan.error.is_empty() else InkArt.MUTED)


func _label(parent: Control, font_size: int, text: String = "") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	parent.add_child(button)
	if action.is_valid():
		button.pressed.connect(action)
	return button
