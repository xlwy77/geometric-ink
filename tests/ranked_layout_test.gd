extends SceneTree

const Ranked = preload("res://scripts/progression/workshop/patterns/ranked.gd")
const Form = WorkshopForms.Form
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ContentBootstrap.start(self):
		return
	var config := ContentCatalog.current().workshop_slice()
	_twin(config)
	# Change gaps independently, then rotate, reflect and reverse stroke order.
	var xs := [0, 1, 2, 4, 6]
	var ys := [0, 2, 3, 5, 6]
	for name: String in Ranked.LAYOUTS:
		for swap in [false, true]:
			for scale in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				var lines: Array[BoardStroke] = []
				for row in Ranked.LAYOUTS[name]:
					var a := Vector2i(xs[row[0]], ys[row[1]]) - Vector2i(3, 3)
					var b := Vector2i(xs[row[2]], ys[row[3]]) - Vector2i(3, 3)
					if swap:
						a = Vector2i(a.y, a.x)
						b = Vector2i(b.y, b.x)
					lines.append(BoardStroke.new(lines.size() + 1, b * scale + Vector2i(3, 3), a * scale + Vector2i(3, 3)))
				lines.reverse()
				var hit := GridPatternRecognizer.recognize(lines, config.board)
				_check(hit.form == Form[name], "%s unequal intervals, swap %s, scale %s" % [name, swap, scale])
	print("INK RANKED LAYOUT %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _twin(config: WorkshopSliceConfig) -> void:
	# Six strokes cross through the center. Seven turn at one diagonal,
	# eight at both. Nine independently subdivide one outside edge.
	var drawings := [
		[[0,1,1,0],[1,0,3,2],[3,2,4,1],[4,1,3,0],[3,0,1,2],[1,2,0,1]],
		[[0,1,1,0],[1,0,4,3],[4,3,6,1],[6,1,4,0],[4,0,2,1],[2,1,1,3],[1,3,0,1]],
		[[0,1,1,0],[1,0,2,1],[2,1,1,2],[1,2,0,1],[2,1,4,0],[4,0,6,1],[6,1,4,2],[4,2,2,1]],
		[[0,2,1,1],[1,1,2,0],[2,0,3,2],[3,2,2,4],[2,4,0,2],[3,2,5,0],[5,0,6,2],[6,2,5,4],[5,4,3,2]],
	]
	for drawing in drawings:
		var lines: Array[BoardStroke] = []
		for row in drawing:
			lines.append(BoardStroke.new(lines.size() + 1, Vector2i(row[0], row[1]), Vector2i(row[2], row[3])))
		var hit := GridPatternRecognizer.recognize(lines, config.board)
		_check(hit.form == Form.TWIN and hit.usable_strokes.size() == lines.size()
			and hit.blueprint_id == &"blueprint.twin", "twin keeps all %d paid strokes" % lines.size())
		var attack := WorkshopAttack.resolve(config, hit, lines)
		_check(attack != null and attack.form == Form.TWIN, "twin equips from %d strokes" % lines.size())
		if lines.size() == 8:
			# Still two loops with seven vertices. One corner no longer lines up.
			lines[4] = BoardStroke.new(5, Vector2i(2, 1), Vector2i(3, 0))
			lines[5] = BoardStroke.new(6, Vector2i(3, 0), Vector2i(6, 1))
			_check(GridPatternRecognizer.recognize(lines, config.board).form != Form.TWIN,
				"two cycles alone cannot award twin")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
