class_name WorkshopConfigLoader
extends RefCounted

const SIDES: Array[String] = ["left", "right", "top", "bottom"]
const MODES: Dictionary[String, WorkshopSliceConfig.Mode] = {
	"sweep": WorkshopSliceConfig.Mode.SWEEP, "split_sweep": WorkshopSliceConfig.Mode.SPLIT_SWEEP,
	"projectiles": WorkshopSliceConfig.Mode.PROJECTILES, "hammer": WorkshopSliceConfig.Mode.HAMMER
}


static func parse(value: Variant, check: ConfigCheck, links: ConfigLinks, enemies: Dictionary[StringName, EnemyArchetype]) -> WorkshopSliceConfig:
	var row: Dictionary = check.object(value)
	check.keys(row, ["schema_version", "board", "economy", "growth", "run", "profiles", "waves"])
	check.child("schema_version").integer(row.get("schema_version"), 1, 1)
	var result: WorkshopSliceConfig = WorkshopSliceConfig.new()
	_board(check.child("board"), row.get("board"), result)
	_tuning(check, row, result)
	var profiles_at: ConfigCheck = check.child("profiles")
	var profiles: Dictionary = profiles_at.object(row.get("profiles"))
	var names: Array = GridPatternRecognizer.Form.keys().slice(1)
	profiles_at.keys(profiles, names)
	for name: String in names:
		var form: int = GridPatternRecognizer.Form[name]
		result.profiles[form] = _profile(profiles_at.child(name), profiles.get(name))
	var wave_list: ConfigCheck = check.child("waves")
	var waves: Array = wave_list.list(row.get("waves"), 4, 4)
	for i: int in waves.size():
		result.waves.append(_wave(wave_list.item(i), waves[i], links, enemies))
	return result


static func _board(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["grid_size", "stroke_limit", "starter", "tip_angle_deg", "long_stick_length", "thick_limit"])
	var board: BoardRules = BoardRules.new()
	board.grid_size = _pair(check.child("grid_size"), row.get("grid_size"), 2, BoardRules.MAX_AXIS)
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
	at.keys(values, ["base_price", "price_step", "max_price", "refund_percent"])
	result.board.base_price = at.child("base_price").integer(values.get("base_price"), 1)
	result.board.price_step = at.child("price_step").integer(values.get("price_step"))
	result.board.max_price = at.child("max_price").integer(values.get("max_price"), result.board.base_price)
	result.board.refund_percent = at.child("refund_percent").integer(values.get("refund_percent"), 0, 100)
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


static func _profile(check: ConfigCheck, value: Variant) -> WorkshopSliceConfig.CombatProfile:
	var row: Dictionary = check.object(value)
	var mode_id: String = check.child("mode").text(row.get("mode"), MODES.keys())
	var fields: Array = ["title", "summary", "color", "mode", "damage", "reach_px", "cooldown_s", "knockback_px_s"]
	match mode_id:
		"sweep":
			fields += ["arc_deg"]
		"split_sweep":
			fields += ["arc_deg", "offset_deg", "delay_s"]
		"projectiles":
			fields += ["shot_speed_px_s", "penetration", "shot_count", "spread_deg"]
	check.keys(row, fields)
	var result: WorkshopSliceConfig.CombatProfile = WorkshopSliceConfig.CombatProfile.new()
	result.mode = MODES.get(mode_id, WorkshopSliceConfig.Mode.SWEEP)
	result.title = check.child("title").text(row.get("title"))
	result.summary = check.child("summary").text(row.get("summary"))
	var html: String = check.child("color").text(row.get("color"))
	if not html.begins_with("#") or not Color.html_is_valid(html):
		check.error("color", "expected a hex color")
	else:
		result.color = Color.html(html)
	result.damage = check.child("damage").number(row.get("damage"), 0.000001)
	result.reach = check.child("reach_px").number(row.get("reach_px"), 0.000001)
	result.cooldown = check.child("cooldown_s").number(row.get("cooldown_s"), 0.1)
	result.knockback = check.child("knockback_px_s").number(row.get("knockback_px_s"), 0.0)
	match mode_id:
		"sweep", "split_sweep":
			result.arc_deg = check.child("arc_deg").number(row.get("arc_deg"), 0.000001, 360.0)
			if mode_id == "split_sweep":
				result.offset_deg = check.child("offset_deg").number(row.get("offset_deg"), 0.000001, 90.0)
				if result.offset_deg <= result.arc_deg * 0.5:
					check.error("offset_deg", "the two lanes must leave a front gap")
				result.delay_s = check.child("delay_s").number(row.get("delay_s"), 0.000001, result.cooldown)
				if result.delay_s >= result.cooldown:
					check.error("delay_s", "the second swing must come before the next cycle")
		"projectiles":
			result.speed = check.child("shot_speed_px_s").number(row.get("shot_speed_px_s"), 0.000001)
			result.penetration = check.child("penetration").integer(row.get("penetration"), 1)
			result.shot_count = check.child("shot_count").integer(row.get("shot_count"), 1, 9)
			result.spread_deg = check.child("spread_deg").number(row.get("spread_deg"), 0.0, 180.0)
			if result.shot_count == 1 and result.spread_deg != 0.0:
				check.error("spread_deg", "one projectile must have zero spread")
	return result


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
