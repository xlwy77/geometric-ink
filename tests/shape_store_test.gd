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
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--neighbor-writer":
		var worker := Store.new()
		worker.directory = args[1]
		_write(worker.directory.path_join("ready"), "")
		quit(0 if _await_marker(worker.directory.path_join("go")) and _write_neighbors(worker, "b") else 1)
		return
	_run.call_deferred()


func _run() -> void:
	var store := Store.new()
	store.directory = "res://builds/qa/temp/shape-store-test-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var location := ProjectSettings.globalize_path(store.directory)
	_check(store.load_all().is_empty() and store.last_error.is_empty(), "fresh empty library")
	var first: Dictionary = store.save_shape("shape_00000000000000000000000000000001", "", [" 草图 ", "", "草图"], STROKES)
	_check(not first.is_empty(), "save unknown form without a title: %s" % store.last_error)
	if not first.is_empty():
		_test_file_integrity(store, location, first)
		_test_store(store, location, first)
		_parallel_neighbors(store)
	# All files here belong to this invocation's fresh fixture.
	for filename in DirAccess.get_files_at(location):
		DirAccess.remove_absolute(location.path_join(filename))
	DirAccess.remove_absolute(location)
	print("INK SHAPE STORE %s (%d assertions)" % ["FAILED" if failures else "PASS", checks])
	quit(1 if failures else 0)


func _test_file_integrity(store: Store, location: String, first: Dictionary) -> void:
	var path := location.path_join(Store.VOLUMES[0])
	var original := FileAccess.get_file_as_string(path)
	var legacy := location.path_join(first.id + ".json")
	for version in ["1", true, [], {}]:
		var text := JSON.stringify({"schema_version": version, "shapes": {first.id: first}})
		_write(path, text)
		_check(store.load_all().is_empty() and path.get_file() in store.last_error,
				"bad volume version is reported")
		_check(not store.delete_shape(first.id, 1) and not store.last_error.is_empty()
				and FileAccess.get_file_as_string(path) == text, "failed deletion leaves the damaged volume unchanged")
		_check(store.save_shape(first.id, "retry", [], STROKES, 1).is_empty()
				and FileAccess.get_file_as_string(path) == text, "failed write preserves the original")
		var damaged := first.duplicate(true)
		damaged.schema_version = version
		_write(legacy, JSON.stringify(damaged))
		_check(store.import_draft(legacy).is_empty() and not store.last_error.is_empty(),
				"bad single-shape version cannot import")

	# Destination installed, source cleanup interrupted. A different legacy
	# drawing at the old path can have exactly the expected revision.
	var destination := first.duplicate(true)
	destination.revision = 2
	var target := JSON.stringify({"schema_version": 1, "shapes": {first.id: destination}})
	_write(path, target)
	var journal := location.path_join(Store.MOVE)
	var intent := JSON.stringify({"id": first.id, "source": legacy.get_file(), "target": Store.VOLUMES[0], "revision": 1})
	_write(journal, intent)
	var replacement := first.duplicate(true)
	replacement.id = "shape_00000000000000000000000000000009"
	for source in [JSON.stringify(replacement), "{", JSON.stringify({"revision": 1, "schema_version": 1, "id": 17})]:
		_write(legacy, source)
		_check(store.load_all().is_empty() and first.id in store.last_error
				and FileAccess.get_file_as_string(legacy) == source and FileAccess.get_file_as_string(path) == target
				and FileAccess.get_file_as_string(journal) == intent, "conflicting move keeps both originals and the journal")
	_write(legacy, JSON.stringify(first))
	_check(store.load_all() == [destination] and not FileAccess.file_exists(legacy) and not FileAccess.file_exists(journal),
			"recovery resumes only after the expected source is present")
	_write(path, original)


