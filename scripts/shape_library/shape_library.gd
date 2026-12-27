extends Control

const ShapeCanvas = preload("res://scripts/shape_library/shape_canvas.gd")
const ShapeIdentity = preload("res://scripts/shape_library/shape_identity.gd")
const ShapeStore = preload("res://scripts/shape_library/shape_store.gd")
const Ink = preload("res://scripts/ui/ink_type.gd")
const ACCENT := Color("#255c47")
const DARK := Color("#27372f")
const MUTED := Color("#536255")
const PAPER := Color("#fffdf4")
const EDGE := Color("#c5c6b6")
const ERROR := Color("#943e32")
const ShapeGallery = preload("res://scripts/shape_library/shape_gallery.gd")

@export var library_directory: String = "res://design/weapon_shapes"
var reference_path := "res://reference_shapes.json" if OS.has_feature("shape_library") else ""

@onready var canvas: ShapeCanvas = %ShapeCanvas
@onready var name_edit: LineEdit = %NameEdit
@onready var tags_edit: LineEdit = %TagsEdit
@onready var description_edit: TextEdit = %DescriptionEdit
@onready var search: LineEdit = %SearchEdit
@onready var tags_filter: OptionButton = %TagFilter
@onready var tier_edit: OptionButton = %TierEdit
@onready var browser: ShapeGallery = %Browser
@onready var import_dialog: FileDialog = %ImportDialog
@onready var export_dialog: FileDialog = %ExportDialog
@onready var conflict_dialog: ConfirmationDialog = %ConflictDialog
@onready var dialog: ConfirmationDialog = %DiscardDialog
@onready var card_menu: PopupMenu = %CardMenu
@onready var delete_dialog: ConfirmationDialog = %DeleteDialog
@onready var tools: Dictionary = {
	"line": %ToolLine, "circle": %ToolCircle, "arc": %ToolArc, "erase": %ToolErase,
}

var selected_id := ""
var store := ShapeStore.new()
var _references: Array = []
var _items: Array = []
var _shape_groups: Dictionary[String, Array] = {}
var _original: Dictionary = {}
var _delete_target: Dictionary = {}
var _pending := Callable()
var _save_then_continue: Button
var _conflict_copy: Button
var _hosts_window := false
var _previous_auto_quit := true
var _previous_content_size: Vector2i


func _ready() -> void:
	_apply_theme()
	_hosts_window = get_parent() == get_tree().root
	if _hosts_window:
		get_window().title = "武器形态库 · 几何墨迹"
		_previous_content_size = get_window().content_scale_size
		get_window().content_scale_size = Vector2i(1600, 900)
		_previous_auto_quit = get_tree().auto_accept_quit
		get_tree().auto_accept_quit = false
	store.directory = "user://weapon_shapes" if OS.has_feature("shape_library") else library_directory
	for tier_name: String in ShapeStore.TIERS:
		tier_edit.add_item(tier_name)
	tier_edit.item_selected.connect(func(_index: int): _refresh_draft_state())
	_items = store.load_all()
	var load_error := store.last_error
	if not reference_path.is_empty():
		_references = store.load_references(reference_path)
		if not store.last_error.is_empty():
			push_error(store.last_error)
			load_error = (load_error + " " + store.last_error).strip_edges()
		_items.append_array(_references)
	_index_shapes()
	var tool_group := ButtonGroup.new()
	for kind: String in tools:
		var button: Button = tools[kind]
		button.button_group = tool_group
		button.pressed.connect(canvas.set_tool.bind(kind))
	%UndoButton.pressed.connect(canvas.undo)
	%NewButton.pressed.connect(_new_draft)
	%DuplicateButton.pressed.connect(_duplicate_draft)
	%SaveButton.pressed.connect(_save)
	%ImportButton.pressed.connect(_select_import)
	%ExportButton.pressed.connect(_select_export)
	import_dialog.file_selected.connect(_import_file)
	export_dialog.file_selected.connect(_export_file)
	var desktop := OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	if DirAccess.dir_exists_absolute(desktop):
		import_dialog.current_dir = desktop
		export_dialog.current_dir = desktop
	%FolderButton.pressed.connect(_open_folder)
	canvas.strokes_changed.connect(_refresh_draft_state)
	canvas.strokes_changed.connect(_refresh_identity)
	canvas.hint_changed.connect(func(message: String): %Hint.text = message)
	name_edit.text_changed.connect(func(_value: String): _refresh_draft_state())
	tags_edit.text_changed.connect(func(_value: String): _refresh_draft_state())
	description_edit.text_changed.connect(_refresh_draft_state)
	browser.shape_chosen.connect(_choose)
	browser.card_input.connect(_card_input)
	%RefreshButton.pressed.connect(_refresh_from_disk)
	conflict_dialog.confirmed.connect(_refresh_from_disk.bind(true))
	_conflict_copy = conflict_dialog.add_button("另存我的副本", false, "copy")
	conflict_dialog.custom_action.connect(_save_conflict_copy)
	_save_then_continue = dialog.add_button("保存并继续", false, "save")
	dialog.confirmed.connect(_finish_pending)
	dialog.canceled.connect(func(): _pending = Callable())
	dialog.custom_action.connect(_on_dialog_action)
	card_menu.add_item("删除原稿…")
	card_menu.id_pressed.connect(_ask_delete)
	delete_dialog.confirmed.connect(_delete_confirmed)
	delete_dialog.canceled.connect(func(): _delete_target = {})
	browser.show_items(_items, _shape_groups.size())
	_open_shape({})
	if not load_error.is_empty():
		_status(load_error, true)


