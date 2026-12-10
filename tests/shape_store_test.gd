extends SceneTree

const Store := preload("res://scripts/shape_library/shape_store.gd")
const STROKES: Array = [
	{"kind": "line", "points": [[0, 0], [1, 1]]},
	{"kind": "circle", "points": [[8, 8], [11, 8]]},
	{"kind": "arc", "points": [[7, 8], [8, 7], [9, 8]]},
]

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var store := Store.new()
	store.directory = "res://builds/shape-store-test-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var location := ProjectSettings.globalize_path(store.directory)
	_check(store.load_all().is_empty() and store.last_error.is_empty(), "fresh empty library")
	var first: Dictionary = store.save_shape("", "", [" 草图 ", "", "草图"], STROKES)
	_check(not first.is_empty(), "save unknown form without a title: %s" % store.last_error)
	if not first.is_empty():
		_test_store(store, location, first)
	# All files here belong to this invocation's fresh fixture.
	for filename in DirAccess.get_files_at(location):
		DirAccess.remove_absolute(location.path_join(filename))
	DirAccess.remove_absolute(location)
	print("Shape store: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)


func _test_store(store: Store, location: String, first: Dictionary) -> void:
	var reopened := Store.new()
	reopened.directory = store.directory
	var file_path: String = location.path_join(first.id + ".json")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	_check(not str(saved.get("geometry_key", "")).is_empty() and saved.geometry_key == first.geometry_key,
			"saved original includes its derived geometry key")
	saved.erase("geometry_key")
	saved.erase("description")
	var legacy_text := JSON.stringify(saved)
	var fixture := FileAccess.open(file_path, FileAccess.WRITE)
	fixture.store_string(legacy_text)
	fixture.close()
	var rows: Array = reopened.load_all()
	_check(rows.size() == 1 and rows[0] == first, "reopen exact disconnected, nested line/circle/arc coordinates")
	_check(FileAccess.get_file_as_string(file_path) == legacy_text, "reading old drawings never rewrites the original")
	saved.geometry_key = "stale-key"
	fixture = FileAccess.open(file_path, FileAccess.WRITE)
	fixture.store_string(JSON.stringify(saved))
	fixture.close()
	_check(reopened.load_all()[0].geometry_key == first.geometry_key, "a stale cached key cannot misclassify a drawing")
	_check(first.tags == ["草图"] and first.name == "", "optional title and normalized tags")
	var description := " 外圈包住一段弧。\n变种可以拉长握柄。\n"
	var renamed: Dictionary = reopened.save_shape(first.id, "圆中弧", ["嵌套"], STROKES, first.revision, description)
	_check(not renamed.is_empty() and renamed.id == first.id and renamed.revision == 2, "edit existing item without changing ID")
	var stale: Dictionary = store.save_shape(first.id, "过期草稿", [], STROKES, first.revision)
	_check(stale.is_empty() and not store.last_error.is_empty(), "reject stale save")
	var before_copy: Array = STROKES.duplicate(true)
	before_copy.pop_back()
	var copy: Dictionary = store.save_shape("", "圆中弧 · 变体", [], before_copy)
	_check(not copy.is_empty() and copy.id != first.id and copy.revision == 1, "copy has independent stable ID")
	var originals: Array = reopened.load_all().filter(func(row: Dictionary) -> bool: return row.id == first.id)
	_check(originals.size() == 1 and originals[0].name == "圆中弧" and originals[0].strokes == STROKES, "variant leaves original unchanged")

	var lock_path: String = file_path + ".lock"
	var lock_error := DirAccess.make_dir_absolute(lock_path)
	_check(not store.delete_shape(first.id, 2) and FileAccess.file_exists(file_path), "reserved writer blocks deletion")
	_check(lock_error == OK and store.save_shape(first.id, "覆盖", [], STROKES, 2).is_empty(), "reserved writer blocks concurrent save")
	var dead_owner := FileAccess.open(lock_path.path_join("1999999999"), FileAccess.WRITE)
	dead_owner.close()
	_check(not store.save_shape(first.id, "恢复保存", [], STROKES, 2).is_empty(), "recover abandoned writer reservation")
	_check(JSON.parse_string(FileAccess.get_file_as_string(file_path)).description == description, "metadata-only writer preserves exact prompt")
	_check(not store.delete_shape(first.id, 2) and FileAccess.file_exists(file_path), "stale delete preserves newer revision")
	_check(not store.delete_shape("../outside", 1), "delete rejects unsafe ID")
	_check(store.save_shape("../outside", "", [], STROKES).is_empty(), "reject unsafe ID")
	_check(store.save_shape("", "", [], []).is_empty(), "empty canvas cannot erase a shape")
	var degenerate: Array = [{"kind": "arc", "points": [[0, 0], [1, 1], [2, 2]]}]
	_check(store.save_shape("", "", [], degenerate).is_empty(), "reject malformed arc")
	var outside: Array = [{"kind": "circle", "points": [[1, 1], [4, 1]]}]
	_check(store.save_shape("", "", [], outside).is_empty(), "reject a circle crossing the authoring canvas")

	var created: bool = true
	for index in range(98):
		var added := store.save_shape("", "测试形态 %d" % index, [], STROKES)
		if added.is_empty():
			created = false
			break
	_check(created and reopened.load_all().size() == 100, "100 items survive reload")
	var corrupt := FileAccess.open(file_path, FileAccess.WRITE)
	corrupt.store_string("{")
	corrupt.close()
	_check(reopened.load_all().size() == 99 and first.id in reopened.last_error, "bad file named and skipped; rest of library accessible")
	_check(store.save_shape(first.id, "覆盖", [], STROKES, 3).is_empty() and FileAccess.get_file_as_string(file_path) == "{", "corrupt original preserved")
	_check(not store.delete_shape(first.id, 3) and FileAccess.file_exists(file_path), "corrupt original survives deletion request")
	_check(store.delete_shape(copy.id, copy.revision) and not store.delete_shape(copy.id, copy.revision), "delete one revision only once")


func _check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL: ", label)
