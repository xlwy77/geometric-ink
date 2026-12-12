extends Control

signal strokes_changed
signal hint_changed(text: String)

const Geometry = preload("res://scripts/shape_library/shape_geometry.gd")
const NO_POINT := Vector2i(-1, -1)
const PAPER := Color("#fffdf4")
const GRID_LINE := Color("#e7e4d7")
const GRID_GUIDE := Color("#cfcfbb")
const GRID_DOT := Color("#bcbba9")
const INK := Color("#27372f")
const PENCIL := Color("#1f7664")
const ERASER := Color("#ac4936")

var strokes: Array = []
var _paths: Array[PackedVector2Array] = []
var _history: Array[Dictionary] = []
var _tool := "line"
var _thumbnail := false
var _anchors: Array[Vector2i] = []
var _pressed := NO_POINT
var _started_on_press := false
var _hover := NO_POINT
var _hover_stroke := -1


func _ready() -> void:
	clip_contents = true
	mouse_exited.connect(_clear_hover)
	resized.connect(queue_redraw)
	_update_mouse_mode()


func set_thumbnail_mode(value: bool) -> void:
	_thumbnail = value
	_update_mouse_mode()
	queue_redraw()


func _update_mouse_mode() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE if _thumbnail else Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_ARROW if _thumbnail else Control.CURSOR_CROSS


func set_strokes(value: Array) -> void:
	strokes = value.duplicate(true)
	_paths.clear()
	for stroke: Dictionary in strokes:
		_paths.append(Geometry.stroke_path(stroke))
	_history.clear()
	cancel_pending()


func set_tool(value: String) -> void:
	if value not in ["line", "circle", "arc", "erase"]:
		return
	_tool = value
	cancel_pending()


func cancel_pending() -> void:
	_pressed = NO_POINT
	_started_on_press = false
	_anchors.clear()
	_clear_hover()
	_show_hint()


func _clear_hover() -> void:
	_hover = NO_POINT
	_hover_stroke = -1
	queue_redraw()


func _show_hint() -> void:
	if _thumbnail:
		return
	match _tool:
		"line":
			hint_changed.emit("点终点完成直线" if not _anchors.is_empty() else "直线 · 拖动连线，或依次点两个格点")
		"circle":
			hint_changed.emit("点圆周上的格点" if not _anchors.is_empty() else "圆 · 从圆心拖到圆周，或依次点两处")
		"arc":
			var hints := ["圆弧 · 依次点起点、经过点和终点", "点圆弧经过的格点", "点终点完成圆弧"]
			hint_changed.emit(hints[_anchors.size()])
		"erase":
			hint_changed.emit("擦除 · 点笔迹移除整笔，可撤销")


func undo() -> void:
	if not _anchors.is_empty():
		_anchors.pop_back()
		_pressed = NO_POINT
		_show_hint()
		queue_redraw()
		return
	if _history.is_empty():
		return
	var change: Dictionary = _history.pop_back()
	var index: int = change.index
	if change.has("erased"):
		strokes.insert(index, change.erased)
		_paths.insert(index, Geometry.stroke_path(change.erased))
	else:
		strokes.remove_at(index)
		_paths.remove_at(index)
	_hover_stroke = -1
	queue_redraw()
	strokes_changed.emit()


func _spacing() -> float:
	var side := minf(size.x, size.y)
	var margin := clampf(side * 0.045, 4.0, 20.0)
	return maxf(1.0, (side - 2.0 * margin) / Geometry.LAST_GRID_POINT)


func _grid_origin() -> Vector2:
	return (size - Vector2.ONE * Geometry.LAST_GRID_POINT * _spacing()) * 0.5


func cell_center(point: Vector2i) -> Vector2:
	return _grid_origin() + Vector2(point) * _spacing()


func _snap(position_on_board: Vector2) -> Vector2i:
	var p := Vector2i(((position_on_board - _grid_origin()) / _spacing()).round())
	if p.x < 0 or p.y < 0 or p.x > Geometry.LAST_GRID_POINT or p.y > Geometry.LAST_GRID_POINT:
		return NO_POINT
	return p


func _pick_stroke(pixel: Vector2) -> int:
	var grid_position := (pixel - _grid_origin()) / _spacing()
	var best := clampf(_spacing() * 0.28, 4.0, 13.0) / _spacing()
	var selected := -1
	for index in _paths.size():
		var path := _paths[index]
		for i in range(1, path.size()):
			var closest := Geometry2D.get_closest_point_to_segment(grid_position, path[i - 1], path[i])
			var distance := grid_position.distance_to(closest)
			if distance <= best:
				best = distance
				selected = index
	return selected


func _erase_at(pixel: Vector2) -> void:
	var index := _pick_stroke(pixel)
	if index >= 0:
		_history.append({"index": index, "erased": strokes[index]})
		strokes.remove_at(index)
		_paths.remove_at(index)
		_hover_stroke = -1
		queue_redraw()
		strokes_changed.emit()


