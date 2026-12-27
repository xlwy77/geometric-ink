extends RefCounted

const SCHEMA_VERSION: int = 1
const Geometry = preload("res://scripts/core/shape_geometry.gd")
const ShapeIdentity = preload("res://scripts/shape_library/shape_identity.gd")
const TIERS := ["一阶 · 开放线段", "二阶 · 闭合几何", "三阶 · 组合或含弧形态", "四阶 · 特殊彩蛋"]
const VOLUMES := ["tier_1_open_lines.json", "tier_2_closed_geometry.json", "tier_3_composite_curves.json", "tier_4_secrets.json"]
const LOCK := "library.json.lock"
const MOVE := "reclassify.pending"
const REFERENCE_PREFIX := "reference:"

var directory: String = "res://design/weapon_shapes"
var last_error: String = ""
var last_conflict := false


static func _old_volume(id: String) -> String:
	return "volume_%s.json" % id.substr(6, 1).to_lower()


static func is_reference(shape: Dictionary) -> bool:
	return str(shape.get("id", "")).begins_with(REFERENCE_PREFIX)


## Bundled examples share the gallery, never the writable library's ID space.
func load_references(path: String) -> Array:
	last_error = ""
	var records: Variant = _read_json(path)
	if records is not Array or records.is_empty():
		_fail("无法读取内置参考原稿。")
		return []
	var examples := {}
	for record: Variant in records:
		if record is not Dictionary or record.get("id") is not String or examples.has(record.id):
			_fail("内置参考原稿的标识无效或重复。")
			return []
		var shape := _decode_shape(record, record.id)
		if shape.is_empty() or not shape.has("tier"):
			_fail("内置参考原稿无效：%s" % record.id)
			return []
		examples[shape.id] = shape
		shape.id = REFERENCE_PREFIX + shape.id
	return examples.values()


func load_all() -> Array:
	last_error = ""
	last_conflict = false
	var root_path := ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(root_path) != OK:
		_fail("无法创建原稿目录：%s" % root_path)
		return []
	var folder := DirAccess.open(root_path)
	if folder == null:
		_fail("无法打开原稿目录：%s" % root_path)
		return []
	# Snapshot all four books together so a concurrent move cannot disappear
	# between reading its previous and new books.
	var lock_path := root_path.path_join(LOCK)
	var deadline := Time.get_ticks_msec() + 250
	while not _reserve(lock_path):
		if Time.get_ticks_msec() >= deadline:
			return []
		OS.delay_msec(5)
	last_error = ""
	var rows: Array = []
	if _finish_move(root_path):
		rows = _read_library(root_path, folder)
	_release(lock_path)
	return rows


func _read_library(root_path: String, folder: DirAccess) -> Array:
	var by_id := {}
	var duplicates := {}
	var issues := PackedStringArray()
	var sources := {}
	for file in folder.get_files():
		var filename := file.trim_suffix(".bak")
		if filename.get_extension() == "json":
			sources[filename] = true
	for filename: String in sources:
		var path := root_path.path_join(filename)
		var entries := {}
		if filename in VOLUMES or filename.begins_with("volume_"):
			var volume := _read_volume(path)
			if not volume.is_empty():
				entries = volume.shapes
		else:
			var id := filename.get_basename()
			var shape := _decode_shape(_read_json(path), id)
			if not shape.is_empty():
				entries[id] = shape
			else:
				_fail("以下原稿无法读取，文件已保留：%s" % filename)
		if not last_error.is_empty():
			issues.append(last_error)
			last_error = ""
		for id: String in entries:
			if duplicates.has(id):
				continue
			if by_id.has(id):
				by_id.erase(id)
				duplicates[id] = true
				issues.append("同一 ID 出现在多个文件，请核对原稿：%s" % id)
			else:
				by_id[id] = entries[id]
	last_error = "\n".join(issues)
	var rows := by_id.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.updated_at == b.updated_at:
			return a.id < b.id
		return a.updated_at > b.updated_at)
	return rows