func _apply_theme() -> void:
	theme = Ink.theme().duplicate()
	var panel := Ink.box(PAPER, EDGE, 1, 8)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	for node: PanelContainer in [%EditorPanel, %GalleryPanel]:
		node.add_theme_stylebox_override(&"panel", panel)
	var field := Ink.box(Color("#fffef9"), EDGE, 1, 5)
	var focus := Ink.box(Color.TRANSPARENT, ACCENT, 2, 5)
	for input: Control in [name_edit, tags_edit, description_edit, search]:
		input.add_theme_stylebox_override(&"normal", field)
		input.add_theme_stylebox_override(&"focus", focus)
		input.add_theme_color_override(&"font_color", DARK)
		input.add_theme_color_override(&"font_placeholder_color", MUTED)
		input.add_theme_color_override(&"caret_color", ACCENT)
		input.add_theme_color_override(&"selection_color", Color("#426b57"))
	for selector: OptionButton in [tier_edit, %TierFilter, %SourceFilter, tags_filter]:
		selector.add_theme_stylebox_override(&"normal", field)
		selector.add_theme_stylebox_override(&"hover", Ink.box(Color("#e8efdf"), ACCENT))
		selector.add_theme_stylebox_override(&"pressed", Ink.box(Color("#e0e9d8"), ACCENT))
		for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
			selector.add_theme_color_override(key, DARK)
		selector.add_theme_color_override(&"font_disabled_color", MUTED)
	for popup: PopupMenu in [tier_edit.get_popup(), %TierFilter.get_popup(), %SourceFilter.get_popup(), tags_filter.get_popup(), card_menu]:
		popup.add_theme_stylebox_override(&"panel", Ink.box(PAPER, EDGE))
		popup.add_theme_stylebox_override(&"hover", Ink.box(Color("#dee9d9"), ACCENT))
		popup.add_theme_color_override(&"font_color", DARK)
		popup.add_theme_color_override(&"font_hover_color", DARK)
	for state in [&"normal", &"hover", &"pressed"]:
		var fill := Color("#2d634e") if state == &"normal" else Color("#214c3b")
		%SaveButton.add_theme_stylebox_override(state, Ink.box(fill, fill))
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		%SaveButton.add_theme_color_override(key, Color.WHITE)
	for label: Label in [%Hint, %DraftState, %Count, %Empty]:
		label.add_theme_color_override(&"font_color", MUTED)
	for prompt: ConfirmationDialog in [dialog, delete_dialog, conflict_dialog]:
		prompt.add_theme_stylebox_override(&"panel", panel)
		prompt.get_label().add_theme_color_override(&"font_color", DARK)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _hosts_window and is_node_ready():
		_request_switch(get_tree().quit)


