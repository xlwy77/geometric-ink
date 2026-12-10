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
const CARD_MIN_WIDTH := 112

@export var library_directory: String = "res://design/weapon_shapes"

@onready var canvas: ShapeCanvas = %ShapeCanvas
@onready var name_edit: LineEdit = %NameEdit
@onready var tags_edit: LineEdit = %TagsEdit
@onready var description_edit: TextEdit = %DescriptionEdit
@onready var search: LineEdit = %SearchEdit
@onready var tags_filter: OptionButton = %TagFilter
@onready var gallery: GridContainer = %Gallery
@onready var scroll: ScrollContainer = %GalleryScroll
@onready var dialog: ConfirmationDialog = %DiscardDialog
@onready var card_menu: PopupMenu = %CardMenu
@onready var delete_dialog: ConfirmationDialog = %DeleteDialog
@onready var tools: Dictionary = {
	"line": %ToolLine, "circle": %ToolCircle, "arc": %ToolArc, "erase": %ToolErase,
}

var selected_id := ""
var store := ShapeStore.new()
var _items: Array = []
var _shape_groups: Dictionary[String, Array] = {}
var _original: Dictionary = {}
var _delete_target: Dictionary = {}
var _pending := Callable()
var _save_then_continue: Button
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
	store.directory = library_directory
	_items = store.load_all()
	_index_shapes()
	var load_error := store.last_error
	var tool_group := ButtonGroup.new()
	for kind: String in tools:
		var button: Button = tools[kind]
		button.button_group = tool_group
		button.pressed.connect(canvas.set_tool.bind(kind))
	%UndoButton.pressed.connect(canvas.undo)
	%NewButton.pressed.connect(_new_draft)
	%DuplicateButton.pressed.connect(_duplicate_draft)
	%SaveButton.pressed.connect(_save)
	%FolderButton.pressed.connect(_open_folder)
	canvas.strokes_changed.connect(_refresh_draft_state)
	canvas.strokes_changed.connect(_refresh_identity)
	canvas.hint_changed.connect(func(message: String): %Hint.text = message)
	name_edit.text_changed.connect(func(_value: String): _refresh_draft_state())
	tags_edit.text_changed.connect(func(_value: String): _refresh_draft_state())
	description_edit.text_changed.connect(_refresh_draft_state)
	search.text_changed.connect(func(_value: String): _render_gallery())
	tags_filter.item_selected.connect(func(_index: int): _render_gallery())
	scroll.resized.connect(_size_gallery)
	_save_then_continue = dialog.add_button("保存并继续", false, "save")
	dialog.confirmed.connect(_finish_pending)
	dialog.canceled.connect(func(): _pending = Callable())
	dialog.custom_action.connect(_on_dialog_action)
	card_menu.add_item("删除原稿…")
	card_menu.id_pressed.connect(_ask_delete)
	delete_dialog.confirmed.connect(_delete_confirmed)
	delete_dialog.canceled.connect(func(): _delete_target = {})
	_set_filter_options()
	_open_shape({})
	_render_gallery()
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
	tags_filter.add_theme_stylebox_override(&"normal", field)
	tags_filter.add_theme_stylebox_override(&"hover", Ink.box(Color("#e8efdf"), ACCENT))
	tags_filter.add_theme_stylebox_override(&"pressed", Ink.box(Color("#e0e9d8"), ACCENT))
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		tags_filter.add_theme_color_override(key, DARK)
	tags_filter.add_theme_color_override(&"font_disabled_color", MUTED)
	for popup: PopupMenu in [tags_filter.get_popup(), card_menu]:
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
	for prompt: ConfirmationDialog in [dialog, delete_dialog]:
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
	if not is_node_ready() or dialog.visible or delete_dialog.visible or card_menu.visible or not event is InputEventKey:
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
		or _tag_values() != _original.get("tags", [])
		or description_edit.text != _original.get("description", "")
		or canvas.strokes != _original.get("strokes", []))


func _refresh_draft_state() -> void:
	var dirty := _dirty()
	%SaveButton.disabled = canvas.strokes.is_empty() or not dirty
	%SaveButton.text = "保存入库" if selected_id.is_empty() else "保存修改"
	%DuplicateButton.disabled = canvas.strokes.is_empty()
	if dirty:
		%DraftState.text = "● 待保存"
		%DraftState.add_theme_color_override(&"font_color", Color("#994725"))
	else:
		%DraftState.text = "空白草图" if selected_id.is_empty() else "已保存"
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
			others.append(_display_name(shape))
	if others.is_empty():
		label.text = "已收录 · 当前原稿"
		return
	label.text = "同形原稿：" + "、".join(others.slice(0, 2))
	if others.size() > 2:
		label.text += " 等 %d 份" % others.size()
	label.tooltip_text = "同形原稿：\n" + "\n".join(others)


func _status(message: String, is_error: bool = false) -> void:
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


func _open_shape(shape: Dictionary) -> void:
	_original = shape
	selected_id = shape.get("id", "")
	name_edit.text = shape.get("name", "")
	tags_edit.text = "，".join(shape.get("tags", []))
	description_edit.text = shape.get("description", "")
	canvas.set_strokes(shape.get("strokes", []))
	_refresh_draft_state()
	_refresh_identity()
	_mark_selected()
	_status("存放位置  " + store.directory)


func _duplicate_draft() -> void:
	if canvas.strokes.is_empty():
		return
	# All edits, including unsaved edits, move into the independent copy.
	selected_id = ""
	_original = {}
	var title := name_edit.text.strip_edges()
	name_edit.text = (title if not title.is_empty() else "未命名形态") + " · 变体"
	canvas.set_strokes(canvas.strokes)
	_refresh_draft_state()
	_refresh_identity()
	_mark_selected()
	_status("已准备独立副本。可以继续改画，保存后会新增一张卡片。")


