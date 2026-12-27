extends ColorRect
## Modal page of the regular workshop. Its previews never replace the
## workshop's active draft or alter the wallet.

const Book = preload("res://scripts/blueprints/blueprint_book.gd")
const Planner = preload("res://scripts/blueprints/blueprint_planner.gd")
## These early summaries only describe the attack. Later profiles already
## include a movement hint in the text shared with the workshop.
const TIPS := {
	&"pattern.line_extended": "挥完后退一步，等追兵靠近再折返。",
	&"pattern.triangle_wide": "贴着怪群边缘横移，别让敌人绕到背后。",
	&"pattern.hammer": "举锤时把追兵带到落点，锤头锁定后再微调站位。",
	&"pattern.star": "侧移让最危险的敌人留在正前方。",
	&"pattern.fish": "在两群敌人之间穿行，让双鱼分头追击。",
	&"pattern.eye": "绕到敌群一侧，让更多目标挤进扇面。",
	&"pattern.morning_star": "沿光晕飞行的方向带着追兵走。",
	&"pattern.umbrella": "迎着弹线短进，伞收起时侧移。",
	&"pattern.blade": "蓄力时沿直线后撤，把追兵引成一列。",
	&"pattern.fork": "在狭长的追兵队列前保持距离。",
	&"pattern.cane": "围着墨圈走，让追兵吃到第二次震击。",
	&"pattern.lightning": "绕到侧面，让最近的目标挡在敌群前面。",
	&"pattern.bomb": "绕落点走小圈，将追兵留在爆炸范围里。",
	&"pattern.bow": "拉开距离，让敌人排成一线。",
	&"pattern.anchor": "让远处的敌人靠近落锚点，再横移拉回船锚。",
}

signal apply_requested(plan: Planner.Plan, confirmed: bool)
signal closed
signal recipe_requested

var _book: Book
var _config: WorkshopSliceConfig
var _ledger: WorkshopLedger
var _draft: WorkshopDraft
var _plan: Planner.Plan
var _confirmed := false
var _selected: StringName
var _rule: WorkshopPatternRule
var _variants: HBoxContainer
var _buttons: VBoxContainer
var _heading: Label
var _title: Label
var _summary: Label
var _drawing: Control
var _status: Label
var _price: Label
var _warning: Label
var _retry: Button
var _apply: Button
var _back: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#24271f99")
	theme = InkType.theme()
	var sheet := Panel.new()
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sheet.offset_left = -504
	sheet.offset_right = 504
	sheet.offset_top = -272
	sheet.offset_bottom = 272
	var stack := VBoxContainer.new()
	sheet.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.offset_left = 24
	stack.offset_right = -24
	stack.offset_top = 18
	stack.offset_bottom = -18
	stack.add_theme_constant_override(&"separation", 10)
	var header := HBoxContainer.new()
	stack.add_child(header)
	_heading = _label(header, 24)
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(header, 15, "出战命中或挡弹后收录，失败也保留。").add_theme_color_override(&"font_color", InkArt.MUTED)
	stack.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	stack.add_child(row)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", 18)
	var list := ScrollContainer.new()
	list.custom_minimum_size.x = 192
	list.follow_focus = true
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(list)
	_buttons = VBoxContainer.new()
	_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(_buttons)
	_drawing = Control.new()
	_drawing.custom_minimum_size.x = 410
	row.add_child(_drawing)
	_drawing.draw.connect(_render)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override(&"separation", 12)
	row.add_child(details)
	_title = _label(details, 23)
	_variants = HBoxContainer.new()
	details.add_child(_variants)
	_summary = _label(details, 16)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(HSeparator.new())
	_status = _label(details, 18)
	_price = _label(details, 16)
	_price.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning = _label(details, 15)
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning.add_theme_color_override(&"font_color", InkArt.RED)
	stack.add_child(HSeparator.new())
	var footer := HBoxContainer.new()
	stack.add_child(footer)
	_label(footer, 15, "仅写入草稿，可撤销。出发时与手绘一起结算。").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_retry = _button(footer, "重试保存", _retry_save)
	_back = _button(footer, "返回画板", close)
	_apply = _button(footer, "画入当前栏", _request)
	_apply.custom_minimum_size = Vector2(160, 40)
	_apply.add_theme_stylebox_override(&"normal", InkType.box(Color("#d4e5d6"), InkArt.TEAL, 2))
	hide()


func _label(parent: Control, font_size: int, title := "") -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	parent.add_child(button)
	button.pressed.connect(action)
	return button


func open(book: Book, config: WorkshopSliceConfig, ledger: WorkshopLedger, draft: WorkshopDraft) -> void:
	_book = book
	_config = config
	_ledger = ledger
	_draft = draft
	show()
	_list()


func close() -> void:
	hide()
	_plan = null
	_draft = null
	_ledger = null
	closed.emit()


func _retry_save() -> void:
	_book.retry()
	_list()


func _list() -> void:
	for old in _buttons.get_children():
		_buttons.remove_child(old)
		old.queue_free()
	var entries := _book.entries()
	_heading.text = "实战图纸  /  已收录 %d 件" % entries.size()
	_retry.visible = not _book.issue.is_empty()
	if _selected not in entries:
		_selected = entries.front() if not entries.is_empty() else &""
	for id in entries:
		if id == Book.House.BLUEPRINT:
			_button(_buttons, "墨屋  ·  配方", _open_recipe)
			continue
		var profile := _config.profile(_book.rules[id].form)
		var button := _button(_buttons, profile.title, _pick.bind(id))
		button.toggle_mode = true
		button.set_meta(&"id", id)
		if id == _selected:
			button.grab_focus()
	_pick(_selected)


