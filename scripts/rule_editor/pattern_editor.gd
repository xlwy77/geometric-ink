extends Control

const Book = preload("pattern_book.gd")
const Canvas = preload("pattern_canvas.gd")
const Store = preload("res://scripts/shape_library/shape_store.gd")
const Form = WorkshopForms.Form
const DARK := Color("#293632")
const GREEN := Color("#16695c")
const MUTED := Color("#606d66")
const RED := Color("#a04432")
const PAPER := Color("#fffdf4")
const EDGE := Color("#cecbb7")
const ACTIVE := Color("#dcebe1")

var book := Book.new()
var library: Array
var index := 0
var selected := 0
var _initial := ""
var _confirm := ConfirmationDialog.new()
var _action := Callable()
var _list := ItemList.new()
var _filter := LineEdit.new()
var _id := LineEdit.new()
var _blueprint := LineEdit.new()
var _priority := SpinBox.new()
var _form := OptionButton.new()
var _geometry := OptionButton.new()
var _expected := OptionButton.new()
var _source := OptionButton.new()
var _boards: Array[Canvas] = [Canvas.new(), Canvas.new()]
var _tabs: Array[Button] = []
var _metrics: Label
var _match: Label
var _conflicts: Label
var _hint: Label
var _status: Label
var _publish: Button
var _previous_size: Vector2i
var _previous_quit := true


func _ready() -> void:
	theme = InkType.theme().duplicate()
	if get_parent() == get_tree().root:
		_previous_size = get_window().content_scale_size
		get_window().content_scale_size = Vector2i(1440, 810)
		get_window().title = "实战规则工作台 · 几何墨迹"
	var errors := book.open()
	if not errors.is_empty():
		var message := _label(self, "\n".join(errors), 18, RED)
		message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	if get_parent() == get_tree().root:
		_previous_quit = get_tree().auto_accept_quit
		get_tree().auto_accept_quit = false
	var store := Store.new()
	library = store.load_all()
	_layout()
	_select(0)
	if not store.last_error.is_empty():
		_message(store.last_error, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and _publish != null:
		_request(get_tree().quit)


func _exit_tree() -> void:
	if _previous_size != Vector2i.ZERO:
		get_window().content_scale_size = _previous_size
		get_tree().auto_accept_quit = _previous_quit


func _layout() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for direction in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + direction, 20)
	var page := VBoxContainer.new()
	margin.add_child(page)
	page.add_theme_constant_override("separation", 14)
	var header := _line(page)
	_label(header, "实战规则工作台", 28)
	_label(header, "     修改范本不会改变几何算法。形态库仅供复制，原稿与战斗数值保持不变。", 16, MUTED)
	var body := _line(page)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	_catalog(_panel(body, 276))
	_drawing(_panel(body, 0))
	_settings(_panel(body, 350))
	var footer := _line(page)
	_status = _label(footer, "", 16)
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.max_lines_visible = 2
	_status.custom_minimum_size.y = 52
	_button(footer, "重新载入", func(): _request(_reload))
	_button(footer, "全表校验", _validate)
	_publish = _button(footer, "校验并发布…", _request_publish)
	_publish.add_theme_stylebox_override(&"normal", InkType.box(ACTIVE, GREEN, 2))
	add_child(_confirm)
	_confirm.add_theme_stylebox_override(&"panel", InkType.box(PAPER, EDGE))
	_confirm.cancel_button_text = "取消"
	_confirm.confirmed.connect(func(): _action.call())


func _catalog(column: VBoxContainer) -> void:
	var head := _line(column)
	_label(head, "正式规则", 21, GREEN).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(head, "＋ 新建", func(): _request(_select.bind(-1)))
	_filter.placeholder_text = "查找名称或 ID"
	_field(column, _filter)
	_filter.text_changed.connect(func(_text): _populate())
	column.add_child(_list)
	_list.size_flags_vertical = SIZE_EXPAND_FILL
	_list.add_theme_stylebox_override(&"panel", InkType.box(PAPER, PAPER, 0))
	for style in [&"selected", &"selected_focus", &"hovered", &"hovered_selected", &"hovered_selected_focus"]:
		_list.add_theme_stylebox_override(style, InkType.box(ACTIVE, ACTIVE, 0, 3))
	for color in [&"font_color", &"font_selected_color", &"font_hovered_color", &"font_hovered_selected_color"]:
		_list.add_theme_color_override(color, DARK)
	_list.add_theme_constant_override(&"v_separation", 10)
	_list.item_selected.connect(func(i: int):
		var next: int = _list.get_item_metadata(i)
		_populate()
		if next != index:
			_request(_select.bind(next)))