## Pass null to keep the current binding, {} to detach it, or a {form, pattern_id?} dictionary to set it.
## Tiers 1–4 select a design volume. Omitting the tier preserves the source of an existing
## drawing and starts new drawings in tier one.
func save_shape(id: String, title: String, tags: Array, strokes: Array, expected_revision: int = 0,
		description: Variant = null, binding: Variant = null, tier: int = 0) -> Dictionary:
	var changes := _prepare_shape(id, title, tags, strokes, expected_revision, description, binding, tier)
	if changes.is_empty():
		return {}
	return _commit(changes.id, expected_revision, changes)


## A shared file is a snapshot of the current drawing, independent of local revisions and game bindings.
func export_shape(path: String, title: String, tags: Array, strokes: Array, description: String, tier: int) -> bool:
	var record := _prepare_shape("", title, tags, strokes, 0, description, null, tier)
	if record.is_empty():
		return false
	var output := ProjectSettings.globalize_path(path).simplify_path()
	var root := ProjectSettings.globalize_path(directory).simplify_path().trim_suffix("/")
	if output.get_extension().to_lower() != "json":
		_fail("请选择以 .json 结尾的文件名。")
		return false
	if output.get_base_dir().nocasecmp_to(root) == 0:
		_fail("请选择原稿分册目录以外的位置，例如桌面。")
		return false
	# The store normally owns these sidecars. In a user-chosen folder they may belong to someone else.
	if FileAccess.file_exists(output + ".tmp") or FileAccess.file_exists(output + ".bak"):
		_fail("导出位置已有同名临时文件或备份，请换一个文件名。")
		return false
	return not _write_json(output, record).is_empty()


func import_draft(path: String) -> Dictionary:
	last_error = ""
	last_conflict = false
	if not FileAccess.file_exists(path):
		return _fail("无法打开所选的 JSON 文件。")
	var document: Variant = _read_json(path)
	if document is not Dictionary or document.get("id") is not String:
		return _fail("请选择由「导出 JSON」生成的单件原稿文件。")
	var shape := _decode_shape(document, document.id)
	if shape.is_empty():
		return _fail("无法导入这份原稿，请检查文件版本、字段和笔画坐标。")
	return {
		"name": shape.name, "tier": shape.get("tier", 1), "tags": shape.tags,
		"description": shape.description, "strokes": shape.strokes,
	}


func _prepare_shape(id: String, title: String, tags: Array, strokes: Array, expected_revision: int,
		description: Variant, binding: Variant, tier: int) -> Dictionary:
	last_error = ""
	last_conflict = false
	if tier < 0 or tier > TIERS.size():
		return _fail("请选择一至四阶。")
	if description != null and description is not String:
		return _fail("武器描述须为文字。")
	if binding != null and (binding is not Dictionary or (not binding.is_empty() and not _valid_binding(binding))):
		return _fail("正式关联须包含 form，可选填 pattern_id。")
	if not _valid_strokes(strokes):
		return _fail("请先画出有效的笔画再保存。")
	if id.is_empty() and expected_revision == 0:
		id = "shape_" + Crypto.new().generate_random_bytes(16).hex_encode()
	if not _valid_id(id) or expected_revision < 0:
		return _fail("原稿标识或版本无效。")
	var clean_tags: Array[String] = []
	for tag: Variant in tags:
		if tag is not String:
			return _fail("标签须为文字。")
		var label: String = tag.strip_edges()
		if not label.is_empty() and label not in clean_tags:
			clean_tags.append(label)
	var changes := {
		"schema_version": SCHEMA_VERSION, "id": id, "revision": expected_revision + 1,
		"geometry_key": ShapeIdentity.key(strokes),
		"name": title.strip_edges(), "tags": clean_tags, "strokes": strokes.duplicate(true),
		"updated_at": int(Time.get_unix_time_from_system() * 1000),
	}
	if description != null:
		changes.description = description
	if binding != null:
		changes.binding = binding.duplicate(true)
	if tier > 0:
		changes.tier = tier
	return changes


