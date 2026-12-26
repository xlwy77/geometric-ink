extends RefCounted

const Geometry = preload("../sketch_geometry.gd")


static func standard(input: Geometry, rules: BoardRules) -> Dictionary:
	return {"name": "LINE"} if input.line_length + 0.00001 < rules.long_stick_length else {}


static func extended(input: Geometry, rules: BoardRules) -> Dictionary:
	return {"name": "LINE"} if input.line_length + 0.00001 >= rules.long_stick_length else {}


static func tip(input: Geometry, rules: BoardRules) -> Dictionary:
	return {"name": "TRIANGLE"} if input.min_angle_deg <= rules.tip_angle_deg + 0.00001 else {}


static func wide(input: Geometry, rules: BoardRules) -> Dictionary:
	return {"name": "TRIANGLE"} if input.min_angle_deg > rules.tip_angle_deg + 0.00001 else {}


static func bend(input: Geometry, _rules: BoardRules) -> Dictionary:
	var a := input.ends[0]
	var b := input.ends[1]
	var corner: Vector2i = input.graph[a][0]
	if BoardStroke.cross(a - corner, b - corner) == 0:
		return {}
	# Use the diameter as before. Resolve ties by the corner geometry, not
	# the screen's leftmost vertex, so the throw starts on the same side.
	if corner.distance_squared_to(a) > corner.distance_squared_to(b) or (
			corner.distance_squared_to(a) == corner.distance_squared_to(b)
			and BoardStroke.cross(b - a, corner - a) < 0):
		var swap := a
		a = b
		b = swap
	if b.distance_squared_to(corner) >= a.distance_squared_to(b):
		return Geometry.pose("BEND", b, corner)
	return Geometry.pose("BEND", a, b)


## Collinear subdivisions have been removed. The rectangle's four corners, its
## side midpoint and the free end of the handle are the only six vertices.
static func hammer(input: Geometry, _rules: BoardRules) -> Dictionary:
	var graph := input.graph
	if input.ends.size() != 1:
		return {}
	var grip := input.ends[0]
	var joint: Vector2i = graph[grip][0]
	if graph[joint].size() != 3 or grip.distance_squared_to(joint) < 4:
		return {}
	var corners: Array = graph[joint].duplicate()
	corners.erase(grip)
	var a: Vector2i = corners[0]
	var b: Vector2i = corners[1]
	if a + b != joint * 2 or graph[a].size() != 2 or graph[b].size() != 2:
		return {}
	var far_a: Vector2i = graph[a][1] if graph[a][0] == joint else graph[a][0]
	var far_b: Vector2i = graph[b][1] if graph[b][0] == joint else graph[b][0]
	var depth := far_a - a
	var side := b - a
	if far_b not in graph[far_a] or far_b - b != depth or Vector2(side).dot(Vector2(depth)) != 0:
		return {}
	var handle := grip - joint
	if side.length_squared() < depth.length_squared() or Vector2(handle).dot(Vector2(depth)) >= 0:
		return {}
	var result := Geometry.pose("HAMMER", grip, Vector2(a + far_b) * 0.5)
	result.junction = Vector2(joint)
	result.handle_length = Vector2(handle).length()
	result.head_area = absi(BoardStroke.cross(side, depth))
	return result
