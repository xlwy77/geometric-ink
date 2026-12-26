extends SceneTree

const Join = preload("res://scripts/progression/workshop/workshop_join.gd")
const Form = GridPatternRecognizer.Form

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var rules := ContentCatalog.current().workshop_slice().board
	_verify_transform()
	_verify_contact(rules)
	_verify_options(rules)
	print("INK WORKSHOP JOIN %s (%d assertions)" % ["PASS" if _failures == 0 else "FAILED", _checks])
	quit(0 if _failures == 0 else 1)


func _verify_transform() -> void:
	var original: Array[BoardStroke] = [BoardStroke.new(7, Vector2i(1, 2), Vector2i(3, 4), 1130, 2)]
	var turned := Join.transform(original, Vector2i(6, 0), 1)
	var line := turned[0]
	_check(line.a == Vector2i(2, 3) and line.b == Vector2i(4, 1),
			"quarter turns are clockwise and endpoints stay sorted")
	_check(line.id == 7 and line.paid_black_ink == 1130 and line.thickness == 2,
			"rotation preserves ink, thickness and ID")
	var restored := Join.transform(turned, Vector2i(0, 6), -1)[0]
	_check(restored.a == original[0].a and restored.b == original[0].b,
			"opposite turn and inverse translation give the original endpoints")
	Join.transform(original, Vector2i.ZERO, 4)[0].thickness = 0
	_check(original[0].thickness == 2 and original[0].a == Vector2i(1, 2),
			"even unchanged previews isolate the line objects")


func _verify_contact(rules: BoardRules) -> void:
	var a: Array[BoardStroke] = [BoardStroke.new(1, Vector2i(1, 2), Vector2i(5, 2))]
	var b: Array[BoardStroke] = [BoardStroke.new(2, Vector2i(3, 1), Vector2i(3, 4))]
	_check(not Join.error(a, b, rules).is_empty(), "crossing interiors do not connect")
	b[0].a = Vector2i(3, 2)
	_check(Join.error(a, b, rules).is_empty(), "an endpoint may join a segment interior")
	b.append(BoardStroke.new(3, Vector2i(6, 1), Vector2i(7, 2)))
	_check(not Join.error(a, b, rules).is_empty(), "stray ink must not be swallowed by the resulting weapon")
	b[1] = BoardStroke.new(3, Vector2i(3, 4), Vector2i(8, 6))
	_check(Join.error(a, b, rules).is_empty(), "a connected chain reaching the edge is legal")
	b[1].b.x += 1
	_check(not Join.error(a, b, rules).is_empty(), "the board edge applies to every endpoint")
	b = [BoardStroke.new(4, Vector2i(4, 2), Vector2i(6, 2))]
	_check(not Join.error(a, b, rules).is_empty(), "a shared subsegment is still an overlap")
	b[0].a.x = 5
	_check(Join.error(a, b, rules).is_empty(), "collinear extensions sharing just one endpoint fit")
	_check(not Join.error(a, a, rules).is_empty(), "identical lines may not be stacked")
	_check(not Join.error(a, [], rules).is_empty() and Join.suggestions(a, [], rules).is_empty(),
			"empty drawings cannot take part")
	var restricted := rules.copy()
	restricted.stroke_limit = 1
	_check(not Join.error(a, b, restricted).is_empty() and Join.suggestions(a, b, restricted).is_empty(),
			"the configured stroke cap also limits recommendations")


func _verify_options(rules: BoardRules) -> void:
	var stick: Array[BoardStroke] = [BoardStroke.new(1, Vector2i(3, 2), Vector2i(5, 2))]
	var spare: Array[BoardStroke] = [BoardStroke.new(2, Vector2i(6, 5), Vector2i(8, 5))]
	var forms := _results(stick, spare, rules)
	_check(forms.size() == 3 and Form.BEND in forms and Form.LONG_STICK in forms and Form.FALLBACK_WHIP in forms,
			"two parallel sticks suggest an extension, an elbow and a T without filling the list with mirrors")
	_check(forms.back() == Form.FALLBACK_WHIP, "named results come before fallback")
	var elbow: Array[BoardStroke] = [
		BoardStroke.new(3, Vector2i(2, 4), Vector2i(3, 2)),
		BoardStroke.new(4, Vector2i(3, 2), Vector2i(4, 4)),
	]
	_check(_results(elbow, spare, rules)[0] == Form.WIDE_TRIANGLE,
			"adding a fitting base offers the closed triangle first")
	var head: Array[BoardStroke] = [
		BoardStroke.new(5, Vector2i(1, 1), Vector2i(3, 1)),
		BoardStroke.new(6, Vector2i(3, 1), Vector2i(3, 2)),
		BoardStroke.new(7, Vector2i(3, 2), Vector2i(1, 2)),
		BoardStroke.new(8, Vector2i(1, 2), Vector2i(1, 1)),
	]
	var joins := _results(head, spare, rules)
	_check(joins[0] == Form.HAMMER, "rotating the handle onto the midpoint offers a hammer")
	_check(Form.BANNER in joins, "a corner-mounted banner remains available after the centered hammer")
	_check(_results(stick, head, rules)[0] == Form.HAMMER, "rotating the head also offers a hammer")
	spare = [BoardStroke.new(2, Vector2i(5, 2), Vector2i(7, 2))]
	_check(Form.LONG_STICK not in _results(stick, spare, rules), "the in-place extension already has its own preview")
	var full: Array[BoardStroke] = [BoardStroke.new(1, Vector2i(0, 0), Vector2i(8, 0))]
	_check(Join.suggestions(full, full, rules).is_empty(), "a full-width second piece cannot fit a legal join")


func _results(a: Array[BoardStroke], b: Array[BoardStroke], rules: BoardRules) -> Array[int]:
	var choices := Join.suggestions(a, b, rules)
	var forms: Array[int] = []
	var legal := true
	for choice in choices:
		var moved := Join.transform(b, choice.offset, choice.turns)
		legal = legal and Join.error(a, moved, rules).is_empty()
		forms.append(GridPatternRecognizer.recognize(a + moved, rules).form)
	_check(legal and not forms.is_empty() and forms.size() <= 6, "all suggestions are legal and bounded in count")
	return forms


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
