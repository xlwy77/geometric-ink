class_name FreeWorkshop
extends Control

const Fusion = preload("res://scripts/ui/workshop_fusion.gd")
const BlueprintBook = preload("res://scripts/blueprints/blueprint_book.gd")
const BlueprintPage = preload("res://scripts/blueprints/blueprint_page.gd")
const PatternPicker = preload("res://scripts/ui/pattern_picker.gd")
const House = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")
const HousePage = preload("res://scripts/ui/inkhouse_page.gd")
const EDIT_GUIDE := "点空栏另画一件   ·   拖卡片上板   ·   点标签编辑，拖标签移动   ·   格点连线，右键擦除"

signal departure_requested(draft: WorkshopDraft)
signal cancel_requested

var example_menu: OptionButton
var example_picker := PatternPicker.new()
var example_entry: Button
var example_clear: Button
var example_button: Button
var example_cost: Label
var blueprints: BlueprintBook
var blueprint_button: Button
var blueprint_page := BlueprintPage.new()
var house_button: Button
var house_page := HousePage.new()
var _allow_house := false
var _trial := false
var drawing_tools: Array[Button] = []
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
var fusion_button: Button
var fuse_confirm_button: Button
var fuse_cancel_button: Button
var _fusion := Fusion.new()
var _editing_tools: HBoxContainer
var _details_panel: VBoxContainer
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
	var bar := HBoxContainer.new()
	left.add_child(bar)
	_grid_caption = _label(bar, 14)
	_grid_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for title in ["直线", "圆规", "三点弧"]:
		var button := _button(bar, title, _choose_tool.bind(drawing_tools.size()))
		button.toggle_mode = true
		button.add_theme_font_size_override(&"font_size", 14)
		drawing_tools.append(button)
	grid = WorkshopGrid.new()
	grid.custom_minimum_size.y = 410.0
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(grid)
	grid.stroke_drawn.connect(_edit_line)
	grid.curve_drawn.connect(_edit_curve)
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
	_editing_tools = tools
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
	fusion_button = _button(tools, "融合", _start_fusion)
	fusion_button.add_theme_stylebox_override(&"normal", InkType.box(Color("#d4e5d6"), InkArt.TEAL, 2))
	stow_button = _button(tools, "收起当前图形", _stow_current)
	stow_button.tooltip_text = "只收回当前图形，其他图形保留在画板上"
	left.add_child(_fusion.toolbar)
	_fusion.toolbar.hide()

	var right: VBoxContainer = VBoxContainer.new()
	_details_panel = right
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
	var examples := HBoxContainer.new()
	right.add_child(examples)
	# Retain the indexed selection API without displaying a second dropdown.
	example_menu = OptionButton.new()
	example_menu.hide()
	examples.add_child(example_menu)
	example_menu.item_selected.connect(_show_example)
	example_entry = _button(examples, "画法参考", _open_examples)
	example_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	example_entry.clip_text = true
	example_entry.tooltip_text = "按图形浏览、搜索武器和逐笔查看画法"
	example_clear = _button(examples, "清除描线", _show_example.bind(0))
	example_clear.add_theme_font_size_override(&"font_size", 14)
	example_button = _button(examples,"载入当前栏", _load_example)
	example_button.tooltip_text = "替换当前栏的草稿，可撤销。应用后才换装。"
	blueprint_button = _button(examples, "实战图纸", _open_blueprints)
	blueprint_button.tooltip_text = "复现已经用过的武器，优先补齐选中栏。与手绘同价。"
	example_cost = _label(right, 14)
	example_cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	columns.add_child(_fusion)
	_fusion.preview_changed.connect(_show_fusion)
	_fusion.cancelled.connect(_cancel_fusion)

	stack.add_child(HSeparator.new())
	_status = _label(stack, 14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var footer: HBoxContainer = HBoxContainer.new()
	stack.add_child(footer)
	_wallet = _label(footer, 18)
	_wallet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	house_button = _button(footer, "造墨屋", _open_house)
	house_button.custom_minimum_size = Vector2(120, 40)
	house_button.add_theme_stylebox_override(&"normal", InkType.box(Color("#f7ead4"), Color("#a26936"), 2))
	depart_button = _button(footer, "出发", _request_departure)
	depart_button.custom_minimum_size = Vector2(158.0, 40.0)
	depart_button.add_theme_stylebox_override(&"normal", InkType.box(Color("#d4e5d6"), InkArt.TEAL, 2))
	cancel_button = _button(footer, "取消", func() -> void: cancel_requested.emit())
	cancel_button.hide()
	fuse_confirm_button = _button(footer, "确认融合", _confirm_fusion)
	fuse_confirm_button.custom_minimum_size = depart_button.custom_minimum_size
	fuse_confirm_button.add_theme_stylebox_override(&"normal", InkType.box(Color("#d4e5d6"), InkArt.TEAL, 2))
	fuse_cancel_button = _button(footer, "取消预览", _cancel_fusion)
	fuse_confirm_button.hide()
	fuse_cancel_button.hide()
	var overlay := Control.new()
	add_child(overlay)
	_slots.setup(grid, overlay)
	_slots.expansion_requested.connect(_expand_slot)
	_slots.transfer_requested.connect(_transfer)
	_slots.placement_requested.connect(_place)
	_slots.storage_requested.connect(_stow)
	add_child(blueprint_page)
	blueprint_page.apply_requested.connect(_apply_blueprint)
	blueprint_page.closed.connect(blueprint_button.grab_focus)
	add_child(example_picker)
	example_picker.chosen.connect(_choose_example)
	example_picker.closed.connect(example_entry.grab_focus)
	blueprint_page.recipe_requested.connect(_open_house)
	add_child(house_page)
	house_page.assembled.connect(_house_staged)
	house_page.closed.connect(func(): (house_button if house_button.visible else blueprint_button).grab_focus())
	for modal in [blueprint_page, example_picker, house_page]:
		modal.visibility_changed.connect(func(): sheet.visible = not blueprint_page.visible and not example_picker.visible and not house_page.visible)


func open(ledger: WorkshopLedger, config: WorkshopSliceConfig, next_wave: int, equipped: WorkshopAttack,
		trial := false) -> void:
	_open_editor(ledger, config, false, false, equipped)
	_trial = trial
	var recipe := ContentCatalog.current().fusion(House.ID)
	_allow_house = recipe != null and ledger.next_wave >= recipe.not_before_wave
	_header.text = "波间画板  /  准备第 %d 波" % next_wave
	if _trial:
		_header.text = "墨屋试炼  /  准备第 %d 波" % next_wave
	else:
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
	_trial = false
	_allow_house = false
	_ledger = ledger
	_config = config
	_sandbox = sandbox
	_unlimited = unlimited
	_comparison_fold = sandbox and comparison_fold
	depart_button.text = "应用" if sandbox else "出发"
	cancel_button.visible = sandbox
	_instructions.text = EDIT_GUIDE
	_rules = ledger.rules()
	_draft = ledger.begin()
	_original_attacks.clear()
	var main_slot := ledger.main_slot()
	for i in WorkshopDraft.SLOT_LIMIT:
		_original_attacks.append(equipped if i == main_slot else _resolve(ledger.slot_strokes(i), ledger.recognized_slot(i)))
	_resolved = null
	_resolved_serial = -1
	_plan = null
	_selected_id = 0
	_message = ""
	select_button.set_pressed_no_signal(false)
	select_button.text = "选笔"
	grid.select_mode = false
	grid.tool = BoardStroke.Kind.LINE
	example_menu.clear()
	example_menu.add_item("画法参考 · 关闭", _rules.patterns.size())
	# Existing sandboxes address the original sketch examples by menu index.
	for basic in [false, true]:
		for i in _rules.patterns.size():
			var form := _rules.patterns[i].form
			if (form < GridPatternRecognizer.Form.STAR) == basic:
				example_menu.add_item(_config.profile(form).title, i)
	example_button.visible = sandbox
	blueprint_button.visible = not sandbox and blueprints != null
	_show_example(0)
	_candidate.text = grid.guide()
	for button in drawing_tools:
		button.set_pressed_no_signal(button == drawing_tools[0])
	grid.cancel_pencil()


func close() -> void:
	if example_picker.visible:
		example_picker.close()
	if house_page.visible:
		house_page.close()
	if blueprint_page.visible:
		blueprint_page.close()
	if _fusion.visible:
		_end_fusion()
	_slots.cancel_drag()
	hide()
	_draft = null
	_resolved = null
	_plan = null
	grid.cancel_pencil()


func show_issue(message: String) -> void:
	_message = message
	_refresh()


func _open_examples() -> void:
	if _draft == null or _fusion.visible or blueprint_page.visible or house_page.visible:
		return
	grid.cancel_pencil()
	_slots.cancel_drag()
	example_picker.open(_config, _rules, example_menu.get_selected_id() if example_menu.selected > 0 else -1, _sandbox)


func _choose_example(rule_index: int, load_draft: bool) -> void:
	if _draft == null or _fusion.visible or blueprint_page.visible or house_page.visible:
		return
	var index := example_menu.get_item_index(rule_index)
	if index > 0:
		_show_example(index)
		if _sandbox and load_draft:
			_load_example()


func _show_example(index: int) -> void:
	grid.cancel_pencil()
	grid.guide_lines.clear()
	example_menu.select(index)
	example_clear.visible = index > 0
	example_entry.text = "画法参考  ·  " + (example_menu.get_item_text(index) if index > 0 else "%d 件" % _rules.patterns.size())
	example_button.disabled = index == 0
	example_cost.text = ""
	if index > 0:
		var rule := _rules.patterns[example_menu.get_item_id(index)]
		grid.guide_lines = rule.example(_rules.grid_size)
		var cost := 0
		var hints: Array[String] = []
		for line in grid.guide_lines:
			cost += _rules.stroke_cost(line)
			if line.kind == BoardStroke.Kind.CIRCLE:
				hints.append("圆心在 (%d,%d)" % [line.a.x + 1, line.a.y + 1])
			if line.kind == BoardStroke.Kind.ARC:
				hints.append("弧经过 (%d,%d)" % [line.via.x + 1, line.via.y + 1])
		example_cost.text = "描金线试画 · 空栏 %s 墨" % BoardRules.format_ink(cost)
		if hints:
			example_cost.text += "\n左上 (1,1) · " + "，".join(hints)
	grid.queue_redraw()


func _load_example() -> void:
	if not _sandbox or _draft == null or example_menu.selected <= 0 or _fusion.visible or example_picker.visible or house_page.visible or blueprint_page.visible:
		return
	_message = _draft.try_example(_rules.patterns[example_menu.get_selected_id()])
	_selected_id = 0
	if _message.is_empty():
		example_menu.select(0)
		_show_example(0)
		_choose_tool(BoardStroke.Kind.LINE)
	_refresh()


func _open_house() -> void:
	if _sandbox or _draft == null or _fusion.visible or example_picker.visible or blueprint_page.visible or house_page.visible:
		return
	if not house_button.visible and (blueprints == null or not blueprints.knows(House.BLUEPRINT)):
		return
	grid.cancel_pencil()
	_slots.cancel_drag()
	house_page.open(_ledger, _draft)


func _house_staged() -> void:
	example_menu.select(0)
	_show_example(0)
	_choose_tool(BoardStroke.Kind.LINE)
	_candidate.text = "墨屋已加入草稿。出发才消耗材料和彩墨，按 Ctrl+Z 恢复两件。"


func _open_blueprints() -> void:
	if _sandbox or blueprints == null or _draft == null or _fusion.visible or example_picker.visible or house_page.visible or blueprint_page.visible:
		return
	grid.cancel_pencil()
	_slots.cancel_drag()
	blueprint_page.open(blueprints, _config, _ledger, _draft)


func _apply_blueprint(plan: BlueprintPage.Planner.Plan, confirmed: bool) -> void:
	if _sandbox or not blueprint_page.visible or _draft == null:
		return
	var issue := plan.check(_ledger, _draft, confirmed)
	if issue.is_empty():
		issue = _draft.draw_batch(plan.added, plan.replacing)
	blueprint_page.close()
	if not issue.is_empty():
		show_issue(issue)
		return
	example_menu.select(0)
	_show_example(0)
	_choose_tool(BoardStroke.Kind.LINE)
	_candidate.text = "图纸已写入草稿。按 Ctrl+Z 可整次撤销。"


func _choose_tool(index: int) -> void:
	grid.tool = index as BoardStroke.Kind
	select_button.set_pressed_no_signal(false)
	_set_select_mode(false)


func _edit_curve(line: BoardStroke) -> void:
	if _draft == null:
		return
	_message = _draft.append_stroke(line)
	if _message.is_empty():
		_selected_id = 0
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


func _expand_slot(weapon: bool) -> void:
	if _draft == null or _fusion.visible or house_page.visible or blueprint_page.visible or example_picker.visible:
		return
	_slots.cancel_drag()
	grid.cancel_pencil()
	_message = _draft.expand_slot(weapon)
	_refresh()


func _start_fusion() -> void:
	if _draft == null or fusion_button.disabled or _fusion.visible or example_picker.visible or house_page.visible or blueprint_page.visible:
		return
	_slots.cancel_drag()
	grid.cancel_pencil()
	_fusion.begin(_draft, _config, grid, _slots, _comparison_fold)


func _show_fusion() -> void:
	house_button.hide()
	_editing_tools.hide()
	for button in drawing_tools:
		button.hide()
	_details_panel.hide()
	depart_button.hide()
	cancel_button.hide()
	_fusion.toolbar.show()
	fuse_confirm_button.show()
	fuse_cancel_button.show()
	fuse_confirm_button.disabled = _fusion.result == null
	_instructions.text = "融合预览   ·   拖动拼入件   ·   R 旋转   ·   点其他卡片换件   ·   Esc 退出"
	var first := _fusion.first
	var second := _fusion.second
	_grid_caption.text = "固定  /  " + WorkshopSlots.slot_name(first)
	_candidate.add_theme_color_override(&"font_color", InkArt.TEAL if _fusion.issue.is_empty() else InkArt.RED)
	_candidate.text = "请选择另一件武器或素材，收在栏内的图形也可以参与。"
	_status.text = "预览不改变画板。确认融合只修改草稿，%s前可按 Ctrl+Z 撤销。" % ("应用" if _sandbox else "出发")
	_status.add_theme_color_override(&"font_color", InkArt.MUTED)
	if second < 0:
		return
	_grid_caption.text += "     ＋     拼入  /  %s     ·     %d°" % [WorkshopSlots.slot_name(second), _fusion.turns * 90]
	_candidate.text = _fusion.issue
	if _fusion.result != null:
		var target := WorkshopDraft.fusion_target(first, second)
		var freed := second if target == first else first
		_candidate.text = "融合为「%s」  ·  放入%s，腾出%s  ·  %s  ·  不另收墨" % [
				_fusion.result.title, WorkshopSlots.slot_name(target), WorkshopSlots.slot_name(freed),
				"出战" if WorkshopDraft.is_weapon(target) else "仅备用"]


func _end_fusion() -> void:
	_fusion.finish()
	_fusion.toolbar.hide()
	_editing_tools.show()
	for button in drawing_tools:
		button.show()
	_details_panel.show()
	depart_button.show()
	cancel_button.visible = _sandbox
	fuse_confirm_button.hide()
	fuse_cancel_button.hide()
	_instructions.text = EDIT_GUIDE
	_candidate.text = grid.guide()
	_candidate.add_theme_color_override(&"font_color", InkArt.TEAL)


func _cancel_fusion() -> void:
	_end_fusion()
	_refresh()


func _confirm_fusion() -> void:
	if not _fusion.visible or _fusion.result == null:
		return
	var title := _fusion.result.title
	var error := _draft.fuse_slots(_fusion.first, _fusion.second, _fusion.offset, _fusion.turns)
	_end_fusion()
	_finish_transfer()
	if error.is_empty():
		_candidate.text = "已融合为「%s」，可继续编辑。按 Ctrl+Z 恢复两件。" % title
	else:
		show_issue(error)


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
	for i in drawing_tools.size():
		drawing_tools[i].set_pressed_no_signal(not value and i == grid.tool)
	_candidate.text = grid.guide()
	grid.cancel_pencil()
	select_button.text = "选笔中" if value else "选笔"
	_select(0)


func _shortcut_input(event: InputEvent) -> void:
	if not visible or blueprint_page.visible or house_page.visible or example_picker.visible or _draft == null or not event is InputEventKey or not event.pressed or event.echo:
		return
	if _fusion.visible:
		if event.keycode == KEY_ESCAPE or (event.ctrl_pressed and event.keycode == KEY_Z):
			_cancel_fusion()
		elif event.keycode == KEY_R and not _fusion.rotate_button.disabled:
			_fusion.rotate_piece()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed and event.keycode == KEY_Z:
		_undo()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		grid.cancel_pencil()
		get_viewport().set_input_as_handled()


func _request_departure() -> void:
	if _draft != null and not _fusion.visible and not blueprint_page.visible and not house_page.visible and not example_picker.visible and not depart_button.disabled:
		departure_requested.emit(_draft)


func _resolve(lines: Array[BoardStroke], identified: GridPatternRecognizer.MatchResult) -> WorkshopAttack:
	if lines.is_empty():
		return null
	return WorkshopAttack.resolve(_config, identified, lines, _comparison_fold)


func equipped_attacks(draft: WorkshopDraft) -> Array[WorkshopAttack]:
	var result: Array[WorkshopAttack] = []
	for i in WorkshopDraft.WEAPON_SLOTS:
		var attack := _attacks[i] if draft == _draft and draft.edit_serial == _resolved_serial else _resolve(_ledger.slot_strokes(i), _ledger.recognized_slot(i))
		if attack != null:
			result.append(attack)
	return result


func _preview_candidate(a: Vector2i, b: Vector2i) -> void:
	if _draft == null or _plan == null or a == WorkshopGrid.NO_POINT:
		_candidate.text = grid.guide()
		return
	var trial: WorkshopDraft = _draft.fork_for_preview()
	var line := grid.candidate(a, b)
	var error := trial.append_stroke(line)
	if not error.is_empty():
		_candidate.text = "拟画 · " + error
		return
	var plan: WorkshopLedger.Quote = _ledger.preview_quote(_draft, trial)
	var strokes: Array[BoardStroke] = trial.strokes()
	var resolved: WorkshopAttack = WorkshopAttack.resolve(_config, plan.match_result, strokes, _comparison_fold)
	if resolved == null:
		_candidate.text = "拟画 · " + plan.error
		return
	var used: bool = false
	for stroke: BoardStroke in strokes:
		if stroke.same_path(line):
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
	for index in WorkshopDraft.SLOT_LIMIT:
		if _draft.on_board(index):
			placed += 1
	var current := WorkshopSlots.slot_name(_draft.editing_slot) if _draft.editing_slot >= 0 else "未选中"
	_grid_caption.text = "%d × %d 格点  /  在板 %d 件  /  %s · %d/%d 笔  /  每格 %s px" % [
		_rules.grid_size.x, _rules.grid_size.y, placed, current, strokes.size(), _rules.stroke_limit,
		str(_rules.world_px_per_grid).trim_suffix(".0")]
	stow_button.disabled = strokes.is_empty()
	undo_button.disabled = not _draft.can_undo()
	thicken_button.text = "加粗 · %s" % BoardRules.format_ink(_rules.thicken_price_centi)
	var locked := _draft.is_house(_draft.editing_slot)
	thicken_button.disabled = locked or selected == null or selected.thickness >= _rules.thick_limit
	erase_button.disabled = locked or selected == null
	depart_button.disabled = not plan.error.is_empty()
	var action: String = "应用" if _sandbox else "出发"
	var prefix: String = "无限试画 · 模拟黑墨" if _unlimited else "黑墨"
	_wallet.text = "%s %s   + 返 %s   − 花 %s   = %s剩 %s" % [prefix, BoardRules.format_ink(_ledger.balance),
		BoardRules.format_ink(plan.refunded), BoardRules.format_ink(plan.spent), action, BoardRules.format_ink(plan.balance_after)]
	if plan.expansion_cost > 0:
		_wallet.text += "   （含扩容 %s）" % BoardRules.format_ink(plan.expansion_cost)
	house_button.visible = _allow_house
	house_button.disabled = plan.building_house
	house_button.text = "已选墨屋" if plan.building_house else "造墨屋"
	if _trial:
		_hint.text = ("出发后移动留屋，绕着屋群引敌。" if plan.building_house else "点「造墨屋」预览配方，也可直接带两件出战。")
		_hint.text += "\n试炼仅记录墨屋的实战发现。"
	if house_button.visible:
		_wallet.text += "   /   彩墨 %d → %d" % [_ledger.color_ink, _ledger.color_ink - plan.color_spent]
	_wallet.add_theme_color_override(&"font_color", InkArt.RED if plan.balance_after < 0 and not _unlimited else InkArt.INK)
	if _resolved_serial != _draft.edit_serial or identified == null:
		_attacks.clear()
		for i in WorkshopDraft.SLOT_LIMIT:
			if _draft.edit_serial == 0:
				_attacks.append(_original_attacks[i])
			elif i == _draft.editing_slot:
				_attacks.append(WorkshopAttack.resolve(_config, identified, strokes, _comparison_fold))
			else:
				_attacks.append(_resolve(_draft.slot_strokes(i), _draft.recognized_slot(i)))
		_equipped = _original_attacks[_draft.editing_slot] if _draft.editing_slot >= 0 else null
		_resolved = _attacks[_draft.editing_slot] if _draft.editing_slot >= 0 and identified != null else null
		_resolved_serial = _draft.edit_serial
		_slots.update_slots(_draft, _attacks)
		slot_cards.assign(_slots.cards)
		while not slot_cards.back().visible:
			slot_cards.pop_back()
	var fusible := 0
	for i in WorkshopDraft.SLOT_LIMIT:
		if _attacks[i] != null and not _draft.is_house(i):
			fusible += 1
	fusion_button.disabled = locked or fusible < 2
	fusion_button.tooltip_text = "先点空栏画出第二件图形" if fusion_button.disabled else "固定当前图形，试拼另一件。确认前可比较多种拼法"
	var reserve := _draft.editing_slot >= 0 and not WorkshopDraft.is_weapon(_draft.editing_slot)
	_preview.show_attack(_resolved, _equipped, _rules.world_px_per_grid, reserve)
	_title.text = "待绘制" if _resolved == null else _resolved.title
	_title.add_theme_color_override(&"font_color", InkArt.MUTED if _resolved == null else _resolved.color)
	_summary.text = "拖动两个格点画出第一笔，或把已有图形拖回画板。" if _resolved == null else _resolved.summary
	if _draft.editing_slot < 0:
		_title.text = "选择图形" if placed > 0 else "空白画板"
		var available := _draft.first_empty_slot()
		_summary.text = ("点击栏位或板上标签继续编辑。直接作画将使用%s。" % WorkshopSlots.slot_name(available)
				if available >= 0 else "当前栏位都已放满。点击栏位或拖回画板继续编辑。")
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
		if _resolved.side_damage > 0.0:
			changes.append("主星 %.0f · 侧星 %.0f" % [_resolved.damage, _resolved.side_damage])
		else:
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
		if locked:
			_details.text = "移动 %.0f px 建屋  ·  最短间隔 %.2f 秒\n屋门每 %.2f 秒喷一轮  ·  每发 %.0f\n%s  ·  出战占 %d 格" % [
					WorkshopAttack.HOUSE_STEP, _resolved.cooldown, _resolved.pulse_gap, _resolved.damage,
					distance, _draft.slot_weight(_draft.editing_slot)]
	var status := "拖动和换栏免费。相接不会自动合并，点「融合」可预览不同拼法。%s前可撤销。" % action
	if selected != null:
		if selected.id > 0:
			status = "选中历史笔：实付 %s 黑墨，删除可返 %s。" % [BoardRules.format_ink(selected.paid_black_ink),
				BoardRules.format_ink(_rules.refund(selected.paid_black_ink))]
			if selected.thickness > 0:
				status += " 删除会失去加粗，加粗费不退。"
		else:
			status = "选中本次试画：%s时结构线花 %s；撤销不会产生退款。" % [
				action, BoardRules.format_ink(plan.new_costs.get(selected.id, 0))]
	if locked:
		status = House.LOCKED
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
