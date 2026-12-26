extends RefCounted

## Joining is a rigid edit. A preview never alters either source drawing.
const MAX_SUGGESTIONS := 6


static func _rotate(point: Vector2i, turns: int) -> Vector2i:
	match posmod(turns, 4):
		1:
			return Vector2i(-point.y, point.x)
		2:
			return -point
		3:
			return Vector2i(point.y, -point.x)
	return point


static func transform(lines: Array[BoardStroke], offset: Vector2i, turns: int) -> Array[BoardStroke]:
	var result: Array[BoardStroke] = []
	for line in lines:
		# BoardStroke also restores canonical endpoint order after rotation.
		result.append(BoardStroke.new(line.id, _rotate(line.a, turns) + offset,
				_rotate(line.b, turns) + offset, line.paid_black_ink, line.thickness, line.kind, _rotate(line.via, turns) + offset))
	return result


static func error(a: Array[BoardStroke], b: Array[BoardStroke], rules: BoardRules) -> String:
	if a.is_empty() or b.is_empty():
		return "请选两件已有图形。"
	if a.size() + b.size() > rules.stroke_limit:
		return "合计 %d 笔，超过每件 %d 笔上限。请先减笔。" % [a.size() + b.size(), rules.stroke_limit]
	var lines := a + b
	for i in lines.size():
		var line := lines[i]
		if not line.fits(rules.grid_size):
			return "图形超出画板，请向内移动。"
		if line.a == line.b:
			return "请先移除零长度的笔画。"
		for j in i:
			if BoardStroke.overlap(line, lines[j]):
				return "线段重叠了，请错开后再相接。"
	# Named composites may contain a pupil inside a frame, or a shaft
	# crossing a string/bar. Never relax connectivity for arbitrary strokes.
	if GridPatternRecognizer.matches_composite(lines, rules):
		return ""
	# Require one connected component, including any previously detached ink.
	# An endpoint on a segment counts, but two crossing interiors do not.
	var connected: Array[BoardStroke] = [lines.pop_back()]
	var head := 0
	while head < connected.size() and not lines.is_empty():
		for i in range(lines.size() - 1, -1, -1):
			if BoardStroke.touches(connected[head], lines[i]):
				connected.append(lines[i])
				lines.remove_at(i)
		head += 1
	if not lines.is_empty():
		return "请让所有笔画通过端点相接。只交叉不算相连。"
	return ""


## Each possible join has at least one end of one piece on a grid point
## of the other. Enumerate these translations instead of scanning the board.
static func _anchors(lines: Array[BoardStroke]) -> Dictionary[Vector2i, bool]:
	var points: Dictionary[Vector2i, bool] = {}
	for line in lines:
		if line.kind != BoardStroke.Kind.LINE:
			for point in line.anchors():
				points[point] = true
			continue
		points[line.a] = true
		points[line.b] = true
		var span := line.b - line.a
		var steps := maxi(absi(span.x), absi(span.y))
		for i in range(1, steps):
			if span.x * i % steps == 0 and span.y * i % steps == 0:
				@warning_ignore("integer_division")
				points.get_or_add(line.a + (span * i) / steps, false)
	return points


static func _bounds(lines: Array[BoardStroke]) -> Rect2i:
	var rect := Rect2i(lines[0].a, Vector2i.ZERO)
	for line in lines:
		var box := line.bounds().grow(-0.0001)
		rect = rect.expand(Vector2i(box.position.floor())).expand(Vector2i(box.end.ceil()))
	return rect


## Equivalent joins under rotation or reflection would fill the list with
## e.g. four identical right angles. Prefer the nearest representative.
static func _distances(a: Dictionary[Vector2i, bool], b: Dictionary[Vector2i, bool], offset: Vector2i) -> PackedInt32Array:
	var result := PackedInt32Array()
	for p in a:
		if a[p]:
			for q in b:
				if b[q]:
					result.append(p.distance_squared_to(q + offset))
	result.sort()
	return result


static func suggestions(a: Array[BoardStroke], b: Array[BoardStroke], rules: BoardRules) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if a.is_empty() or b.is_empty() or a.size() + b.size() > rules.stroke_limit:
		return result
	var fixed := _anchors(a)
	var original := _bounds(b)
	var candidates := {}
	var has_curve := (a + b).any(func(line: BoardStroke): return line.kind != BoardStroke.Kind.LINE)
	for turns in 4:
		var rotated := transform(b, Vector2i.ZERO, turns)
		var bounds := _bounds(rotated)
		var moving := _anchors(rotated)
		var offsets: Dictionary[Vector2i, bool] = {}
		for p in fixed:
			for q in moving:
				if fixed[p] or moving[q]:
					offsets[p - q] = true
		# The pupil and string crossing may have no shared endpoint. On
		# the small live board also try placements with overlapping bounds.
		if has_curve:
			var box := _bounds(a)
			for x in range(box.position.x - bounds.end.x, box.end.x - bounds.position.x + 1):
				for y in range(box.position.y - bounds.end.y, box.end.y - bounds.position.y + 1):
					offsets[Vector2i(x, y)] = true
		for offset in offsets:
			if not rules.contains(bounds.position + offset) or not rules.contains(bounds.end + offset):
				continue
			var key := _distances(fixed, moving, offset)
			var delta := bounds.position + bounds.end + 2 * offset - original.position - original.end
			var score := delta.length_squared() * 4 + mini(turns, 4 - turns)
			if candidates.has(key) and candidates[key].score <= score:
				continue
			var placed := transform(rotated, offset, 0)
			if error(a, placed, rules).is_empty():
				candidates[key] = {"score": score, "offset": offset, "turns": turns, "placed": placed}

	var forms := {}
	var ranked: Array = []
	for row: Dictionary in candidates.values():
		if row.score == 0:
			continue  # The editor already presents the original alignment.
		var facts := GridPatternRecognizer.recognize(a + row.placed, rules)
		row.form = facts.form
		row.priority = 2 if facts.rule_id.is_empty() else int(facts.tail_id != 0)
		# Keep a head with a centered handle ahead of a corner-mounted
		# flag. Only break ties between complete, named results.
		if row.priority == 0 and not has_curve:
			var anchors := _anchors(row.placed)
			for point: Vector2i in fixed:
				if anchors.has(point) and fixed[point] != anchors[point]:
					row.priority = -1
					break
		ranked.append(row)
	ranked.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return x.score < y.score if x.priority == y.priority else x.priority < y.priority)
	var alternatives: Array[Dictionary] = []
	for row: Dictionary in ranked:
		var choice := {"offset": row.offset, "turns": row.turns}
		if forms.has(row.form):
			alternatives.append(choice)
		else:
			result.append(choice)
			forms[row.form] = true
			if result.size() == MAX_SUGGESTIONS:
				return result
	for choice in alternatives:
		if result.size() == MAX_SUGGESTIONS:
			break
		result.append(choice)
	return result
