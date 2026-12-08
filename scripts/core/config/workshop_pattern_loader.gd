class_name WorkshopPatternLoader
extends RefCounted

const TARGETS: Dictionary[StringName, Dictionary] = {
	&"shape.line": {&"": GridPatternRecognizer.Form.STICK, &"variant.line_extended": GridPatternRecognizer.Form.LONG_STICK},
	&"shape.bend": {&"": GridPatternRecognizer.Form.BEND},
	&"shape.triangle": {&"variant.triangle_tip": GridPatternRecognizer.Form.TIP_TRIANGLE, &"variant.triangle_wide": GridPatternRecognizer.Form.WIDE_TRIANGLE},
}
const TOPOLOGIES: Dictionary[StringName, GridPatternRecognizer.Shape] = {
	&"shape.line": GridPatternRecognizer.Shape.LINE,
	&"shape.bend": GridPatternRecognizer.Shape.BEND,
	&"shape.triangle": GridPatternRecognizer.Shape.TRIANGLE,
}


static func parse(value: Variant, check: ConfigCheck, links: ConfigLinks, rules: BoardRules) -> void:
	var rows: Array = check.list(value, 1, 128)
	var seen_forms: Dictionary[int, bool] = {}
	var signatures: Dictionary[String, WorkshopPatternRule] = {}
	for i: int in rows.size():
		var at: ConfigCheck = check.item(i, rows[i])
		var row: Dictionary = at.object(rows[i])
		at.keys(row, ["schema_version", "id", "shape_id", "priority", "geometry_rule_id", "template"], ["variant_id", "blueprint_id"])
		at.child("schema_version").integer(row.get("schema_version"), 2, 2)
		var rule: WorkshopPatternRule = WorkshopPatternRule.new()
		rule.id = StringName(at.child("id").text(row.get("id")))
		links.declare(&"pattern", rule.id, at.child("id"))
		rule.shape_id = StringName(at.child("shape_id").text(row.get("shape_id"), TARGETS.keys()))
		if row.has("variant_id"):
			rule.variant_id = StringName(at.child("variant_id").text(row["variant_id"]))
		if row.has("blueprint_id"):
			rule.blueprint_id = StringName(at.child("blueprint_id").text(row["blueprint_id"]))
		var variants: Dictionary = TARGETS.get(rule.shape_id, {})
		rule.form = variants.get(rule.variant_id, GridPatternRecognizer.Form.EMPTY)
		if rule.form == GridPatternRecognizer.Form.EMPTY:
			at.error("variant_id", "shape/variant has no attack profile in the current slice")
		rule.priority = at.child("priority").integer(row.get("priority"), -2147483648)
		rule.geometry_rule_id = StringName(at.child("geometry_rule_id").text(row.get("geometry_rule_id"), GridPatternRecognizer.GEOMETRY_IDS))
		_template(row.get("template"), at.child("template"), rule, rules)
		var signature: String = "%s:%d" % [rule.geometry_rule_id, rule.priority]
		if signatures.has(signature) and signatures[signature].form != rule.form:
			at.error("priority", "same geometry and priority as %s but a different result" % signatures[signature].id)
		else:
			signatures[signature] = rule
		rules.patterns.append(rule)
		seen_forms[rule.form] = true
	for shape_id: StringName in TARGETS:
		for form: int in TARGETS[shape_id].values():
			if not seen_forms.has(form):
				check.error("", "missing pattern for %s" % GridPatternRecognizer.Form.keys()[form])


static func _template(value: Variant, check: ConfigCheck, rule: WorkshopPatternRule, board: BoardRules) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["grid_size", "points", "edges"])
	var side: int = check.child("grid_size").integer(row.get("grid_size"), 2, BoardRules.MAX_AXIS)
	rule.template_grid_size = Vector2i(side, side)
	var point_list: ConfigCheck = check.child("points")
	var points: Array = point_list.list(row.get("points"), 2, 128)
	for i: int in points.size():
		var point: Vector2i = WorkshopConfigLoader._pair(point_list.item(i), points[i], 0, side - 1)
		if point in rule.template_points:
			point_list.item(i).error("", "duplicate template point")
		rule.template_points.append(point)
	var edge_list: ConfigCheck = check.child("edges")
	var edges: Array = edge_list.list(row.get("edges"), 1, board.stroke_limit)
	if points.size() < 2:
		return
	var lines: Array[BoardStroke] = []
	var used: Dictionary[int, bool] = {}
	for i: int in edges.size():
		var at: ConfigCheck = edge_list.item(i)
		var edge: Dictionary = at.object(edges[i])
		at.keys(edge, ["kind", "from", "to"])
		at.child("kind").text(edge.get("kind"), ["segment"])
		var from: int = at.child("from").integer(edge.get("from"), 0, points.size() - 1)
		var to: int = at.child("to").integer(edge.get("to"), 0, points.size() - 1)
		var line: BoardStroke = BoardStroke.new(i + 1, rule.template_points[from], rule.template_points[to])
		if from == to:
			at.error("to", "expected a distinct endpoint")
		for existing: BoardStroke in lines:
			if BoardStroke.overlap(line, existing):
				at.error("to", "duplicate or overlapping segment")
				break
		used[from] = true
		used[to] = true
		lines.append(line)
		rule.template_edges.append(Vector2i(from, to))
	if used.size() != points.size():
		point_list.error("", "template contains unused points")
	var template_rules: BoardRules = board.copy()
	template_rules.grid_size = rule.template_grid_size
	template_rules.patterns.clear()
	var facts: GridPatternRecognizer.MatchResult = GridPatternRecognizer.recognize(lines, template_rules)
	if facts.usable_strokes.size() != lines.size() or facts.shape != TOPOLOGIES.get(rule.shape_id, GridPatternRecognizer.Shape.NONE) \
		or not GridPatternRecognizer.matches_geometry(facts, template_rules, rule.geometry_rule_id):
		check.error("", "template does not satisfy its declared topology and geometry")
