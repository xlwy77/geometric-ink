extends SceneTree

const Recognizer = preload("res://scripts/progression/workshop/grid_pattern_recognizer.gd")
const Index = Recognizer.GeometryIndex
const Geometry = Recognizer.Sketch
const EXTRA_RULES := 256
var checks := 0
var failures := 0
var visits := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var board := ContentCatalog.current().workshop_slice().board
	var original := Recognizer._index
	Recognizer._index = Index.new()
	_large_table(board)
	_conflicts(board.copy())
	Recognizer._index = original
	print("INK PATTERN INDEX %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _fixture(input: Geometry, rules: BoardRules) -> Dictionary:
	visits += 1
	return {"name": "LINE"} if input.line_length < rules.long_stick_length else {}


func _large_table(board: BoardRules) -> void:
	var rows: Array = DataLoader.read_json("res://data/weapons/patterns/slice.json", [])
	var base := rows.size()
	var line: Dictionary = rows.filter(func(r: Dictionary): return r.id == "pattern.line")[0]
	for i in EXTRA_RULES:
		var row: Dictionary = line.duplicate(true)
		row.id = "pattern.fixture_%d" % i
		row.geometry_rule_id = "geometry.fixture_%d" % i
		row.priority = 200 + i
		Recognizer._index.network(2, 0, 0, row.geometry_rule_id, _fixture)
		rows.append(row)
	var rules := board.copy()
	rules.patterns.clear()
	var errors: Array[String] = []
	WorkshopPatternLoader.parse(rows, ConfigCheck.new("fixtures", errors), ConfigLinks.new(), rules)
	_check(errors.is_empty() and rules.patterns.size() == base + EXTRA_RULES, "load over 256 rules: %s" % str(errors))
	_check(Recognizer.geometry_ids().count(&"geometry.fish") == 1, "two fish topologies share one geometry id")
	visits = 0
	for rule in board.patterns:
		if rule.form == Recognizer.Form.FISH:
			var fish := Recognizer.recognize(rule.example(board.grid_size), rules)
			_check(fish.form == Recognizer.Form.FISH and visits == 0, "a fish never runs any of the 256 extra line tests")
	var stroke: Array[BoardStroke] = [BoardStroke.new(7, Vector2i.ZERO, Vector2i(2, 0))]
	var winner := Recognizer.recognize(stroke, rules)
	_check(visits == EXTRA_RULES and winner.rule_id == StringName(rows[-1].id), "all eligible rules compete by priority")
	rules.patterns.reverse()
	_check(Recognizer.recognize(stroke, rules).rule_id == winner.rule_id, "binding order cannot change the winner")


func _conflicts(rules: BoardRules) -> void:
	var eye: WorkshopPatternRule
	for rule in rules.patterns:
		if rule.form == Recognizer.Form.EYE:
			eye = rule
	var lines := eye.example(rules.grid_size)
	var alt := eye.duplicate_deep() as WorkshopPatternRule
	alt.id = &"pattern.second_eye"
	alt.geometry_rule_id = &"geometry.second_eye"
	Recognizer._index.parts(4, 1, 0, alt.geometry_rule_id, func(input: Geometry, _rules: BoardRules) -> Dictionary:
		return Geometry.pose("EYE", input.circles[0].a, input.circles[0].b))
	rules.patterns.append(alt)
	var tied := Recognizer.recognize(lines, rules)
	_check(tied.ambiguous and tied.form == Recognizer.Form.FALLBACK_HAMMER and tied.rule_id.is_empty()
		and tied.sketch.is_empty(), "ties cannot leak either pose to combat")
	_check(not Recognizer.matches_composite(lines, rules), "ambiguous parts cannot bypass fusion connectivity")
	alt.priority += 1
	var chosen := Recognizer.recognize(lines, rules)
	_check(chosen.rule_id == alt.id and chosen.sketch.grip == Vector2(lines[-1].a)
		and Recognizer.matches_composite(lines, rules), "a higher priority selects both the pose and the rule")