func delete_shape(id: String, expected_revision: int) -> bool:
	last_error = ""
	last_conflict = false
	if not _valid_id(id) or expected_revision < 1:
		_fail("原稿标识或版本无效。")
		return false
	_commit(id, expected_revision, {})
	return last_error.is_empty()


## Read, compare and replace under the same reservation, including neighbor records.
func _commit(id: String, revision: int, changes: Dictionary) -> Dictionary:
	var root := ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		return _fail("无法创建原稿目录：%s" % root)
	var lock_path := root.path_join(LOCK)
	if not _reserve(lock_path):
		return {}
	var result := {}
	if _finish_move(root):
		result = _commit_locked(root, id, revision, changes)
	_release(lock_path)
	return result


func _commit_locked(root: String, id: String, revision: int, changes: Dictionary) -> Dictionary:
	var source := ""
	var current := {}
	var unreadable := ""
	for filename: String in VOLUMES + [_old_volume(id), id + ".json"]:
		var path := root.path_join(filename)
		if not _exists(path):
			continue
		var doc: Variant = _read_json(path)
		if filename != id + ".json":
			if doc is not Dictionary or doc.get("shapes") is not Dictionary:
				unreadable = filename
				continue
			if not doc.shapes.has(id):
				continue
			doc = doc.shapes[id]
		if not source.is_empty():
			return _fail("原稿 ID 出现在两个来源，请核对：%s / %s" % [source, filename])
		source = filename
		current = _decode_shape(doc, id)
		if current.is_empty():
			return _fail("无法读取原稿：%s / %s" % [filename, id])
	if source.is_empty() and revision > 0 and not unreadable.is_empty():
		return _fail("无法定位原稿，请检查分册：%s" % unreadable)
	if current.get("revision", 0) != revision:
		last_conflict = true
		return _fail("磁盘中的原稿已更新或已删除，请重新载入或复制为新形态。")

	if changes.is_empty():
		_set_record(root.path_join(source), id, {})
		return {}
	var target := source
	if changes.has("tier") or source.is_empty():
		target = VOLUMES[int(changes.get("tier", 1)) - 1]
	current.merge(changes, true)
	if target in VOLUMES:
		current.tier = VOLUMES.find(target) + 1
	if current.has("binding") and current.binding.is_empty():
		current.erase("binding")
	if not current.has("description"):
		current.description = ""
	var moving := not source.is_empty() and target != source
	if moving:
		if source != id + ".json" and _read_volume(root.path_join(source), true).is_empty():
			return {}
		if _read_volume(root.path_join(target), true).is_empty():
			return {}
		var intent := {"id": id, "source": source, "target": target, "revision": revision}
		if _write_json(root.path_join(MOVE), intent).is_empty():
			return {}
	if not _set_record(root.path_join(target), id, current):
		return {}
	if moving and not _finish_move(root):
		return {}
	return current


func _set_record(path: String, id: String, record: Dictionary) -> bool:
	if path.get_file() == id + ".json":
		if not record.is_empty():
			return not _write_json(path, record).is_empty()
		return _remove_file(path)
	var volume := _read_volume(path, true)
	if volume.is_empty():
		return false
	if record.is_empty():
		volume.shapes.erase(id)
		if volume.shapes.is_empty() and path.get_file().begins_with("volume_"):
			return _remove_file(path)
	else:
		volume.shapes[id] = record
	return not _write_json(path, volume).is_empty()


func _remove_file(path: String) -> bool:
	var error := _remove_previous_version(path)
	if error == OK and FileAccess.file_exists(path):
		error = DirAccess.remove_absolute(path)
	if error != OK:
		_fail("无法删除 %s：%s" % [path.get_file(), error_string(error)])
	return error == OK


