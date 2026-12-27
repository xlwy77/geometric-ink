extends VBoxContainer

## The fusion picker keeps just a transform and the input indices. No moves or
## purchases are applied until the editor accepts the current preview.
const Join = preload("res://scripts/progression/workshop/workshop_join.gd")

signal preview_changed
signal cancelled

var first := -1
var second := -1
var offset := Vector2i.ZERO
var turns := 0
var result: WorkshopAttack
var issue := ""
var options: Array[Button] = []
var toolbar := HBoxContainer.new()
var rotate_button: Button
var original_button: Button
var swap_button: Button

var _draft: WorkshopDraft
var _config: WorkshopSliceConfig
var _rules: BoardRules
var _comparison_fold: bool
var _grid: WorkshopGrid
var _slots: WorkshopSlots
var _fixed: Array[BoardStroke] = []
var _mobile: Array[BoardStroke] = []
var _before: WorkshopAttack
var _suggestions: Array[Dictionary] = []
var _title: Label
var _caption: Label
var _preview: WorkshopAttackPreview
var _stats: Label
var _choices: GridContainer
var _guide: Label
var _press := -1
var _start: Vector2
var _start_offset: Vector2i
var _dragging := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 7)
	_title = _label(24)
	_caption = _label(15)
	_preview = WorkshopAttackPreview.new()
	_preview.custom_minimum_size.y = 126
	add_child(_preview)
	_stats = _label(15)
	add_child(HSeparator.new())
	_guide = _label(15)
	_guide.add_theme_color_override(&"font_color", InkArt.TEAL)
	_choices = GridContainer.new()
	_choices.columns = 3
	_choices.add_theme_constant_override(&"h_separation", 6)
	_choices.add_theme_constant_override(&"v_separation", 6)
	add_child(_choices)
	original_button = _tool("原位", _original)
	original_button.tooltip_text = "回到两件在草稿中的原始位置"
	rotate_button = _tool("旋转 90°", rotate_piece)
	rotate_button.tooltip_text = "顺时针旋转拼入件，也可以按 R"
	swap_button = _tool("交换固定件", _swap)
	swap_button.tooltip_text = "改用另一件固定，重新推荐拼法"
	hide()


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", font_size)
	add_child(label)
	return label


