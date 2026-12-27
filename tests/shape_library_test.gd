extends SceneTree

const LIBRARY = preload("res://scenes/weapon_shape_library.tscn")
const ShapeStore = preload("res://scripts/shape_library/shape_store.gd")
const DESCRIPTION := "圆内有一段弧。\n\n变种可以拉长握柄，保留外圈。"
var library: Control
var store := ShapeStore.new()
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "--check-reopen":
		_read_after_restart.call_deferred(args[1], args[2])
	else:
		_run.call_deferred()


func _read_after_restart(directory: String, id: String) -> void:
	store.directory = directory
	await _open_library()
	var recovered := _by_id(id)
	quit(0 if _visible_cards() == 10 and _card(id) != null and recovered.get("strokes", []).size() == 3
			and recovered.get("description") == DESCRIPTION else 1)


func _run() -> void:
	# All fixtures belong to this invocation. Never open the author's live library.
	store.directory = "res://builds/qa/temp/qa-shapes-" + Crypto.new().generate_random_bytes(12).hex_encode()
	await _open_library()
	_test_drawing_area()
	_check(not _control("SourceFilter").visible, "the project library has no embedded references or extra source filter")
	var first_id := ""
	for i in 10:
		if i > 0:
			_click(_control("NewButton"))
		_click(_control("ToolLine"))
		_cell(Vector2i(i + 1, 1))
		_cell(Vector2i(1, 8))
		if i == 0:
			_click(_control("ToolCircle"))
			_cell(Vector2i(7, 7))
			_cell(Vector2i(9, 7))
			_click(_control("ToolArc"))
			_cell(Vector2i(6, 7))
			_cell(Vector2i(7, 6))
			_cell(Vector2i(8, 7))
			_click(_control("ToolErase"))
			_cell(Vector2i(9, 7))
			_check(_control("ShapeCanvas").get("strokes").size() == 2, "eraser removes only the chosen contour")
			_click(_control("UndoButton"))
			_check(_control("ShapeCanvas").get("strokes").size() == 3, "undo restores the erased circle")
		_edit("NameEdit", "草图 %02d" % i)
		_edit("TagsEdit", "收藏，混合" if i == 0 else "练习")
		if i == 0:
			_set_description(DESCRIPTION)
			var tier := _control("TierEdit") as OptionButton
			tier.select(2)
			tier.item_selected.emit(2)
		_click(_control("SaveButton"))
		await process_frame
		if i == 0:
			first_id = str(library.get("selected_id"))
	_check(store.load_all().size() == 10, "ten unregistered drawings saved through the scene")
	var original := _by_id(first_id)
	if original.is_empty():
		_check(false, "first drawing is selected on save and can be reopened")
		await _finish()
		return
	var expected: Array = original.strokes.duplicate(true)
	var tier_filter := _control("TierFilter") as OptionButton
	tier_filter.select(3)
	tier_filter.item_selected.emit(3)
	_check(original.tier == 3 and _visible_cards() == 1, "gallery filters by the persisted design tier")
	tier_filter.select(0)
	tier_filter.item_selected.emit(0)
	_check(expected.size() == 3 and expected[0].kind == "line" and expected[1].kind == "circle"
			and expected[2].kind == "arc", "disconnected line, outer circle and inner arc persist intact")
	_check(original.tags.has("收藏") and original.tags.has("混合"), "Chinese tag delimiter accepted")

	var reader_args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path(store.directory.path_join("reopen.log")),
		"--script", get_script().resource_path, "--", "--check-reopen", store.directory, first_id])
	_check(OS.execute(OS.get_executable_path(), reader_args) == 0,
			"a fresh Godot process opens the same ten local originals")
	await _reopen_library()
	_edit("SearchEdit", "草图 00")
	await process_frame
	var card := _card(first_id)
	_check(card != null and _visible_cards() == 1, "search recovers the first drawing after reopening")
	if card == null:
		await _finish()
		return
	_click(card)
	_check(library.get("selected_id") == first_id and _control("ShapeCanvas").get("strokes") == expected,
			"selecting thumbnail restores editable original strokes")
	_click(_control("DuplicateButton"))
	_check((_control("DescriptionEdit") as TextEdit).text == DESCRIPTION, "copy inherits full multiline prompt")
	_click(_control("ToolLine"))
	_cell(Vector2i(2, 10))
	_cell(Vector2i(4, 10))
	_edit("NameEdit", "第十一件")
	_click(_control("SaveButton"))
	await process_frame
	var variant_id := str(library.get("selected_id"))
	var variant := _by_id(variant_id)
	_check(variant.get("tier") == 3, "new copy inherits design tier")
	var tier_edit := _control("TierEdit") as OptionButton
	tier_edit.select(3)
	tier_edit.item_selected.emit(3)
	_click(_control("SaveButton"))
	_check(_by_id(variant_id).tier == 4 and _by_id(first_id).tier == 3, "changing only the tier moves the copy and preserves its original")
	_check(variant.get("description") == DESCRIPTION, "variant saves inherited prompt")
	_check(variant_id != first_id and store.load_all().size() == 11 and variant.get("strokes", []).size() == 4,
			"copy, draw and save creates an independent eleventh drawing")
	_check(_by_id(first_id).strokes == expected and _card(variant_id) != null,
			"original survives and newly saved variant is visible under previous search")
	_edit("NameEdit", "未保存的名字")
	_click(_control("NewButton"))
	await process_frame
	var dialog := library.find_child("DiscardDialog", true, false) as ConfirmationDialog
	_check(dialog != null and dialog.visible, "switching away from edits asks first")
	if dialog != null and dialog.visible:
		dialog.get_cancel_button().pressed.emit()
		await process_frame
	_check((_control("NameEdit") as LineEdit).text == "未保存的名字", "cancel keeps draft text")
	_edit("NameEdit", "圆弧变体")
	_edit("TagsEdit", "星标")
	_click(_control("SaveButton"))
	await process_frame
	_check(_by_id(variant_id).get("tags") == ["星标"] and _by_id(variant_id).get("name") == "圆弧变体",
			"metadata updates persist to the same entry")
	_set_description("")
	_check(not (_control("SaveButton") as Button).disabled, "description-only edit enables save")
	_click(_control("SaveButton"))
	_check(_by_id(variant_id).description == "" and _by_id(first_id).description == DESCRIPTION,
			"clearing a variant prompt preserves the original prompt")
	var filter := _control("TagFilter") as OptionButton
	for i in filter.item_count:
		if "星标" in filter.get_item_text(i):
			filter.select(i)
			filter.item_selected.emit(i)
			break
	await process_frame
	_check(_visible_cards() == 1 and _card(variant_id) != null, "tag filter finds only matching entry")

	for i in range(11, 100):
		var line := {"kind": "line", "points": [[i % 13, 0], [1, 12]]}
		if store.save_shape("", "批量 %03d" % i, [], [line]).is_empty():
			_check(false, store.last_error)
			break
	await _reopen_library()
	_check(_visible_cards() == 100, "gallery can open one hundred saved drawings")
	_edit("SearchEdit", "批量 099")
	await process_frame
	_check(_visible_cards() == 1, "search still narrows a hundred-item gallery")
	await _test_geometry_groups()
	await _test_refresh_and_conflict(first_id)
	await _test_share_drawing(first_id)
	await _test_reference_drawing(first_id)
	_test_historical_fallback(first_id)
	await _finish()