## A move installs its destination before removing its source. Replay after interruption.
func _finish_move(root: String) -> bool:
	var path := root.path_join(MOVE)
	if not _exists(path):
		return true
	var intent: Variant = _read_json(path)
	if intent is not Dictionary or intent.get("id") is not String or not _valid_id(intent.id):
		_fail("无法读取换册记录：%s" % path)
		return false
	var id: String = intent.id
	if intent.get("target") not in VOLUMES or intent.get("source") not in VOLUMES + [_old_volume(id), id + ".json"] or intent.source == intent.target or not _integer(intent.get("revision")):
		_fail("换册记录无效：%s" % path)
		return false
	var target := _read_volume(root.path_join(intent.target), true)
	if target.is_empty():
		return false
	if target.shapes.has(id):
		var source_path := root.path_join(intent.source)
		if target.shapes[id].revision != intent.revision + 1:
			_fail("换册时发现版本冲突：%s" % id)
			return false
		if _exists(source_path):
			var source: Variant
			if intent.source == id + ".json":
				# Interrupted moves can outlive a legacy file. Never remove a
				# replacement or damaged file solely on the basis of its revision.
				source = _decode_shape(_read_json(source_path), id)
			else:
				var volume := _read_volume(source_path, true)
				if volume.is_empty():
					return false
				source = volume.shapes.get(id)
			if source != null:
				if source.is_empty() or source.revision != intent.revision:
					_fail("原分册中出现其他版本，请核对：%s" % id)
					return false
				if not _set_record(source_path, id, {}):
					return false
	return _remove_file(path)


func _read_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		file = FileAccess.open(path + ".bak", FileAccess.READ)
		if file == null:
			# A writer may have installed the new file and removed the backup between opens.
			file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var json := JSON.new()
	return json.data if json.parse(file.get_as_text()) == OK else null


func _read_volume(path: String, for_update: bool = false) -> Dictionary:
	if not _exists(path):
		return {"schema_version": 1, "shapes": {}}
	var doc: Variant = _read_json(path)
	if doc is not Dictionary or not _integer(doc.get("schema_version")) or doc.schema_version != 1 \
			or doc.get("shapes") is not Dictionary:
		return _fail("无法读取分册，文件已保留：%s" % path.get_file())
	var invalid := PackedStringArray()
	for id: String in doc.shapes.keys():
		var record: Variant = doc.shapes[id]
		if for_update and record is Dictionary:
			record = record.duplicate(true)
		var shape := _decode_shape(record, id)
		var filename := path.get_file()
		var expected := VOLUMES.find(filename) + 1
		if shape.is_empty() or (expected > 0 and record.get("tier") != expected) or (expected == 0 and _old_volume(id) != filename):
			if for_update:
				return _fail("分册中的原稿无效，文件已保留：%s / %s" % [path.get_file(), id])
			invalid.append(id)
			doc.shapes.erase(id)
	if not invalid.is_empty():
		last_error = "分册中以下原稿无法读取，文件已保留：%s / %s" % [path.get_file(), "、".join(invalid)]
	return doc


func _release(lock_path: String) -> void:
	DirAccess.remove_absolute(lock_path)


func _reserve(lock_path: String) -> bool:
	# The OS creates this directory exclusively. Never infer ownership from a PID:
	# Godot on Windows only knows about process IDs started by this instance.
	if DirAccess.make_dir_absolute(lock_path) == OK:
		return true
	if DirAccess.dir_exists_absolute(lock_path):
		last_error = "分册正在写入。请稍后再试；若写入中断，关闭所有形态库后再移除残留锁目录：%s" % lock_path
	else:
		last_error = "无法取得写入锁，请重试并检查原稿目录：%s" % lock_path.get_base_dir()
	return false


