class_name FusionConfigLoader
extends RefCounted


static func parse(row: Dictionary, check: ConfigCheck, links: ConfigLinks, weapons: Dictionary[StringName, WeaponRecipe], legacy_fixture: bool = false) -> FusionRecipeConfig:
	var result: FusionRecipeConfig = FusionRecipeConfig.new()
	check.keys(row, ["schema_version", "id", "tier", "name_key", "description_key", "result_id", "ingredients", "cost", "requires",
		"visibility", "inheritance_policy_id", "max_completions_per_run"], ["hint_key"])
	var version: int = 1 if legacy_fixture else 2
	check.child("schema_version").integer(row.get("schema_version"), version, version)
	result.id = StringName(check.child("id").text(row.get("id")))
	links.declare(&"fusion", result.id, check.child("id"))
	result.tier = check.child("tier").integer(row.get("tier"), 3, 4)
	result.name_key = check.child("name_key").text(row.get("name_key"))
	result.description_key = check.child("description_key").text(row.get("description_key"))
	result.visibility = StringName(check.child("visibility").text(row.get("visibility"), ["public", "secret_hint"]))
	if row.has("hint_key"):
		result.hint_key = check.child("hint_key").text(row["hint_key"])
	result.inheritance_policy_id = links.refer(&"inheritance", row.get("inheritance_policy_id"), check.child("inheritance_policy_id"))
	result.max_completions_per_run = check.child("max_completions_per_run").integer(row.get("max_completions_per_run"), 1)
	result.result_id = links.refer(&"weapon", row.get("result_id"), check.child("result_id"))

	var ingredients: ConfigCheck = check.child("ingredients")
	var items: Array = ingredients.list(row.get("ingredients"), 1, 3)
	var seen: Dictionary[StringName, bool] = {}
	var count: int = 0
	var weight: int = 0
	var all_materials_found: bool = not items.is_empty()
	for i: int in items.size():
		var at: ConfigCheck = ingredients.item(i)
		var entry: Dictionary = at.object(items[i])
		at.keys(entry, ["shape_id", "count"])
		var ingredient: FusionRecipeConfig.Ingredient = FusionRecipeConfig.Ingredient.new()
		ingredient.shape_id = links.refer(&"weapon", entry.get("shape_id"), at.child("shape_id"))
		ingredient.count = at.child("count").integer(entry.get("count"), 1, 3)
		if seen.has(ingredient.shape_id):
			at.error("shape_id", "list each shape once and use count for repeated materials")
		seen[ingredient.shape_id] = true
		count += ingredient.count
		var material: WeaponRecipe = weapons.get(ingredient.shape_id)
		if material != null:
			weight += material.slot_weight * ingredient.count
		else:
			all_materials_found = false
		links.dependency(&"weapon", result.result_id, ingredient.shape_id, at.child("shape_id"))
		result.ingredients.append(ingredient)
	if count < 2 or count > 3:
		ingredients.error("", "a recipe must consume 2–3 weapon instances")
	if weight > 4:
		ingredients.error("", "total ingredient slot weight exceeds 4")
	var output: WeaponRecipe = weapons.get(result.result_id)
	if output != null:
		if result.tier != output.tier:
			check.error("result_id", "result tier does not match recipe tier")
		if all_materials_found and weight != output.slot_weight:
			check.error("result_id", "result slot weight must equal the ingredient total")

	var cost: ConfigCheck = check.child("cost")
	var cost_row: Dictionary = cost.object(row.get("cost"))
	cost.keys(cost_row, ["black_ink", "color_ink"])
	result.black_ink = cost.child("black_ink").integer(cost_row.get("black_ink"))
	result.color_ink = cost.child("color_ink").integer(cost_row.get("color_ink"))
	var gate: ConfigCheck = check.child("requires")
	var requires: Dictionary = gate.object(row.get("requires"))
	if legacy_fixture:
		gate.keys(requires, ["at_or_after_s", "run_flag_ids"], ["at_or_before_s"])
		var start: float = gate.child("at_or_after_s").number(requires.get("at_or_after_s"), 0.0)
		if requires.has("at_or_before_s"):
			gate.child("at_or_before_s").number(requires["at_or_before_s"], start)
	else:
		gate.keys(requires, ["not_before_wave", "run_flag_ids"])
		result.not_before_wave = gate.child("not_before_wave").integer(requires.get("not_before_wave"), 1, 65535)
	var flags: ConfigCheck = gate.child("run_flag_ids")
	var flag_ids: Array[StringName] = flags.names(requires.get("run_flag_ids"))
	for i: int in flag_ids.size():
		result.run_flag_ids.append(links.refer(&"run_flag", String(flag_ids[i]), flags.item(i)))
	return result
