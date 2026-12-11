class_name WorkshopGrid
extends Control

signal stroke_drawn(a: Vector2i, b: Vector2i)
signal stroke_selected(id: int)
signal stroke_erased(id: int)
signal notice(message: String)
signal candidate_changed(a: Vector2i, b: Vector2i)

const NO_POINT: Vector2i = Vector2i(-1, -1)
var select_mode: bool = false
var _dimensions: Vector2i = Vector2i(2, 2)
var _strokes: Array[BoardStroke] = []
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
	resized.connect(queue_redraw)


func update_board(dimensions: Vector2i, lines: Array[BoardStroke], identified: GridPatternRecognizer.MatchResult, selected: int) -> void:
	_dimensions = dimensions
	_strokes = lines
	_active = identified.usable_strokes if identified != null else []
	_junctions = identified.junctions if identified != null else []
	_selected_id = selected
	queue_redraw()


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
	return maxf(1.0, minf((size.x - 58.0) / float(_dimensions.x - 1), (size.y - 58.0) / float(_dimensions.y - 1)))


func _point_at(position_in_grid: Vector2) -> Vector2i:
	var local_cell: Vector2 = (position_in_grid - cell_center(Vector2i.ZERO)) / _spacing()
	var point: Vector2i = Vector2i(local_cell.round())
	if point.x < 0 or point.y < 0 or point.x >= _dimensions.x or point.y >= _dimensions.y:
		return NO_POINT
	return point if position_in_grid.distance_to(cell_center(point)) <= minf(21.0, _spacing() * 0.47) else NO_POINT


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


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _point_at(event.position)
		_refresh_candidate()
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var id: int = _line_at(event.position)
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
			elif _pressed != NO_POINT and point != NO_POINT:
				if point != _pressed:
					_draw_line_request(_pressed, point)
				elif _armed != NO_POINT and _armed != point:
					_draw_line_request(_armed, point)
				else:
					_armed = point if _armed != point else NO_POINT
			elif _pressed == NO_POINT and point == NO_POINT and not event.pressed:
				notice.emit("请从格点开始画线。")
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
	for line: BoardStroke in _strokes:
		var color: Color = InkArt.INK if line.id > 0 else InkArt.TEAL
		if line.id not in _active:
			color = Color("#a49f91")
		var width := line.ink_width(_spacing())
		if line.id == _selected_id:
			InkArt.stroke(self, cell_center(line.a), cell_center(line.b), Color(InkArt.TEAL, 0.3), width + 6.0)
		InkArt.stroke(self, cell_center(line.a), cell_center(line.b), color, width)
	for point: Vector2i in _junctions:
		draw_circle(cell_center(point), 5.3, InkArt.PAPER, true, -1.0, true)
		draw_circle(cell_center(point), 3.4, InkArt.TEAL, true, -1.0, true)
	if select_mode:
		return
	var anchor: Vector2i = _pressed if _pressed != NO_POINT else _armed
	if anchor != NO_POINT:
		draw_circle(cell_center(anchor), 9.0, InkArt.TEAL, false, 2.0, true)
	if _hover != NO_POINT:
		draw_circle(cell_center(_hover), 6.0, Color(InkArt.TEAL, 0.45), false, 1.5, true)
		if anchor != NO_POINT and anchor != _hover:
			InkArt.dashed(self, cell_center(anchor), cell_center(_hover), Color(InkArt.TEAL, 0.64), 2.0)
