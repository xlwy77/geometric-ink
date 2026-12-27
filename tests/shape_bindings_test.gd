extends SceneTree

const ShapeStore = preload("res://scripts/shape_library/shape_store.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var slice := ContentCatalog.current().workshop_slice()
	var form_for_rule := {}
	for rule: WorkshopPatternRule in slice.board.patterns:
		form_for_rule[rule.id] = rule.form
	var store := ShapeStore.new()
	var records := store.load_all()
	_check(store.last_error.is_empty(), store.last_error)
	for shape: Dictionary in records:
		if not shape.has("binding"):
			continue
		var binding: Dictionary = shape.binding
		var form: int = GridPatternRecognizer.Form.get(binding.form, GridPatternRecognizer.Form.EMPTY)
		if binding.has("recipe_id"):
			var recipe := ContentCatalog.current().fusion(binding.recipe_id)
			_check(recipe != null and recipe.result_id == &"construct.inkhouse"
					and form == GridPatternRecognizer.Form.INKHOUSE and not binding.has("pattern_id"),
					"the house is a recipe reference, never a direct shape rule")
			continue
		_check(slice.profiles.has(form), "%s: unknown combat form %s" % [shape.id, binding.form])
		if form >= GridPatternRecognizer.Form.STAR:
			var lines: Array[BoardStroke] = []
			for stroke: Dictionary in shape.strokes:
				var points: Array[Vector2i] = []
				for p: Array in stroke.points:
					points.append(Vector2i(p[0], p[1]))
				var kind := ["line", "circle", "arc"].find(stroke.kind)
				lines.append(BoardStroke.new(lines.size() + 1, points[0], points[-1], 0, 0, kind as BoardStroke.Kind, points[1]))
			var board := slice.board.copy()
			board.grid_size = Vector2i(13, 13)
			var actual := GridPatternRecognizer.recognize(lines, board)
			_check(actual.form == form and actual.rule_id == binding.pattern_id, "%s: active geometry matches reference" % shape.name)
		if binding.has("pattern_id"):
			_check(form_for_rule.get(StringName(binding.pattern_id), -1) == form,
				"%s: rule %s does not produce %s" % [shape.id, binding.pattern_id, binding.form])
	print("INK SHAPE BINDINGS %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
