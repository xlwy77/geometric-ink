extends RefCounted

const Geometry = preload("../sketch_geometry.gd")


static func branch(input: Geometry, _rules: BoardRules) -> Dictionary:
	if input.ends.size() != 3:
		return {}
	var joint := Vector2(input.graph[input.ends[0]][0])
	var stem := Vector2.ZERO
	var best := -INF
	# Each gap must be open, strictly below a half turn (no T or arrow).
	for i in 3:
		var a := joint.direction_to(input.ends[i])
		var b := joint.direction_to(input.ends[(i + 1) % 3])
		var c := joint.direction_to(input.ends[(i + 2) % 3])
		if b.cross(a) * b.cross(c) >= 0.0 or b.dot(c) > 0.82:
			return {}
		var alignment := -a.dot((b + c).normalized())
		if alignment > best:
			best = alignment
			stem = input.ends[i]
	return Geometry.pose("BRANCH", stem, joint)


static func quadrilateral(input: Geometry, _rules: BoardRules, square: bool) -> Dictionary:
	if input.loop.size() != 4:
		return {}
	var points := input.loop
	for i in 4:
		var u := points[i - 1] - points[i]
		var v := points[(i + 1) % 4] - points[i]
		if u.x * v.x + u.y * v.y != 0:
			return {}
	var equal := points[1].distance_squared_to(points[0]) == points[1].distance_squared_to(points[2])
	if equal != square:
		return {}
	return {"name": "SQUARE" if equal else "RECTANGLE"}


static func convex(input: Geometry, _rules: BoardRules, sides: int) -> Dictionary:
	if input.loop.size() != sides or not Geometry.convex(input.loop):
		return {}
	return {"name": "HEXAGON" if sides == 6 else "OCTAGON"}