func _drawing(column: VBoxContainer) -> void:
	var row := _line(column)
	var group := ButtonGroup.new()
	for i in 2:
		var tab := _button(row, ["正例", "反例"][i], _switch.bind(i))
		tab.toggle_mode = true
		tab.button_group = group
		_tabs.append(tab)
	_label(row, "   实机 %d × %d 格点    /    上限 %d 笔" % [
		book.slice.board.grid_size.x, book.slice.board.grid_size.y, book.slice.board.stroke_limit], 16, MUTED)
	for canvas in _boards:
		canvas.board = book.slice.board
		canvas.size_flags_vertical = SIZE_EXPAND_FILL
		canvas.strokes_changed.connect(_changed)
		column.add_child(canvas)
	_hint = _label(column, "", 16, GREEN)
	for canvas in _boards:
		canvas.hint_changed.connect(func(note: String):
			if canvas.visible:
				_hint.text = note + "    ·    右键擦除")
	row = _line(column)
	group = ButtonGroup.new()
	for tool in ["line", "circle", "arc", "erase"]:
		var title: String = {"line":"直线", "circle":"圆", "arc":"三点弧", "erase":"擦除"}[tool]
		var button := _button(row, title, _tool.bind(tool))
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = tool == "line"
	_button(row, "撤销", func(): _boards[selected].undo())
	_button(row, "清空", func(): _replace([]))
	row = _line(column)
	_label(row, "形态库", 16, MUTED)
	_field(row, _source)
	for shape: Dictionary in library:
		_source.add_item(shape.name)
		_source.set_item_tooltip(_source.item_count - 1, shape.description)
	_source.disabled = library.is_empty()
	_button(row, "复制到本页", _copy_original).disabled = library.is_empty()


func _settings(column: VBoxContainer) -> void:
	_label(column, "规则绑定", 21, GREEN)
	_label(column, "规则 ID    ·    保存后固定", 15, MUTED)
	_field(column, _id)
	_label(column, "形态与战斗档", 15, MUTED)
	_field(column, _form)
	_label(column, "已注册的几何判定", 15, MUTED)
	_field(column, _geometry)
	for id in GridPatternRecognizer.geometry_ids():
		_geometry.add_item(str(id))
	_label(column, "图纸 ID    ·    可选", 15, MUTED)
	_blueprint.placeholder_text = "blueprint.…"
	_field(column, _blueprint)
	var row := _line(column)
	_label(row, "优先级", 15, MUTED)
	_priority.min_value = -2147483648
	_priority.max_value = 2147483647
	_field(row, _priority)
	_style_text(_priority.get_line_edit())
	_priority.value_changed.connect(func(_v): _changed())
	_label(column, "反例应识别为", 15, MUTED)
	_field(column, _expected)
	for name_key in WorkshopForms.PROFILES:
		var form: int = Form[name_key]
		var title := "%s   ·   %s" % [book.slice.profiles[form].title, name_key]
		if WorkshopForms.PROFILES[name_key].has("topology"):
			_form.add_item(title, form)
		_expected.add_item(title, form)
	for selector in [_geometry, _expected, _form]:
		selector.item_selected.connect(func(_i): _changed())
	for field in [_id, _blueprint]:
		field.text_changed.connect(func(_text): _changed())
	column.add_child(HSeparator.new())
	_label(column, "本页识别", 20, GREEN)
	_match = _label(column, "", 18)
	_metrics = _label(column, "", 16, MUTED)
	_conflicts = _label(column, "", 15, MUTED)
	for item: Label in [_match, _metrics, _conflicts]:
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.max_lines_visible = 3


func _tool(kind: String) -> void:
	for canvas in _boards:
		canvas.set_tool(kind)


func _copy_original() -> void:
	var errors: Array[String] = []
	var strokes := Book.Examples.centered_copy(library[_source.selected].strokes, book.slice.board, errors)
	if not errors.is_empty():
		_message(errors[0], true)
		return
	_replace(strokes)


