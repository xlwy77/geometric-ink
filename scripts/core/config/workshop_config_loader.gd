class_name WorkshopConfigLoader
extends RefCounted

const SIDES: Array[String] = ["left", "right", "top", "bottom"]


static func parse(value: Variant, check: ConfigCheck, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype]) -> WorkshopSliceConfig:
	var row: Dictionary = check.object(value)
	check.keys(row, ["schema_version", "board", "economy", "growth", "run", "profiles", "waves"])
	var version := check.child("schema_version").integer(row.get("schema_version"), 3, 4)
	if version == 3:
		row = _upgrade_v3(row)
	var result: WorkshopSliceConfig = WorkshopSliceConfig.new()
	_board(check.child("board"), row.get("board"), result)
	result.board.slot_weights = links.shape_weights.duplicate()
	_tuning(check, row, result)
	var profiles_at: ConfigCheck = check.child("profiles")
	var profiles: Dictionary = profiles_at.object(row.get("profiles"))
	var names: Array = WorkshopForms.PROFILES.keys()
	profiles_at.keys(profiles, names)
	for name: String in names:
		var form: int = GridPatternRecognizer.Form[name]
		result.profiles[form] = WorkshopCombatLoader.parse(profiles_at.child(name), profiles.get(name), name)
	var tip: WorkshopSliceConfig.CombatProfile = result.profile(GridPatternRecognizer.Form.TIP_TRIANGLE)
	var wide: WorkshopSliceConfig.CombatProfile = result.profile(GridPatternRecognizer.Form.WIDE_TRIANGLE)
	if wide.reach * tip.base_span >= tip.reach * wide.base_span:
		profiles_at.error("WIDE_TRIANGLE.reach_px", "spread reach must stay below sharp triangle reach at equal span")
	var wave_list: ConfigCheck = check.child("waves")
	var waves: Array = wave_list.list(row.get("waves"), 4, 4)
	for i: int in waves.size():
		result.waves.append(_wave(wave_list.item(i), waves[i], links, enemies))
	return result


## V3 scaled the rendered ink independently for each attack. Drop these obsolete
## values on a copy so older slice files can use the current geometry.
static func _upgrade_v3(source: Dictionary) -> Dictionary:
	var row := source.duplicate(true)
	if row.get("board") is Dictionary:
		row.board.get_or_add("world_px_per_grid", BoardRules.DEFAULT_WORLD_PX_PER_GRID)
	if row.get("profiles") is Dictionary:
		for name: String in WorkshopForms.PROFILES:
			var profile: Variant = row.profiles.get(name)
			if profile is not Dictionary:
				continue
			if name in ["STICK", "FALLBACK_WHIP"]:
				profile.erase("reach_px")
			if name == "HAMMER":
				profile.erase("handle_px_per_grid")
			if name == "BEND" and profile.get("flight") is Dictionary:
				profile.flight.erase("contact_radius_px")
			if profile.get("size_curve") is Dictionary:
				for key: String in ["reach_per_grid", "min_reach_px", "max_reach_px"]:
					profile.size_curve.erase(key)
	return row


static func _board(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["grid_size", "world_px_per_grid", "stroke_limit", "starter", "tip_angle_deg", "long_stick_length", "thick_limit"])
	var board: BoardRules = BoardRules.new()
	board.grid_size = _pair(check.child("grid_size"), row.get("grid_size"), 2, BoardRules.MAX_AXIS)
	board.world_px_per_grid = check.child("world_px_per_grid").number(row.get("world_px_per_grid"), 0.000001)
	board.stroke_limit = check.child("stroke_limit").integer(row.get("stroke_limit"), 1, 64)
	board.tip_angle_deg = check.child("tip_angle_deg").number(row.get("tip_angle_deg"), 0.000001, 60.0)
	board.long_stick_length = check.child("long_stick_length").number(row.get("long_stick_length"), 1.0, Vector2(board.grid_size - Vector2i.ONE).length())
	board.thick_limit = check.child("thick_limit").integer(row.get("thick_limit"), 1, 16)
	result.board = board
	var starter_at: ConfigCheck = check.child("starter")
	var starter: Array = starter_at.list(row.get("starter"), 2, 2)
	if starter.size() != 2:
		return
	result.starter_from = _pair(starter_at.item(0), starter[0], 0, BoardRules.MAX_AXIS - 1)
	result.starter_to = _pair(starter_at.item(1), starter[1], 0, BoardRules.MAX_AXIS - 1)


