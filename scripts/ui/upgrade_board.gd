class_name UpgradeBoard
extends Control

signal chosen(choice: Choice, slot: int, shape: WeaponRecipe)

enum Choice { THICKEN, EXTEND, PARALLEL, ADD_SLOT, STROKE }
enum Page { MAIN, STRENGTH, SHAPE }

var _weapons: Array[InkWeapon] = []
var _selected: int = 0
var _page: Page = Page.MAIN
var _cards: Array[UpgradeCard] = []
var _slot_buttons: Array[Button] = []

@onready var title_label: Label = $Sheet/Heading
@onready var meta_label: Label = $Sheet/Meta
@onready var footer_label: Label = $Sheet/Footer
@onready var back_button: Button = $Sheet/Back


func _ready() -> void:
	theme = InkType.theme()
	$Sheet/Heading.add_theme_font_size_override(&"font_size", 29)
	$Sheet/Meta.add_theme_color_override(&"font_color", InkArt.MUTED)
	$Sheet/Footer.add_theme_font_size_override(&"font_size", 13)
	$Sheet/Footer.add_theme_color_override(&"font_color", InkArt.MUTED)
	for node: Node in $Sheet/Cards.get_children():
		var card: UpgradeCard = node as UpgradeCard
		card.ordinal = _cards.size() + 1
		card.pressed.connect(_pick_card.bind(_cards.size()))
		_cards.append(card)
	for node: Node in $Sheet/Slots.get_children():
		var slot_button: Button = node as Button
		slot_button.pressed.connect(_select_slot.bind(_slot_buttons.size()))
		_slot_buttons.append(slot_button)
	back_button.pressed.connect(_go_back)


func open(weapons: Array[InkWeapon], level: int, cost: int) -> void:
	_weapons = weapons
	_selected = clampi(_selected, 0, _weapons.size() - 1)
	_page = Page.MAIN
	meta_label.text = "第 %02d 次描线   ·   已攒满 %d 滴墨水   ·   选择一项后继续战斗" % [level + 1, cost]
	show()
	_refresh()
	_focus_first()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode >= KEY_1 and key_event.keycode <= KEY_3:
		var index: int = key_event.keycode - KEY_1
		if not _cards[index].disabled:
			_pick_card(index)
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_ESCAPE and _page != Page.MAIN:
		_go_back()
		get_viewport().set_input_as_handled()


func _select_slot(index: int) -> void:
	if index >= _weapons.size():
		return
	_selected = index
	_page = Page.MAIN
	_refresh()


func _go_back() -> void:
	_page = Page.MAIN
	_refresh()
	_focus_first()


func _focus_first() -> void:
	for card: UpgradeCard in _cards:
		if not card.disabled:
			card.grab_focus()
			return


