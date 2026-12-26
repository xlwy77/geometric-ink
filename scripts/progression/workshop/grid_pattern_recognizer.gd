class_name GridPatternRecognizer
extends RefCounted

# Keep the public enum names used by the editor and combat code.
const Form = WorkshopForms.Form
const Shape = WorkshopForms.Shape
const Sketch = preload("sketch_geometry.gd")
const GeometryIndex = preload("patterns/geometry_index.gd")
static var _index := GeometryIndex.new()


class MatchResult:
	var form: Form = Form.EMPTY
	var ambiguous := false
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
	# Existing consumers use these properties. The winning geometry owns
	# its measurements, so rejected candidates cannot affect combat.
	var hammer_handle_length: float:
		get: return sketch.get("handle_length", 0.0)
	var hammer_head_area: float:
		get: return sketch.get("head_area", 0.0)
	var hammer_grip: Vector2:
		get: return sketch.get("grip", Vector2.ZERO) if shape == Shape.HAMMER else Vector2.ZERO
	var hammer_junction: Vector2:
		get: return sketch.get("junction", Vector2.ZERO)
	var hammer_head_center: Vector2:
		get: return sketch.get("tip", Vector2.ZERO) if shape == Shape.HAMMER else Vector2.ZERO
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
	var input := Sketch.new()
	input.read_parts(strokes)
	var hits: Dictionary[StringName, Dictionary] = {}
	_index.collect(input, rules, hits)
	var curved := not input.circles.is_empty() or not input.arcs.is_empty()
	var main: Array[BoardStroke] = strokes if curved else _main_component(strokes)
	# A complete, disconnected composite (e.g. three tines crossing a bar)
	# takes precedence over any individual component. A connected drawing
	# can match both families, so resolve both sets of candidates together.
	if curved or (main.size() != strokes.size() and not hits.is_empty()):
		var whole := MatchResult.new()
		whole.form = Form.FALLBACK_WHIP if input.circles.is_empty() else Form.FALLBACK_HAMMER
		_apply_rules(whole, rules, hits)
		if curved or whole.ambiguous or not whole.rule_id.is_empty():
			_record_ink(whole, strokes)
			return whole
	var graph: Dictionary[Vector2i, Array] = _graph(main)
	var result := _identify(graph.duplicate(true), rules, main.size() == strokes.size(), hits)
	for point: Vector2i in graph:
		if graph[point].size() >= 3:
			result.junctions.append(point)
	# Only a single dangling original stroke may be ignored, and only if
	# removing it exposes a named, supported closed weapon.
	if not result.ambiguous and result.form == Form.FALLBACK_HAMMER and result.rings == 1 and result.crossings == 0:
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
	_record_ink(result, main)
	return result


static func _record_ink(result: MatchResult, lines: Array[BoardStroke]) -> void:
	for line in lines:
		result.usable_strokes.append(line.id)
		result.thickness = maxi(result.thickness, line.thickness)


## The caller has already checked bounds and overlaps. Only an unambiguous,
## configured whole-picture match can exempt a join from endpoint connectivity.
static func matches_composite(lines: Array[BoardStroke], rules: BoardRules) -> bool:
	var input := Sketch.new()
	input.read_parts(lines)
	var hits: Dictionary[StringName, Dictionary] = {}
	_index.collect(input, rules, hits)
	return _select(hits, rules, MatchResult.new()) != null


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
		component.sort_custom(BoardStroke.by_age)
		# Only disconnected drawings need a comparison by simplified edge count.
		if component.size() == strokes.size():
			return component
		var graph: Dictionary[Vector2i, Array] = _graph(component)
		_simplify(graph)
		var edges: int = 0
		for neighbors: Array in graph.values():
			edges += neighbors.size()
		@warning_ignore("integer_division")
		edges /= 2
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


static func _identify(graph: Dictionary[Vector2i, Array], rules: BoardRules, whole := false,
		hits: Dictionary[StringName, Dictionary] = {}) -> MatchResult:
	_simplify(graph)
	var result: MatchResult = MatchResult.new()
	result.vertices = graph.size()
	if graph.is_empty():
		return result
	var input := Sketch.new()
	input.graph = graph
	input.whole = whole
	var segments: Array[BoardStroke] = []
	for a: Vector2i in graph:
		if graph[a].size() == 2:
			result.turns += 1
		elif graph[a].size() == 1:
			input.ends.append(a)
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
	input.crossings = result.crossings
	input.rings = result.rings
	if result.edges == 1:
		result.line_length = Vector2(segments[0].b - segments[0].a).length()
		input.line_length = result.line_length
	elif result.rings == 1:
		input.loop = _ordered_cycle(graph)
		if not input.loop.is_empty():
			_identify_cycle(input.loop, result)
			input.min_angle_deg = result.min_angle_deg
	_index.collect(input, rules, hits)
	_apply_rules(result, rules, hits)
	return result


static func _select(hits: Dictionary[StringName, Dictionary], rules: BoardRules, facts: MatchResult) -> WorkshopPatternRule:
	if hits.is_empty():
		return null
	var best: WorkshopPatternRule
	for rule in rules.patterns:
		if not hits.has(rule.geometry_rule_id):
			continue
		if best == null or rule.priority > best.priority:
			best = rule
			facts.ambiguous = false
		elif rule.priority == best.priority and (rule.id != best.id or rule.form != best.form):
			facts.ambiguous = true
	return null if facts.ambiguous else best


static func _apply_rules(facts: MatchResult, rules: BoardRules, hits: Dictionary[StringName, Dictionary]) -> void:
	var best := _select(hits, rules, facts)
	if best == null:
		facts.shape_id = WorkshopForms.PROFILES[Form.keys()[facts.form]].shape_id
		return
	var data := hits[best.geometry_rule_id]
	facts.shape = Shape[data.name]
	if data.has("grip"):
		facts.sketch = data
	facts.form = best.form as Form
	facts.rule_id = best.id
	facts.shape_id = best.shape_id
	facts.variant_id = best.variant_id
	facts.blueprint_id = best.blueprint_id


static func geometry_ids() -> Array[StringName]:
	return _index.ids.duplicate()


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
