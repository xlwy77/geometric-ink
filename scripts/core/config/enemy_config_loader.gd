class_name EnemyConfigLoader
extends RefCounted

const MVP_BEHAVIORS: Dictionary[StringName, StringName] = {
	&"enemy.dot": &"ai.dot_chase",
	&"enemy.sniper": &"ai.sniper_keep_distance",
	&"enemy.bulwark": &"ai.bulwark_chase",
}


static func parse(row: Dictionary, check: ConfigCheck, links: ConfigLinks) -> EnemyArchetype:
	var result: EnemyArchetype = EnemyArchetype.new()
	result.id = StringName(check.child("id").text(row.get("id")))
	links.declare(&"enemy", result.id, check.child("id"))
	result.has_mvp_parameters = row.has("mvp")
	var profile_fields: Array = ["name_key", "description_key", "tags", "spawn", "drop_table_id", "visual_profile_id"]
	check.keys(row, ["schema_version", "id", "population_class", "stats", "ai", "resistances"] + ([] if result.has_mvp_parameters else profile_fields),
		["mvp"] + (profile_fields if result.has_mvp_parameters else []))
	check.child("schema_version").integer(row.get("schema_version"), 1, 1)
	result.population_class = StringName(check.child("population_class").text(row.get("population_class"), ["regular", "elite", "boss"]))
	if row.has("name_key"):
		result.name_key = check.child("name_key").text(row["name_key"])
	if row.has("description_key"):
		result.description_key = check.child("description_key").text(row["description_key"])
	if row.has("tags"):
		result.tags = check.child("tags").names(row["tags"])
	if row.has("drop_table_id"):
		result.drop_table_id = links.refer(&"drop_table", row["drop_table_id"], check.child("drop_table_id"))
	if row.has("visual_profile_id"):
		result.visual_profile_id = links.refer(&"visual", row["visual_profile_id"], check.child("visual_profile_id"))
	if row.has("spawn"):
		var at: ConfigCheck = check.child("spawn")
		var spawn: Dictionary = at.object(row["spawn"])
		at.keys(spawn, ["threat_cost", "cap_per_arena", "placement_profile_id"])
		result.threat_cost = at.child("threat_cost").integer(spawn.get("threat_cost"), 1)
		result.cap_per_arena = at.child("cap_per_arena").integer(spawn.get("cap_per_arena"), 1)
		result.placement_profile_id = links.refer(&"placement", spawn.get("placement_profile_id"), at.child("placement_profile_id"))
	_stats(row.get("stats"), check.child("stats"), result)
	_ai(row.get("ai"), check.child("ai"), result)
	_resistances(row.get("resistances"), check.child("resistances"), result)
	if result.has_mvp_parameters:
		_mvp(row["mvp"], check.child("mvp"), result)
	return result


static func _stats(value: Variant, check: ConfigCheck, result: EnemyArchetype) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["hp", "move_speed_px_s", "contact_damage", "body_radius_px", "hurt_radius_px", "knockback_received_scale"])
	result.hp = check.child("hp").number(row.get("hp"), 0.000001)
	result.move_speed_px_s = check.child("move_speed_px_s").number(row.get("move_speed_px_s"), 0.0)
	result.contact_damage = check.child("contact_damage").number(row.get("contact_damage"), 0.0)
	result.body_radius_px = check.child("body_radius_px").number(row.get("body_radius_px"), 0.000001)
	result.hurt_radius_px = check.child("hurt_radius_px").number(row.get("hurt_radius_px"), 0.000001)
	result.knockback_received_scale = check.child("knockback_received_scale").number(row.get("knockback_received_scale"), 0.0)


