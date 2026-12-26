extends RefCounted
## Whole-picture tests run before the old largest-component fallback. Coordinates
## are still in board cells. They also define the grip and aim for combat.

static func _pose(name: String, grip: Vector2, tip: Vector2, radius := 0.0) -> Dictionary:
	return {"name": name, "grip": grip, "tip": tip, "radius": radius}


static func _convex(points: Array) -> bool:
	var side := 0.0
	for i in points.size():
		var a := Vector2(points[i])
		var cross := signf((Vector2(points[i - 1]) - a).cross(Vector2(points[(i + 1) % points.size()]) - a))
		if cross == 0 or (side != 0 and side != cross):
			return false
		side = cross
	return true


static func _area(points: Array) -> float:
	var area := 0.0
	for i in points.size():
		area += Vector2(points[i - 1]).cross(points[i])
	return area * 0.5


static func _star(points: Array, crossed: bool) -> Dictionary:
	var area := absf(_area(points))
	if crossed:
		var core := []
		for i in 5:
			core.append(Geometry2D.line_intersects_line(points[i], points[(i + 1) % 5] - points[i],
				points[(i + 2) % 5], points[(i + 3) % 5] - points[(i + 2) % 5]))
		# The winding area counts the central pentagon twice.
		area -= absf(_area([core[0], core[3], core[1], core[4], core[2]]))
	var radius := sqrt(area / (5.0 * STAR_RATIO * sin(PI / 5.0)))
	var center := Vector2.ZERO
	for v in points:
		center += Vector2(v) / points.size()
	return _pose("STAR", center, center + Vector2.RIGHT * radius, radius)


const STAR_RATIO := 0.38196601125


