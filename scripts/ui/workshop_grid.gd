class_name WorkshopGrid
extends Control

signal stroke_drawn(a: Vector2i, b: Vector2i)
signal stroke_selected(id: int)
signal stroke_erased(id: int)
signal notice(message: String)
signal candidate_changed(a: Vector2i, b: Vector2i)

const NO_POINT: Vector2i = Vector2i(-1, -1)
const BADGE_SIZE := Vector2(48, 19)
const SLOT_COLORS := [Color("#196e67"), Color("#336493"), Color("#995322"),
		Color("#71499a"), Color("#a53c55"), Color("#5d7030")]
var select_mode: bool = false
var transfer_input: Callable
var _dimensions: Vector2i = Vector2i(2, 2)
var _strokes: Array[BoardStroke] = []
var _layers: Dictionary[int, Array] = {}
var _badges: Dictionary[int, Rect2] = {}
var _editing := -1
var _moving := -1
var _fixed := -1
var _joining := -1
var _active: Array[int] = []
var _junctions: Array[Vector2i] = []
var _selected_id: int = 0
var _armed: Vector2i = NO_POINT
var _pressed: Vector2i = NO_POINT
var _hover: Vector2i = NO_POINT
var _candidate_from: Vector2i = NO_POINT
var _candidate_to: Vector2i = NO_POINT


func _ready() -> void:
	mouse_exited.connect(_clear_hover)
	resized.connect(_layout_badges)


func update_board(dimensions: Vector2i, draft: WorkshopDraft, identified: GridPatternRecognizer.MatchResult, selected: int) -> void:
	_dimensions = dimensions
	_fixed = -1
	_joining = -1
	_editing = draft.editing_slot
	_strokes = draft.strokes()
	_layers.clear()
	for i in WorkshopDraft.SLOT_COUNT:
		if draft.on_board(i):
			_layers[i] = _strokes if i == _editing else draft.slot_strokes(i)
	_active = identified.usable_strokes if identified != null else []
	_junctions = identified.junctions if identified != null else []
	_selected_id = selected
	_layout_badges()


## Preview is a separate view of the inputs. The draft owns the unmodified layout.
func preview_pair(draft: WorkshopDraft, first: int, second: int, shifted: Array[BoardStroke], valid: bool) -> void:
	_fixed = first
	_joining = second
	_editing = -1
	_strokes.clear()
	_junctions = []
	_layers.clear()
	for i in WorkshopDraft.SLOT_COUNT:
		if draft.on_board(i) and i != first and i != second:
			_layers[i] = draft.slot_strokes(i)
	_layers[first] = draft.slot_strokes(first)
	if second >= 0:
		_layers[second] = shifted
	if valid:
		for a: BoardStroke in _layers[first]:
			for b in shifted:
				if not BoardStroke.touches(a, b):
					continue
				for point: Vector2i in [a.a, a.b, b.a, b.b]:
					if point not in _junctions and BoardStroke.on_segment(point, a.a, a.b) and BoardStroke.on_segment(point, b.a, b.b):
						_junctions.append(point)
	_layout_badges()


func cancel_pencil() -> void:
	_armed = NO_POINT
	_pressed = NO_POINT
	_hover = NO_POINT
	_refresh_candidate()
	queue_redraw()


func cell_center(point: Vector2i) -> Vector2:
	var spacing: float = _spacing()
	var board_size: Vector2 = Vector2(_dimensions - Vector2i.ONE) * spacing
	return (size - board_size) * 0.5 + Vector2(point) * spacing


func _spacing() -> float:
	return maxf(1.0, minf((size.x - 46.0) / float(_dimensions.x - 1), (size.y - 64.0) / float(_dimensions.y - 1)))


func stroke_width(line: BoardStroke) -> float:
	return line.ink_width(_spacing())


func nearest_cell(point: Vector2) -> Vector2i:
	return Vector2i(((point - cell_center(Vector2i.ZERO)) / _spacing()).round())


func movement_cells(distance: Vector2) -> Vector2i:
	return Vector2i((distance / _spacing()).round())


func set_moving(index: int) -> void:
	_moving = index
	queue_redraw()


func _point_at(position_in_grid: Vector2) -> Vector2i:
	var point := nearest_cell(position_in_grid)
	if point.x < 0 or point.y < 0 or point.x >= _dimensions.x or point.y >= _dimensions.y:
		return NO_POINT
	return point if position_in_grid.distance_to(cell_center(point)) <= minf(17.0, _spacing() * 0.32) else NO_POINT


