extends ColorRect
## A read-only catalog of playable templates. The workshop owns all drawing,
## undo, payment and unlock logic. Reference selection passes a rule index.
signal chosen(index: int, load_draft: bool)
signal closed

const COLUMNS := 4
const PAGE_SIZE := 12
const GROUPS := ["全部", "开放线条", "闭合轮廓", "圆与弧", "三笔以内"]
const STEP_INK := Color("#aa581b")
const EDGE := Color("#c9bfa7")


class Example:
	var title: String
	var summary: String
	var search: String
	var strokes: Array[BoardStroke]
	var bounds: Rect2
	var price := 0
	var group := 1
	var ink: Color

	func _init(rule: WorkshopPatternRule, board: BoardRules, profile: WorkshopSliceConfig.CombatProfile) -> void:
		title = profile.title
		summary = profile.summary
		ink = profile.color
		strokes = rule.example(board.grid_size)
		bounds = strokes[0].bounds()
		for line in strokes:
			bounds = bounds.merge(line.bounds())
			price += board.stroke_cost(line)
			if line.kind != BoardStroke.Kind.LINE:
				group = 3
		if group != 3 and GridPatternRecognizer.recognize(strokes, board).rings > 0:
			group = 2
		search = (title + " " + summary + " " + str(rule.id) + " " + GROUPS[group]).to_lower()


var search := LineEdit.new()
var cards: Array[Button] = []
var tabs: Array[Button] = []
var selected := -1
var page := 0
var matches: Array[int] = []
var trace_button: Button
var load_button: Button
var _examples: Array[Example] = []
var _grid: Vector2i
var _group := 0
var _step := -1
var _heading: Label
var _price: Label
var _summary: Label
var _coordinates: Label
var _counter: Label
var _previous: Button
var _next: Button
var _detail: VBoxContainer
var _sample := Control.new()
var _steps: Array[Button] = []
var _notice: Label
var _empty: Label


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#24271f99")
	theme = InkType.theme()
	var sheet := Panel.new()
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(PRESET_CENTER)
	sheet.offset_left = -558
	sheet.offset_right = 558
	sheet.offset_top = -315
	sheet.offset_bottom = 315
	var stack := VBoxContainer.new()
	sheet.add_child(stack)
	stack.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stack.offset_left = 22
	stack.offset_right = -22
	stack.offset_top = 18
	stack.offset_bottom = -18
	stack.add_theme_constant_override(&"separation", 12)
	var head := _row(stack)
	_label(head, "画法参考", 26)
	_notice = _label(head, "", 15, InkArt.MUTED)
	_notice.size_flags_horizontal = SIZE_EXPAND_FILL
	_button(head, "返回画板  Esc", close)
	stack.add_child(HSeparator.new())
	var filters := _row(stack)
	search.placeholder_text = "搜索名称或效果，如「穿透」"
	search.clear_button_enabled = true
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.add_theme_stylebox_override(&"normal", InkType.box(Color("#fffef9"), EDGE))
	search.add_theme_stylebox_override(&"focus", InkType.box(Color.TRANSPARENT, InkArt.TEAL, 2))
	search.add_theme_color_override(&"font_color", InkArt.INK)
	search.add_theme_color_override(&"font_placeholder_color", InkArt.MUTED)
	search.add_theme_color_override(&"caret_color", InkArt.TEAL)
	search.text_changed.connect(func(_query): _filter(_group))
	search.text_submitted.connect(func(_query): _choose(false))
	filters.add_child(search)
	for i in GROUPS.size():
		var button := _button(filters, GROUPS[i], _filter.bind(i))
		button.toggle_mode = true
		tabs.append(button)
	var body := _row(stack)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 674
	body.add_child(left)
	var shelf := Control.new()
	shelf.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(shelf)
	shelf.gui_input.connect(_wheel)
	var gallery := GridContainer.new()
	shelf.add_child(gallery)
	gallery.columns = COLUMNS
	gallery.add_theme_constant_override(&"h_separation", 10)
	gallery.add_theme_constant_override(&"v_separation", 10)
	gallery.mouse_filter = MOUSE_FILTER_PASS
	for i in PAGE_SIZE:
		var card := _button(gallery, "", _pick.bind(i))
		card.custom_minimum_size = Vector2(161, 130)
		card.toggle_mode = true
		card.mouse_filter = MOUSE_FILTER_PASS
		card.draw.connect(_draw_card.bind(i))
		cards.append(card)
	_empty = _label(shelf, "没有匹配的画法，换个词或切回全部试试。", 17, InkArt.MUTED)
	_empty.set_anchors_and_offsets_preset(PRESET_CENTER)
	var pager := _row(left)
	_previous = _button(pager, "上一页", _turn.bind(-1))
	_counter = _label(pager, "", 15, InkArt.MUTED)
	_counter.size_flags_horizontal = SIZE_EXPAND_FILL
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next = _button(pager, "下一页", _turn.bind(1))
	body.add_child(VSeparator.new())
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = SIZE_EXPAND_FILL
	_detail.add_theme_constant_override(&"separation", 8)
	body.add_child(_detail)
	var title := _row(_detail)
	_heading = _label(title, "", 23)
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	_price = _label(title, "", 15, InkArt.MUTED)
	_detail.add_child(_sample)
	_sample.size_flags_vertical = SIZE_EXPAND_FILL
	_sample.draw.connect(_draw_sample)
	var steps := _row(_detail)
	_steps.append(_button(steps, "上一笔", _advance.bind(-1)))
	_steps.append(_button(steps, "全部", _show_step.bind(-1)))
	_steps.append(_button(steps, "下一笔", _advance.bind(1)))
	_steps[1].size_flags_horizontal = SIZE_EXPAND_FILL
	_coordinates = _label(_detail, "", 15, STEP_INK)
	_coordinates.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary = _label(_detail, "", 15)
	_summary.custom_minimum_size.y = 64
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.max_lines_visible = 3
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var actions := _row(_detail)
	trace_button = _button(actions, "显示金色描线", _choose.bind(false))
	trace_button.size_flags_horizontal = SIZE_EXPAND_FILL
	trace_button.add_theme_stylebox_override(&"normal", InkType.box(Color("#d4e5d6"), InkArt.TEAL, 2))
	load_button = _button(actions, "载入当前栏", _choose.bind(true))
	load_button.size_flags_horizontal = SIZE_EXPAND_FILL


