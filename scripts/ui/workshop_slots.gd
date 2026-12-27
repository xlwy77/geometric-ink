class_name WorkshopSlots
extends VBoxContainer

## Mouse capture stays with the pressed control. Only a valid release changes the draft.
signal transfer_requested(source: int, destination: int)
signal placement_requested(index: int, delta: Vector2i)
signal storage_requested(index: int, destination: int)
signal expansion_requested(weapon: bool)

const BOARD := -1
const NONE := -2
const DRAG_THRESHOLD := 6.0
const MATERIAL := Color("#8a5b30")
const EDGE := Color("#c9bfa7")
const BASE := Color("#fffdf5")

var cards: Array[Control] = []
var expand_weapon := Button.new()
var expand_reserve := Button.new()
var _usage: Array[Label] = []
var _grids: Array[GridContainer] = []
var fusion_input: Callable
var _fixed := NONE
var _joining := NONE
var _board: WorkshopGrid
var _overlay: Control
var _lines: Array[Array] = []
var _star_slots: Dictionary = {}
var _titles: Array[String] = []
var _editing := BOARD
var _draft: WorkshopDraft
var _grabbed := NONE
var _delta := Vector2i.ZERO
var _source := NONE
var _destination := NONE
var _start: Vector2
var _pointer: Vector2
var _pencil := false
var _dragging := false


static func slot_name(index: int) -> String:
	if index < 0:
		return "空白画板"
	if WorkshopDraft.is_weapon(index):
		return "武器 %d" % (WorkshopDraft.WEAPON_SLOTS.find(index) + 1)
	return "素材 %d" % (WorkshopDraft.RESERVE_SLOTS.find(index) + 1)


func setup(board: WorkshopGrid, overlay: Control) -> void:
	_board = board
	_board.transfer_input = _pointer_event.bind(BOARD)
	_overlay = overlay
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_transfer)
	add_theme_constant_override(&"separation", 8)
	for weapon in [true, false]:
		var heading := HBoxContainer.new()
		add_child(heading)
		var title := Label.new()
		title.text = "武器栏" if weapon else "备用素材栏"
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_size_override(&"font_size", 17)
		heading.add_child(title)
		var detail := Label.new()
		detail.add_theme_font_size_override(&"font_size", 14)
		heading.add_child(detail)
		_usage.append(detail)
		var expand := expand_weapon if weapon else expand_reserve
		expand.add_theme_font_size_override(&"font_size", 13)
		expand.pressed.connect(func(): expansion_requested.emit(weapon))
		heading.add_child(expand)
		var rows := GridContainer.new()
		rows.columns = 2
		rows.add_theme_constant_override(&"h_separation", 8)
		rows.add_theme_constant_override(&"v_separation", 5)
		rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(rows)
		_grids.append(rows)
	for i in WorkshopDraft.SLOT_LIMIT:
		var card := Control.new()
		card.custom_minimum_size = Vector2(108, 72)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.draw.connect(_draw_card.bind(i))
		card.gui_input.connect(_pointer_event.bind(i))
		card.mouse_entered.connect(card.queue_redraw)
		card.mouse_exited.connect(card.queue_redraw)
		card.resized.connect(card.queue_redraw)
		_grids[0 if WorkshopDraft.is_weapon(i) else 1].add_child(card)
		cards.append(card)
		_lines.append([])
		_titles.append("")


func update_slots(draft: WorkshopDraft, attacks: Array[WorkshopAttack]) -> void:
	_draft = draft
	_editing = draft.editing_slot
	var used := Vector2i.ZERO
	for i in cards.size():
		_lines[i] = draft.slot_strokes(i)
		_star_slots[i] = attacks[i] != null and attacks[i].form == GridPatternRecognizer.Form.STAR
		_titles[i] = attacks[i].title if attacks[i] != null else "空位"
		var card := cards[i]
		card.visible = draft.slot_open(i)
		var weight := draft.slot_weight(i)
		if weight > 1:
			_titles[i] += " · %d 格" % weight
		if WorkshopDraft.is_weapon(i):
			used.x += weight
		elif weight > 0:
			used.y += 1
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _lines[i].is_empty() else Control.CURSOR_DRAG
		card.accessibility_name = slot_name(i) + " " + _titles[i]
		_update_tip(i)
		card.queue_redraw()
	for axis in 2:
		var capacity := draft.capacity[axis]
		var weapon := axis == 0
		var accent := InkArt.TEAL if weapon else MATERIAL
		_grids[axis].size_flags_stretch_ratio = ceilf(capacity / 2.0)
		_usage[axis].text = "%d/%d" % [used[axis], capacity]
		_usage[axis].add_theme_color_override(&"font_color", InkArt.RED if used[axis] > capacity else accent)
		var button := expand_weapon if weapon else expand_reserve
		var price := draft.expansion_price(weapon)
		button.text = "已扩满" if price == 0 else "＋1 · %s墨" % BoardRules.format_ink(price)
		button.disabled = price == 0 or _fixed >= 0
		var guide := "出战按占用格数计算，第三、四件由浮墨辅助出手。" if weapon else "备用按件计数，不参与攻击。"
		button.tooltip_text = guide + ("容量已满。" if price == 0 else "增加一格，本局有效。提交前可撤销，成交后不返墨。")


