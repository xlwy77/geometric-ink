extends RefCounted

const Geometry = preload("../sketch_geometry.gd")


static func check(input: Geometry, _rules: BoardRules) -> Dictionary:
	var circle := input.circles[0]
	var vertices: Array[Vector2i] = []
	var radius := circle.a.distance_to(circle.b)
	for edge in input.parts:
		if Geometry.grid_axis(edge.b - edge.a) or edge.distance_to_path(circle.a) + 0.0001 < radius:
			return {}
		for point in [edge.a, edge.b]:
			if point not in vertices:
				vertices.append(point)
	if vertices.size() != 4:
		return {}
	# With four oblique edges the extreme vertices occur in opposite
	# pairs. Try either symmetry axis. For a rhombus grip the longer pair.
	vertices.sort_custom(BoardStroke.before)
	var left := vertices[0]
	var right := vertices[3]
	var top := vertices[1]
	var bottom := vertices[2]
	if left.y != right.y or top.x != bottom.x or top.y >= left.y or bottom.y <= left.y:
		return {}
	var horizontal := 2 * top.x == left.x + right.x and circle.a.x == top.x
	var vertical := 2 * left.y == top.y + bottom.y and circle.a.y == left.y
	if horizontal and (not vertical or right.x - left.x >= bottom.y - top.y):
		if Geometry.between(circle.a, top, bottom):
			return Geometry.pose("EYE", left, circle.a)
	elif vertical and Geometry.between(circle.a, left, right):
		return Geometry.pose("EYE", top, circle.a)
	return {}
