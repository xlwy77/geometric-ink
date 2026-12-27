extends ColorRect
## Both entry points use the same two real drawings and the same ledger.

const House = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")

signal closed
signal assembled

var _ledger: WorkshopLedger
var _draft: WorkshopDraft
var _inputs: Array[Array] = [[], []]
var _picks := Vector2i.ZERO
var _labels: Array[Button] = []
var _canvas: Control
var _status: Label
var _confirm: Button
var _back: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#24271f99")
	theme = InkType.theme()
	var panel := Panel.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -420
	panel.offset_right = 420
	panel.offset_top = -242
	panel.offset_bottom = 242
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.offset_left = 29
	stack.offset_right = -29
	stack.offset_top = 19
	stack.offset_bottom = -19
	stack.add_theme_constant_override(&"separation", 10)
	_label(stack, "双框造物  /  墨屋", 26)
	_label(stack, "移动 110 px 留下一座屋，至少间隔 1.6 秒。每座可挡一弹，屋门朝追兵连喷三路墨。", 16)
	stack.add_child(HSeparator.new())
	_canvas = Control.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.draw.connect(_draw_inputs)
	stack.add_child(_canvas)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 40)
	stack.add_child(bar)
	for i in 2:
		var button := _button(bar, "", _cycle.bind(i))
		button.custom_minimum_size.x = 230
		_labels.append(button)
	var result := _label(bar, "墨屋  ·  出战占 2 格", 17)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_color_override(&"font_color", InkArt.TEAL)
	stack.add_child(HSeparator.new())
	_status = _label(stack, "", 17)
	_status.custom_minimum_size.y = 58
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var footer := HBoxContainer.new()
	stack.add_child(footer)
	_label(footer, "出发时消耗两件材料，成品不可拆解。每局限合成一次。", 15).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back = _button(footer, "返回画板", close)
	_confirm = _button(footer, "确认加入草稿", _accept)
	_confirm.custom_minimum_size = Vector2(146, 40)
	_confirm.add_theme_stylebox_override(&"normal", InkType.box(Color("#d4e5d6"), InkArt.TEAL, 2))
	hide()


func _label(parent: Control, text: String, font_size: int) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(node)
	return node


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func open(ledger: WorkshopLedger, draft: WorkshopDraft) -> void:
	_ledger = ledger
	_draft = draft
	_inputs = [[], []]
	_picks = Vector2i.ZERO
	var rules := ledger.rules()
	for i in WorkshopDraft.WEAPON_SLOTS + WorkshopDraft.RESERVE_SLOTS:
		if draft.is_house(i):
			continue
		match House.material(draft.slot_strokes(i), rules):
			&"shape.triangle":
				_inputs[0].append(i)
			&"shape.square":
				_inputs[1].append(i)
	show()
	_refresh()
	_back.grab_focus()


func close() -> void:
	hide()
	_ledger = null
	_draft = null
	closed.emit()


func _slot(i: int) -> int:
	return -1 if _inputs[i].is_empty() else _inputs[i][_picks[i]]


func _cycle(i: int) -> void:
	_picks[i] = (_picks[i] + 1) % _inputs[i].size()
	_refresh()


func _refresh() -> void:
	_canvas.queue_redraw()
	var names := ["三角", "正方"]
	for i in 2:
		var label := "缺少" if _slot(i) < 0 else WorkshopSlots.slot_name(_slot(i))
		_labels[i].disabled = _inputs[i].size() < 2
		_labels[i].text = names[i] + "  ·  " + label + ("" if _labels[i].disabled else "  /  换件")
	var quote := _ledger.preview_house(_draft, _slot(0), _slot(1))
	var recipe := ContentCatalog.current().fusion(House.ID)
	var message := "第 %d 波起  ·  需 %d 彩墨  ·  持有 %d 彩墨" % [
			recipe.not_before_wave, recipe.color_ink, _ledger.color_ink]
	_confirm.disabled = not quote.error.is_empty()
	if _confirm.disabled:
		message += "\n" + quote.error
	elif quote.building_house:
		var target := WorkshopDraft.fusion_target(_slot(0), _slot(1))
		message += "  ·  放入%s\n继承加粗 %d 级，出发后剩余 %s 黑墨、%d 彩墨。" % [
				WorkshopSlots.slot_name(target), quote.match_result.thickness,
				BoardRules.format_ink(quote.balance_after), _ledger.color_ink - quote.color_spent]
	_status.text = message
	_status.add_theme_color_override(&"font_color", InkArt.RED if _confirm.disabled else InkArt.TEAL)


func _draw_inputs() -> void:
	if _draft == null:
		return
	var size_y := _canvas.size.y
	for i in 3:
		var center := Vector2(115 + 270 * i, size_y * 0.5)
		var sheet := Rect2(center - Vector2(115, size_y * 0.5), Vector2(230, size_y))
		_canvas.draw_style_box(InkType.box(Color("#f4efe1"), Color("#c8bfa7")), sheet)
		if i < 2:
			_canvas.draw_string(InkType.font(), center + Vector2(122, 9), "＋" if i == 0 else "→",
					HORIZONTAL_ALIGNMENT_CENTER, 26, 22, InkArt.MUTED)
		var lines := House.outline(Vector2i(7, 7)) if i == 2 else _draft.slot_strokes(_slot(i))
		if lines.is_empty():
			_canvas.draw_string(InkType.font(), center + Vector2(-115, 6), "请先在独立栏位画出",
					HORIZONTAL_ALIGNMENT_CENTER, 230, 15, InkArt.MUTED)
			continue
		var bounds := lines[0].bounds()
		for line in lines:
			bounds = bounds.merge(line.bounds())
		var scale_unit := minf(180.0 / bounds.size.x, (size_y - 38.0) / bounds.size.y)
		for line in lines:
			line.draw_on(_canvas, center - bounds.get_center() * scale_unit, scale_unit,
					InkArt.TEAL if i == 2 else InkArt.INK, 4 + line.thickness)


func _accept() -> void:
	if _confirm.disabled or not visible:
		return
	var error := _ledger.stage_house(_draft, _slot(0), _slot(1))
	if not error.is_empty():
		_status.text = error
		return
	close()
	assembled.emit()


func _shortcut_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or (event.ctrl_pressed and event.keycode == KEY_Z):
			get_viewport().set_input_as_handled()
			close()