func _tool(title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	toolbar.add_child(button)
	return button


func begin(draft: WorkshopDraft, config: WorkshopSliceConfig, grid: WorkshopGrid, slots: WorkshopSlots, comparison: bool) -> void:
	_grid = grid
	_slots = slots
	_config = config
	_comparison_fold = comparison
	_rules = draft.rules()
	_draft = draft
	var occupied: Array[int] = []
	for i in WorkshopDraft.SLOT_LIMIT:
		if not draft.is_house(i) and not draft.slot_strokes(i).is_empty():
			occupied.append(i)
	if occupied.size() < 2:
		return
	first = draft.editing_slot if draft.editing_slot in occupied else occupied[0]
	occupied.erase(first)
	show()
	_slots.fusion_input = _pointer
	_pair(occupied[0] if occupied.size() == 1 else -1)


func finish() -> void:
	if not visible:
		return
	hide()
	_slots.fusion_input = Callable()
	_slots.show_pair(-1, -1)
	_grid.mouse_default_cursor_shape = CURSOR_CROSS
	_clear_options()
	_draft = null
	_press = -1
	_dragging = false
	first = -1
	second = -1
	result = null


func _resolve(lines: Array[BoardStroke]) -> WorkshopAttack:
	return WorkshopAttack.resolve(_config, GridPatternRecognizer.recognize(lines, _rules), lines, _comparison_fold)


func _pair(index: int) -> void:
	second = index
	_slots.show_pair(first, second)
	_fixed = _draft.slot_strokes(first)
	_mobile = _draft.slot_strokes(second)
	_before = _resolve(_fixed)
	_clear_options()
	turns = 0
	offset = Vector2i.ZERO
	for button: Button in [rotate_button, original_button, swap_button]:
		button.disabled = second < 0
	if second >= 0:
		_suggestions = Join.suggestions(_fixed, _mobile, _rules)
		for i in _suggestions.size():
			_option(i, _suggestions[i])
		# A deliberate placement always takes precedence over recommendations.
		if not _suggestions.is_empty() and not Join.error(_fixed, _mobile, _rules).is_empty():
			_choose(0)
			return
	_update()


func _clear_options() -> void:
	for button in options:
		_choices.remove_child(button)
		button.queue_free()
	options.clear()
	_suggestions.clear()


func _option(i: int, pose: Dictionary) -> void:
	var shifted := Join.transform(_mobile, pose.offset, pose.turns)
	var combined := BoardStroke.copies(_fixed)
	combined.append_array(shifted)
	combined.sort_custom(BoardStroke.by_age)
	var attack := _resolve(combined)
	var card := Button.new()
	card.custom_minimum_size = Vector2(108, 78)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.toggle_mode = true
	card.accessibility_name = "拼法 %d · %s" % [i + 1, attack.title]
	card.tooltip_text = "%s · %s · 单击 %.0f" % [attack.title, attack.range_label(), attack.damage]
	card.pressed.connect(_choose.bind(i))
	card.draw.connect(_draw_option.bind(card, shifted, attack.title))
	_choices.add_child(card)
	options.append(card)


func _draw_option(card: Button, shifted: Array[BoardStroke], title: String) -> void:
	var bounds := _bounds(_fixed).merge(_bounds(shifted))
	var scale_unit := minf((card.size.x - 24.0) / maxf(bounds.size.x, 1), 37.0 / maxf(bounds.size.y, 1))
	var center := Vector2(card.size.x * 0.5, 26) - bounds.get_center() * scale_unit
	for index in [first, second]:
		for line: BoardStroke in (_fixed if index == first else shifted):
			line.draw_on(card, center, scale_unit,
					WorkshopGrid.SLOT_COLORS[index], 2.6 + line.thickness * 0.7)
	card.draw_string(InkType.font(), Vector2(0, 68), title, HORIZONTAL_ALIGNMENT_CENTER, card.size.x, 14, InkArt.INK)


func _bounds(lines: Array[BoardStroke]) -> Rect2:
	var box := Rect2(Vector2(lines[0].a), Vector2.ZERO)
	for line in lines:
		box = box.merge(line.bounds())
	return box


func _choose(i: int) -> void:
	offset = _suggestions[i].offset
	turns = _suggestions[i].turns
	_update()


func _swap() -> void:
	var previous := first
	first = second
	_pair(previous)


func _original() -> void:
	turns = 0
	offset = Vector2i.ZERO
	_update()


func rotate_piece() -> void:
	if second < 0:
		return
	var origin := _bounds(Join.transform(_mobile, offset, turns)).get_center()
	var next := (turns + 1) % 4
	var bounds := _bounds(Join.transform(_mobile, Vector2i.ZERO, next))
	if bounds.size.x >= _rules.grid_size.x or bounds.size.y >= _rules.grid_size.y:
		_caption.text = "旋转后超出画板，试试交换固定件。"
		return
	turns = next
	# Round the two local anchors independently. Otherwise half-grid centres
	# walk across the board on repeated quarter turns of odd-length strokes.
	var anchor := Vector2i(bounds.position) + Vector2i((bounds.size * 0.5).round())
	offset = _clamp(bounds, Vector2i(origin.round()) - anchor)
	_update()


func _clamp(bounds: Rect2, shift: Vector2i) -> Vector2i:
	var box := bounds.grow(-0.0001)
	return shift.clamp(-Vector2i(box.position.floor()), _rules.grid_size - Vector2i.ONE - Vector2i(box.end.ceil()))


func _update() -> void:
	result = null
	issue = ""
	var moved := Join.transform(_mobile, offset, turns)
	var tail := false
	if second >= 0:
		issue = Join.error(_fixed, moved, _rules)
		if issue.is_empty():
			var combined := BoardStroke.copies(_fixed)
			combined.append_array(moved)
			combined.sort_custom(BoardStroke.by_age)
			var identified := GridPatternRecognizer.recognize(combined, _rules)
			tail = identified.tail_id != 0
			result = WorkshopAttack.resolve(_config, identified, combined, _comparison_fold)
	_grid.preview_pair(_draft, first, second, moved, result != null)
	for i in options.size():
		options[i].set_pressed_no_signal(_suggestions[i].offset == offset and _suggestions[i].turns == turns)
		options[i].queue_redraw()
	_title.text = "选择第二件" if second < 0 else "暂时无法融合" if result == null else "融合后  /  " + result.title
	_title.add_theme_color_override(&"font_color", InkArt.TEAL if issue.is_empty() else InkArt.RED)
	_preview.visible = result != null
	_stats.visible = result != null
	_guide.text = "推荐拼法  ·  点击查看" if options.size() > 0 else "可以直接拖动拼入件调整接点"
	if second < 0:
		_caption.text = "已固定%s。点击左侧另一张卡片或画板上的图形，即可比较拼法。" % WorkshopSlots.slot_name(first)
		_guide.text = "试一试\n\n两条长棍首尾相接，可以接长或拼成折角。\n\n把直柄接在矩形长边中点，试试能否拼出锤子。"
	elif result == null:
		_caption.text = "拖动拼入件，让它的一端落在固定件的端点或线身上。"
		if options.is_empty():
			_guide.text = "没有找到可用拼法。可换一件，或退出预览调整原图。"
	else:
		_caption.text = result.summary
		_preview.show_attack(result, _before, _rules.world_px_per_grid, false, true)
		_stats.text = "%s\n单击 %.0f  /  间隔 %.2f 秒%s" % [result.range_label(), result.damage, result.cooldown,
				"  /  单尾不参战" if tail else ""]
	preview_changed.emit()


func _pointer(event: InputEventMouse, index: int) -> void:
	var board_event := index == WorkshopSlots.BOARD
	var control: Control = _grid if board_event else _slots.cards[index]
	var point: Vector2 = control.get_global_transform() * event.position
	var hit := _grid.drawing_at(event.position) if board_event else index
	if _draft.is_house(hit):
		hit = -1
	if board_event:
		_grid.mouse_default_cursor_shape = Control.CURSOR_DRAG if hit >= 0 and hit != first else Control.CURSOR_ARROW
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		cancelled.emit()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_press = hit if hit >= 0 and hit != first and not _draft.slot_strokes(hit).is_empty() else -1
		_start = point
		_dragging = false
		_start_offset = offset if hit == second else Vector2i.ZERO
		return
	if _press < 0:
		return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return
	var new_partner := false
	if _grid.get_global_rect().has_point(point) and point.distance_to(_start) >= 5.0:
		if not _dragging and _press != second:
			_pair(_press)
			turns = 0
			new_partner = true
		_dragging = true
	if _dragging:
		var bounds := _bounds(Join.transform(_mobile, Vector2i.ZERO, turns))
		var delta := _start_offset + _grid.movement_cells(point - _start)
		if not board_event:
			delta = _grid.nearest_cell(point - _grid.global_position) - Vector2i(bounds.get_center().round())
		delta = _clamp(bounds, delta)
		if new_partner or delta != offset:
			offset = delta
			_update()
	if event is InputEventMouseButton and not event.pressed:
		if not _dragging and _press != second and point.distance_to(_start) < 5.0:
			_pair(_press)
		_press = -1
		_dragging = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_press = -1
		_dragging = false