func _exit_tree() -> void:
	if _hosts_window:
		get_window().content_scale_size = _previous_content_size
		get_tree().auto_accept_quit = _previous_auto_quit


func _input(event: InputEvent) -> void:
	if not is_node_ready() or dialog.visible or delete_dialog.visible or conflict_dialog.visible or card_menu.visible or not event is InputEventKey:
		return
	if import_dialog.visible or export_dialog.visible:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.alt_pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var editing_text := focus is LineEdit or focus is TextEdit
	if key.is_command_or_control_pressed():
		match key.keycode:
			KEY_S: _save()
			KEY_N: _new_draft()
			KEY_D: _duplicate_draft()
			KEY_F:
				search.grab_focus()
				search.select_all()
			KEY_Z:
				if editing_text:
					return
				canvas.undo()
			_: return
	elif not editing_text:
		var kind: String
		match key.keycode:
			KEY_1: kind = "line"
			KEY_2: kind = "circle"
			KEY_3: kind = "arc"
			KEY_4: kind = "erase"
			KEY_ESCAPE: canvas.cancel_pending()
			_: return
		if not kind.is_empty():
			tools[kind].button_pressed = true
			canvas.set_tool(kind)
	else:
		return
	get_viewport().set_input_as_handled()


func _tag_values() -> Array:
	var result: Array = []
	var text := tags_edit.text.replace("，", ",").replace("、", ",")
	for raw in text.split(",", false):
		var tag := raw.strip_edges()
		if not tag.is_empty() and not result.has(tag):
			result.append(tag)
	return result


func _dirty() -> bool:
	return (name_edit.text.strip_edges() != _original.get("name", "")
		or tier_edit.selected + 1 != _original.get("tier", 1)
		or _tag_values() != _original.get("tags", [])
		or description_edit.text != _original.get("description", "")
		or canvas.strokes != _original.get("strokes", []))


func _refresh_draft_state() -> void:
	var dirty := _dirty()
	var reference := ShapeStore.is_reference(_original)
	var needs_tier := not _original.is_empty() and not _original.has("tier")
	%SaveButton.disabled = canvas.strokes.is_empty() or (not dirty and not needs_tier)
	%SaveButton.text = "保存入库" if selected_id.is_empty() else "保存修改"
	if reference:
		%SaveButton.text = "另存为新稿"
	elif needs_tier:
		%SaveButton.text = "保存到所选分册"
	%DuplicateButton.disabled = canvas.strokes.is_empty()
	%ExportButton.disabled = canvas.strokes.is_empty()
	if dirty:
		%DraftState.text = "● 待保存"
		%DraftState.add_theme_color_override(&"font_color", Color("#994725"))
	else:
		%DraftState.text = "空白草图" if selected_id.is_empty() else "已保存"
		if reference:
			%DraftState.text = "内置参考"
		%DraftState.add_theme_color_override(&"font_color", MUTED)


func _index_shapes() -> void:
	_shape_groups.clear()
	for shape: Dictionary in _items:
		var group: Array = _shape_groups.get_or_add(shape.geometry_key, [])
		group.append(shape)


func _refresh_identity() -> void:
	var key := ShapeIdentity.key(canvas.strokes)
	var label: Label = %IdentityHint
	label.tooltip_text = ""
	if key.is_empty():
		label.text = "画出轮廓后可与全库比对"
		return
	var group: Array = _shape_groups.get(key, [])
	if group.is_empty():
		label.text = "新形态 · 库中还没有这种轮廓"
		return
	var others := PackedStringArray()
	for shape: Dictionary in group:
		if shape.id != selected_id:
			others.append(ShapeGallery.display_name(shape))
	if others.is_empty():
		label.text = "已收录 · 当前原稿"
		return
	label.text = "同形原稿：" + "、".join(others.slice(0, 2))
	if others.size() > 2:
		label.text += " 等 %d 份" % others.size()
	label.tooltip_text = "同形原稿：\n" + "\n".join(others)