func _write_json(path: String, document: Dictionary) -> Dictionary:
	var pending_path: String = path + ".tmp"
	var file := FileAccess.open(pending_path, FileAccess.WRITE)
	if file == null:
		return _fail("无法写入原稿：%s" % error_string(FileAccess.get_open_error()))
	var written := file.store_string(JSON.stringify(document, "\t") + "\n")
	file.flush()
	var err: Error = file.get_error()
	file.close()
	if not written:
		err = ERR_FILE_CANT_WRITE
	# Move to empty destinations. Overwriting with DirAccess.rename on Windows can
	# unlink the destination before moving the new file. Readers can use .bak
	# through the swap and after a process interruption.
	if err == OK and FileAccess.file_exists(path):
		err = _remove_previous_version(path)
		if err == OK:
			err = DirAccess.rename_absolute(path, path + ".bak")
	if err == OK:
		err = DirAccess.rename_absolute(pending_path, path)
	if err != OK:
		DirAccess.remove_absolute(pending_path)
		return _fail("保存原稿失败：%s" % error_string(err))
	_remove_previous_version(path)
	return document


func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


func _remove_previous_version(path: String) -> Error:
	if FileAccess.file_exists(path + ".bak"):
		return DirAccess.remove_absolute(path + ".bak")
	return OK


func _decode_shape(value: Variant, id: String) -> Dictionary:
	if value is not Dictionary or not _valid_id(id):
		return {}
	var shape: Dictionary = value
	if not _integer(shape.get("schema_version")) or shape.schema_version != SCHEMA_VERSION \
			or shape.get("id") is not String or shape.id != id:
		return {}
	if not _integer(shape.get("revision")) or shape.revision < 1:
		return {}
	if not _integer(shape.get("updated_at")) or shape.get("name") is not String or shape.get("tags") is not Array:
		return {}
	if shape.get("description", "") is not String:
		return {}
	if shape.has("tier") and (not _integer(shape.tier) or shape.tier < 1 or shape.tier > TIERS.size()):
		return {}
	if shape.has("tier"):
		shape.tier = int(shape.tier)
	shape.description = shape.get("description", "")
	for tag: Variant in shape.tags:
		if tag is not String:
			return {}
	if shape.has("binding") and not _valid_binding(shape.binding):
		return {}
	if not _valid_strokes(shape.get("strokes")):
		return {}
	# JSON decodes numbers as floats. Restore editable integer grid coordinates.
	for stroke: Dictionary in shape.strokes:
		for point: Array in stroke.points:
			point[0] = int(point[0])
			point[1] = int(point[1])
	shape.revision = int(shape.revision)
	shape.updated_at = int(shape.updated_at)
	shape.schema_version = SCHEMA_VERSION
	# Strokes are authoritative, including for old files and hand-edited JSON.
	shape.geometry_key = ShapeIdentity.key(shape.strokes)
	return shape


func _valid_binding(binding: Variant) -> bool:
	return (binding is Dictionary and binding.get("form") is String and not binding.form.strip_edges().is_empty()
			and (not binding.has("pattern_id") or (binding.pattern_id is String and not binding.pattern_id.strip_edges().is_empty())))


func _valid_strokes(strokes: Variant) -> bool:
	if strokes is not Array or strokes.is_empty():
		return false
	for stroke: Variant in strokes:
		if stroke is not Dictionary or stroke.get("kind") not in ["line", "circle", "arc"]:
			return false
		var points: Variant = stroke.get("points")
		var count: int = 3 if stroke.kind == "arc" else 2
		if points is not Array or points.size() != count:
			return false
		for point: Variant in points:
			if point is not Array or point.size() != 2:
				return false
			for coordinate: Variant in point:
				if not _integer(coordinate) or coordinate < 0 or coordinate > Geometry.LAST_GRID_POINT:
					return false
		if not Geometry.fits_grid(Geometry.stroke_path(stroke)):
			return false
	return true


func _valid_id(id: String) -> bool:
	return id.length() == 38 and id.begins_with("shape_") and id.substr(6).is_valid_hex_number(false)


func _integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))


func _fail(message: String) -> Dictionary:
	last_error = message
	return {}
