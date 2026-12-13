class_name FreeWorkshop
extends Control

signal departure_requested(draft: WorkshopDraft)
signal cancel_requested

var grid: WorkshopGrid
var slot_cards: Array[Control] = []
var _slots: WorkshopSlots
var _attacks: Array[WorkshopAttack] = []
var _original_attacks: Array[WorkshopAttack] = []
var depart_button: Button
var cancel_button: Button
var undo_button: Button
var select_button: Button
var thicken_button: Button
var erase_button: Button
var stow_button: Button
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
	sheet.offset_left = -628.0
	sheet.offset_right = 628.0
	sheet.offset_top = -350.0
	sheet.offset_bottom = 350.0

	var stack: VBoxContainer = VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 7)
	sheet.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.offset_left = 16.0
	stack.offset_right = -16.0
	stack.offset_top = 12.0
	stack.offset_bottom = -12.0
	var heading := HBoxContainer.new()
	stack.add_child(heading)
	_header = _label(heading, 27)
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_instructions = _label(heading, 15)
	_instructions.add_theme_color_override(&"font_color", InkArt.MUTED)
	stack.add_child(HSeparator.new())

	var columns: HBoxContainer = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", 12)
	stack.add_child(columns)
	_slots = WorkshopSlots.new()
	_slots.custom_minimum_size.x = 236.0
	columns.add_child(_slots)
	columns.add_child(VSeparator.new())
	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size.x = 580.0
	left.add_theme_constant_override(&"separation", 5)
	columns.add_child(left)
	_grid_caption = _label(left, 15)
	grid = WorkshopGrid.new()
	grid.custom_minimum_size.y = 410.0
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
	# Reserve two lines so a long price preview cannot shift the grid during a stroke.
	_candidate.custom_minimum_size.y = 42.0
	var tools: HBoxContainer = HBoxContainer.new()
	left.add_child(tools)
	select_button = _button(tools, "选笔", Callable())
	select_button.toggle_mode = true
	select_button.toggled.connect(_set_select_mode)
	thicken_button = _button(tools, "加粗", _thicken)
	erase_button = _button(tools, "擦除", _erase_selected)
	undo_button = _button(tools, "撤销  Ctrl+Z", _undo)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(spacer)
	stow_button = _button(tools, "收起当前图形", _stow_current)
	stow_button.tooltip_text = "只收回当前图形，其他图形保留在画板上"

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
	var overlay := Control.new()
	add_child(overlay)
	_slots.setup(grid, overlay)
	slot_cards = _slots.cards
	_slots.transfer_requested.connect(_transfer)
	_slots.placement_requested.connect(_place)
	_slots.storage_requested.connect(_stow)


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
	_instructions.text = "点空栏另画一件   ·   拖卡片上板   ·   点标签编辑，拖标签移动   ·   格点连线，右键擦除"
	_rules = ledger.rules()
	_draft = ledger.begin()
	_original_attacks.clear()
	var main_slot := 1 if ledger.slot_strokes(0).is_empty() else 0
	for i in WorkshopDraft.SLOT_COUNT:
		_original_attacks.append(equipped if i == main_slot else _resolve(ledger.slot_strokes(i)))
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
	_slots.cancel_drag()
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
	_slots.cancel_drag()
	grid.cancel_pencil()
	if _draft.undo():
		_select(0)


func _transfer(source: int, destination: int) -> void:
	if _draft == null:
		return
	if destination == WorkshopSlots.BOARD:
		_draft.edit_slot(source)
	else:
		_draft.swap_slots(source, destination)
	_finish_transfer()


func _place(index: int, delta: Vector2i) -> void:
	_draft.place_slot(index, delta)
	_finish_transfer()


func _stow_current() -> void:
	if _draft != null and _draft.editing_slot >= 0:
		_stow(_draft.editing_slot, _draft.editing_slot)


func _stow(index: int, destination: int) -> void:
	_draft.store_in(destination, index)
	_finish_transfer()


func _finish_transfer() -> void:
	select_button.set_pressed_no_signal(false)
	_set_select_mode(false)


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


func _resolve(lines: Array[BoardStroke]) -> WorkshopAttack:
	if lines.is_empty():
		return null
	return WorkshopAttack.resolve(_config, GridPatternRecognizer.recognize(lines, _rules), lines, _comparison_fold)


