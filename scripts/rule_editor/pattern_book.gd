extends RefCounted

const Examples = preload("pattern_examples.gd")
const Files = preload("pattern_files.gd")
const Form = WorkshopForms.Form
const Recognizer = preload("res://scripts/progression/workshop/grid_pattern_recognizer.gd")

var rows: Array = []
var negatives: Dictionary = {}
var slice: WorkshopSliceConfig
var files := Files.new()


func open(project := "res://") -> Array[String]:
	var errors: Array[String] = []
	files.read(project, errors)
	if not errors.is_empty():
		return errors
	var catalog := ContentCatalog.load_directory(project.path_join("data"), errors)
	if catalog == null:
		return errors
	slice = catalog.workshop_slice()
	rows = Files.parse(files.patterns)
	var data: Variant = Files.parse(files.negatives)
	if data is Dictionary:
		negatives = data
	else:
		errors.append("反例文件不是有效的 JSON 对象，未载入。")
	return errors


## The preview uses the draft binding, even before the example satisfies it.
## Keep the rules returned by the content catalog intact.
func inspect(index: int, row: Dictionary, strokes: Array) -> Dictionary:
	var errors: Array[String] = []
	var lines := Examples.decode(strokes, slice.board, ConfigCheck.new("画板", errors))
	if lines.is_empty():
		return {"errors": errors}
	var board := slice.board.duplicate() as BoardRules
	board.patterns = slice.board.patterns.duplicate()
	var rule := WorkshopPatternRule.new()
	rule.id = row.id if not row.id.is_empty() else "pattern.draft"
	rule.shape_id = row.shape_id
	rule.variant_id = row.get("variant_id", "")
	rule.form = WorkshopForms.named_form(rule.shape_id, rule.variant_id)
	rule.geometry_rule_id = row.geometry_rule_id
	rule.priority = row.priority
	if index < 0:
		board.patterns.append(rule)
	else:
		board.patterns[index] = rule
	var facts := Recognizer.recognize(lines, board)
	var candidates := PackedStringArray()
	var single := board.duplicate() as BoardRules
	single.patterns = []
	for entry in board.patterns:
		single.patterns.assign([entry])
		if Recognizer.recognize(lines, single).rule_id == entry.id:
			candidates.append("%s  ·  %d" % [entry.id, entry.priority])
	return {"facts": facts, "candidates": candidates, "errors": errors}


func validate(index: int, row: Dictionary, negative: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if index < -1 or index >= rows.size() or (index >= 0 and rows[index].id != row.get("id")):
		errors.append("原有规则的 ID 不能更改，请新建规则。")
		return errors
	var next := rows.duplicate()
	if index < 0:
		next.append(row)
	else:
		next[index] = row
	var examples := negatives.duplicate()
	examples[row.get("id", "")] = negative
	var board := slice.board.duplicate() as BoardRules
	board.patterns = []
	var check := ConfigCheck.new("规则", errors)
	var links := ConfigLinks.new()
	WorkshopPatternLoader.parse(next, check, links, board)
	links.validate()
	if not errors.is_empty():
		return errors
	# The loader validates each isolated geometry. The whole table must also
	# resolve the example unambiguously after competition and board placement.
	for rule in board.patterns:
		if rule.blueprint_id != &"":
			ConfigLinks.new().declare(&"blueprint", rule.blueprint_id, check.child(str(rule.id)))
		var lines := rule.example(board.grid_size)
		var facts := Recognizer.recognize(lines, board)
		if facts.ambiguous:
			errors.append("%s 的正例发生同优先级冲突。" % rule.id)
		elif facts.rule_id != rule.id or facts.form != rule.form or facts.usable_strokes.size() != lines.size():
			var result: String = str(facts.rule_id) if not facts.rule_id.is_empty() else Form.keys()[facts.form]
			errors.append("%s 的正例在正式画板命中 %s。" % [rule.id, result])
		var at := check.child(str(rule.id) + " 反例")
		var sample := at.object(examples.get(str(rule.id)))
		at.keys(sample, ["expect", "strokes"])
		var expected := at.child("expect").text(sample.get("expect"), WorkshopForms.PROFILES.keys())
		var other := Examples.decode(sample.get("strokes"), board, at.child("strokes"))
		if other.is_empty():
			continue
		var actual := Recognizer.recognize(other, board)
		if actual.ambiguous or actual.form == rule.form or Form.keys()[actual.form] != expected:
			at.error("", "应为另一种形态 %s，实际为 %s%s" % [
				expected, Form.keys()[actual.form], "（优先级冲突）" if actual.ambiguous else ""])
	var starter: Array[BoardStroke] = [BoardStroke.new(1, slice.starter_from, slice.starter_to)]
	if Recognizer.recognize(starter, board).form != Form.STICK:
		errors.append("新规则改变了开局长棍的识别。")
	return errors


func publish(index: int, row: Dictionary, negative: Dictionary) -> Array[String]:
	var errors := validate(index, row, negative)
	if not errors.is_empty():
		return errors
	var next := rows.duplicate()
	if index < 0:
		next.append(row)
	else:
		next[index] = row
	var examples := negatives.duplicate()
	examples[row.id] = negative
	files.replace(index, next, examples, errors)
	if errors.is_empty():
		return open(files.project)
	return errors