func _choose(shape: Dictionary) -> void:
	if shape.id != selected_id:
		_request_switch(_open_shape.bind(shape))
	_mark_selected()


func _request_switch(action: Callable) -> void:
	if dialog.visible or delete_dialog.visible:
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
	if not _dirty() and not selected_id.is_empty():
		return true
	var saved := store.save_shape(selected_id, name_edit.text, _tag_values(), canvas.strokes,
			int(_original.get("revision", 0)), description_edit.text)
	if saved.is_empty():
		_status(store.last_error, true)
		return false
	# The saved row belongs at the top even if another row has the same timestamp.
	for i in _items.size():
		if _items[i].id == saved.id:
			_items.remove_at(i)
			break
	_items.push_front(saved)
	_index_shapes()
	search.clear()
	_set_filter_options()
	_open_shape(saved)
	_render_gallery()
	scroll.set_deferred("scroll_vertical", 0)
	_status("已保存「%s」，图墙已选中这份原稿。" % _display_name(saved))
	return true


func _set_filter_options(preferred_tag: String = "") -> void:
	var labels: Array[String] = []
	for item: Dictionary in _items:
		for tag: String in item.tags:
			if not labels.has(tag):
				labels.append(tag)
	labels.sort()
	tags_filter.clear()
	tags_filter.add_item("全部标签")
	for label in labels:
		tags_filter.add_item(label)
	tags_filter.select(labels.find(preferred_tag) + 1)


func _display_name(shape: Dictionary) -> String:
	var title: String = shape.name
	return title if not title.is_empty() else "未命名 · " + str(shape.id).right(5)


func _render_gallery() -> void:
	for card in gallery.get_children():
		gallery.remove_child(card)
		card.queue_free()
	var query := search.text.strip_edges().to_lower()
	var tag := tags_filter.get_item_text(tags_filter.selected) if tags_filter.selected > 0 else ""
	for shape: Dictionary in _items:
		if not tag.is_empty() and not shape.tags.has(tag):
			continue
		if not query.is_empty() and not _display_name(shape).to_lower().contains(query):
			continue
		_add_card(shape)
	var total := gallery.get_child_count()
	if query.is_empty() and tag.is_empty():
		%Count.text = "%d 份原稿 · %d 种形态" % [_items.size(), _shape_groups.size()]
	else:
		%Count.text = "显示 %d / %d 份原稿 · 全库 %d 种形态" % [total, _items.size(), _shape_groups.size()]
	%Empty.visible = total == 0
	%Empty.text = "尚未收录形态\n在左侧画出第一件，再点击「保存入库」。" if _items.is_empty() else "没有匹配的形态\n可以修改名称搜索或选择其他标签。"
	scroll.visible = total > 0
	_size_gallery()
	_mark_selected()


func _size_gallery() -> void:
	var width := scroll.size.x - scroll.get_v_scroll_bar().get_combined_minimum_size().x
	gallery.columns = maxi(1, floori((width + 7.0) / (CARD_MIN_WIDTH + 7.0)))


func _add_card(shape: Dictionary) -> void:
	var card := Button.new()
	card.custom_minimum_size = Vector2(CARD_MIN_WIDTH, 112)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.toggle_mode = true
	card.set_meta("shape_id", shape.id)
	card.accessibility_name = _display_name(shape)
	card.tooltip_text = _display_name(shape)
	if not shape.tags.is_empty():
		card.tooltip_text += "\n" + " · ".join(shape.tags)
	card.tooltip_text += "\n右键管理原稿"
	card.add_theme_stylebox_override(&"pressed", Ink.box(Color("#e6eedf"), ACCENT, 2))
	card.pressed.connect(_choose.bind(shape))
	card.gui_input.connect(_card_input.bind(shape))
	gallery.add_child(card)
	var stack := VBoxContainer.new()
	card.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.offset_left = 6
	stack.offset_right = -6
	stack.offset_top = 5
	stack.offset_bottom = -5
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var miniature := ShapeCanvas.new()
	miniature.set_thumbnail_mode(true)
	miniature.set_strokes(shape.strokes)
	miniature.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(miniature)
	var caption := Label.new()
	caption.text = _display_name(shape)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override(&"font_size", 14)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(caption)


func _mark_selected() -> void:
	for card: Button in gallery.get_children():
		card.set_pressed_no_signal(card.get_meta("shape_id") == selected_id)


func _card_input(event: InputEvent, shape: Dictionary) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_delete_target = shape
		get_viewport().set_input_as_handled()
		var position_in_window: Vector2 = event.global_position
		if not card_menu.is_embedded():
			position_in_window = get_viewport().get_final_transform() * position_in_window
		card_menu.popup_on_parent(Rect2i(Vector2i(position_in_window), Vector2i.ZERO))


func _ask_delete(_menu_id: int) -> void:
	if _delete_target.is_empty():
		return
	delete_dialog.dialog_text = "确定删除「%s」？原稿文件及其中的武器描述将被永久删除。" % _display_name(_delete_target)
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
		_status(store.last_error, true)
		return
	_items.erase(target)
	_index_shapes()
	_set_filter_options(tags_filter.get_item_text(tags_filter.selected))
	if selected_id == target.id:
		_open_shape({})
	else:
		_refresh_identity()
	_render_gallery()
	_status("已删除「%s」。" % _display_name(target))
