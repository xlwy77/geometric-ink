extends RefCounted


## Identifies the visible geometry of a valid library drawing. The original
## coordinates and stroke order remain on the editable asset.
static func key(strokes: Array) -> String:
	if strokes.is_empty():
		return ""
	var first := _grid_point(strokes[0].points[0])
	var lower := first
	var upper := first
	var largest_radius_squared := 0
	for stroke: Dictionary in strokes:
		var points: Array = stroke.points
		var a := _grid_point(points[0])
		var b := a
		if stroke.kind == "circle":
			# The point clicked on the circumference is not a feature of a circle.
			largest_radius_squared = maxi(largest_radius_squared, a.distance_squared_to(_grid_point(points[1])))
		else:
			b = _grid_point(points.back())
		lower = lower.min(a).min(b)
		upper = upper.max(a).max(b)

	var span := maxi(upper.x - lower.x, upper.y - lower.y)
	# All anchors coincide only for concentric circles. Their relative sizes
	# still distinguish them, even when the radii are irrational grid lengths.
	var squared_scale := span * span if span > 0 else largest_radius_squared
	var scale := maxi(1, span)
	var tokens: Dictionary[String, bool] = {}
	var line_groups: Dictionary[Vector3i, Array] = {}
	for stroke: Dictionary in strokes:
		var points: Array = stroke.points
		var a := _grid_point(points[0])
		var b := _grid_point(points[1])
		match stroke.kind:
			"line":
				_group_line(line_groups, a, b)
			"circle":
				var radius := _fraction(a.distance_squared_to(b), squared_scale)
				tokens["C:" + _point_key(a, lower, scale) + ":" + radius] = true
			"arc":
				tokens[_arc_key(a, b, _grid_point(points[2]), lower, scale)] = true
	for segments: Array in line_groups.values():
		_append_line_keys(tokens, segments, lower, scale)
	var ordered := tokens.keys()
	ordered.sort()
	return "g1_" + "|".join(ordered).sha256_text()


static func _grid_point(point: Array) -> Vector2i:
	return Vector2i(int(point[0]), int(point[1]))


static func _point_key(point: Vector2i, origin: Vector2i, scale: int) -> String:
	return _fraction(point.x - origin.x, scale) + "," + _fraction(point.y - origin.y, scale)


static func _gcd(a: int, b: int) -> int:
	a = absi(a)
	b = absi(b)
	while b != 0:
		var remainder := a % b
		a = b
		b = remainder
	return a


@warning_ignore_start("integer_division")
static func _fraction(numerator: int, denominator: int) -> String:
	var divisor := _gcd(numerator, denominator) * signi(denominator)
	return "%d/%d" % [numerator / divisor, denominator / divisor]


static func _group_line(groups: Dictionary[Vector3i, Array], a: Vector2i, b: Vector2i) -> void:
	var start := a if a < b else b
	var end := b if a < b else a
	var direction := end - start
	direction /= _gcd(direction.x, direction.y)
	var offset := direction.x * start.y - direction.y * start.x
	var group: Array = groups.get_or_add(Vector3i(direction.x, direction.y, offset), [])
	group.append([start, end])
@warning_ignore_restore("integer_division")


static func _append_line_keys(tokens: Dictionary[String, bool], segments: Array, origin: Vector2i, scale: int) -> void:
	# A split or retraced straight stroke covers the same closed interval.
	segments.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var start: Vector2i = segments[0][0]
	var end: Vector2i = segments[0][1]
	for i in range(1, segments.size()):
		var next: Array = segments[i]
		if next[0] > end:
			tokens["L:" + _point_key(start, origin, scale) + ":" + _point_key(end, origin, scale)] = true
			start = next[0]
			end = next[1]
		elif next[1] > end:
			end = next[1]
	tokens["L:" + _point_key(start, origin, scale) + ":" + _point_key(end, origin, scale)] = true


static func _arc_key(a: Vector2i, through: Vector2i, b: Vector2i, origin: Vector2i, scale: int) -> String:
	var start := a if a < b else b
	var end := b if a < b else a
	var chord := end - start
	var via := through - start
	var cross_value := chord.x * via.y - chord.y * via.x
	var dot_value := chord.x * via.x + chord.y * via.y
	# The circumcenter is start + chord/2 + t * perpendicular(chord).
	# t fixes the circle; the side of the through-point selects one of its two arcs.
	var t := _fraction(via.length_squared() - dot_value, 2 * cross_value)
	return "A:%s:%s:%s:%d" % [_point_key(start, origin, scale), _point_key(end, origin, scale), t, signi(cross_value)]
