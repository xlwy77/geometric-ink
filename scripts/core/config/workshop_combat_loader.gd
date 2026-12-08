class_name WorkshopCombatLoader
extends RefCounted

const MODES: Dictionary[String, WorkshopSliceConfig.Mode] = {
	"sweep": WorkshopSliceConfig.Mode.SWEEP, "split_sweep": WorkshopSliceConfig.Mode.SPLIT_SWEEP,
	"projectiles": WorkshopSliceConfig.Mode.PROJECTILES, "hammer": WorkshopSliceConfig.Mode.HAMMER,
	"boomerang": WorkshopSliceConfig.Mode.BOOMERANG,
}
const ACTIONS: Dictionary[String, WorkshopSliceConfig.Action] = {
	"swing": WorkshopSliceConfig.Action.SWING, "cross": WorkshopSliceConfig.Action.CROSS,
	"whip": WorkshopSliceConfig.Action.WHIP, "tip_cast": WorkshopSliceConfig.Action.TIP_CAST,
	"wide_cast": WorkshopSliceConfig.Action.WIDE_CAST, "slam": WorkshopSliceConfig.Action.SLAM,
	"throw": WorkshopSliceConfig.Action.THROW,
}
const FORM_MODES: Dictionary[String, String] = {
	"STICK": "sweep", "BEND": "boomerang", "TIP_TRIANGLE": "projectiles", "WIDE_TRIANGLE": "projectiles",
	"FALLBACK_WHIP": "sweep", "FALLBACK_HAMMER": "hammer",
}
const FORM_ACTIONS: Dictionary[String, String] = {
	"STICK": "swing", "BEND": "throw", "TIP_TRIANGLE": "tip_cast", "WIDE_TRIANGLE": "wide_cast",
	"FALLBACK_WHIP": "whip", "FALLBACK_HAMMER": "slam",
}


static func parse(check: ConfigCheck, value: Variant, form_name: String) -> WorkshopSliceConfig.CombatProfile:
	var row: Dictionary = check.object(value)
	var result: WorkshopSliceConfig.CombatProfile = WorkshopSliceConfig.CombatProfile.new()
	var fields: Array = ["title", "summary", "color"]
	if form_name == "LONG_STICK":
		# This name describes a span bracket, not a second balance profile.
		check.keys(row, fields)
		_label(check, row, result)
		return result
	var mode_id: String = check.child("mode").text(row.get("mode"), [FORM_MODES[form_name]])
	fields += ["mode", "damage", "reach_px", "cooldown_s", "knockback_px_s", "size_curve", "motion"]
	match mode_id:
		"sweep": fields += ["arc_deg", "sweep_s"]
		"boomerang": fields += ["flight", "comparison_sweep"]
		"projectiles": fields += ["shot_speed_px_s", "penetration", "shot_count", "spread_deg"]
		"hammer": fields += ["impact_offset_px"]
	check.keys(row, fields)
	_label(check, row, result)
	result.mode = MODES.get(mode_id, WorkshopSliceConfig.Mode.SWEEP)
	result.damage = check.child("damage").number(row.get("damage"), 0.000001)
	result.reach = check.child("reach_px").number(row.get("reach_px"), 0.000001)
	result.cooldown = check.child("cooldown_s").number(row.get("cooldown_s"), 0.1)
	result.knockback = check.child("knockback_px_s").number(row.get("knockback_px_s"), 0.0)
	_size_curve(check.child("size_curve"), row.get("size_curve"), result)
	_motion(check.child("motion"), row.get("motion"), result, FORM_ACTIONS[form_name])
	match mode_id:
		"sweep":
			result.arc_deg = check.child("arc_deg").number(row.get("arc_deg"), 0.000001, 360.0)
			result.sweep_time = check.child("sweep_s").number(row.get("sweep_s"), 1.0 / 60.0)
			_validate_grip(check, result)
		"boomerang":
			_flight(check.child("flight"), row.get("flight"), result)
			_comparison(check.child("comparison_sweep"), row.get("comparison_sweep"), result)
			_validate_grip(check, result)
		"projectiles":
			result.speed = check.child("shot_speed_px_s").number(row.get("shot_speed_px_s"), 0.000001)
			result.penetration = check.child("penetration").integer(row.get("penetration"), 1)
			result.shot_count = check.child("shot_count").integer(row.get("shot_count"), 1, 9)
			result.spread_deg = check.child("spread_deg").number(row.get("spread_deg"), 0.0, 180.0)
			if (result.shot_count == 1) != is_zero_approx(result.spread_deg):
				check.error("spread_deg", "one projectile needs zero spread and multiple projectiles need positive spread")
		"hammer":
			result.impact_offset = check.child("impact_offset_px").number(row.get("impact_offset_px"), 0.000001, 64.0)
	if result.windup + result.delay_s + result.sweep_time + result.recovery > result.min_cooldown:
		check.error("motion", "windup, active sweep, comparison beat and recovery must fit in the shortest interval")
	return result