func _replace(strokes: Array) -> void:
	if _boards[selected].strokes.is_empty():
		_set_strokes(strokes)
	else:
		_ask("替换当前页的笔画？", "本页撤销记录将清空，另一页保留。", "替换", _set_strokes.bind(strokes))


func _set_strokes(strokes: Array) -> void:
	_boards[selected].set_strokes(strokes)
	_changed()


func _switch(page: int) -> void:
	selected = page
	_tabs[page].button_pressed = true
	for i in 2:
		_boards[i].visible = i == page
		_boards[i].cancel_pending()
	_refresh()


func _populate() -> void:
	_list.clear()
	var query := _filter.text.strip_edges().to_lower()
	for i in book.rows.size():
		var rule := book.slice.board.patterns[i]
		var title: String = book.slice.profiles[rule.form].title
		if not query.is_empty() and not (title + str(rule.id)).to_lower().contains(query):
			continue
		var item := _list.add_item("%s    %s" % [title, str(rule.id).trim_prefix("pattern.")])
		_list.set_item_metadata(item, i)
		_list.set_item_tooltip(item, str(rule.id))
		if i == index:
			_list.select(item)
	_list.ensure_current_is_visible()


func _select(next: int) -> void:
	index = next
	var row: Dictionary = book.rows[index] if index >= 0 else {}
	var sample: Dictionary = book.negatives.get(row.get("id", ""), {})
	_id.editable = index < 0
	_id.text = row.get("id", "pattern.")
	_blueprint.text = row.get("blueprint_id", "")
	_priority.set_value_no_signal(row.get("priority", 100))
	_form.select(_form.get_item_index(book.slice.board.patterns[index].form) if index >= 0 else 0)
	_expected.select(_expected.get_item_index(Form.get(sample.get("expect", "FALLBACK_WHIP"), Form.FALLBACK_WHIP)))
	_geometry.select(0)
	for i in _geometry.item_count:
		if _geometry.get_item_text(i) == row.get("geometry_rule_id"):
			_geometry.select(i)
	_boards[0].set_strokes(Book.Examples.strokes_of(row.template) if index >= 0 else [])
	var errors: Array[String] = []
	Book.Examples.decode(sample.get("strokes"), book.slice.board, ConfigCheck.new("反例", errors))
	_boards[1].set_strokes(sample.strokes if errors.is_empty() else [])
	_populate()
	_switch(0)
	_initial = _snapshot()
	_changed()


func _row() -> Dictionary:
	var profile: Dictionary = WorkshopForms.PROFILES[Form.keys()[_form.get_selected_id()]]
	var template: Dictionary = book.rows[index].template if index >= 0 else {}
	if template.is_empty() or Book.Examples.strokes_of(template) != _boards[0].strokes:
		var grid := book.slice.board.grid_size
		template = Book.Examples.template_of(_boards[0].strokes, maxi(grid.x, grid.y))
	var row := {"schema_version": 2, "id": _id.text.strip_edges(), "shape_id": str(profile.shape_id),
		"priority": int(_priority.value), "geometry_rule_id": _geometry.text, "template": template}
	if profile.has("variant_id"):
		row.variant_id = str(profile.variant_id)
	if not _blueprint.text.strip_edges().is_empty():
		row.blueprint_id = _blueprint.text.strip_edges()
	return row


func _negative() -> Dictionary:
	return {"expect": Form.keys()[_expected.get_selected_id()], "strokes": _boards[1].strokes}


func _snapshot() -> String:
	return JSON.stringify([_row(), _negative()])


func _changed() -> void:
	_refresh()
	_publish.disabled = _initial == _snapshot()
	_message("有未发布的修改。正例须命中该规则，反例须命中指定的另一形态。" if not _publish.disabled else
		"已载入 %d 条规则。可选正例或反例复画，发布前会核对整个规则表。" % book.rows.size())