static func star_outline(radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 11:
		out.append(Vector2.from_angle(i * PI / 5.0) * radius * (1.0 if i % 2 == 0 else STAR_RATIO))
	return out


static func _fish(mouth: Vector2i, a: Vector2i, b: Vector2i, u: Vector2i, v: Vector2i) -> Dictionary:
	if a.x != b.x or u.x != v.x or (mouth.x - a.x) * (u.x - a.x) >= 0 \
			or (mouth.y - a.y) * (mouth.y - b.y) >= 0:
		return {}
	return _pose("FISH", Vector2(u + v) * 0.5, mouth)


# Stopping either diagonal at the crossing produces two loops sharing a
# four-way joint. The mouth is the only other vertex not touching that joint.
static func _joined_fish(graph: Dictionary) -> Dictionary:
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
		if v not in graph[u] or (joint.x - a.x) * (joint.x - u.x) >= 0 or not _convex([mouth, a, joint, b]):
			return {}
		return _fish(mouth, a, b, u, v)
	return {}


static func cycle(points: Array[Vector2i], crossings: int) -> Dictionary:
	var n := points.size()
	if n == 5:
		if crossings == 5:
			return _star(points, true)
		if crossings == 1:
			for i in 5:
				var mouth := points[i]
				var a := points[(i + 1) % 5]
				var b := points[i - 1]
				var u := points[(i + 2) % 5]
				var v := points[i - 2]
				if (a.y - b.y) * (u.y - v.y) < 0:
					var fish := _fish(mouth, a, b, u, v)
					if not fish.is_empty():
						return fish
	if crossings or n not in [6, 8, 10]:
		return {}
	var sign_area := signf(_area(points))
	var tips := []
	var inward := []
	for i in n:
		var turn := BoardStroke.cross(points[i] - points[i - 1], points[(i + 1) % n] - points[i])
		if sign_area * turn > 0:
			tips.append(points[i])
		else:
			inward.append(i)
	if n == 6:
		if inward.size() == 2 and inward[1] - inward[0] == 3 and _convex(tips):
			tips.sort_custom(BoardStroke.before)
			return _pose("LIGHTNING", tips[0], tips[-1])
		return {}
	if inward.size() * 2 != n or not _convex(tips):
		return {}
	for i in inward.size():
		if posmod(inward[i] - inward[i - 1], n) != 2:
			return {}
	if n == 10:
		return _star(points, false)
	var center := Vector2.ZERO
	for tip in tips:
		center += Vector2(tip) * 0.25
	var radius := 0.0
	for tip in tips:
		radius = maxf(radius, center.distance_to(tip))
	return _pose("MORNING_STAR", center, center + Vector2.RIGHT * radius, radius)


# Merge straight subdivisions for the independent parts (a bowstring,
# a fork's central shaft, etc.). Preserve all paid strokes in the ledger.
static func _straight_parts(strokes: Array[BoardStroke]) -> Array[BoardStroke]:
	var parts: Array[BoardStroke] = []
	for stroke in strokes:
		if stroke.kind != BoardStroke.Kind.LINE:
			continue
		var current := stroke
		for i in range(parts.size() - 1, -1, -1):
			var prev := parts[i]
			if BoardStroke.cross(prev.b - prev.a, current.b - current.a) != 0:
				continue
			if prev.b == current.a:
				current = BoardStroke.new(0, prev.a, current.b)
			elif current.b == prev.a:
				current = BoardStroke.new(0, current.a, prev.b)
			else:
				continue
			parts.remove_at(i)
		parts.append(current)
	return parts


static func _other(line: BoardStroke, point: Vector2i) -> Vector2i:
	return line.b if line.a == point else line.a


static func _along(point: Vector2, a: Vector2, b: Vector2) -> float:
	return (point - a).dot(b - a) / (b - a).length_squared()


static func _central(t: float) -> bool:
	return t >= 0.19999 and t <= 0.80001


static func _eye(circle: BoardStroke, edges: Array[BoardStroke]) -> Dictionary:
	var vertices: Array[Vector2i] = []
	for edge in edges:
		for point in [edge.a, edge.b]:
			if point not in vertices:
				vertices.append(point)
	if vertices.size() != 4:
		return {}
	vertices.sort_custom(BoardStroke.before)
	var left := vertices[0]
	var right := vertices[3]
	var top := vertices[1]
	var bottom := vertices[2]
	if left.y != right.y or top.x != bottom.x or top.x * 2 != left.x + right.x \
			or top.y >= left.y or bottom.y <= left.y or circle.a.x != top.x \
			or circle.a.y <= top.y or circle.a.y >= bottom.y:
		return {}
	for edge in edges:
		if edge.a.x == edge.b.x or edge.a.y == edge.b.y or edge.distance_to_path(circle.a) + 0.0001 < circle.a.distance_to(circle.b):
			return {}
	return _pose("EYE", left, circle.a)


static func _bow(arc: BoardStroke, parts: Array[BoardStroke]) -> Dictionary:
	if Vector2(arc.a - arc.via).dot(arc.b - arc.via) > 0:
		return {}
	for chord in parts:
		if chord.a != arc.a or chord.b != arc.b:
			continue
		var arrow := parts[1 - parts.find(chord)]
		var mid := Vector2(chord.a + chord.b) * 0.5
		var forward := Vector2(chord.b - chord.a).orthogonal().normalized()
		if forward.dot(Vector2(arc.via) - mid) < 0:
			forward = -forward
		if BoardStroke.cross(arrow.b - arrow.a, chord.a + chord.b - arrow.a * 2) != 0 \
				or Vector2(arrow.b - arrow.a).dot(chord.b - chord.a) != 0:
			return {}
		var tip := arrow.b if forward.dot(arrow.b - arrow.a) > 0 else arrow.a
		var circle := arc.circle_data()
		var height := circle.z + forward.dot(Vector2(circle.x, circle.y) - mid)
		if forward.dot(Vector2(_other(arrow, tip)) - mid) < 0 and forward.dot(Vector2(tip) - mid) >= height - 0.0001:
			return _pose("BOW", mid, tip)
	return {}


static func _anchor(ring: BoardStroke, arc: BoardStroke, parts: Array[BoardStroke]) -> Dictionary:
	for rod in parts:
		var bar := parts[1 - parts.find(rod)]
		for start: Vector2i in [rod.a, rod.b]:
			var end := _other(rod, start)
			if ring.distance_to_path(start) > 0.2 or arc.distance_to_path(end) > 0.2 or Vector2(start - ring.a).dot(end - start) < 0:
				continue
			var axis := Vector2(end - start)
			if axis.cross(arc.a - start) * axis.cross(arc.b - start) >= 0 or axis.cross(bar.a - start) * axis.cross(bar.b - start) >= 0:
				continue
			var join_pos = Geometry2D.segment_intersects_segment(start, end, bar.a, bar.b)
			if join_pos == null or Vector2(join_pos).is_equal_approx(end) or Vector2(join_pos).is_equal_approx(start):
				continue
			if axis.dot(arc.a - end) >= 0 or axis.dot(arc.b - end) >= 0:
				continue
			var info := arc.circle_data()
			var origin := Vector2(info.x, info.y)
			var portion := absf((Vector2(arc.a) - origin).angle_to(Vector2(end) - origin))
			var sweep := 2.0 * (PI - absf(Vector2(arc.a - arc.via).angle_to(arc.b - arc.via)))
			if _central(portion / sweep):
				return _pose("ANCHOR", ring.a, end)
	return {}


static func composite(strokes: Array[BoardStroke]) -> Dictionary:
	var ring: BoardStroke
	var arc: BoardStroke
	for line in strokes:
		if line.kind == BoardStroke.Kind.CIRCLE:
			if ring != null:
				return {}
			ring = line
		elif line.kind == BoardStroke.Kind.ARC:
			if arc != null:
				return {}
			arc = line
	var parts := _straight_parts(strokes)
	if arc != null and parts.size() == 2:
		return _bow(arc, parts) if ring == null else _anchor(ring, arc, parts)
	if arc == null and ring != null:
		if parts.size() == 4:
			return _eye(ring, parts)
		if parts.size() == 1:
			var fuse := parts[0]
			var radius := ring.a.distance_to(ring.b)
			for start: Vector2i in [fuse.a, fuse.b]:
				var end := _other(fuse, start)
				if absf(start.distance_to(ring.a) - radius) <= 0.2 and end.distance_to(ring.a) > radius \
						and start.distance_to(end) <= 2.0 * radius and Vector2(start - ring.a).dot(end - start) >= 0:
					var result := _pose("BOMB", ring.a, ring.b, radius)
					result.fuse = start.distance_to(end)
					return result
	if ring == null and arc == null and parts.size() == 4:
		return _fork(parts)
	return {}


static func _fork(parts: Array[BoardStroke]) -> Dictionary:
	for bar in parts:
		var side := Vector2(bar.b - bar.a)
		for shaft in parts:
			if shaft == bar or absf(side.normalized().dot(Vector2(shaft.b - shaft.a).normalized())) > 0.70711:
				continue
			var joint = Geometry2D.segment_intersects_segment(bar.a, bar.b, shaft.a, shaft.b)
			if joint == null or not _central(_along(joint, bar.a, bar.b)):
				continue
			var teeth := parts.duplicate()
			teeth.erase(bar)
			teeth.erase(shaft)
			if bar.a not in [teeth[0].a, teeth[0].b]:
				teeth.reverse()
			if bar.a not in [teeth[0].a, teeth[0].b] or bar.b not in [teeth[1].a, teeth[1].b]:
				continue
			var u := _other(teeth[0], bar.a)
			var v := _other(teeth[1], bar.b)
			var sign_u := side.cross(u - bar.a)
			if sign_u * side.cross(v - bar.b) <= 0 or absf(side.normalized().dot(Vector2(u - bar.a).normalized())) > 0.70711 \
					or absf(side.normalized().dot(Vector2(v - bar.b).normalized())) > 0.70711:
				continue
			if side.cross(shaft.a - bar.a) * side.cross(shaft.b - bar.a) >= 0:
				continue
			if Geometry2D.segment_intersects_segment(bar.a, u, bar.b, v) != null \
					or Geometry2D.segment_intersects_segment(bar.a, u, shaft.a, shaft.b) != null \
					or Geometry2D.segment_intersects_segment(bar.b, v, shaft.a, shaft.b) != null:
				continue
			var tip := shaft.a if sign_u * side.cross(shaft.a - bar.a) > 0 else shaft.b
			return _pose("FORK", _other(shaft, tip), tip)
	return {}


static func branched(graph: Dictionary, rings: int, crossings: int) -> Dictionary:
	if crossings or graph.size() not in [4, 5, 6]:
		return {}
	if rings == 2 and graph.size() == 6:
		return _joined_fish(graph)
	var ends := []
	for v in graph:
		if graph[v].size() == 1:
			ends.append(v)
	# Walk from the free end of the handle.
	if rings == 0 and ends.size() == 2 and graph.size() == 5:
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
			if not _convex(head):
				continue
			var length := 0.0
			for i in 3:
				length += Vector2(head[i]).distance_to(head[i + 1])
			if at.distance_to(head[0]) * 2 > length:
				continue
			if Geometry2D.is_point_in_polygon(Vector2(head[0]).lerp(grip, 0.01), PackedVector2Array(head)):
				continue
			return _pose("CANE", grip, head[0], length / 3.0)
	if rings != 1 or ends.size() != 1:
		return {}
	var grip: Vector2i = ends[0]
	var base: Vector2i = graph[grip][0]
	if graph.size() == 4 and graph[base].size() == 3:
		for v: Vector2i in graph[base]:
			if v != grip and absf(Vector2(base - grip).angle_to(v - base)) <= deg_to_rad(25.0):
				return _pose("BLADE", grip, v)
	if graph.size() == 6 and graph[base].size() == 2:
		var joint: Vector2i = graph[base][1] if graph[base][0] == grip else graph[base][0]
		if graph[joint].size() != 3:
			return {}
		var corners: Array = graph[joint].duplicate()
		corners.erase(base)
		var a: Vector2i = corners[0]
		var b: Vector2i = corners[1]
		if not BoardStroke.on_segment(joint, a, b) or not _central(_along(joint, a, b)):
			return {}
		var tip: Vector2i = graph[a][0] if graph[a][0] != joint else graph[a][1]
		var shaft := Vector2(base - joint)
		var hook := Vector2(grip - base)
		var angle := absf(rad_to_deg(shaft.angle_to(hook)))
		if BoardStroke.cross(b - a, base - a) * BoardStroke.cross(b - a, tip - a) < 0 \
				and absf(shaft.normalized().dot(Vector2(b - a).normalized())) <= 0.70711 \
				and hook.length() <= shaft.length() and angle >= 59.999 and angle <= 150.001:
			var canopy := _pose("UMBRELLA", base, joint)
			canopy.rim = [a, b, tip]
			return canopy
	return {}