func show_pair(first: int, second: int) -> void:
	_fixed = first
	_joining = second
	if _draft != null:
		expand_weapon.disabled = first >= 0 or _draft.expansion_price(true) == 0
		expand_reserve.disabled = first >= 0 or _draft.expansion_price(false) == 0
	for i in cards.size():
		_update_tip(i)
		cards[i].queue_redraw()


func _update_tip(i: int) -> void:
	if _fixed >= 0:
		cards[i].tooltip_text = "固定件" if i == _fixed else ("空位" if _lines[i].is_empty() else "点选作为第二件，或拖到画板上试拼")
	else:
		cards[i].tooltip_text = "点击后在画板上另画一件" if _lines[i].is_empty() else "点击选中，拖到画板可指定位置，拖到其他栏位可交换"


func _draw_card(index: int) -> void:
	var card := cards[index]
	var editing := index == _editing if _fixed < 0 else index == _fixed or index == _joining
	var accent: Color = WorkshopGrid.SLOT_COLORS[index]
	var rect := Rect2(Vector2.ZERO, card.size)
	var hover := not _dragging and card.get_viewport().gui_get_hovered_control() == card
	var fill := BASE.lerp(accent, 0.09 if editing else 0.04 if hover else 0.0)
	card.draw_style_box(InkType.box(fill, accent if editing or hover else EDGE, 2 if editing else 1), rect)
	card.draw_string(InkType.font(), Vector2(9, 19), slot_name(index), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, accent)
	if editing or (_fixed < 0 and _draft != null and _draft.on_board(index)):
		var state := "编辑中" if editing else "在板上"
		if _fixed >= 0:
			state = "固定" if index == _fixed else "拼入"
		card.draw_string(InkType.font(), Vector2(0, 19), state,
				HORIZONTAL_ALIGNMENT_RIGHT, card.size.x - 8, 12, accent)
	var area := Rect2(9, 22, card.size.x - 18, card.size.y - 48)
	if _lines[index].is_empty():
		var center := area.get_center()
		card.draw_line(center - Vector2(8, 0), center + Vector2(8, 0), EDGE, 2, true)
		card.draw_line(center - Vector2(0, 8), center + Vector2(0, 8), EDGE, 2, true)
	elif _star_slots.get(index, false):
		var outline := GridPatternRecognizer.Sketch.star_outline(minf(area.size.x, area.size.y) * 0.46)
		card.draw_polyline(Transform2D(-PI / 2, area.get_center()) * outline, InkArt.INK, 2.3, true)
	else:
		_draw_miniature(card, _lines[index], area, InkArt.INK)
	card.draw_string(InkType.font(), Vector2(0, card.size.y - 9), _titles[index], HORIZONTAL_ALIGNMENT_CENTER,
			card.size.x, 14, InkArt.MUTED if _lines[index].is_empty() else InkArt.INK)


func _draw_miniature(canvas: Control, lines: Array, rect: Rect2, ink: Color) -> void:
	var bounds := Rect2(Vector2(lines[0].a), Vector2.ZERO)
	for line: BoardStroke in lines:
		bounds = bounds.merge(line.bounds())
	# Short and extended staves should remain distinguishable in the same row.
	var spacing := minf(rect.size.x / maxf(bounds.size.x, 4), rect.size.y / maxf(bounds.size.y, 1))
	var offset := rect.get_center() - bounds.get_center() * spacing
	for line: BoardStroke in lines:
		line.draw_on(canvas, offset, spacing,
				ink, 2.3 + line.thickness * 0.75)


