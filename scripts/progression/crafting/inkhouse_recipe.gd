extends RefCounted
## A crafted house owns its outline. Drawing these same edges by hand
## never sets the construction marker or creates a refundable payment.

const ID := &"fusion.inkhouse"
const OUTPUT := &"construct.inkhouse"
const BLUEPRINT := &"blueprint.inkhouse"
const LOCKED := "造物不可拆笔、改画或再次拼接。可拖动换栏。"
const WALL := [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0),
		Vector2i(1, 2), Vector2i(-1, 2), Vector2i(-1, 0), Vector2i(1, 0)]


static func material(lines: Array[BoardStroke], board: BoardRules) -> StringName:
	if lines.is_empty():
		return &""
	var found := GridPatternRecognizer.recognize(lines, board)
	if found.ambiguous or found.tail_id != 0 or found.usable_strokes.size() != lines.size():
		return &""
	return found.shape_id


static func validate(inputs: Array[Array], recipe: FusionRecipeConfig, board: BoardRules) -> String:
	if recipe == null or recipe.result_id != OUTPUT or recipe.ingredients.size() != 2:
		return "墨屋配方不可用。"
	if inputs.size() != 2:
		return "需要两件不同的实物。"
	var ids := {}
	var types := [material(inputs[0], board), material(inputs[1], board)]
	for i in 2:
		var ingredient := recipe.ingredients[i]
		if ingredient.count != 1 or ingredient.shape_id not in types:
			return "请分别放入完整三角和正方。"
		for line: BoardStroke in inputs[i]:
			if ids.has(line.id):
				return "同一笔材料不能重复使用。"
			ids[line.id] = true
	return ""


static func inherited(inputs: Array[Array], cap: int) -> int:
	var highest := 0
	for group in inputs:
		for line: BoardStroke in group:
			highest = maxi(highest, line.thickness)
	return mini(cap, highest >> 1)


static func outline(grid: Vector2i, thickness := 0) -> Array[BoardStroke]:
	var center := Vector2i(grid.x >> 1, grid.y >> 1)
	var lines: Array[BoardStroke] = []
	for i in WALL.size() - 1:
		lines.append(BoardStroke.new(-10001 - i, center + WALL[i], center + WALL[i + 1], 0, thickness))
	return lines


static func identify(lines: Array[BoardStroke]) -> GridPatternRecognizer.MatchResult:
	var result := GridPatternRecognizer.MatchResult.new()
	result.form = GridPatternRecognizer.Form.INKHOUSE
	result.shape_id = OUTPUT
	result.blueprint_id = BLUEPRINT
	for line in lines:
		result.usable_strokes.append(line.id)
		result.thickness = maxi(result.thickness, line.thickness)
	return result
