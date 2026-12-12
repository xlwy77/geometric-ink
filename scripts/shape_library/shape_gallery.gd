extends VBoxContainer

signal shape_chosen(shape: Dictionary)
signal card_input(event: InputEvent, shape: Dictionary)

const ShapeCanvas = preload("res://scripts/shape_library/shape_canvas.gd")
const ShapeStore = preload("res://scripts/shape_library/shape_store.gd")
const Ink = preload("res://scripts/ui/ink_type.gd")
const CARD_MIN_WIDTH := 112
enum Source { ALL, PERSONAL, REFERENCE }

@onready var gallery: GridContainer = %Gallery
@onready var search: LineEdit = %SearchEdit
@onready var tags_filter: OptionButton = %TagFilter
@onready var tier_filter: OptionButton = %TierFilter
@onready var source_filter: OptionButton = %SourceFilter
@onready var scroll: ScrollContainer = %GalleryScroll
var _cards: Dictionary[String, Button] = {}
var _shape_count := 0


func _ready() -> void:
	source_filter.add_item("全部作品", Source.ALL)
	source_filter.add_item("个人作品", Source.PERSONAL)
	source_filter.add_item("内置参考", Source.REFERENCE)
	source_filter.item_selected.connect(func(_index: int): _filter())
	tier_filter.add_item("全部分册")
	for tier_name: String in ShapeStore.TIERS:
		tier_filter.add_item(tier_name)
	tier_filter.item_selected.connect(func(_index: int): _filter())
	search.text_changed.connect(func(_value: String): _filter())
	tags_filter.item_selected.connect(func(_index: int): _filter())
	scroll.resized.connect(_size_gallery)


func show_items(items: Array, shape_count: int, reset_filters := false) -> void:
	_shape_count = shape_count
	source_filter.visible = items.any(ShapeStore.is_reference)
	var tag := tags_filter.get_item_text(tags_filter.selected) if tags_filter.selected > 0 else ""
	if reset_filters:
		source_filter.select(Source.ALL)
		tier_filter.select(0)
		tag = ""
		search.clear()
		scroll.set_deferred("scroll_vertical", 0)
	var remaining := _cards.duplicate()
	for index in items.size():
		var shape: Dictionary = items[index]
		var card: Button = _cards.get(shape.id)
		remaining.erase(shape.id)
		if card != null and card.get_meta("shape") != shape:
			_remove_card(card)
			card = null
		if card == null:
			card = _add_card(shape)
			_cards[shape.id] = card
		if card.get_index() != index:
			gallery.move_child(card, index)
	for id: String in remaining:
		_remove_card(remaining[id])
	_set_filter_options(items, tag)
	_filter()


func _remove_card(card: Button) -> void:
	_cards.erase(card.get_meta("shape_id"))
	gallery.remove_child(card)
	card.queue_free()


func _set_filter_options(items: Array, preferred_tag: String) -> void:
	var labels: Array[String] = []
	for item: Dictionary in items:
		for tag: String in item.tags:
			if not labels.has(tag):
				labels.append(tag)
	labels.sort()
	tags_filter.clear()
	tags_filter.add_item("全部标签")
	for label in labels:
		tags_filter.add_item(label)
	tags_filter.select(labels.find(preferred_tag) + 1)


static func display_name(shape: Dictionary) -> String:
	var title: String = shape.name
	return title if not title.is_empty() else "未命名 · " + str(shape.id).right(5)


func _filter() -> void:
	var query := search.text.strip_edges().to_lower()
	var tag := tags_filter.get_item_text(tags_filter.selected) if tags_filter.selected > 0 else ""
	var source := source_filter.get_selected_id()
	var total := 0
	for card: Button in gallery.get_children():
		var shape: Dictionary = card.get_meta("shape")
		var matches_tier: bool = tier_filter.selected == 0 or shape.get("tier", 0) == tier_filter.selected
		var matches_source := source == Source.ALL or ShapeStore.is_reference(shape) == (source == Source.REFERENCE)
		card.visible = (matches_source and matches_tier and (tag.is_empty() or shape.tags.has(tag))
				and (query.is_empty() or str(card.get_meta("search_text")).contains(query)))
		if card.visible:
			total += 1
	if source == Source.ALL and query.is_empty() and tag.is_empty() and tier_filter.selected == 0:
		%Count.text = "%d 份原稿 · %d 种形态" % [_cards.size(), _shape_count]
	else:
		%Count.text = "显示 %d / %d 份原稿 · 全库 %d 种形态" % [total, _cards.size(), _shape_count]
	%Empty.visible = total == 0
	%Empty.text = "尚未收录形态\n在画板画出第一件，再点击「保存入库」。" if _cards.is_empty() else "没有匹配的形态\n可以切换分册、标签或修改关键词。"
	if source == Source.PERSONAL and query.is_empty() and tag.is_empty() and tier_filter.selected == 0:
		%Empty.text = "还没有个人作品\n新建草图，或从「内置参考」中选一份复制改画。"
	scroll.visible = total > 0
	_size_gallery()


func _size_gallery() -> void:
	var width := scroll.size.x - scroll.get_v_scroll_bar().get_combined_minimum_size().x
	gallery.columns = maxi(1, floori((width + 7.0) / (CARD_MIN_WIDTH + 7.0)))


func _add_card(shape: Dictionary) -> Button:
	var reference := ShapeStore.is_reference(shape)
	var card := Button.new()
	card.custom_minimum_size = Vector2(CARD_MIN_WIDTH, 112)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.toggle_mode = true
	card.set_meta("shape", shape)
	card.set_meta("shape_id", shape.id)
	card.set_meta("search_text", ("%s\n%s\n%s" % [display_name(shape), " ".join(shape.tags), shape.description]).to_lower())
	card.accessibility_name = ("内置参考 " if reference else "") + display_name(shape)
	var tier_label: String = ShapeStore.TIERS[int(shape.tier) - 1] if shape.has("tier") else "旧稿 · 待归册"
	card.tooltip_text = display_name(shape) + "\n" + tier_label
	if not shape.tags.is_empty():
		card.tooltip_text += "\n" + " · ".join(shape.tags)
	card.tooltip_text += "\n内置参考 · 可改画并另存为新稿" if reference else "\n右键管理原稿"
	card.add_theme_stylebox_override(&"pressed", Ink.box(Color("#e6eedf"), Color("#255c47"), 2))
	card.pressed.connect(shape_chosen.emit.bind(shape))
	card.gui_input.connect(card_input.emit.bind(shape))
	gallery.add_child(card)
	var stack := VBoxContainer.new()
	card.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.offset_left = 6
	stack.offset_right = -6
	stack.offset_top = 5
	stack.offset_bottom = -5
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if reference:
		var badge := Label.new()
		badge.text = "参考"
		badge.add_theme_font_size_override(&"font_size", 12)
		badge.add_theme_color_override(&"font_color", Color("#356752"))
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(badge)
	var miniature := ShapeCanvas.new()
	miniature.set_thumbnail_mode(true)
	miniature.set_strokes(shape.strokes)
	miniature.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(miniature)
	var caption := Label.new()
	caption.text = display_name(shape)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override(&"font_size", 14)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(caption)
	return card


func select_shape(selected_id: String) -> void:
	for card: Button in gallery.get_children():
		card.set_pressed_no_signal(card.get_meta("shape_id") == selected_id)