func _status(message: String, is_error: bool = false) -> void:
	# The M2 card is preserved in both the project and the standalone
	# references. Clarify its old fallback without loading the game catalog.
	if not is_error and "M2 规则卡" in _original.get("tags", []) \
			and _original.get("binding", {}).get("form") == "FALLBACK_HAMMER":
		message += "\nM2 历史示例。现在正方形会生成环盾，想画不规则重锤可试试只有一条斜边的梯形。"
	%StatusLabel.text = message
	%StatusLabel.tooltip_text = message
	%StatusLabel.add_theme_color_override(&"font_color", ERROR if is_error else MUTED)


func _new_draft() -> void:
	_request_switch(_open_shape.bind({}))


func _open_folder() -> void:
	var folder := ProjectSettings.globalize_path(store.directory)
	var error := OS.shell_open(folder)
	if error != OK:
		_status("无法打开文件夹：%s（%s）" % [folder, error_string(error)], true)


func _select_export() -> void:
	var title := name_edit.text.strip_edges().validate_filename().left(60)
	export_dialog.current_file = "几何墨迹-" + (title if not title.is_empty() else "未命名形态") + ".json"
	export_dialog.popup_centered_ratio(0.7)


func _export_file(path: String) -> void:
	if not store.export_shape(path, name_edit.text, _tag_values(), canvas.strokes, description_edit.text, tier_edit.selected + 1):
		_status(store.last_error, true)
		return
	_status("已导出到 %s，可将这个 JSON 发给对方。" % path)


func _select_import() -> void:
	import_dialog.popup_centered_ratio(0.7)


func _import_file(path: String) -> void:
	var draft := store.import_draft(path)
	if draft.is_empty():
		_status(store.last_error, true)
		return
	_request_switch(_show_import.bind(draft))


func _show_import(draft: Dictionary) -> void:
	_open_shape(draft)
	_status("已载入分享的原稿。检查后点击「保存入库」，会新增一份独立原稿。")


func _open_shape(shape: Dictionary) -> void:
	selected_id = shape.get("id", "")
	_original = shape if not selected_id.is_empty() else {}
	tier_edit.select(int(shape.get("tier", 1)) - 1)
	name_edit.text = shape.get("name", "")
	tags_edit.text = "，".join(shape.get("tags", []))
	description_edit.text = shape.get("description", "")
	canvas.set_strokes(shape.get("strokes", []))
	_refresh_draft_state()
	_refresh_identity()
	browser.select_shape(selected_id)
	if ShapeStore.is_reference(shape):
		_status("内置参考可直接改画，保存时会新增个人作品。也可点「复制改画」创建变体。")
	elif not _references.is_empty():
		_status("点图墙上的「参考」卡片查看原稿。个人作品保存在本机，可点「导出 JSON」分享。")
	else:
		_status("存放位置  " + store.directory)


func _duplicate_draft() -> void:
	if canvas.strokes.is_empty():
		return
	# All edits, including unsaved edits, move into the independent copy.
	var binding: Dictionary = _original.get("binding", {})
	if not binding.is_empty():
		# 3.1 rule cards also carried their binding as a generated final paragraph.
		var suffix := "\n\nM2 判定：" + str(binding.form)
		if binding.has("pattern_id"):
			suffix += "（%s）" % binding.pattern_id
		description_edit.text = description_edit.text.trim_suffix(suffix)
		var tags := _tag_values()
		tags.erase("M2 规则卡")
		tags_edit.text = "，".join(tags)
	selected_id = ""
	_original = {}
	var title := name_edit.text.strip_edges()
	name_edit.text = (title if not title.is_empty() else "未命名形态") + " · 变体"
	canvas.set_strokes(canvas.strokes)
	_refresh_draft_state()
	_refresh_identity()
	browser.select_shape(selected_id)
	_status("已准备独立副本。可以继续改画，保存后会新增一张卡片。")


func _choose(shape: Dictionary) -> void:
	if shape.id != selected_id:
		_request_switch(_open_shape.bind(shape))
	browser.select_shape(selected_id)


func _request_switch(action: Callable) -> void:
	if dialog.visible or delete_dialog.visible or conflict_dialog.visible:
		return
	if not _dirty():
		action.call()
		return
	_pending = action
	_save_then_continue.disabled = canvas.strokes.is_empty()
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus()


