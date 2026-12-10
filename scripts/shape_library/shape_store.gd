extends RefCounted

const SCHEMA_VERSION: int = 1
const Geometry = preload("res://scripts/shape_library/shape_geometry.gd")
const ShapeIdentity = preload("res://scripts/shape_library/shape_identity.gd")

var directory: String = "res://design/weapon_shapes"
var last_error: String = ""


func load_all() -> Array:
	last_error = ""
	var rows: Array = []
	var root_path: String = ProjectSettings.globalize_path(directory)
	if not DirAccess.dir_exists_absolute(root_path):
		if DirAccess.make_dir_recursive_absolute(root_path) != OK:
			last_error = "无法创建原稿目录：%s" % root_path
		return rows
	var folder := DirAccess.open(root_path)
	if folder == null:
		last_error = "无法打开原稿目录：%s" % root_path
		return rows
	var skipped := PackedStringArray()
	for filename in folder.get_files():
		if filename.get_extension() != "json":
			continue
		var shape: Dictionary = _read_shape(root_path.path_join(filename), filename.get_basename())
		if shape.is_empty():
			skipped.append(filename)
		else:
			rows.append(shape)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.updated_at == b.updated_at:
			return a.id < b.id
		return a.updated_at > b.updated_at)
	if not skipped.is_empty():
		last_error = "以下原稿无法读取，文件已保留：%s" % "、".join(skipped)
	return rows


func save_shape(id: String, title: String, tags: Array, strokes: Array, expected_revision: int = 0, description: Variant = null) -> Dictionary:
	last_error = ""
	if description != null and description is not String:
		return _fail("武器描述须为文字。")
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
	var folder: String = ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return _fail("无法创建原稿目录：%s" % folder)

	var path: String = folder.path_join(id + ".json")
	# A directory reservation serializes the revision check and rename across tool instances.
	var lock_path: String = path + ".lock"
	if not _reserve(lock_path):
		return {}
	var shape := {
		"schema_version": SCHEMA_VERSION,
		"id": id, "revision": expected_revision + 1,
		"geometry_key": ShapeIdentity.key(strokes),
		"name": title.strip_edges(), "tags": clean_tags, "strokes": strokes.duplicate(true),
		"updated_at": int(Time.get_unix_time_from_system() * 1000),
	}
	if description != null:
		shape.description = description
	var result: Dictionary = _save_locked(path, expected_revision, shape)
	_release(lock_path)
	return result


func delete_shape(id: String, expected_revision: int) -> bool:
	last_error = ""
	if not _valid_id(id) or expected_revision < 1:
		last_error = "原稿标识或版本无效。"
		return false
	var path := ProjectSettings.globalize_path(directory.path_join(id + ".json"))
	var lock_path := path + ".lock"
	if not _reserve(lock_path):
		return false
	_check_revision(path, id, expected_revision)
	if last_error.is_empty():
		var error := DirAccess.remove_absolute(path)
		if error != OK:
			last_error = "删除原稿失败：%s" % error_string(error)
	_release(lock_path)
	return last_error.is_empty()


func _release(lock_path: String) -> void:
	DirAccess.remove_absolute(lock_path.path_join(str(OS.get_process_id())))
	DirAccess.remove_absolute(lock_path)


func _reserve(lock_path: String) -> bool:
	var err := DirAccess.make_dir_absolute(lock_path)
	if err != OK and DirAccess.dir_exists_absolute(lock_path):
		# Remove an interrupted writer's reservation only if its own marker still exists.
		var markers := DirAccess.get_files_at(lock_path)
		if markers.size() == 1 and markers[0].is_valid_int():
			var owner_pid: int = markers[0].to_int()
			if owner_pid > 0 and not OS.is_process_running(owner_pid):
				if DirAccess.remove_absolute(lock_path.path_join(markers[0])) == OK and DirAccess.remove_absolute(lock_path) == OK:
					err = DirAccess.make_dir_absolute(lock_path)
	if err != OK:
		if DirAccess.dir_exists_absolute(lock_path):
			last_error = "此原稿正在保存，请稍后再试。若所有形态库均已关闭，可移除残留目录 %s。" % lock_path
		else:
			last_error = "无法写入原稿目录：%s" % lock_path.get_base_dir()
		return false
	var marker := FileAccess.open(lock_path.path_join(str(OS.get_process_id())), FileAccess.WRITE)
	if marker == null:
		DirAccess.remove_absolute(lock_path)
		last_error = "无法取得原稿的写入权限。"
		return false
	marker.close()
	return true


func _check_revision(path: String, id: String, expected_revision: int) -> Dictionary:
	if FileAccess.file_exists(path):
		var current: Dictionary = _read_shape(path, id)
		if current.is_empty():
			return _fail("原稿损坏或版本不受支持；请复制当前草图为新形态。")
		if current.revision != expected_revision:
			return _fail("磁盘中的原稿已更新，请重新打开或复制为新形态。")
		return current
	elif expected_revision != 0:
		return _fail("原稿已被移动或删除，请复制为新形态。")
	return {}


func _save_locked(path: String, expected_revision: int, shape: Dictionary) -> Dictionary:
	var current := _check_revision(path, shape.id, expected_revision)
	if not last_error.is_empty():
		return {}
	if not shape.has("description"):
		shape.description = current.get("description", "")

	var pending_path: String = path + ".tmp"
	var file := FileAccess.open(pending_path, FileAccess.WRITE)
	if file == null:
		return _fail("无法写入原稿：%s" % error_string(FileAccess.get_open_error()))
	file.store_string(JSON.stringify(shape, "\t") + "\n")
	file.flush()
	var err: Error = file.get_error()
	file.close()
	if err == OK:
		err = DirAccess.rename_absolute(pending_path, path)
	if err != OK:
		DirAccess.remove_absolute(pending_path)
		return _fail("保存原稿失败：%s" % error_string(err))
	return shape


func _read_shape(path: String, id: String) -> Dictionary:
	if not _valid_id(id):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or json.data is not Dictionary:
		return {}
	var shape: Dictionary = json.data
	if shape.get("schema_version") != SCHEMA_VERSION or shape.get("id") != id:
		return {}
	if not _integer(shape.get("revision")) or shape.revision < 1:
		return {}
	if not _integer(shape.get("updated_at")) or shape.get("name") is not String or shape.get("tags") is not Array:
		return {}
	if shape.get("description", "") is not String:
		return {}
	shape.description = shape.get("description", "")
	for tag: Variant in shape.tags:
		if tag is not String:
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
