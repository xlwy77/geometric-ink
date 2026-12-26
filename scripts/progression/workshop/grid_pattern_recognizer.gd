class_name GridPatternRecognizer
extends RefCounted

enum Form { EMPTY, STICK, LONG_STICK, BEND, TIP_TRIANGLE, WIDE_TRIANGLE, FALLBACK_WHIP, FALLBACK_HAMMER, HAMMER, STAR, FISH, EYE, MORNING_STAR, UMBRELLA, BLADE, FORK, CANE, LIGHTNING, BOMB, BOW, ANCHOR }
enum Shape { NONE, LINE, BEND, TRIANGLE, SQUARE, RECTANGLE, PENTAGON, STAR, HAMMER, FISH, EYE, MORNING_STAR, UMBRELLA, BLADE, FORK, CANE, LIGHTNING, BOMB, BOW, ANCHOR }

const Sketch = preload("res://scripts/progression/workshop/sketch_geometry.gd")

static var _geometry_tests: Dictionary[StringName, Callable] = {
	&"geometry.line_standard": func(facts: MatchResult, rules: BoardRules) -> bool:
		return facts.shape == Shape.LINE and facts.line_length + 0.00001 < rules.long_stick_length,
	&"geometry.line_extended": func(facts: MatchResult, rules: BoardRules) -> bool:
		return facts.shape == Shape.LINE and facts.line_length + 0.00001 >= rules.long_stick_length,
	&"geometry.bend": func(facts: MatchResult, _rules: BoardRules) -> bool:
		return facts.shape == Shape.BEND,
	&"geometry.triangle_tip": func(facts: MatchResult, rules: BoardRules) -> bool:
		return facts.shape == Shape.TRIANGLE and facts.min_angle_deg <= rules.tip_angle_deg + 0.00001,
	&"geometry.triangle_wide": func(facts: MatchResult, rules: BoardRules) -> bool:
		return facts.shape == Shape.TRIANGLE and facts.min_angle_deg > rules.tip_angle_deg + 0.00001,
	&"geometry.hammer": func(facts: MatchResult, _rules: BoardRules) -> bool:
		return facts.shape == Shape.HAMMER,
}


class MatchResult:
	var form: Form = Form.EMPTY
	var rule_id: StringName
	var shape_id: StringName
	var variant_id: StringName
	var blueprint_id: StringName
	var shape: Shape = Shape.NONE
	var usable_strokes: Array[int] = []
	var junctions: Array[Vector2i] = []
	var tail_id: int = 0
	var vertices: int = 0
	var edges: int = 0
	var rings: int = 0
	var crossings: int = 0
	var turns: int = 0
	var min_angle_deg: float = 0.0
	var line_length: float = 0.0
	var hammer_handle_length: float = 0.0
	var hammer_head_area: float = 0.0
	var hammer_grip: Vector2
	var hammer_junction: Vector2
	var hammer_head_center: Vector2
	var thickness: int = 0
	var sketch: Dictionary = {}


