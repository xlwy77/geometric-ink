class_name WorkshopLedger
extends RefCounted

const House = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")


class Quote:
	var match_result: GridPatternRecognizer.MatchResult
	# All quoted monetary amounts are in centi-ink.
	var spent: int = 0
	var expansion_cost: int = 0
	var color_spent := 0
	var building_house := false
	var weapon_weight: int = 0
	var refunded: int = 0
	var balance_after: int = 0
	var lost_thickened_strokes: int = 0
	var next_purchases: int = 0
	var error: String = ""
	var committed: bool = false
	var new_costs: Dictionary[int, int] = {}


## Wallet in centi-ink.
var balance: int:
	get:
		return _balance
var purchases: int:
	get:
		return _purchases
var capacity: Vector2i:
	get:
		return _capacity
var color_ink: int:
	get:
		return _color_ink
var next_wave: int:
	get:
		return _next_wave

var _next_wave := 1
var _color_ink := 0
var _completed_houses := 0
var _constructs: Array[StringName] = []

var _capacity := WorkshopDraft.INITIAL_CAPACITY
var _rules: BoardRules
var _balance: int = 0
var _purchases: int = 0
var _revision: int = 0
var _next_id: int = 2
var _slots: Array[Array] = []
var _placed: Array[bool] = []
var _active: WorkshopDraft
var _sandbox: bool
var _allow_overdraft: bool = false


func _init(rules: BoardRules, starter_from: Vector2i, starter_to: Vector2i, sandbox: bool = false) -> void:
	_rules = rules.copy()
	_sandbox = sandbox
	for i in WorkshopDraft.SLOT_LIMIT:
		var lines: Array[BoardStroke] = []
		_slots.append(lines)
		_constructs.append(&"")
		_placed.append(i == 0)
	_slots[0].append(BoardStroke.new(1, starter_from, starter_to))


func strokes() -> Array[BoardStroke]:
	return slot_strokes(main_slot())


func main_slot() -> int:
	for i in WorkshopDraft.WEAPON_SLOTS:
		if not _slots[i].is_empty():
			return i
	return -1


func slot_strokes(index: int) -> Array[BoardStroke]:
	if index < 0 or index >= WorkshopDraft.SLOT_LIMIT:
		return []
	return BoardStroke.copies(_slots[index])


func rules() -> BoardRules:
	return _rules.copy()


func recognize() -> GridPatternRecognizer.MatchResult:
	return recognized_slot(main_slot())


func recognized_slot(index: int) -> GridPatternRecognizer.MatchResult:
	if index >= 0 and index < _constructs.size() and _constructs[index] == House.OUTPUT:
		return House.identify(slot_strokes(index))
	return GridPatternRecognizer.recognize(slot_strokes(index), _rules)


func prepare_wave(number: int) -> void:
	if not _sandbox and number > _next_wave:
		_next_wave = number
		_revision += 1


func credit_color(amount: int) -> void:
	if not _sandbox and amount > 0:
		_color_ink += amount
		_revision += 1


func _recipe_issue(recipe: FusionRecipeConfig) -> String:
	if _sandbox or recipe == null or not recipe.run_flag_ids.is_empty():
		return "当前模式无法使用此配方。"
	if _next_wave < recipe.not_before_wave:
		return "第 %d 波前的工作台才可建造。" % recipe.not_before_wave
	if _completed_houses >= recipe.max_completions_per_run:
		return "墨屋每局只能建造一次。"
	if _color_ink < recipe.color_ink:
		return "彩墨不足，还差 %d。" % (recipe.color_ink - _color_ink)
	return ""


func preview_house(active: WorkshopDraft, first: int, second: int) -> Quote:
	var result := Quote.new()
	var recipe := ContentCatalog.current().fusion(House.ID)
	result.error = _recipe_issue(recipe)
	if not result.error.is_empty():
		return result
	if active == null or active != _active or active.base_revision != _revision:
		result.error = "画板已失效，请重新打开。"
		return result
	var trial := active.fork_for_preview()
	result.error = trial._assemble_house(first, second, recipe)
	if not result.error.is_empty():
		return result
	return preview_quote(active, trial)


func stage_house(active: WorkshopDraft, first: int, second: int) -> String:
	var preview := preview_house(active, first, second)
	if not preview.error.is_empty():
		return preview.error
	return active._assemble_house(first, second, ContentCatalog.current().fusion(House.ID))


func credit(amount: int) -> void:
	if amount > 0:
		_balance += amount
		_revision += 1


## Only the isolated test session can set its wallet. Existing stroke costs
## and purchase history still go through the standard centi-ink quote and commit.
func set_sandbox_budget(amount: int, unlimited: bool) -> bool:
	if not _sandbox or _active != null or amount < 0:
		return false
	_balance = amount
	_allow_overdraft = unlimited
	_revision += 1
	return true


func begin() -> WorkshopDraft:
	_active = WorkshopDraft.new(_rules, [], _revision, _slots, _placed, _capacity, _constructs)
	return _active


func discard() -> void:
	_active = null


## Future board upgrades can call this between editing sessions. Existing
## coordinates, purchase prices, IDs, and the separate stroke cap are kept.
func expand_grid(new_size: Vector2i) -> bool:
	if _active != null or new_size == _rules.grid_size or new_size.x < _rules.grid_size.x or new_size.y < _rules.grid_size.y:
		return false
	if new_size.x > BoardRules.MAX_AXIS or new_size.y > BoardRules.MAX_AXIS:
		return false
	_rules.grid_size = new_size
	_revision += 1
	return true


