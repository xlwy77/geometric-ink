class_name WorkshopDraft
extends RefCounted

# The original six indices never move. The two tracks unlock independently.
const WEAPON_COUNT := 2
const SLOT_COUNT := 6
const WEAPON_SLOTS: Array[int] = [0, 1, 6, 7]
const RESERVE_SLOTS: Array[int] = [2, 3, 4, 5, 8, 9]
const SLOT_LIMIT := 10
const INITIAL_CAPACITY := Vector2i(WEAPON_COUNT, SLOT_COUNT - WEAPON_COUNT)
const MAX_CAPACITY := Vector2i(4, 6)
const Join = preload("res://scripts/progression/workshop/workshop_join.gd")
const House = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")


class Drawing:
	var lines: Array[BoardStroke]
	var placed := false
	var construct_id: StringName
	# Immutable source snapshots exist until the ledger charges this assembly.
	var ingredients: Array[Array] = []
	# Immutable paid strokes, including erased ones, in the drawing's current coordinates.
	var originals: Array[BoardStroke]

	func copy() -> Drawing:
		var snapshot := Drawing.new()
		snapshot.construct_id = construct_id
		snapshot.ingredients = ingredients
		snapshot.originals = originals.duplicate()
		snapshot.placed = placed
		snapshot.lines = BoardStroke.copies(lines)
		return snapshot


class EditState:
	var slots: Array[Drawing] = []
	var editing_slot: int
	var capacity: Vector2i


var editing_slot: int:
	get:
		return _editing_slot
var base_revision: int:
	get:
		return _base_revision
var edit_serial: int:
	get:
		return _edit_serial
var capacity: Vector2i:
	get:
		return _capacity

var _capacity: Vector2i
var _base_revision: int
var _edit_serial: int
var _rules: BoardRules
var _slots: Array[Drawing] = []
var _editing_slot: int = -1
var _undo: Array[EditState] = []
var _next_temp_id: int = -1
var _preview_source: WorkshopDraft
var _preview_serial: int


func _init(rules: BoardRules, lines: Array[BoardStroke], revision: int, slots: Array[Array] = [],
		placed: Array[bool] = [], unlocked := INITIAL_CAPACITY, constructs: Array[StringName] = []) -> void:
	_rules = rules.copy()
	_base_revision = revision
	_capacity = unlocked
	for i in SLOT_LIMIT:
		var drawing := Drawing.new()
		if i < constructs.size():
			drawing.construct_id = constructs[i]
		if i < slots.size():
			drawing.originals = BoardStroke.copies(slots[i])
		elif i == 0:
			drawing.originals = BoardStroke.copies(lines)
		drawing.lines = BoardStroke.copies(drawing.originals)
		drawing.placed = i < placed.size() and placed[i]
		for line in drawing.lines:
			_next_temp_id = mini(_next_temp_id, line.id - 1)
		_slots.append(drawing)
		if _editing_slot < 0 and on_board(i):
			_editing_slot = i
	if _editing_slot < 0:
		for i in WEAPON_SLOTS:
			if slot_open(i) and not _slots[i].lines.is_empty():
				_slots[i].placed = true
				_editing_slot = i
				break


func rules() -> BoardRules:
	return _rules.copy()


static func is_weapon(index: int) -> bool:
	return index in WEAPON_SLOTS


func slot_open(index: int) -> bool:
	if index < 0 or index >= SLOT_LIMIT:
		return false
	return WEAPON_SLOTS.find(index) < _capacity.x if is_weapon(index) else RESERVE_SLOTS.find(index) < _capacity.y


func expansion_price(weapon: bool) -> int:
	if weapon:
		return _rules.weapon_expansion_centi[_capacity.x - INITIAL_CAPACITY.x] if _capacity.x < MAX_CAPACITY.x else 0
	return _rules.reserve_expansion_centi[_capacity.y - INITIAL_CAPACITY.y] if _capacity.y < MAX_CAPACITY.y else 0


func expand_slot(weapon: bool) -> String:
	if expansion_price(weapon) == 0:
		return "该栏已达容量上限。"
	_remember()
	_capacity += Vector2i.RIGHT if weapon else Vector2i.DOWN
	return ""


func strokes() -> Array[BoardStroke]:
	return slot_strokes(_editing_slot)


func editing_originals() -> Array[BoardStroke]:
	if _editing_slot < 0:
		return []
	return BoardStroke.copies(_slots[_editing_slot].originals)


func slot_strokes(index: int) -> Array[BoardStroke]:
	if not slot_open(index):
		return []
	return BoardStroke.copies(_slots[index].lines)


func recognized_slot(index: int) -> GridPatternRecognizer.MatchResult:
	if is_house(index):
		return House.identify(slot_strokes(index))
	return GridPatternRecognizer.recognize(slot_strokes(index), _rules)


func is_house(index: int) -> bool:
	return slot_open(index) and _slots[index].construct_id == House.OUTPUT