func _open_recipe() -> void:
	close()
	recipe_requested.emit()


func _pick(id: StringName) -> void:
	_selected = id
	for button: Button in _buttons.get_children():
		if button.has_meta(&"id"):
			button.set_pressed_no_signal(button.get_meta(&"id") == id)
	for old in _variants.get_children():
		_variants.remove_child(old)
		old.queue_free()
	_variants.hide()
	if _book.knows(id):
		for rule in _book.templates.values():
			if rule.blueprint_id != id:
				continue
			var label := _config.profile(rule.form).title
			var button := _button(_variants, label, _variant.bind(rule))
			button.toggle_mode = true
			button.set_meta(&"pattern", rule.id)
		_variants.visible = _variants.get_child_count() > 1
	_variant(_book.rules.get(id))


func _variant(rule: WorkshopPatternRule) -> void:
	_rule = rule
	_confirmed = false
	_drawing.queue_redraw()
	for button: Button in _variants.get_children():
		button.set_pressed_no_signal(button.get_meta(&"pattern") == rule.id)
	_plan = Planner.plan(_book, _selected, _ledger, _draft, rule.id if rule != null else &"")
	_apply.disabled = not _plan.issue.is_empty() or _plan.added.is_empty()
	_apply.text = "替换当前图形…" if _plan.replacing else "画入当前栏"
	_warning.text = _book.issue if not _book.issue.is_empty() else _plan.issue
	_title.text = "暂未收录"
	_summary.text = "用亲手画的武器在下一波命中敌人试试。"
	_status.text = ""
	_price.text = ""
	if rule == null:
		return
	var profile := _config.profile(rule.form)
	_title.text = profile.title
	_summary.text = profile.summary
	if TIPS.has(rule.id):
		_summary.text += "\n" + TIPS[rule.id]
	if _plan.quote == null:
		return
	var quote := _plan.quote
	_status.text = "%s  ·  %s" % [WorkshopSlots.slot_name(_draft.editing_slot), _plan.label]
	var alert := _plan.replacing or not _plan.issue.is_empty()
	_status.add_theme_color_override(&"font_color", InkArt.RED if alert else InkArt.TEAL)
	var delta := _ledger.quote(_draft).balance_after - quote.balance_after
	_price.text = "新增 %d 笔  ·  %s %s 墨\n出发后剩余 %s 墨" % [
		_plan.added.size(), "净花" if delta >= 0 else "净返", BoardRules.format_ink(absi(delta)),
		BoardRules.format_ink(quote.balance_after)]
	if _plan.replacing:
		_price.text += "\n\n也可返回画板，另选空栏。"
		if quote.lost_thickened_strokes > 0:
			_price.text += " 本次出发会失去 %d 笔加粗。" % quote.lost_thickened_strokes


func _render() -> void:
	if _plan == null or _rule == null or not _book.knows(_selected):
		return
	var size_grid := _config.board.grid_size
	var board := Rect2(Vector2.ZERO, _drawing.size - Vector2(0, 34))
	_drawing.draw_rect(board, Color("#f4efe1"))
	var span := Vector2(size_grid - Vector2i.ONE)
	var step := minf((board.size.x - 38) / span.x, (board.size.y - 38) / span.y)
	var origin := (board.size - span * step) * 0.5
	for i in size_grid.x:
		for j in size_grid.y:
			_drawing.draw_circle(origin + Vector2(i, j) * step, 2.4, Color("#b5ad96"))
	var caption := "深色为保留笔画  ·  青色为新增笔画"
	if _plan.preview == null:
		caption = "标准画法"
		for line in _rule.example(size_grid):
			line.draw_on(_drawing, origin, step, InkArt.TEAL, 4)
	else:
		if _plan.replacing:
			caption = "替换预览  ·  仅影响当前栏"
		else:
			for line in _draft.strokes():
				line.draw_on(_drawing, origin, step, InkArt.INK, 4 + line.thickness)
		for line in _plan.added:
			line.draw_on(_drawing, origin, step, InkArt.TEAL, 4)
	_drawing.draw_string(InkType.font(), Vector2(0, _drawing.size.y - 8), caption,
			HORIZONTAL_ALIGNMENT_CENTER, board.size.x, 15, InkArt.MUTED)


func _request() -> void:
	if not visible or _apply.disabled:
		return
	if _plan.replacing and not _confirmed:
		_confirmed = true
		_apply.text = "确认替换"
		_warning.text = "确定替换%s的 %d 笔？未保留的付费笔画按折损返墨，加粗费不退。" % [
				WorkshopSlots.slot_name(_draft.editing_slot), _draft.strokes().size()]
		_back.grab_focus()
		return
	_warning.text = _plan.check(_ledger, _draft, _confirmed)
	if _warning.text.is_empty():
		apply_requested.emit(_plan, _confirmed)


func _shortcut_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or (event.ctrl_pressed and event.keycode == KEY_Z):
			get_viewport().set_input_as_handled()
			close()