static func _ai(value: Variant, check: ConfigCheck, result: EnemyArchetype) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["behavior_id", "target_policy_id", "params"])
	result.behavior_id = StringName(check.child("behavior_id").text(row.get("behavior_id"), MVP_BEHAVIORS.values()))
	result.target_policy_id = StringName(check.child("target_policy_id").text(row.get("target_policy_id"), ["target.player"]))
	var at: ConfigCheck = check.child("params")
	var params: Dictionary = at.object(row.get("params"))
	match result.behavior_id:
		&"ai.dot_chase":
			at.keys(params, ["turn_rate_rad_s"])
			result.turn_rate_rad_s = at.child("turn_rate_rad_s").number(params.get("turn_rate_rad_s"), 0.000001)
		&"ai.bulwark_chase":
			at.keys(params, ["turn_rate_deg_s"])
			result.turn_rate_rad_s = deg_to_rad(at.child("turn_rate_deg_s").number(params.get("turn_rate_deg_s"), 0.000001))
		&"ai.sniper_keep_distance":
			var fields: Array[String] = [
				"near_px", "far_px", "creep_from_px", "creep_speed_factor", "windup_s", "recover_s", "initial_aim_delay_s",
				"aim_delay_variation_s", "repeat_aim_delay_s", "shot_speed_px_s", "shot_range_px", "shot_bonus_damage", "shot_knockback_px_s"
			]
			at.keys(params, fields)
			for field: String in fields:
				var positive: bool = field in ["near_px", "far_px", "windup_s", "shot_speed_px_s", "shot_range_px"]
				result.set(field, at.child(field).number(params.get(field), 0.000001 if positive else 0.0, 1.0 if field == "creep_speed_factor" else INF))
			if not (result.near_px < result.creep_from_px and result.creep_from_px < result.far_px):
				at.error("creep_from_px", "expected near_px < creep_from_px < far_px")


static func _resistances(value: Variant, check: ConfigCheck, result: EnemyArchetype) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["damage_multipliers", "guard"])
	var at: ConfigCheck = check.child("damage_multipliers")
	var multipliers: Dictionary = at.object(row.get("damage_multipliers"))
	at.keys(multipliers, [], WeaponConfigLoader.DAMAGE_KINDS)
	for key: String in multipliers:
		var factor: float = at.child(key).number(multipliers[key], 0.0, 2.0)
		result.damage_multipliers[StringName(key)] = factor
		if result.has_mvp_parameters and factor != 1.0:
			at.error(key, "the MVP does not apply per-kind multipliers")
	if row.get("guard") != null:
		at = check.child("guard")
		var guard: Dictionary = at.object(row["guard"])
		at.keys(guard, ["half_angle_deg", "multiplier", "affects"])
		result.guard_dot = cos(deg_to_rad(at.child("half_angle_deg").number(guard.get("half_angle_deg"), 0.0, 180.0)))
		result.guard_multiplier = at.child("multiplier").number(guard.get("multiplier"), 0.0, 1.0)
		result.guard_affects = at.child("affects").names(guard.get("affects"), WeaponConfigLoader.DAMAGE_KINDS)
		var affects: Array[StringName] = result.guard_affects
		if result.has_mvp_parameters and not (affects.size() == 2 and &"direct" in affects and &"contact" in affects):
			at.error("affects", "the MVP guard affects direct and contact hits, not area")


static func _mvp(value: Variant, check: ConfigCheck, result: EnemyArchetype) -> void:
	var row: Dictionary = check.object(value)
	var fields: Array[String] = ["hp_per_wave", "speed_per_wave", "speed_variation", "damage_per_wave", "contact_radius_px", "contact_knockback_px_s", "arena_margin_px"]
	check.keys(row, fields + ["drop"])
	for field: String in fields:
		result.set(field, check.child(field).number(row.get(field), 0.000001 if field == "contact_radius_px" else 0.0))
	var at: ConfigCheck = check.child("drop")
	var drop: Dictionary = at.object(row.get("drop"))
	at.keys(drop, ["rare_chance", "plain_value", "rare_value"])
	result.rare_chance = at.child("rare_chance").number(drop.get("rare_chance"), 0.0, 1.0)
	result.plain_value = at.child("plain_value").integer(drop.get("plain_value"), 1)
	result.rare_value = at.child("rare_value").integer(drop.get("rare_value"), 1)