func reserved_inputs(index: int) -> Array[Array]:
	var snapshot: Array[Array] = []
	for lines in _slots[index].ingredients:
		snapshot.append(BoardStroke.copies(lines))
	return snapshot


func _assemble_house(first: int, second: int, recipe: FusionRecipeConfig) -> String:
	if first == second or not slot_open(first) or not slot_open(second):
		return "请选择两个不同的栏位。"
	for i in SLOT_LIMIT:
		if is_house(i):
			return "本局已经造过墨屋。"
	var inputs: Array[Array] = [slot_strokes(first), slot_strokes(second)]
	var error := House.validate(inputs, recipe, _rules)
	if not error.is_empty():
		return error
	var house := Drawing.new()
	house.construct_id = recipe.result_id
	house.ingredients = inputs
	house.lines = House.outline(_rules.grid_size, House.inherited(inputs, _rules.thick_limit))
	for line in house.lines:
		if not line.fits(_rules.grid_size):
			return "当前画板放不下墨屋。"
	_remember()
	house.placed = true
	_editing_slot = fusion_target(first, second)
	_slots[_editing_slot] = house
	_slots[first if _editing_slot == second else second] = Drawing.new()
	return ""


func slot_weight(index: int) -> int:
	if not slot_open(index) or _slots[index].lines.is_empty():
		return 0
	return _rules.slot_weights.get(recognized_slot(index).shape_id, 1)


func on_board(index: int) -> bool:
	return slot_open(index) and _slots[index].placed and not _slots[index].lines.is_empty()


func edit_slot(index: int) -> void:
	if not slot_open(index):
		return
	if not _slots[index].placed and not _slots[index].lines.is_empty():
		_remember()
		_slots[index].placed = true
	elif _editing_slot != index:
		_edit_serial += 1
	_editing_slot = index


func clamp_delta(index: int, delta: Vector2i) -> Vector2i:
	if not slot_open(index) or _slots[index].lines.is_empty():
		return Vector2i.ZERO
	var top_left := _rules.grid_size - Vector2i.ONE
	var bottom_right := Vector2i.ZERO
	for line in _slots[index].lines:
		var box := line.bounds().grow(-0.0001)
		top_left = top_left.min(Vector2i(box.position.floor()))
		bottom_right = bottom_right.max(Vector2i(box.end.ceil()))
	return delta.clamp(-top_left, _rules.grid_size - Vector2i.ONE - bottom_right)


func place_slot(index: int, delta: Vector2i) -> void:
	if not slot_open(index) or _slots[index].lines.is_empty():
		return
	var shift := clamp_delta(index, delta)
	if shift == Vector2i.ZERO:
		edit_slot(index)
		return
	_remember()
	var drawing := _slots[index]
	drawing.originals = Join.transform(drawing.originals, shift, 0)
	for line in drawing.lines:
		line.a += shift
		line.b += shift
		line.via += shift
	drawing.placed = true
	_editing_slot = index


static func fusion_target(first: int, second: int) -> int:
	return second if not is_weapon(first) and is_weapon(second) else first


func fusion_error(first: int, second: int, offset: Vector2i, turns: int = 0) -> String:
	if is_house(first) or is_house(second):
		return House.LOCKED
	if first == second or not slot_open(first) or not slot_open(second):
		return "请选择两个不同的栏位。"
	if _slots[first].lines.is_empty() or _slots[second].lines.is_empty():
		return "请选择两件已有图形。"
	return Join.error(_slots[first].lines, Join.transform(_slots[second].lines, offset, turns), _rules)


func fuse_slots(first: int, second: int, offset: Vector2i, turns: int = 0) -> String:
	var error := fusion_error(first, second, offset, turns)
	if not error.is_empty():
		return error
	_remember()
	var joined := _slots[first]
	var moved := _slots[second]
	joined.lines.append_array(Join.transform(moved.lines, offset, turns))
	joined.lines.sort_custom(BoardStroke.by_age)
	joined.originals.append_array(Join.transform(moved.originals, offset, turns))
	joined.placed = true
	_editing_slot = fusion_target(first, second)
	_slots[_editing_slot] = joined
	_slots[second if _editing_slot == first else first] = Drawing.new()
	return ""


func store_in(index: int, source: int = -1) -> void:
	if source == -1:
		source = _editing_slot
	if not slot_open(index) or not on_board(source):
		return
	_remember()
	_slots[source].placed = false
	_swap_drawings(source, index)
	if _editing_slot == source:
		_editing_slot = -1
	elif _editing_slot == index:
		_editing_slot = source


func swap_slots(a: int, b: int) -> void:
	if not slot_open(a) or not slot_open(b) or a == b:
		return
	_remember()
	_swap_drawings(a, b)
	if _editing_slot == a:
		_editing_slot = b
	elif _editing_slot == b:
		_editing_slot = a


func _swap_drawings(a: int, b: int) -> void:
	var held := _slots[a]
	_slots[a] = _slots[b]
	_slots[b] = held