func _test_historical_fallback(id: String) -> void:
	var card := _by_id(id)
	card.tags = ["M2 规则卡", "有环图保底"]
	card.binding = {"form": "FALLBACK_HAMMER"}
	card.description = "旧正方示例。"
	var status := _control("StatusLabel") as Label
	for prefix in ["", "reference:"]:
		card.id = prefix + id
		library._open_shape(card)
		_check("环盾" in status.text and "梯形" in status.text
			and (_control("DescriptionEdit") as TextEdit).text == card.description and not library._dirty(),
			"the old square card explains today's fallback without editing either source")
	card.binding = {"form": "STICK", "pattern_id": "pattern.line"}
	library._open_shape(card)
	_check("环盾" not in status.text, "other M2 cards never inherit the square notice")


func _test_drawing_area() -> void:
	var viewport := root.get_visible_rect()
	var first := _cell_position(Vector2i.ZERO)
	var last := _cell_position(Vector2i(12, 12))
	var grid := Rect2(first, last - first)
	var step_x := first.distance_to(_cell_position(Vector2i.RIGHT))
	var step_y := first.distance_to(_cell_position(Vector2i.DOWN))
	_check(viewport.encloses(grid) and grid.size.y >= viewport.size.y * 0.65
			and is_equal_approx(step_x, step_y) and grid.size.is_equal_approx(Vector2(step_x, step_y) * 12.0),
			"the 13×13 grid has square spacing and spans at least 65% of the visible viewport height")
	var description := _control("DescriptionEdit") as TextEdit
	var gallery := _control("GalleryPanel").get_global_rect()
	var search := _control("SearchEdit") as LineEdit
	_click(description)
	_check(description.has_focus() and description.editable and description.size.y >= 3 * description.get_line_height()
			and viewport.encloses(description.get_global_rect()) and description.get_global_rect().end.x <= grid.position.x,
			"the multiline description is visible, editable and to the left of the grid")
	_click(search)
	_check(search.has_focus() and viewport.encloses(gallery) and gallery.position.x >= grid.end.x,
			"the gallery and its search field remain available to the right of the grid")
	_click(_control("ToolLine"))
	_pointer_move(first)
	_pointer_button(first, MOUSE_BUTTON_LEFT, true)
	_pointer_move(last, MOUSE_BUTTON_MASK_LEFT)
	_pointer_button(last, MOUSE_BUTTON_LEFT, false)
	var canvas := _control("ShapeCanvas")
	_check(canvas.get("strokes") == [{"kind": "line", "points": [[0, 0], [12, 12]]}],
			"a corner-to-corner drag reaches both edge grid points")
	_click(_control("UndoButton"))
	_check(canvas.get("strokes").is_empty(), "undo restores the blank drawing after the full-board drag")


