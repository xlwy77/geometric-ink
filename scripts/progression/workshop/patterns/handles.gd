extends RefCounted

const Geometry = preload("../sketch_geometry.gd")


static func cane(input: Geometry, _rules: BoardRules) -> Dictionary:
	var graph := input.graph
	var ends := input.ends.duplicate()
	if ends.size() != 2:
		return {}
	ends.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_to(graph[a][0]) > b.distance_to(graph[b][0]))
	for grip: Vector2i in ends:
		var head := []
		var prev := grip
		var at: Vector2i = graph[prev][0]
		while graph[at].size() == 2:
			head.append(at)
			var next: Vector2i = graph[at][1] if graph[at][0] == prev else graph[at][0]
			prev = at
			at = next
		head.append(at)
		if not Geometry.convex(head):
			continue
		var length := 0.0
		for i in 3:
			length += Vector2(head[i]).distance_to(head[i + 1])
		if at.distance_to(head[0]) * 2 > length:
			continue
		if Geometry2D.is_point_in_polygon(Vector2(head[0]).lerp(grip, 0.01), PackedVector2Array(head)):
			continue
		return Geometry.pose("CANE", grip, head[0], length / 3.0)
	return {}


static func blade(input: Geometry, _rules: BoardRules) -> Dictionary:
	if input.ends.size() != 1:
		return {}
	var grip := input.ends[0]
	var base: Vector2i = input.graph[grip][0]
	for v: Vector2i in input.graph[base]:
		if v != grip and absf(Vector2(base - grip).angle_to(v - base)) <= deg_to_rad(25.0):
			return Geometry.pose("BLADE", grip, v)
	return {}


static func umbrella(input: Geometry, _rules: BoardRules) -> Dictionary:
	if input.ends.size() != 1:
		return {}
	var graph := input.graph
	var grip := input.ends[0]
	var base: Vector2i = graph[grip][0]
	if graph[base].size() != 2:
		return {}
	var joint: Vector2i = graph[base][1] if graph[base][0] == grip else graph[base][0]
	if graph[joint].size() != 3:
		return {}
	var corners: Array = graph[joint].duplicate()
	corners.erase(base)
	var a: Vector2i = corners[0]
	var b: Vector2i = corners[1]
	if not BoardStroke.on_segment(joint, a, b) or not Geometry.central(Geometry.along(joint, a, b)):
		return {}
	var tip: Vector2i = graph[a][0] if graph[a][0] != joint else graph[a][1]
	var shaft := Vector2(base - joint)
	var hook := Vector2(grip - base)
	var angle := absf(rad_to_deg(shaft.angle_to(hook)))
	if BoardStroke.cross(b - a, base - a) * BoardStroke.cross(b - a, tip - a) < 0 \
			and absf(shaft.normalized().dot(Vector2(b - a).normalized())) <= 0.70711 \
			and hook.length() <= shaft.length() and angle >= 59.999 and angle <= 150.001:
		var canopy := Geometry.pose("UMBRELLA", base, joint)
		canopy.rim = [a, b, tip]
		return canopy
	return {}
