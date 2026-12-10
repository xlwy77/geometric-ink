extends RefCounted

const LAST_GRID_POINT := 12


## All coordinates here belong to the authoring grid. Draw and hit-test the
## same path so an eraser works on the circumference and on either arc sweep.
static func stroke_path(stroke: Dictionary) -> PackedVector2Array:
	var points: Array = stroke["points"]
	var a := Vector2(points[0][0], points[0][1])
	var b := Vector2(points[1][0], points[1][1])
	if a == b:
		return PackedVector2Array()
	match stroke["kind"]:
		"line":
			return PackedVector2Array([a, b])
		"circle":
			return _round_path(a, a.distance_to(b), 0.0, TAU)
		"arc":
			var c := Vector2(points[2][0], points[2][1])
			var ab := b - a
			var ac := c - a
			var determinant := 2.0 * ab.cross(ac)
			if is_zero_approx(determinant):
				return PackedVector2Array()
			var center := a + Vector2(
				ac.y * ab.length_squared() - ab.y * ac.length_squared(),
				ab.x * ac.length_squared() - ac.x * ab.length_squared()
			) / determinant
			var start_angle := (a - center).angle()
			var sweep := fposmod((c - center).angle() - start_angle, TAU)
			var through_offset := fposmod((b - center).angle() - start_angle, TAU)
			if through_offset > sweep:
				sweep -= TAU
				through_offset = TAU - through_offset
			var path := _round_path(center, a.distance_to(center), start_angle, sweep, through_offset)
			path[0] = a
			path[path.size() - 1] = c
			return path
	return PackedVector2Array()


static func _round_path(center: Vector2, radius: float, start: float, sweep: float, through_offset: float = -1.0) -> PackedVector2Array:
	# Include the four extrema whenever they lie on the arc. Bounds are then
	# reliable even for shallow arcs whose furthest point sits between samples.
	var breaks: Array[float] = [0.0, absf(sweep)]
	if through_offset > 0.0:
		breaks.append(through_offset)
	for quadrant: int in 4:
		var offset := fposmod((quadrant * PI / 2.0 - start) * signf(sweep), TAU)
		if offset > 0.00001 and offset < absf(sweep) - 0.00001 and not is_equal_approx(offset, through_offset):
			breaks.append(offset)
	breaks.sort()
	var path := PackedVector2Array([center + Vector2.from_angle(start) * radius])
	for index in range(1, breaks.size()):
		var span := breaks[index] - breaks[index - 1]
		var segments := maxi(1, ceili(span / 0.065))
		for step in range(1, segments + 1):
			var angle := start + signf(sweep) * (breaks[index - 1] + span * step / segments)
			path.append(center + Vector2.from_angle(angle) * radius)
	return path


static func fits_grid(path: PackedVector2Array) -> bool:
	if path.size() < 2:
		return false
	for p in path:
		if p.x < -0.0001 or p.y < -0.0001 or p.x > LAST_GRID_POINT + 0.0001 or p.y > LAST_GRID_POINT + 0.0001:
			return false
	return true
