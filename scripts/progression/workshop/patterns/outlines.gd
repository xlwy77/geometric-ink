extends RefCounted

const Geometry = preload("../sketch_geometry.gd")


static func _star(points: Array, crossed: bool) -> Dictionary:
	var area := absf(Geometry.area(points))
	if crossed:
		var core := []
		for i in 5:
			core.append(Geometry2D.line_intersects_line(points[i], points[(i + 1) % 5] - points[i],
				points[(i + 2) % 5], points[(i + 3) % 5] - points[(i + 2) % 5]))
		# The winding area counts the central pentagon twice.
		area -= absf(Geometry.area([core[0], core[3], core[1], core[4], core[2]]))
	var radius := sqrt(area / (5.0 * Geometry.STAR_RATIO * sin(PI / 5.0)))
	var center := Vector2.ZERO
	for v in points:
		center += Vector2(v) / points.size()
	return Geometry.pose("STAR", center, center + Vector2.RIGHT * radius, radius)


static func crossed_star(input: Geometry, _rules: BoardRules) -> Dictionary:
	# A pen stop at a crossing turns it into a four-way graph vertex. Use
	# the five merged strokes and require all five diagonals of a convex hull.
	var vertices: Array[Vector2i] = []
	for edge in input.parts:
		for point in [edge.a, edge.b]:
			if point not in vertices:
				vertices.append(point)
	if vertices.size() != 5:
		return {}
	var hull := Geometry2D.convex_hull(PackedVector2Array(vertices))
	if hull.size() != 6: # The last point repeats the first.
		return {}
	var points: Array[Vector2i] = []
	for i in 5:
		points.append(Vector2i(hull[(2 * i) % 5]))
	for i in 5:
		var found := false
		for edge in input.parts:
			if points[i] in [edge.a, edge.b] and points[i - 1] in [edge.a, edge.b]:
				found = true
				break
		if not found:
			return {}
	return _star(points, true)


static func outlined_star(input: Geometry, _rules: BoardRules) -> Dictionary:
	return _star(input.loop, false) if not _tips(input.loop).is_empty() else {}


static func morning_star(input: Geometry, _rules: BoardRules) -> Dictionary:
	var tips := _tips(input.loop)
	if tips.is_empty():
		return {}
	var center := Vector2.ZERO
	for tip in tips:
		center += Vector2(tip) * 0.25
	var radius := 0.0
	for tip in tips:
		radius = maxf(radius, center.distance_to(tip))
	return Geometry.pose("MORNING_STAR", center, center + Vector2.RIGHT * radius, radius)


static func lightning(input: Geometry, _rules: BoardRules) -> Dictionary:
	var tips := _tips(input.loop)
	if tips.is_empty():
		return {}
	# Use the shorter opposing diagonal across the zigzag, independent of
	# the direction in which the player drew its long axis.
	var i := 0 if tips[0].distance_squared_to(tips[2]) <= tips[1].distance_squared_to(tips[3]) else 1
	return Geometry.pose("LIGHTNING", tips[i], tips[i + 2])


static func _tips(points: Array[Vector2i]) -> Array[Vector2i]:
	var n := points.size()
	if n == 0:
		return []
	var sign_area := signf(Geometry.area(points))
	var tips: Array[Vector2i] = []
	var inward: Array[int] = []
	for i in n:
		var turn := BoardStroke.cross(points[i] - points[i - 1], points[(i + 1) % n] - points[i])
		if sign_area * turn > 0:
			tips.append(points[i])
		else:
			inward.append(i)
	if n == 6:
		if inward.size() != 2 or inward[1] - inward[0] != 3:
			return []
	else:
		if inward.size() * 2 != n:
			return []
		for i in inward.size():
			if posmod(inward[i] - inward[i - 1], n) != 2:
				return []
	return tips if Geometry.convex(tips) else []
