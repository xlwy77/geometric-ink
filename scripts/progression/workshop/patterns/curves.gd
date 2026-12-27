extends RefCounted
## Relationships use the center and radius, never the orientation chosen
## when drawing a circle. An arc can be traced from either endpoint.
const Geometry = preload("../sketch_geometry.gd")


static func install(index: RefCounted) -> void:
	index.parts(0, 1, 0, &"geometry.ring", simple.bind("RING"))
	index.parts(0, 0, 2, &"geometry.ring", pair.bind("RING"))
	index.parts(0, 0, 1, &"geometry.arc_blade", simple.bind("ARC_BLADE"))
	index.parts(0, 2, 0, &"geometry.eclipse", circles.bind(true))
	index.parts(0, 2, 0, &"geometry.rollers", circles.bind(false))
	index.parts(2, 1, 0, &"geometry.sight", sight)
	index.parts(4, 1, 0, &"geometry.sun", sun)
	index.parts(0, 0, 2, &"geometry.moon", pair.bind("MOON"))
	index.parts(0, 0, 2, &"geometry.wave", pair.bind("WAVE"))
	index.parts(1, 0, 1, &"geometry.bell", bell)
	index.parts(1, 1, 0, &"geometry.planet", rod.bind(false))
	index.parts(1, 1, 0, &"geometry.wand", rod.bind(true))


static func simple(_input: Geometry, _rules: BoardRules, name: String) -> Dictionary:
	return {"name": name}


static func pair(input: Geometry, _rules: BoardRules, name: String) -> Dictionary:
	var a := input.arcs[0]
	var b := input.arcs[1]
	var axis := a.b - a.a
	var side := BoardStroke.cross(axis, a.via - a.a) * BoardStroke.cross(axis, b.via - a.a)
	if a.a == b.a and a.b == b.b:
		if name == "RING" and side < 0 and a.circle_data().is_equal_approx(b.circle_data()):
			return {"name": name}
		if name == "MOON" and side > 0:
			return {"name": name}
	elif name == "WAVE" and side < 0 and (a.b == b.a or b.b == a.a) and BoardStroke.cross(axis, b.b - b.a) == 0:
		return {"name": name}
	return {}


static func circles(input: Geometry, _rules: BoardRules, concentric: bool) -> Dictionary:
	var a := input.circles[0]
	var b := input.circles[1]
	if concentric:
		return {"name": "ECLIPSE"} if a.a == b.a else {}
	var r := a.a.distance_squared_to(a.b)
	if b.a.distance_squared_to(b.b) == r and a.a.distance_squared_to(b.a) == 4 * r:
		return {"name": "ROLLERS"}
	return {}


static func sight(input: Geometry, _rules: BoardRules) -> Dictionary:
	var ring := input.circles[0]
	for line in input.parts:
		if line.a + line.b != ring.a * 2 or not ring.contains_point(line.a):
			return {}
	if Vector2(input.parts[0].a - ring.a).dot(input.parts[1].a - ring.a) != 0.0:
		return {}
	return {"name": "SIGHT"}


static func sun(input: Geometry, _rules: BoardRules) -> Dictionary:
	var ring := input.circles[0]
	var directions: Array[Vector2i] = []
	for line in input.parts:
		var root := line.a if ring.contains_point(line.a) else line.b
		if not ring.contains_point(root):
			return {}
		var out := root - ring.a
		var ray := Geometry.other(line, root) - root
		if BoardStroke.cross(out, ray) != 0 or Vector2(out).dot(ray) <= 0:
			return {}
		directions.append(out)
	var first := directions[0]
	if -first in directions and Vector2i(first.y, -first.x) in directions and Vector2i(-first.y, first.x) in directions:
		return {"name": "SUN"}
	return {}


static func bell(input: Geometry, _rules: BoardRules) -> Dictionary:
	var arc := input.arcs[0]
	var chord := input.parts[0]
	return {"name": "BELL"} if chord.a == arc.a and chord.b == arc.b else {}


static func rod(input: Geometry, _rules: BoardRules, wand: bool) -> Dictionary:
	var line := input.parts[0]
	var circle := input.circles[0]
	var r := circle.a.distance_squared_to(circle.b)
	if wand:
		if circle.a in [line.a, line.b] and line.a.distance_squared_to(line.b) > r:
			return {"name": "WAND"}
	elif BoardStroke.on_segment(circle.a, line.a, line.b) and mini(circle.a.distance_squared_to(line.a), circle.a.distance_squared_to(line.b)) > r:
		return {"name": "PLANET"}
	return {}
