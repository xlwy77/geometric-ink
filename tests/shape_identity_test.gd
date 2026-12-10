extends SceneTree

const Identity = preload("res://scripts/shape_library/shape_identity.gd")

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_check(Identity.key([]).is_empty(), "an empty board has no identity")
	_test_closed_outline()
	_test_split_strokes()
	_test_mixed_drawing()
	_test_circles()
	_test_arcs()
	print("INK SHAPE IDENTITY %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _test_closed_outline() -> void:
	var triangle := [
		_line([1, 1], [3, 1]), _line([3, 1], [1, 2]), _line([1, 2], [1, 1])
	]
	var original: Array = triangle.duplicate(true)
	var other_corner := [triangle[2], triangle[0], triangle[1]]
	_same(triangle, other_corner, "starting on a different triangle corner")
	var translated := [
		_line([2, 5], [2, 4]), _line([2, 5], [4, 4]), _line([4, 4], [2, 4])
	]
	_same(triangle, translated, "shifted grid position, unordered and reversed edges")
	var doubled := [_line([7, 7], [3, 7]), _line([3, 9], [7, 7]), _line([3, 7], [3, 9])]
	_same(triangle, doubled, "uniform double scale about a different origin")
	var stretched := [_line([7, 7], [3, 7]), _line([3, 8], [7, 7]), _line([3, 7], [3, 8])]
	_different(triangle, stretched, "changing only horizontal extent changes triangle angles")
	_check(triangle == original, "comparison preserves the author's stroke order and coordinates")


func _test_mixed_drawing() -> void:
	# All parts grow by 3/2, including both the radius and the distance between components.
	var small := [
		_circle([4, 4], [6, 4]), _line([4, 6], [4, 8]), _arc([2, 10], [4, 8], [6, 10])
	]
	var larger := [
		_arc([8, 12], [5, 9], [2, 12]), _line([5, 9], [5, 6]), _circle([5, 3], [5, 0])
	]
	_same(small, larger, "fractional scale and translation of line, circle and arc together")
	var separated: Array = larger.duplicate(true)
	separated[2] = _circle([6, 3], [6, 0])
	_different(small, separated, "moving only the circular head changes the drawing")
	var longer_grip: Array = larger.duplicate(true)
	longer_grip[1] = _line([5, 10], [5, 6])
	_different(small, longer_grip, "changing one component's length changes the drawing")


func _test_split_strokes() -> void:
	var staff := [_line([1, 1], [9, 9]), _line([5, 5], [6, 3])]
	var split := [_line([9, 9], [5, 5]), staff[1], _line([1, 1], [5, 5])]
	_same(staff, split, "splitting a diagonal at the branch junction preserves the outline")
	var overlapped := [_line([1, 1], [7, 7]), _line([5, 5], [9, 9]), staff[1]]
	_same(staff, overlapped, "partially retracing the same diagonal preserves its coverage")
	var gap := [_line([1, 1], [4, 4]), _line([5, 5], [9, 9]), staff[1]]
	_different(staff, gap, "separated collinear segments keep the gap")


func _test_circles() -> void:
	_same([_circle([6, 6], [9, 10])], [_circle([6, 6], [6, 1])],
			"choosing a different equal-radius circumference point")
	_same([_circle([6, 6], [8, 8])], [_circle([3, 3], [4, 3])],
			"a lone circle remains a circle for irrational as well as rational scale ratios")
	var rings := [_circle([3, 3], [4, 3]), _circle([3, 3], [5, 3])]
	var shifted_rings := [_circle([7, 6], [7, 10]), _circle([7, 6], [5, 6])]
	_same(rings, shifted_rings, "concentric ring group survives scaling and reordered sampling")
	shifted_rings[0] = _circle([7, 6], [7, 11])
	_different(rings, shifted_rings, "concentric ring radius ratio matters")
	var detached := [_circle([3, 3], [4, 3]), _line([7, 8], [9, 8])]
	var moved := [_line([8, 8], [10, 8]), detached[0]]
	_different(detached, moved, "disconnected components retain their spacing")


func _test_arcs() -> void:
	# All samples below lie on the radius-five circle centred at (6,6).
	var upper := [_arc([1, 6], [3, 2], [11, 6])]
	_same(upper, [_arc([11, 6], [6, 1], [1, 6])],
			"reversed arc and a different through-point on the same semicircle")
	_different(upper, [_arc([1, 6], [6, 11], [11, 6])], "opposite semicircles differ")
	var short_arc := [_arc([11, 6], [9, 2], [6, 1])]
	var long_arc := [_arc([11, 6], [1, 6], [6, 1])]
	_different(short_arc, long_arc, "short and long sweeps between identical endpoints differ")
	_different(short_arc, [_arc([11, 6], [10, 2], [6, 1])],
			"identical endpoints and side can still trace a different supporting circle")
	var rational_center := [_arc([2, 2], [4, 2], [4, 3])]
	_same(rational_center, [_arc([8, 6], [8, 4], [4, 4])],
			"an arc with a half-grid centre scales like an integer-centre arc")


func _line(a: Array, b: Array) -> Dictionary:
	return {"kind": "line", "points": [a, b]}


func _circle(center: Array, on_circle: Array) -> Dictionary:
	return {"kind": "circle", "points": [center, on_circle]}


func _arc(a: Array, through: Array, b: Array) -> Dictionary:
	return {"kind": "arc", "points": [a, through, b]}


func _same(a: Array, b: Array, label: String) -> void:
	var left := Identity.key(a)
	_check(not left.is_empty() and left == Identity.key(b), label)


func _different(a: Array, b: Array, label: String) -> void:
	var left := Identity.key(a)
	var right := Identity.key(b)
	_check(not left.is_empty() and not right.is_empty() and left != right, label)


func _check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(label)