func _refresh() -> void:
	var strokes := _boards[selected].strokes
	_match.text = "请先画出范本"
	_match.add_theme_color_override(&"font_color", DARK)
	_metrics.text = ""
	_conflicts.text = ""
	if strokes.is_empty():
		return
	var info := book.inspect(index, _row(), strokes)
	if not info.errors.is_empty():
		_match.text = info.errors[0]
		_match.add_theme_color_override(&"font_color", RED)
		return
	var facts: GridPatternRecognizer.MatchResult = info.facts
	var expected := _form.get_selected_id() if selected == 0 else _expected.get_selected_id()
	var ok := not facts.ambiguous and facts.form == expected
	if selected == 0:
		ok = ok and str(facts.rule_id) == _id.text.strip_edges()
	else:
		ok = ok and facts.form != _form.get_selected_id()
	_match.text = ("符合    " if ok else "不符    ") + book.slice.profiles[facts.form].title
	_match.add_theme_color_override(&"font_color", GREEN if ok else RED)
	_metrics.text = "顶点 %d  /  边 %d  /  环 %d  /  交叉 %d\n生效笔序  %s" % [
		facts.vertices, facts.edges, facts.rings, facts.crossings, facts.usable_strokes]
	if facts.vertices == 0:
		_metrics.text = "整体部件判定    /    生效笔序  %s" % [facts.usable_strokes]
	_conflicts.text = ("同优先级冲突\n" if facts.ambiguous else "") + "\n".join(info.candidates)
	if info.candidates.is_empty():
		_conflicts.text = "无命名规则，使用保底形态。"
	_conflicts.add_theme_color_override(&"font_color", RED if facts.ambiguous else MUTED)
	_conflicts.tooltip_text = _conflicts.text


func _request(action: Callable) -> void:
	if _initial == _snapshot():
		action.call()
	else:
		_ask("放弃当前修改？", "当前规则尚未发布。", "放弃修改", action)


func _ask(title: String, body: String, accept: String, action: Callable) -> void:
	_action = action
	_confirm.title = title
	_confirm.dialog_text = body
	_confirm.ok_button_text = accept
	_confirm.popup_centered(Vector2i(450, 175))


func _validate() -> bool:
	if _priority.get_line_edit().has_focus():
		_priority.apply()
	var errors := book.validate(index, _row(), _negative())
	if not errors.is_empty():
		_message("\n".join(errors), true)
		return false
	_message("全表校验通过。所有范本和反例均在正式格点上得到预期结果。")
	return true


func _request_publish() -> void:
	if _validate():
		_ask("发布正式规则？", "将更新 %s 及其反例。\n重启试笔沙盒即可使用。" % _id.text, "发布", _save)


func _save() -> void:
	var errors := book.publish(index, _row(), _negative())
	if not errors.is_empty():
		_message("\n".join(errors), true)
		return
	_filter.text = ""
	_select(index if index >= 0 else book.rows.size() - 1)
	_message("已发布 %s 并复读正式配置。原稿未修改。" % _id.text)


func _reload() -> void:
	var fresh := Book.new()
	var errors := fresh.open()
	if not errors.is_empty():
		_message("\n".join(errors), true)
		return
	book = fresh
	for canvas in _boards:
		canvas.board = book.slice.board
	_select(0)


func _message(text: String, error := false) -> void:
	_status.text = text
	_status.tooltip_text = text
	_status.add_theme_color_override(&"font_color", RED if error else GREEN)


func _panel(parent: Container, width: int) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override(&"panel", InkType.box(PAPER, EDGE, 1, 10))
	frame.custom_minimum_size.x = width
	if width == 0:
		frame.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	frame.add_child(column)
	return column


func _line(parent: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	return row


func _label(parent: Control, text: String, pixels: int, color := DARK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", pixels)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _style_text(edit: LineEdit) -> void:
	edit.add_theme_stylebox_override(&"normal", InkType.box(Color.WHITE, EDGE))
	edit.add_theme_color_override(&"font_color", DARK)
	edit.add_theme_color_override(&"font_uneditable_color", MUTED)
	edit.add_theme_color_override(&"font_placeholder_color", MUTED)
	edit.add_theme_color_override(&"caret_color", GREEN)


func _field(parent: Container, control: Control) -> void:
	parent.add_child(control)
	control.size_flags_horizontal = SIZE_EXPAND_FILL
	if control is LineEdit:
		_style_text(control)
	elif control is OptionButton:
		control.fit_to_longest_item = false
		control.clip_text = true
		for style in [&"normal", &"hover", &"pressed"]:
			control.add_theme_stylebox_override(style, InkType.box(PAPER, EDGE))
		for color in [&"font_color", &"font_focus_color", &"font_hover_color", &"font_pressed_color"]:
			control.add_theme_color_override(color, DARK)