static func recognize(strokes: Array[BoardStroke], rules: BoardRules) -> MatchResult:
	if strokes.is_empty():
		return MatchResult.new()
	for i: int in strokes.size():
		var line: BoardStroke = strokes[i]
		if not line.fits(rules.grid_size):
			return MatchResult.new()
		for j: int in i:
			if BoardStroke.overlap(line, strokes[j]):
				return MatchResult.new()
	var curves := strokes.any(func(s: BoardStroke): return s.kind != BoardStroke.Kind.LINE)
	var composite := Sketch.composite(strokes) if curves or strokes.size() >= 4 else {}
	if curves or not composite.is_empty():
		var whole := MatchResult.new()
		whole.form = Form.FALLBACK_HAMMER if strokes.any(func(s: BoardStroke): return s.kind == BoardStroke.Kind.CIRCLE) else Form.FALLBACK_WHIP
		whole.sketch = composite
		if not composite.is_empty():
			whole.shape = Shape[composite.name]
		_apply_rules(whole, rules)
		for part in strokes:
			whole.usable_strokes.append(part.id)
			whole.thickness = maxi(whole.thickness, part.thickness)
		return whole
	var main: Array[BoardStroke] = _main_component(strokes)
	var graph: Dictionary[Vector2i, Array] = _graph(main)
	var result: MatchResult = _identify(graph.duplicate(true), rules, main.size() == strokes.size())
	for point: Vector2i in graph:
		if graph[point].size() >= 3:
			result.junctions.append(point)
	# Only a single dangling original stroke may be ignored, and only if
	# removing it exposes a named, supported closed weapon.
	if result.form == Form.FALLBACK_HAMMER and result.rings == 1 and result.crossings == 0:
		var tip_points: Array[Vector2i] = []
		for point: Vector2i in graph:
			if graph[point].size() == 1:
				tip_points.append(point)
		if tip_points.size() == 1:
			for line: BoardStroke in main:
				if line.a != tip_points[0] and line.b != tip_points[0]:
					continue
				var core: Array[BoardStroke] = main.duplicate()
				core.erase(line)
				if _main_component(core).size() != core.size():
					break
				var match_core: MatchResult = _identify(_graph(core), rules)
				if match_core.form in [Form.TIP_TRIANGLE, Form.WIDE_TRIANGLE]:
					match_core.tail_id = line.id
					match_core.junctions = result.junctions
					result = match_core
					main = core
				break
	for line: BoardStroke in main:
		result.usable_strokes.append(line.id)
		result.thickness = maxi(result.thickness, line.thickness)
	return result


static func _main_component(strokes: Array[BoardStroke]) -> Array[BoardStroke]:
	var visited: Dictionary[int, bool] = {}
	var best: Array[BoardStroke] = []
	var best_edges: int = -1
	for i: int in strokes.size():
		if visited.has(i):
			continue
		var open: Array[int] = [i]
		var component: Array[BoardStroke] = []
		visited[i] = true
		while not open.is_empty():
			var source: int = open.pop_back()
			component.append(strokes[source])
			for j: int in strokes.size():
				if not visited.has(j) and BoardStroke.touches(strokes[source], strokes[j]):
					visited[j] = true
					open.append(j)
		var graph: Dictionary[Vector2i, Array] = _graph(component)
		_simplify(graph)
		var edges: int = 0
		for neighbors: Array in graph.values():
			edges += neighbors.size()
		@warning_ignore("integer_division")
		edges /= 2
		component.sort_custom(BoardStroke.by_age)
		if edges > best_edges or (edges == best_edges and BoardStroke.by_age(component[0], best[0])):
			best = component
			best_edges = edges
	return best


static func _graph(strokes: Array[BoardStroke]) -> Dictionary[Vector2i, Array]:
	var graph: Dictionary[Vector2i, Array] = {}
	var endpoints: Dictionary[Vector2i, bool] = {}
	for line: BoardStroke in strokes:
		endpoints[line.a] = true
		endpoints[line.b] = true
	for line: BoardStroke in strokes:
		var points: Array[Vector2i] = []
		for point: Vector2i in endpoints:
			if BoardStroke.on_segment(point, line.a, line.b):
				points.append(point)
		points.sort_custom(BoardStroke.before)
		for i: int in range(1, points.size()):
			_connect(graph, points[i - 1], points[i])
	return graph


static func _connect(graph: Dictionary[Vector2i, Array], a: Vector2i, b: Vector2i) -> void:
	var left: Array = graph.get_or_add(a, [])
	var right: Array = graph.get_or_add(b, [])
	if b not in left:
		left.append(b)
	if a not in right:
		right.append(a)


