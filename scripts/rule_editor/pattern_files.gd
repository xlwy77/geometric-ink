extends RefCounted

const PATTERN_PATH := "data/weapons/patterns/slice.json"
const NEGATIVE_PATH := "tests/fixtures/workshop/pattern_negatives.json"
const BOARD_PATH := "data/workshop/slice.json"
var project: String
var patterns: String
var negatives: String
var _board: String


## Godot parses JSON numbers as floats. Coordinates and priorities are
## integers in both schemas. Mixed [1.0, 2.0] and [1, 2] arrays do not
## compare equal when interning a new endpoint against an existing one.
static func parse(source: String) -> Variant:
	return _integer_values(JSON.parse_string(source))


static func _integer_values(value: Variant) -> Variant:
	if value is Array:
		for i in value.size():
			value[i] = _integer_values(value[i])
	elif value is Dictionary:
		for key in value:
			value[key] = _integer_values(value[key])
	elif value is float and value == floorf(value):
		return int(value)
	return value


func read(root: String, errors: Array[String]) -> void:
	project = ProjectSettings.globalize_path(root)
	for name in [PATTERN_PATH, NEGATIVE_PATH, BOARD_PATH]:
		if not FileAccess.file_exists(project.path_join(name)):
			errors.append("无法找到 %s，请在完整开发工程中打开规则编辑器。" % name)
	if not errors.is_empty():
		return
	patterns = FileAccess.get_file_as_string(project.path_join(PATTERN_PATH))
	negatives = FileAccess.get_file_as_string(project.path_join(NEGATIVE_PATH))
	_board = FileAccess.get_file_as_string(project.path_join(BOARD_PATH))


## Replace a single outer JSON object, leaving all other authored rows,
## indentation and line endings untouched. Verify the result before writing it.
static func _edit(source: String, index: int, object: Dictionary, key := "") -> String:
	var encoded := JSON.stringify(object, "", false)
	if index == -1:
		var end := source.rfind("]" if key.is_empty() else "}")
		var prefix := source.left(end).strip_edges()
		var delimiter := "" if prefix.ends_with("{") or prefix.ends_with("[") else ","
		var property := "" if key.is_empty() else JSON.stringify(key) + ": "
		return prefix + delimiter + "\n  " + property + encoded + "\n" + source.substr(end)
	var depth := 0
	var begin := -1
	var escaped := false
	var quoted := false
	for i in source.length():
		var c := source[i]
		if quoted:
			if escaped:
				escaped = false
			elif c == "\\":
				escaped = true
			elif c == '"':
				quoted = false
		elif c == '"':
			quoted = true
		elif c in ["[", "{"]:
			if depth == 1:
				begin = i
			depth += 1
		elif c in ["]", "}"]:
			depth -= 1
			if depth == 1:
				if index == 0:
					var old := source.substr(begin, i + 1 - begin)
					if parse(old) == object:
						return source
					return source.left(begin) + encoded + source.substr(i + 1)
				index -= 1
	return ""


func replace(index: int, rows: Array, samples: Dictionary, errors: Array[String]) -> void:
	var id: String = rows[index].id
	var existing: Dictionary = parse(negatives)
	var cases := _edit(negatives, existing.keys().find(id), samples[id], id)
	var table := _edit(patterns, index, rows[index])
	if parse(table) != rows or parse(cases) != samples:
		errors.append("写入前回读结果不符，已取消。")
		return
	var lock := project.path_join(PATTERN_PATH).get_base_dir().path_join(".pattern_edit")
	if DirAccess.make_dir_absolute(lock) != OK:
		errors.append("无法获得写入锁，请检查其他编辑器和备份目录 %s" % lock)
		return
	if patterns != FileAccess.get_file_as_string(project.path_join(PATTERN_PATH)) \
			or negatives != FileAccess.get_file_as_string(project.path_join(NEGATIVE_PATH)) \
			or _board != FileAccess.get_file_as_string(project.path_join(BOARD_PATH)):
		errors.append("配置或反例已在外部修改，请重新载入再编辑。")
	else:
		_swap(lock, {NEGATIVE_PATH: cases, PATTERN_PATH: table}, errors)
	DirAccess.remove_absolute(lock)


## Prepare both replacements before moving anything into place. Keep a
## backup until the real production loader accepts the updated files.
func _swap(lock: String, changes: Dictionary, errors: Array[String]) -> void:
	var touched: Array[String] = []
	for relative: String in changes:
		var dest := project.path_join(relative)
		var backup := lock.path_join(relative.get_file())
		var file := FileAccess.open(backup + ".tmp", FileAccess.WRITE)
		if file == null:
			errors.append("无法准备 %s。" % relative)
			break
		var written := file.store_string(changes[relative])
		file.close()
		if not written or FileAccess.get_file_as_string(backup + ".tmp") != changes[relative] \
				or DirAccess.copy_absolute(dest, backup) != OK:
			errors.append("无法备份或核实 %s。" % relative)
			break
	if errors.is_empty():
		for relative: String in changes:
			var dest := project.path_join(relative)
			var backup := lock.path_join(relative.get_file())
			if FileAccess.get_file_as_string(backup) == changes[relative]:
				continue
			touched.append(relative)
			if DirAccess.rename_absolute(backup + ".tmp", dest) != OK \
					or FileAccess.get_file_as_string(dest) != changes[relative]:
				errors.append("无法替换 %s。" % relative)
				break
	if errors.is_empty():
		ContentCatalog.load_directory(project.path_join("data"), errors)
	if not errors.is_empty():
		for relative: String in touched:
			var backup := lock.path_join(relative.get_file())
			if DirAccess.copy_absolute(backup, project.path_join(relative)) != OK:
				errors.push_front("自动恢复失败，原文件备份保留在 %s。" % lock)
				return
	for relative: String in changes:
		var backup := lock.path_join(relative.get_file())
		for path: String in [backup, backup + ".tmp"]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