func _test_store(store: Store, location: String, first: Dictionary) -> void:
	var reopened := Store.new()
	reopened.directory = store.directory
	var volume_path := location.path_join(Store.VOLUMES[0])
	var legacy_path := location.path_join(str(first.id) + ".json")
	var volume: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(volume_path))
	var saved: Dictionary = volume.shapes[first.id]
	_check(saved.geometry_key == first.geometry_key and not FileAccess.file_exists(legacy_path), "new drawings use volumes")
	_check(reopened.load_all() == [first], "separate reader restores all three stroke kinds")
	_check(first.tags == ["草图"] and first.name == "", "optional title and normalized tags")
	# Build a pre-volume original with no cached key or prompt.
	var legacy_id := "shape_00000000000000000000000000000002"
	var legacy: Dictionary = saved.duplicate(true)
	legacy.id = legacy_id
	legacy.erase("geometry_key")
	legacy.erase("description")
	var legacy_file := location.path_join(legacy_id + ".json")
	var legacy_text := JSON.stringify(legacy)
	_write(legacy_file, legacy_text)
	var rows := reopened.load_all()
	_check(rows.size() == 2 and rows.all(func(row: Dictionary) -> bool: return row.geometry_key == first.geometry_key),
			"older files coexist without geometry keys")
	_check(FileAccess.get_file_as_string(legacy_file) == legacy_text, "reading older drawings does not modify them")
	var prompt := " 外圈包住一段弧。\n变种可以拉长握柄。\n"
	var changed := store.save_shape(legacy_id, "旧稿", [], STROKES, 1, prompt)
	_check(changed.get("revision") == 2 and changed.description == prompt and FileAccess.file_exists(legacy_file),
			"edit a legacy file in place, preserving a single source")
	DirAccess.rename_absolute(legacy_file, legacy_file + ".bak")
	_check(reopened.delete_shape(legacy_id, 2) and reopened.load_all() == [first], "deleting legacy entry never revives it")

	var hash_path := location.path_join("volume_0.json")
	legacy.erase("tier")
	_write(hash_path, JSON.stringify({"schema_version": 1, "shapes": {legacy_id: legacy}}))
	var intent := {"id": legacy_id, "revision": 1, "source": "volume_0.json", "target": Store.VOLUMES[3]}
	_write(location.path_join(Store.MOVE), JSON.stringify(intent))
	_check(reopened.load_all().size() == 2 and reopened.last_error.is_empty() and FileAccess.file_exists(hash_path),
			"an interrupted move before destination install retains the original")
	var moved := reopened.save_shape(legacy_id, "彩蛋", [], STROKES, 1, prompt, null, 4)
	_check(moved.get("tier") == 4 and moved.get("id") == legacy_id and moved.get("revision") == 2,
			"reclassify an old hash volume into the chosen tier with the same ID")
	_write(hash_path, JSON.stringify({"schema_version": 1, "shapes": {legacy_id: legacy}}))
	_write(location.path_join(Store.MOVE), JSON.stringify(intent))
	_check(reopened.load_all().size() == 2 and reopened.last_error.is_empty()
			and not FileAccess.file_exists(hash_path),
			"reopening finishes interrupted change of volume without duplicating an original")
	_check(not reopened.delete_shape(legacy_id, 1) and reopened.last_conflict and reopened.delete_shape(legacy_id, 2),
			"stale editor cannot delete a reclassified original")

	# Stored binding + forward-compatible fields survive old save callers.
	volume.shapes[first.id].binding = {"form": "STICK", "pattern_id": "pattern.line"}
	volume.shapes[first.id].author_note = "保留"
	volume.shapes[first.id].geometry_key = "stale"
	_write(volume_path, JSON.stringify(volume))
	_check(store.load_all()[0].geometry_key == first.geometry_key, "stale geometry key repaired in memory")
	var edited := reopened.save_shape(first.id, "圆中弧", ["嵌套"], STROKES, 1, prompt)
	_check(edited.id == first.id and edited.binding == volume.shapes[first.id].binding and edited.author_note == "保留",
			"save keeps identity, formal link and additional existing fields")
	_check(store.save_shape(first.id, "过期草稿", [], STROKES, 1).is_empty() and store.last_conflict, "stale save is an explicit conflict")
	_check(not store.delete_shape(first.id, 1) and store.last_conflict, "stale delete rejected")
	var copy := store.save_shape("", "圆中弧 · 变体", [], STROKES, 0, prompt)
	_check(copy.id != first.id and not copy.has("binding") and copy.description == prompt, "copy has independent identity and no binding")
	_check(store.save_shape(copy.id, copy.name, [], STROKES, 1, null, {"form": " "}).is_empty()
			and store.save_shape(copy.id, copy.name, [], STROKES, 1, null, {"form": "STICK", "pattern_id": 1}).is_empty(), "malformed bindings rejected")
	var bound := store.save_shape(copy.id, copy.name, [], STROKES, 1, null, {"form": "FALLBACK_WHIP"})
	_check(bound.get("binding") == {"form": "FALLBACK_WHIP"}, "explicitly link original to a form without a named pattern")
	var detached := store.save_shape(copy.id, copy.name, [], STROKES, 2, null, {})
	_check(detached.get("revision") == 3 and not detached.has("binding"), "explicitly detach original")
	_check(store.delete_shape(copy.id, 3) and not store.delete_shape(copy.id, 3) and store.last_conflict, "deleted revision cannot be saved or deleted again")

	# Two shapes in the same volume must share a reservation but not a revision counter.
	var sibling_id := "shape_00000000000000000000000000000003"
	var lock_path := location.path_join(Store.LOCK)
	var lock_error := DirAccess.make_dir_absolute(lock_path)
	_check(lock_error == OK and not store.delete_shape(first.id, 2) and not store.last_conflict, "reserved volume blocks deletion")
	_check(reopened.save_shape(sibling_id, "其他原稿", [], STROKES).is_empty(), "neighbor writer is blocked by the same reservation")
	_write(lock_path.path_join("1999999999"), "")
	_check(reopened.save_shape(sibling_id, "其他原稿", [], STROKES).is_empty() and lock_path in reopened.last_error,
			"an unfamiliar PID cannot authorize removing another writer's reservation")
	DirAccess.remove_absolute(lock_path.path_join("1999999999"))
	DirAccess.remove_absolute(lock_path)
	var sibling := reopened.save_shape(sibling_id, "其他原稿", [], STROKES)
	_check(sibling.get("revision") == 1, "writes resume after an orphan reservation is cleared")
	_check(store.save_shape(first.id, "恢复保存", [], STROKES, 2).get("revision") == 3, "another record's write does not invalidate this revision")
	volume = JSON.parse_string(FileAccess.get_file_as_string(volume_path))
	_check(volume.shapes[first.id].description == prompt and volume.shapes[sibling_id].name == "其他原稿",
			"locked merge preserves neighbor and exact multi-line prompt")
	DirAccess.rename_absolute(volume_path, volume_path + ".bak")
	_write(volume_path + ".tmp", "{")
	_check(reopened.load_all().size() == 2 and reopened.last_error.is_empty(), "reopen interrupted replacement from prior volume")
	_check(reopened.save_shape(sibling_id, "恢复同册", [], STROKES, 1).get("revision") == 2
			and not FileAccess.file_exists(volume_path + ".bak"), "next write merges backup and replaces incomplete temporary file")
	volume = JSON.parse_string(FileAccess.get_file_as_string(volume_path))

	_write(legacy_path, JSON.stringify(first))
	_check(reopened.load_all().size() == 1 and str(first.id) in reopened.last_error, "duplicate sources identified without choosing an owner")
	_check(not store.delete_shape(first.id, 3) and FileAccess.file_exists(legacy_path), "ambiguous deletion preserves both copies")
	_check(store.save_shape(first.id, "覆盖", [], STROKES, 3).is_empty(), "ambiguous save preserves both copies")
	DirAccess.remove_absolute(legacy_path)

	_check(store.save_shape("../outside", "", [], STROKES).is_empty() and not store.delete_shape("../outside", 1), "reject unsafe ID")
	_check(store.save_shape(first.id, "", [], STROKES, 3, null, null, 5).is_empty(), "reject tiers outside the design catalog")
	_check(store.save_shape("", "", [], []).is_empty(), "empty canvas cannot erase a shape")
	_check(store.save_shape("", "", [], [{"kind": "arc", "points": [[0, 0], [1, 1], [2, 2]]}]).is_empty(), "reject malformed arc")
	_check(store.save_shape("", "", [], [{"kind": "circle", "points": [[1, 1], [4, 1]]}]).is_empty(), "reject circle crossing canvas bounds")

	for i in range(98):
		if store.save_shape("", "原稿 %d" % i, [], STROKES, 0, null, null, 1 + i % 4).is_empty():
			_check(false, store.last_error)
			return
	var count := DirAccess.get_files_at(location).size()
	_check(count == 4 and reopened.load_all().size() == 100, "one hundred drawings across four design tiers occupy four files")
	var healthy := reopened.load_all().filter(func(row: Dictionary) -> bool: return row.tier != first.tier)
	_write(volume_path, "{")
	_check(reopened.load_all() == healthy and volume_path.get_file() in reopened.last_error, "corrupt volume isolated")
	_check(store.save_shape(first.id, "覆盖", [], STROKES, 3).is_empty() and not store.last_conflict, "corrupt file is not a revision conflict")
	_check(not store.delete_shape(first.id, 3) and FileAccess.get_file_as_string(volume_path) == "{", "corrupt volume bytes preserved")
	volume.shapes[sibling_id].strokes = []
	var corrupt_text := JSON.stringify(volume)
	_write(volume_path, corrupt_text)
	var partial := reopened.load_all()
	_check(partial.any(func(row: Dictionary) -> bool: return row.id == first.id)
			and not partial.any(func(row: Dictionary) -> bool: return row.id == sibling_id)
			and sibling_id in reopened.last_error, "read other volume entries and name the malformed entry")
	_check(store.save_shape(first.id, "覆盖", [], STROKES, 3).is_empty() and FileAccess.get_file_as_string(volume_path) == corrupt_text,
			"one invalid neighbor prevents overwriting the entire volume")


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _parallel_neighbors(store: Store) -> void:
	# Both processes add distinct records to tier four in the same fixture.
	# A stale whole-volume write drops records. Each process is allowed to retry
	# while the other one owns the lock.
	var before := store.load_all().size()
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", ProjectSettings.globalize_path(store.directory.path_join("neighbor-writer.log")),
			"--script", get_script().resource_path, "--", "--neighbor-writer", store.directory])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		_check(false, "launch independent writer")
		return
	var ready := _await_marker(store.directory.path_join("ready"))
	_write(store.directory.path_join("go"), "")
	var written := ready and _write_neighbors(store, "a")
	while OS.is_process_running(pid):
		OS.delay_msec(10)
	var actual := store.load_all().size()
	_check(written and actual == before + 24, "two processes preserve every independent record in one volume (%d + 24, got %d; ready=%s, wrote=%s)" % [before, actual, ready, written])


func _await_marker(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not FileAccess.file_exists(path):
		if Time.get_ticks_msec() >= deadline:
			return false
		OS.delay_msec(2)
	return true


func _write_neighbors(store: Store, writer: String) -> bool:
	for index in 12:
		var id := "shape_e%s%030d" % [writer, index]
		var deadline := Time.get_ticks_msec() + 5000
		while store.save_shape(id, writer, [], STROKES, 0, null, null, 4).is_empty():
			if store.last_conflict or Time.get_ticks_msec() >= deadline:
				return false
			OS.delay_msec(2)
	return true


func _check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL: ", label)