static func _flight(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["out_speed_px_s", "return_speed_px_s", "contact_radius_px", "bend_px"])
	result.speed = check.child("out_speed_px_s").number(row.get("out_speed_px_s"), 1.0)
	result.return_speed = check.child("return_speed_px_s").number(row.get("return_speed_px_s"), InkPlayer.WALK_SPEED + 1.0)
	result.flight_radius = check.child("contact_radius_px").number(row.get("contact_radius_px"), 12.0, result.min_reach * 0.5)
	result.flight_bend = check.child("bend_px").number(row.get("bend_px"), 1.0, result.min_reach)


static func _comparison(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["arc_deg", "offset_deg", "delay_s"])
	result.arc_deg = check.child("arc_deg").number(row.get("arc_deg"), 0.000001, 360.0)
	result.offset_deg = check.child("offset_deg").number(row.get("offset_deg"), 0.000001, 90.0)
	if result.offset_deg >= result.arc_deg * 0.5 or result.offset_deg + result.arc_deg * 0.5 > 180.0:
		check.error("offset_deg", "both comparison sweeps must overlap the aim axis and cover distinct wings")
	result.delay_s = check.child("delay_s").number(row.get("delay_s"), 0.000001)


static func _validate_grip(check: ConfigCheck, result: WorkshopSliceConfig.CombatProfile) -> void:
	# Room for the radial grip and up to the largest supported pen cap.
	if result.min_reach <= WorkshopAttack.GRIP_RADIUS + 11.0:
		check.error("size_curve.min_reach_px", "a sweep must extend beyond the grip and its brush cap")


static func _label(check: ConfigCheck, row: Dictionary, result: WorkshopSliceConfig.CombatProfile) -> void:
	result.title = check.child("title").text(row.get("title"))
	result.summary = check.child("summary").text(row.get("summary"))
	var html: String = check.child("color").text(row.get("color"))
	if not html.begins_with("#") or not Color.html_is_valid(html):
		check.error("color", "expected a hex color")
	else:
		result.color = Color.html(html)


static func _size_curve(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["base_span", "reach_per_grid", "min_reach_px", "max_reach_px",
		"cooldown_per_grid", "min_cooldown_s", "max_cooldown_s"])
	result.base_span = check.child("base_span").number(row.get("base_span"), 1.0)
	result.reach_per_grid = check.child("reach_per_grid").number(row.get("reach_per_grid"), 0.000001)
	result.min_reach = check.child("min_reach_px").number(row.get("min_reach_px"), 0.000001, result.reach)
	result.max_reach = check.child("max_reach_px").number(row.get("max_reach_px"), result.reach)
	result.cooldown_per_grid = check.child("cooldown_per_grid").number(row.get("cooldown_per_grid"), 0.0)
	result.min_cooldown = check.child("min_cooldown_s").number(row.get("min_cooldown_s"), 0.1, result.cooldown)
	result.max_cooldown = check.child("max_cooldown_s").number(row.get("max_cooldown_s"), result.cooldown)


static func _motion(check: ConfigCheck, value: Variant, result: WorkshopSliceConfig.CombatProfile, expected: String) -> void:
	var row: Dictionary = check.object(value)
	check.keys(row, ["action", "windup_s", "recovery_s"])
	var key: String = check.child("action").text(row.get("action"), [expected])
	result.action = ACTIONS.get(key, WorkshopSliceConfig.Action.SWING)
	result.windup = check.child("windup_s").number(row.get("windup_s"), 1.0 / 60.0)
	result.recovery = check.child("recovery_s").number(row.get("recovery_s"), 1.0 / 60.0)