func _stroke_with(point: Vector2i) -> Dictionary:
	var points := []
	for anchor in _anchors:
		points.append([anchor.x, anchor.y])
	points.append([point.x, point.y])
	return {"kind": _tool, "points": points}


func _add_point(point: Vector2i) -> void:
	if point in _anchors:
		hint_changed.emit("请选择另一个格点")
		return
	var required := 3 if _tool == "arc" else 2
	if _anchors.size() + 1 < required:
		_anchors.append(point)
		_show_hint()
		return
	var stroke := _stroke_with(point)
	var path := Geometry.stroke_path(stroke)
	if path.is_empty():
		hint_changed.emit("请选一个不共线的终点，或撤销重选经过点")
		return
	if not Geometry.fits_grid(path):
		hint_changed.emit("轮廓超出画框，请选框内的尺寸或弯度")
		return
	_history.append({"index": strokes.size()})
	strokes.append(stroke)
	_paths.append(path)
	_anchors.clear()
	_show_hint()
	strokes_changed.emit()


func _gui_input(event: InputEvent) -> void:
	if _thumbnail:
		return
	if event is InputEventMouseMotion:
		_hover = _snap(event.position)
		if _tool == "erase":
			_hover_stroke = _pick_stroke(event.position)
		queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if _anchors.is_empty():
			_erase_at(event.position)
		else:
			cancel_pending()
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	_hover = _snap(event.position)
	if _tool == "erase":
		if event.pressed:
			_erase_at(event.position)
	elif event.pressed:
		_pressed = _hover
		_started_on_press = _anchors.is_empty() and _pressed != NO_POINT
		if _started_on_press:
			_add_point(_pressed)
	else:
		if _pressed != NO_POINT and _hover != NO_POINT:
			if not _started_on_press or _hover != _pressed:
				_add_point(_hover)
		elif _started_on_press:
			cancel_pending()
		_pressed = NO_POINT
		_started_on_press = false
	queue_redraw()
	accept_event()


func _thumbnail_transform() -> Transform2D:
	var bounds := Rect2()
	var has_bounds := false
	for path in _paths:
		for point in path:
			if not has_bounds:
				bounds = Rect2(point, Vector2.ZERO)
				has_bounds = true
			else:
				bounds = bounds.expand(point)
	var available := size * 0.76
	var scale_factor := minf(available.x / maxf(bounds.size.x, 1.0), available.y / maxf(bounds.size.y, 1.0))
	return Transform2D(0.0, Vector2.ONE * scale_factor, 0.0, size * 0.5 - bounds.get_center() * scale_factor)


func _draw() -> void:
	var transform := Transform2D(0.0, Vector2.ONE * _spacing(), 0.0, _grid_origin())
	var weight := clampf(_spacing() * 0.105, 2.2, 4.0)
	if _thumbnail:
		transform = _thumbnail_transform()
		weight = clampf(minf(size.x, size.y) * 0.037, 1.6, 3.2)
	else:
		_draw_grid()
	for index in _paths.size():
		var color := ERASER if _tool == "erase" and _hover_stroke == index else INK
		_draw_stroke(transform, _paths[index], color, weight)
	if not _thumbnail and _tool != "erase":
		_draw_pencil(transform, weight)


func _draw_stroke(transform: Transform2D, path: PackedVector2Array, color: Color, width: float) -> void:
	if path.size() < 2:
		return
	var pixels := transform * path
	draw_polyline(pixels, color, width, true)
	draw_circle(pixels[0], width * 0.5, color, true, -1.0, true)
	draw_circle(pixels[pixels.size() - 1], width * 0.5, color, true, -1.0, true)


func _draw_grid() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var last := Geometry.LAST_GRID_POINT
	var dot_radius := clampf(_spacing() * 0.032, 1.0, 1.8)
	for i in last + 1:
		var line_color := GRID_GUIDE if i % 3 == 0 else GRID_LINE
		draw_line(cell_center(Vector2i(i, 0)), cell_center(Vector2i(i, last)), line_color, 1.0, true)
		draw_line(cell_center(Vector2i(0, i)), cell_center(Vector2i(last, i)), line_color, 1.0, true)
		for j in last + 1:
			var radius := dot_radius * 1.5 if i % 3 == 0 and j % 3 == 0 else dot_radius
			draw_circle(cell_center(Vector2i(i, j)), radius, GRID_DOT, true, -1.0, true)


func _draw_pencil(transform: Transform2D, weight: float) -> void:
	for anchor in _anchors:
		draw_circle(cell_center(anchor), 4.2, PENCIL, true, -1.0, true)
	if _hover == NO_POINT:
		return
	draw_circle(cell_center(_hover), 6.0, PENCIL, false, 1.4, true)
	if _anchors.is_empty() or _hover in _anchors:
		return
	if _tool == "arc" and _anchors.size() == 1:
		draw_dashed_line(cell_center(_anchors[0]), cell_center(_hover), PENCIL, 1.5, 6.0)
		return
	var path := Geometry.stroke_path(_stroke_with(_hover))
	var color := PENCIL if Geometry.fits_grid(path) else ERASER
	_draw_stroke(transform, path, Color(color, 0.66), weight)
