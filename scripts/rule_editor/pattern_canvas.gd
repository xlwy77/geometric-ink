extends "res://scripts/shape_library/shape_canvas.gd"

## Keep the library's stroke tools and undo behavior on the actual play grid.
var board: BoardRules


func _spacing() -> float:
	return maxf(1.0, minf((size.x - 72.0) / (board.grid_size.x - 1), (size.y - 72.0) / (board.grid_size.y - 1)))


func _grid_origin() -> Vector2:
	return (size - Vector2(board.grid_size - Vector2i.ONE) * _spacing()) * 0.5


func _snap(pixel: Vector2) -> Vector2i:
	var p := Vector2i(((pixel - _grid_origin()) / _spacing()).round())
	return p if board.contains(p) else NO_POINT


func _add_point(point: Vector2i) -> void:
	if strokes.size() >= board.stroke_limit:
		hint_changed.emit("已达正式画板的 %d 笔上限，请先擦除一笔。" % board.stroke_limit)
		return
	if _anchors.size() == (2 if _tool == "arc" else 1):
		var kind := ["line", "circle", "arc"].find(_tool)
		var line := BoardStroke.new(1, _anchors[0], point, 0, 0, kind as BoardStroke.Kind, _anchors[-1])
		if not line.fits(board.grid_size):
			hint_changed.emit("笔画退化或超出画板，请重选终点。")
			return
	super._add_point(point)


func _draw_grid() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var end := board.grid_size - Vector2i.ONE
	var font := InkType.font()
	for x in board.grid_size.x:
		var top := cell_center(Vector2i(x, 0))
		draw_line(top, cell_center(Vector2i(x, end.y)), GRID_LINE, 1.25)
		draw_string(font, top + Vector2(-10, -10), str(x), HORIZONTAL_ALIGNMENT_CENTER, 20, 13, PENCIL)
	for y in board.grid_size.y:
		var left := cell_center(Vector2i(0, y))
		draw_line(left, cell_center(Vector2i(end.x, y)), GRID_LINE, 1.25)
		draw_string(font, left + Vector2(-30, 5), str(y), HORIZONTAL_ALIGNMENT_CENTER, 20, 13, PENCIL)
		for x in board.grid_size.x:
			draw_circle(cell_center(Vector2i(x, y)), 3, GRID_DOT, true, -1, true)