func open(config: WorkshopSliceConfig, board: BoardRules, current: int, sandbox: bool) -> void:
	_examples.clear()
	_grid = board.grid_size
	for rule in board.patterns:
		_examples.append(Example.new(rule, board, config.profile(rule.form)))
	load_button.visible = sandbox
	_notice.text = "可描线，也可载入当前栏替换草稿。载入后可撤销。" if sandbox else "选中后按金线手绘。想直接补画已发现的武器，请用「实战图纸」。"
	search.text = ""
	show()
	_filter(0, current)
	search.grab_focus()


func close() -> void:
	hide()
	_examples.clear()
	closed.emit()


func _choose(load_draft: bool) -> void:
	if not visible or selected < 0 or (load_draft and not load_button.visible):
		return
	var index := selected
	close()
	chosen.emit(index, load_draft)


func _filter(group: int, retain := -1) -> void:
	_group = group
	var query := search.text.strip_edges().to_lower()
	var counts := PackedInt32Array()
	counts.resize(GROUPS.size())
	matches.clear()
	for i in _examples.size():
		var entry := _examples[i]
		if not query.is_empty() and not entry.search.contains(query):
			continue
		counts[0] += 1
		counts[entry.group] += 1
		var easy := entry.strokes.size() <= 3
		if easy:
			counts[4] += 1
		if group == 0 or group == entry.group or (group == 4 and easy):
			matches.append(i)
	for i in tabs.size():
		tabs[i].text = "%s %d" % [GROUPS[i], counts[i]]
		tabs[i].set_pressed_no_signal(i == group)
	@warning_ignore("integer_division")
	page = maxi(0, matches.find(retain)) / PAGE_SIZE
	_page(retain)


func _turn(direction: int) -> void:
	if page + direction < 0 or (page + direction) * PAGE_SIZE >= matches.size():
		return
	page += direction
	_page(-1)