func fork_for_preview() -> WorkshopDraft:
	var result := WorkshopDraft.new(_rules, [], _base_revision)
	result._capacity = _capacity
	result._slots = _copy_slots()
	result._editing_slot = _editing_slot
	result._next_temp_id = _next_temp_id
	result._preview_source = self
	result._preview_serial = _edit_serial
	return result


func is_preview_of(active: WorkshopDraft) -> bool:
	return active != null and _preview_source == active and _preview_serial == active.edit_serial


func can_undo() -> bool:
	return not _undo.is_empty()


func undo() -> bool:
	if not can_undo():
		return false
	var previous: EditState = _undo.pop_back()
	_capacity = previous.capacity
	_slots = previous.slots
	_editing_slot = previous.editing_slot
	_edit_serial += 1
	return true


func append_line(a: Vector2i, b: Vector2i) -> String:
	return append_stroke(BoardStroke.new(0, a, b))


func append_stroke(input: BoardStroke) -> String:
	var line := input.copy()
	line.id = _next_temp_id
	line.thickness = 0
	line.paid_black_ink = 0
	var error: String = line_error(line)
	if not error.is_empty():
		return error
	_remember()
	_editing_slot = _target_for_line()
	var drawing := _slots[_editing_slot]
	drawing.placed = true
	for old: BoardStroke in drawing.originals:
		if old.same_path(line):
			# Restoring an erased historical line keeps its paid cost and ID.
			drawing.lines.append(old.copy())
			drawing.lines.sort_custom(BoardStroke.by_age)
			return ""
	drawing.lines.append(line)
	_next_temp_id -= 1
	return ""


## Sandbox only. Reuse the normal validation, payment and restoration path.
func try_example(rule: WorkshopPatternRule) -> String:
	return draw_batch(rule.example(_rules.grid_size), true)


## Apply a group of strokes through the pencil as one undoable edit.
func draw_batch(lines: Array[BoardStroke], replace_existing: bool) -> String:
	var trial := fork_for_preview()
	var index := trial._target_for_line()
	if index < 0:
		return "请先选择要试画的栏位。"
	trial.edit_slot(index)
	if replace_existing:
		for stroke in trial.strokes():
			trial.erase(stroke.id)
	if lines.is_empty():
		return "没有可用范例。"
	for line in lines:
		var error := trial.append_stroke(line)
		if not error.is_empty():
			return error
	_remember()
	_editing_slot = index
	_slots[index] = trial._slots[index]
	_next_temp_id = trial._next_temp_id
	return ""


func _target_for_line() -> int:
	if _editing_slot >= 0:
		return _editing_slot
	return first_empty_slot()


func first_empty_slot() -> int:
	for i in WEAPON_SLOTS + RESERVE_SLOTS:
		if slot_open(i) and _slots[i].lines.is_empty():
			return i
	return -1


func line_error(line: BoardStroke) -> String:
	var target := _target_for_line()
	if is_house(target):
		return House.LOCKED
	if target < 0:
		return "当前栏位都已占用，请先编辑或腾出一个栏位。"
	if not _rules.contains(line.a) or not _rules.contains(line.b):
		return "端点必须落在画框内。"
	if line.a == line.b:
		return "请选择两个不同的格点。"
	if not line.fits(_rules.grid_size):
		return "圆弧超出画板，或三点共线。请换一个格点。"
	var lines := _slots[target].lines
	if lines.size() >= _rules.stroke_limit:
		return "已到结构笔画上限。"
	for old: BoardStroke in lines:
		if BoardStroke.overlap(line, old):
			return "这笔与已有线段完全或部分重叠。"
	return ""


func erase(stroke_id: int) -> bool:
	if _editing_slot < 0 or is_house(_editing_slot):
		return false
	var drawing := _slots[_editing_slot]
	var lines := drawing.lines
	for i: int in lines.size():
		if lines[i].id == stroke_id:
			_remember()
			lines.remove_at(i)
			# Joining can bring erased histories to the same coordinates. Restore
			# the most recently erased ID first, not another piece's old payment.
			for j in drawing.originals.size():
				if drawing.originals[j].id == stroke_id:
					drawing.originals.push_front(drawing.originals.pop_at(j))
					break
			return true
	return false


func thicken(stroke_id: int) -> String:
	if is_house(_editing_slot):
		return House.LOCKED
	if _editing_slot >= 0:
		for line: BoardStroke in _slots[_editing_slot].lines:
			if line.id != stroke_id:
				continue
			if line.thickness >= _rules.thick_limit:
				return "这笔已经加粗至上限。"
			_remember()
			line.thickness += 1
			return ""
	return "请先点选要加粗的笔画。"


func _copy_slots() -> Array[Drawing]:
	var result: Array[Drawing] = []
	for drawing in _slots:
		result.append(drawing.copy())
	return result


func _remember() -> void:
	var state := EditState.new()
	state.capacity = _capacity
	state.slots = _copy_slots()
	state.editing_slot = _editing_slot
	_undo.append(state)
	_edit_serial += 1
