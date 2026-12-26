extends RefCounted

const Geometry = preload("../sketch_geometry.gd")


## Both drawings use the head edge as the local transverse axis. Keeping the
## grid alignment check rejects skewed fins even on a rotated, split drawing.
static func _body(mouth: Vector2i, a: Vector2i, b: Vector2i, u: Vector2i, v: Vector2i,
		joint: Variant = null) -> Dictionary:
	var width := b - a
	if not Geometry.grid_axis(width) or BoardStroke.cross(width, v - u) != 0:
		return {}
	if not Geometry.between(mouth, a, b):
		return {}
	var tail_side := BoardStroke.cross(width, u - a)
	if BoardStroke.cross(width, mouth - a) * tail_side >= 0:
		return {}
	if joint == null:
		# The two sides must really cross before the tail closes.
		if Vector2(width).dot(v - u) >= 0:
			return {}
	else:
		var offset := BoardStroke.cross(width, Vector2i(joint) - a)
		if offset * (offset - tail_side) >= 0 or not Geometry.convex([mouth, a, joint, b]):
			return {}
	return Geometry.pose("FISH", Vector2(u + v) * 0.5, mouth)


static func crossed(input: Geometry, _rules: BoardRules) -> Dictionary:
	var points := input.loop
	for i in points.size():
		var result := _body(points[i], points[(i + 1) % 5], points[i - 1],
			points[(i + 2) % 5], points[i - 2])
		if not result.is_empty():
			return result
	return {}


# Stopping either diagonal at the crossing produces two loops sharing a
# four-way joint. The mouth is the only other vertex not touching that joint.
static func joined(input: Geometry, _rules: BoardRules) -> Dictionary:
	var graph := input.graph
	var joint: Vector2i
	for point: Vector2i in graph:
		if graph[point].size() == 4:
			joint = point
		elif graph[point].size() != 2:
			return {}
	for mouth: Vector2i in graph:
		if mouth == joint or mouth in graph[joint]:
			continue
		var a: Vector2i = graph[mouth][0]
		var b: Vector2i = graph[mouth][1]
		var tail: Array = graph[joint].duplicate()
		tail.erase(a)
		tail.erase(b)
		var u: Vector2i = tail[0]
		var v: Vector2i = tail[1]
		if v in graph[u]:
			return _body(mouth, a, b, u, v, joint)
	return {}