func _wheel(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		accept_event()


func _page(retain: int) -> void:
	var first := page * PAGE_SIZE
	for i in cards.size():
		var card := cards[i]
		card.visible = first + i < matches.size()
		if card.visible:
			var entry := _examples[matches[first + i]]
			card.accessibility_name = "%s，%d 笔" % [entry.title, entry.strokes.size()]
			card.queue_redraw()
	_previous.disabled = page == 0
	_next.disabled = first + PAGE_SIZE >= matches.size()
	_empty.visible = matches.is_empty()
	_detail.visible = not _empty.visible
	_counter.text = "共 %d 件" % matches.size()
	if not matches.is_empty():
		_counter.text += "   /   第 %d 页，共 %d 页   ·   滚轮翻页" % [page + 1, ceili(float(matches.size()) / PAGE_SIZE)]
	_pick(matches.find(retain) - first if retain in matches else 0)


func _pick(cell: int) -> void:
	selected = -1 if matches.is_empty() else matches[page * PAGE_SIZE + cell]
	for i in cards.size():
		cards[i].set_pressed_no_signal(i == cell and selected >= 0)
	if selected < 0:
		return
	var entry := _examples[selected]
	_heading.text = entry.title
	_heading.add_theme_color_override(&"font_color", entry.ink)
	_price.text = "%d 笔   ·   空栏 %s 墨" % [entry.strokes.size(), BoardRules.format_ink(entry.price)]
	_summary.text = entry.summary
	_summary.tooltip_text = entry.summary
	_show_step(-1)


func _advance(direction: int) -> void:
	var count := _examples[selected].strokes.size()
	_show_step(posmod(_step + 1 + direction, count + 1) - 1)


func _show_step(step: int) -> void:
	_step = step
	var entry := _examples[selected]
	_sample.queue_redraw()
	_steps[1].text = "完整画法" if step < 0 else "第 %d 笔  ·  看全图" % (step + 1)
	_coordinates.text = "点击「下一笔」查看落笔位置"
	if step < 0:
		return
	var line := entry.strokes[step]
	var points := "%s → %s" % [line.a + Vector2i.ONE, line.b + Vector2i.ONE]
	match line.kind:
		BoardStroke.Kind.CIRCLE:
			_coordinates.text = "圆规    圆心 " + points
		BoardStroke.Kind.ARC:
			_coordinates.text = "三点弧    %s → %s → %s" % [line.a + Vector2i.ONE, line.via + Vector2i.ONE, line.b + Vector2i.ONE]
		_:
			_coordinates.text = "直线    " + points


func _draw_card(cell: int) -> void:
	var card := cards[cell]
	var entry := _examples[matches[page * PAGE_SIZE + cell]]
	var area := Rect2(13, 12, card.size.x - 26, card.size.y - 58)
	var spacing := minf(area.size.x / maxf(entry.bounds.size.x, 4.0), area.size.y / maxf(entry.bounds.size.y, 1.0))
	var origin := area.get_center() - entry.bounds.get_center() * spacing
	for line in entry.strokes:
		line.draw_on(card, origin, spacing, entry.ink, 2.5)
	card.draw_string(InkType.font(), Vector2(12, card.size.y - 14), entry.title, HORIZONTAL_ALIGNMENT_LEFT, card.size.x - 58, 16, InkArt.INK)
	card.draw_string(InkType.font(), Vector2(0, card.size.y - 14), "%d 笔" % entry.strokes.size(),
		HORIZONTAL_ALIGNMENT_RIGHT, card.size.x - 12, 13, InkArt.MUTED)


func _draw_sample() -> void:
	if selected < 0:
		return
	var strokes := _examples[selected].strokes
	var last := _grid - Vector2i.ONE
	var spacing := minf((_sample.size.x - 52.0) / last.x, (_sample.size.y - 52.0) / last.y)
	var origin := (_sample.size - Vector2(last) * spacing) * 0.5
	_sample.draw_style_box(InkType.box(Color("#f8f2e3"), EDGE), Rect2(Vector2.ZERO, _sample.size))
	for x in _grid.x:
		var top := origin + Vector2(x * spacing, 0)
		_sample.draw_string(InkType.font(), top + Vector2(-9, -8), str(x + 1), HORIZONTAL_ALIGNMENT_CENTER, 18, 13, InkArt.MUTED)
		for y in _grid.y:
			var point := top + Vector2(0, y * spacing)
			_sample.draw_circle(point, 2.0, Color("#aaa28d"))
			if x == 0:
				_sample.draw_string(InkType.font(), point + Vector2(-27, 5), str(y + 1), HORIZONTAL_ALIGNMENT_CENTER, 18, 13, InkArt.MUTED)
	for i in strokes.size():
		if i != _step:
			strokes[i].draw_on(_sample, origin, spacing, InkArt.INK if _step < 0 or i < _step else Color(InkArt.INK, 0.16), 3.5)
	if _step >= 0:
		var line := strokes[_step]
		line.draw_on(_sample, origin, spacing, STEP_INK, 4.0)
		_sample.draw_circle(origin + Vector2(line.a) * spacing, 5.0, STEP_INK)
		_sample.draw_circle(origin + Vector2(line.b) * spacing, 5.0, STEP_INK, false, 2.0)
		if line.kind == BoardStroke.Kind.ARC:
			_sample.draw_circle(origin + Vector2(line.via) * spacing, 4.0, InkArt.TEAL)


# Intercept Escape before the focused search box can consume the key.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
		elif event.ctrl_pressed and event.keycode == KEY_F:
			get_viewport().set_input_as_handled()
			search.grab_focus()
			search.select_all()


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	parent.add_child(row)
	return row


func _label(parent: Control, text: String, size_px: int, ink := InkArt.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size_px)
	label.add_theme_color_override(&"font_color", ink)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button