func _line_at(position_in_grid: Vector2) -> int:
	var result: int = 0
	var best: float = clampf(_spacing() * 0.24, 4.0, 15.0)
	for line: BoardStroke in _strokes:
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(position_in_grid, cell_center(line.a), cell_center(line.b))
		var distance: float = position_in_grid.distance_to(closest)
		if distance <= best:
			best = distance
			result = line.id
	return result


func badge_at(point: Vector2) -> int:
	for index in _badges:
		if _badges[index].has_point(point):
			return index
	return -1


func drawing_at(point: Vector2) -> int:
	var found := badge_at(point)
	if found >= 0:
		return found
	var best := clampf(_spacing() * 0.18, 4.0, 12.0)
	for index in _layers:
		for line: BoardStroke in _layers[index]:
			var closest := Geometry2D.get_closest_point_to_segment(point, cell_center(line.a), cell_center(line.b))
			var distance := point.distance_to(closest)
			if distance < best or (is_equal_approx(distance, best) and (index == _editing or index == _joining)):
				found = index
				best = distance
	return found


func on_grid_point(point: Vector2) -> bool:
	return _point_at(point) != NO_POINT


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse and transfer_input.is_valid() and transfer_input.call(event):
		accept_event()
		return
	if event is InputEventMouseMotion:
		_hover = _point_at(event.position)
		mouse_default_cursor_shape = CURSOR_DRAG if drawing_at(event.position) >= 0 and _hover == NO_POINT else CURSOR_CROSS
		_refresh_candidate()
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var id: int = _line_at(event.position) if drawing_at(event.position) == _editing and badge_at(event.position) < 0 else 0
			if id == 0:
				cancel_pencil()
			else:
				stroke_erased.emit(id)
			accept_event()
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		if select_mode:
			if event.pressed:
				stroke_selected.emit(_line_at(event.position))
		else:
			var point: Vector2i = _point_at(event.position)
			if event.pressed:
				_pressed = point
				if point == NO_POINT:
					notice.emit("请从格点开始画线。")
			elif _pressed != NO_POINT and point != NO_POINT:
				if point != _pressed:
					_draw_line_request(_pressed, point)
				elif _armed != NO_POINT and _armed != point:
					_draw_line_request(_armed, point)
				else:
					_armed = point if _armed != point else NO_POINT
			if not event.pressed:
				_pressed = NO_POINT
		_refresh_candidate()
		queue_redraw()
		accept_event()


func _draw_line_request(a: Vector2i, b: Vector2i) -> void:
	_armed = NO_POINT
	stroke_drawn.emit(a, b)


func _clear_hover() -> void:
	_hover = NO_POINT
	_refresh_candidate()
	queue_redraw()


func _refresh_candidate() -> void:
	var start: Vector2i = _pressed if _pressed != NO_POINT else _armed
	var finish: Vector2i = _hover
	if select_mode or start == NO_POINT or start == finish or finish == NO_POINT:
		start = NO_POINT
		finish = NO_POINT
	if _candidate_from != start or _candidate_to != finish:
		_candidate_from = start
		_candidate_to = finish
		candidate_changed.emit(start, finish)