func equipped_attacks(draft: WorkshopDraft) -> Array[WorkshopAttack]:
	var result: Array[WorkshopAttack] = []
	for i in WorkshopDraft.WEAPON_COUNT:
		var attack := _attacks[i] if draft == _draft and draft.edit_serial == _resolved_serial else _resolve(_ledger.slot_strokes(i))
		if attack != null:
			result.append(attack)
	return result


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
	grid.update_board(_rules.grid_size, _draft, identified, _selected_id)
	var placed := 0
	for index in WorkshopDraft.SLOT_COUNT:
		if _draft.on_board(index):
			placed += 1
	var current := WorkshopSlots.slot_name(_draft.editing_slot) if _draft.editing_slot >= 0 else "未选中"
	_grid_caption.text = "%d × %d 格点   /   在板 %d 件   /   %s · %d/%d 笔   /   战场每格 %s px" % [
		_rules.grid_size.x, _rules.grid_size.y, placed, current, strokes.size(), _rules.stroke_limit,
		str(_rules.world_px_per_grid).trim_suffix(".0")]
	stow_button.disabled = strokes.is_empty()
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
		_attacks.clear()
		for i in WorkshopDraft.SLOT_COUNT:
			if _draft.edit_serial == 0:
				_attacks.append(_original_attacks[i])
			elif i == _draft.editing_slot:
				_attacks.append(WorkshopAttack.resolve(_config, identified, strokes, _comparison_fold))
			else:
				_attacks.append(_resolve(_draft.slot_strokes(i)))
		_equipped = _original_attacks[_draft.editing_slot] if _draft.editing_slot >= 0 else null
		_resolved = _attacks[_draft.editing_slot] if _draft.editing_slot >= 0 and identified != null else null
		_resolved_serial = _draft.edit_serial
		_slots.update_slots(_draft, _attacks)
	var reserve := _draft.editing_slot >= WorkshopDraft.WEAPON_COUNT
	_preview.show_attack(_resolved, _equipped, _rules.world_px_per_grid, reserve)
	_title.text = "待绘制" if _resolved == null else _resolved.title
	_title.add_theme_color_override(&"font_color", InkArt.MUTED if _resolved == null else _resolved.color)
	_summary.text = "拖动两个格点画出第一笔，或把已有图形拖回画板。" if _resolved == null else _resolved.summary
	if _draft.editing_slot < 0:
		_title.text = "选择图形" if placed > 0 else "空白画板"
		var available := _attacks.find(null)
		_summary.text = ("点击栏位或板上标签继续编辑。直接作画将使用%s。" % WorkshopSlots.slot_name(available)
				if available >= 0 else "六个栏位都已放满。点击栏位或拖回画板继续编辑。")
	elif reserve:
		_summary.text = "备用素材不参战。拖到武器栏后可出战。"
	_details.text = ""
	if _resolved != null:
		var title_change := "新增 " + _resolved.title
		var distance := _resolved.range_label()
		var interval := "%.2f 秒" % _resolved.cooldown
		if _equipped != null:
			title_change = "保持 %s" % _resolved.title if _equipped.form == _resolved.form else "%s → %s" % [_equipped.title, _resolved.title]
			if _equipped.form == _resolved.form and distance != _equipped.range_label():
				distance = _equipped.range_label() + " → " + distance
			interval = "%.2f → " % _equipped.cooldown + interval
		_details.text = "%s\n%s  /  间隔 %s" % [title_change, distance, interval]
		var changes: PackedStringArray = []
		if _resolved.form == GridPatternRecognizer.Form.HAMMER:
			changes.append("柄长 %.2f 格 · 锤头面积 %.2f 平方格" % [identified.hammer_handle_length, identified.hammer_head_area])
		else:
			changes.append("跨度 %.2f 格" % _resolved.span)
		changes.append("单击 %.0f" % _resolved.damage)
		if identified.shape == GridPatternRecognizer.Shape.TRIANGLE:
			changes.append("最小内角 %.1f°" % identified.min_angle_deg)
		var before := _equipped.thickness if _equipped != null else 0
		if identified.thickness != before:
			changes.append("有效加粗 %d → %d" % [before, identified.thickness])
		if identified.tail_id != 0:
			changes.append("单尾不加战力")
		if not changes.is_empty():
			_details.text += "\n" + "  /  ".join(changes)
	var status := "拖动整件和换栏免费。图形相接或重叠时仍各自独立，%s前可撤销。" % action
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
