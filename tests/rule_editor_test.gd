extends SceneTree

const Book = preload("res://scripts/rule_editor/pattern_book.gd")
const Editor = preload("res://scenes/pattern_editor.tscn")
const Recognizer = preload("res://scripts/progression/workshop/grid_pattern_recognizer.gd")
const Fixtures = Book.Files.NEGATIVE_PATH
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var source := Book.new()
	var errors := source.open()
	_check(errors.is_empty(), str(errors))
	if errors.is_empty():
		_validate(source)
		_publication(source)
		await _scene()
	print("INK RULE EDITOR %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)


func _validate(book: Book) -> void:
	var index := book.rows.find_custom(func(r): return r.id == "pattern.line")
	var row: Dictionary = book.rows[index]
	var negative: Dictionary = book.negatives[row.id]
	var errors := book.validate(index, row, negative)
	_check(errors.is_empty(), "all templates and negatives resolve unambiguously: %s" % str(errors))
	_check(book.negatives.size() == book.rows.size(), "one negative per rule, no orphan examples")
	for r: Dictionary in book.rows:
		var strokes := Book.Examples.strokes_of(r.template)
		var rebuilt := Book.Examples.template_of(strokes, int(r.template.grid_size))
		_check(Book.Examples.strokes_of(rebuilt) == strokes, "indexed stroke order, arc via and circle center " + r.id)
	_check(not book.validate(index, row, {}).is_empty(), "no missing negative")
	var wrong := negative.duplicate(true)
	wrong.expect = "STICK"
	_check(not book.validate(index, row, wrong).is_empty(), "negative is an explicit different combat form")
	wrong.strokes = Book.Examples.strokes_of(row.template)
	_check(not book.validate(index, row, wrong).is_empty(), "the positive cannot double as a negative")
	wrong.strokes[0].points[0][0] = 9
	_check(not book.validate(index, row, wrong).is_empty(), "negative must fit the real grid")
	var altered := row.duplicate(true)
	altered.id = "pattern.renamed"
	_check(not book.validate(index, altered, negative).is_empty(), "existing stable IDs cannot be renamed")
	altered.id = row.id
	altered.geometry_rule_id = "geometry.bend"
	_check(not book.validate(index, altered, negative).is_empty(), "wrong geometry fails official loader")
	altered = row.duplicate(true)
	altered.template.edges.append(altered.template.edges[0])
	_check(not book.validate(index, altered, negative).is_empty(), "overlapping lines rejected")
	altered = row.duplicate(true)
	altered.id = "pattern.duplicate"
	var conflict := book.inspect(-1, altered, Book.Examples.strokes_of(row.template))
	_check(conflict.facts.ambiguous and conflict.candidates.size() >= 2, "two equal candidates reported")
	_check(not book.validate(-1, altered, negative).is_empty(), "equal priority cannot be published")
	altered.priority += 1
	_check(not book.validate(-1, altered, negative).is_empty(), "do not silently eclipse an existing positive")
	_check(book.slice.board.patterns.size() == book.rows.size(), "preview and validation isolate the live catalog")
	var original := [{"kind":"line", "points":[[9,11],[11,11]]}]
	var centered := Book.Examples.centered_copy(original, book.slice.board, [])
	_check(centered[0].points == [[3,3],[5,3]] and original[0].points[0] == [9,11], "copy and center without touching the original")
	original[0].points[0][0] = 0
	_check(Book.Examples.centered_copy(original, book.slice.board, []).is_empty(), "a larger original is never clipped")


func _clone(src: String, dest: String) -> void:
	DirAccess.make_dir_recursive_absolute(dest)
	for folder in DirAccess.get_directories_at(src):
		_clone(src.path_join(folder), dest.path_join(folder))
	for name in DirAccess.get_files_at(src):
		if name.ends_with(".json"):
			DirAccess.copy_absolute(src.path_join(name), dest.path_join(name))


func _unit(input: Recognizer.Sketch, _rules: BoardRules) -> Dictionary:
	return {"name": "LINE"} if input.line_length == 1.0 else {}


func _publication(source: Book) -> void:
	# Never point the writer at res://. tests/run.py isolates user:// per run.
	var scratch := ProjectSettings.globalize_path("user://rule-editor-%d" % Time.get_ticks_usec())
	_clone(ProjectSettings.globalize_path("res://data"), scratch.path_join("data"))
	DirAccess.make_dir_recursive_absolute(scratch.path_join(Fixtures.get_base_dir()))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://" + Fixtures), scratch.path_join(Fixtures))
	var book := Book.new()
	var stale := Book.new()
	_check(book.open(scratch).is_empty() and stale.open(scratch).is_empty(), "independent editor snapshots")
	var i := book.rows.find_custom(func(r): return r.id == "pattern.line")
	var row: Dictionary = book.rows[i].duplicate(true)
	var negative: Dictionary = book.negatives[row.id].duplicate(true)
	row.priority = 110
	negative.strokes[0].points[1] = [4, 2]
	var result := book.publish(i, row, negative)
	_check(result.is_empty(), "valid publish through production loader: %s" % str(result))
	_check(book.slice.board.patterns[i].priority == 110 and book.negatives[row.id].strokes[0].points[1] == [4, 2],
		"both published files round trip")
	_check(not stale.publish(i, row, negative).is_empty(), "reject stale cross-process saves")
	var table := scratch.path_join(Book.Files.PATTERN_PATH)
	var cases := scratch.path_join(Fixtures)
	var before := FileAccess.get_file_as_string(table)
	var before_cases := FileAccess.get_file_as_string(cases)
	_check(before.ends_with(source.files.patterns.right(160)) and before_cases.ends_with(source.files.negatives.right(160)),
		"unchanged rows retain author formatting")
	var lock := table.get_base_dir().path_join(".pattern_edit")
	DirAccess.make_dir_absolute(lock)
	_check(not book.publish(i, row, negative).is_empty(), "concurrent writer excluded")
	DirAccess.remove_absolute(lock)
	var old_index := Recognizer._index
	Recognizer._index = Recognizer.GeometryIndex.new()
	Recognizer._index.network(2, 0, 0, &"geometry.editor_unit", _unit)
	row.id = "pattern.editor_unit"
	row.geometry_rule_id = "geometry.editor_unit"
	row.priority = 120
	row.template = Book.Examples.template_of([{"kind":"line", "points":[[0,0],[1,0]]}], 5)
	result = book.publish(-1, row, negative)
	_check(result.is_empty() and book.rows.back().id == row.id and book.negatives.has(row.id),
		"new registered geometry added with its negative: %s" % str(result))
	before = FileAccess.get_file_as_string(table)
	before_cases = FileAccess.get_file_as_string(cases)
	# Force a failure after both swaps by invalidating unrelated content only
	# inside our disposable project. The old pattern and case must both return.
	var broken := FileAccess.open(scratch.path_join("data/weapons/shapes.json"), FileAccess.WRITE)
	broken.store_string("[")
	broken.close()
	row.priority = 130
	negative.strokes[0].points[1] = [5, 2]
	result = book.publish(book.rows.size() - 1, row, negative)
	_check(not result.is_empty() and FileAccess.get_file_as_string(table) == before \
		and FileAccess.get_file_as_string(cases) == before_cases and not DirAccess.dir_exists_absolute(lock),
		"failure after replacement restores both snapshots and releases lock")
	Recognizer._index = old_index


func _scene() -> void:
	var scene := Editor.instantiate()
	root.add_child(scene)
	await process_frame
	var index: int = scene.book.rows.find_custom(func(r): return r.id == "pattern.fish")
	scene._select(index)
	_check(scene._validate() and scene._match.text.contains("鱼"), "editor displays playable fish")
	scene._switch(1)
	_check(scene._match.text.contains("符合"), "editor shows the expected counterexample")
	scene._select(scene.book.rows.find_custom(func(r): return r.id == "pattern.bow"))
	_check(scene._metrics.text.contains("[1, 2, 3]"), "composite preview lists its effective stroke IDs")
	scene._priority.value += 1
	var priority: int = scene._priority.value
	_check(scene._validate() and scene._row().priority == priority, "immediate validation preserves edited priority")
	scene._select(-1)
	var board = scene._boards[0]
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = board.cell_center(Vector2i(1 if pressed else 3, 2))
		board._gui_input(event)
	_check(board.strokes.size() == 1 and board.strokes[0].points == [[1,2],[3,2]], "mouse stroke on the playable grid")
	board.undo()
	_check(board.strokes.is_empty(), "undo active page")
	scene.queue_free()
	await process_frame
