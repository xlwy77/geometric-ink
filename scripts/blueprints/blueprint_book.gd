extends RefCounted
## One book per formal run. Only stable discoveries survive the run. Templates,
## prices and combat values always come from the currently installed rules.

signal discovered(id: StringName)
signal save_failed(message: String)

const PROFILE := "user://blueprints.json"
const STARTER := &"blueprint.line"
const House = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")

var issue := ""
var rules: Dictionary[StringName, WorkshopPatternRule] = {}
var templates: Dictionary[StringName, WorkshopPatternRule] = {}
var _stored: Dictionary[StringName, bool] = {}
var _pending: Dictionary[StringName, bool] = {}
var _path: String


func _init(board: BoardRules, path := PROFILE) -> void:
	_path = path
	for pattern in board.patterns:
		# The longer staff is a size bracket. Both lengths use one discovery.
		if not pattern.blueprint_id.is_empty():
			rules.get_or_add(pattern.blueprint_id, pattern)
			templates[pattern.id] = pattern
	_read()


func knows(id: StringName) -> bool:
	return (rules.has(id) or id == House.BLUEPRINT) and (id == STARTER or _stored.has(id))


func entries() -> Array[StringName]:
	var result: Array[StringName] = []
	for id in rules:
		if knows(id):
			result.append(id)
	if knows(House.BLUEPRINT):
		result.append(House.BLUEPRINT)
	return result


func record(id: StringName) -> void:
	if (not rules.has(id) and id != House.BLUEPRINT) or knows(id) or _pending.has(id):
		return
	_pending[id] = true
	retry()


func retry() -> bool:
	# Keep discoveries made in another run. Never overwrite an unreadable file.
	if not _read():
		save_failed.emit(issue)
		return false
	if _pending.is_empty():
		return true
	var merged := _stored.duplicate()
	merged.merge(_pending)
	var ids := merged.keys()
	ids.sort()
	var payload := JSON.stringify({"version": 1, "discovered": ids})
	var staging := _path + ".tmp"
	var file := FileAccess.open(staging, FileAccess.WRITE)
	if file != null:
		file.store_string(payload)
		file.close()
	if file == null or FileAccess.get_file_as_string(staging) != payload \
			or DirAccess.rename_absolute(staging, _path) != OK:
		issue = "图纸保存失败。检查存档目录后可重试。"
		save_failed.emit(issue)
		return false
	var saved := _pending.keys()
	_pending.clear()
	_stored = merged
	for id in saved:
		discovered.emit(id)
	return true


func _read() -> bool:
	issue = ""
	if not FileAccess.file_exists(_path):
		return true
	var file := FileAccess.open(_path, FileAccess.READ)
	var parser := JSON.new()
	if file == null or parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary \
			or typeof(parser.data.get("version")) not in [TYPE_INT, TYPE_FLOAT] \
			or parser.data.get("version") != 1 or not parser.data.get("discovered") is Array:
		issue = "无法读取图纸存档。已保留原文件，修复后可重试。"
		return false
	for id: Variant in parser.data.discovered:
		if not id is String or id.is_empty():
			issue = "图纸存档中有无效条目。已保留原文件。"
			return false
	for id: String in parser.data.discovered:
		_stored[StringName(id)] = true
	return true
