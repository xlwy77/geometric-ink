extends RefCounted

## Convert between authoring strokes, indexed templates and real gameplay ink.
## No normalization of the original strokes, pricing or extra profile fields.
const KINDS := ["line", "circle", "arc"]


static func strokes_of(template: Dictionary) -> Array:
	var result := []
	for edge: Dictionary in template.edges:
		var points := [template.points[edge.from], template.points[edge.to]]
		if edge.kind == "arc":
			points.insert(1, template.points[edge.via])
		result.append({"kind": "line" if edge.kind == "segment" else edge.kind, "points": points})
	return result.duplicate(true)


static func template_of(strokes: Array, side: int) -> Dictionary:
	var points := []
	var edges := []
	for stroke: Dictionary in strokes:
		for pair: Array in stroke.points:
			if not points.has(pair):
				points.append(pair)
		var edge := {"kind": "segment" if stroke.kind == "line" else stroke.kind,
			"from": points.find(stroke.points.front()), "to": points.find(stroke.points.back())}
		if stroke.kind == "arc":
			edge.via = points.find(stroke.points[1])
		edges.append(edge)
	return {"grid_size": side, "points": points, "edges": edges}


static func decode(strokes: Variant, board: BoardRules, at: ConfigCheck) -> Array[BoardStroke]:
	var lines: Array[BoardStroke] = []
	var before := at.errors.size()
	var raw := at.list(strokes, 1, board.stroke_limit)
	for i in raw.size():
		var item := at.item(i)
		var stroke := item.object(raw[i])
		item.keys(stroke, ["kind", "points"])
		var kind := KINDS.find(item.child("kind").text(stroke.get("kind"), KINDS))
		var count := 3 if kind == BoardStroke.Kind.ARC else 2
		var points := item.child("points")
		var pairs := points.list(stroke.get("points"), count, count)
		if pairs.size() != count or kind < 0:
			continue
		var p: Array[Vector2i] = []
		for j in pairs.size():
			p.append(WorkshopConfigLoader._pair(points.item(j), pairs[j], 0, BoardRules.MAX_AXIS - 1))
		var line := BoardStroke.new(i + 1, p.front(), p.back(), 0, 0, kind as BoardStroke.Kind, p[1])
		if not line.fits(board.grid_size):
			item.error("", "笔画退化或超出画板范围")
			continue
		for prior in lines:
			if BoardStroke.overlap(prior, line):
				item.error("", "与第 %d 笔重叠" % prior.id)
		lines.append(line)
	if at.errors.size() > before:
		lines.clear()
	return lines


## The design library uses 13×13. Translate a copy without rounding, scaling,
## dropping strokes or modifying the original when the outline cannot fit.
static func centered_copy(strokes: Array, board: BoardRules, errors: Array[String]) -> Array:
	var authoring := BoardRules.new()
	authoring.stroke_limit = board.stroke_limit
	authoring.grid_size = Vector2i(13, 13)
	var lines := decode(strokes, authoring, ConfigCheck.new("原稿", errors))
	if lines.is_empty():
		return []
	var box := lines[0].bounds()
	for line in lines:
		box = box.merge(line.bounds())
	var shift := Vector2i((Vector2(board.grid_size - Vector2i.ONE) * 0.5 - box.get_center()).round())
	var translated := strokes.duplicate(true)
	for stroke: Dictionary in translated:
		for p: Array in stroke.points:
			p[0] += shift.x
			p[1] += shift.y
	if decode(translated, board, ConfigCheck.new("原稿", errors)).is_empty():
		return []
	return translated