func _target_at(point: Vector2) -> int:
	if _board.get_global_rect().has_point(point):
		return BOARD
	for i in cards.size():
		if cards[i].visible and cards[i].get_global_rect().has_point(point):
			return i
	return NONE


func _placement_delta(point: Vector2) -> Vector2i:
	var delta := Vector2i.ZERO
	if _source == BOARD:
		delta = _board.movement_cells(point - _start)
	else:
		var lines := _lines[_grabbed]
		var bounds := Rect2(Vector2(lines[0].a), Vector2.ZERO)
		for line: BoardStroke in lines:
			bounds = bounds.merge(line.bounds())
		delta = _board.nearest_cell(point - _board.global_position) - Vector2i(bounds.get_center().round())
	return _draft.clamp_delta(_grabbed, delta)


func _pointer_event(event: InputEvent, index: int) -> bool:
	if not event is InputEventMouse:
		return false
	if fusion_input.is_valid():
		fusion_input.call(event, index)
		return true
	var origin: Control = _board if index == BOARD else cards[index]
	var point: Vector2 = origin.get_global_transform() * event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		cancel_drag()
		_grabbed = _board.drawing_at(event.position) if index == BOARD else index
		if _grabbed < 0:
			return false
		_source = index
		_start = point
		# Starting at a grid point must still allow extending a stroke in one gesture.
		_pencil = index == BOARD and _board.badge_at(event.position) < 0 and (
				_board.on_grid_point(event.position) or (_board.select_mode and _grabbed == _editing))
		return not _pencil
	if _source != index:
		return false
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			cancel_drag()
			_board.cancel_pencil()
			return true
		return false
	var target := _target_at(point)
	var moved := point.distance_to(_start) >= DRAG_THRESHOLD
	if not _dragging and moved and (not _pencil or target != BOARD):
		if index == BOARD or not _lines[index].is_empty():
			_dragging = true
			_board.set_moving(_grabbed)
			_board.cancel_pencil()
	if _dragging:
		_pointer = point
		_destination = target
		if target == BOARD:
			_delta = _placement_delta(point)
		_overlay.queue_redraw()
	var consume := not _pencil or _dragging
	if event is InputEventMouseButton and not event.pressed:
		var drop := _dragging and target != NONE
		var click := not _dragging and not moved and not _pencil and target == index
		var grabbed := _grabbed
		cancel_drag()
		if click:
			transfer_requested.emit(grabbed, BOARD)
		elif drop and target == BOARD:
			placement_requested.emit(grabbed, _delta)
		elif drop and index == BOARD:
			storage_requested.emit(grabbed, target)
		elif drop and index != target:
			transfer_requested.emit(index, target)
	return consume


func _input(event: InputEvent) -> void:
	if _source != NONE and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_drag()
		_board.cancel_pencil()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _source != NONE:
		cancel_drag()
		_board.cancel_pencil()


func cancel_drag() -> void:
	if _dragging:
		_board.set_moving(NONE)
	_source = NONE
	_grabbed = NONE
	_destination = NONE
	_dragging = false
	if _overlay != null:
		_overlay.queue_redraw()


func _draw_transfer() -> void:
	if not _dragging:
		return
	var lines := _lines[_grabbed]
	var offset := _overlay.global_position
	if _destination != NONE and (_destination == BOARD or _destination != _source):
		var control: Control = _board if _destination == BOARD else cards[_destination]
		var rect := Rect2(control.global_position - offset, control.size)
		_overlay.draw_style_box(InkType.box(Color(InkArt.TEAL, 0.09), InkArt.TEAL, 3), rect)
		if _destination == BOARD:
			for line: BoardStroke in lines:
				line.draw_on(_overlay, rect.position + _board.cell_center(_delta), _board._spacing(), WorkshopGrid.SLOT_COLORS[_grabbed], _board.stroke_width(line))
			return
	var ghost := Rect2(_pointer - offset - Vector2(52, 37), Vector2(104, 74))
	_overlay.draw_style_box(InkType.box(Color(BASE, 0.94), InkArt.TEAL, 2), ghost)
	_draw_miniature(_overlay, lines, ghost.grow(-12), InkArt.TEAL)