func _refresh() -> void:
	var weapon: InkWeapon = _weapons[_selected]
	for index: int in range(_slot_buttons.size()):
		var slot_button: Button = _slot_buttons[index]
		if index < _weapons.size():
			var item: InkWeapon = _weapons[index]
			slot_button.text = "%d  %s · %d 笔" % [index + 1, item.recipe.title, item.stroke_count]
			slot_button.disabled = false
		else:
			slot_button.text = "%d  空画框" % (index + 1)
			slot_button.disabled = true
		slot_button.set_pressed_no_signal(index == _selected)
	back_button.visible = _page != Page.MAIN
	var active: WeaponRecipe = weapon.blueprint if weapon.blueprint != null else weapon.recipe
	var preview: PackedVector2Array = active.preview(weapon.stroke_count)
	match _page:
		Page.MAIN:
			title_label.text = "画板 / 下一笔"
			footer_label.text = "点画框切换目标  ·  鼠标或数字键 1–3 选牌"
			_cards[0].present("强化笔画", "为当前武器加粗、延长或添平行线。保留现有攻击方式。", "进入强化选项", preview, active.color, 5.0)
			if weapon.can_draw():
				var plan: WeaponRecipe = weapon.blueprint if weapon.blueprint != null else RecipeBook.TRIANGLE
				var progress: String = "%d / %d 笔  ·  %s" % [weapon.stroke_count, plan.required_strokes, plan.title]
				_cards[1].present("添结构笔画", "在轮廓上添一笔。闭合前仍是长棍；闭合后改成新的自动武器。", progress, preview, plan.color, 3.2, plan.preview())
			else:
				_cards[1].present("延长笔画", "扩大攻击距离或作用范围，直接强化当前形态。", "立即延长", preview, active.color)
			if _weapons.size() < InkRules.MAX_SLOTS:
				_cards[2].present("新增画框", "装备一根独立攻击的长棍。此后可让它走另一条闭合路线。", "槽位 %d / %d" % [_weapons.size(), InkRules.MAX_SLOTS], RecipeBook.STICK.preview(), InkArt.INK)
			else:
				_cards[2].present("添平行线", "当前画框已满。添平行线可提高出手频率、环盾转速或法阵跳伤频率。", "立即强化节奏", _parallel_preview(preview), active.color, 2.4)
		Page.STRENGTH:
			title_label.text = "画板 / 强化笔画"
			footer_label.text = "选定后花费墨水  ·  返回时不会扣除"
			_cards[0].present("加粗", "每级提高 25% 基础伤害与 13% 基础击退。", "当前加粗等级 %d" % weapon.heavy_level, preview, active.color, 6.5)
			_cards[1].present("延长", "扩大横扫、射程、盾面或法阵。范围加成有上限。", "当前延长等级 %d" % weapon.reach_level, preview, active.color, 2.4, preview)
			_cards[2].present("添平行线", "加快横扫或连射、环盾旋转，或法阵的跳伤频率。节奏加成有上限。", "当前平行线等级 %d" % weapon.tempo_level, _parallel_preview(preview), active.color, 2.4)
		Page.SHAPE:
			title_label.text = "画板 / 闭合蓝图"
			footer_label.text = "虚线是闭合后的轮廓  ·  本次只添一笔  ·  闭合前可改路线"
			for index: int in range(RecipeBook.FORMULAS.size()):
				var shape: WeaponRecipe = RecipeBook.FORMULAS[index]
				var blocked: bool = weapon.stroke_count >= shape.required_strokes
				var next_count: int = mini(weapon.stroke_count + 1, shape.required_strokes)
				var hint: String = "%d → %d / %d 笔" % [weapon.stroke_count, next_count, shape.required_strokes]
				if blocked:
					hint = "笔画已越过此闭合点"
				elif next_count == shape.required_strokes:
					hint += "  ·  本次闭合"
				_cards[index].present(shape.title, shape.summary, hint, shape.preview(next_count), shape.color, 3.2, shape.preview(), blocked)


func _parallel_preview(preview: PackedVector2Array) -> PackedVector2Array:
	var copy: PackedVector2Array = preview.duplicate()
	for point: Vector2 in preview:
		copy.append(point * 0.64 + Vector2.UP * 0.32)
	return copy


func _pick_card(index: int) -> void:
	if not visible or _cards[index].disabled:
		return
	match _page:
		Page.MAIN:
			if index == 0:
				_page = Page.STRENGTH
			elif index == 1 and _weapons[_selected].can_draw():
				_page = Page.SHAPE
			else:
				var choice: Choice = Choice.EXTEND
				if index == 2:
					choice = Choice.ADD_SLOT if _weapons.size() < InkRules.MAX_SLOTS else Choice.PARALLEL
				chosen.emit(choice, _selected, null)
				return
			_refresh()
			_focus_first()
		Page.STRENGTH:
			var choices: Array[Choice] = [Choice.THICKEN, Choice.EXTEND, Choice.PARALLEL]
			chosen.emit(choices[index], _selected, null)
		Page.SHAPE:
			chosen.emit(Choice.STROKE, _selected, RecipeBook.FORMULAS[index])