static func _tuning(check: ConfigCheck, row: Dictionary, result: WorkshopSliceConfig) -> void:
	var at: ConfigCheck = check.child("economy")
	var values: Dictionary = at.object(row.get("economy"))
	at.keys(values, ["structure_ink_per_grid_centi", "structure_rounding_centi", "thicken_price_centi", "refund_percent"],
			["weapon_expansion_centi", "reserve_expansion_centi"])
	if values.has("weapon_expansion_centi"):
		result.board.weapon_expansion_centi = _pair(at.child("weapon_expansion_centi"), values.weapon_expansion_centi, 1, 2147483647)
	if values.has("reserve_expansion_centi"):
		result.board.reserve_expansion_centi = _pair(at.child("reserve_expansion_centi"), values.reserve_expansion_centi, 1, 2147483647)
	result.board.structure_ink_per_grid_centi = at.child("structure_ink_per_grid_centi").integer(values.get("structure_ink_per_grid_centi"), 1)
	result.board.structure_rounding_centi = at.child("structure_rounding_centi").integer(values.get("structure_rounding_centi"), 1, BoardRules.CENTI_PER_INK)
	result.board.thicken_price_centi = at.child("thicken_price_centi").integer(values.get("thicken_price_centi"), 1)
	result.board.refund_percent = at.child("refund_percent").integer(values.get("refund_percent"), 0, 100)
	if (result.board.structure_rounding_centi * result.board.refund_percent) % 100 != 0:
		at.error("structure_rounding_centi", "rounding quantum must yield exact centi-ink refunds")
	at = check.child("growth")
	values = at.object(row.get("growth"))
	at.keys(values, ["thick_damage_bonus", "thick_knockback_bonus", "whip_step_deg", "whip_max_steps"])
	result.thick_damage_bonus = at.child("thick_damage_bonus").number(values.get("thick_damage_bonus"), 0.0, 1.0)
	result.thick_knockback_bonus = at.child("thick_knockback_bonus").number(values.get("thick_knockback_bonus"), 0.0, 1.0)
	result.whip_step_deg = at.child("whip_step_deg").number(values.get("whip_step_deg"), 0.0, 360.0)
	result.whip_max_steps = at.child("whip_max_steps").integer(values.get("whip_max_steps"), 0, 64)
	at = check.child("run")
	values = at.object(row.get("run"))
	at.keys(values, ["recovery_s", "between_wave_heal", "spawn_variation"])
	result.recovery_s = at.child("recovery_s").number(values.get("recovery_s"), 0.0, 3.0)
	result.between_wave_heal = at.child("between_wave_heal").number(values.get("between_wave_heal"), 0.0)
	result.spawn_variation = at.child("spawn_variation").number(values.get("spawn_variation"), 0.0, 1.0)


static func _pair(check: ConfigCheck, value: Variant, minimum: int, maximum: int) -> Vector2i:
	var pair: Array = check.list(value, 2, 2)
	if pair.size() != 2:
		return Vector2i(minimum, minimum)
	return Vector2i(check.item(0).integer(pair[0], minimum, maximum), check.item(1).integer(pair[1], minimum, maximum))


static func _wave(check: ConfigCheck, value: Variant, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype]) -> WorkshopSliceConfig.Wave:
	var row: Dictionary = check.object(value)
	check.keys(row, ["duration_s", "clear_ink", "hint", "groups"])
	var wave: WorkshopSliceConfig.Wave = WorkshopSliceConfig.Wave.new()
	wave.seconds = check.child("duration_s").number(row.get("duration_s"), 0.000001)
	wave.clear_ink = check.child("clear_ink").integer(row.get("clear_ink"))
	wave.hint = check.child("hint").text(row.get("hint"))
	var group_at: ConfigCheck = check.child("groups")
	var groups: Array = group_at.list(row.get("groups"), 1, 64)
	for i: int in groups.size():
		var at: ConfigCheck = group_at.item(i)
		var group: Dictionary = at.object(groups[i])
		at.keys(group, ["enemy_id", "start_s", "interval_s", "lanes"])
		var enemy_id: StringName = links.refer(&"enemy", group.get("enemy_id"), at.child("enemy_id"))
		if enemies.has(enemy_id) and enemy_id not in EnemyArchetype.MVP_IDS:
			at.error("enemy_id", "the slice supports the three migrated enemy behaviors only")
		var start: float = at.child("start_s").number(group.get("start_s"), 0.0)
		var spacing: float = at.child("interval_s").number(group.get("interval_s"), 0.000001)
		var lane_list: ConfigCheck = at.child("lanes")
		var lanes: Array = lane_list.list(group.get("lanes"), 1, 128)
		for j: int in lanes.size():
			var lane_at: ConfigCheck = lane_list.item(j)
			var lane: Array = lane_at.list(lanes[j], 2, 2)
			if lane.size() != 2:
				continue
			var spawn: WorkshopSliceConfig.Spawn = WorkshopSliceConfig.Spawn.new()
			spawn.enemy_id = enemy_id
			spawn.at_s = start + j * spacing
			if spawn.at_s >= wave.seconds:
				lane_at.error("", "spawn time must be before wave end")
			spawn.side = StringName(lane_at.item(0).text(lane[0], SIDES))
			spawn.lane = lane_at.item(1).number(lane[1], 0.0, 1.0)
			wave.spawns.append(spawn)
	# Insertion sort keeps same-time events in their authored order.
	for i: int in range(1, wave.spawns.size()):
		var spawn: WorkshopSliceConfig.Spawn = wave.spawns[i]
		var j: int = i
		while j > 0 and wave.spawns[j - 1].at_s > spawn.at_s:
			wave.spawns[j] = wave.spawns[j - 1]
			j -= 1
		wave.spawns[j] = spawn
	return wave