func _test_geometry_groups() -> void:
	_click(_control("NewButton"))
	_click(_control("ToolLine"))
	_cell(Vector2i(1, 1))
	_cell(Vector2i(3, 1))
	_cell(Vector2i(3, 1))
	_cell(Vector2i(3, 2))
	_edit("NameEdit", "短折尺")
	_click(_control("SaveButton"))
	await process_frame
	var first := _by_id(str(library.get("selected_id")))
	var hint := _control("IdentityHint") as Label
	_check("当前原稿" in hint.text, "selected original does not match itself as a duplicate")
	var count_label := _control("Count") as Label
	var types_after_first := count_label.text.get_slice("·", 1).strip_edges()
	_edit("SearchEdit", "批量 099")
	await process_frame
	_click(_control("NewButton"))
	# Both strokes move, double in length, reverse direction and exchange order.
	_cell(Vector2i(8, 6))
	_cell(Vector2i(8, 4))
	_cell(Vector2i(8, 4))
	_cell(Vector2i(4, 4))
	_check("短折尺" in hint.text and "同形" in hint.text, "live match finds original hidden by search")
	_edit("NameEdit", "放大的折尺")
	_click(_control("SaveButton"))
	await process_frame
	var second := _by_id(str(library.get("selected_id")))
	_check(first.id != second.id and first.geometry_key == second.geometry_key and first.strokes != second.strokes,
			"distinct JSON drawings share a geometry key and keep their original coordinates and order")
	_check("102 份原稿" in count_label.text and count_label.text.get_slice("·", 1).strip_edges() == types_after_first,
			"two drawings of the same outline contribute one geometry type")
	_cell(Vector2i(2, 10))
	_cell(Vector2i(2, 12))
	_check("新形态" in hint.text, "adding a disconnected detail changes the outline")
	_click(_control("UndoButton"))
	_check("短折尺" in hint.text, "undo recovers the matching outline immediately")
	_cell(Vector2i(2, 10))
	_cell(Vector2i(2, 12))
	_click(_control("SaveButton"))
	await process_frame
	_edit("SearchEdit", "短折尺")
	await process_frame
	_click(_card(first.id))
	_check("当前原稿" in hint.text, "saving a changed outline removes its old group membership")
	_edit("SearchEdit", "")
	await process_frame
	_set_description("正在补写的描述")
	var prompt := library.find_child("DeleteDialog", true, false) as ConfirmationDialog
	await _ask_to_delete(second.id)
	_check(prompt.visible and "放大的折尺" in prompt.dialog_text and not _by_id(second.id).is_empty(),
			"right-click targets the other card and asks before deleting")
	prompt.get_cancel_button().pressed.emit()
	await process_frame
	_check(not _by_id(second.id).is_empty() and _card(second.id) != null, "cancel keeps the original and its card")
	await _ask_to_delete(second.id)
	prompt.get_ok_button().pressed.emit()
	await process_frame
	_check(_by_id(second.id).is_empty() and _card(second.id) == null and "101 份原稿" in count_label.text,
			"confirm removes the targeted file and updates the gallery")
	_check(library.get("selected_id") == first.id and (_control("DescriptionEdit") as TextEdit).text == "正在补写的描述",
			"deleting another card keeps the active unsaved prompt")
	await _ask_to_delete(first.id)
	_check("未保存" in prompt.dialog_text, "deleting the active draft identifies unsaved edits")
	prompt.get_ok_button().pressed.emit()
	await process_frame
	_check(_by_id(first.id).is_empty() and library.get("selected_id") == "" and (_control("DescriptionEdit") as TextEdit).text == "",
			"deleting the active original opens a blank draft")


