class_name WorkshopDraft
extends RefCounted

var base_revision: int:
	get:
		return _base_revision
var edit_serial: int:
	get:
		return _edit_serial

var _base_revision: int
var _edit_serial: int
var _rules: BoardRules
var _original: Array[BoardStroke]
var _lines: Array[BoardStroke]
var _undo: Array[Array] = []
var _next_temp_id: int = -1


func _init(rules: BoardRules, lines: Array[BoardStroke], revision: int) -> void:
	_rules = rules.copy()
	_original = BoardStroke.copies(lines)
	_lines = BoardStroke.copies(lines)
	_base_revision = revision


func rules() -> BoardRules:
	return _rules.copy()


func strokes() -> Array[BoardStroke]:
	return BoardStroke.copies(_lines)


func fork_for_preview() -> WorkshopDraft:
	var result: WorkshopDraft = WorkshopDraft.new(_rules, _original, _base_revision)
	result._lines = strokes()
	result._next_temp_id = _next_temp_id
	return result


func can_undo() -> bool:
	return not _undo.is_empty()


func undo() -> bool:
	if not can_undo():
		return false
	_lines.assign(_undo.pop_back())
	_edit_serial += 1
	return true


func append_line(a: Vector2i, b: Vector2i) -> String:
	var line: BoardStroke = BoardStroke.new(_next_temp_id, a, b)
	var error: String = line_error(line)
	if not error.is_empty():
		return error
	_remember()
	for old: BoardStroke in _original:
		if old.a == line.a and old.b == line.b:
			# Restoring an erased historical line keeps its paid cost and ID.
			for i: int in _lines.size():
				if _lines[i].id < 0 or _lines[i].id > old.id:
					_lines.insert(i, old.copy())
					return ""
			_lines.append(old.copy())
			return ""
	_lines.append(line)
	_next_temp_id -= 1
	return ""


func line_error(line: BoardStroke) -> String:
	if not _rules.contains(line.a) or not _rules.contains(line.b):
		return "端点必须落在画框内。"
	if line.a == line.b:
		return "请选择两个不同的格点。"
	if _lines.size() >= _rules.stroke_limit:
		return "已到结构笔画上限。"
	for old: BoardStroke in _lines:
		if BoardStroke.overlap(line, old):
			return "这笔与已有线段完全或部分重叠。"
	return ""


func erase(stroke_id: int) -> bool:
	for i: int in _lines.size():
		if _lines[i].id == stroke_id:
			_remember()
			_lines.remove_at(i)
			return true
	return false


func thicken(stroke_id: int) -> String:
	for line: BoardStroke in _lines:
		if line.id != stroke_id:
			continue
		if line.thickness >= _rules.thick_limit:
			return "这笔已经加粗至上限。"
		_remember()
		line.thickness += 1
		return ""
	return "请先点选要加粗的笔画。"


func _remember() -> void:
	_undo.append(BoardStroke.copies(_lines))
	_edit_serial += 1