func _draw() -> void:
	var line_color: Color = Color("#dcd3bd")
	var board: Rect2 = Rect2(Vector2(4, 4), size - Vector2(8, 8))
	draw_rect(board, Color("#f8f2e3"))
	draw_rect(board, Color("#c6b994"), false, 1.0)
	for x: int in _dimensions.x:
		draw_line(cell_center(Vector2i(x, 0)), cell_center(Vector2i(x, _dimensions.y - 1)), line_color, 1.0, true)
	for y: int in _dimensions.y:
		draw_line(cell_center(Vector2i(0, y)), cell_center(Vector2i(_dimensions.x - 1, y)), line_color, 1.0, true)
	for x: int in _dimensions.x:
		for y: int in _dimensions.y:
			draw_circle(cell_center(Vector2i(x, y)), clampf(_spacing() * 0.15, 1.0, 2.4), Color("#aaa28d"), true, -1.0, true)
	for index in _layers:
		if index == _editing:
			continue
		var ink: Color = SLOT_COLORS[index]
		ink.a = 0.24 if index == _moving else 0.82
		if _fixed >= 0:
			ink.a = 1.0 if index == _fixed or index == _joining else 0.19
		for line: BoardStroke in _layers[index]:
			InkArt.stroke(self, cell_center(line.a), cell_center(line.b), ink, stroke_width(line))
	for line: BoardStroke in _strokes:
		var color: Color = InkArt.INK if line.id > 0 else InkArt.TEAL
		if line.id not in _active:
			color = Color("#a49f91")
		var width := stroke_width(line)
		if _moving == _editing:
			color.a = 0.25
		elif _layers.size() > 1:
			InkArt.stroke(self, cell_center(line.a), cell_center(line.b), Color(SLOT_COLORS[_editing], 0.22), width + 5.0)
		if line.id == _selected_id:
			InkArt.stroke(self, cell_center(line.a), cell_center(line.b), Color(InkArt.TEAL, 0.3), width + 6.0)
		InkArt.stroke(self, cell_center(line.a), cell_center(line.b), color, width)
	for point: Vector2i in _junctions:
		if _fixed >= 0:
			draw_circle(cell_center(point), 10.0, InkArt.TEAL, false, 2.0, true)
		draw_circle(cell_center(point), 5.3, InkArt.PAPER, true, -1.0, true)
		draw_circle(cell_center(point), 3.4, InkArt.TEAL, true, -1.0, true)
	_draw_badges()
	if select_mode or _fixed >= 0:
		return
	var anchor: Vector2i = _pressed if _pressed != NO_POINT else _armed
	if anchor != NO_POINT:
		draw_circle(cell_center(anchor), 9.0, InkArt.TEAL, false, 2.0, true)
	if _hover != NO_POINT:
		draw_circle(cell_center(_hover), 6.0, Color(InkArt.TEAL, 0.45), false, 1.5, true)
		if anchor != NO_POINT and anchor != _hover:
			InkArt.dashed(self, cell_center(anchor), cell_center(_hover), Color(InkArt.TEAL, 0.64), 2.0)


## Hit testing must be current even between an edit and the next rendered frame.
func _layout_badges() -> void:
	_badges.clear()
	queue_redraw()
	if size.x < BADGE_SIZE.x + 14:
		return
	for index in _layers:
		if _joining >= 0 and index != _fixed and index != _joining:
			continue
		var bounds := Rect2(cell_center(_layers[index][0].a), Vector2.ZERO)
		for line: BoardStroke in _layers[index]:
			bounds = bounds.expand(cell_center(line.a)).expand(cell_center(line.b))
		# Use the gap above the top row of this drawing, or the margin for dense grids.
		var y := maxf(6.0, bounds.position.y - (_spacing() + BADGE_SIZE.y) * 0.5)
		_badges[index] = _free_badge_rect(bounds.get_center().x, y if _spacing() >= 42.0 else 6.0)


## Separate grips keep even exactly overlapping drawings individually accessible.
func _free_badge_rect(center_x: float, y: float) -> Rect2:
	var right := size.x - BADGE_SIZE.x - 7.0
	var preferred := clampf(center_x - BADGE_SIZE.x * 0.5, 7.0, right)
	var best := Rect2(Vector2(preferred, y), BADGE_SIZE)
	var distance := INF
	var candidates := [preferred, 7.0, right]
	for other: Rect2 in _badges.values():
		candidates.append(other.position.x - BADGE_SIZE.x - 3.0)
		candidates.append(other.end.x + 3.0)
	for x: float in candidates:
		if x < 7.0 or x > right or absf(preferred - x) >= distance:
			continue
		var rect := Rect2(Vector2(x, y), BADGE_SIZE)
		if not _badge_overlaps(rect):
			best = rect
			distance = absf(preferred - x)
	return best


func _draw_badges() -> void:
	for index in _badges:
		var rect := _badges[index]
		var accent: Color = SLOT_COLORS[index]
		var active := index == _editing or index == _joining
		draw_style_box(InkType.box(accent if active else Color("#fffcf2"), accent, 1, 4), rect)
		var title := WorkshopSlots.slot_name(index)
		draw_string(InkType.font(), rect.position + Vector2(0, 14), title, HORIZONTAL_ALIGNMENT_CENTER,
				rect.size.x, 12, Color.WHITE if active else accent)


func _badge_overlaps(rect: Rect2) -> bool:
	for other: Rect2 in _badges.values():
		if rect.grow(1).intersects(other):
			return true
	return false