static func _simplify(graph: Dictionary[Vector2i, Array]) -> void:
	var changed: bool = true
	while changed:
		changed = false
		for point: Vector2i in graph.keys():
			var neighbors: Array = graph[point]
			if neighbors.size() != 2:
				continue
			var a: Vector2i = neighbors[0]
			var b: Vector2i = neighbors[1]
			if not BoardStroke.on_segment(point, a, b):
				continue
			graph[a].erase(point)
			graph[b].erase(point)
			graph.erase(point)
			_connect(graph, a, b)
			changed = true


static func _identify(graph: Dictionary[Vector2i, Array], rules: BoardRules, whole := false) -> MatchResult:
	_simplify(graph)
	var result: MatchResult = MatchResult.new()
	result.vertices = graph.size()
	if graph.is_empty():
		return result
	var segments: Array[BoardStroke] = []
	for a: Vector2i in graph:
		if graph[a].size() == 2:
			result.turns += 1
		for b: Vector2i in graph[a]:
			if BoardStroke.before(a, b):
				segments.append(BoardStroke.new(0, a, b))
	result.edges = segments.size()
	result.rings = result.edges - result.vertices + 1
	for i: int in segments.size():
		var a: BoardStroke = segments[i]
		for j: int in i:
			var b: BoardStroke = segments[j]
			if _proper_crossing(a, b):
				result.crossings += 1
	result.form = Form.FALLBACK_HAMMER if result.rings > 0 else Form.FALLBACK_WHIP
	if result.edges == 1 and result.vertices == 2:
		result.shape = Shape.LINE
		result.line_length = Vector2(segments[0].b - segments[0].a).length()
	elif result.edges == 2 and result.vertices == 3:
		for corner: Vector2i in graph:
			if graph[corner].size() == 2:
				var a: Vector2i = graph[corner][0]
				var b: Vector2i = graph[corner][1]
				if BoardStroke.cross(a - corner, b - corner) != 0:
					result.shape = Shape.BEND
	elif result.rings == 1:
		var cycle := _ordered_cycle(graph)
		if cycle.is_empty():
			_identify_hammer(graph, result)
		else:
			_identify_cycle(cycle, result)
	if whole and result.shape != Shape.HAMMER and result.edges >= 4:
		var loop := _ordered_cycle(graph)
		result.sketch = Sketch.branched(graph, result.rings, result.crossings) if loop.is_empty() else Sketch.cycle(loop, result.crossings)
		if not result.sketch.is_empty():
			result.shape = Shape[result.sketch.name]
	_apply_rules(result, rules)
	return result


static func _apply_rules(facts: MatchResult, rules: BoardRules) -> void:
	var best: WorkshopPatternRule
	var ambiguous: bool = false
	for rule: WorkshopPatternRule in rules.patterns:
		if not matches_geometry(facts, rules, rule.geometry_rule_id):
			continue
		if best == null or rule.priority > best.priority:
			best = rule
			ambiguous = false
		elif rule.priority == best.priority and (rule.id != best.id or rule.form != best.form):
			ambiguous = true
	if best != null and not ambiguous:
		facts.form = best.form as Form
		facts.rule_id = best.id
		facts.shape_id = best.shape_id
		facts.variant_id = best.variant_id
		facts.blueprint_id = best.blueprint_id
	else:
		facts.shape_id = WorkshopForms.PROFILES[Form.keys()[facts.form]].shape_id


static func geometry_ids() -> Array[StringName]:
	var ids: Array[StringName] = _geometry_tests.keys()
	for name: String in WorkshopForms.PROFILES:
		if Form[name] >= Form.STAR:
			ids.append(StringName("geometry." + name.to_lower()))
	return ids


