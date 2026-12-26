extends RefCounted

const Geometry = preload("../sketch_geometry.gd")


static func bow(input: Geometry, _rules: BoardRules) -> Dictionary:
	var arc := input.arcs[0]
	var parts := input.parts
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
		if forward.dot(Vector2(Geometry.other(arrow, tip)) - mid) < 0 and forward.dot(Vector2(tip) - mid) >= height - 0.0001:
			return Geometry.pose("BOW", mid, tip)
	return {}


static func anchor(input: Geometry, _rules: BoardRules) -> Dictionary:
	var arc := input.arcs[0]
	var ring := input.circles[0]
	var parts := input.parts
	for rod in parts:
		var bar := parts[1 - parts.find(rod)]
		for start: Vector2i in [rod.a, rod.b]:
			var end := Geometry.other(rod, start)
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
			# Measure along the arc through via, including sweeps over 180°.
			var first := Vector2(arc.a) - origin
			var direction := signf(Vector2(arc.via - arc.a).cross(arc.b - arc.a))
			var portion := fposmod(first.angle_to(Vector2(end) - origin) * direction, TAU)
			var sweep := fposmod(first.angle_to(Vector2(arc.b) - origin) * direction, TAU)
			if Geometry.central(portion / sweep):
				return Geometry.pose("ANCHOR", ring.a, end)
	return {}


static func bomb(input: Geometry, _rules: BoardRules) -> Dictionary:
	var ring := input.circles[0]
	var fuse := input.parts[0]
	var radius := ring.a.distance_to(ring.b)
	for start: Vector2i in [fuse.a, fuse.b]:
		var end := Geometry.other(fuse, start)
		if absf(start.distance_to(ring.a) - radius) <= 0.2 and end.distance_to(ring.a) > radius \
				and start.distance_to(end) <= 2.0 * radius and Vector2(start - ring.a).dot(end - start) >= 0:
			var result := Geometry.pose("BOMB", ring.a, ring.b, radius)
			result.fuse = start.distance_to(end)
			return result
	return {}


static func fork(input: Geometry, _rules: BoardRules) -> Dictionary:
	var parts := input.parts
	for bar in parts:
		var side := Vector2(bar.b - bar.a)
		for shaft in parts:
			if shaft == bar or absf(side.normalized().dot(Vector2(shaft.b - shaft.a).normalized())) > 0.70711:
				continue
			var joint = Geometry2D.segment_intersects_segment(bar.a, bar.b, shaft.a, shaft.b)
			if joint == null or not Geometry.central(Geometry.along(joint, bar.a, bar.b)):
				continue
			var teeth := parts.duplicate()
			teeth.erase(bar)
			teeth.erase(shaft)
			if bar.a not in [teeth[0].a, teeth[0].b]:
				teeth.reverse()
			if bar.a not in [teeth[0].a, teeth[0].b] or bar.b not in [teeth[1].a, teeth[1].b]:
				continue
			var u := Geometry.other(teeth[0], bar.a)
			var v := Geometry.other(teeth[1], bar.b)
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
			return Geometry.pose("FORK", Geometry.other(shaft, tip), tip)
	return {}