func _finish_pending() -> void:
	var action := _pending
	_pending = Callable()
	if action.is_valid():
		action.call()


func _on_dialog_action(action: StringName) -> void:
	if action != &"save":
		return
	dialog.hide()
	if _save():
		_finish_pending()
	else:
		_pending = Callable()


func _save() -> bool:
	if not _dirty() and not selected_id.is_empty() and _original.has("tier"):
		return true
	var target := {} if ShapeStore.is_reference(_original) else _original
	var saved := store.save_shape(target.get("id", ""), name_edit.text, _tag_values(), canvas.strokes,
			int(target.get("revision", 0)), description_edit.text, null, tier_edit.selected + 1)
	if saved.is_empty():
		_status(store.last_error, true)
		if store.last_conflict:
			_show_conflict()
		return false
	# The saved row belongs at the top even if another row has the same timestamp.
	for i in _items.size():
		if _items[i].id == saved.id:
			_items.remove_at(i)
			break
	_items.push_front(saved)
	_index_shapes()
	browser.show_items(_items, _shape_groups.size(), true)
	_open_shape(saved)
	_status("已保存「%s」。要分享这份原稿，请点「导出 JSON」。" % ShapeGallery.display_name(saved))
	return true


func _refresh_from_disk(replace_local := false) -> void:
	var preserve_draft := _dirty() and not replace_local
	var refreshed := store.load_all()
	var load_error := store.last_error
	if refreshed.is_empty() and not load_error.is_empty():
		_status(load_error, true)
		return
	_items = refreshed
	_items.append_array(_references)
	_index_shapes()
	browser.show_items(_items, _shape_groups.size())
	var latest := {}
	for item: Dictionary in _items:
		if item.id == selected_id:
			latest = item
			break
	if not load_error.is_empty() and latest.is_empty():
		_refresh_identity()
		_status(load_error, true)
		return
	if preserve_draft:
		_refresh_identity()
		if not selected_id.is_empty() and latest != _original:
			_show_conflict()
	else:
		_open_shape(latest)
	browser.select_shape(selected_id)
	_status("已从磁盘刷新图墙。" if load_error.is_empty() else load_error, not load_error.is_empty())


func _show_conflict() -> void:
	_conflict_copy.disabled = canvas.strokes.is_empty()
	conflict_dialog.popup_centered()
	conflict_dialog.get_cancel_button().grab_focus()


func _save_conflict_copy(action: StringName) -> void:
	if action == &"copy":
		conflict_dialog.hide()
		_duplicate_draft()
		if _save():
			_refresh_from_disk()


func _card_input(event: InputEvent, shape: Dictionary) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		get_viewport().set_input_as_handled()
		if ShapeStore.is_reference(shape):
			_delete_target = {}
			_status("内置参考会一直保留。打开后点「复制改画」即可设计自己的变体。")
			return
		_delete_target = shape
		var position_in_window: Vector2 = event.global_position
		if not card_menu.is_embedded():
			position_in_window = get_viewport().get_final_transform() * position_in_window
		card_menu.popup_on_parent(Rect2i(Vector2i(position_in_window), Vector2i.ZERO))


func _ask_delete(_menu_id: int) -> void:
	if _delete_target.is_empty():
		return
	delete_dialog.dialog_text = "确定删除「%s」？这份原稿的笔画和武器描述将被永久删除。" % ShapeGallery.display_name(_delete_target)
	if _delete_target.id == selected_id and _dirty():
		delete_dialog.dialog_text += "\n当前原稿还有未保存的修改，删除后也会丢失。"
	delete_dialog.popup_centered()
	delete_dialog.get_cancel_button().grab_focus()


func _delete_confirmed() -> void:
	var target := _delete_target
	_delete_target = {}
	if target.is_empty():
		return
	if not store.delete_shape(target.id, target.revision):
		var message := store.last_error
		if store.last_conflict:
			_refresh_from_disk()
		_status(message, true)
		return
	_items.erase(target)
	_index_shapes()
	browser.show_items(_items, _shape_groups.size())
	if selected_id == target.id:
		_open_shape({})
	else:
		_refresh_identity()
	_status("已删除「%s」。" % ShapeGallery.display_name(target))