## Collinear subdivisions have been removed. The rectangle's four corners, its
## side midpoint and the free end of the handle are the only six vertices.
static func _identify_hammer(graph: Dictionary[Vector2i, Array], result: MatchResult) -> void:
	if graph.size() != 6 or result.crossings != 0:
		return
	for grip: Vector2i in graph:
		if graph[grip].size() != 1:
			continue
		var joint: Vector2i = graph[grip][0]
		if graph[joint].size() != 3 or grip.distance_squared_to(joint) < 4:
			return
		var corners: Array = graph[joint].duplicate()
		corners.erase(grip)
		var a: Vector2i = corners[0]
		var b: Vector2i = corners[1]
		if a + b != joint * 2 or graph[a].size() != 2 or graph[b].size() != 2:
			return
		var far_a: Vector2i = graph[a][1] if graph[a][0] == joint else graph[a][0]
		var far_b: Vector2i = graph[b][1] if graph[b][0] == joint else graph[b][0]
		var depth := far_a - a
		var side := b - a
		if far_b not in graph[far_a] or far_b - b != depth or Vector2(side).dot(Vector2(depth)) != 0:
			return
		var handle := grip - joint
		if side.length_squared() < depth.length_squared() or Vector2(handle).dot(Vector2(depth)) >= 0:
			return
		result.shape = Shape.HAMMER
		result.hammer_handle_length = Vector2(handle).length()
		result.hammer_head_area = absi(BoardStroke.cross(side, depth))
		result.hammer_grip = Vector2(grip)
		result.hammer_junction = Vector2(joint)
		result.hammer_head_center = Vector2(a + far_b) * 0.5
		return


static func matches_geometry(facts: MatchResult, rules: BoardRules, id: StringName) -> bool:
	if not facts.sketch.is_empty():
		return id == StringName("geometry." + facts.sketch.name.to_lower())
	return _geometry_tests.has(id) and _geometry_tests[id].call(facts, rules)


static func _proper_crossing(left: BoardStroke, right: BoardStroke) -> bool:
	var u: Vector2i = left.b - left.a
	var v: Vector2i = right.b - right.a
	var a: int = BoardStroke.cross(u, right.a - left.a)
	var b: int = BoardStroke.cross(u, right.b - left.a)
	var c: int = BoardStroke.cross(v, left.a - right.a)
	var d: int = BoardStroke.cross(v, left.b - right.a)
	return a != 0 and b != 0 and c != 0 and d != 0 and (a > 0) != (b > 0) and (c > 0) != (d > 0)


static func _ordered_cycle(graph: Dictionary[Vector2i, Array]) -> Array[Vector2i]:
	for neighbors: Array in graph.values():
		if neighbors.size() != 2:
			return []
	var points: Array[Vector2i] = []
	var start: Vector2i = graph.keys()[0]
	var previous: Vector2i = start
	var current: Vector2i = graph[start][0]
	points.append(start)
	while current != start and points.size() < graph.size():
		points.append(current)
		var neighbors: Array = graph[current]
		var next_point: Vector2i = neighbors[1] if neighbors[0] == previous else neighbors[0]
		previous = current
		current = next_point
	return points if current == start and points.size() == graph.size() else []


static func _identify_cycle(points: Array[Vector2i], result: MatchResult) -> void:
	var count: int = points.size()
	if count < 3:
		return
	var right_angles: bool = true
	var equal_sides: bool = true
	var min_angle: float = 180.0
	var first_side: int = (points[1] - points[0]).length_squared()
	for i: int in count:
		var a: Vector2i = points[posmod(i - 1, count)] - points[i]
		var b: Vector2i = points[(i + 1) % count] - points[i]
		var dot_product: int = a.x * b.x + a.y * b.y
		right_angles = right_angles and dot_product == 0
		equal_sides = equal_sides and b.length_squared() == first_side
		var angle: float = rad_to_deg(atan2(float(absi(BoardStroke.cross(a, b))), float(dot_product)))
		min_angle = minf(min_angle, angle)
	result.min_angle_deg = min_angle
	if count == 3 and result.crossings == 0 and min_angle > 0.0:
		result.shape = Shape.TRIANGLE
	elif count == 4 and right_angles and result.crossings == 0:
		result.shape = Shape.SQUARE if equal_sides else Shape.RECTANGLE
	elif count == 5:
		if result.crossings == 5:
			result.shape = Shape.STAR
		elif result.crossings == 0:
			result.shape = Shape.PENTAGON