func quote(draft: WorkshopDraft) -> Quote:
	return _quote(draft, draft)


func preview_quote(active: WorkshopDraft, trial: WorkshopDraft) -> Quote:
	return _quote(active, trial)


func _quote(active: WorkshopDraft, trial: WorkshopDraft) -> Quote:
	var result: Quote = Quote.new()
	result.balance_after = _balance
	result.next_purchases = _purchases
	if active == null or active != _active or active.base_revision != _revision or trial == null \
			or (trial != active and not trial.is_preview_of(active)):
		result.error = "画板已失效，请重新打开。"
		return result
	result.match_result = trial.recognized_slot(trial.editing_slot)
	var proposed := trial.capacity
	if proposed.clamp(_capacity, WorkshopDraft.MAX_CAPACITY) != proposed:
		result.error = "栏位容量不合法，请重新打开。"
		return result
	# Only the net increase since the last successful departure is billable.
	for step in range(_capacity.x, proposed.x):
		result.expansion_cost += _rules.weapon_expansion_centi[step - WorkshopDraft.INITIAL_CAPACITY.x]
	for step in range(_capacity.y, proposed.y):
		result.expansion_cost += _rules.reserve_expansion_centi[step - WorkshopDraft.INITIAL_CAPACITY.y]
	result.spent += result.expansion_cost
	result.next_purchases += proposed.x - _capacity.x + proposed.y - _capacity.y
	var lines: Array[BoardStroke] = []
	var has_weapon := false
	var originals: Dictionary[int, BoardStroke] = {}
	var still_present: Dictionary[int, bool] = {}
	var houses := 0
	for i in WorkshopDraft.SLOT_LIMIT:
		var slot := trial.slot_strokes(i)
		if trial.is_house(i):
			houses += 1
			var inputs := trial.reserved_inputs(i)
			if not inputs.is_empty():
				var recipe := ContentCatalog.current().fusion(House.ID)
				result.error = _recipe_issue(recipe)
				if result.error.is_empty():
					result.error = House.validate(inputs, recipe, _rules)
				if not result.error.is_empty():
					return result
				result.building_house = true
				result.color_spent = recipe.color_ink
				result.spent += recipe.black_ink * BoardRules.CENTI_PER_INK
				for group in inputs:
					# Consumed strokes stay in the quote. Already-paid ink
					# is never refunded. Fresh materials are paid normally.
					lines.append_array(group)
		else:
			lines.append_array(slot)
		if WorkshopDraft.is_weapon(i) and not slot.is_empty():
			var weapon := result.match_result if i == trial.editing_slot else trial.recognized_slot(i)
			if weapon.form != GridPatternRecognizer.Form.EMPTY:
				has_weapon = true
				result.weapon_weight += _rules.slot_weights.get(weapon.shape_id, 1)
		if _constructs[i].is_empty():
			for original: BoardStroke in _slots[i]:
				originals[original.id] = original
	if houses != _completed_houses + int(result.building_house):
		result.error = "墨屋原料与记录不一致。"
		return result
	for line: BoardStroke in lines:
		if still_present.has(line.id):
			result.error = "同一笔材料不能重复使用。"
			return result
		still_present[line.id] = true
	for old: BoardStroke in originals.values():
		if not still_present.has(old.id):
			result.refunded += _rules.refund(old.paid_black_ink)
			if old.thickness > 0:
				result.lost_thickened_strokes += 1
	for line: BoardStroke in lines:
		var old: BoardStroke = originals.get(line.id)
		if old == null:
			var cost: int = _rules.stroke_cost(line)
			result.new_costs[line.id] = cost
			result.spent += cost
			result.next_purchases += 1
		var previous: int = 0 if old == null else old.thickness
		var added_levels: int = line.thickness - previous
		result.spent += added_levels * _rules.thicken_price_centi
		result.next_purchases += added_levels
	result.balance_after += result.refunded - result.spent
	if not has_weapon:
		result.error = "出战槽中至少保留一笔可用的图形。"
	elif result.weapon_weight > proposed.x:
		result.error = "出战占 %d 格，容量 %d 格。请扩容或将部分武器移至备用栏。" % [result.weapon_weight, proposed.x]
	elif result.balance_after < 0 and not _allow_overdraft:
		result.error = "黑墨不足，还差 %s。" % BoardRules.format_ink(-result.balance_after)
	return result


func commit(draft: WorkshopDraft) -> Quote:
	var plan: Quote = quote(draft)
	if not plan.error.is_empty():
		return plan
	# Award permanent IDs in drawing order, even if the drawings have swapped slots.
	var temporary_ids := plan.new_costs.keys()
	temporary_ids.sort()
	temporary_ids.reverse()
	var committed_ids: Dictionary[int, int] = {}
	for temporary_id: int in temporary_ids:
		committed_ids[temporary_id] = _next_id
		_next_id += 1
	for i in WorkshopDraft.SLOT_LIMIT:
		var lines := draft.slot_strokes(i)
		_constructs[i] = House.OUTPUT if draft.is_house(i) else &""
		if _constructs[i].is_empty():
			for line in lines:
				if line.id < 0:
					line.paid_black_ink = plan.new_costs[line.id]
					line.id = committed_ids[line.id]
		_slots[i] = lines
		_placed[i] = draft.on_board(i)
	_capacity = draft.capacity
	_color_ink -= plan.color_spent
	_completed_houses += int(plan.building_house)
	_balance = plan.balance_after
	_purchases = plan.next_purchases
	_revision += 1
	_active = null
	plan.committed = true
	plan.match_result = recognize()
	return plan