func _ask_to_delete(id: String) -> void:
	var card := _card(id)
	_pointer_click(card.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await process_frame
	var menu := library.find_child("CardMenu", true, false) as PopupMenu
	_check(menu.visible, "right mouse button opens the card menu")
	var center := Vector2(menu.position) + Vector2(menu.size) * 0.5
	_pointer_click(center)
	await process_frame


func _test_refresh_and_conflict(id: String) -> void:
	_edit("SearchEdit", "握柄")
	await process_frame
	var card := _card(id)
	_check(card != null and _visible_cards() == 1, "full-text search finds a prompt across the library")
	_edit("SearchEdit", "not a match")
	_edit("SearchEdit", "握柄")
	_check(_card(id) == card, "filtering reuses the same card and thumbnail")
	_click(card)
	var old := _by_id(id)
	var external := store.save_shape(id, old.name, old.tags, old.strokes, old.revision, "另一窗口的新段落")
	_set_description("在本窗口补写的段落")
	_click(_control("SaveButton"))
	await process_frame
	var conflict := library.find_child("ConflictDialog", true, false) as ConfirmationDialog
	_check(conflict.visible and _by_id(id).description == external.description, "stale save offers recovery and preserves disk edits")
	conflict.get_cancel_button().pressed.emit()
	await process_frame
	_click(_control("RefreshButton"))
	await process_frame
	_check(conflict.visible and (_control("DescriptionEdit") as TextEdit).text == "在本窗口补写的段落",
			"refresh preserves dirty prompt until a recovery option is chosen")
	conflict.custom_action.emit(&"copy")
	await process_frame
	var copy := _by_id(library.get("selected_id"))
	_check(copy.id != id and copy.description == "在本窗口补写的段落" and _by_id(id).description == external.description,
			"save-as resolves conflict without losing either prompt")
	var refreshed := store.save_shape(copy.id, copy.name, copy.tags, copy.strokes, copy.revision, "最新磁盘版本")
	_set_description("将被放弃的草稿")
	_click(_control("SaveButton"))
	await process_frame
	conflict.get_ok_button().pressed.emit()
	await process_frame
	_check(library.get("selected_id") == copy.id and (_control("DescriptionEdit") as TextEdit).text == refreshed.description,
			"explicit disk reload restores the newest revision")
	var prompt := "短棍可以接长。\n\nM2 判定：STICK（pattern.line）"
	store.save_shape(copy.id, copy.name, ["M2 规则卡", "直线"], copy.strokes, refreshed.revision, prompt,
			{"form": "STICK", "pattern_id": "pattern.line"})
	_click(_control("RefreshButton"))
	_click(_control("DuplicateButton"))
	_click(_control("SaveButton"))
	var derived := _by_id(library.get("selected_id"))
	_check(not derived.has("binding") and derived.description == "短棍可以接长。" and derived.tags == ["直线"]
			and _by_id(copy.id).description == prompt, "copying a published rule card keeps creative text and drops formal identity")


func _test_share_drawing(id: String) -> void:
	var exporter := library.get_node("%ExportDialog") as FileDialog
	var importer := library.get_node("%ImportDialog") as FileDialog
	exporter.use_native_dialog = false
	importer.use_native_dialog = false
	var source := _by_id(id)
	source = store.save_shape(id, "回传源稿", source.tags, source.strokes, source.revision, source.description,
			{"form": "STICK", "pattern_id": "pattern.line"}, source.tier)
	_click(_control("RefreshButton"))
	_edit("SearchEdit", "回传源稿")
	await process_frame
	_click(_card(id))
	_edit("NameEdit", "朋友的圆弧与折线")
	_edit("TagsEdit", "交流，复合轮廓")
	var tier := _control("TierEdit") as OptionButton
	tier.select(3)
	tier.item_selected.emit(3)
	_set_description(DESCRIPTION)
	_click(_control("ToolLine"))
	_cell(Vector2i(3, 11))
	_cell(Vector2i(6, 11))
	var strokes: Array = _control("ShapeCanvas").get("strokes").duplicate(true)
	var path := ProjectSettings.globalize_path(store.directory) + "-回传.json"
	await _select_transfer_file("ExportButton", exporter, path)
	_check(FileAccess.file_exists(path) and _by_id(id) == source and not (_control("SaveButton") as Button).disabled,
			"exporting the unsaved strokes and prompt leaves the source revision and dirty editor intact")
	if not FileAccess.file_exists(path):
		return
	var exported = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(exported is Dictionary and exported.get("id", "") != id and not str(exported.get("id", "")).is_empty(),
			"the portable drawing has its own identity independent of the bound source")
	if not exported is Dictionary or str(exported.get("id", "")).is_empty() or exported.id == id:
		DirAccess.remove_absolute(path)
		return
	_check(not exported.has("binding") and not exported.has("shapes") and exported.get("name") == "朋友的圆弧与折线"
			and exported.get("strokes") == JSON.parse_string(JSON.stringify(strokes)) and exported.get("description") == DESCRIPTION,
			"the exported JSON contains only this drawing with its unsaved edits and no game binding")
	# The receiving library can already own a different drawing with this incoming ID.
	var collision := store.save_shape(exported.id, "同 ID 的本地作品", [], source.strokes, 0, "保留原文")
	_check(not collision.is_empty(), "a receiving-library drawing can have the exact incoming ID")
	var before_count := store.load_all().size()
	var description := _control("DescriptionEdit") as TextEdit
	var discard := library.find_child("DiscardDialog", true, false) as ConfirmationDialog
	var keep := "导入前仍在编辑的段落"
	_set_description(keep)
	var bad_path := path + ".bad.json"
	var invalid := FileAccess.open(bad_path, FileAccess.WRITE)
	var broken: Dictionary = exported.duplicate(true)
	broken.strokes = [{"kind": "line", "points": [[2, 2]]}]
	invalid.store_string(JSON.stringify(broken))
	invalid.close()
	await _select_transfer_file("ImportButton", importer, bad_path)
	_check(not discard.visible and description.text == keep and library.get("selected_id") == id
			and _control("ShapeCanvas").get("strokes") == strokes and store.load_all().size() == before_count,
			"an invalid single-shape file leaves the current unsaved drawing and library intact")
	DirAccess.remove_absolute(bad_path)
	await _select_transfer_file("ImportButton", importer, path)
	_check(discard.visible and description.text == keep, "a valid incoming drawing asks before replacing unsaved edits")
	discard.get_cancel_button().pressed.emit()
	await process_frame
	_check(library.get("selected_id") == id and description.text == keep, "canceling the import keeps all current edits")
	await _select_transfer_file("ImportButton", importer, path)
	discard.get_ok_button().pressed.emit()
	await process_frame
	_check(library.get("selected_id") == "" and not (_control("SaveButton") as Button).disabled
			and (_control("NameEdit") as LineEdit).text == "朋友的圆弧与折线" and description.text == DESCRIPTION
			and tier.selected == 3 and _control("ShapeCanvas").get("strokes") == strokes and store.load_all().size() == before_count,
			"import restores all editable content as a new draft and waits for an explicit save")
	_click(_control("SaveButton"))
	var result := _by_id(library.get("selected_id"))
	_check(not result.is_empty() and result.id != id and result.id != exported.id and not result.has("binding")
			and result.tier == 4 and result.name == "朋友的圆弧与折线" and result.tags == ["交流", "复合轮廓"]
			and result.description == DESCRIPTION and result.strokes == strokes and store.load_all().size() == before_count + 1
			and _by_id(id) == source and _by_id(exported.id) == collision,
			"saving creates an independent tier-four original without overwriting either local drawing or copying its binding")
	DirAccess.remove_absolute(path)


func _select_transfer_file(button: String, dialog: FileDialog, path: String) -> void:
	_click(_control(button))
	await process_frame
	_check(dialog.visible, "%s opens the file chooser" % button)
	dialog.current_path = path
	await process_frame
	dialog.get_ok_button().pressed.emit()
	await process_frame


func _test_reference_drawing(id: String) -> void:
	var personal := _by_id(id)
	var count_before := store.load_all().size()
	var reference := personal.duplicate(true)
	reference.description = "这段文字只在内置参考稿中。"
	reference.binding = {"form": "STICK", "pattern_id": "pattern.line"}
	var contents := JSON.stringify([reference])
	var path := ProjectSettings.globalize_path(store.directory) + "-references.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()
	await _reopen_library(path)
	var display_id := "reference:" + id
	var reference_card := _card(display_id)
	_check(reference_card != null and reference_card.get_index() == count_before and _card(id) != null
			and _visible_cards() == count_before + 1 and store.load_all().size() == count_before,
			"one reference appears after the personal gallery even when its ID and name match a local original")
	if reference_card == null:
		DirAccess.remove_absolute(path)
		return
	_edit("SearchEdit", personal.name)
	await process_frame
	_click(reference_card)
	var description := _control("DescriptionEdit") as TextEdit
	var save := _control("SaveButton") as Button
	_check(_visible_cards() == 2 and library.get("selected_id") == display_id and description.text == reference.description,
			"search shows both namesakes and opens the reference content by its own card")
	var source := _control("SourceFilter") as OptionButton
	source.select(1)
	source.item_selected.emit(1)
	_check(source.visible and _visible_cards() == 1 and _card(id) != null and not reference_card.visible,
			"personal source filter and name search exclude the reference with the same name")
	source.select(2)
	source.item_selected.emit(2)
	_check(_visible_cards() == 1 and reference_card.visible and _card(id) == null,
			"reference source filter excludes the personal drawing")
	source.select(0)
	source.item_selected.emit(0)
	await process_frame
	_pointer_click(reference_card.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await process_frame
	var menu := library.find_child("CardMenu", true, false) as PopupMenu
	var can_delete := false
	if menu.visible:
		for i in menu.item_count:
			if "删除" in menu.get_item_text(i) and not menu.is_item_disabled(i):
				can_delete = true
		menu.hide()
	_check(not can_delete and not (library.find_child("DeleteDialog", true, false) as ConfirmationDialog).visible,
			"right-clicking the reference offers no deletion even though its personal namesake is deletable")
	_click(_control("RefreshButton"))
	await process_frame
	_check(_visible_cards() == 2 and library.get("selected_id") == display_id and description.text == reference.description,
			"refresh preserves the selected reference and does not duplicate it")
	source.select(2)
	source.item_selected.emit(2)
	_set_description("直接改参考后另存的描述")
	_click(_control("ToolLine"))
	_cell(Vector2i(1, 10))
	_cell(Vector2i(3, 11))
	_check(save.text == "另存为新稿" and not save.disabled, "editing a reference offers to save a new personal drawing")
	_click(save)
	var saved := _by_id(library.get("selected_id"))
	_check(source.selected == 0 and _card(saved.get("id", "")) != null,
			"saving from the reference view reveals the new personal card")
	_check(not saved.is_empty() and saved.id != id and saved.name == personal.name and not saved.has("binding")
			and saved.description == "直接改参考后另存的描述" and saved.strokes.size() == reference.strokes.size() + 1
			and _by_id(id) == personal and store.load_all().size() == count_before + 1,
			"save-as preserves the edited strokes under a fresh ID, alongside the matching personal original")
	_edit("SearchEdit", personal.name)
	await process_frame
	_click(_card(display_id))
	_click(_control("DuplicateButton"))
	_check(library.get("selected_id") == "" and description.text == reference.description
			and _control("ShapeCanvas").get("strokes") == reference.strokes,
			"duplicating the reference starts with its own unmodified strokes and prompt")
	_edit("NameEdit", personal.name)
	_click(save)
	var copy := _by_id(library.get("selected_id"))
	_check(not copy.is_empty() and copy.id != id and copy.id != saved.get("id") and not copy.has("binding")
			and copy.name == personal.name and copy.strokes == reference.strokes and _by_id(id) == personal,
			"the duplicate may share the same name without replacing the original or its previous variation")
	await _reopen_library(path)
	_check(_visible_cards() == count_before + 3 and _card(display_id) != null and _card(id) != null
			and store.load_all().size() == count_before + 2 and FileAccess.get_file_as_string(path) == contents,
			"reopening displays the single unchanged reference and both persisted personal copies")
	DirAccess.remove_absolute(path)


func _open_library(reference_path: String = "") -> void:
	library = LIBRARY.instantiate()
	library.set("library_directory", store.directory)
	if not reference_path.is_empty():
		library.set("reference_path", reference_path)
	root.add_child(library)
	current_scene = library
	await process_frame
	await process_frame


func _reopen_library(reference_path: String = "") -> void:
	library.queue_free()
	await process_frame
	await _open_library(reference_path)


func _control(node_name: String) -> Control:
	return library.find_child(node_name, true, false) as Control


func _edit(node_name: String, value: String) -> void:
	var field := _control(node_name) as LineEdit
	field.text = value
	field.text_changed.emit(value)


func _set_description(value: String) -> void:
	var field := _control("DescriptionEdit") as TextEdit
	field.text = value
	field.text_changed.emit()


func _click(control: Control) -> void:
	_pointer_click(control.get_global_rect().get_center())


func _cell(point: Vector2i) -> void:
	_pointer_click(_cell_position(point))


func _cell_position(point: Vector2i) -> Vector2:
	var canvas := _control("ShapeCanvas")
	var local_position: Vector2 = canvas.call("cell_center", point)
	return canvas.get_global_transform_with_canvas() * local_position


func _pointer_click(position: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_pointer_move(position)
	_pointer_button(position, button, true)
	_pointer_button(position, button, false)


func _pointer_move(position: Vector2, mask: MouseButtonMask = 0) -> void:
	var move := InputEventMouseMotion.new()
	move.position = position
	move.global_position = position
	move.button_mask = mask
	root.push_input(move, true)


func _pointer_button(position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = position
	event.global_position = position
	event.pressed = pressed
	root.push_input(event, true)


func _by_id(id: String) -> Dictionary:
	for shape: Dictionary in store.load_all():
		if shape.id == id:
			return shape
	return {}


func _card(id: String) -> Button:
	for child in _control("Gallery").get_children():
		if child is Button and child.visible and child.get_meta("shape_id", "") == id:
			return child as Button
	return null


func _visible_cards() -> int:
	var count: int = 0
	for child in _control("Gallery").get_children():
		if child is Button and child.visible:
			count += 1
	return count


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _finish() -> void:
	library.queue_free()
	await process_frame
	var directory := DirAccess.open(store.directory)
	if directory != null:
		for file in directory.get_files():
			directory.remove(file)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(store.directory))
	print("INK SHAPE LIBRARY %s (%d assertions)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(0 if failures == 0 else 1)
